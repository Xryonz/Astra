import { describe, it, expect, vi, afterEach } from 'vitest'

async function carregarStorageCom(env: Record<string, string | undefined>) {
  vi.resetModules()
  for (const [k, v] of Object.entries(env)) {
    if (v === undefined) vi.stubEnv(k, '')
    else vi.stubEnv(k, v)
  }
  return import('./storage')
}

afterEach(() => {
  vi.unstubAllEnvs()
  vi.resetModules()
})

describe('putAttachment sem bucket', () => {
  it('RECUSA em produção, em vez de gravar uma URL que vai morrer', async () => {
    const { putAttachment } = await carregarStorageCom({
      NODE_ENV: 'production',
      S3_ENDPOINT: '',
      R2_ACCOUNT_ID: '',
      R2_ACCESS_KEY_ID: '',
      R2_SECRET_ACCESS_KEY: '',
      R2_BUCKET: '',
      R2_PUBLIC_URL: '',
    })

    await expect(putAttachment('x.webp', Buffer.from([1, 2, 3]), 'image/webp')).rejects.toMatchObject({
      status: 503,
      code: 'storage_indisponivel',
    })
  })

  it('em desenvolvimento continua caindo pro disco — a máquina de quem programa não tem bucket', async () => {
    const { putAttachment } = await carregarStorageCom({
      NODE_ENV: 'development',
      S3_ENDPOINT: '',
      R2_ACCOUNT_ID: '',
      R2_ACCESS_KEY_ID: '',
      R2_SECRET_ACCESS_KEY: '',
      R2_BUCKET: '',
      R2_PUBLIC_URL: '',
    })

    const url = await putAttachment('teste-do-storage.webp', Buffer.from([1, 2, 3]), 'image/webp')
    expect(url).toBe('/uploads/teste-do-storage.webp')

    const { promises: fs } = await import('fs')
    const path = await import('path')
    await fs.unlink(path.resolve(process.cwd(), 'uploads', 'teste-do-storage.webp')).catch(() => {})
  })

  it('diz QUAIS variáveis faltam, e só os nomes', async () => {
    const { storageFalta, storageMode } = await carregarStorageCom({
      NODE_ENV: 'production',
      S3_ENDPOINT: '',
      R2_ACCOUNT_ID: '',
      R2_ACCESS_KEY_ID: '',
      R2_SECRET_ACCESS_KEY: '',
      R2_BUCKET: '',
      R2_PUBLIC_URL: '',
    })

    expect(storageMode).toBe('local')
    expect(storageFalta).toContain('R2_BUCKET')

    for (const item of storageFalta) {
      expect(item).toMatch(/^[A-Z][A-Z0-9_]*$/)
    }
  })
})

describe('endereço aceito como foto', () => {
  const comBucket = { R2_PUBLIC_URL: 'https://arquivos.astra.invalid' }

  it('aceita envio, o nosso armazenamento, a foto do Google, remover e o valor já salvo', async () => {
    const { fotoPermitida } = await carregarStorageCom(comBucket)
    for (const nova of [
      'data:image/png;base64,AAAA',
      '/uploads/foto.webp',
      'https://arquivos.astra.invalid/foto.webp',
      'https://lh3.googleusercontent.com/a/foto',
      null,
      undefined,
    ]) {
      expect(fotoPermitida(nova)).toBe(true)
    }
    expect(fotoPermitida('https://antigo.invalid/foto.png', 'https://antigo.invalid/foto.png')).toBe(true)
  })

  it('recusa outro site, rede local, arquivo e Google sem HTTPS', async () => {
    const { fotoPermitida } = await carregarStorageCom(comBucket)
    for (const nova of [
      'https://rastreio.invalid/p.png',
      'http://192.168.0.1/p.png',
      'file:///etc/hostname',
      'http://lh3.googleusercontent.com/a/foto',
      'https://lh3.googleusercontent.com.rastreio.invalid/p.png',
      '/uploads/../p.png',
    ]) {
      expect(fotoPermitida(nova)).toBe(false)
    }
  })
})

describe('apagar arquivo do disco', () => {
  const semBucket = {
    NODE_ENV: 'development',
    S3_ENDPOINT: '',
    R2_ACCOUNT_ID: '',
    R2_ACCESS_KEY_ID: '',
    R2_SECRET_ACCESS_KEY: '',
    R2_BUCKET: '',
    R2_PUBLIC_URL: '',
  }

  it('não sai da pasta de envios por um endereço com ..', async () => {
    const { removeAttachment, isOwnStorageUrl } = await carregarStorageCom(semBucket)
    const { promises: fs } = await import('fs')
    const path = await import('path')
    const os = await import('os')
    const pasta = await fs.mkdtemp(path.join(os.tmpdir(), 'astra-fora-'))
    const alvo = path.join(pasta, 'nao-apagar.txt')
    await fs.writeFile(alvo, 'x')
    const endereco = `/uploads/${path.relative(path.resolve(process.cwd(), 'uploads'), alvo)}`

    await removeAttachment(endereco)

    await expect(fs.readFile(alvo, 'utf8')).resolves.toBe('x')
    expect(isOwnStorageUrl(endereco)).toBe(false)
    await fs.rm(pasta, { recursive: true })
  })

  it('continua apagando o que está na pasta de envios', async () => {
    const { putAttachment, removeAttachment, isOwnStorageUrl } = await carregarStorageCom(semBucket)
    const url = await putAttachment('teste-de-apagar.webp', Buffer.from([1]), 'image/webp')
    expect(isOwnStorageUrl(url)).toBe(true)

    await removeAttachment(url)

    const { existsSync } = await import('fs')
    const path = await import('path')
    expect(existsSync(path.resolve(process.cwd(), 'uploads', 'teste-de-apagar.webp'))).toBe(false)
  })
})
