import { describe, it, expect, beforeAll, vi } from 'vitest'
import { eq } from 'drizzle-orm'

const h = vi.hoisted(() => {
  const agora = Date.parse('2026-11-28T12:00:00Z')
  const dia = 24 * 60 * 60 * 1000
  const velho = new Date(agora - 8 * dia)
  return {
    agora,
    noBucket: [
      { chave: 'foto-em-uso.webp', tamanho: 10, criadoEm: velho },
      { chave: 'anexo_t.webp', tamanho: 10, criadoEm: velho },
      { chave: 'solta.webp', tamanho: 10, criadoEm: velho },
      { chave: 'outra-solta.webp', tamanho: 10, criadoEm: velho },
      { chave: 'recente.webp', tamanho: 10, criadoEm: new Date(agora - 6 * dia) },
      { chave: 'atividade/123-abc.webp', tamanho: 10, criadoEm: velho },
    ],
    apagadas: [] as string[],
  }
})

vi.mock('../db', async () => {
  const { abrirBancoEmMemoria } = await import('../__tests__/bancoEmMemoria')
  return { db: await abrirBancoEmMemoria(), schema: await import('../db/schema') }
})
vi.mock('./storage', async (importOriginal) => ({
  ...(await importOriginal<typeof import('./storage')>()),
  urlNoBucket: (chave: string) => `https://b/${chave}`,
  arquivosDoBucket: async function* () {
    yield* h.noBucket
  },
  apagarDoBucket: async (chave: string) => {
    h.apagadas.push(chave)
  },
}))

import { acharOrfas, apagarOrfas, motivoParaRecusar } from './fotosOrfas'
import { db } from '../db'
import { channels, messages, servers, users } from '../db/schema'

async function semear() {
  await db.insert(users).values({
    id: 'u1',
    email: 'dona@teste.invalid',
    username: 'dona',
    coordinate: 'c-u1',
    displayName: 'Dona',
    avatarUrl: 'https://b/foto-em-uso.webp',
  })
  await db.insert(servers).values({ id: 's1', name: 'Sala', ownerId: 'u1' })
  await db.insert(channels).values({ id: 'ch1', name: 'geral', serverId: 's1' })
  await db.insert(messages).values({
    id: 'm1',
    content: 'com anexo',
    authorId: 'u1',
    channelId: 'ch1',
    attachments: JSON.stringify([{ url: 'https://b/anexo.webp', thumbUrl: 'https://b/anexo_t.webp' }]),
  })
}

describe('limpeza das fotos órfãs num Postgres de verdade', () => {
  beforeAll(semear)

  it('lista só o arquivo com mais de 7 dias que nada usa, fora da pasta das artes de atividade', async () => {
    const { orfas, vistos } = await acharOrfas(h.agora)
    expect(vistos).toBe(6)
    expect(orfas.map((orfa) => orfa.chave)).toEqual(['solta.webp', 'outra-solta.webp'])
  })

  it('na hora de apagar confere de novo e deixa o arquivo que voltou a ter uso', async () => {
    const { orfas } = await acharOrfas(h.agora)
    await db.update(users).set({ bannerUrl: 'https://b/solta.webp' }).where(eq(users.id, 'u1'))
    expect(await apagarOrfas(orfas, h.agora)).toEqual({ apagadas: 1, mantidas: 1 })
    expect(h.apagadas).toEqual(['outra-solta.webp'])
  })
})

describe('ambiente da limpeza', () => {
  it('recusa sem bucket e com o banco desta máquina', () => {
    expect(motivoParaRecusar('postgres://u@db.exemplo.invalid/x', 'local')).not.toBeNull()
    expect(motivoParaRecusar('postgres://u@localhost:5432/x', 's3')).not.toBeNull()
    expect(motivoParaRecusar('postgres://u@db.exemplo.invalid/x', 's3')).toBeNull()
  })
})
