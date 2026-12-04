import { Router } from 'express'
import { pool } from '../db'
import { redis } from '../lib/redis'
import { env, release } from '../lib/env'
import { isMailEnabled, mailFalta } from '../lib/mailer'
import { storageMode, storageFalta } from '../lib/storage'
import { IA_LIGADA, IA_PROVEDOR } from '../lib/ia'
import { globalLimiter } from '../middleware/rateLimiter'

const PING_TIMEOUT_MS = 1500

function withTimeout<T>(p: Promise<T>, ms: number, label: string): Promise<T> {
  return Promise.race([p, new Promise<T>((_, rej) => setTimeout(() => rej(new Error(`${label} timeout ${ms}ms`)), ms))])
}

async function checkDb(): Promise<{ ok: boolean; latencyMs?: number; error?: string }> {
  const start = Date.now()
  try {
    await withTimeout(pool.query('SELECT 1'), PING_TIMEOUT_MS, 'db')
    return { ok: true, latencyMs: Date.now() - start }
  } catch (e: any) {
    return { ok: false, error: e?.message ?? 'unknown' }
  }
}

async function checkRedis(): Promise<{ ok: boolean; latencyMs?: number; error?: string }> {
  const start = Date.now()
  try {
    await withTimeout(
      redis.ping().then(() => undefined),
      PING_TIMEOUT_MS,
      'redis',
    )
    return { ok: true, latencyMs: Date.now() - start }
  } catch (e: any) {
    return { ok: false, error: e?.message ?? 'unknown' }
  }
}

export const healthRouter = Router()

healthRouter.get('/live', (_req, res) => {
  res.json({ status: 'ok', ts: new Date().toISOString() })
})

healthRouter.get(['/health', '/ready'], globalLimiter, async (_req, res) => {
  const [db, rd] = await Promise.all([checkDb(), checkRedis()])
  const ok = db.ok && rd.ok
  res.status(ok ? 200 : 503).json({
    status: ok ? 'ok' : 'degraded',
    ts: new Date().toISOString(),
    uptimeS: Math.round(process.uptime()),
    release,
    voiceCfg: !!env.LIVEKIT_URL,
    mailCfg: isMailEnabled(),
    mailFalta,
    storage: storageMode,
    storageFalta,
    botCfg: IA_LIGADA,
    botIa: IA_PROVEDOR,
    checks: { db, redis: rd },
  })
})
