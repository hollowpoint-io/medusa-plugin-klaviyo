# Changelog

## 0.2.0

- Published under the `@hollowpoint` npm scope (`@hollowpoint/medusa-plugin-klaviyo`).
- Harden in-memory subscribe rate limiter: extract rightmost untrusted `X-Forwarded-For` hop (configurable `trusted_proxy_hops`) and enforce bounded `max_entries` + expired-entry eviction.
- Add configurable `allowed_sources` option for `POST /store/klaviyo/subscribe` (defaults to `["homepage", "product-unavailable"]` for backwards compatibility).
- Document the host `checkout_started_at` and marketing consent metadata contract with integration examples.
- Trim unused Admin/CLI/test packages from `peerDependencies`, exclude test artifacts from tarballs, and add GitHub Actions OIDC release workflow.

## 0.1.0

Initial public release (under legacy `@hollowpoint-io` scope).
