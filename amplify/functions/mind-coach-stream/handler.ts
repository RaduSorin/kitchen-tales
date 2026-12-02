import { BedrockRuntimeClient, ConverseStreamCommand } from '@aws-sdk/client-bedrock-runtime'
import type { Writable } from 'node:stream'
import { MODEL_ID } from '../../shared/model'
import type { CoachInput } from '../../shared/mindCoach'
import { CHAT_MAX_TOKENS, chatSystem, count, inEnglish, turns } from '../mind-coach/handler'
import { Unauthorized, verifyIdToken } from './jwt'

// The Lambda runtime's streaming helpers (global in Node.js runtimes with response streaming).
declare const awslambda: {
  streamifyResponse: (fn: (event: UrlEvent, stream: Writable) => Promise<void>) => unknown
  HttpResponseStream: { from: (stream: Writable, meta: { statusCode: number; headers?: Record<string, string> }) => Writable }
}

type UrlEvent = { headers?: Record<string, string | undefined>; body?: string; isBase64Encoded?: boolean; requestContext?: { http?: { method?: string } } }

const bedrock = new BedrockRuntimeClient({})

/** One JSON object per line: {"t": "…"} for each piece of the answer, then {"done": true}, or
 * {"error": "…"} when something went wrong after the answer started. */
const line = (stream: Writable, value: object) => stream.write(`${JSON.stringify(value)}\n`)

function open(stream: Writable, statusCode: number) {
  return awslambda.HttpResponseStream.from(stream, { statusCode, headers: { 'Content-Type': 'application/x-ndjson; charset=utf-8', 'Cache-Control': 'no-store' } })
}

export const handler = awslambda.streamifyResponse(async (event, responseStream) => {
  if (event.requestContext?.http?.method !== 'POST') {
    const out = open(responseStream, 405)
    out.end()
    return
  }

  let sub: string
  try {
    const token = (event.headers?.authorization ?? '').replace(/^Bearer\s+/i, '')
    sub = await verifyIdToken(token, process.env.AWS_REGION!, process.env.USER_POOL_ID!, process.env.USER_POOL_CLIENT_ID!)
  } catch (err) {
    console.log('mind-coach-stream unauthorized', { reason: err instanceof Unauthorized ? err.message : 'jwks' })
    const out = open(responseStream, 401)
    line(out, { error: 'Unauthorized' })
    out.end()
    return
  }

  let input: CoachInput
  try {
    const body = event.isBase64Encoded ? Buffer.from(event.body ?? '', 'base64').toString('utf8') : (event.body ?? '')
    input = JSON.parse(body) as CoachInput
    if (input.kind !== 'chat') throw new Error('kind')
  } catch {
    const out = open(responseStream, 400)
    line(out, { error: 'Bad request' })
    out.end()
    return
  }

  const out = open(responseStream, 200)
  try {
    await count(sub, inEnglish(input))
    const started = Date.now()
    const res = await bedrock.send(new ConverseStreamCommand({
      modelId: MODEL_ID,
      system: chatSystem(input),
      messages: turns(input.messages),
      inferenceConfig: { maxTokens: CHAT_MAX_TOKENS, temperature: 0.7 },
    }))
    let first: number | undefined
    for await (const event of res.stream ?? []) {
      const text = event.contentBlockDelta?.delta?.text
      if (text) {
        first ??= Date.now() - started
        line(out, { t: text })
      }
      if (event.metadata) {
        const u = event.metadata.usage
        console.log('mind-coach-stream', { in: u?.inputTokens, out: u?.outputTokens, cacheRead: u?.cacheReadInputTokens, firstMs: first, ms: event.metadata.metrics?.latencyMs })
      }
    }
    line(out, { done: true })
  } catch (err) {
    // The monthly limit and Bedrock errors: the message is for the person, as with mind-coach.
    line(out, { error: err instanceof Error ? err.message : 'Error' })
  }
  out.end()
})
