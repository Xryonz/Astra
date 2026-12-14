import { semAnexosPerdidos } from './anexosPerdidos'

export type AnexoDoOriginal = 'image' | 'gif' | 'file'

export function anexoDoOriginal(anexos: unknown): AnexoDoOriginal | undefined {
  if (!Array.isArray(anexos) || anexos.length === 0) return undefined
  const [primeiro] = semAnexosPerdidos(anexos)
  const tipo = typeof primeiro?.type === 'string' ? primeiro.type.toLowerCase() : ''
  if (tipo === 'image/gif') return 'gif'
  if (tipo.startsWith('image/') && tipo !== 'image/svg+xml') return 'image'
  return 'file'
}
