// The OpenAI image API, called directly (Bedrock does not offer it). It paints the story covers
// (story-cover) and the recipe photos (import-recipe).
// The key is an Amplify secret: Amplify console > Hosting > Secrets > OPENAI_API_KEY.

const API = 'https://api.openai.com/v1/images'

/** The key from the secret, or undefined while it is not set (Amplify leaves a placeholder then). */
export function apiKey(): string | undefined {
  const k = process.env.OPENAI_API_KEY?.trim()
  return k && !k.startsWith('<') ? k : undefined
}

const FAILED = 'Nu am putut face imaginea. Încearcă din nou.'

/** Why OpenAI refused, in Romanian (shown in the app). */
export function refusal(status: number, body: string): string {
  let code = ''
  try {
    const e = (JSON.parse(body) as { error?: { code?: string | null; type?: string | null } }).error
    code = `${e?.code ?? ''} ${e?.type ?? ''}`
  } catch { /* not JSON */ }
  if (/insufficient_quota|billing/.test(code)) return 'S-a terminat creditul OpenAI. Adaugă credit în contul OpenAI și încearcă din nou.'
  if (status === 401 || status === 403) return 'OpenAI nu acceptă cheia (secretul OPENAI_API_KEY din Amplify).'
  if (/moderation|content_policy/.test(code)) return 'OpenAI nu a vrut să facă imaginea asta. Încearcă din nou sau alege o poză.'
  if (status === 429) return 'Sunt prea multe cereri acum. Încearcă din nou peste un minut.'
  return FAILED
}

type Picture = {
  prompt: string
  size: '1024x1024' | '1536x1024'
  /** Pictures whose style to follow (JPEG, base64). */
  references?: { name: string; data: string }[]
  /** How long to wait for OpenAI: less than the function's own timeout. */
  timeoutMs: number
}

/** Makes one picture (JPEG). */
export async function makePicture(key: string, model: string, { prompt, size, references = [], timeoutMs }: Picture): Promise<Buffer> {
  const options = { model, prompt, size, quality: 'medium', output_format: 'jpeg', output_compression: 85 }
  const headers: Record<string, string> = { Authorization: `Bearer ${key}` }
  let body: string | FormData
  if (references.length) {
    body = new FormData()
    for (const [name, value] of Object.entries(options)) body.set(name, String(value))
    for (const r of references) body.append('image[]', new Blob([Buffer.from(r.data, 'base64')], { type: 'image/jpeg' }), `${r.name}.jpg`)
  } else {
    headers['Content-Type'] = 'application/json'
    body = JSON.stringify(options)
  }
  const res = await fetch(`${API}/${references.length ? 'edits' : 'generations'}`, { method: 'POST', headers, body, signal: AbortSignal.timeout(timeoutMs) })
    .catch((err: Error) => {
      console.error('OpenAI did not answer', err)
      throw new Error(FAILED)
    })
  if (!res.ok) {
    const answer = await res.text().catch(() => '')
    console.error('OpenAI refused the picture', res.status, answer.slice(0, 500))
    throw new Error(refusal(res.status, answer))
  }
  const out = await res.json() as { data?: { b64_json?: string }[]; usage?: unknown }
  const b64 = out.data?.[0]?.b64_json
  if (!b64) throw new Error(FAILED)
  console.log('picture made', JSON.stringify(out.usage ?? {}))
  return Buffer.from(b64, 'base64')
}
