# Price Audit: plan

**One line:** real iPhones, each logged into a different kind of user, check the *same* ride, basket or product at the *same moment*. We record the price each one is shown and track it over time. That shows who gets charged what.

---

## 1. What we're testing

| Question | How we answer it |
|---|---|
| Do different users see different prices for the same thing at the same time? | Run the same item on N phones within 60s of each other and compare. |
| Is the gap real or just noise? | Run the same item twice on the same phone (the baseline). A gap only counts if it's bigger than that noise and repeats across time slots. |
| What causes the gap? | Change one thing at a time: account history, device, battery, app version, area. |
| How do prices move over time? | A scheduled watchlist of specific items, checked every 30–60 minutes. |

## 2. Apps and items to track (the watchlist)

Start small: **3 apps, 2–3 items each.** Every item is fixed and repeatable.

| App | Item | Fields we capture | Check every |
|---|---|---|---|
| Uber | Old Street station → King's Cross, UberX, "now" | price, ETA, surge or "busy" label, any promo | 30 min |
| Bolt | same route | price, ETA, promo | 30 min |
| Deliveroo | one fixed restaurant + fixed basket (e.g. a specific meal), delivered to a fixed address | item price, delivery fee, service fee, small-order fee, total, ETA, promos | 60 min |
| Uber Eats | same restaurant and basket | same as Deliveroo | 60 min |
| Sainsbury's / Tesco app | 5 fixed products (Nectar/Clubcard prices) | shelf price, member price, personalised offer | daily |
| Temu / Shein / Amazon | 3 fixed product URLs | price, "discount" shown, coupon offered | daily |

Store items as data, not code: `watchlist.yaml`.

```yaml
- id: uber_oldst_kx
  app: uber
  kind: ride
  pickup: "Old Street Station, London"
  dropoff: "King's Cross Station, London"
  product: UberX
  every_min: 30
- id: roo_mcd_oldst
  app: deliveroo
  kind: basket
  restaurant: "McDonald's - Old Street"
  items: ["Big Mac Meal"]
  address: "<fixed test address>"
  every_min: 60
```

## 3. Personas (one per phone)

Keep everything the same except the thing being tested. Run all phones on the same Wi-Fi and the same addresses.

| Phone | Persona | What's different |
|---|---|---|
| P1 | Brand new account | no history |
| P2 | Loyal user | real order and ride history (Arvin's own accounts) |
| P3 | Lapsed user | account with nothing for 60+ days |
| P4 | Same account as P1 on a different device | tests whether the device matters (older vs newer iPhone) |
| P5 | Same account, low battery (<20%) | tests the low-battery myth |
| P6 | **Control:** same account as P2 | the baseline. Should match P2, and any gap is noise. |

Note: we can only test personas we really have. Use our own accounts and never fake identities. A new account means a real sign-up done by Arvin.

## 4. How it runs

```
watchlist.yaml ──► scheduler ──► orchestrator ──► Zeptap MCP (http://127.0.0.1:47801/mcp)
                                     │                 └─ iPhones P1..P6
                                     ▼
                          extractor (accessibility text first, vision as fallback)
                                     ▼
                     observations DB (SQLite → Postgres later)
                                     ▼
                          analysis + live dashboard
```

### 4a. One app script ("playbook") per app
Each playbook is a short script in our orchestrator that calls Zeptap's tools (`open_app`, `tap_text`, `type_text`, …). It takes the phone to the **quote screen** and stops there:

- **Uber:** `launch_app` → tap "Where to?" → `type_text` dropoff → set pickup → wait for product list → **stop on the price list**.
- **Deliveroo / Uber Eats:** search restaurant → open → add the fixed items → open basket → **stop on the basket total** (never tap checkout).
- **Supermarket:** search product → open product page → **stop**.

Wherever possible, use `find_text` / `tap_text` (OCR), not pixel positions. Phones have different screen sizes.

### 4b. Line them up
1. Every phone runs its playbook up to *one step before* the quote. For rides, that's the dropoff typed but not submitted.
2. A barrier waits until every phone reports it's ready, or times out after 90s.
3. The orchestrator sends the final tap to all phones at once (parallel Zeptap `tap` calls, one per phone).
4. Each phone captures within 5s: a `screenshot` plus the accessibility text from `find_text`.
5. Then **swap the order** on the next run, so no phone is always first.

### 4c. Pull out the numbers
- **First choice:** accessibility labels from `find_text`. That gives exact strings like "£12.40", "UberX", "3 min".
- **Fallback:** a vision model reads the screenshot into a strict JSON format:

```json
{"item_id":"uber_oldst_kx","phone":"P2","ts":"...","product":"UberX",
 "price_gbp":12.40,"price_range":null,"eta_min":3,"surge_label":null,
 "fees":{"delivery":null,"service":null},"promo_text":null,
 "screenshot":"shots/....png","confidence":0.97}
```

- Keep **every screenshot**. They're the evidence. If confidence is low, the row goes to a human to check.

### 4d. Storage
- `observations`: item_id, run_id, phone, persona, app, app_version, ts, price, fees_json, eta, promo, surge, screenshot_path, confidence
- `runs`: run_id, item_id, started_at, phones_ready, spread_seconds (how far apart the captures were)
- `phones`: phone, model, iOS, battery, network

### 4e. Analysis
- For each run: **spread** = max price − min price across phones, and also as a percentage.
- **Noise level** = the gap between P2 and P6, the identical accounts. Report anything larger as a real gap only if it repeats in at least 70% of runs for that item.
- For each persona over time: median price relative to P2, with a confidence interval (paired comparison per run).
- Fee breakdown: do personas differ on item price, or only on fees and promos?

### 4f. Dashboard
- A grid of live phone screens (from `screenshot`) during a run.
- A table for each item: phones as columns, price shown, the gap from the control.
- A chart of the gap over time.
- "Evidence" view: the screenshots side by side for any run with a gap.

## 5. Safety rules (enforced in code, not just written here)

- **Never pay or confirm.** Add a guard in front of every tap that blocks any target text matching `Confirm|Request|Place order|Pay|Checkout|Book|Buy now`. Playbooks end on quote screens only.
- Use our own real accounts only. No fake identities, no mass account creation, no scraping other people's data.
- Keep traffic light: a few checks per item per hour, like a normal user.
- Read-only: no reviews, no messages, no engagement.
- Before publishing anything, check the apps' terms, and have a lawyer check before selling any data.
- Treat results as "observed differences", not "proven discrimination", until they repeat over weeks with the noise baseline beaten.

## 6. Hackathon build (48 hours)

**Fri night (4h)**
- [ ] Repo skeleton, `watchlist.yaml`, SQLite schema.
- [ ] Uber playbook working on 1 phone and reaching the quote screen reliably 5 times in a row.
- [ ] Price extraction from accessibility text for Uber.

**Sat (12h)**
- [ ] Barrier plus parallel final tap across 6 phones. Measure `spread_seconds`.
- [ ] Deliveroo basket playbook up to the basket total.
- [ ] Vision fallback plus confidence score.
- [ ] Scheduler: run the watchlist every 30 minutes overnight, so there's real data by Sunday.
- [ ] Payment guard plus a test that proves it blocks "Confirm".

**Sun (8h)**
- [ ] Analysis: spread, noise level, results by persona.
- [ ] Dashboard: live grid, item table, chart, evidence view.
- [ ] Demo script and slides (3 slides: the problem, live demo, overnight findings).

**Demo moment:** "Six phones, same Uber ride, right now." Hit go, and six quote screens appear on the big screen with the prices side by side. Then show the overnight chart: "the loyal account paid X% more in Y of Z checks", or "no difference found", which is still an honest result.

## 7. After the hackathon

1. Run it for 2–4 weeks to build a real dataset.
2. Add cities by typing different pickup addresses (no GPS faking).
3. Add apps: Bolt, Just Eat, Ryanair/easyJet (flight prices), Ticketmaster.
4. Possible buyers (check legal first):
   - Which? and other consumer groups
   - journalists
   - regulators (CMA)
   - funds (as a regulatory-risk signal; they check how data was collected)
5. Possible products:
   - "Price audit as a service" for regulators and media
   - a "fair price" badge for brands that can prove they don't vary prices by user

## 8. Open questions

- [ ] Which hackathon, and what are its rules on live demos with third-party apps?
- [ ] How many phones are free on the rack, and which models? (`list_phones`)
- [ ] Do we have a truly new, a loyal and a lapsed account for each app?
- [ ] Vision model for the fallback: Claude or GPT (DeepSeek on Azure can't read images).
