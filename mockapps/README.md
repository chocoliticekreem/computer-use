# Mock apps

GTA-style parody iPhone apps for demoing Tomer (`src/tomer/`) on customer-side chores (refunds, disputes, price
checks, messaging sellers) without risking bans on real Deliveroo/Uber/eBay accounts. Everything is fake and local:
no network, no logins, no payments. Names, logos and colours are parodies, not imitations.

## Install

```bash
mockapps/install.sh                          # every app on the first available (paired) iPhone
mockapps/install.sh --all                    # every app on every available iPhone
mockapps/install.sh <UDID> [<UDID>...]       # specific phone(s)
mockapps/install.sh Grubroo FleeBay          # only some apps (use the target names below)
```

The script regenerates the icons (`uv run python mockapps/tools/icons.py`), runs `xcodegen generate`, then builds
each target for each phone and installs it with `devicectl`. It builds with `-allowProvisioningUpdates
-allowProvisioningDeviceRegistration`, so a phone that is new to team LZ9KLP6RDZ is registered on its first build.
The phone must be unlocked, with Developer Mode on (Settings > Privacy & Security > Developer Mode).

Requires Xcode, `xcodegen` (`brew install xcodegen`) and `uv`. The generated `MockApps.xcodeproj/`, `build/` and the
icon PNGs are not committed.

## Layout

- `project.yml`: xcodegen spec. One target per app from the `MockApp` template. Sources are `Shared/` plus
  `Apps/<Target>/`. Bundle id `dev.tomer.mock.<Target>`, iOS 17, portrait only, light mode.
- `Shared/Kit.swift`: brand config, TopBar, rows, buttons, choice rows, text box, photo placeholder,
  confirmation screen, chat view, tracking timeline, and the settings screen with **Reset demo data**.
  `DemoState` persists refunds, claims and messages in UserDefaults until reset.
- `Apps/<Target>/<Target>App.swift`: one file per app.
- `tools/icons.py`: draws each app icon with Pillow (simple shapes and a glyph).

Every app has **Settings** (from the Account/Profile tab) with **Reset demo data**, so you can rerun a demo from
scratch. After a flow completes, the order shows its new state (e.g. "Refund requested · GR-4xxxx") until reset.

## Apps and demo flows

Button labels in **bold** are the ones the agent taps. Irreversible ones are chosen to match Tomer's approval-gate
regex (`place order`, `request refund`, `submit`, `send`, `confirm`, `book`).

| Display name | Target | Parody of | Tagline |
|---|---|---|---|
| Eat Me | Grubroo | Deliveroo | "We come to you." |
| Ryde Me | Ryde | Uber | "Ryde or die." |
| FondleBay | FleeBay | eBay | |
| Strippd | Vented | Vinted | "Sell the clothes off your back." |
| Big Package | Nevri | Evri | "Your package. Eventually." |
| Lingbuy | Lingbuy | Joybuy | |
| Bonk | Bongo | Bolt | "Hop on." |
| Amazin | Amazin | Amazon | |
| Tease-co | Tesgo | Tesco (Clubcard → "Clubcrud") | "Every little helps (us)" |

### Eat Me (Grubroo): food delivery

- **Order:** Home → search ("Search Eat Me") or tap a restaurant (McDougal's Old Street, Nando-ish, Wok This Way,
  Pret-a-Mangle, Kebabylon, Greggles) → **Add** items → **View basket** (subtotal, delivery fee, service fee,
  small order fee under £12, total) → **Go to checkout** → **Place order** → "Order placed!" with reference and total.
- **Refund:** Orders → "McDougal's Old Street · Today, 12:41" (Big Mic Meal, Coca-Cola (Medium), Large Fries,
  McFlurrie) → **Get help** → **Missing item** → tick items → optional photo and note → **Request refund** →
  "Refund requested" with amount and reference `GR-4xxxx`.
- **Personalised pricing:** Account → Settings → "Pricing experiment (demo)" → **Account type: New / Loyal / Lapsed**
  (default Loyal). Loyal pays the highest delivery and service fees; on a £20 order the total is £21.99 (New),
  £23.09 (Lapsed) and £25.69 (Loyal). Set two phones to different types for the "same McDonald's, different
  price" demo.

### Ryde Me (Ryde): rides

Home → **Where to?** → pick King's Cross St Pancras, Heathrow Terminal 5, Shoreditch High Street, Camden Market,
The O2 or Buckingham Palace → ride list (RydeX with 20% promo strikethrough, Wait & Save, Ryde Comfort and RydeXL
with "Surge 1.4×", Ryde Exec, Ryde Donkey) → **Request RydeX** (label follows the selection) → sheet
**Confirm pickup** → "Finding your driver…" with **Cancel** → after ~7 s "Gary is on the way" with **Send a message
to Gary** (chat) and **Cancel ride** (confirm with **Yes, cancel**).

### FondleBay (FleeBay): marketplace

Tabs: Home, My FondleBay, Selling, Inbox.

- My FondleBay → **Purchases** → "Apple iPhone SE (3rd Gen) 64GB Black" (seller phonez4less_99, status
  "Not delivered — tracking stuck", sent via Big Package with a "Simple Delivery" banner and a stuck tracking
  timeline).
- **Contact seller** → chat with earlier messages, grey "Send a message..." field and a send arrow
  (accessibility label **Send**); sent bubbles persist.
- **I didn't receive it** → reason ("Tracking hasn't updated", …) → optional note → **Submit** →
  "Request opened" with reference `5-xxxxxxxxxx`. The order then shows "Request open".

### Strippd (Vented): second-hand clothes

Profile → **My orders** → "Carhartt jacket" ("Shipped, 2 days left to report a problem") → **I have an issue** →
**Parcel not received** → describe the problem (required) → optional screenshot → **Submit** → "Dispute opened"
with reference `VN-xxxxxx`. Also **Message seller** (chat) and **Everything is OK**.

### Big Package (Nevri): courier

Track tab: tracking number prefilled (`NV4826 1193 0057`) → **Track** → timeline ("Parcel is having a little rest
at our hub", "Driver attempted to think about delivering", …) → **Report a problem** → **Not received** → "I'm the
recipient" → optional note → **Submit claim** → "Claim submitted" with reference `NVC-xxxxxx`.

### Lingbuy (Lingbuy): cross-border shopping

- **Deals:** Home feed with "was" prices crossed out, -% badges and a live Flash Sale countdown → product →
  **Add to basket** → Basket tab (items subtotal, shipping fee, Lingbuy Plus member discount, total) →
  **Checkout** → **Place order**.
- **Return:** Account → **My orders** → "Wireless earbuds" (Delivered) → **Return or refund** → Refund/Replacement →
  reason **Item not as described** → optional details/photo → **Submit request** → "Request submitted" with
  reference `LB-xxxxx`.
- **Personalised pricing:** Account → Settings → Account type New / Loyal / Lapsed changes the member discount
  (10% / 3% / 15%) and shipping (£1.99 / £4.49 / £2.99).

### Bonk (Bongo): scooters and rides

- **Scooters:** Home (Scooters mode) → pick "Scooter B-4021" → **Unlock scooter** → sheet **Confirm unlock** →
  live ride timer and cost → **End ride** → "Ride ended" with reference `BG-xxxxx`.
- **Rides:** switch to Ride → pick a destination → Bonk / Bonk Green / Bonk Comfort / Bonk Drum →
  **Request Bonk** → **Confirm pickup** → searching screen with **Cancel**.

### Amazin (Amazin): everything store

You → **Your Orders** → "Echo-ish Smart Speaker" → **Return or replace items** → reason → **Continue** → return
method (Amazin Hub locker, Post Office-ish, courier) → **Submit return** → "Return started" with a QR code and
return code `AZ-xxxxxx`.

### Tease-co (Tesgo): supermarket

Shop → items show yellow "Clubcrud Price" vs normal price → **Add** → Trolley (guide price, Clubcrud savings, bag
charge) → **Checkout** → pick a day and slot → **Book a slot** → "Slot booked!" with reference `TC-xxxxxx`.
The Clubcrud tab shows the loyalty card.
