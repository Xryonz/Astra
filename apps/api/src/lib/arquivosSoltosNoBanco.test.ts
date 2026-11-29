import { describe, it, expect, beforeAll, beforeEach, vi } from 'vitest'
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

import { arquivosDaConstelacao, arquivosDoCanal, removerOsSemUso } from './arquivoCompartilhado'
import { db } from '../db'
import { channels, messages, roles, serverEmojis, serverSounds, serverStickers, servers, users } from '../db/schema'

const anexos = (...urls: string[]) => JSON.stringify(urls.map((url) => ({ url, name: 'arquivo' })))

async function semear() {
  await db.insert(users).values({
    id: 'u1',
    email: 'dona@teste.invalid',
    username: 'dona',
    coordinate: 'c-u1',
    displayName: 'Dona',
  })
  await db.insert(servers).values([
    {
      id: 's1',
      name: 'Sai',
      ownerId: 'u1',
      iconUrl: 'https://b/s1-icone.webp',
      iconFullUrl: 'https://b/s1-icone.png',
      bannerUrl: 'https://b/s1-banner.webp',
    },
    { id: 's2', name: 'Fica', ownerId: 'u1', iconUrl: 'https://b/dividido.webp' },
  ])
  const autoria = { serverId: 's1', createdBy: 'u1' }
  await db.insert(serverEmojis).values([
    { id: 'e1', name: 'emoji', url: 'https://b/emoji.webp', ...autoria },
    { id: 'e2', name: 'dividido', url: 'https://b/dividido.webp', ...autoria },
  ])
  await db.insert(serverStickers).values({ id: 'f1', name: 'figurinha', url: 'https://b/figurinha.webp', ...autoria })
  await db.insert(serverSounds).values({ id: 'o1', name: 'som', url: 'https://b/som.ogg', ...autoria })
  await db.insert(roles).values({ id: 'r1', serverId: 's1', name: 'cargo', iconUrl: 'https://b/cargo.webp' })
  await db.insert(channels).values([
    { id: 'ch1', name: 'geral', serverId: 's1' },
    { id: 'ch2', name: 'outro', serverId: 's1' },
    { id: 'ch3', name: 'geral', serverId: 's2' },
  ])
  const autor = { authorId: 'u1', content: 'com anexo' }
  await db.insert(messages).values([
    {
      id: 'm1',
      channelId: 'ch1',
      attachments: JSON.stringify([{ url: 'https://b/anexo.webp', thumbUrl: 'https://b/anexo_t.webp' }]),
      ...autor,
    },
    { id: 'm2', channelId: 'ch2', attachments: anexos('https://b/canal2.webp'), ...autor },
    { id: 'm3', channelId: 'ch3', attachments: anexos('https://b/anexo.webp'), ...autor },
  ])
}

describe('arquivos de canal e de constelação excluídos, num Postgres de verdade', () => {
  beforeAll(semear)
  beforeEach(() => {
    removidas.length = 0
  })

  it('o canal excluído leva os anexos dele', async () => {
    const arquivos = await arquivosDoCanal('ch2')
    await db.delete(channels).where(eq(channels.id, 'ch2'))
    await removerOsSemUso(arquivos)
    expect(removidas).toEqual(['https://b/canal2.webp'])
  })

  it('a constelação excluída leva ícones, banner, emojis, figurinhas, sons, cargos e anexos, menos o que outra usa', async () => {
    const arquivos = await arquivosDaConstelacao('s1')
    await db.delete(servers).where(eq(servers.id, 's1'))
    await removerOsSemUso(arquivos)
    expect([...removidas].sort()).toEqual(
      [
        'https://b/s1-icone.webp',
        'https://b/s1-icone.png',
        'https://b/s1-banner.webp',
        'https://b/emoji.webp',
        'https://b/figurinha.webp',
        'https://b/som.ogg',
        'https://b/cargo.webp',
        'https://b/anexo_t.webp',
      ].sort(),
    )
  })
})
