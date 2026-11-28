# Tomer: pitch and demo script

**One line:** Tomer is your agent on your real phone. It does the things companies hide inside their apps: the price you're quietly charged, the refund maze, the dispute window.

**Why only Tomer can do it:** companies put prices, refunds and disputes inside apps on purpose. There is no API, and there never will be, because the friction makes them money. The only way in is the way you get in: the screen. iOS is closed to agents, so pixels are the only door. That's H's Holo4: about 85% on OSWorld at about 8p a task.

---

## Final use cases (locked 12:50)

| # | Moment | Task | Stops at |
|-|-|-|-|
| 1 | **Before you buy:** "Popeyes tonight: Uber Eats or Deliveroo?" | Build the same basket in both apps and compare full totals: item, delivery, service and small-order fees, promos | Basket total. Checkout is never reached (payment guard). |
| 2 | **When it goes wrong:** "Deliveroo forgot my drink." | Help → missing item → prepared report | **Approval gate.** Nothing is sent unless you approve. |
| 3 | **The next order:** "Where's my Joybuy order?" | Open Joybuy → orders → latest → status and ETA | Read only |

Arc: tonight's dinner (cheapest app), the drink that never came, the parcel still on its way. Close: "Because Tomer can use any app you can."
Off-limits on the demo phone, enforced in code: Photos, App Store, Wallet, payment apps, Camera, Messages, Mail.

---

## Earlier draft (kept for reference)

### 1. "Same McDonald's, different price." (hook, about 60s)

- **Story:** you and your flatmate order the same Big Mac meal on Deliveroo, to the same address, at the same time. Your total is £2.40 more. Nobody tells you why, and nobody checks.
- **Live:** two phones side by side. Tomer builds the same basket on both and stops at checkout. The two totals appear on screen next to each other.
- **Reveal:** "Tomer checked N accounts every 30 minutes today. Here's who pays more." Arvin's watchlist data, as a chart.
- **Why only Tomer:** the price exists only inside each account's app. Fees and promos are personal and never exposed.
- **Risk:** no gap appears live. Fallback: the day's collected data plus a recorded clip.

### 2. "The missing drink." (action, about 60s)

- **Story:** Deliveroo arrives without the Coke. The only route to a refund is an in-app help maze built to make you give up over £3.
- **Live:** you say "Deliveroo forgot my drink, sort it." Tomer opens the app on the real iPhone, finds the order, goes to Help, picks the missing item and attaches your photo. Then it stops: **approval gate**. You tap Approve. A voice says "Done, £3.50 requested."
- **Why only Tomer:** app-only support with no email, no phone and no API.
- **Judge question, "refund fraud?":** the user states the problem and supplies the photo, and approves exactly what's sent. Tomer is an advocate, not a fabricator.

### 3. "The Vinted parcel never came." (optional, about 40s, or a recorded clip)

- **Story:** you have 2 days to dispute, only in the app. Miss it and the seller keeps your money.
- **Live or clip:** Tomer finds the order, opens "I have an issue" and files the dispute before the deadline. Approval gate.

### Close (about 20s)

> Three apps. Three companies that never wanted this to be easy. No APIs, no integrations, no permission.
> Tomer didn't need any of them. **Because Tomer can use any app you can.**
> Your phone, your accounts, your side.

Alternative closing lines:
- "If you can tap it, Tomer can fight it."
- "Every app is an API now. Yours."
- "Companies built the maze. Tomer walks it for you."

---

## UX bar (this scores the 10% on UX and user control, and wins the room)

- Split screen: our Tomer UI next to the live phone screen.
- Voice in and voice out (ElevenLabs).
- A live step feed in plain English: "Opening Deliveroo… found order #4821… Help → Missing item".
- An **approval gate** before anything irreversible, with a big Approve / Stop.
- A receipt at the end: what was done, the proof screenshot, and £ saved or recovered.

## Engine

- **Path A:** the H Agents API `h/holo-desktop` driving iPhone Mirroring on the Mac. Pure Agents API.
- **Path B:** Holo4 through the Models API in our own loop, with Zeptap (Bluetooth HID + USB screen) driving the phone. Supports multiple phones, so it's what powers moment 1.
- Spike both. Whichever reaches Deliveroo → Help on a past order reliably becomes the main engine.

## Judging map

| Criterion | Weight | Where we score |
|-|-|-|
| Use of computer use | 25% | Every moment is pixel-only on a real phone |
| Technical execution and reliability | 25% | Approval gates, stops before checkout, fallback clips |
| Usefulness and impact | 20% | Daily-life money leaks everyone has felt |
| Originality | 15% | Personalised-price audit on real accounts: research exists, no consumer agent does |
| UX and user control | 10% | Voice, live view, approval gate, receipt |
| Demo and Q&A | 5% | Three 60s stories, one closing line |
