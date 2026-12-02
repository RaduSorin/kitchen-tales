import { generateKeyPairSync, sign } from 'node:crypto'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { verifyIdToken } from '../amplify/functions/mind-coach-stream/jwt'

// The streaming chat checks the Kitchen Tales ID token itself (its function URL is public).
const region = 'eu-central-1'
const pool = 'eu-central-1_test'
const client = 'client123'
const issuer = `https://cognito-idp.${region}.amazonaws.com/${pool}`
const { privateKey, publicKey } = generateKeyPairSync('rsa', { modulusLength: 2048 })
const jwk = { ...publicKey.export({ format: 'jwk' }), kid: 'k1', alg: 'RS256', use: 'sig' }
vi.stubGlobal('fetch', vi.fn(async () => ({ json: async () => ({ keys: [jwk] }) })))

const b64 = (v: object) => Buffer.from(JSON.stringify(v)).toString('base64url')
function token(claims: object, kid = 'k1') {
  const head = `${b64({ alg: 'RS256', kid })}.${b64(claims)}`
  return `${head}.${sign('RSA-SHA256', Buffer.from(head), privateKey).toString('base64url')}`
}
const good = { sub: 'abc', iss: issuer, aud: client, token_use: 'id', exp: Math.floor(Date.now() / 1000) + 600 }
const check = (t: string) => verifyIdToken(t, region, pool, client)

describe('verifyIdToken', () => {
  afterEach(() => vi.clearAllMocks())

  it('accepts a valid ID token and returns its sub', async () => {
    await expect(check(token(good))).resolves.toBe('abc')
  })
  it('rejects an expired token', async () => {
    await expect(check(token({ ...good, exp: 1000 }))).rejects.toThrow('expired')
  })
  it('rejects another app, an access token and another pool', async () => {
    await expect(check(token({ ...good, aud: 'other' }))).rejects.toThrow('claims')
    await expect(check(token({ ...good, token_use: 'access' }))).rejects.toThrow('claims')
    await expect(check(token({ ...good, iss: 'https://evil' }))).rejects.toThrow('claims')
  })
  it('rejects a changed payload and an unknown key', async () => {
    const [h, , s] = token(good).split('.')
    await expect(check(`${h}.${b64({ ...good, sub: 'someone-else' })}.${s}`)).rejects.toThrow('signature')
    await expect(check(token(good, 'k2'))).rejects.toThrow('kid')
  })
  it('rejects garbage', async () => {
    await expect(check('')).rejects.toThrow()
    await expect(check('a.b')).rejects.toThrow()
  })
})
