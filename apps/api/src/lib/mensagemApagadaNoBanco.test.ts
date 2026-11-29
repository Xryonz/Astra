import { describe, it, expect, beforeAll, vi } from 'vitest'
import { eq } from 'drizzle-orm'

const removidas = vi.hoisted(() => [] as string[])

vi.mock('../db', async () => {
  const { abrirBancoEmMemoria } = await import('../__tests__/bancoEmMemoria')
  return { db: await abrirBancoEmMemoria(), schema: await import('../db/schema') }
})
vi.mock('./storage', async (importOriginal) => ({
  ...(await importOriginal<typeof import('./storage')>()),
  removeAttachment: async (url: string) => {
    removidas.push(url)
  },
}))

import { apagarEfemerasVencidas, esvaziarApagadas } from './retentionWorker'
import { db } from '../db'
import { channels, directMessages, dmConversations, messages, notifications, servers, users } from '../db/schema'

const anexos = (...urls: string[]) => JSON.stringify(urls.map((url) => ({ url, name: 'arquivo' })))
const aviso = (messageId: string, preview: string) => JSON.stringify({ messageId, authorName: 'Pessoa', preview })

async function semear() {
  const passado = new Date(Date.now() - 60_000)
  await db.insert(users).values([
    { id: 'u1', email: 'pessoa@teste.invalid', username: 'pessoa', coordinate: 'c-u1', displayName: 'Pessoa' },
    { id: 'u2', email: 'outra@teste.invalid', username: 'outra', coordinate: 'c-u2', displayName: 'Outra' },
  ])
  await db.insert(servers).values({ id: 's1', name: 'Sala', ownerId: 'u1' })
  await db.insert(channels).values({ id: 'ch1', name: 'geral', serverId: 's1' })
  await db.insert(messages).values([
    { id: 'm-viva', content: 'continua', authorId: 'u1', channelId: 'ch1', attachments: anexos('https://b/viva.webp') },
    {
      id: 'm-apagada',
      content: 'segredo',
      authorId: 'u1',
      channelId: 'ch1',
      attachments: JSON.stringify([{ url: 'https://b/apagada.webp', thumbUrl: 'https://b/apagada_t.webp' }]),
      mentions: 'u2',
      poll: '{"pergunta":"qual?"}',
      deletedAt: new Date(),
    },
    {
      id: 'm-dividida',
      content: 'mesmo arquivo da viva',
      authorId: 'u1',
      channelId: 'ch1',
      attachments: anexos('https://b/viva.webp'),
      deletedAt: new Date(),
    },
    {
      id: 'm-efemera',
      content: 'some no prazo',
      authorId: 'u1',
      channelId: 'ch1',
      attachments: anexos('https://b/efemera-canal.webp'),
      expiresAt: passado,
    },
  ])
  await db.insert(dmConversations).values({ id: 'c1', userAId: 'u1', userBId: 'u2' })
  const sussurro = { senderId: 'u1', receiverId: 'u2', conversationId: 'c1' }
  await db.insert(directMessages).values([
    { id: 'd-vivo', content: 'oi', ...sussurro },
    {
      id: 'd-apagado',
      content: 'segredo do sussurro',
      attachments: anexos('https://b/sussurro.webp'),
      deletedAt: new Date(),
      ...sussurro,
    },
    {
      id: 'd-efemero',
      content: 'efêmero',
      attachments: anexos('https://b/efemero.webp'),
      expiresAt: passado,
      ...sussurro,
    },
  ])
  await db.insert(notifications).values([
    { id: 'n-apagada', userId: 'u2', type: 'mention', payload: aviso('m-apagada', 'segredo') },
    { id: 'n-efemero', userId: 'u2', type: 'dm', payload: aviso('d-efemero', 'efêmero') },
    { id: 'n-viva', userId: 'u2', type: 'mention', payload: aviso('m-viva', 'continua') },
  ])
}

async function previa(id: string): Promise<string> {
  const [linha] = await db.select().from(notifications).where(eq(notifications.id, id))
  return JSON.parse(linha.payload).preview
}

describe('mensagem apagada num Postgres de verdade', () => {
  beforeAll(semear)

  it('esvazia só a mensagem apagada, que fica como marca, e deixa a viva igual', async () => {
    expect(await esvaziarApagadas()).toBe(3)
    const [apagada] = await db.select().from(messages).where(eq(messages.id, 'm-apagada'))
    expect(apagada).toMatchObject({ content: '', attachments: '[]', mentions: '', poll: null })
    expect(apagada.deletedAt).not.toBeNull()
    const [viva] = await db.select().from(messages).where(eq(messages.id, 'm-viva'))
    expect(viva).toMatchObject({ content: 'continua', attachments: anexos('https://b/viva.webp') })
    const [sussurro] = await db.select().from(directMessages).where(eq(directMessages.id, 'd-apagado'))
    expect(sussurro).toMatchObject({ content: '', attachments: '[]' })
  })

  it('tira do bucket os arquivos da apagada, menos o que a mensagem viva também usa', () => {
    expect([...removidas].sort()).toEqual(
      ['https://b/apagada.webp', 'https://b/apagada_t.webp', 'https://b/sussurro.webp'].sort(),
    )
  })

  it('apaga a prévia do aviso que citava a apagada e deixa a do aviso da viva', async () => {
    expect(await previa('n-apagada')).toBe('')
    expect(await previa('n-viva')).toBe('continua')
  })

  it('na passada seguinte não há o que esvaziar', async () => {
    expect(await esvaziarApagadas()).toBe(0)
  })

  it('a efêmera vencida sai do banco no canal e no sussurro, com o arquivo e a prévia', async () => {
    removidas.length = 0
    expect(await apagarEfemerasVencidas()).toBe(2)
    expect(await db.select().from(messages).where(eq(messages.id, 'm-efemera'))).toEqual([])
    const sussurros = await db.select({ id: directMessages.id }).from(directMessages)
    expect(sussurros.map((linha) => linha.id).sort()).toEqual(['d-apagado', 'd-vivo'])
    expect([...removidas].sort()).toEqual(['https://b/efemera-canal.webp', 'https://b/efemero.webp'])
    expect(await previa('n-efemero')).toBe('')
  })
})
