import { Router, type Response } from 'express'
import type { Request } from '../lib/requisicao'
import { and, asc, eq, sql } from 'drizzle-orm'
import { NAO_E_BOT } from '../lib/contagemDeMembros'
import { db } from '../db'
import { servers, serverMembers, channels, serverBans } from '../db/schema'
import { requireAuth, requireEmailVerified } from '../middleware/auth'
import { asyncHandler } from '../lib/asyncHandler'
import { saudarNovoMembro } from '../lib/botAvisos'
import { authLimiter } from '../middleware/rateLimiter'
import { invalidateMembersCache } from '../lib/membersCache'
import { membroEntrou } from '../lib/membros'
import { filterVisibleChannels } from '../lib/permissions'

const router = Router()

router.get(
  '/:code',
  asyncHandler(async (req: Request, res: Response) => {
    const [server] = await db
      .select({
        id: servers.id,
        name: servers.name,
        iconUrl: servers.iconUrl,
        bannerUrl: servers.bannerUrl,
        isGroup: servers.isGroup,
        inviteCode: servers.inviteCode,
      })
      .from(servers)
      .where(eq(servers.inviteCode, req.params.code))
      .limit(1)

    if (!server) return res.status(404).json({ error: 'Convite inválido ou expirado' })

    const [{ count }] = await db
      .select({ count: sql<number>`count(*)::int` })
      .from(serverMembers)
      .where(and(eq(serverMembers.serverId, server.id), NAO_E_BOT))

    res.json({ data: { ...server, _count: { members: count } } })
  }),
)

router.post(
  '/:code/join',
  authLimiter,
  requireAuth,
  requireEmailVerified,
  asyncHandler(async (req: Request, res: Response) => {
    const [server] = await db.select().from(servers).where(eq(servers.inviteCode, req.params.code)).limit(1)
    if (!server) return res.status(404).json({ error: 'Convite inválido ou expirado' })

    if (server.isGroup) {
      return res.status(403).json({
        error: 'Este grupo é privado. Peça ao administrador para te adicionar diretamente.',
      })
    }

    const [banned] = await db
      .select({ id: serverBans.id })
      .from(serverBans)
      .where(and(eq(serverBans.userId, req.userId!), eq(serverBans.serverId, server.id)))
      .limit(1)
    if (banned) return res.status(403).json({ error: 'Você está banido deste servidor' })

    const [already] = await db
      .select({ id: serverMembers.id })
      .from(serverMembers)
      .where(and(eq(serverMembers.userId, req.userId!), eq(serverMembers.serverId, server.id)))
      .limit(1)
    if (already) return res.status(409).json({ error: 'Você já é membro deste servidor' })

    await db.insert(serverMembers).values({ userId: req.userId!, serverId: server.id, role: 'MEMBER' })
    void invalidateMembersCache(server.id)
    void membroEntrou(server.id, req.userId!)
    void saudarNovoMembro(server.id, req.userId!)

    const [chRows, [countRow]] = await Promise.all([
      db.select().from(channels).where(eq(channels.serverId, server.id)).orderBy(asc(channels.createdAt)),
      db
        .select({ count: sql<number>`count(*)::int` })
        .from(serverMembers)
        .where(and(eq(serverMembers.serverId, server.id), NAO_E_BOT)),
    ])

    const visiveis = await filterVisibleChannels(
      req.userId!,
      chRows.map((canal) => canal.id),
    )
    res.json({
      data: {
        ...server,
        channels: chRows.filter((canal) => visiveis.has(canal.id)),
        _count: { members: countRow?.count ?? 0 },
      },
    })
  }),
)

export default router
