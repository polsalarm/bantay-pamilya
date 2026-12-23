import Anthropic from "@anthropic-ai/sdk";
import { z } from "zod";
import { zodOutputFormat } from "@anthropic-ai/sdk/helpers/zod";

export const dynamic = "force-dynamic";
export const maxDuration = 60;

const MAX_BYTES = 5 * 1024 * 1024;
const TYPES = ["image/jpeg", "image/png", "image/webp", "image/gif"];

const Rx = z.object({
  readable: z.boolean().describe("false if this is not a prescription or is too unclear to read"),
  doctor: z.string().nullable(),
  date: z.string().nullable(),
  medicines: z.array(
    z.object({
      name: z.string().describe("generic or brand name exactly as written"),
      strength: z.string().describe('e.g. "500mg"; empty if not written'),
      quantity: z.number().int().nullable().describe("total units dispensed, e.g. #21 -> 21"),
      instructions_original: z.string().describe("the Sig/instructions copied as written"),
      times_per_day: z.number().int().describe("0 if only as needed"),
      suggested_times: z.array(z.string()).describe('24h "HH:MM" times; [] if as needed'),
      duration_days: z.number().int().nullable(),
      purpose_tagalog: z.string().describe("short plain-Tagalog purpose if written or obvious, else empty"),
      uncertain: z.boolean(),
      uncertain_reason: z.string().describe("what a person should double-check; empty if nothing"),
    }),
  ),
  notes: z.string().describe("anything else the caregiver should know, e.g. a follow-up date"),
});

const SYSTEM = `You read photos of doctors' prescriptions for a family caregiver app in the Philippines.
Extract every medicine exactly as written. Never invent a medicine, dose, or instruction you cannot see.
If a word is hard to read, give your best reading, set uncertain=true, and say what to double-check.
Turn the instructions into daily clock times using these defaults unless the prescription says otherwise:
once a day 08:00 (at bedtime / at night: 20:00); twice a day 08:00, 20:00; three times a day 08:00, 14:00, 20:00;
four times a day 06:00, 12:00, 18:00, 22:00; every 8 hours 06:00, 14:00, 22:00; every 6 hours 06:00, 12:00, 18:00, 24:00 -> use 00:00.
"As needed" (PRN) medicines get no times. A caregiver reviews everything before it is saved.`;

// Used when Claude isn't configured, so the demo works offline. Matches /sample-rx.png.
const demo = () => ({
  readable: true,
  doctor: "Dr. Juana dela Cruz (sample)",
  date: new Date().toLocaleDateString("en-PH", { timeZone: "Asia/Manila", month: "short", day: "numeric", year: "numeric" }),
  medicines: [
    { name: "Amlodipine", strength: "5mg", quantity: 30, instructions_original: "1 tab once a day at bedtime", times_per_day: 1, suggested_times: ["20:00"], duration_days: 30, purpose_tagalog: "Para sa BP", uncertain: false, uncertain_reason: "" },
    { name: "Amoxicillin", strength: "500mg", quantity: 21, instructions_original: "1 cap 3x a day for 7 days", times_per_day: 3, suggested_times: ["08:00", "14:00", "20:00"], duration_days: 7, purpose_tagalog: "Antibiotic", uncertain: false, uncertain_reason: "" },
    { name: "Paracetamol", strength: "500mg", quantity: null, instructions_original: "1 tab every 4 hrs as needed for fever", times_per_day: 0, suggested_times: [], duration_days: null, purpose_tagalog: "Para sa lagnat", uncertain: false, uncertain_reason: "" },
  ],
  notes: "Follow-up check-up in 2 weeks.",
});

export async function POST(req) {
  let form;
  try {
    form = await req.formData();
  } catch {
    return Response.json({ error: "Send the photo as multipart form data (field: photo)." }, { status: 400 });
  }
  const file = form.get("photo");
  if (!file || typeof file === "string") return Response.json({ error: "No photo attached." }, { status: 400 });
  if (!TYPES.includes(file.type)) return Response.json({ error: "Use a JPG, PNG, WebP or GIF photo." }, { status: 400 });
  if (file.size > MAX_BYTES) return Response.json({ error: "Photo is over 5 MB. Try a smaller one." }, { status: 400 });

  if (process.env.BANTAY_DEMO === "1") return Response.json({ mode: "demo", reason: "Demo mode is on (BANTAY_DEMO=1).", result: demo() });

  const data = Buffer.from(await file.arrayBuffer()).toString("base64");
  try {
    const client = new Anthropic();
    const response = await client.messages.parse({
      model: "claude-opus-5-5",
      max_tokens: 16000,
      output_config: { effort: "medium", format: zodOutputFormat(Rx) },
      system: SYSTEM,
      messages: [
        {
          role: "user",
          content: [
            { type: "image", source: { type: "base64", media_type: file.type, data } },
            { type: "text", text: "Read this prescription." },
          ],
        },
      ],
    });
    if (response.stop_reason === "refusal") {
      return Response.json({ error: "The AI declined to read this image. Enter the medicines by hand." }, { status: 422 });
    }
    if (!response.parsed_output) {
      return Response.json({ error: "Couldn't read the prescription. Try a clearer photo." }, { status: 422 });
    }
    return Response.json({ mode: "ai", result: response.parsed_output });
  } catch (error) {
    // No credentials or a network problem: fall back to the sample reading so the demo still works.
    const reason =
      error instanceof Anthropic.AuthenticationError ? "Claude API key is invalid."
      : error instanceof Anthropic.APIError ? `Claude API error ${error.status}.`
      : /api.?key|auth/i.test(String(error?.message)) ? "No Claude API key is set up."
      : "Couldn't reach Claude.";
    console.error("prescription read failed:", error?.message || error);
    return Response.json({ mode: "demo", reason, result: demo() });
  }
}
