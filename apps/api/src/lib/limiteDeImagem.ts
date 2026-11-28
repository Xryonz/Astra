import sharp from 'sharp'
import type { Metadata } from 'sharp'
import { tooLarge } from './errors'

const PIXELS_SEM_REDUCAO = 40_000_000
const PIXELS_DO_SHARP = 268_402_689
const ABREM_JA_REDUZIDOS = new Set(['jpeg', 'webp'])

export const MENSAGEM_DE_IMAGEM_GRANDE = 'Imagem com dimensões grandes demais. Escolha uma menor.'

type Dimensoes = Pick<Metadata, 'format' | 'width' | 'height' | 'pages' | 'pageHeight'>

export function cabeNaMemoria(meta: Dimensoes): boolean {
  const quadros = meta.pages ?? 1
  const pixels = (meta.width ?? 0) * (meta.pageHeight ?? meta.height ?? 0) * quadros
  if (pixels > PIXELS_DO_SHARP) return false
  if (quadros === 1 && ABREM_JA_REDUZIDOS.has(meta.format ?? '')) return true
  return pixels <= PIXELS_SEM_REDUCAO
}

export async function imagemCabe(entrada: Buffer | string): Promise<boolean> {
  const meta = await sharp(entrada, { failOn: 'none' })
    .metadata()
    .catch(() => null)
  return meta === null || cabeNaMemoria(meta)
}

export async function exigirQueCaiba(entrada: Buffer): Promise<void> {
  if (!(await imagemCabe(entrada))) throw tooLarge(MENSAGEM_DE_IMAGEM_GRANDE, 'imagem_grande_demais')
}
