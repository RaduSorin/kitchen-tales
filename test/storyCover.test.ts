import { describe, expect, it } from 'vitest'
import { refusal } from '../amplify/functions/story-cover/openai'
import { imagePrompt, MAX_STORY_CHARS, sceneBrief } from '../amplify/functions/story-cover/style'

describe('the picture asked for', () => {
  it('has the scene first, then the shared style and rules', () => {
    const p = imagePrompt('  A small fox in a boat, bright sunny morning.  ')
    expect(p.startsWith('A small fox in a boat, bright sunny morning.\n\nStyle: ')).toBe(true)
    expect(p).toContain('No text, letters')
  })
  it('gives Claude the title and the start of the text, or says there is no text', () => {
    expect(sceneBrief(' Thor ', 'x'.repeat(MAX_STORY_CHARS + 50))).toBe(`Title: Thor\n\nStory:\n${'x'.repeat(MAX_STORY_CHARS)}`)
    expect(sceneBrief('Thor', '  ')).toContain('There is no text')
  })
})

describe('why OpenAI refused', () => {
  const body = (code: string | null, type = '') => JSON.stringify({ error: { code, type } })
  it('tells no credit apart from too many requests (both 429)', () => {
    expect(refusal(429, body('insufficient_quota', 'insufficient_quota'))).toMatch(/creditul OpenAI/)
    expect(refusal(400, body('billing_hard_limit_reached'))).toMatch(/creditul OpenAI/)
    expect(refusal(429, body('rate_limit_exceeded'))).toMatch(/prea multe cereri/)
  })
  it('explains a bad key and a refused scene, and has an answer for anything else', () => {
    expect(refusal(401, body('invalid_api_key'))).toMatch(/OPENAI_API_KEY/)
    expect(refusal(400, body('moderation_blocked'))).toMatch(/scena asta/)
    expect(refusal(502, '<html>')).toBe('Nu am putut desena coperta. Încearcă din nou.')
  })
})
