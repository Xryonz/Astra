import { describe, expect, it } from 'vitest'
import { anexoDoOriginal } from './anexoDoOriginal'

describe('anexoDoOriginal', () => {
  it('sem anexo não diz nada, para o campo não ir na resposta', () => {
    expect(anexoDoOriginal([])).toBeUndefined()
    expect(anexoDoOriginal(null)).toBeUndefined()
    expect(anexoDoOriginal('[]')).toBeUndefined()
  })

  it('imagem comum e GIF têm tipos próprios', () => {
    expect(anexoDoOriginal([{ url: 'https://x/a.png', type: 'image/png' }])).toBe('image')
    expect(anexoDoOriginal([{ url: 'https://x/a.webp', type: 'image/webp' }])).toBe('image')
    expect(anexoDoOriginal([{ url: 'https://x/a.gif', type: 'image/gif' }])).toBe('gif')
    expect(anexoDoOriginal([{ url: 'https://x/a.gif', type: 'IMAGE/GIF' }])).toBe('gif')
  })

  it('SVG, vídeo, PDF e tipo ausente contam como arquivo, como no app', () => {
    expect(anexoDoOriginal([{ url: 'https://x/a.svg', type: 'image/svg+xml' }])).toBe('file')
    expect(anexoDoOriginal([{ url: 'https://x/a.mp4', type: 'video/mp4' }])).toBe('file')
    expect(anexoDoOriginal([{ url: 'https://x/a.pdf', type: 'application/pdf' }])).toBe('file')
    expect(anexoDoOriginal([{ url: 'https://x/a' }])).toBe('file')
  })

  it('vale o primeiro anexo quando há vários', () => {
    expect(
      anexoDoOriginal([
        { url: 'https://x/a.pdf', type: 'application/pdf' },
        { url: 'https://x/a.png', type: 'image/png' },
      ]),
    ).toBe('file')
  })

  it('anexo do disco apagado vira a imagem de indisponível, e o rótulo acompanha', () => {
    expect(anexoDoOriginal([{ url: '/uploads/clip.mp4', type: 'video/mp4' }])).toBe('image')
  })
})
