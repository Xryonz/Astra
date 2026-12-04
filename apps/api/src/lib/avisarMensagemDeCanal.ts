import type { Server } from 'socket.io'
import { eq } from 'drizzle-orm'
import { db } from '../db'
import { serverMembers } from '../db/schema'
import { getNotifModesFor } from '../routes/channelNotifPrefs'
import { notify, resumoDaMensagem } from './notifications'
import { membrosQueVeemCanal } from './permissions'

export type CanalDoAviso = {
  channelId: string
  channelName: string
  serverId: string
  serverName: string
  isPrivate: boolean
  ownerId: string
}

export type AutorDoAviso = {
  id: string
  username: string
  displayName: string
  avatarUrl: string | null
}

type MensagemDoAviso = {
  canal: CanalDoAviso
  autor: AutorDoAviso
  mensagem: { id: string; createdAt: Date }
  conteudo: string
  quantosAnexos: number
  mencionados: string[]
}

export async function avisarSobreMensagemDeCanal(io: Server, dados: MensagemDoAviso): Promise<void> {
  const { canal, autor, mensagem, conteudo, quantosAnexos, mencionados } = dados
  const membros = await db
    .select({ userId: serverMembers.userId })
    .from(serverMembers)
    .where(eq(serverMembers.serverId, canal.serverId))
  const outros = membros.map((m) => m.userId).filter((id) => id !== autor.id)
  const veem = await membrosQueVeemCanal(canal.channelId, canal.isPrivate, canal.ownerId, outros)
  const modos = await getNotifModesFor(canal.channelId, outros)
  const citados = new Set(mencionados)
  const atividade = {
    channelId: canal.channelId,
    lastMessageAt: mensagem.createdAt.toISOString(),
    channelName: canal.channelName,
    serverName: canal.serverName,
    authorName: autor.displayName || autor.username,
    authorAvatar: autor.avatarUrl,
    preview: resumoDaMensagem(conteudo, quantosAnexos),
  }

  for (const id of outros) {
    if (!veem.has(id)) continue
    const modo = modos.get(id) ?? 'all'
    if (modo === 'mute') continue
    if (modo === 'mentions' && !citados.has(id)) continue
    io.to(`user:${id}`).emit('channel_activity', atividade)
  }

  for (const id of mencionados) {
    if (id === autor.id || !veem.has(id) || modos.get(id) === 'mute') continue
    io.to(`user:${id}`).emit('mention', {
      messageId: mensagem.id,
      channelId: canal.channelId,
      serverId: canal.serverId,
      serverName: canal.serverName,
      channelName: canal.channelName,
      authorName: autor.displayName,
      preview: conteudo.slice(0, 80),
    })
    void notify({
      io,
      userId: id,
      actorId: autor.id,
      type: 'mention',
      payload: {
        messageId: mensagem.id,
        channelId: canal.channelId,
        serverId: canal.serverId,
        serverName: canal.serverName,
        channelName: canal.channelName,
        authorId: autor.id,
        authorName: autor.displayName,
        authorAvatar: autor.avatarUrl,
        preview: conteudo.slice(0, 140),
      },
      push: {
        title: `${autor.displayName} mencionou você em #${canal.channelName}`,
        body: conteudo.slice(0, 140),
        url: '/app',
        tag: `mention-${canal.channelId}`,
        icon: autor.avatarUrl ?? undefined,
        actionable: true,
        channelId: canal.channelId,
        sender: autor.displayName,
      },
    }).catch(() => {})
  }
}
