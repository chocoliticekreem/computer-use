# Strategy: moat, problem, UX

## 1. H Company moat: what to lean into (all true, sourced)

| | Holo4 27B | Holo4 35B-A3B | Opus 5.5 | GPT-6 Astra |
|-|-|-|-|-|
| OSWorld | **85.2%** | 80.8% | n/a | n/a |
| OSWorld 2.0 | 61.7% | 30.9% | 81.8% | 73.5% |
| $ per task (OSWorld 2.0) | **$1.22** | $0.61 | $8.48 | $9.07 |
| $ per 1M tokens (in / out) | $0.40 / $3.00 | $0.30 / $2.00 | $4 / $20 | ~$10 / $50 |
| Weights | open (CC BY-NC) | **Apache 2.0** | closed | closed |

- **Cheap enough to run on every customer.** Holo4 27B costs $0.08 per task on OSWorld, about 7x less per task than Opus 5.5 on OSWorld 2.0. Source: https://hcompany.ai/newsroom/holo4
- **Auditable.** Every benchmark run is public at https://trajectories.hcompany.ai/
- **EU sovereign.** It has an EU region with region-locked keys and has run on the AWS European Sovereign Cloud since 16 Nov 2026.
- **One model for GUI, code and tool calls**, managed for you. It runs in a cloud browser, on the user's own machine or signed-in Chrome, or on Workstation. Custom tools, tool approvals, mid-run steering, vaults and a live agent view are built in.
- **Compatible.** The Models API is OpenAI-compatible, with Python, TypeScript and CLI SDKs.

**Pitch lines:**
- "Within a point of the frontier on OSWorld, at 8 cents a task. Cheap enough to run on every customer, not just the hard tickets."
- "Don't trust us, replay it: every Holo4 benchmark run is public."
- "EU endpoint. The agent stops for a human before it touches money."

**Don't say:**
- That it matches Opus on long workflows. Opus scores 81.8% to Holo4's 61.7% on OSWorld 2.0, and Holo4's strict success rate there is only 41.5%.
- "Apache 2.0" for the 27B. Its licence is CC BY-NC.
- That it is independently verified. The numbers come from H's own harness.
- That rivals lack these features. We haven't checked.

## 2. The API-proof test

The problem must need computer use structurally, so that a future API couldn't replace it. At least one of these has to hold:
1. **The counterparty is adversarial.** It profits from the friction, so it will never ship an API.
2. **Long tail.** There are thousands of different UIs.
3. **The UI is the product.** The job is guiding or teaching a human, or checking what a human sees.
4. **The data is only behind the user's own logged-in session or legacy app.**

## 3. Ideas, ranked

### 1. Exit Wizard (recommended)

**Pitch:** "Cancel anything. Watch it beat every trap."

**Evidence:**
- **Unwanted subscriptions:** 9.7m in the UK, costing £1.6bn a year, £602m of it from free trials that rolled over (gov.uk impact assessment).
- **Cancel flows:** an average of 6.2 dark patterns and 6.7 clicks per cancellation.
- **Fear of cancelling:** 54% of people have avoided a signup because of it (Citizens Advice).
- **Unused subscriptions:** £688m a year.

**Why no API can replace it:** the company is the opponent. Each retention screen earns it money. Even the UK DMCC subscription rules (reported start Jan 2027, to be checked on gov.uk) only require a straightforward route through the company's own website, not machine access.

**Modes:**
- **Retention Hunter:** walk the flow to reveal the hidden discount, then abort.
- **Trap Audit (B2B):** score a company's cancel flow before the regulator does.

### 2. DelayBack

UK261 flight-delay claims. 3.4m UK passengers were owed up to £520 in 2024, and about 70% never claim. Airlines lose money on every claim, and each airline's form is different.

### 3. Hand-on-Shoulder

A voice guide for older users on GP and council portals. 29% of people aged 75+ rarely or never go online. It overlaps with the Paris winners (voice copilot, ghost cursor), so it scores lower on originality.

## 4. UX: make it stupidly good

- **Split screen.** Our UI on the left, the live H agent view on the right (`agent_view_url`).
- **Trap feed.** Each dark pattern pops up as a labelled card ("Guilt-trip button", "Buried menu, 3 levels deep") and adds to a counter.
- **Voice in and out** with ElevenLabs: "Cancel StreamFlix." … "Done. You'll save £143 a year."
- **Approval gate.** A custom tool pauses before the irreversible click, with a big Approve / Keep button.
- **Proof locker.** A screenshot of the confirmation, the time, the reference number, and a one-click complaint letter if the company stalls.
- **Reliability.** The demo runs against our own mock "StreamFlix" with six traps, so no captchas and no flakiness. Show a real logged-in flow only as a bonus.

**Judging fit:**
- Computer use (25%): the screen is the opponent.
- Reliability (25%): we control the target site.
- UX and user control (10%): the approval gate.
- Originality (15%): the trap labels.

---

## 5. Decision (11:30): **Tomer**

Tomer handles your app-only customer service on your real iPhone. It drives the actual apps through macOS iPhone Mirroring, using the H desktop agent, which works from pixels.

**Ideas killed on the way, all because the product already exists:**

| Idea | Already done by |
|-|-|
| Cancellation agent | Rocket Money Rowan, Pine, Kudos |
| UK261 flight-delay claims | AirHelp |
| Support-ticket bug repro | ClickUp, Relevance, Osloq |
| Synthetic-user UX audits | ShopOwl, Zaplens |
| Insurance claim pack | Everyone will build this |
| Phone QA and onboarding teardowns | Understudy, ScreensDesign, MobAI, qa.tech |
| Help-video generation | Tella, Videate, Clueso |
| Ride-hailing fare comparison | Google Maps, Citymapper |

**Why Tomer survives:**
- **Adversarial counterparty.** Companies profit when you give up on an in-app refund, so they will never expose a "refund" API or App Intent.
- **Out of reach of a simulator.** A simulator can't install Deliveroo, doesn't have your account or your order, and has no camera roll.
- **Only pixels get in.** iOS is closed to third-party agents, so the only route is the mirrored screen. ChatGPT agent and Claude in Chrome are bound to the browser.
- **No product does this.** Pine makes phone calls only, Revolut AIR is the company's own bot, and mirroir-mcp is plumbing, not a product.

**Riskiest assumption, spike first.** Can the H desktop agent reliably drive the iPhone Mirroring window from opening Deliveroo through to Help → Missing item? Kill the idea if not.
