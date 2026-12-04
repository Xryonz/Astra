import { describe, it, expect, beforeAll, beforeEach, vi } from 'vitest'
import type { Server } from 'socket.io'

vi.mock('../db', async () => {
  const { abrirBancoEmMemoria } = await import('../__tests__/bancoEmMemoria')
  return { db: await abrirBancoEmMemoria(), schema: await import('../db/schema') }
})
vi.mock('./notifications', () => ({
  notify: vi.fn(async () => ({ notificationId: null, pushed: false })),
  resumoDaMensagem: (conteudo: string) => conteudo,
}))

import { avisarSobreMensagemDeCanal, type CanalDoAviso, type AutorDoAviso } from './avisarMensagemDeCanal'
import { notify } from './notifications'
import { db } from '../db'
import { channelNotifPrefs, channels, serverMembers, servers, users } from '../db/schema'

const AUTORA: AutorDoAviso = { id: 'u1', username: 'dona', displayName: 'Dona', avatarUrl: null }

const CANAL_PUBLICO: CanalDoAviso = {
  channelId: 'c1',
  channelName: 'geral',
  serverId: 's1',
  serverName: 'Sala',
  isPrivate: false,
  ownerId: 'u1',
}

const CANAL_PRIVADO: CanalDoAviso = { ...CANAL_PUBLICO, channelId: 'c2', channelName: 'cofre', isPrivate: true }

function io() {
  const emitidos: { sala: string; evento: string }[] = []
  const falso = {
    to: (sala: string) => ({ emit: (evento: string) => void emitidos.push({ sala, evento }) }),
  } as unknown as Server
  return { falso, emitidos }
}

function enviar(canal: CanalDoAviso, mencionados: string[], falso: Server) {
  return avisarSobreMensagemDeCanal(falso, {
    canal,
    autor: AUTORA,
    mensagem: { id: 'm1', createdAt: new Date('2026-12-04T12:00:00Z') },
    conteudo: 'oi pessoal',
    quantosAnexos: 0,
    mencionados,
  })
}

const IDS = ['u1', 'u2', 'u3', 'u4', 'u5']

beforeAll(async () => {
  await db.insert(users).values(
    IDS.map((id) => ({
      id,
      email: `${id}@teste.invalid`,
      username: `nome_${id}`,
      coordinate: `c-${id}`,
      displayName: `Pessoa ${id}`,
    })),
  )
  await db.insert(servers).values({ id: 's1', name: 'Sala', ownerId: 'u1' })
  await db.insert(serverMembers).values(IDS.map((userId) => ({ userId, serverId: 's1' })))
  await db.insert(channels).values([
    { id: 'c1', name: 'geral', serverId: 's1' },
    { id: 'c2', name: 'cofre', serverId: 's1', isPrivate: true },
  ])
  await db.insert(channelNotifPrefs).values([
    { userId: 'u3', channelId: 'c1', mode: 'mute' },
    { userId: 'u4', channelId: 'c1', mode: 'mentions' },
  ])
})

beforeEach(() => {
  vi.mocked(notify).mockClear()
})

describe('avisarSobreMensagemDeCanal', () => {
  it('avisa quem vê o canal e respeita silenciar e só menções', async () => {
    const { falso, emitidos } = io()
    await enviar(CANAL_PUBLICO, [], falso)
    const salas = emitidos.filter((e) => e.evento === 'channel_activity').map((e) => e.sala)
    expect(salas.sort()).toEqual(['user:u2', 'user:u5'])
    expect(notify).not.toHaveBeenCalled()
  })

  it('menção vira notificação com push para quem foi citado', async () => {
    const { falso } = io()
    await enviar(CANAL_PUBLICO, ['u5', 'u4'], falso)
    const chamadas = vi.mocked(notify).mock.calls.map(([opcoes]) => opcoes)
    expect(chamadas.map((c) => c.userId).sort()).toEqual(['u4', 'u5'])
    expect(chamadas[0].type).toBe('mention')
    expect(chamadas[0].push?.title).toBe('Dona mencionou você em #geral')
  })

  it('quem silenciou o canal não recebe nem a menção', async () => {
    const { falso, emitidos } = io()
    await enviar(CANAL_PUBLICO, ['u3'], falso)
    expect(emitidos.some((e) => e.sala === 'user:u3')).toBe(false)
    expect(notify).not.toHaveBeenCalled()
  })

  it('menção a quem não enxerga o canal privado não vaza o trecho', async () => {
    const { falso, emitidos } = io()
    await enviar(CANAL_PRIVADO, ['u2'], falso)
    expect(emitidos).toEqual([])
    expect(notify).not.toHaveBeenCalled()
  })
})
