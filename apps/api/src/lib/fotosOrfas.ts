import { aindaUsado } from './arquivoCompartilhado'
import { ehBancoLocal } from './bancoLocal'
import { apagarDoBucket, arquivosDoBucket, urlNoBucket } from './storage'

export const IDADE_MINIMA_MS = 7 * 24 * 60 * 60 * 1000
const PASTAS_DE_FORA = ['atividade/']

export type Orfa = { chave: string; tamanho: number; criadoEm: string }

export function motivoParaRecusar(enderecoDoBanco: string, modoDoBucket: string): string | null {
  if (modoDoBucket === 'local') return 'Sem bucket configurado: esta limpeza só serve ao bucket.'
  if (ehBancoLocal(enderecoDoBanco)) {
    return 'O banco é desta máquina e o bucket não é: todo arquivo pareceria órfão.'
  }
  return null
}

function podeSerOrfa(chave: string, criadoEm: Date, agora: number): boolean {
  if (PASTAS_DE_FORA.some((pasta) => chave.startsWith(pasta))) return false
  return agora - criadoEm.getTime() >= IDADE_MINIMA_MS
}

async function semUso(chave: string): Promise<boolean> {
  return !(await aindaUsado(urlNoBucket(chave), []))
}

export async function acharOrfas(agora: number): Promise<{ orfas: Orfa[]; vistos: number }> {
  const orfas: Orfa[] = []
  let vistos = 0
  for await (const { chave, tamanho, criadoEm } of arquivosDoBucket()) {
    vistos++
    if (podeSerOrfa(chave, criadoEm, agora) && (await semUso(chave))) {
      orfas.push({ chave, tamanho, criadoEm: criadoEm.toISOString() })
    }
  }
  return { orfas, vistos }
}

export async function apagarOrfas(orfas: Orfa[], agora: number): Promise<{ apagadas: number; mantidas: number }> {
  let apagadas = 0
  for (const { chave, criadoEm } of orfas) {
    if (podeSerOrfa(chave, new Date(criadoEm), agora) && (await semUso(chave))) {
      await apagarDoBucket(chave)
      apagadas++
    }
  }
  return { apagadas, mantidas: orfas.length - apagadas }
}
