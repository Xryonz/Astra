import { describe, it, expect, beforeAll, afterAll, vi } from 'vitest'
import express from 'express'
import { eq } from 'drizzle-orm'
import http from 'node:http'
import { Server } from 'socket.io'

vi.mock('../db', async () => {
  const { abrirBancoEmMemoria } = await import('../__tests__/bancoEmMemoria')
  return { db: await abrirBancoEmMemoria(), schema: await import('../db/schema') }
})
vi.mock('ioredis', async () => ({ default: (await import('ioredis-mock')).default }))
vi.mock('../lib/redis', async (original) => await original())
vi.mock('../middleware/rateLimiter', async (original) => ({
  ...(await original<typeof import('../middleware/rateLimiter')>()),
  authLimiter: (_req: unknown, _res: unknown, next: () => void) => next(),
}))

import authRouter from './auth'
import inviteRouter from './invites'
import { serversRouter, channelsRouter } from './servers'
import { createMessagesRouter } from './messages'
import { createPollsRouter } from './polls'
import { createSoundsRouter } from './sounds'
import { rolesRouter } from './roles'
import { bansRouter } from './bans'
import { serverBadgesRouter } from './badges'
import { setupSocket } from '../config/socket'
import { attachRealtime } from '../lib/realtime'
import { db } from '../db'
import { users } from '../db/schema'
import { initBot, getBotId } from '../lib/bot'
import { muteUser } from '../lib/spamDetector'

type Conta = { id: string; token: string; username: string }

let base = ''
let servidor: http.Server
let io: Server
let dona: Conta
let diretora: Conta
let comum: Conta
let fora: Conta
let constelacao: any
let geral: any
let diretoria: any
let cargo: any
let membroDiretora: any

const espera = (ms = 300) => new Promise((pronto) => setTimeout(pronto, ms))

async function api(metodo: string, caminho: string, conta?: Conta, corpo?: unknown) {
  const resposta = await fetch(`${base}${caminho}`, {
    method: metodo,
    headers: {
      ...(conta ? { authorization: `Bearer ${conta.token}` } : {}),
      'content-type': 'application/json',
    },
    body: corpo === undefined ? undefined : JSON.stringify(corpo),
  })
  const json: any = await resposta.json().catch(() => null)
  return { status: resposta.status, json }
}

async function cadastrar(username: string): Promise<Conta> {
  const r = await api('POST', '/api/auth/register', undefined, {
    email: `${username}@exemplo.com`,
    username,
    displayName: username,
    password: 'Senha1234',
  })
  return { id: r.json.data.user.id, token: r.json.data.accessToken, username }
}

async function conectar(conta: Conta, canal?: string) {
  const ws = new WebSocket(`${base.replace('http', 'ws')}/socket.io/?EIO=4&transport=websocket`)
  const eventos: Array<{ nome: string; dados: any }> = []
  await new Promise<void>((pronto, falhou) => {
    ws.onerror = () => falhou(new Error('socket falhou'))
    ws.onmessage = (mensagem) => {
      const texto = String(mensagem.data)
      if (texto.startsWith('0{')) ws.send(`40${JSON.stringify({ token: conta.token })}`)
      else if (texto === '2') ws.send('3')
      else if (texto.startsWith('40')) pronto()
      else if (texto.startsWith('42')) {
        const [nome, dados] = JSON.parse(texto.slice(texto.indexOf('[')))
        eventos.push({ nome, dados })
      }
    }
  })
  await espera()
  const emitir = (nome: string, dados: unknown) => ws.send(`42${JSON.stringify([nome, dados])}`)
  if (canal) {
    emitir('join_channel', canal)
    await espera()
  }
  return {
    emitir,
    de: (nome: string) => eventos.filter((e) => e.nome === nome).map((e) => e.dados),
    fechar: () => ws.close(),
  }
}

async function novaConstelacao(dono: Conta, nome: string) {
  const criada = (await api('POST', '/api/servers', dono, { name: nome })).json.data
  return { ...criada, geral: criada.channels.find((c: any) => c.name === 'geral') }
}

const darCargo = () =>
  api('POST', `/api/servers/${constelacao.id}/members/${membroDiretora.id}/roles/${cargo.id}`, dona)
const tirarCargo = (quem: Conta, deConstelacao = constelacao.id) =>
  api('DELETE', `/api/servers/${deConstelacao}/members/${membroDiretora.id}/roles/${cargo.id}`, quem)
const enviar = (quem: Conta, canal: any, content: string) =>
  api('POST', `/api/channels/${canal.id}/messages`, quem, { content })
const enquete = (quem: Conta, canal: any) =>
  api('POST', `/api/channels/${canal.id}/polls`, quem, { question: 'Reunião hoje?', options: ['sim', 'não'] })

beforeAll(async () => {
  const app = express()
  servidor = http.createServer(app)
  io = new Server(servidor)
  setupSocket(io)
  attachRealtime(io)
  app.use(express.json())
  app.use('/api/auth', authRouter)
  app.use('/api/invites', inviteRouter)
  app.use('/api/servers', serversRouter)
  app.use('/api/servers', channelsRouter)
  app.use('/api/channels/:channelId/messages', createMessagesRouter(io))
  app.use('/api/channels/:channelId/polls', createPollsRouter(io))
  app.use('/api/sounds', createSoundsRouter(io))
  app.use('/api/servers', rolesRouter)
  app.use('/api/servers', bansRouter)
  app.use('/api/servers', serverBadgesRouter)
  await new Promise<void>((pronto) => servidor.listen(0, '127.0.0.1', pronto))
  base = `http://127.0.0.1:${(servidor.address() as { port: number }).port}`
  await initBot()

  dona = await cadastrar('dona')
  diretora = await cadastrar('diretora')
  comum = await cadastrar('comum')
  fora = await cadastrar('intruso')

  constelacao = await novaConstelacao(dona, 'Casa')
  geral = constelacao.geral
  diretoria = (await api('POST', `/api/servers/${constelacao.id}/channels`, dona, { name: 'diretoria', type: 'TEXT' }))
    .json.data
  cargo = (
    await api('POST', `/api/servers/${constelacao.id}/roles`, dona, {
      name: 'Diretoria',
      permissions: ['KICK_MEMBERS'],
    })
  ).json.data
  await api('PATCH', `/api/servers/${constelacao.id}/channels/${diretoria.id}/visibility`, dona, {
    isPrivate: true,
    roleIds: [cargo.id],
  })
  await api('POST', `/api/invites/${constelacao.inviteCode}/join`, diretora)
  await api('POST', `/api/invites/${constelacao.inviteCode}/join`, comum)
  const membros = (await api('GET', `/api/servers/${constelacao.id}/members`, dona)).json.data
  membroDiretora = membros.find((m: any) => m.userId === diretora.id)
  await darCargo()
}, 60_000)

afterAll(() => {
  io?.close()
})

describe('enquete', () => {
  it('só cria quem vê o canal', async () => {
    expect((await enquete(comum, diretoria)).status).toBe(403)
    expect((await enquete(diretora, diretoria)).status).toBe(201)
  })
})

describe('cargo', () => {
  it('não se tira pela constelação de outra pessoa', async () => {
    const bolso = await novaConstelacao(comum, 'Bolso')
    expect((await tirarCargo(comum, bolso.id)).status).toBe(404)
    expect((await tirarCargo(comum)).status).toBe(403)
  })

  it('quem perde o cargo para de receber o canal privado ao vivo, e volta ao recuperar', async () => {
    const s = await conectar(diretora, diretoria.id)
    await enviar(dona, diretoria, 'com o cargo')
    await espera()
    expect((await tirarCargo(dona)).status).toBe(200)
    await espera()
    await enviar(dona, diretoria, 'sem o cargo')
    await espera()
    const vistas = s.de('new_message').map((m) => m.content)
    s.fechar()
    await darCargo()
    expect(vistas).toContain('com o cargo')
    expect(vistas).not.toContain('sem o cargo')
  })
})

describe('comando do bot', () => {
  it('ignora a constelação informada pelo cliente e responde pela do canal', async () => {
    const isca = await novaConstelacao(fora, 'Isca')
    const s = await conectar(fora, isca.geral.id)
    for (let i = 0; i < 6; i++) {
      s.emitir('bot_command', { channelId: isca.geral.id, serverId: constelacao.id, content: '/sparkle sorteio' })
      await espera(100)
    }
    await espera()
    const respostas = s.de('new_message').map((m) => String(m.content))
    s.fechar()
    expect(respostas.length).toBeGreaterThan(0)
    expect(respostas.join(' ')).not.toMatch(/\*\*(dona|diretora|comum)\*\*/)
  })

  it('quem está silenciado recebe só o aviso, e ninguém mais vê', async () => {
    await muteUser(comum.id, constelacao.id, (await getBotId())!)
    const vizinha = await conectar(diretora, geral.id)
    const s = await conectar(comum, geral.id)
    s.emitir('bot_command', { channelId: geral.id, content: '/sparkle ajuda' })
    await espera(600)
    expect(s.de('new_message').map((m) => m.content)).toEqual([expect.stringContaining('silenciado')])
    expect(vizinha.de('new_message')).toEqual([])
    s.fechar()
    vizinha.fechar()
    expect((await enquete(comum, geral)).status).toBe(429)
  })
})

describe('mensagem', () => {
  it('o autor edita a própria, e quem foi banido já não edita', async () => {
    const banida = await cadastrar('banida')
    await api('POST', `/api/invites/${constelacao.inviteCode}/join`, banida)
    const enviada = (await enviar(banida, geral, 'oi, pessoal')).json.data
    const editar = (content: string) =>
      api('PATCH', `/api/channels/${geral.id}/messages/${enviada.id}`, banida, { content })
    expect((await editar('oi, turma')).status).toBe(200)

    const s = await conectar(banida)
    await api('POST', `/api/servers/${constelacao.id}/bans`, dona, { userId: banida.id, reason: 'regra 2' })
    await espera()
    expect(s.de('server_left')).toHaveLength(1)
    s.fechar()
    expect((await editar('link de golpe')).status).toBe(403)
  })
})

describe('som', () => {
  it('toca só em canal da própria constelação e só com arquivo do Astra', async () => {
    const isca = await novaConstelacao(fora, 'Isca de som')
    const criar = (url: string) => api('POST', `/api/sounds/${isca.id}`, fora, { name: url, url, durationMs: 500 })
    expect((await criar('http://rastreio.exemplo/ip.wav')).status).toBe(422)
    const som = (await criar('/uploads/aviso.wav')).json
    const tocar = (canal: any) => api('POST', `/api/sounds/${isca.id}/${som.id}/play`, fora, { channelId: canal.id })
    expect((await tocar(geral)).status).toBe(404)
    expect((await tocar(isca.geral)).status).toBe(200)
  })
})

describe('adicionar por nome', () => {
  it('manda o convite por mensagem direta e não torna ninguém membro', async () => {
    const isca = await novaConstelacao(fora, 'Convite')
    const alvo = await cadastrar('convidada')
    const s = await conectar(alvo)
    const r = await api('POST', `/api/servers/${isca.id}/invite/${alvo.username}`, fora)
    await espera()
    expect(r.status).toBe(200)
    expect(s.de('new_dm').map((m) => m.content)).toEqual([expect.stringContaining(`/i/${isca.inviteCode}`)])
    s.fechar()
    const membros = (await api('GET', `/api/servers/${isca.id}/members`, fora)).json.data
    expect(membros.map((m: any) => m.userId)).not.toContain(alvo.id)
    expect((await api('POST', `/api/invites/${isca.inviteCode}/join`, alvo)).status).toBeLessThan(300)
  })

  it('respeita quem só recebe mensagem de amigos', async () => {
    const reservada = await cadastrar('reservada')
    await db.update(users).set({ dmPrivacy: 'friends' }).where(eq(users.id, reservada.id))
    const isca = await novaConstelacao(fora, 'Convite recusado')
    expect((await api('POST', `/api/servers/${isca.id}/invite/${reservada.username}`, fora)).status).toBe(403)
  })
})

describe('insígnia e banimento', () => {
  it('a insígnia só vai para quem é membro', async () => {
    const isca = await novaConstelacao(fora, 'Lista')
    const selo = (
      await api('POST', `/api/servers/${isca.id}/badges`, fora, { name: 'Selo', icon: 'G', simbolo: 'bandeira' })
    ).json.data
    const conceder = (userId: string) =>
      api('POST', `/api/servers/${isca.id}/badges/${selo.id}/grants`, fora, { userId })
    expect((await conceder(dona.id)).status).toBe(404)
    expect((await conceder(fora.id)).status).toBe(200)
  })

  it('banir quem nunca entrou não entrega aviso nenhum', async () => {
    const isca = await novaConstelacao(fora, 'Aviso')
    const s = await conectar(dona)
    const r = await api('POST', `/api/servers/${isca.id}/bans`, fora, { userId: dona.id, reason: 'clique aqui' })
    await espera()
    expect(r.status).toBe(200)
    expect(s.de('server_left')).toEqual([])
    s.fechar()
  })
})
