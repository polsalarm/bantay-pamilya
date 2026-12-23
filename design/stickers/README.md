# Mangga · Bantay Pamilya

A little golden mango with one leaf keeps the family company. The seven dots on the medal count days. The envelope wears a sleeping mango as its seal. All twelve stickers are text-free. See [the sheet](sheet.png) for the full set and a 64 px row.

## Placement by expected impact

These are proposals. Start with the first three placements. Use the three mood assets together. Sizes are square frames in points. Play each motion once in 150–220 ms on an intentional action or first appearance. With Reduce Motion, show the final frame immediately. Never replay on polling.

| Rank | PNG | Meaning | iPhone screen and Swift view | pt | Motion |
|---|---|---|---|---:|---|
| 1 | nainom-na.png | Nainom na! | Ako · MeView.doseCard, after DoseButton saves a new log and another slot remains. Keep the next time visible. | 64 | Scale from 94% |
| 2 | tapos-ngayon.png | All today's slots logged | Ako · MeView.doseCard, beside “Tapos na lahat ngayong araw” only for a nonempty, fully logged schedule. Replaces rank 1 on the final log. | 80 | Rise 4 pt |
| 3 | mabuti.png | Feeling good | Ako · MoodPicker, replace the first emoji above “Mabuti” | 56 | Tilt 4° on selection |
| 3 | okay-lang.png | Feeling so-so | Ako · MoodPicker, replace the middle emoji above “Okay lang” | 56 | Settle down 2 pt |
| 3 | hindi-maganda.png | Feeling unwell | Ako · MoodPicker, plain ink pictogram above “Hindi maganda” only | 56 | Keep still. Change the selection border instantly |
| 4 | wala-pang-balita.png | No updates yet | Home · ActivityFeed, beside the existing feed.isEmpty message after successful loading | 72 | Fade in |
| 5 | pitong-araw.png | Seven consecutive complete days | Ako · CareWeek, beside the streak label only at streak == 7 | 56 | Swing once from −5° |
| 6 | pamilya.png | Family together | Home · InviteCard, beside the invitation heading, clear of the family code | 72 | Rise 3 pt |
| 7 | salamat.png | Thank you | Ako · HelpersCard, proposed thank-you receipt after a helper joins, outside any active incident | 64 | Swell to 104% and settle |
| 8 | ako-ang-titingin.png | I’ll check in | Member page · HelpersCard, proposed confirmation after volunteering as a regular helper. Keep live RelayCard claims plain. | 64 | Tilt toward the lens |
| 9 | tatawag-ako.png | I’ll call | Home · ActivityFeed, proposed family message row for an explicit nonurgent call offer. Keep the sender and intent visible. | 52 | Rock 4° once |
| 10 | pahinga.png | Rest and water | Home · ActivityFeed, proposed personal greeting from a relative, never triggered by health data | 64 | Drift down 3 pt |

## Boundaries

Keep all labels, timestamps, selection states and large tap targets. Hide decorative images from VoiceOver. Stack the mood controls at large text sizes. Use one illustration per card outside the picker. Suppress celebrations during unresolved alerts. No stickers in RelayCard, AlertBanner, AlertsTab, FocusCard warnings, allergy checks, unwell confirmation, missed doses, prescription review, medical summaries or errors. Never infer a call, visit, dose or health outcome from a sticker. Proposed greetings need a separate user action and appropriate sharing controls.

## AI disclosure and export

All twelve rows use the same process. OpenAI GPT-6.3 Astra in Codex authored original SVG geometry and gradients in [draw.cjs](source/draw.cjs). Sharp rasterized the vectors. Pillow added the white contour, checked all four corner alpha values and composed the sheet. No image generation service, stock assets or third-party characters were used. The built-in image generator saves outside the permitted directory, so this set uses local vector drawing. Each matching SVG in source/ contains the artwork before the white edge.

From this directory run `python3 source/sheet.py` to regenerate with Node, the checkout's existing Sharp dependency, Pillow and macOS Arial. The 1024 × 1024 RGBA exports have roughly 6% clear space on the limiting axis. Shadows appear only on the sheet. Small-size review was visual, without a device or user test.
