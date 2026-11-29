import { and, eq, like, ne, notInArray, or } from 'drizzle-orm'
import { db } from '../db'
import {
  botPersonas,
  channels,
  directMessages,
  messages,
  roles,
  serverEmojis,
  serverSounds,
  serverStickers,
  servers,
  users,
} from '../db/schema'
import { removeAttachment } from './storage'

export async function aindaUsado(url: string, excetoMensagens: string[]): Promise<boolean> {
  const padrao = `%${url}%`
  const naMensagem = or(like(messages.attachments, padrao), eq(messages.authorAvatarUrl, url))
  const doCanal = excetoMensagens.length > 0 ? and(naMensagem, notInArray(messages.id, excetoMensagens)) : naMensagem
  const achados = await Promise.all([
    db.select({ id: messages.id }).from(messages).where(doCanal).limit(1),
    db.select({ id: directMessages.id }).from(directMessages).where(like(directMessages.attachments, padrao)).limit(1),
    db.select({ id: serverStickers.id }).from(serverStickers).where(eq(serverStickers.url, url)).limit(1),
    db.select({ id: serverSounds.id }).from(serverSounds).where(eq(serverSounds.url, url)).limit(1),
    db.select({ id: serverEmojis.id }).from(serverEmojis).where(eq(serverEmojis.url, url)).limit(1),
    db.select({ id: roles.id }).from(roles).where(eq(roles.iconUrl, url)).limit(1),
    db
      .select({ id: users.id })
      .from(users)
      .where(
        or(
          eq(users.avatarUrl, url),
          eq(users.avatarFullUrl, url),
          eq(users.bannerUrl, url),
          eq(users.bannerFullUrl, url),
        ),
      )
      .limit(1),
    db
      .select({ id: servers.id })
      .from(servers)
      .where(
        or(
          eq(servers.iconUrl, url),
          eq(servers.iconFullUrl, url),
          eq(servers.bannerUrl, url),
          eq(servers.bannerFullUrl, url),
        ),
      )
      .limit(1),
    db
      .select({ chave: botPersonas.chave })
      .from(botPersonas)
      .where(or(eq(botPersonas.avatarUrl, url), eq(botPersonas.bannerUrl, url)))
      .limit(1),
  ])
  return achados.some((linhas) => linhas.length > 0)
}

export async function removerSeNinguemUsa(
  url: string | null | undefined,
  excetoMensagens: string[] = [],
): Promise<void> {
  if (!url) return
  if (await aindaUsado(url, excetoMensagens)) return
  await removeAttachment(url)
}

export async function removerOsSemUso(urls: Array<string | null | undefined>): Promise<void> {
  for (const url of new Set(urls)) await removerSeNinguemUsa(url)
}

export function enderecosDosAnexos(linhas: Array<{ attachments: string | null }>): string[] {
  const enderecos = new Set<string>()
  for (const { attachments } of linhas) {
    try {
      for (const anexo of JSON.parse(attachments || '[]') as Array<{ url?: string; thumbUrl?: string }>) {
        if (anexo.url) enderecos.add(anexo.url)
        if (anexo.thumbUrl) enderecos.add(anexo.thumbUrl)
      }
    } catch {}
  }
  return [...enderecos]
}

export async function arquivosDoCanal(channelId: string): Promise<string[]> {
  const linhas = await db
    .select({ attachments: messages.attachments })
    .from(messages)
    .where(and(eq(messages.channelId, channelId), ne(messages.attachments, '[]')))
  return enderecosDosAnexos(linhas)
}

export async function arquivosDaConstelacao(serverId: string): Promise<string[]> {
  const [icones, emojis, figurinhas, sons, cargos, mensagens] = await Promise.all([
    db
      .select({
        iconUrl: servers.iconUrl,
        iconFullUrl: servers.iconFullUrl,
        bannerUrl: servers.bannerUrl,
        bannerFullUrl: servers.bannerFullUrl,
      })
      .from(servers)
      .where(eq(servers.id, serverId)),
    db.select({ url: serverEmojis.url }).from(serverEmojis).where(eq(serverEmojis.serverId, serverId)),
    db.select({ url: serverStickers.url }).from(serverStickers).where(eq(serverStickers.serverId, serverId)),
    db.select({ url: serverSounds.url }).from(serverSounds).where(eq(serverSounds.serverId, serverId)),
    db.select({ url: roles.iconUrl }).from(roles).where(eq(roles.serverId, serverId)),
    db
      .select({ attachments: messages.attachments })
      .from(messages)
      .innerJoin(channels, eq(channels.id, messages.channelId))
      .where(and(eq(channels.serverId, serverId), ne(messages.attachments, '[]'))),
  ])
  return [
    ...icones.flatMap((i) => [i.iconUrl, i.iconFullUrl, i.bannerUrl, i.bannerFullUrl]),
    ...[...emojis, ...figurinhas, ...sons, ...cargos].map((linha) => linha.url),
    ...enderecosDosAnexos(mensagens),
  ].filter((url): url is string => !!url)
}

export async function soltarFotosAntigas(
  autorId: string,
  fotoDasMensagens: string | null,
  arquivos: Array<string | null | undefined>,
): Promise<void> {
  if (fotoDasMensagens) {
    await db
      .update(messages)
      .set({ authorAvatarUrl: null })
      .where(and(eq(messages.authorId, autorId), eq(messages.authorAvatarUrl, fotoDasMensagens)))
  }
  await removerOsSemUso(arquivos)
}
