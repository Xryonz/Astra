import { describe, it, expect, beforeAll, afterAll, vi } from 'vitest'
import express from 'express'
import { eq, sql } from 'drizzle-orm'
import type { Server } from 'node:http'
import type { AddressInfo } from 'node:net'

vi.mock('../db', async () => {
  const { abrirBancoEmMemoria } = await import('../__tests__/bancoEmMemoria')
  return { db: await abrirBancoEmMemoria(), schema: await import('../db/schema') }
})
vi.mock('../middleware/auth', () => ({
  requireAuth: (req: { userId?: string }, _res: unknown, next: () => void) => {
    req.userId = 'u1'
    next()
  },
}))

import { serverBadgesRouter, userBadgesRouter } from './badges'
import { LIMPEZA_DAS_INSIGNIAS_DE_EMOJI } from '../db/guardDdl'
import { db } from '../db'
import { ajustesDeDados, badgeGrants, badges, serverMembers, servers, users } from '../db/schema'

const AVISO = { error: 'Atualize o app para criar insígnias.' }

let servidor: Server
let base = ''

async function pedir(metodo: 'GET' | 'POST', caminho: string, corpo?: unknown) {
  const resposta = await fetch(`${base}/api${caminho}`, {
    method: metodo,
    headers: { 'Content-Type': 'application/json' },
    body: corpo === undefined ? undefined : JSON.stringify(corpo),
  })
  return { status: resposta.status, corpo: JSON.parse(await resposta.text()) }
}

async function semear() {
  await db.insert(users).values([
    {
      id: 'u1',
      email: 'dona@teste.invalid',
      username: 'dona',
      coordinate: 'c-u1',
      displayName: 'Dona',
      createdAt: new Date('2026-01-01'),
    },
    {
      id: 'u2',
      email: 'bot@teste.invalid',
      username: 'robo',
      coordinate: 'c-u2',
      displayName: 'Robô',
      isBot: true,
      createdAt: new Date('2027-06-01'),
    },
  ])
  await db.insert(servers).values({ id: 's1', name: 'Sala', ownerId: 'u1' })
  await db.insert(serverMembers).values({ userId: 'u1', serverId: 's1', role: 'OWNER' })
}

describe('insígnias com símbolo num Postgres de verdade', () => {
  beforeAll(async () => {
    await semear()
    const app = express()
    app.use(express.json())
    app.use('/api/servers', serverBadgesRouter)
    app.use('/api/users', userBadgesRouter)
    servidor = app.listen(0)
    await new Promise<void>((pronto) => servidor.once('listening', () => pronto()))
    base = `http://127.0.0.1:${(servidor.address() as AddressInfo).port}`
  })

  afterAll(() => new Promise<void>((fechado) => servidor.close(() => fechado())))

  it('criar com símbolo válido guarda a chave e responde com icon vazio', async () => {
    const r = await pedir('POST', '/servers/s1/badges', { name: 'Veterana', simbolo: 'coroa', color: '#c9a96e' })
    expect(r.status).toBe(201)
    expect(r.corpo.data).toMatchObject({ name: 'Veterana', icon: '', simbolo: 'coroa' })
    const [guardada] = await db.select().from(badges).where(eq(badges.id, r.corpo.data.id))
    expect(guardada.icon).toBe('coroa')
  })

  it('emoji em icon sem símbolo é recusado com o aviso', async () => {
    const r = await pedir('POST', '/servers/s1/badges', { name: 'Fogo', icon: '🔥' })
    expect(r.status).toBe(400)
    expect(r.corpo).toEqual(AVISO)
  })

  it('símbolo das automáticas é recusado com o aviso', async () => {
    const r = await pedir('POST', '/servers/s1/badges', { name: 'Falso', simbolo: 'robo' })
    expect(r.status).toBe(400)
    expect(r.corpo).toEqual(AVISO)
    expect(await db.select().from(badges)).toHaveLength(1)
  })

  it('o perfil traz a insígnia da constelação e a automática Pioneiro convertidas', async () => {
    const [b] = await db.select().from(badges)
    await db.insert(badgeGrants).values({ badgeId: b.id, userId: 'u1' })
    const r = await pedir('GET', '/users/u1/badges')
    expect(r.corpo.data.server).toEqual([expect.objectContaining({ name: 'Veterana', icon: '', simbolo: 'coroa' })])
    expect(r.corpo.data.global).toEqual([expect.objectContaining({ id: 'pioneer', icon: '', simbolo: 'brilho' })])
  })

  it('o perfil de um bot traz a automática Bot convertida', async () => {
    const r = await pedir('GET', '/users/u2/badges')
    expect(r.corpo.data.global).toEqual([expect.objectContaining({ id: 'bot', icon: '', simbolo: 'robo' })])
  })

  it('a lista da constelação traz as insígnias convertidas', async () => {
    const r = await pedir('GET', '/servers/s1/badges')
    expect(r.corpo.data).toEqual([
      expect.objectContaining({ name: 'Veterana', icon: '', simbolo: 'coroa', grantedUserIds: ['u1'] }),
    ])
  })

  it('a limpeza apaga as de emoji com as concessões, mantém as de chave e roda uma vez só', async () => {
    await db.insert(badges).values([
      { id: 'emoji-1', serverId: 's1', name: 'Fogo', icon: '🔥' },
      { id: 'chave-1', serverId: 's1', name: 'Lua', icon: 'lua' },
    ])
    await db.insert(badgeGrants).values([
      { badgeId: 'emoji-1', userId: 'u1' },
      { badgeId: 'chave-1', userId: 'u1' },
    ])
    await db.execute(sql.raw(LIMPEZA_DAS_INSIGNIAS_DE_EMOJI))
    expect((await db.select().from(badges)).map((b) => b.icon).sort()).toEqual(['coroa', 'lua'])
    expect((await db.select().from(badgeGrants)).map((g) => g.badgeId)).not.toContain('emoji-1')
    expect(await db.select().from(badgeGrants)).toHaveLength(2)
    expect(
      await db.select().from(ajustesDeDados).where(eq(ajustesDeDados.nome, 'insignias-de-emoji-apagadas')),
    ).toHaveLength(1)

    await db.insert(badges).values({ id: 'emoji-2', serverId: 's1', name: 'Estrela', icon: '⭐' })
    await db.execute(sql.raw(LIMPEZA_DAS_INSIGNIAS_DE_EMOJI))
    expect((await db.select().from(badges)).map((b) => b.id)).toContain('emoji-2')
  })
})
