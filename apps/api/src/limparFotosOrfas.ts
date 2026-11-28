import 'dotenv/config'
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { pool } from './db'
import { acharOrfas, apagarOrfas, motivoParaRecusar, type Orfa } from './lib/fotosOrfas'
import { storageMode } from './lib/storage'

const PASTA_DAS_LISTAS = path.join(os.tmpdir(), 'astra-limpeza')

function emMb(bytes: number): string {
  return `${(bytes / 1024 / 1024).toFixed(2)} MB`
}

async function listar(): Promise<void> {
  console.log('Conferindo cada arquivo do bucket contra o banco. Pode levar alguns minutos.')
  const { orfas, vistos } = await acharOrfas(Date.now())
  for (const { criadoEm, tamanho, chave } of orfas) {
    console.log(`${criadoEm.slice(0, 10)}  ${emMb(tamanho).padStart(10)}  ${chave}`)
  }
  fs.mkdirSync(PASTA_DAS_LISTAS, { recursive: true })
  const lista = path.join(PASTA_DAS_LISTAS, `orfas-${new Date().toISOString().replace(/[:.]/g, '-')}.json`)
  fs.writeFileSync(lista, JSON.stringify(orfas, null, 2))
  const total = orfas.reduce((soma, orfa) => soma + orfa.tamanho, 0)
  console.log(`\n${orfas.length} de ${vistos} arquivos estão sem uso há mais de 7 dias (${emMb(total)}).`)
  console.log(`Lista: ${lista}`)
  console.log(`Confira a lista. Para apagar: npm run limpar-fotos -w apps/api -- --apagar "${lista}"`)
}

async function apagar(lista: string): Promise<void> {
  const orfas = JSON.parse(fs.readFileSync(lista, 'utf8')) as Orfa[]
  const { apagadas, mantidas } = await apagarOrfas(orfas, Date.now())
  console.log(`${apagadas} apagados; ${mantidas} ficaram de fora na nova conferência.`)
}

async function principal(): Promise<number> {
  const recusa = motivoParaRecusar(process.env.DATABASE_URL ?? '', storageMode)
  if (recusa) {
    console.error(`[limpar-fotos] ${recusa}`)
    return 1
  }
  const posicao = process.argv.indexOf('--apagar')
  if (posicao === -1) await listar()
  else await apagar(process.argv[posicao + 1] ?? '')
  return 0
}

principal()
  .catch((erro) => {
    console.error(`[limpar-fotos] ${erro?.message ?? erro}`)
    return 1
  })
  .then(async (codigo) => {
    await pool.end().catch(() => {})
    process.exit(codigo)
  })
