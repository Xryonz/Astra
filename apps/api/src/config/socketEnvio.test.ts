import { describe, it, expect, vi, beforeEach } from 'vitest'
import type { Server, Socket } from 'socket.io'
import { setupSocket, userSockets } from './socket'
import { avisarSobreMensagemDeCanal } from '../lib/avisarMensagemDeCanal'
import { trackMessage } from '../lib/spamDetector'

const h = vi.hoisted(() => ({ linhas: [] as unknown[], inseridos: [] as unknown[] }))

vi.mock('../lib/redis', () => ({
  redis: {},
  vozKeys: { membro: () => 'voz' },
  VOZ_TTL_SEGUNDOS: 60,
  isTokenBlacklisted: async () => false,
  isSessaoEncerrada: async () => false,
  setUserOnline: async () => {},
  setUserOffline: async () => {},
  refreshPresence: async () => {},
  setUserActivity: async () => null,
  clearUserActivity: async () => {},
}))

vi.mock('../db', () => {
  const cadeia = (): Record<string, unknown> => {
    const c: Record<string, unknown> = {
      from: () => c,
      innerJoin: () => c,
      where: () => c,
      limit: async () => h.linhas,
      then: (resolver: (linhas: unknown[]) => unknown) => resolver(h.linhas),
    }
    return c
  }
  return {
    db: {
      select: cadeia,
      insert: () => ({
        values: (valores: object) => {
          h.inseridos.push(valores)
          return { returning: async () => [{ id: 'm1', createdAt: new Date(), ...valores }] }
        },
      }),
    },
  }
})

vi.mock('../db/prepared', () => ({
  selectAuthorById: {
    execute: async () => [{ id: 'u1', username: 'dona', displayName: 'Dona', avatarUrl: null, displayFont: null }],
  },
  selectMemberColor: { execute: async () => [{ nameColor: null }] },
}))
vi.mock('../lib/notifications', () => ({ notify: vi.fn(), resumoDaMensagem: vi.fn() }))
vi.mock('../lib/spamDetector', () => ({
  trackMessage: vi.fn(async () => ({ spamDetected: false, messageCount: 1 })),
  isUserMuted: vi.fn(async () => false),
  muteUser: vi.fn(),
  getMuteExpiry: vi.fn(),
}))
vi.mock('../lib/bot', () => ({
  getBotId: vi.fn(),
  askBot: vi.fn(),
  handleBotCommand: vi.fn(),
  prefixoUsado: vi.fn(),
  semPrefixo: vi.fn(),
  sincronizaPersona: vi.fn(),
}))
vi.mock('../lib/botSussurro', () => ({ responderNoSussurro: vi.fn() }))
vi.mock('../lib/mentions', () => ({ parseMentions: vi.fn(async () => ['u9']) }))
vi.mock('../lib/xp', () => ({ xpPorMensagem: vi.fn(async () => null) }))
vi.mock('../lib/botAvisos', () => ({ comemorarNivel: vi.fn() }))
vi.mock('../lib/missoes', () => ({ eventoDeMissao: vi.fn() }))
vi.mock('../lib/blocks', () => ({ haBloqueio: vi.fn(async () => false) }))
vi.mock('../lib/botScope', () => ({ botNaOrbita: vi.fn() }))
vi.mock('../lib/dmCalls', () => ({ registrarChamadasDeSussurro: () => {} }))
vi.mock('../lib/realtime', () => ({ entregarSussurro: vi.fn() }))
vi.mock('../lib/quemMeVe', () => ({ salasQueMeVeem: async () => null }))
vi.mock('../lib/permissions', () => ({ membrosQueVeemCanal: vi.fn(), userCanSeeChannel: vi.fn(async () => true) }))
vi.mock('../lib/fichaDoCanal', () => ({ fichaDoCanal: vi.fn() }))
vi.mock('../lib/avisarMensagemDeCanal', () => ({ avisarSobreMensagemDeCanal: vi.fn(async () => {}) }))

type Ouvinte = (...args: unknown[]) => unknown

function conectar() {
  const ouvintes = new Map<string, Ouvinte>()
  const semNinguem = { emit: () => {} }
  const socket = {
    id: 'sock-1',
    data: { userId: 'u1', status: 'ONLINE', username: 'dona' },
    disconnected: false,
    disconnect: vi.fn(),
    rooms: new Set<string>(),
    on: (evento: string, ouvinte: Ouvinte) => void ouvintes.set(evento, ouvinte),
    join: () => {},
    to: () => semNinguem,
    broadcast: { emit: () => {}, to: () => semNinguem },
  }
  let aoConectar: ((s: Socket) => void) | undefined
  const io = {
    use: () => {},
    on: (evento: string, ouvinte: (s: Socket) => void) => {
      if (evento === 'connection') aoConectar = ouvinte
    },
    to: () => ({ emit: () => {} }),
  }
  setupSocket(io as unknown as Server)
  aoConectar?.(socket as unknown as Socket)
  return { io, ouvintes }
}

describe('envio rapido pelo socket', () => {
  beforeEach(() => {
    userSockets.clear()
    h.inseridos.length = 0
    vi.mocked(avisarSobreMensagemDeCanal).mockClear()
    vi.mocked(trackMessage).mockClear()
  })

  it('mensagem de canal com menção passa pelo aviso compartilhado', async () => {
    h.linhas = [{ id: 'c1', name: 'geral', serverId: 's1', serverName: 'Sala', isPrivate: false, ownerId: 'u1' }]
    const { io, ouvintes } = conectar()
    const resposta = vi.fn()

    await ouvintes.get('fast_send_text')?.({ channelId: 'c1', content: 'oi @pessoa' }, resposta)

    expect(resposta).toHaveBeenCalledWith(expect.objectContaining({ ok: true }))
    await vi.waitFor(() =>
      expect(avisarSobreMensagemDeCanal).toHaveBeenCalledWith(
        io,
        expect.objectContaining({ conteudo: 'oi @pessoa', mencionados: ['u9'], quantosAnexos: 0 }),
      ),
    )
  })

  it('sussurro acima do limite de ritmo é recusado antes de gravar', async () => {
    h.linhas = [{ id: 'd1', userAId: 'u1', userBId: 'u2' }]
    vi.mocked(trackMessage).mockResolvedValueOnce({ spamDetected: true, messageCount: 16 })
    const { ouvintes } = conectar()
    const resposta = vi.fn()

    await ouvintes.get('fast_send_dm')?.({ conversationId: 'd1', content: 'oi' }, resposta)

    expect(resposta).toHaveBeenCalledWith({ ok: false, error: 'Você está enviando mensagens rápido demais.' })
    expect(h.inseridos).toEqual([])
  })
})
