import { afterEach, describe, expect, it, vi } from 'vitest'
import { dishBrief, photoPrompt } from '../amplify/functions/import-recipe/photo'
import { makePicture } from '../amplify/shared/openai'

describe('the recipe photo asked for', () => {
  it('has the dish first, then the shared look', () => {
    const p = photoPrompt(' A creamy sour soup. ')
    expect(p.startsWith('A creamy sour soup.\n\nGenuine editorial food photograph')).toBe(true)
    expect(p).toContain('Show only ingredients that are in the dish')
  })
  it('gives Claude the steps only when there are some', () => {
    expect(dishBrief(' Clătite ', ['2 ouă', 'lapte'], [])).toBe('Title: Clătite\nIngredients: 2 ouă; lapte')
    expect(dishBrief('Clătite', ['2 ouă'], ['Bate ouăle.', 'Coace.'])).toContain('Steps:\nBate ouăle.\nCoace.')
  })
})

describe('the call to OpenAI', () => {
  afterEach(() => vi.unstubAllGlobals())
  const answer = () => new Response(JSON.stringify({ data: [{ b64_json: Buffer.from('jpeg').toString('base64') }] }))
  const picture = { prompt: 'soup', size: '1536x1024', timeoutMs: 1000 } as const

  it('makes a new picture, or follows the reference pictures when there are any', async () => {
    const fetch = vi.fn(async (_url: string, _init: RequestInit) => answer())
    vi.stubGlobal('fetch', fetch)
    expect((await makePicture('k', 'm', picture)).toString()).toBe('jpeg')
    await makePicture('k', 'm', { ...picture, references: [{ name: 'day', data: 'AAAA' }] })
    expect(fetch.mock.calls[0][0]).toMatch(/\/generations$/)
    expect(JSON.parse(fetch.mock.calls[0][1].body as string)).toMatchObject({ prompt: 'soup', size: '1536x1024' })
    expect(fetch.mock.calls[1][0]).toMatch(/\/edits$/)
    expect((fetch.mock.calls[1][1].body as FormData).getAll('image[]')).toHaveLength(1)
  })
  it('answers in Romanian when OpenAI cannot be reached', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => { throw new Error('timeout') }))
    await expect(makePicture('k', 'm', picture)).rejects.toThrow('Nu am putut face imaginea')
  })
})
