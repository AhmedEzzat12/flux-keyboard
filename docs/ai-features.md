# AI features for Flux Keyboard

Research notes, October 2026. Checked against the iOS 27 SDK in Xcode 27 (framework headers),
plus a working test of Apple's on-device model inside the keyboard extension in the simulator.

## What the platform allows

| Capability | In a keyboard extension? | Notes |
|---|---|---|
| Apple on-device model (`FoundationModels`, `SystemLanguageModel`) | **Yes, verified** | Proofread runs it today. Needs Apple Intelligence on, an eligible device, and a supported language. No Full Access needed (no network). Small context window: work in chunks. |
| Apple Private Cloud Compute model (`PrivateCloudComputeLanguageModel`) | Probably, **untested** | New in the iOS 27 SDK. Same session API as the on-device model, larger model, runs on Apple's servers, has a per-user quota (`quotaUsage`). Needs network, so Full Access. |
| Translation (`TranslationSession(installedSource:target:)`) | Probably, **untested** | On-device, no UI needed since iOS 26. Only works for languages the user has downloaded. |
| NaturalLanguage (language ID, tagging, embeddings) | Yes | Cheap, instant, on-device. |
| Cloud LLM (Claude API) | Yes, with Full Access | Network is blocked without Full Access. Must go through our own server (never ship an API key in the app). |
| Microphone / voice | **No** | iOS doesn't give keyboards the mic. |
| Reading incoming messages (for smart replies) | **No** | Keyboards only see the text field they're typing into. Gboard's smart reply depends on Android notification access, which has no iOS equivalent. |

## Recommended features, on-device first

Each one degrades gracefully: on-device model → (optional) cloud → non-AI fallback.

| # | Feature | Engine | Effort | Why it's worth it |
|---|---|---|---|---|
| 1 | **Proofread** (done) | On-device, rule-based fallback | Shipped | Catches real-word errors ("rite" → "right") that spellcheck can't. |
| 2 | **Rewrite tones**: friendly, professional, shorter, longer, emojify | On-device | Small | Same plumbing as Proofread: one prompt per tone, reuse the review panel. |
| 3 | **Franco-Arabic → Arabic** ("ana 3ayez a7ki m3ak" → "أنا عايز أحكي معاك") | On-device if Arabic is supported, else cloud | Medium | Very common in Egyptian chat and missing from most keyboards. A rules table handles the digit letters (2/3/5/7/8/9); the model fixes spelling. |
| 4 | **Translate field** (English ↔ Arabic first) | Translation framework, cloud fallback | Small | Gboard has this. Free and on-device when the language pack is installed. |
| 5 | **Smart compose**: grey ghost text continuing the sentence | On-device | Medium | Run after a pause in typing, never on every key, to save battery. Show it in the suggestion strip, since keyboards can't draw inside the text field. |
| 6 | **Context emoji / kaomoji suggestions** | On-device | Small | Better than the keyword table for sentences like "can't wait for the weekend". |
| 7 | **Clipboard actions**: detect phone, address, date, tracking number; summarize long copies | `NSDataDetector` (no AI) + on-device | Small | Most of the value needs no model at all. |
| 8 | **"Ask" box**: type an instruction, get text back ("reply politely declining") | Cloud (Claude) or Apple PCC | Medium | The one feature that needs a bigger model. Uses the field's text as context. |

Not possible on iOS: voice typing, smart replies based on the conversation, Gboard's Emoji Kitchen (needs Google's image service).

## On-device: Apple Foundation Models

- **Availability:** check `SystemLanguageModel.default.availability`. It reports `deviceNotEligible`, `appleIntelligenceNotEnabled` or `modelNotReady`. Your iPhone 16 Pro Max is eligible.
- **Languages:** check `supportsLocale(...)` at runtime rather than hard-coding. Flux's Proofread already falls back to the dictionary when a language isn't supported. Whether Arabic is supported needs a check on your phone.
- **Limits:** a small model with a short context. Keep prompts tight, chunk long text (Proofread uses ~1,200 characters per chunk), and keep a guard against over-rewriting.
- **Structured output:** `@Generable` types give typed results (useful for "3 rewrite options" or "list of detected dates").
- **Cost:** free, private, works offline.

## Cloud: Claude API

Prices are Anthropic's list prices per million tokens, from the Claude API reference dated 2026-10-06.

| Model | Input | Output | Fit for keyboard |
|---|---|---|---|
| Claude Haiku 5.5 (`claude-haiku-5-5`) | $0.10 | $0.50 | Fastest and cheapest. Good for rewrite, translate, Franco-Arabic, proofread. |
| Claude Sonnet 5.5 (`claude-sonnet-5-5`) | $2.00 | $10.00 | Better writing quality for long rewrites and the "Ask" box. |
| Claude Opus 5.5 (`claude-opus-5-5`) | $4.00 | $20.00 | Highest quality; slower and pricier than a keyboard usually needs. |

Rough cost of one proofread (about 200 tokens in, 200 out): Haiku 5.5 ≈ $0.00012, Sonnet 5.5 ≈ $0.0024, Opus 5.5 ≈ $0.0048. Which model to use is your call. Haiku is the natural default for typing-speed features, with a "better quality" option that switches to Sonnet or Opus.

Notes for the integration:
- **Never put an API key in the app.** A keyboard binary is easy to unpack. Run a small proxy (a Cloudflare Worker or a tiny server) that holds the key, checks the device with Apple's App Attest, and rate-limits per device.
- **Full Access is required** for any network call, so cloud features stay off until it's on.
- **Privacy:** send text only when the user taps an AI action, never keystrokes in the background. Show which engine handled the request, as the Proofread panel already does.
- **Prompt caching** won't help much. Keyboard prompts are short, below the minimum cacheable size (512–4,096 tokens depending on the model).
- **Latency:** stream the response so text starts appearing right away. The proxy should forward the stream rather than wait for the full answer.
- **Refusals:** Opus 5.5 and Sonnet 5.5 can stop with `stop_reason: "refusal"`; handle it and fall back to the on-device result.

## Suggested order

1. Rewrite tones (reuses Proofread).
2. Franco-Arabic → Arabic.
3. Translate field.
4. Test Apple's Private Cloud Compute model inside the extension. If it works, it may cover the "Ask" box without running our own server.
5. Claude proxy and the "Ask" box, only if Apple's models fall short (most likely for Arabic quality).
