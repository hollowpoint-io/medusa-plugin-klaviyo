import { z } from "@medusajs/framework/zod"

export const PostKlaviyoSubscribeSchema = z.object({
  email: z.string().trim().email().max(254),
  source: z
    .string()
    .trim()
    .regex(/^[a-z0-9][a-z0-9_-]{0,63}$/, "Invalid subscribe source"),
  company: z.string().max(200).optional(),
})

export type PostKlaviyoSubscribeBody = z.infer<
  typeof PostKlaviyoSubscribeSchema
>
