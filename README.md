# Bantay Pamilya

A family health app for Filipino families: Lola taps **“Nainom ko na ✓”** on her watch, and the whole family sees it. If she taps **“Masama pakiramdam ko”**, everyone is alerted and someone calls. A caregiver can snap a photo of a new prescription; AI reads it, a person checks it, and the reminders show up on Lola's watch automatically. Each family member chooses what they share.

Built for the **E-Konsulta Christmas Hackathon '26 (Healthcare)**.

> Prototype. All data is fictional. Alerts use fixed rules; AI output is always reviewed by a person. Not medical advice.

**Try it: https://bantay-pamilya.vercel.app** (installable: “Add to Home Screen” on any phone) (you get your own private demo family; open the demo panel to play Lola's watch)

![A missed dose, passed from helper to helper](docs/images/relay.png)

## What it does

- **Missed-dose relay.** If a dose isn't logged, the app asks that person's first helper, then the next, then the whole family, on that person's own clock (Lipa or Dubai). Anyone can be helped and anyone can help.
- **“Masama pakiramdam ko.”** Alerts the family; if nobody responds, it suggests a teleconsult.
- **Prescription scan.** AI reads the photo, a person reviews every line, and a fixed allergy table blocks conflicts until a doctor has confirmed.
- **Punong Mangga.** Small daily tasks chosen for each person's age, conditions and role. Each one grows a mango tree the whole family shares; finishing them all earns a sticker. Medicines earn no points, the tree never wilts, and nobody is ranked.
- **Privacy per person.** Medicines, vitals, check-ins and alerts can each be private. The server never sends hidden data.
- **Visit brief** for the doctor, Apple Health vitals, widgets, and a Live Activity in the Dynamic Island.

![The family's mango tree and daily tasks](docs/images/mangga.png)

## What's here

| Folder | What |
|---|---|
| `web/` | Next.js family dashboard + the API the apps use (Neon Postgres on Vercel) |
| `apple/` | iPhone app, widgets and Live Activity, and the Apple Watch companion (SwiftUI) |
| `design/stickers/` | Original "Mangga" stickers, with their AI disclosure |
| `docs/` | Concept storyboard and the source of the sample prescription |

## Run it

```bash
cd web && npm install && npm run dev      # http://localhost:3000, data in memory
npm test                                  # safety rules: relay, tasks, time zones, privacy
```

Set `DATABASE_URL` (Postgres, schema in `web/db/schema.sql`) to keep data. Set `ANTHROPIC_API_KEY` in `web/.env.local` to have Claude read prescription photos; without it the scanner returns a labelled demo reading of the sample prescription.

iPhone and watch: `cd apple && xcodegen generate`, then open `NainomKoNa.xcodeproj` and run the `BantayPamilya` scheme. The apps use the live demo server; change it in the iPhone app's Settings.

## Limits

Prototype: no real login ("Viewing as" picks a person), no push notifications yet, tested in simulators and the browser only.

## Tools used

Next.js, React, Neon Postgres, Vercel, SwiftUI, HealthKit, WidgetKit, ActivityKit, Swift Charts, XcodeGen. AI: Claude for coding help and for reading prescriptions; GPT-6.3 Astra for the visual redesign and the stickers.

## License

MIT, see [LICENSE](LICENSE).
