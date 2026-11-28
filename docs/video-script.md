# Tomer: 2-minute demo video

One evening, three chores, one phone that Tomer drives while you stay out of it.
Two tracks are cut together: **IRL** (the real you, on camera) and **SCREEN** (a recording of the Tomer dashboard with the mirrored phone).
The apps are the parody mocks in `mockapps/`: Eat Me (Deliveroo), Munch Box (Uber Eats) and Lingbuy (Joybuy).

## Script

| Time | IRL | SCREEN | Voiceover / caption |
|-|-|-|-|
| 0:00–0:08 | Close-up: your thumb tapping through an app, fast cuts, in a dark room lit by the phone | – | *(no VO, just tap sounds)* A counter in the corner ticks up: "taps: 12… 31… 58" |
| 0:08–0:20 | Wide shot: you on the sofa, sigh, put the phone face down on the table | – | "Every app on my phone is built to make me give up. The cheaper price, the missing drink, the refund: it's all there, just behind forty taps. So I stopped tapping." |
| 0:20–0:28 | Phone face-down next to the laptop. You lean back | The dashboard appears: "Your phone's chores, done while you watch." | "This is Tomer. It uses my real phone the way I do, by looking at the screen." |
| 0:28–0:55 | You say it out loud (or type it) | **Scenario 1.** Tomer opens Eat Me, searches Pop Thighs, adds the Classic Chicken Sandwich and reads the basket. Then the same in Munch Box. The comparison receipt shows £15.95 vs £14.81 | "Pop Thighs tonight: Eat Me or Munch Box, which is cheaper?" … "Same sandwich, £1.14 apart, and it never touches checkout." |
| 0:55–1:00 | Doorbell. A paper bag on the counter. You look inside: no drink | – | *(no VO)* |
| 1:00–1:25 | You, annoyed, to the laptop | **Scenario 2.** Eat Me → Orders → McDougal's → Get help → Missing item → ticks Coca-Cola. The approval sheet slides up: "Ready to tap Request refund, asking for your OK" | "Eat Me forgot my drink." … "It does all the digging, but it won't send anything without me." |
| 1:25–1:28 | Close-up: your finger presses A / clicks **Approve** | "Refund requested · GR-4xxxx" | *(the click sound)* |
| 1:28–1:48 | A Lingbuy box. You open it and frown at the earbuds | **Scenario 3.** Lingbuy → My orders → Wireless earbuds → Return or refund → Item not as described → approval → "Request submitted · LB-xxxxx" | "And the earbuds I ordered last week are not the ones on the listing." |
| 1:48–2:00 | You pick the phone up and put it in your pocket | Three receipts stacked: £1.14 saved, drink refunded, return opened | "Three apps. No APIs, no integrations, no permission. **Because Tomer can use any app you can.**" End card: Tomer · built on H Holo4 |

## The opening: personal, not literal

Don't say "food delivery fees are a problem". Show the feeling, then name it in a single line.
Pick the version that's true for you; the true detail is what lands.

- **The tap count (recommended).** Film yourself doing one real chore by hand and count the taps. Use the real number in the counter: "58 taps for £1.80".
- **The refund you gave up on.** "Last month I abandoned a £4 refund halfway through the help menu. That's exactly what it's designed for."
- **Someone you do it for.** If you sort out apps for a parent or grandparent: "My mum calls me every time an app wants something. Tomer is the version of me that's always on her phone."

## Shooting plan

1. **Record the SCREEN first.**
   - Run each flow two or three times and keep the cleanest take.
   - Reset each app between takes (Account → Settings → Reset demo data).
   - Use the macOS screen recorder (Cmd+Shift+5) and record the whole dashboard window.
2. **Shoot the IRL shots to match the screen,** not the other way round. You already know the timing of each beat from the takes.
3. **Speed:** real runs take about 1–2 s per step, so each flow takes 20–60 s.
   - Speed it up 4–8x in the edit, with a small "x6" label so it stays honest.
   - Slow down to real time for the approval sheet and the final receipt.
4. **The phone during the screen recording:** iPhone Mirroring needs the phone locked and untouched, so in IRL shots it stays dark and face down. That's the point, and it reads as "hands off".
5. **Voiceover:** record it separately, in a quiet room, after the edit locks the timing. Burn in captions; judges often watch muted.
6. **Continuity:** one evening, one outfit, one sofa, in warm lamp light. Scenario order follows the clock: dinner, delivery, parcel.
7. **Sound:** tap sounds in the opening, a doorbell, the approval click. Nothing else; skip music under the VO, or keep it very low.

## Prompts to give Tomer

1. `Pop Thighs tonight: Eat Me or Munch Box, which is cheaper? Same Classic Chicken Sandwich, stop before checkout.`
2. `Eat Me forgot my Coca-Cola from the McDougal's order today. Report it as a missing item.`
3. `The wireless earbuds from Lingbuy aren't what the listing said. Start a refund.`

## Before filming

- Install the mock apps on the demo phone: `mockapps/install.sh Grubroo MunchBox Lingbuy`.
- Keep the Account type on the default (Loyal) in both food apps, so the totals are £15.95 and £14.81.
- Do one full dry run of all three prompts before the first recorded take.
