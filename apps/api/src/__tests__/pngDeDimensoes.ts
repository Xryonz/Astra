import zlib from 'node:zlib'

function bloco(tipo: string, dados: Buffer): Buffer {
  const tipoEDados = Buffer.concat([Buffer.from(tipo, 'ascii'), dados])
  const tamanho = Buffer.alloc(4)
  tamanho.writeUInt32BE(dados.length)
  const crc = Buffer.alloc(4)
  crc.writeUInt32BE(zlib.crc32(tipoEDados))
  return Buffer.concat([tamanho, tipoEDados, crc])
}

export function pngDeDimensoes(largura: number, altura: number): Buffer {
  const cabecalho = Buffer.alloc(13)
  cabecalho.writeUInt32BE(largura, 0)
  cabecalho.writeUInt32BE(altura, 4)
  cabecalho[8] = 8
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    bloco('IHDR', cabecalho),
    bloco('IDAT', zlib.deflateSync(Buffer.alloc(16))),
    bloco('IEND', Buffer.alloc(0)),
  ])
}
