import { Router, type Response } from 'express'
import type { Request } from '../lib/requisicao'
import { z } from 'zod'
import { and, asc, desc, eq, sql } from 'drizzle-orm'
import { db } from '../db'
import { roles, memberRoles, serverMembers, servers } from '../db/schema'
import { requireAuth } from '../middleware/auth'
import { validate } from '../middleware/validate'
import { asyncHandler } from '../lib/asyncHandler'
import { cargosDoServidorMudaram, cargosDoMembroMudaram } from '../lib/membros'
import { PERMS, getMemberPerms, parsePermissionsJson, type MemberPerms, type Permission } from '../lib/permissions'
import { AUDIT, audit } from '../lib/audit'
import { FOTO_RECUSADA, fotoPermitida, LADO_DE_EXIBICAO, persistImagemDeExibicao } from '../lib/storage'
import { removerOsSemUso } from '../lib/arquivoCompartilhado'
import { logger } from '../lib/logger'

const HEX = /^#[0-9a-fA-F]{6}$/

const CreateRoleSchema = z.object({
  name: z.string().min(1).max(50),
  color: z.string().regex(HEX, 'Cor inválida (hex #RRGGBB)').optional().nullable(),
  iconUrl: z.string().max(6_500_000).optional().nullable(),
  permissions: z.array(z.string().max(40)).max(20).optional(),
  hoist: z.boolean().optional(),
})

const UpdateRoleSchema = CreateRoleSchema.partial()

async function iconeDoCargo(roleId: string, serverId: string): Promise<string | null> {
  const [cargo] = await db
    .select({ iconUrl: roles.iconUrl })
    .from(roles)
    .where(and(eq(roles.id, roleId), eq(roles.serverId, serverId)))
  return cargo?.iconUrl ?? null
}

async function soltarIcone(url: string | null): Promise<void> {
  await removerOsSemUso([url]).catch((e) => logger.warn('Cargos', 'o ícone antigo do cargo ficou no bucket', e))
}

async function canManageRoles(userId: string, serverId: string) {
  const m = await getMemberPerms(userId, serverId)
  return m.isOwner || m.permissions.has(PERMS.MANAGE_ROLES)
}

function grantableSubset(actor: MemberPerms, requested: string[]): Permission[] {
  const valid = requested.filter((p): p is Permission => (Object.values(PERMS) as string[]).includes(p))
  const uniq = [...new Set(valid)]
  return actor.isOwner ? uniq : uniq.filter((p) => actor.permissions.has(p))
}

export const rolesRouter = Router()

rolesRouter.get(
  '/:serverId/roles',
  requireAuth,
  asyncHandler(async (req: Request, res: Response) => {
    const { serverId } = req.params

    const [member] = await db
      .select({ id: serverMembers.id })
      .from(serverMembers)
      .where(and(eq(serverMembers.userId, req.userId!), eq(serverMembers.serverId, serverId)))
      .limit(1)
    if (!member) return res.status(403).json({ error: 'Acesso negado' })

    const rows = await db
      .select()
      .from(roles)
      .where(eq(roles.serverId, serverId))
      .orderBy(desc(roles.position), asc(roles.createdAt))

    res.json({ data: rows.map((r) => ({ ...r, permissions: safeParseArr(r.permissions) })) })
  }),
)

rolesRouter.post(
  '/:serverId/roles',
  requireAuth,
  validate(CreateRoleSchema),
  asyncHandler(async (req: Request, res: Response) => {
    const { serverId } = req.params
    const [srv] = await db.select({ id: servers.id }).from(servers).where(eq(servers.id, serverId)).limit(1)
    if (!srv) return res.status(404).json({ error: 'Servidor não encontrado' })
    const actor = await getMemberPerms(req.userId!, serverId)
    if (!actor.isOwner && !actor.permissions.has(PERMS.MANAGE_ROLES))
      return res.status(403).json({ error: 'Sem permissão para gerenciar cargos' })

    const body = req.body as z.infer<typeof CreateRoleSchema>
    if (!fotoPermitida(body.iconUrl)) return res.status(422).json({ error: FOTO_RECUSADA })
    const permsToSet = grantableSubset(actor, body.permissions ?? [])

    const [{ max } = { max: 0 }] = await db
      .select({ max: sql<number>`COALESCE(MAX(${roles.position}), 0)::int` })
      .from(roles)
      .where(eq(roles.serverId, serverId))

    const [created] = await db
      .insert(roles)
      .values({
        serverId,
        name: body.name,
        color: body.color ?? null,
        iconUrl: (await persistImagemDeExibicao(body.iconUrl ?? null, LADO_DE_EXIBICAO, false)).url,
        position: (max ?? 0) + 1,
        permissions: JSON.stringify(permsToSet),
        hoist: body.hoist ?? false,
      })
      .returning()

    void audit({
      serverId,
      actorId: req.userId!,
      action: AUDIT.ROLE_CREATE,
      targetId: created.id,
      metadata: { name: created.name, color: created.color },
    })

    res.status(201).json({ data: { ...created, permissions: safeParseArr(created.permissions) } })
  }),
)

rolesRouter.patch(
  '/:serverId/roles/:roleId',
  requireAuth,
  validate(UpdateRoleSchema),
  asyncHandler(async (req: Request, res: Response) => {
    const { serverId, roleId } = req.params
    const actor = await getMemberPerms(req.userId!, serverId)
    if (!actor.isOwner && !actor.permissions.has(PERMS.MANAGE_ROLES))
      return res.status(403).json({ error: 'Sem permissão para editar cargos' })

    const body = req.body as z.infer<typeof UpdateRoleSchema>
    const iconeAntigo = body.iconUrl !== undefined ? await iconeDoCargo(roleId, serverId) : null
    if (!fotoPermitida(body.iconUrl, iconeAntigo)) return res.status(422).json({ error: FOTO_RECUSADA })
    const patch: Record<string, unknown> = {}
    if (body.name !== undefined) patch.name = body.name
    if (body.color !== undefined) patch.color = body.color
    if (body.iconUrl !== undefined) {
      patch.iconUrl = (await persistImagemDeExibicao(body.iconUrl, LADO_DE_EXIBICAO, false)).url
    }
    if (body.hoist !== undefined) patch.hoist = body.hoist
    if (body.permissions !== undefined) patch.permissions = JSON.stringify(grantableSubset(actor, body.permissions))
    if (Object.keys(patch).length === 0) return res.status(400).json({ error: 'Nada para atualizar' })

    const [updated] = await db
      .update(roles)
      .set(patch)
      .where(and(eq(roles.id, roleId), eq(roles.serverId, serverId)))
      .returning()
    if (!updated) return res.status(404).json({ error: 'Cargo não encontrado' })

    void audit({
      serverId,
      actorId: req.userId!,
      action: AUDIT.ROLE_UPDATE,
      targetId: updated.id,
      metadata: { name: updated.name, patch },
    })

    void cargosDoServidorMudaram(serverId)
    await soltarIcone(iconeAntigo)
    res.json({ data: { ...updated, permissions: safeParseArr(updated.permissions) } })
  }),
)

rolesRouter.delete(
  '/:serverId/roles/:roleId',
  requireAuth,
  asyncHandler(async (req: Request, res: Response) => {
    const { serverId, roleId } = req.params
    if (!(await canManageRoles(req.userId!, serverId)))
      return res.status(403).json({ error: 'Sem permissão para excluir cargos' })

    const r = await db
      .delete(roles)
      .where(and(eq(roles.id, roleId), eq(roles.serverId, serverId)))
      .returning({ id: roles.id, iconUrl: roles.iconUrl })
    if (r.length === 0) return res.status(404).json({ error: 'Cargo não encontrado' })

    void audit({ serverId, actorId: req.userId!, action: AUDIT.ROLE_DELETE, targetId: roleId })

    void cargosDoServidorMudaram(serverId)
    await soltarIcone(r[0].iconUrl)
    res.json({ message: 'Cargo excluído' })
  }),
)

function membroECargo(serverId: string, memberId: string, roleId: string) {
  return Promise.all([
    db
      .select({ id: serverMembers.id })
      .from(serverMembers)
      .where(and(eq(serverMembers.id, memberId), eq(serverMembers.serverId, serverId)))
      .limit(1),
    db
      .select({ id: roles.id, permissions: roles.permissions })
      .from(roles)
      .where(and(eq(roles.id, roleId), eq(roles.serverId, serverId)))
      .limit(1),
  ])
}

rolesRouter.post(
  '/:serverId/members/:memberId/roles/:roleId',
  requireAuth,
  asyncHandler(async (req: Request, res: Response) => {
    const { serverId, memberId, roleId } = req.params
    const actor = await getMemberPerms(req.userId!, serverId)
    if (!actor.isOwner && !actor.permissions.has(PERMS.MANAGE_ROLES))
      return res.status(403).json({ error: 'Sem permissão para atribuir cargos' })

    const [[m], [r]] = await membroECargo(serverId, memberId, roleId)
    if (!m) return res.status(404).json({ error: 'Membro não encontrado' })
    if (!r) return res.status(404).json({ error: 'Cargo não encontrado' })
    if (!actor.isOwner && !parsePermissionsJson(r.permissions).every((p) => actor.permissions.has(p)))
      return res.status(403).json({ error: 'Não pode atribuir cargo com permissões acima das suas' })

    const [existing] = await db
      .select({ id: memberRoles.id })
      .from(memberRoles)
      .where(and(eq(memberRoles.memberId, memberId), eq(memberRoles.roleId, roleId)))
      .limit(1)
    if (!existing) await db.insert(memberRoles).values({ memberId, roleId })

    void audit({
      serverId,
      actorId: req.userId!,
      action: AUDIT.ROLE_ASSIGN,
      targetId: memberId,
      metadata: { roleId },
    })

    void cargosDoMembroMudaram(serverId, memberId)
    res.status(201).json({ data: { ok: true } })
  }),
)

rolesRouter.delete(
  '/:serverId/members/:memberId/roles/:roleId',
  requireAuth,
  asyncHandler(async (req: Request, res: Response) => {
    const { serverId, memberId, roleId } = req.params
    const actor = await getMemberPerms(req.userId!, serverId)
    if (!actor.isOwner && !actor.permissions.has(PERMS.MANAGE_ROLES))
      return res.status(403).json({ error: 'Sem permissão para remover cargos' })

    const [[m], [r]] = await membroECargo(serverId, memberId, roleId)
    if (!m) return res.status(404).json({ error: 'Membro não encontrado' })
    if (!r) return res.status(404).json({ error: 'Cargo não encontrado' })
    if (!actor.isOwner && !parsePermissionsJson(r.permissions).every((p) => actor.permissions.has(p)))
      return res.status(403).json({ error: 'Não pode remover cargo com permissões acima das suas' })

    await db.delete(memberRoles).where(and(eq(memberRoles.memberId, memberId), eq(memberRoles.roleId, roleId)))

    void audit({
      serverId,
      actorId: req.userId!,
      action: AUDIT.ROLE_UNASSIGN,
      targetId: memberId,
      metadata: { roleId },
    })

    void cargosDoMembroMudaram(serverId, memberId)
    res.json({ data: { ok: true } })
  }),
)

function safeParseArr(raw: unknown): string[] {
  if (typeof raw !== 'string') return []
  try {
    const v = JSON.parse(raw)
    return Array.isArray(v) ? v : []
  } catch {
    return []
  }
}
