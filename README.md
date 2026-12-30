# @hollowpoint/medusa-plugin-klaviyo

Consent-first, privacy-safe [Klaviyo](https://www.klaviyo.com) integration for [Medusa](https://medusajs.com) v2: Started Checkout / Placed Order events, consent sync, and a honeypot newsletter endpoint.

Authored by Billy Mahmood. Maintained by [Hollowpoint](https://hollowpoint.io). MIT licensed.

> Migrating from the legacy `@hollowpoint-io/medusa-plugin-klaviyo@0.1.0` package? Replace the package name with `@hollowpoint/medusa-plugin-klaviyo` in `package.json` and `medusa-config.ts`. No database migrations are required.

## Install

```bash
npm install @hollowpoint/medusa-plugin-klaviyo
```

```ts
// medusa-config.ts
module.exports = defineConfig({
  plugins: [
    {
      resolve: "@hollowpoint/medusa-plugin-klaviyo",
      options: {
        api_key: process.env.KLAVIYO_API_KEY,
        list_id: process.env.KLAVIYO_LIST_ID,
        storefront_url: process.env.STOREFRONT_URL,
        // revision: "2026-07-15",
        // source_name: "Medusa",
        // product_path: "/products/{handle}",
        // checkout_path: "/checkout",
        // order_path: "/account/orders/{order_id}",
        // allowed_sources: ["homepage", "product-unavailable", "footer"],
        // rate_limit: { max: 5, window_ms: 60_000, max_entries: 10_000, trusted_proxy_hops: 1 },
      },
    },
  ],
})
```

No migrations. If the plugin is installed without `api_key` / `list_id` / `storefront_url`, subscribers no-op and the subscribe route returns `503`.

Built and tested against Medusa `>=2.17 <3`.

## What you get

- `cart.updated` → **Started Checkout** (once the cart has `metadata.checkout_started_at`)
- `order.placed` → **Placed Order**
- Idempotency stamps on cart/order metadata (`klaviyo_started_checkout_sent_at`, `klaviyo_placed_order_sent_at`)
- Consent bulk jobs, including Shopify `shopify_email_marketing_state` fallback for migrated stores
- `POST /store/klaviyo/subscribe` with honeypot `company` field and configurable `allowed_sources`
- PII-safe error handling: Klaviyo response bodies are never logged

## Host metadata contract

This plugin is **consent-first** and deliberately does not assume marketing opt-in. Wire these two metadata stamps in your storefront/checkout:

1. **Started Checkout trigger:** stamp `cart.metadata.checkout_started_at` (ISO-8601 timestamp) when the shopper enters checkout with an email on the cart:
   ```ts
   await sdk.store.cart.update(cartId, {
     email,
     metadata: { checkout_started_at: new Date().toISOString() },
   })
   ```
2. **Marketing consent fields** (on `cart.metadata`, `order.metadata`, or `customer.metadata`):
   - `marketing_opt_in`: `boolean`
   - `marketing_consent_touched`: `boolean` (set `true` when the shopper explicitly interacts with a consent checkbox)
   - `marketing_consent_updated_at`: ISO-8601 timestamp
   - `klaviyo_email_marketing_state` or migrated `shopify_email_marketing_state`: `"subscribed"` \| `"unsubscribed"`

## Options

| Option | Required | Default | Notes |
|---|---|---|---|
| `api_key` | yes* | | Klaviyo private key |
| `list_id` | yes* | | List ID for subscribe/unsubscribe jobs |
| `storefront_url` | yes* | | Base URL for product/checkout/order links |
| `revision` | no | `2026-07-15` | Klaviyo API revision (`YYYY-MM-DD`) |
| `source_name` | no | `Medusa` | Prefix for `custom_source` |
| `product_path` | no | `/products/{handle}` | `{handle}` placeholder |
| `checkout_path` | no | `/checkout` | Checkout link path |
| `order_path` | no | `/account/orders/{order_id}` | `{order_id}` placeholder |
| `allowed_sources` | no | `["homepage", "product-unavailable"]` | Allowed `source` slugs for `POST /store/klaviyo/subscribe` |
| `rate_limit` | no | off | Bounded in-memory limiter (`max`, `window_ms`, `max_entries`, `trusted_proxy_hops`); single-process only — prefer an edge limiter in multi-instance setups |

\*Required for the plugin to send. Missing options degrade silently.

## Subscribe

```http
POST /store/klaviyo/subscribe
x-publishable-api-key: pk_...
Content-Type: application/json

{ "email": "customer@example.com", "source": "homepage", "company": "" }
```

A non-empty `company` is treated as a honeypot bot submission and returns `202` without calling Klaviyo.

## Develop

```bash
npm install
npm test
npm run build
npm run dev
```

## Built & Maintained by Hollow Point

Built and maintained by **[Hollow Point](https://hollowpoint.io/?utm_source=github&utm_medium=readme&utm_campaign=medusa_plugins&utm_content=klaviyo)** — a UK ecommerce engineering consultancy and **[Official Medusa Expert](https://medusajs.com/experts/hollowpoint-io)**.

We extract and open-source these MIT Medusa.js v2 plugins from real Shopify-to-Medusa.js builds so engineering teams do not have to rebuild core commerce primitives from scratch.

**Need engineering help on a live Medusa.js store?**

- **Shopify-to-Medusa.js migrations:** full data migration (products, customers, order history, redirects, and content), custom Next.js storefronts, and Medusa Cloud deployment — [Ecommerce Migrations](https://hollowpoint.io/ecommerce-migration?utm_source=github&utm_medium=readme&utm_campaign=medusa_plugins&utm_content=klaviyo)
- **Custom MedusaJS plugins & integrations:** ERPs, fulfilment and WMS, custom payment gateways, B2B/wholesale workflows, and ongoing upgrade retainers — [MedusaJS Development](https://hollowpoint.io/medusa-development?utm_source=github&utm_medium=readme&utm_campaign=medusa_plugins&utm_content=klaviyo)
- **Browse all 11 MIT plugins & live Medusa Admin screenshots:** [hollowpoint.io/medusa-plugins](https://hollowpoint.io/medusa-plugins?utm_source=github&utm_medium=readme&utm_campaign=medusa_plugins&utm_content=klaviyo)

**Get in touch:** email [hi@hollowpoint.io](mailto:hi@hollowpoint.io) or book a scoping call at [hollowpoint.io/contact](https://hollowpoint.io/contact?utm_source=github&utm_medium=readme&utm_campaign=medusa_plugins&utm_content=klaviyo).

## License

MIT. See [LICENSE](./LICENSE).
