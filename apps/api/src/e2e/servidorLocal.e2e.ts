import { describe, it, vi } from 'vitest'
import express from 'express'
import fs from 'node:fs'
import http from 'node:http'
import path from 'node:path'
import jwt from 'jsonwebtoken'
import { Server } from 'socket.io'

vi.hoisted(() => {
  process.env.S3_ENDPOINT = ''
  process.env.R2_ACCOUNT_ID = ''
})

vi.mock('../db', async () => {
  const { abrirBancoEmMemoria } = await import('../__tests__/bancoEmMemoria')
  return { db: await abrirBancoEmMemoria(), schema: await import('../db/schema') }
})
vi.mock('../lib/redis', async () => {
  const { default: RedisMock } = await import('ioredis-mock')
  const redis = new RedisMock()
  const chaveDaPresenca = (id: string) => `presence:user:${id}`
  return {
    redis,
    presenceKeys: { user: chaveDaPresenca },
    vozKeys: {
      membro: (channelId: string, userId: string) => `voz:${channelId}:${userId}`,
      daSala: (channelId: string) => `voz:${channelId}:*`,
    },
    VOZ_TTL_SEGUNDOS: 60,
    getUserStatus: async (id: string) => (await redis.get(chaveDaPresenca(id))) ?? null,
    isTokenBlacklisted: async () => false,
    blacklistToken: async () => {},
    isSessaoEncerrada: async () => false,
    encerrarSessao: async () => {},
    setUserOnline: async () => {},
    setUserOffline: async () => {},
    refreshPresence: async () => {},
    clearUserActivity: async () => {},
  }
})
vi.mock('../lib/anexosPerdidos', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/anexosPerdidos')>()),
  semAnexosPerdidos: <T>(anexos: T[]) => anexos,
}))
vi.mock('../lib/sessoes', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/sessoes')>()),
  encerrarAoVivo: async () => {},
}))
vi.mock('../middleware/rateLimiter', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../middleware/rateLimiter')>()),
  authLimiter: (_req: unknown, _res: unknown, next: () => void) => next(),
}))
vi.mock('../lib/jwt', async (importOriginal) => {
  const real = await importOriginal<typeof import('../lib/jwt')>()
  const { env } = await import('../lib/env')
  return {
    ...real,
    generateAccessToken: (userId: string, sessaoId: string) => {
      const jti = crypto.randomUUID()
      const token = jwt.sign({ userId, jti, sid: sessaoId }, env.JWT_ACCESS_SECRET, { expiresIn: 2 })
      return { token, jti }
    },
  }
})

import authRouter from '../routes/auth'
import { serversRouter } from '../routes/servers'
import profileRouter from '../routes/profile'
import voiceRouter from '../routes/voice'
import friendsRouter from '../routes/friends'
import inviteRouter from '../routes/invites'
import { createMessagesRouter } from '../routes/messages'
import { createDMRouter } from '../routes/dm'
import { createReadsRouter } from '../routes/reads'
import uploadRouter from '../routes/upload'
import searchRouter from '../routes/search'
import gifRouter from '../routes/gif'
import { stickersRouter } from '../routes/stickers'
import { sanitizeInputs } from '../middleware/sanitize'
import { db } from '../db'
import {
  servers,
  serverMembers,
  channels,
  channelCategories,
  messages,
  users,
  dmConversations,
  directMessages,
} from '../db/schema'
import { getOrCreateConversation } from '../lib/dmCore'
import { eq } from 'drizzle-orm'
import { BOT_USERNAME } from '../lib/bot'
import { redis } from '../lib/redis'
import { setupSocket } from '../config/socket'
import { attachRealtime, presenceChanged } from '../lib/realtime'

const PORTA = 39871
const PARADA = process.env.PARAR_EM ?? ''

const IMAGENS_DO_E2E: Record<string, { tipo: string; bytes: Buffer }> = {
  'e2e.png': {
    tipo: 'image/png',
    bytes: Buffer.from(
      'iVBORw0KGgoAAAANSUhEUgAAABAAAAAMCAIAAADkharWAAAAF0lEQVR4nGOIqjhBEmIY1TAaSiewhgEA6WwzkAWKOKsAAAAASUVORK5CYII=',
      'base64',
    ),
  },
  'e2e.gif': {
    tipo: 'image/gif',
    bytes: Buffer.from('R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7', 'base64'),
  },
}

async function cadastrar(email: string, username: string, displayName: string) {
  const resposta = await fetch(`http://127.0.0.1:${PORTA}/api/auth/register`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ email, username, displayName, password: 'Senha1234' }),
  })
  const corpo = (await resposta.json()) as { data: { user: { id: string } } }
  console.log('cadastro', username, resposta.status)
  return corpo.data.user.id
}

describe('servidor local para o app Flutter', () => {
  it('fica no ar ate o arquivo de parada existir', async () => {
    const app = express()
    app.use(express.json())
    app.use(sanitizeInputs)
    app.use('/api/auth', authRouter)
    app.use('/api/servers', serversRouter)
    app.use('/api/profile', profileRouter)
    app.use('/api/voice', voiceRouter)
    app.use('/api/friends', friendsRouter)
    app.use('/api/invites', inviteRouter)
    app.use('/api/upload', uploadRouter)
    app.use('/api/search', searchRouter)
    app.use('/api/gif', gifRouter)
    app.use('/api/stickers', stickersRouter)
    app.get('/arquivos/:nome', (req, res) => {
      const imagem = IMAGENS_DO_E2E[req.params.nome]
      if (!imagem) {
        res.status(404).end()
        return
      }
      res.type(imagem.tipo).send(imagem.bytes)
    })
    app.use('/uploads', express.static(path.resolve(process.cwd(), 'uploads')))
    const servidor = http.createServer(app)
    const io = new Server(servidor, { perMessageDeflate: false, pingTimeout: 20_000, pingInterval: 25_000 })
    setupSocket(io)
    attachRealtime(io)
    app.use('/api/channels/:channelId/messages', createMessagesRouter(io))
    app.use('/api/dm', createDMRouter(io))
    app.use('/api', createReadsRouter())
    servidor.listen(PORTA, '127.0.0.1')
    await new Promise<void>((pronto) => servidor.once('listening', () => pronto()))

    await db.insert(users).values({
      email: 'bot@astra.local',
      username: BOT_USERNAME,
      coordinate: 'bot-coordenada',
      displayName: 'Astra',
      isBot: true,
    })
    const pessoa = await cadastrar('pessoa@exemplo.com', 'pessoa', 'Pessoa de Teste')
    const outra = await cadastrar('outra@exemplo.com', 'outra', 'Outra Pessoa')
    const terceira = await cadastrar('terceira@exemplo.com', 'terceira', 'Terceira Pessoa')

    const [orbita] = await db
      .insert(servers)
      .values({ name: 'Órbita', ownerId: pessoa, createdAt: new Date(Date.now() - 60_000) })
      .returning()
    await db.insert(serverMembers).values([
      { userId: pessoa, serverId: orbita.id, role: 'OWNER' },
      { userId: outra, serverId: orbita.id, role: 'MEMBER' },
      { userId: terceira, serverId: orbita.id, role: 'MEMBER' },
    ])
    const [conversas] = await db
      .insert(channelCategories)
      .values({ name: 'Conversas', serverId: orbita.id, position: 1 })
      .returning()
    const [encontros] = await db
      .insert(channelCategories)
      .values({ name: 'Encontros', serverId: orbita.id, position: 0 })
      .returning()
    const canais = await db
      .insert(channels)
      .values([
        { name: 'avisos', type: 'TEXT', serverId: orbita.id, categoryId: conversas.id, position: 1 },
        { name: 'geral', type: 'TEXT', serverId: orbita.id, position: 0 },
        { name: 'Sala de estar', type: 'VOICE', serverId: orbita.id, categoryId: encontros.id, position: 0 },
        { name: 'papo', type: 'TEXT', serverId: orbita.id, categoryId: conversas.id, position: 0 },
      ])
      .returning()
    const geral = canais.find((c) => c.name === 'geral')!
    const agora = Date.now()
    await db.insert(messages).values([
      { content: 'bom dia', authorId: pessoa, channelId: geral.id, createdAt: new Date(agora - 180_000) },
      { content: 'oi, tudo bem?', authorId: outra, channelId: geral.id, createdAt: new Date(agora - 120_000) },
      { content: 'tudo', authorId: pessoa, channelId: geral.id, createdAt: new Date(agora - 60_000) },
    ])

    const avisos = canais.find((c) => c.name === 'avisos')!
    await db.insert(messages).values(
      Array.from({ length: 70 }, (_, i) => ({
        content: `aviso ${i}`,
        authorId: pessoa,
        channelId: avisos.id,
        createdAt: new Date(agora - 10_000_000 + i * 1000),
      })),
    )

    const comOutra = await getOrCreateConversation(pessoa, outra)
    await db.insert(directMessages).values([
      {
        content: 'oi, você aí?',
        senderId: outra,
        receiverId: pessoa,
        conversationId: comOutra.id,
        createdAt: new Date(agora - 120_000),
      },
      {
        content: 'estou sim',
        senderId: pessoa,
        receiverId: outra,
        conversationId: comOutra.id,
        createdAt: new Date(agora - 60_000),
      },
    ])
    const historicoLongo = Number(process.env.ASTRA_DM_HISTORICO ?? 0)
    const trechos = [
      'bom dia',
      'combinado então',
      'vou olhar isso hoje à noite e te falo',
      'chegou aqui, obrigado',
      'pode ser amanhã?',
    ]
    for (let inicio = 0; inicio < historicoLongo; inicio += 500) {
      await db.insert(directMessages).values(
        Array.from({ length: Math.min(500, historicoLongo - inicio) }, (_, j) => {
          const i = inicio + j
          const remetente = i % 2 === 0 ? pessoa : outra
          return {
            content: `${trechos[i % trechos.length]} ${i}`,
            senderId: remetente,
            receiverId: remetente === pessoa ? outra : pessoa,
            conversationId: comOutra.id,
            createdAt: new Date(agora - 600_000 - (historicoLongo - i) * 420_000),
          }
        }),
      )
    }
    const comTerceira = await getOrCreateConversation(pessoa, terceira)
    await db.insert(directMessages).values({
      content: 'uma conversa mais antiga',
      senderId: terceira,
      receiverId: pessoa,
      conversationId: comTerceira.id,
      createdAt: new Date(agora - 7_200_000),
    })
    await db
      .update(dmConversations)
      .set({ updatedAt: new Date(agora - 7_200_000) })
      .where(eq(dmConversations.id, comTerceira.id))

    const [fechada] = await db.insert(servers).values({ name: 'fechada', ownerId: outra }).returning()
    await db.insert(serverMembers).values({ userId: outra, serverId: fechada.id, role: 'OWNER' })
    await db
      .insert(channels)
      .values({ id: 'canal-fechado', name: 'reservado', type: 'TEXT', serverId: fechada.id, position: 0 })

    const [sala] = await db.insert(servers).values({ name: 'sala dos três', ownerId: pessoa }).returning()
    await db.insert(serverMembers).values({ userId: pessoa, serverId: sala.id, role: 'OWNER' })

    await redis.set(`presence:user:${outra}`, 'ONLINE')

    const mudarPresencaDaOutra = async (estado: string, avisar: boolean) => {
      if (estado === 'OFFLINE') await redis.del(`presence:user:${outra}`)
      else await redis.set(`presence:user:${outra}`, estado)
      if (avisar) await presenceChanged(outra, estado)
    }
    const lerGatilho = (arquivo: string) => {
      const estado = fs.readFileSync(arquivo, 'utf8').trim()
      fs.unlinkSync(arquivo)
      return estado
    }

    if (PARADA) fs.writeFileSync(`${PARADA}.pronto`, '')
    await new Promise<void>((fim) => {
      const vigia = setInterval(() => {
        if (PARADA && fs.existsSync(`${PARADA}.derrubar`)) {
          fs.unlinkSync(`${PARADA}.derrubar`)
          io.disconnectSockets(true)
        }
        if (PARADA && fs.existsSync(`${PARADA}.presenca`)) {
          void mudarPresencaDaOutra(lerGatilho(`${PARADA}.presenca`), true)
        }
        if (PARADA && fs.existsSync(`${PARADA}.presenca.calada`)) {
          void mudarPresencaDaOutra(lerGatilho(`${PARADA}.presenca.calada`), false)
        }
        if (PARADA && fs.existsSync(PARADA)) {
          clearInterval(vigia)
          fim()
        }
      }, 500)
    })
    await io.close()
  }, 3_600_000)
})
