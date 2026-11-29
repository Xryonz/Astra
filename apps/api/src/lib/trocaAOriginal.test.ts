import { describe, it, expect } from 'vitest'
import { trocaAOriginal } from './storage'

const VELHA = 'https://b/velha.webp'

describe('a versão grande acompanha a imagem de exibição só quando ela muda', () => {
  it('imagem nova e grande: a original nova entra', () => {
    expect(trocaAOriginal('https://b/nova.webp', 'https://b/nova.png', VELHA)).toBe(true)
  })

  it('imagem nova e pequena, sem original: a grande antiga sai', () => {
    expect(trocaAOriginal('https://b/nova.webp', null, VELHA)).toBe(true)
  })

  it('imagem removida: a grande antiga sai', () => {
    expect(trocaAOriginal('', null, VELHA)).toBe(true)
  })

  it('a mesma imagem reenviada ao salvar outra coisa: a grande fica', () => {
    expect(trocaAOriginal(VELHA, null, VELHA)).toBe(false)
  })
})
