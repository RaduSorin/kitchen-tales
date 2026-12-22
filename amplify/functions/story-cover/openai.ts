// The OpenAI image API, called directly (Bedrock does not offer it).
import { DAY, NIGHT } from './references'
import { imagePrompt } from './style'

const API = 'https://api.openai.com/v1/images/edits'

/** The key from the secret, or undefined while it is not set (Amplify leaves a placeholder then). */
export function apiKey(): string | undefined {
  const k = process.env.OPENAI_API_KEY?.trim()
  return k && !k.startsWith('<') ? k : undefined
}

/** Why OpenAI refused, in Romanian (shown in the app). */
export function refusal(status: number, body: string): string {
  let code = ''
  try {
    const e = (JSON.parse(body) as { error?: { code?: string | null; type?: string | null } }).error
    code = `${e?.code ?? ''} ${e?.type ?? ''}`
  } catch { /* not JSON */ }
  if (/insufficient_quota|billing/.test(code)) return 'S-a terminat creditul OpenAI. Adaugă credit în contul OpenAI și încearcă din nou.'
  if (status === 401 || status === 403) return 'OpenAI nu acceptă cheia (secretul OPENAI_API_KEY din Amplify).'
  if (/moderation|content_policy/.test(code)) return 'OpenAI nu a vrut să deseneze scena asta. Încearcă din nou sau alege o poză.'
  if (status === 429) return 'Sunt prea multe cereri acum. Încearcă din nou peste un minut.'
  return 'Nu am putut desena coperta. Încearcă din nou.'
}

/** Paints the scene as a square cover (JPEG). */
export async function paint(key: string, model: string, scene: string): Promise<Buffer> {
  const form = new FormData()
  form.set('model', model)
  form.set('prompt', imagePrompt(scene))
  form.set('size', '1024x1024')
  form.set('quality', 'medium')
  form.set('output_format', 'jpeg')
  form.set('output_compression', '85')
  for (const [name, data] of [['day', DAY], ['night', NIGHT]]) {
    form.append('image[]', new Blob([Buffer.from(data, 'base64')], { type: 'image/jpeg' }), `${name}.jpg`)
  }
  const res = await fetch(API, { method: 'POST', headers: { Authorization: `Bearer ${key}` }, body: form, signal: AbortSignal.timeout(130_000) })
  if (!res.ok) {
    const body = await res.text().catch(() => '')
    console.error('OpenAI refused the cover', res.status, body.slice(0, 500))
    throw new Error(refusal(res.status, body))
  }
  const out = await res.json() as { data?: { b64_json?: string }[]; usage?: unknown }
  const b64 = out.data?.[0]?.b64_json
  if (!b64) throw new Error('Nu am putut desena coperta. Încearcă din nou.')
  console.log('cover painted', JSON.stringify(out.usage ?? {}))
  return Buffer.from(b64, 'base64')
}
