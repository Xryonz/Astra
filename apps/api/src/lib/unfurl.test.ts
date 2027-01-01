import { describe, it, expect, vi } from 'vitest'
import http from 'node:http'
import zlib from 'node:zlib'
import { lookup } from 'node:dns'

const rede = vi.hoisted(() => ({ aceitaEstaMaquina: false }))

vi.mock('./redis', () => ({ redis: { get: async () => null, set: async () => 'OK' } }))
vi.mock('./enderecoSeguro', async (original) => {
  const real = await original<typeof import('./enderecoSeguro')>()
  const resolver: typeof real.resolverSoPublico = (host, opcoes, retorno) =>
    rede.aceitaEstaMaquina ? lookup(host, opcoes, retorno) : real.resolverSoPublico(host, opcoes, retorno)
  return { ...real, resolverSoPublico: resolver }
})

import { cartaoDoLink, lerCartao } from './unfurl'

const PAGINA = new URL('https://exemplo.com/artigo')

async function comServidorLocal<T>(rodar: (base: string) => Promise<T>): Promise<T> {
  const servidor = http.createServer((pedido, resposta) => {
    if (pedido.url === '/antigo') return void resposta.writeHead(302, { location: '/novo' }).end()
    resposta.writeHead(200, { 'content-type': 'text/html', 'content-encoding': 'gzip' })
    resposta.end(zlib.gzipSync('<head><meta property="og:title" content="Chegou comprimido"></head>'))
  })
  await new Promise<void>((pronto) => servidor.listen(0, '127.0.0.1', pronto))
  try {
    return await rodar(`http://localhost:${(servidor.address() as { port: number }).port}`)
  } finally {
    servidor.close()
  }
}

describe('leitura da página', () => {
  it('aceita as duas ordens de atributo, sinal de maior e apóstrofo dentro das aspas', () => {
    const cartao = lerCartao(
      `<meta property="og:title" content="A -> B"><meta content="O'Brien" name="description">`,
      PAGINA,
    )
    expect(cartao?.titulo).toBe('A -> B')
    expect(cartao?.descricao).toBe("O'Brien")
  })

  it('usa o título da página quando não há metadado', () => {
    expect(lerCartao('<title lang="pt">Só o título</title>', PAGINA)?.titulo).toBe('Só o título')
  })

  it.each([
    ['metadado que não fecha', '<meta property="og:title" '.repeat(40_000)],
    ['título que não fecha', '<title '.repeat(150_000)],
    ['um metadado enorme sem igual', `<meta ${'a '.repeat(500_000)}>`],
    ['aspas abertas em série', '<meta a="'.repeat(110_000)],
    ['espaços em série', `<meta ${' '.repeat(1_000_000)}>`],
  ])('uma página de 1 MB com %s não segura o servidor', (_nome, html) => {
    const inicio = performance.now()
    lerCartao(html, PAGINA)
    expect(performance.now() - inicio).toBeLessThan(1_000)
  })
})

describe('busca da página', () => {
  it('recusa o nome que resolve para esta máquina na hora de conectar', async () => {
    rede.aceitaEstaMaquina = false
    expect(await comServidorLocal((base) => cartaoDoLink(`${base}/novo`))).toBeNull()
  })

  it('segue o redirecionamento e descomprime a resposta', async () => {
    rede.aceitaEstaMaquina = true
    const cartao = await comServidorLocal((base) => cartaoDoLink(`${base}/antigo`))
    expect(cartao?.titulo).toBe('Chegou comprimido')
  })
})
