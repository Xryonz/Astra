import type { Server as SocketServer } from 'socket.io'
import { and, eq } from 'drizzle-orm'
import { db } from '../db'
import { channels, servers } from '../db/schema'
import { membrosQueVeemCanal } from './permissions'
import { salasQueMeVeem } from './quemMeVe'
import { logger } from './logger'

let io: SocketServer | null = null

export function attachRealtime(server: SocketServer) {
  io = server
}

export function servidorDeSocket(): SocketServer | null {
  return io
}

export function joinedServer(userId: string, serverId: string) {
  io?.to(`user:${userId}`).emit('server_joined', { serverId })
}

export type PerfilPublico = {
  username: string
  displayName: string | null
  avatarUrl: string | null
  displayFont: string | null
}

export async function avisarQuemMeVe(userId: string, evento: string, dados: unknown): Promise<void> {
  const servidor = io
  if (!servidor) return
  try {
    const salas = await salasQueMeVeem(userId)
    if (!salas || !salas.length) {
      servidor.emit(evento, dados)
      return
    }
    let alvo = servidor.to(salas[0])
    for (const sala of salas.slice(1)) alvo = alvo.to(sala)
    alvo.emit(evento, dados)
  } catch (e) {
    logger.error('Realtime', `Falha ao avisar ${evento}`, e as Error)
  }
}

export function profileChanged(userId: string, publico?: PerfilPublico): Promise<void> {
  return avisarQuemMeVe(userId, 'profile_updated', publico ? { userId, publico } : { userId })
}

export function amizadeMudou(a: string, b: string, motivo: 'pedido' | 'aceito' | 'removido') {
  for (const id of new Set([a, b])) {
    io?.to(`user:${id}`).emit('friends_changed', { motivo })
  }
}

export function entregarSussurro(
  server: SocketServer,
  conversationId: string,
  participantes: ReadonlyArray<string | null | undefined>,
  evento: string,
  dados: unknown,
) {
  let alvo = server.to(`dm:${conversationId}`)
  for (const id of new Set(participantes.filter(Boolean) as string[])) {
    alvo = alvo.to(`user:${id}`)
  }
  alvo.emit(evento, dados)
}

export function xpGanho(userId: string, payload: unknown) {
  io?.to(`user:${userId}`).emit('xp_gain', payload)
}

export function missaoConcluida(userId: string, payload: unknown) {
  io?.to(`user:${userId}`).emit('mission_done', payload)
}

export function presenceChanged(userId: string, status: string): Promise<void> {
  return avisarQuemMeVe(userId, 'presence_update', {
    userId,
    status: status === 'INVISIBLE' ? 'OFFLINE' : status,
  })
}

export function serverGone(serverId: string) {
  io?.to(`server:${serverId}`).emit('server_gone', { serverId })
}

export async function tirarDaConstelacao(userId: string, serverId: string): Promise<void> {
  const servidor = io
  if (!servidor) return
  const conexoesDaPessoa = servidor.in(`user:${userId}`)
  const salaDaConstelacao = `server:${serverId}`
  try {
    conexoesDaPessoa.socketsLeave(salaDaConstelacao)
    const canais = await db.select({ id: channels.id }).from(channels).where(eq(channels.serverId, serverId))
    conexoesDaPessoa.socketsLeave([salaDaConstelacao, ...canais.map((canal) => `channel:${canal.id}`)])
  } catch (e) {
    logger.error('Realtime', 'Falha ao tirar das salas da constelação', e as Error)
  }
}

export async function tirarDosCanaisQuemNaoVe(serverId: string): Promise<void> {
  const servidor = io
  if (!servidor) return
  try {
    const [constelacao] = await db
      .select({ ownerId: servers.ownerId })
      .from(servers)
      .where(eq(servers.id, serverId))
      .limit(1)
    if (!constelacao) return
    const privados = await db
      .select({ id: channels.id })
      .from(channels)
      .where(and(eq(channels.serverId, serverId), eq(channels.isPrivate, true)))
    for (const { id } of privados) {
      const sala = `channel:${id}`
      const conexoes = await servidor.in(sala).fetchSockets()
      if (!conexoes.length) continue
      const pessoas = conexoes.map((conexao) => conexao.data.userId as string)
      const veem = await membrosQueVeemCanal(id, true, constelacao.ownerId, pessoas)
      for (const conexao of conexoes) if (!veem.has(conexao.data.userId)) conexao.leave(sala)
    }
  } catch (e) {
    logger.error('Realtime', 'Falha ao tirar dos canais privados quem perdeu o acesso', e as Error)
  }
}

export async function derrubarSessoes(userId: string, sessoes: ReadonlySet<string>): Promise<void> {
  const servidor = io
  if (!servidor || sessoes.size === 0) return
  try {
    const conexoes = await servidor.in(`user:${userId}`).fetchSockets()
    for (const conexao of conexoes) if (sessoes.has(conexao.data.sid)) conexao.disconnect(true)
  } catch (e) {
    logger.error('Realtime', 'Falha ao derrubar as conexões da sessão encerrada', e as Error)
  }
}

export function leftServer(
  userId: string,
  serverId: string,
  motivo: 'expulso' | 'banido' | 'saiu' = 'saiu',
  reason?: string | null,
) {
  void tirarDaConstelacao(userId, serverId)
  io?.to(`user:${userId}`).emit('server_left', { serverId, motivo, reason: reason ?? null })
}
