import { clientKeyFromHeaders, createMemoryRateLimiter } from "../rate-limit"

describe("clientKeyFromHeaders", () => {
  it("picks the rightmost untrusted hop to resist spoofed leading X-Forwarded-For values", () => {
    expect(
      clientKeyFromHeaders({ "x-forwarded-for": "1.1.1.1, 203.0.113.42" })
    ).toBe("203.0.113.42")
    expect(
      clientKeyFromHeaders(
        { "x-forwarded-for": "1.1.1.1, 203.0.113.42, 10.0.0.5" },
        2
      )
    ).toBe("203.0.113.42")
  })

  it("falls back to x-real-ip and then unknown", () => {
    expect(clientKeyFromHeaders({ "x-real-ip": "198.51.100.9" })).toBe(
      "198.51.100.9"
    )
    expect(clientKeyFromHeaders({})).toBe("unknown")
  })
})

describe("createMemoryRateLimiter", () => {
  it("enforces max hits within a window and recovers after expiry", () => {
    let now = 1_000
    const limiter = createMemoryRateLimiter(2, 60_000, { now: () => now })

    expect(limiter.consume("a")).toBe(true)
    expect(limiter.consume("a")).toBe(true)
    expect(limiter.consume("a")).toBe(false)

    now += 61_000
    expect(limiter.consume("a")).toBe(true)
  })

  it("evicts expired and oldest entries to stay bounded under unique-IP floods", () => {
    let now = 1_000
    const limiter = createMemoryRateLimiter(5, 10_000, {
      maxEntries: 3,
      now: () => now,
    })

    limiter.consume("ip1")
    limiter.consume("ip2")
    limiter.consume("ip3")
    expect(limiter.size).toBe(3)

    limiter.consume("ip4")
    expect(limiter.size).toBe(3)

    now += 15_000
    limiter.consume("ip5")
    expect(limiter.size).toBeLessThanOrEqual(3)
  })
})
