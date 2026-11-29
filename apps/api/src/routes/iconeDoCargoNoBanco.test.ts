import { describe, it, expect, beforeAll, afterAll, vi } from 'vitest'
import express from 'express'
import type { Server } from 'node:http'
import type { AddressInfo } from 'node:net'

const h = vi.hoisted(() => ({
  removidas: [] as string[],
  persistir: [] as unknown[][],
}))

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
vi.mock('../lib/membros', () => ({ cargosDoServidorMudaram: vi.fn(), cargosDoMembroMudaram: vi.fn() }))
vi.mock('../lib/storage', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/storage')>()),
  persistImagemDeExibicao: async (...argumentos: unknown[]) => {
    h.persistir.push(argumentos)
    return { url: argumentos[0] ?? null, original: null }
  },
  removeAttachment: async (url: string) => {
    h.removidas.push(url)
  },
}))

import { rolesRouter } from './roles'
import { db } from '../db'
import { roles, serverMembers, servers, users } from '../db/schema'

let servidor: Server
let base = ''

async function pedir(metodo: 'POST' | 'PATCH' | 'DELETE', caminho: string, corpo?: unknown) {
  const resposta = await fetch(`${base}/api/servers/s1${caminho}`, {
    method: metodo,
    headers: { 'Content-Type': 'application/json' },
    body: corpo === undefined ? undefined : JSON.stringify(corpo),
  })
  return resposta.status
}

async function semear() {
  await db.insert(users).values({
    id: 'u1',
    email: 'dona@teste.invalid',
    username: 'dona',
    coordinate: 'c-u1',
    displayName: 'Dona',
  })
  await db.insert(servers).values({ id: 's1', name: 'Sala', ownerId: 'u1' })
  await db.insert(serverMembers).values({ userId: 'u1', serverId: 's1', role: 'OWNER' })
  await db.insert(roles).values([
    { id: 'r1', serverId: 's1', name: 'troca', iconUrl: 'https://b/velho.webp' },
    { id: 'r2', serverId: 's1', name: 'divide', iconUrl: 'https://b/dividido.webp' },
    { id: 'r3', serverId: 's1', name: 'também divide', iconUrl: 'https://b/dividido.webp' },
  ])
}

describe('ícone de cargo num Postgres de verdade', () => {
  beforeAll(async () => {
    await semear()
    const app = express()
    app.use(express.json())
    app.use('/api/servers', rolesRouter)
    servidor = app.listen(0)
    await new Promise<void>((pronto) => servidor.once('listening', () => pronto()))
    base = `http://127.0.0.1:${(servidor.address() as AddressInfo).port}`
  })

  afterAll(() => new Promise<void>((fechado) => servidor.close(() => fechado())))

  it('trocar o ícone tira o antigo do bucket', async () => {
    expect(await pedir('PATCH', '/roles/r1', { iconUrl: 'https://b/novo.webp' })).toBe(200)
    expect(h.removidas).toEqual(['https://b/velho.webp'])
  })

  it('o ícone novo é guardado sem a cópia original', async () => {
    expect(h.persistir[h.persistir.length - 1]).toEqual(['https://b/novo.webp', 256, false])
  })

  it('apagar um cargo deixa o ícone que outro cargo ainda usa, e o último leva o ícone junto', async () => {
    h.removidas.length = 0
    expect(await pedir('DELETE', '/roles/r2')).toBe(200)
    expect(h.removidas).toEqual([])
    expect(await pedir('DELETE', '/roles/r3')).toBe(200)
    expect(h.removidas).toEqual(['https://b/dividido.webp'])
  })
})
