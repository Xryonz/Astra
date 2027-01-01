import { Router, type Response } from 'express'
import type { Request } from '../lib/requisicao'
import { z } from 'zod'
import { SimboloDeInsigniaSchema } from '@astra/types'
import { and, desc, eq } from 'drizzle-orm'
import { db } from '../db'
import { badges, badgeGrants, users, servers } from '../db/schema'
import { requireAuth } from '../middleware/auth'
import { validate } from '../middleware/validate'
import { asyncHandler } from '../lib/asyncHandler'
import { PERMS, getMemberPerms } from '../lib/permissions'

export const serverBadgesRouter = Router()
export const userBadgesRouter = Router()

const CreateBadgeSchema = z.object({
  name: z.string().min(1, 'Nome obrigatório').max(40),
  simbolo: z.unknown().optional(),
  color: z
    .string()
    .regex(/^#[0-9a-fA-F]{6}$/, 'Use hex #RRGGBB')
    .optional()
    .nullable(),
  description: z.string().max(120).optional().nullable(),
})
const GrantSchema = z.object({ userId: z.string().min(1) })

const comSimbolo = <T extends { icon: string }>(b: T) => ({ ...b, icon: '', simbolo: b.icon })

function deriveGlobalBadges(u: { isBot: boolean; createdAt: Date | null }) {
  const out: Array<{ id: string; name: string; icon: string; color: string; description: string }> = []
  if (u.isBot) {
    out.push({ id: 'bot', name: 'Bot', icon: 'robo', color: '#6e6b95', description: 'Conta automatizada' })
  }

  const PIONEER_CUTOFF = new Date('2027-01-01')
  if (u.createdAt && u.createdAt < PIONEER_CUTOFF) {
    out.push({
      id: 'pioneer',
      name: 'Pioneiro',
      icon: 'brilho',
      color: '#c9a96e',
      description: 'Esteve aqui desde o começo da Astra',
    })
  }
  return out
}

async function requireManage(userId: string, serverId: string): Promise<boolean> {
  const m = await getMemberPerms(userId, serverId)
  return m.isOwner || m.permissions.has(PERMS.MANAGE_SERVER)
}

userBadgesRouter.get(
  '/:userId/badges',
  requireAuth,
  asyncHandler(async (req: Request, res: Response) => {
    const { userId } = req.params
    const [u] = await db
      .select({ isBot: users.isBot, createdAt: users.createdAt })
      .from(users)
      .where(eq(users.id, userId))
      .limit(1)
    if (!u) return res.status(404).json({ error: 'Usuário não encontrado' })

    const server = await db
      .select({
        badgeId: badges.id,
        name: badges.name,
        icon: badges.icon,
        color: badges.color,
        description: badges.description,
        serverId: badges.serverId,
        serverName: servers.name,
      })
      .from(badgeGrants)
      .innerJoin(badges, eq(badges.id, badgeGrants.badgeId))
      .innerJoin(servers, eq(servers.id, badges.serverId))
      .where(eq(badgeGrants.userId, userId))
      .orderBy(desc(badgeGrants.grantedAt))

    res.json({ data: { global: deriveGlobalBadges(u).map(comSimbolo), server: server.map(comSimbolo) } })
  }),
)

serverBadgesRouter.get(
  '/:serverId/badges',
  requireAuth,
  asyncHandler(async (req: Request, res: Response) => {
    const { serverId } = req.params
    const m = await getMemberPerms(req.userId!, serverId)
    if (!m.memberId && !m.isOwner) return res.status(403).json({ error: 'Você não é membro' })
    const rows = await db.select().from(badges).where(eq(badges.serverId, serverId)).orderBy(desc(badges.createdAt))

    const grants = await db
      .select({ badgeId: badgeGrants.badgeId, userId: badgeGrants.userId })
      .from(badgeGrants)
      .innerJoin(badges, eq(badges.id, badgeGrants.badgeId))
      .where(eq(badges.serverId, serverId))
    const byBadge = new Map<string, string[]>()
    for (const g of grants) {
      const arr = byBadge.get(g.badgeId)
      if (arr) arr.push(g.userId)
      else byBadge.set(g.badgeId, [g.userId])
    }
    res.json({ data: rows.map((b) => ({ ...comSimbolo(b), grantedUserIds: byBadge.get(b.id) ?? [] })) })
  }),
)

serverBadgesRouter.post(
  '/:serverId/badges',
  requireAuth,
  validate(CreateBadgeSchema),
  asyncHandler(async (req: Request, res: Response) => {
    const { serverId } = req.params
    if (!(await requireManage(req.userId!, serverId))) return res.status(403).json({ error: 'Sem permissão' })
    const { name, simbolo, color, description } = req.body as z.infer<typeof CreateBadgeSchema>
    const icon = SimboloDeInsigniaSchema.safeParse(simbolo)
    if (!icon.success) return res.status(400).json({ error: 'Atualize o app para criar insígnias.' })
    const [b] = await db
      .insert(badges)
      .values({ serverId, name, icon: icon.data, color: color ?? null, description: description ?? null })
      .returning()
    res.status(201).json({ data: comSimbolo(b) })
  }),
)

serverBadgesRouter.delete(
  '/:serverId/badges/:badgeId',
  requireAuth,
  asyncHandler(async (req: Request, res: Response) => {
    const { serverId, badgeId } = req.params
    if (!(await requireManage(req.userId!, serverId))) return res.status(403).json({ error: 'Sem permissão' })
    const r = await db
      .delete(badges)
      .where(and(eq(badges.id, badgeId), eq(badges.serverId, serverId)))
      .returning({ id: badges.id })
    if (!r.length) return res.status(404).json({ error: 'Badge não encontrada' })
    res.json({ data: { ok: true } })
  }),
)

serverBadgesRouter.post(
  '/:serverId/badges/:badgeId/grants',
  requireAuth,
  validate(GrantSchema),
  asyncHandler(async (req: Request, res: Response) => {
    const { serverId, badgeId } = req.params
    if (!(await requireManage(req.userId!, serverId))) return res.status(403).json({ error: 'Sem permissão' })
    const [b] = await db
      .select({ id: badges.id })
      .from(badges)
      .where(and(eq(badges.id, badgeId), eq(badges.serverId, serverId)))
      .limit(1)
    if (!b) return res.status(404).json({ error: 'Badge não encontrada' })
    if (!(await getMemberPerms(req.body.userId, serverId)).memberId)
      return res.status(404).json({ error: 'Essa pessoa não é membro' })
    await db
      .insert(badgeGrants)
      .values({ badgeId, userId: req.body.userId, grantedBy: req.userId! })
      .onConflictDoNothing()
    res.json({ data: { ok: true } })
  }),
)

serverBadgesRouter.delete(
  '/:serverId/badges/:badgeId/grants/:userId',
  requireAuth,
  asyncHandler(async (req: Request, res: Response) => {
    const { serverId, badgeId, userId } = req.params
    if (!(await requireManage(req.userId!, serverId))) return res.status(403).json({ error: 'Sem permissão' })
    await db.delete(badgeGrants).where(and(eq(badgeGrants.badgeId, badgeId), eq(badgeGrants.userId, userId)))
    res.json({ data: { ok: true } })
  }),
)
