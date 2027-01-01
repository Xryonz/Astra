import http, { type IncomingMessage } from 'node:http'
import https from 'node:https'
import { pipeline, type Readable, type Transform } from 'node:stream'
import zlib from 'node:zlib'
import { redis } from './redis'
import { logger } from './logger'
import { urlUsavel, resolverSoPublico } from './enderecoSeguro'

const SALTOS_MAXIMOS = 3
const PRAZO_MS = 5_000
const TETO_DE_BYTES = 1024 * 1024
const FIM_DA_CABECA = '</head'
const VALIDADE_SEGUNDOS = 60 * 60 * 24
const VALIDADE_DO_FRACASSO = 60 * 10
const TAG_DE_META = /<meta\s[^<>"']*(?:(?:"[^"<]*"|'[^'<]*')[^<>"']*)*>/gi
const ATRIBUTO = /\s([^\s"'<>/=]+)\s*=\s*(?:"([^"]*)"|'([^']*)')/g
const TITULO = /<title(?:\s[^<>]*)?>([^<]*)<\/title>/i
const CABECALHOS = {
  accept: 'text/html,application/xhtml+xml',
  'accept-encoding': 'gzip, deflate, br',
  'user-agent': 'AstraBot/1.0 (+link preview)',
}
const DESCOMPRESSORES: Record<string, () => Transform> = {
  gzip: () => zlib.createGunzip(),
  deflate: () => zlib.createInflate(),
  br: () => zlib.createBrotliDecompress(),
}

export interface CartaoDeLink {
  url: string
  titulo?: string
  descricao?: string
  imagem?: string
  site?: string
}

function decodificarEntidades(s: string): string {
  return s
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'")
    .replace(/&apos;/g, "'")
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&#(\d+);/g, (_, n) => String.fromCharCode(Number(n)))
    .replace(/&amp;/g, '&')
}

function metasDaPagina(html: string): Map<string, string> {
  const achadas = new Map<string, string>()
  for (const [tag] of html.matchAll(TAG_DE_META)) {
    const atributos = new Map<string, string>()
    for (const [, nome, duplas, simples] of tag.matchAll(ATRIBUTO)) atributos.set(nome.toLowerCase(), duplas ?? simples)
    const chave = (atributos.get('property') ?? atributos.get('name'))?.toLowerCase()
    const valor = atributos.get('content')?.trim()
    if (chave && valor && !achadas.has(chave)) achadas.set(chave, decodificarEntidades(valor))
  }
  return achadas
}

function primeira(metas: Map<string, string>, chaves: string[]): string | undefined {
  return chaves.map((chave) => metas.get(chave)).find(Boolean)
}

function encurtar(s: string | undefined, teto: number): string | undefined {
  if (!s) return undefined
  return s.length <= teto ? s : `${s.slice(0, teto - 1)}…`
}

async function lerCabeca(corpo: Readable): Promise<string> {
  const pedacos: Buffer[] = []
  let lidos = 0
  let emenda = ''
  for await (const pedaco of corpo as AsyncIterable<Buffer>) {
    pedacos.push(pedaco)
    lidos += pedaco.length

    const janela = emenda + pedaco.toString('latin1').toLowerCase()
    if (janela.includes(FIM_DA_CABECA) || lidos >= TETO_DE_BYTES) break
    emenda = janela.slice(-FIM_DA_CABECA.length)
  }
  return Buffer.concat(pedacos).toString('utf8')
}

function pedir(alvo: URL): Promise<IncomingMessage> {
  const cliente = alvo.protocol === 'https:' ? https : http
  const opcoes = {
    agent: false,
    lookup: resolverSoPublico,
    signal: AbortSignal.timeout(PRAZO_MS),
    headers: CABECALHOS,
  }
  return new Promise((resolver, rejeitar) => {
    cliente.get(alvo, opcoes, resolver).on('error', rejeitar)
  })
}

function corpoLegivel(resposta: IncomingMessage): Readable {
  const descompressor = DESCOMPRESSORES[resposta.headers['content-encoding'] ?? '']
  return descompressor ? pipeline(resposta, descompressor(), () => {}) : resposta
}

function ehPaginaQueCabe(resposta: IncomingMessage): boolean {
  const status = resposta.statusCode ?? 0
  return (
    status >= 200 &&
    status < 300 &&
    (resposta.headers['content-type'] ?? '').includes('html') &&
    Number(resposta.headers['content-length'] ?? 0) <= TETO_DE_BYTES
  )
}

async function buscarPagina(inicial: URL): Promise<{ html: string; final: URL } | null> {
  let atual = inicial
  for (let salto = 0; salto <= SALTOS_MAXIMOS; salto++) {
    const resposta = await pedir(atual).catch(() => null)
    if (!resposta) return null

    const status = resposta.statusCode ?? 0
    if (status >= 300 && status < 400) {
      resposta.destroy()
      const destino = resposta.headers.location
      if (!destino) return null
      const seguinte = urlUsavel(new URL(destino, atual).toString())
      if (!seguinte) return null
      atual = seguinte
      continue
    }

    if (!ehPaginaQueCabe(resposta)) {
      resposta.destroy()
      return null
    }
    return { html: await lerCabeca(corpoLegivel(resposta)), final: atual }
  }
  return null
}

export function lerCartao(html: string, final: URL): CartaoDeLink | null {
  const metas = metasDaPagina(html)
  const titulo =
    primeira(metas, ['og:title', 'twitter:title']) ?? decodificarEntidades(html.match(TITULO)?.[1]?.trim() ?? '')
  const descricao = primeira(metas, ['og:description', 'twitter:description', 'description'])
  const imagemCrua = primeira(metas, ['og:image:secure_url', 'og:image', 'twitter:image'])

  let imagem: string | undefined
  if (imagemCrua) {
    const absoluta = urlUsavel(new URL(imagemCrua, final).toString())
    imagem = absoluta?.toString()
  }

  if (!titulo && !descricao && !imagem) return null
  return {
    url: final.toString(),
    titulo: encurtar(titulo || undefined, 140),
    descricao: encurtar(descricao, 240),
    imagem,
    site: primeira(metas, ['og:site_name']) ?? final.hostname,
  }
}

export async function cartaoDoLink(cru: string): Promise<CartaoDeLink | null> {
  const alvo = urlUsavel(cru)
  if (!alvo) return null

  const chave = `unfurl:${alvo.toString()}`
  const guardado = await redis.get(chave).catch(() => null)
  if (guardado) return guardado === 'nao' ? null : (JSON.parse(guardado) as CartaoDeLink)

  const pagina = await buscarPagina(alvo).catch((e) => {
    logger.warn('Unfurl', `não consegui ler ${alvo.hostname}: ${e?.message ?? e}`)
    return null
  })
  const cartao = pagina ? lerCartao(pagina.html, pagina.final) : null

  await redis
    .set(chave, cartao ? JSON.stringify(cartao) : 'nao', 'EX', cartao ? VALIDADE_SEGUNDOS : VALIDADE_DO_FRACASSO)
    .catch(() => {})

  return cartao
}
