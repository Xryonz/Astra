import { Router, type Response } from 'express'
import type { Request } from '../lib/requisicao'
import { z } from 'zod'
import type { Server as SocketServer } from 'socket.io'
import { and, asc, eq, isNull } from 'drizzle-orm'
import { db } from '../db'
import { channels, messages, messageReactions } from '../db/schema'
import { userCanSeeChannel } from '../lib/permissions'
import { requireAuth } from '../middleware/auth'
import { validate } from '../middleware/validate'
import { asyncHandler } from '../lib/asyncHandler'
import { notify } from '../lib/notifications'
import { eventoDeMissao } from '../lib/missoes'

const EmojiSchema = z.object({
  emoji: z.string().min(1).max(8),
})

async function mensagemDoCanal(channelId: string, messageId: string) {
  const [message] = await db
    .select({ id: messages.id, authorId: messages.authorId, content: messages.content })
    .from(messages)
    .where(and(eq(messages.id, messageId), eq(messages.channelId, channelId), isNull(messages.deletedAt)))
    .limit(1)
  return message
}

export function createReactionsRouter(io: SocketServer) {
  const router = Router({ mergeParams: true })

  router.post(
    '/',
    requireAuth,
    validate(EmojiSchema),
    asyncHandler(async (req: Request, res: Response) => {
      const { channelId, messageId } = req.params
      const { emoji } = req.body

      const [channel] = await db
        .select({ serverId: channels.serverId })
        .from(channels)
        .where(eq(channels.id, channelId))
        .limit(1)
      if (!channel || !(await userCanSeeChannel(req.userId!, channelId)))
        return res.status(403).json({ error: 'Acesso negado' })

      const message = await mensagemDoCanal(channelId, messageId)
      if (!message) return res.status(404).json({ error: 'Mensagem não encontrada' })

      const [existing] = await db
        .select({ id: messageReactions.id })
        .from(messageReactions)
        .where(
          and(
            eq(messageReactions.messageId, messageId),
            eq(messageReactions.userId, req.userId!),
            eq(messageReactions.emoji, emoji),
          ),
        )
        .limit(1)

      let action: 'added' | 'removed'
      if (existing) {
        await db.delete(messageReactions).where(eq(messageReactions.id, existing.id))
        action = 'removed'
      } else {
        await db.insert(messageReactions).values({ messageId, userId: req.userId!, emoji })
        action = 'added'
      }

      const reactions = await getReactionSummary(messageId)

      io.to(`channel:${channelId}`).emit('reaction_update', { messageId, channelId, reactions })

      if (action === 'added' && message.authorId !== req.userId) {
        notify({
          io,
          userId: message.authorId,
          actorId: req.userId!,
          type: 'reaction',
          payload: {
            messageId,
            channelId,
            serverId: channel.serverId,
            emoji,
            authorId: req.userId!,
            preview: (message.content ?? '').slice(0, 80),
          },
        }).catch(() => {})
      }

      res.json({ data: { action, reactions } })

      if (action === 'added') void eventoDeMissao(req.userId!, 'reacao', { channelId })
    }),
  )

  router.get(
    '/',
    requireAuth,
    asyncHandler(async (req: Request, res: Response) => {
      const { channelId, messageId } = req.params
      if (!(await userCanSeeChannel(req.userId!, channelId))) return res.status(403).json({ error: 'Acesso negado' })
      if (!(await mensagemDoCanal(channelId, messageId)))
        return res.status(404).json({ error: 'Mensagem não encontrada' })
      const reactions = await getReactionSummary(messageId)
      res.json({ data: reactions })
    }),
  )

  return router
}

export async function getReactionSummary(messageId: string) {
  const raw = await db
    .select({
      emoji: messageReactions.emoji,
      userId: messageReactions.userId,
    })
    .from(messageReactions)
    .where(eq(messageReactions.messageId, messageId))
    .orderBy(asc(messageReactions.createdAt))

  const map = new Map<string, string[]>()
  for (const r of raw) {
    if (!map.has(r.emoji)) map.set(r.emoji, [])
    map.get(r.emoji)!.push(r.userId)
  }

  return Array.from(map.entries()).map(([emoji, users]) => ({
    emoji,
    count: users.length,
    users,
  }))
}
