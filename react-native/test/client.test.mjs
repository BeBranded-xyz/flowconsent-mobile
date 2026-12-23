import { test } from 'node:test'
import assert from 'node:assert/strict'
import { can, createClient, DENIED } from '../lib/client.js'

const decision = (allowed, services = {}) => ({ ...DENIED, allowed: { functional: true, ...allowed }, services, reason: 'ok', hasValidConsent: true })

test('denied by default, by category and by service', () => {
  assert.equal(can(DENIED, 'analytics'), false)
  assert.equal(can(DENIED, 'functional'), true)
  assert.equal(can(DENIED, 'hotjar'), false)
  assert.equal(can(DENIED, 'constructor'), false)
  assert.equal(can(decision({}, { hotjar: true }), 'hotjar'), true)
})

test('every change reaches the listeners, until they are removed', async () => {
  const calls = []
  const client = createClient({
    configure: async (...args) => void calls.push(args),
    readConsent: async () => DENIED,
    setConsent: async (analytics, marketing, preferences, services) => {
      calls.push([analytics, marketing, preferences, services])
      return decision({ analytics, marketing })
    },
    withdrawConsent: async () => decision({ analytics: false }),
  })
  await client.configure({ licenseCode: 'L', workerUrl: 'https://w' })
  let seen = 0
  const remove = client.addChangeListener(() => seen++)
  await client.setConsent({ analytics: true, marketing: false })
  assert.deepEqual(calls, [['L', 'https://w'], [true, false, false, {}]])
  assert.equal(can(client.getDecision(), 'analytics'), true)
  await client.withdrawConsent()
  assert.equal(can(client.getDecision(), 'analytics'), false)
  remove()
  await client.setConsent({ analytics: true, marketing: true })
  assert.equal(seen, 2)
})

test('a new configuration is followed by a fresh decision', async () => {
  let reads = 0
  const client = createClient({
    fetchRemoteConfig: async (country) => ({ configHash: 'h2', country }),
    readConsent: async () => (reads++, { ...DENIED, reason: 'version_mismatch' }),
  })
  assert.deepEqual(await client.fetchRemoteConfig(), { configHash: 'h2', country: null })
  assert.equal(reads, 1)
  assert.equal(client.getDecision().reason, 'version_mismatch')
})
