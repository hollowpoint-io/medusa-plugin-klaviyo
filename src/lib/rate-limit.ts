export type MemoryRateLimiter = {
  consume: (key: string) => boolean
  readonly size: number
}

export type MemoryRateLimiterOptions = {
  maxEntries?: number
  now?: () => number
}

const DEFAULT_MAX_ENTRIES = 10_000

/**
 * Bounded single-process in-memory limiter with expired-entry eviction.
 * Fine for a single backend instance; for multi-instance deployments, enforce
 * rate limits at your edge or in a shared store.
 */
export function createMemoryRateLimiter(
  max: number,
  windowMs: number,
  options: MemoryRateLimiterOptions = {}
): MemoryRateLimiter {
  const maxEntries = Math.max(1, options.maxEntries ?? DEFAULT_MAX_ENTRIES)
  const getNow = options.now ?? Date.now
  const hits = new Map<string, number[]>()

  const pruneExpired = (now: number) => {
    for (const [entryKey, timestamps] of hits) {
      const fresh = timestamps.filter((t) => now - t < windowMs)
      if (fresh.length === 0) {
        hits.delete(entryKey)
      } else if (fresh.length !== timestamps.length) {
        hits.set(entryKey, fresh)
      }
    }
  }

  return {
    get size() {
      return hits.size
    },
    consume(key: string) {
      const now = getNow()
      const existing = hits.get(key)
      const recent = existing ? existing.filter((t) => now - t < windowMs) : []

      if (recent.length >= max) {
        hits.delete(key)
        hits.set(key, recent)
        return false
      }

      if (!existing && hits.size >= maxEntries) {
        pruneExpired(now)
        while (hits.size >= maxEntries) {
          const oldestKey = hits.keys().next().value
          if (oldestKey === undefined) break
          hits.delete(oldestKey)
        }
      }

      recent.push(now)
      hits.delete(key)
      hits.set(key, recent)
      return true
    },
  }
}

/**
 * Extract the client IP from the rightmost untrusted hop in X-Forwarded-For,
 * resisting client-spoofed leading entries. Defaults to 1 trusted reverse proxy
 * hop (e.g. Cloudflare / load balancer appending the connecting peer IP).
 */
export function clientKeyFromHeaders(
  headers: Record<string, unknown>,
  trustedProxyHops = 1
): string {
  const forwarded = headers["x-forwarded-for"]
  const raw = Array.isArray(forwarded) ? forwarded.join(",") : forwarded
  if (typeof raw === "string") {
    const parts = raw
      .split(",")
      .map((part) => part.trim())
      .filter(Boolean)
    if (parts.length > 0) {
      const hops = Math.max(1, Math.floor(trustedProxyHops))
      const index = Math.max(0, parts.length - hops)
      return parts[index] || "unknown"
    }
  }

  const realIp = headers["x-real-ip"]
  const single = Array.isArray(realIp) ? realIp[0] : realIp
  if (typeof single === "string" && single.trim()) {
    return single.trim()
  }

  return "unknown"
}
