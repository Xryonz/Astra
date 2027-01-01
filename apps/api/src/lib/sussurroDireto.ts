import { eq } from 'drizzle-orm'
import { db } from '../db'
import { directMessages, dmConversations } from '../db/schema'
import { selectAuthorById } from '../db/prepared'
import { getOrCreateConversation } from './dmCore'
import { notify } from './notifications'
import { entregarSussurro, servidorDeSocket } from './realtime'

export async function mandarSussurro(deId: string, paraId: string, texto: string): Promise<void> {
  const conversa = await getOrCreateConversation(deId, paraId)
  const [[mensagem], [autor]] = await Promise.all([
    db
      .insert(directMessages)
      .values({ content: texto, senderId: deId, receiverId: paraId, conversationId: conversa.id, attachments: '[]' })
      .returning(),
    selectAuthorById.execute({ userId: deId }),
  ])
  await db.update(dmConversations).set({ updatedAt: new Date() }).where(eq(dmConversations.id, conversa.id))

  const io = servidorDeSocket()
  if (!io) return
  entregarSussurro(io, conversa.id, [deId, paraId], 'new_dm', {
    ...mensagem,
    attachments: [],
    replyTo: null,
    author: autor,
    clientNonce: null,
  })

  const silenciada = (conversa.userAId === paraId ? conversa.mutedByA : conversa.mutedByB) != null
  if (silenciada) return
  await notify({
    io,
    userId: paraId,
    actorId: deId,
    type: 'dm',
    payload: {
      messageId: mensagem.id,
      conversationId: conversa.id,
      authorId: autor?.id,
      authorName: autor?.displayName || autor?.username,
      authorAvatar: autor?.avatarUrl ?? null,
      preview: texto.slice(0, 140),
    },
  })
}
