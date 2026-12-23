"use client";

import { useEffect, useRef, useState } from "react";
import { allergyWarning } from "../lib/allergy";

export const fmtHM = (t) => {
  const [h, m] = t.split(":").map(Number);
  const d = new Date();
  d.setHours(h, m, 0, 0);
  return d.toLocaleTimeString([], { hour: "numeric", minute: "2-digit" });
};

// Shrink big phone photos before upload (max 1600px, JPEG).
async function shrink(file) {
  const bmp = await createImageBitmap(file);
  const scale = Math.min(1, 1600 / Math.max(bmp.width, bmp.height));
  const canvas = document.createElement("canvas");
  canvas.width = Math.round(bmp.width * scale);
  canvas.height = Math.round(bmp.height * scale);
  canvas.getContext("2d").drawImage(bmp, 0, 0, canvas.width, canvas.height);
  return new Promise((res) => canvas.toBlob((b) => res(new File([b], "rx.jpg", { type: "image/jpeg" })), "image/jpeg", 0.85));
}

export default function RxCapture({ member, viewerName, onClose, onSaved, autoSample = false }) {
  const device = member.device === "watch" ? "watch" : "phone";
  const [step, setStep] = useState("pick"); // pick | reading | review | saving | done
  const [preview, setPreview] = useState(null);
  const [error, setError] = useState("");
  const [read, setRead] = useState(null); // { mode, reason, result }
  const [meds, setMeds] = useState([]);
  const [checked, setChecked] = useState(false);
  const [saved, setSaved] = useState([]);
  const inputRef = useRef(null);

  const readPhoto = async (file) => {
    setError("");
    setPreview(URL.createObjectURL(file));
    setStep("reading");
    try {
      const small = await shrink(file);
      const body = new FormData();
      body.append("photo", small);
      const res = await fetch("/api/prescription", { method: "POST", body });
      const json = await res.json();
      if (!res.ok) throw new Error(json.error || "Couldn't read the photo.");
      if (!json.result.readable) throw new Error("This doesn't look like a readable prescription. Try a clearer photo.");
      setRead(json);
      setMeds(
        json.result.medicines.map((m) => {
          const allergy = allergyWarning(m.name, member.allergies, member.short);
          return {
            name: m.name, dose: m.strength, times: m.suggested_times, days: m.duration_days, quantity: m.quantity,
            purpose: m.purpose_tagalog, instructions: m.instructions_original,
            uncertain: m.uncertain ? m.uncertain_reason || "Please double-check this one." : "",
            allergy, include: !allergy, override: false,
          };
        }),
      );
      setStep("review");
    } catch (e) {
      setError(e.message);
      setStep("pick");
    }
  };

  const useSample = async () => {
    const blob = await (await fetch("/sample-rx.png")).blob();
    readPhoto(new File([blob], "sample-rx.png", { type: "image/png" }));
  };

  useEffect(() => {
    if (autoSample) useSample();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const update = (i, patch) => setMeds((list) => list.map((m, k) => (k === i ? { ...m, ...patch } : m)));

  const included = meds.filter((m) => m.include && (!m.allergy || m.override) && m.name.trim());
  const save = async () => {
    setStep("saving");
    const res = await fetch("/api/meds", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        member: member.id,
        by: viewerName,
        meds: included.map(({ name, dose, times, days, quantity, purpose, instructions }) => ({ name, dose, times, days, quantity, purpose, instructions })),
      }),
    });
    const json = await res.json();
    if (!res.ok) {
      setError(json.error || "Couldn't save.");
      setStep("review");
      return;
    }
    setSaved(json.added);
    setStep("done");
    onSaved();
  };

  return (
    <div className="modal-bg" onClick={onClose}>
      <div className="modal" onClick={(e) => e.stopPropagation()}>
        <div className="modal-head">
          <h2>📸 Add a prescription for {member.short}</h2>
          <button className="ghost" onClick={onClose}>✕</button>
        </div>

        <ol className="steps">
          {["Photo", "AI reads it", "You check it", `${device === "watch" ? "Watch" : "Phone"} updated`].map((label, i) => {
            const idx = { pick: 0, reading: 1, review: 2, saving: 2, done: 3 }[step];
            return <li key={label} className={i < idx ? "done" : i === idx ? "now" : ""}>{label}</li>;
          })}
        </ol>

        {error && <p className="err">{error}</p>}

        {step === "pick" && (
          <div className="pick">
            <input ref={inputRef} type="file" accept="image/*" capture="environment" hidden onChange={(e) => e.target.files[0] && readPhoto(e.target.files[0])} />
            <button className="primary big-btn" onClick={() => inputRef.current.click()}>📷 Take or upload a photo</button>
            <button className="big-btn" onClick={useSample}>🧾 Use the sample prescription</button>
            <p className="muted small">On a phone, this opens the camera. Use a fictional or sample prescription only; don't upload real patient documents to this prototype.</p>
          </div>
        )}

        {step === "reading" && (
          <div className="reading">
            {preview && <img src={preview} alt="Prescription photo" className="rx-thumb" />}
            <div className="spinner" />
            <p>Binabasa ang reseta…</p>
          </div>
        )}

        {(step === "review" || step === "saving") && (
          <div className="review">
            <div className="review-img">
              {preview && <img src={preview} alt="Prescription photo" />}
              <p className="muted small">Compare each line with the photo.</p>
            </div>
            <div className="review-list">
              {read.mode === "demo" ? (
                <p className="demo-note">Demo reading: {read.reason} Showing what the AI returns for the sample prescription.</p>
              ) : (
                <p className="ai-note">Read by Claude AI. Check every field before saving.</p>
              )}
              {read.result.doctor && <p className="small muted">{read.result.doctor}{read.result.date ? ` · ${read.result.date}` : ""}</p>}

              {meds.map((m, i) => (
                <div key={i} className={`rx-med ${m.include && (!m.allergy || m.override) ? "" : "off"}`}>
                  <div className="rx-row">
                    <input className="in name" value={m.name} onChange={(e) => update(i, { name: e.target.value })} aria-label="Medicine name" />
                    <input className="in dose" value={m.dose} onChange={(e) => update(i, { dose: e.target.value })} aria-label="Strength" />
                    <label className="small inc"><input type="checkbox" checked={m.include} onChange={(e) => update(i, { include: e.target.checked })} /> Include</label>
                  </div>
                  <div className="small muted">As written: “{m.instructions}”</div>

                  <div className="times">
                    {m.times.length === 0 && <span className="chip">Kapag kailangan (as needed), no reminders</span>}
                    {m.times.map((t, k) => (
                      <span key={t} className="chip time">
                        ⏰ {fmtHM(t)}
                        <button className="x" onClick={() => update(i, { times: m.times.filter((_, j) => j !== k) })} aria-label={`Remove ${t}`}>×</button>
                      </span>
                    ))}
                    <input type="time" className="in time-in" onChange={(e) => { const t = e.target.value; if (t && !m.times.includes(t)) update(i, { times: [...m.times, t].sort() }); e.target.value = ""; }} aria-label="Add a time" />
                  </div>

                  <div className="rx-row small">
                    <label>Days <input className="in num" type="number" min="1" value={m.days ?? ""} placeholder="ongoing" onChange={(e) => update(i, { days: e.target.value ? Number(e.target.value) : null })} /></label>
                    <label>Para saan <input className="in" value={m.purpose} onChange={(e) => update(i, { purpose: e.target.value })} /></label>
                  </div>

                  {m.uncertain && <div className="warnbox">⚠ {m.uncertain}</div>}
                  {m.allergy && (
                    <div className="dangerbox">
                      🚫 {m.allergy}
                      <label className="small"><input type="checkbox" checked={m.override} onChange={(e) => update(i, { override: e.target.checked, include: e.target.checked || m.include })} /> The doctor confirmed it's safe, include it</label>
                    </div>
                  )}
                </div>
              ))}

              {read.result.notes && <p className="small">📝 {read.result.notes}</p>}

              <label className="confirm"><input type="checkbox" checked={checked} onChange={(e) => setChecked(e.target.checked)} /> Na-check ko ang lahat laban sa reseta (I checked everything against the prescription)</label>
              <button className="primary full" disabled={!checked || included.length === 0 || step === "saving"} onClick={save}>
                {step === "saving" ? "Saving…" : `Save ${included.length} medicine${included.length === 1 ? "" : "s"} and update ${member.short}'s ${device}`}
              </button>
            </div>
          </div>
        )}

        {step === "done" && (
          <div className="rx-done">
            <div className="rx-done-icon">{device === "watch" ? "⌚✓" : "📱✓"}</div>
            <h3>Naidagdag na! {member.short}'s {device} updates in a few seconds.</h3>
            <ul>
              {saved.map((m) => (
                <li key={m.id}><b>{m.name} {m.dose}</b>: {m.times.length ? m.times.map(fmtHM).join(", ") : "as needed (no reminders)"}{m.days ? ` · ${m.days} days` : ""}</li>
              ))}
            </ul>
            <button className="primary" onClick={onClose}>Done</button>
          </div>
        )}
      </div>
    </div>
  );
}
