import { and, eq, inArray, isNotNull, like, lt, ne, or, sql } from 'drizzle-orm'
import { db } from '../db'
import { servers, channels, messages, directMessages, notifications, refreshTokens } from '../db/schema'
import { removerSeNinguemUsa } from './arquivoCompartilhado'
import { logger } from './logger'

const NOTIFICATION_TTL_DAYS = 30
const UM_DIA_MS = 24 * 60 * 60 * 1000
const LOTE_DE_APAGADAS = 500

type ComAnexos = { id: string; attachments: string | null }

function enderecosDosAnexos(linhas: ComAnexos[]): Set<string> {
  const enderecos = new Set<string>()
  for (const { attachments } of linhas) {
    try {
      for (const anexo of JSON.parse(attachments || '[]') as Array<{ url?: string; thumbUrl?: string }>) {
        if (anexo.url) enderecos.add(anexo.url)
        if (anexo.thumbUrl) enderecos.add(anexo.thumbUrl)
      }
    } catch {}
  }
  return enderecos
}

async function removerArquivosDe(linhas: ComAnexos[], excetoMensagens: string[] = []): Promise<void> {
  for (const url of enderecosDosAnexos(linhas)) {
    await removerSeNinguemUsa(url, excetoMensagens).catch(() => {})
  }
}

async function esconderPrevias(idsDasMensagens: string[]): Promise<void> {
  if (idsDasMensagens.length === 0) return
  await db
    .update(notifications)
    .set({ payload: sql`(${notifications.payload}::jsonb || '{"preview":""}'::jsonb)::text` })
    .where(or(...idsDasMensagens.map((id) => like(notifications.payload, `%"messageId":"${id}"%`))))
}

async function esvaziarDoCanal(): Promise<ComAnexos[]> {
  const linhas = await db
    .select({ id: messages.id, attachments: messages.attachments })
    .from(messages)
    .where(
      and(
        isNotNull(messages.deletedAt),
        or(
          ne(messages.content, ''),
          ne(messages.attachments, '[]'),
          ne(messages.mentions, ''),
          isNotNull(messages.poll),
        ),
      ),
    )
    .limit(LOTE_DE_APAGADAS)
  const ids = linhas.map((linha) => linha.id)
  if (ids.length > 0) {
    await db
      .update(messages)
      .set({ content: '', attachments: '[]', mentions: '', poll: null })
      .where(inArray(messages.id, ids))
  }
  return linhas
}

async function esvaziarSussurros(): Promise<ComAnexos[]> {
  const linhas = await db
    .select({ id: directMessages.id, attachments: directMessages.attachments })
    .from(directMessages)
    .where(
      and(
        isNotNull(directMessages.deletedAt),
        or(ne(directMessages.content, ''), ne(directMessages.attachments, '[]')),
      ),
    )
    .limit(LOTE_DE_APAGADAS)
  const ids = linhas.map((linha) => linha.id)
  if (ids.length > 0) {
    await db.update(directMessages).set({ content: '', attachments: '[]' }).where(inArray(directMessages.id, ids))
  }
  return linhas
}

export async function esvaziarApagadas(): Promise<number> {
  const esvaziadas = [...(await esvaziarDoCanal()), ...(await esvaziarSussurros())]
  await esconderPrevias(esvaziadas.map((linha) => linha.id))
  await removerArquivosDe(esvaziadas)
  return esvaziadas.length
}

export async function apagarEfemerasVencidas(): Promise<number> {
  const doCanal = await db
    .delete(messages)
    .where(sql`${messages.expiresAt} IS NOT NULL AND ${messages.expiresAt} <= now()`)
    .returning({ id: messages.id, attachments: messages.attachments })
  const sussurros = await db
    .delete(directMessages)
    .where(sql`${directMessages.expiresAt} IS NOT NULL AND ${directMessages.expiresAt} <= now()`)
    .returning({ id: directMessages.id, attachments: directMessages.attachments })
  const apagadas = [...doCanal, ...sussurros]
  await esconderPrevias(apagadas.map((linha) => linha.id))
  await removerArquivosDe(apagadas)
  return apagadas.length
}

const RUN_INTERVAL_MS = 5 * 60 * 1000
let intervalRef: ReturnType<typeof setInterval> | null = null
let ultimaLimpezaDeRenovacoes = 0

export async function apagarRenovacoesVencidas(agora: number): Promise<number> {
  const apagadas = await db.delete(refreshTokens).where(lt(refreshTokens.expiresAt, new Date(agora - UM_DIA_MS)))
  return apagadas.rowCount ?? 0
}

export function startRetentionWorker() {
  if (process.env.NODE_ENV === 'test') return
  if (intervalRef) clearInterval(intervalRef)

  const run = async () => {
    try {
      const servs = await db
        .select({ id: servers.id, days: servers.messageRetentionDays })
        .from(servers)
        .where(isNotNull(servers.messageRetentionDays))

      for (const s of servs) {
        if (!s.days || s.days <= 0) continue
        const cutoff = new Date(Date.now() - s.days * 24 * 60 * 60 * 1000)

        const stale = await db
          .select({
            id: messages.id,
            attachments: messages.attachments,
          })
          .from(messages)
          .innerJoin(channels, eq(channels.id, messages.channelId))
          .where(and(eq(channels.serverId, s.id), lt(messages.createdAt, cutoff)))
          .limit(500)

        if (stale.length === 0) continue

        const ids = stale.map((m) => m.id)
        await removerArquivosDe(stale, ids)

        await db.delete(messages).where(inArray(messages.id, ids))
        await esconderPrevias(ids)
        logger.info('Retention', `server=${s.id} apagou ${ids.length} mensagens (cutoff ${cutoff.toISOString()})`)
      }

      const efemeras = await apagarEfemerasVencidas()
      if (efemeras > 0) logger.info('Retention', `apagou ${efemeras} msgs efêmeras expiradas`)

      const notifCutoff = new Date(Date.now() - NOTIFICATION_TTL_DAYS * 24 * 60 * 60 * 1000)
      const delNotifs = await db
        .delete(notifications)
        .where(and(isNotNull(notifications.readAt), lt(notifications.createdAt, notifCutoff)))
        .returning({ id: notifications.id })
      if (delNotifs.length > 0) {
        logger.info('Retention', `apagou ${delNotifs.length} notifs lidas > ${NOTIFICATION_TTL_DAYS}d`)
      }

      if (Date.now() - ultimaLimpezaDeRenovacoes >= UM_DIA_MS) {
        const apagadas = await apagarRenovacoesVencidas(Date.now())
        ultimaLimpezaDeRenovacoes = Date.now()
        if (apagadas > 0) logger.info('Retention', `apagou ${apagadas} renovações vencidas há mais de 1 dia`)
      }

      const esvaziadas = await esvaziarApagadas()
      if (esvaziadas > 0) logger.info('Retention', `esvaziou ${esvaziadas} mensagens apagadas`)
    } catch (err: any) {
      const cause = err?.cause ?? err
      logger.error('Retention', err?.message ?? 'sem mensagem', {
        code: cause?.code,
        constraint: cause?.constraint,
        detail: cause?.detail,
        table: cause?.table,
        column: cause?.column,
      })
    }
  }

  setTimeout(run, 30_000)
  intervalRef = setInterval(run, RUN_INTERVAL_MS)
}
