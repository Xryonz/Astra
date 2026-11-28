import { describe, it, expect, vi } from 'vitest'
import sharp from 'sharp'
import type { Sharp } from 'sharp'
import { cabeNaMemoria, imagemCabe, exigirQueCaiba } from './limiteDeImagem'
import { persistDataUri, persistImagemDeExibicao } from './storage'
import { pngDeDimensoes } from '../__tests__/pngDeDimensoes'

describe('cabeNaMemoria', () => {
  it('deixa passar JPEG e WebP grandes de um quadro, que o sharp abre já reduzidos', () => {
    expect(cabeNaMemoria({ format: 'jpeg', width: 16320, height: 12240 })).toBe(true)
    expect(cabeNaMemoria({ format: 'webp', width: 8000, height: 6000 })).toBe(true)
  })

  it('recusa os outros formatos acima de 40 milhões de pixels', () => {
    expect(cabeNaMemoria({ format: 'png', width: 8000, height: 6000 })).toBe(false)
    expect(cabeNaMemoria({ format: 'heif', width: 7000, height: 7000 })).toBe(false)
    expect(cabeNaMemoria({ format: 'png', width: 4000, height: 3000 })).toBe(true)
  })

  it('soma os quadros de uma animação, também em WebP', () => {
    expect(cabeNaMemoria({ format: 'gif', width: 1000, height: 1000, pages: 50, pageHeight: 1000 })).toBe(false)
    expect(cabeNaMemoria({ format: 'webp', width: 2000, height: 2000, pages: 20, pageHeight: 2000 })).toBe(false)
    expect(cabeNaMemoria({ format: 'gif', width: 480, height: 270, pages: 100, pageHeight: 270 })).toBe(true)
  })

  it('recusa qualquer imagem acima do limite do próprio sharp', () => {
    expect(cabeNaMemoria({ format: 'jpeg', width: 20000, height: 20000 })).toBe(false)
  })
})

describe('imagem conferida pelo cabeçalho', () => {
  it('um PNG de poucos bytes que declara 48 milhões de pixels é recusado sem abrir os pixels', async () => {
    const bomba = pngDeDimensoes(8000, 6000)
    expect(bomba.length).toBeLessThan(100)
    expect(await imagemCabe(bomba)).toBe(false)
    await expect(exigirQueCaiba(bomba)).rejects.toMatchObject({ status: 413, code: 'imagem_grande_demais' })
  })

  it('a foto, o banner e o ícone em data-URI são recusados antes de alguém tentar reduzi-los', async () => {
    const dataUri = `data:image/png;base64,${pngDeDimensoes(8000, 6000).toString('base64')}`
    const reduzir = vi.spyOn(sharp.prototype as Sharp, 'resize')
    try {
      await expect(persistImagemDeExibicao(dataUri)).rejects.toMatchObject({ status: 413 })
      await expect(persistDataUri(dataUri)).rejects.toMatchObject({ status: 413 })
      expect(reduzir).not.toHaveBeenCalled()
    } finally {
      reduzir.mockRestore()
    }
  })
})
