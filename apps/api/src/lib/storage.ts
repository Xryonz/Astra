import {
  S3Client,
  PutObjectCommand,
  DeleteObjectCommand,
  HeadObjectCommand,
  ListObjectsV2Command,
} from '@aws-sdk/client-s3'
import path from 'path'
import fs from 'fs'
import crypto from 'crypto'
import sharp from 'sharp'
import { logger } from './logger'
import { HttpError } from './errors'
import { exigirQueCaiba } from './limiteDeImagem'

const { R2_ACCOUNT_ID, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY, R2_BUCKET, R2_PUBLIC_URL, S3_ENDPOINT, S3_REGION } =
  process.env

const ENDPOINT = S3_ENDPOINT || (R2_ACCOUNT_ID ? `https://${R2_ACCOUNT_ID}.r2.cloudflarestorage.com` : null)
const R2_READY = !!(ENDPOINT && R2_ACCESS_KEY_ID && R2_SECRET_ACCESS_KEY && R2_BUCKET && R2_PUBLIC_URL)

const UPLOAD_DIR = path.resolve(process.cwd(), 'uploads')

const s3 = R2_READY
  ? new S3Client({
      region: S3_REGION || 'auto',
      endpoint: ENDPOINT!,
      forcePathStyle: !!S3_ENDPOINT,
      credentials: {
        accessKeyId: R2_ACCESS_KEY_ID!,
        secretAccessKey: R2_SECRET_ACCESS_KEY!,
      },
    })
  : null

export const storageMode = !R2_READY ? 'local' : S3_ENDPOINT ? 's3' : 'r2'

export const storageFalta: string[] = (() => {
  if (R2_READY) return []
  const falta: string[] = []
  if (!ENDPOINT) falta.push('S3_ENDPOINT')
  if (!R2_ACCESS_KEY_ID) falta.push('R2_ACCESS_KEY_ID')
  if (!R2_SECRET_ACCESS_KEY) falta.push('R2_SECRET_ACCESS_KEY')
  if (!R2_BUCKET) falta.push('R2_BUCKET')
  if (!R2_PUBLIC_URL) falta.push('R2_PUBLIC_URL')
  return falta
})()

const R2_HOST = (() => {
  try {
    return R2_PUBLIC_URL ? new URL(R2_PUBLIC_URL).hostname : null
  } catch {
    return null
  }
})()

function caminhoNoDisco(url: string): string | null {
  const alvo = path.resolve(UPLOAD_DIR, url.slice('/uploads/'.length))
  return alvo.startsWith(UPLOAD_DIR + path.sep) ? alvo : null
}

export function isOwnStorageUrl(url: string | null | undefined): boolean {
  if (!url) return false
  if (url.startsWith('/uploads/')) return caminhoNoDisco(url) !== null
  if (!R2_HOST) return false
  try {
    const { hostname } = new URL(url)
    return hostname === R2_HOST || hostname.endsWith(`.${R2_HOST}`)
  } catch {
    return false
  }
}

const CDN_DE_GIF = ['giphy.com', 'media.giphy.com']

export function urlDeAnexoPermitida(url: string | null | undefined): boolean {
  if (!url) return false
  if (isOwnStorageUrl(url)) return true
  try {
    const { hostname, protocol } = new URL(url)
    if (protocol !== 'https:') return false
    return CDN_DE_GIF.some((h) => hostname === h || hostname.endsWith(`.${h}`))
  } catch {
    return false
  }
}

const HOST_DA_FOTO_DO_GOOGLE = 'lh3.googleusercontent.com'

export function fotoPermitida(nova: string | null | undefined, atual?: string | null): boolean {
  if (!nova || nova === atual) return true
  if (nova.startsWith('data:image/') || isOwnStorageUrl(nova)) return true
  try {
    const { hostname, protocol } = new URL(nova)
    return protocol === 'https:' && hostname === HOST_DA_FOTO_DO_GOOGLE
  } catch {
    return false
  }
}

export const FOTO_RECUSADA = 'Envie um arquivo de imagem: endereços de outros sites não são aceitos como foto.'

export function primeiroAnexoNaoPermitido(
  anexos: ReadonlyArray<{ url?: string; thumbUrl?: string }> | undefined,
): string | null {
  for (const a of anexos ?? []) {
    if (!urlDeAnexoPermitida(a.url)) return a.url ?? '(vazia)'
    if (a.thumbUrl && !urlDeAnexoPermitida(a.thumbUrl)) return a.thumbUrl
  }
  return null
}

function abreInline(mime: string): boolean {
  const base = mime.split(';')[0].trim().toLowerCase()
  return base.startsWith('image/') || base.startsWith('video/') || base.startsWith('audio/')
}

const EXIGE_BUCKET = process.env.NODE_ENV === 'production'

export async function putAttachment(key: string, body: Buffer, mime: string): Promise<string> {
  if (!s3 && EXIGE_BUCKET) {
    logger.error(
      'storage',
      `RECUSANDO upload: em produção e sem bucket. Falta no ambiente: ${storageFalta.join(', ') || '(não sei dizer)'}. ` +
        'Gravar em disco aqui criaria URLs /uploads/ que morrem no próximo deploy.',
    )
    throw new HttpError(
      503,
      'Armazenamento de imagens indisponível. Tente novamente em alguns minutos.',
      'storage_indisponivel',
    )
  }

  if (s3) {
    await s3.send(
      new PutObjectCommand({
        Bucket: R2_BUCKET,
        Key: key,
        Body: body,
        ContentType: mime,
        ...(abreInline(mime) ? {} : { ContentDisposition: 'attachment' }),

        CacheControl: 'public, max-age=31536000, immutable',
      }),
    )
    return urlNoBucket(key)
  }

  if (!fs.existsSync(UPLOAD_DIR)) fs.mkdirSync(UPLOAD_DIR, { recursive: true })
  await fs.promises.writeFile(path.join(UPLOAD_DIR, key), body)
  return `/uploads/${key}`
}

export function urlNoBucket(key: string): string {
  return `${R2_PUBLIC_URL!.replace(/\/$/, '')}/${key}`
}

export type ArquivoNoBucket = { chave: string; tamanho: number; criadoEm: Date }

function semBucket(): Error {
  return new Error(`Sem bucket configurado. Falta no ambiente: ${storageFalta.join(', ')}`)
}

export async function* arquivosDoBucket(): AsyncGenerator<ArquivoNoBucket> {
  if (!s3) throw semBucket()
  let continuacao: string | undefined
  do {
    const pagina = await s3.send(new ListObjectsV2Command({ Bucket: R2_BUCKET, ContinuationToken: continuacao }))
    for (const objeto of pagina.Contents ?? []) {
      if (objeto.Key && objeto.LastModified) {
        yield { chave: objeto.Key, tamanho: objeto.Size ?? 0, criadoEm: objeto.LastModified }
      }
    }
    continuacao = pagina.IsTruncated ? pagina.NextContinuationToken : undefined
  } while (continuacao)
}

export async function apagarDoBucket(chave: string): Promise<void> {
  if (!s3) throw semBucket()
  await s3.send(new DeleteObjectCommand({ Bucket: R2_BUCKET, Key: chave }))
}

export async function guardarSeNovo(key: string, body: Buffer, mime: string): Promise<string> {
  if (s3) {
    const jaExiste = await s3.send(new HeadObjectCommand({ Bucket: R2_BUCKET, Key: key })).then(
      () => true,
      () => false,
    )
    if (jaExiste) return urlNoBucket(key)
  }
  return putAttachment(key, body, mime)
}

export async function removeAttachment(url: string | null | undefined): Promise<void> {
  if (!url) return
  try {
    if (url.startsWith('/uploads/')) {
      const alvo = caminhoNoDisco(url)
      if (alvo) await fs.promises.unlink(alvo)
      return
    }
    if (!s3 || !R2_PUBLIC_URL) return
    const raiz = R2_PUBLIC_URL.replace(/\/$/, '') + '/'
    if (!url.startsWith(raiz)) return
    const key = url.slice(raiz.length)
    if (!key) return
    await s3.send(new DeleteObjectCommand({ Bucket: R2_BUCKET, Key: key }))
  } catch {}
}

function mimeExt(mime: string): string {
  switch (mime) {
    case 'image/png':
      return 'png'
    case 'image/jpeg':
      return 'jpg'
    case 'image/webp':
      return 'webp'
    case 'image/gif':
      return 'gif'
    default:
      return 'bin'
  }
}

function chaveNova(ext: string): string {
  return `${crypto.randomBytes(16).toString('hex')}.${ext}`
}

const DATA_URI_RE = /^data:([\w.+-]+\/[\w.+-]+)?(;base64)?,(.*)$/s

export function bytesDoDataUri(value: string): Buffer | null {
  const m = DATA_URI_RE.exec(value)
  if (!m) return null
  return m[2] ? Buffer.from(m[3], 'base64') : Buffer.from(decodeURIComponent(m[3]))
}

export async function persistDataUri<T extends string | null | undefined>(value: T): Promise<T | string> {
  if (!value || !value.startsWith('data:')) return value
  const m = DATA_URI_RE.exec(value)
  if (!m) return value

  const mime = m[1] || 'image/png'
  const input = m[2] ? Buffer.from(m[3], 'base64') : Buffer.from(decodeURIComponent(m[3]))
  if (mime.startsWith('image/')) await exigirQueCaiba(input)

  let body: Buffer = input
  let outMime = mime
  let ext = mimeExt(mime)
  if (mime.startsWith('image/') && mime !== 'image/gif' && mime !== 'image/webp') {
    try {
      body = await sharp(input).webp({ quality: 92, effort: 4, alphaQuality: 100, smartSubsample: true }).toBuffer()
      outMime = 'image/webp'
      ext = 'webp'
    } catch {}
  }

  return putAttachment(chaveNova(ext), body, outMime)
}

export const LADO_DE_EXIBICAO = 256
export const LADO_DO_BANNER = 1280

async function reduzirParaExibicao(bruto: Buffer, lado: number): Promise<Buffer | null> {
  try {
    const { width = 0, height = 0 } = await sharp(bruto).metadata()
    if (width <= lado && height <= lado) return null
    return await sharp(bruto)
      .resize({ width: lado, height: lado, fit: 'inside', withoutEnlargement: true })
      .webp({ quality: 90, effort: 4, alphaQuality: 100, smartSubsample: true })
      .toBuffer()
  } catch {
    return null
  }
}

export function trocaAOriginal(
  urlNova: string | null,
  original: string | null,
  urlAntiga: string | null | undefined,
): boolean {
  return original !== null || urlNova !== urlAntiga
}

export async function persistImagemDeExibicao(
  value: string | null | undefined,
  lado: number = LADO_DE_EXIBICAO,
  guardarOriginal = true,
): Promise<{ url: string | null; original: string | null }> {
  if (!value) return { url: value ?? null, original: null }

  const m = DATA_URI_RE.exec(value)
  const mime = m?.[1] || 'image/png'
  const bruto = m && mime !== 'image/gif' ? bytesDoDataUri(value) : null
  if (bruto) await exigirQueCaiba(bruto)
  const pequeno = bruto && (await reduzirParaExibicao(bruto, lado))
  if (!bruto || !pequeno) return { url: await persistDataUri(value), original: null }
  if (!guardarOriginal) return { url: await putAttachment(chaveNova('webp'), pequeno, 'image/webp'), original: null }

  const [url, original] = await Promise.all([
    putAttachment(chaveNova('webp'), pequeno, 'image/webp'),
    putAttachment(chaveNova(mimeExt(mime)), bruto, mime),
  ])
  return { url, original }
}
