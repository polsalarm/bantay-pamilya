"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import RxCapture, { fmtHM } from "./RxCapture";
import { GardenCard, Prize, RoutineCard } from "./Garden";
import { allergyWarning } from "../lib/allergy";
import { isTodayIn, local } from "../lib/time.js";

const ESCALATE_MS = 2 * 60 * 1000; // demo: escalate to teleconsult after 2 min with no response
const DAY = 24 * 60 * 60 * 1000;

const fmtTime = (iso) => new Date(iso).toLocaleTimeString([], { hour: "numeric", minute: "2-digit" });
const fmtDay = (iso) => new Date(iso).toLocaleDateString([], { weekday: "short" });
const fmtDate = (iso) => new Date(iso).toLocaleDateString([], { weekday: "short", month: "short", day: "numeric" });
const mmss = (ms) => {
  const s = Math.max(0, Math.ceil(ms / 1000));
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`;
};

const TABS = [
  ["overview", "🏠", "Overview"],
  ["gamot", "💊", "Gamot"],
  ["vitals", "❤️", "Vitals"],
  ["alerts", "🔔", "Alerts"],
  ["brief", "🩺", "Visit brief"],
  ["privacy", "🔒", "Privacy"],
];

const SHARE = [
  ["meds", "💊", "Medicines & conditions", "Medicines, dose log, prescriptions, conditions and allergies."],
  ["vitals", "❤️", "Vitals", "Blood pressure, heart rate, sleep and steps."],
  ["checkins", "🙂", "Daily check-ins", "How you're feeling each day (😊 😐 😣)."],
  ["alerts", "🔔", "Alerts", "When you tap “Masama pakiramdam ko”, the family is notified and can respond."],
];
const SHARE_LABEL = { meds: "medicines", vitals: "vitals", checkins: "check-ins", alerts: "alerts" };

function parseHash() {
  const h = typeof window === "undefined" ? "" : window.location.hash.slice(1);
  if (h === "scan" || h === "scan-sample") return { member: "lola", tab: "gamot", scan: true, auto: h === "scan-sample" };
  const [member, tab] = h.split("/");
  return { member: member || null, tab: TABS.some((t) => t[0] === tab) ? tab : "overview" };
}

export default function Dashboard() {
  const [fam, setFam] = useState(null);
  const [viewer, setViewer] = useState("ana");
  const [route, setRoute] = useState({ member: null, tab: "overview" });
  const [flash, setFlash] = useState(false);
  const [toast, setToast] = useState("");
  const [now, setNow] = useState(Date.now());
  const [demoOpen, setDemoOpen] = useState(false); // opens by itself on wide screens
  const [rx, setRx] = useState(null); // { memberId, auto }
  const lastEvent = useRef(null);
  const lastFam = useRef(null);
  const gardenTimer = useRef(null);
  const [gardenNews, setGardenNews] = useState(null);
  const [prize, setPrize] = useState(null); // { sticker, level }
  const [offline, setOffline] = useState(false);
  const [install, setInstall] = useState(null); // "prompt" (Android/desktop Chrome) | "ios" | null
  const installEvent = useRef(null);
  const joinKey = useRef(undefined); // ?family=main opens a shared demo family, once

  // First load: route from the URL, viewer from this browser.
  useEffect(() => {
    if (window.innerWidth > 900) setDemoOpen(true);
    // Installable web app (public/sw.js caches the app shell only, never health data).
    if ("serviceWorker" in navigator && location.protocol === "https:") navigator.serviceWorker.register("/sw.js").catch(() => {});
    const net = () => setOffline(!navigator.onLine);
    net();
    addEventListener("online", net);
    addEventListener("offline", net);
    const standalone = matchMedia("(display-mode: standalone)").matches || navigator.standalone;
    if (!standalone && /iphone|ipad/i.test(navigator.userAgent)) setInstall("ios");
    addEventListener("beforeinstallprompt", (e) => { e.preventDefault(); installEvent.current = e; setInstall("prompt"); });
    addEventListener("appinstalled", () => setInstall(null));
    const r = parseHash();
    setRoute({ member: r.member, tab: r.tab });
    if (r.scan) setRx({ memberId: r.member, auto: r.auto });
    const saved = localStorage.getItem("bl.viewer");
    if (saved) setViewer(saved);
  }, []);

  const load = useCallback(async () => {
    if (document.hidden) return; // don't keep the database awake for a background tab
    if (joinKey.current === undefined) joinKey.current = new URLSearchParams(window.location.search).get("family");
    const join = joinKey.current ? `&family=${encodeURIComponent(joinKey.current)}` : "";
    let res;
    try { res = await fetch(`/api/family?viewer=${encodeURIComponent(viewer)}${join}`, { cache: "no-store" }); setOffline(false); } catch { setOffline(true); return; } // offline: keep the last view, marked as old
    if (res.status === 400) { setViewer("ana"); return; }
    if (!res.ok) return;
    joinKey.current = null;
    const next = await res.json();
    const newest = next.members.flatMap((m) => m.events).sort((a, b) => b.date.localeCompare(a.date))[0]?.id ?? null;
    if (lastEvent.current !== null && newest && newest !== lastEvent.current) {
      setFlash(true);
      setTimeout(() => setFlash(false), 1600);
    }
    lastEvent.current = newest;
    // A new sticker or a taller tree since the last look, for the same person.
    const old = lastFam.current;
    // Undo corrects the counts. Keep milestones already seen in this family
    // until an explicit reset, even when a correction crosses a threshold.
    if (old?.garden && old.demoKey === next.demoKey && old.family.code === next.family.code) {
      const before = old.garden, g = next.garden;
      if (g.stage < before.stage) {
        g.stage = before.stage;
        g.name = before.name;
        g.from = before.from;
        g.next = before.next;
      }
      if (g.decor && g.decor.length < before.decor?.length) {
        g.decor = before.decor;
        g.nextDecor = before.nextDecor;
      }
    }
    lastFam.current = next;
    const quiet = next.members.some((m) => (m.isSelf && m.routine?.resting) || (m.events.some((e) => e.type === "unwell") && derive(m, Date.now()).activeAlert));
    if (quiet || !old || old.viewer !== next.viewer || old.demoKey !== next.demoKey) {
      setPrize(null);
      setGardenNews(null);
    } else {
      const mine = (f) => f.members.find((m) => m.isSelf)?.routine.stickers ?? [];
      const level = next.garden.stage > old.garden.stage ? next.garden.name : null;
      const added = old.garden.decor && next.garden.decor?.find(d => !old.garden.decor.some(prev => prev.id === d.id));
      const news = added ? `Bagong dekorasyon: ${added.name}!` : level ? `Lumaki ang Punong Mangga: ${level} na siya! 🥭` : null;
      if (mine(next).length > mine(old).length) setPrize({ sticker: mine(next).at(-1), level, news: added && news });
      else if (news) {
        clearTimeout(gardenTimer.current);
        setGardenNews(news);
        gardenTimer.current = setTimeout(() => setGardenNews(null), 3000);
      }
    }
    setFam(next);
  }, [viewer]);

  useEffect(() => {
    load();
    const poll = setInterval(load, 2000);
    const tick = setInterval(() => setNow(Date.now()), 1000);
    document.addEventListener("visibilitychange", load);
    return () => { clearInterval(poll); clearInterval(tick); document.removeEventListener("visibilitychange", load); };
  }, [load]);

  if (!fam) return offline
    ? <div className="loading offline-full"><img src="/stickers/pahinga.png" alt="" width="96" height="96" /><h2>Walang internet</h2><p className="muted">Kailangan ng internet para makita ang gamot at alerto ng pamilya. Kung emergency, tumawag agad sa 911.</p><button className="primary" onClick={load}>Subukan ulit</button></div>
    : <div className="loading">Loading…</div>;

  const me = fam.members.find((m) => m.isSelf);
  const ds = Object.fromEntries(fam.members.map((m) => [m.id, derive(m, now)]));
  const current = route.member ? fam.members.find((m) => m.id === route.member) : null;

  const go = (member, tab = "overview") => {
    setRoute({ member, tab });
    history.replaceState(null, "", member ? `#${member}${tab !== "overview" ? `/${tab}` : ""}` : "#");
    window.scrollTo(0, 0);
  };
  const showToast = (t) => { setToast(t); setTimeout(() => setToast(""), 4000); };
  const post = async (url, body, method = "POST") => {
    const res = await fetch(url, { method, headers: { "content-type": "application/json" }, body: JSON.stringify(body) });
    const json = await res.json().catch(() => ({}));
    load();
    if (!res.ok) throw new Error(json.error || "Something went wrong.");
    return json;
  };
  const send = (memberId, type, detail = "") => post("/api/events", { member: memberId, type, detail, byId: me.id, source: "web" });
  // The demo panel stands in for that person's own phone or watch.
  const sendAs = (m, type, detail = "") => post("/api/events", { member: m.id, type, detail, byId: m.id, source: m.device });

  const actions = {
    ack: (m, alertId) => {
      send(m.id, "ack", alertId);
      showToast(`Tatawagan mo si ${m.short}.${m.device === "watch" ? ` Their watch will show “Tatawag si ${me.short}.”` : " They'll get a notification."}`);
    },
    relay: (m, type) => send(m.id, type, m.relay.time)
      .then(() => showToast({ claim: `Salamat, ${me.short}! Alam na ng pamilya na ikaw ang titingin kay ${m.short}.`, dose: m.isSelf ? "Naitala na. Salamat!" : `Naitala na nainom ni ${m.short} ang gamot.`, checked: "Naitala. Alam na ng pamilya." }[type]))
      .catch((e) => showToast(e.message)),
    task: (task, delta) => post("/api/tasks", { member: me.id, viewer: me.id, task, delta }).catch((e) => showToast(e.message)),
    taskOff: (task, off) => post("/api/tasks", { member: me.id, viewer: me.id, task, off }).catch((e) => showToast(e.message)),
    mood: (x) => send(me.id, "mood", x),
    cheer: (m) => send(m.id, "cheer").then(() => showToast(`Napalakpakan mo si ${m.short}! 👏`)).catch((e) => showToast(e.message)),
    setHelpers: (m, helpers) => post("/api/helpers", { member: m.id, viewer: me.id, helpers }, "PATCH").catch((e) => showToast(e.message)),
    consult: (m) => { send(m.id, "consult", "Visit brief attached"); showToast("Teleconsult request sent with the visit brief (demo; nothing was actually sent)."); },
    scan: (m) => setRx({ memberId: m.id, auto: false }),
    removeMed: async (m, id) => { await fetch(`/api/meds?member=${m.id}&id=${id}`, { method: "DELETE" }); load(); },
    setSharing: (patch) => post("/api/sharing", { member: me.id, viewer: me.id, sharing: patch }, "PATCH").catch((e) => showToast(e.message)),
    join: async (form) => {
      try {
        await post("/api/family", form);
        showToast(`${form.name} joined ${fam.family.name}. They share medicines, check-ins and alerts by default, not vitals.`);
        return true;
      } catch (e) { showToast(e.message); return false; }
    },
  };
  const switchViewer = (id) => { setViewer(id); localStorage.setItem("bl.viewer", id); lastEvent.current = null; };
  const reset = async () => { await fetch("/api/family", { method: "DELETE" }); lastFam.current = null; switchViewer("ana"); go(null); };

  const demoTarget = current || fam.members.find((m) => m.id === "lola") || fam.members[0];
  const dt = ds[demoTarget.id];
  const rxMember = rx && fam.members.find((m) => m.id === rx.memberId);

  return (
    <div className="app">
      <aside className="nav">
        <div className="brand"><span className="logo">♥</span> Bantay Pamilya</div>
        <button className={`fam-head ${!current ? "active" : ""}`} onClick={() => go(null)}>
          <span className="fam-emoji">👪</span>
          <span className="grow"><b>{fam.family.name}</b><span className="muted small">{fam.members.length} members · code {fam.family.code}</span></span>
        </button>
        <nav>
          {fam.members.map((m) => (
            <button key={m.id} className={`navbtn member ${current?.id === m.id ? "active" : ""}`} onClick={() => go(m.id)}>
              <span className="mini-av">{m.avatar}</span>
              <span className="grow">{m.short}{m.isSelf && <span className="muted small"> (you)</span>}</span>
              <span className={`sdot ${ds[m.id].level}`} title={ds[m.id].title} />
            </button>
          ))}
        </nav>
        <div className="nav-foot">
          <label className="small muted">Viewing as (demo login)</label>
          <select className="viewer" value={viewer} onChange={(e) => switchViewer(e.target.value)}>
            {fam.roster.map((r) => <option key={r.id} value={r.id}>{r.avatar} {r.name}</option>)}
          </select>
          {install === "prompt" && <button className="full install" onClick={async () => { installEvent.current?.prompt(); await installEvent.current?.userChoice; setInstall(null); }}>📲 I-install ang app</button>}
          {install === "ios" && <p className="muted small install-tip">📲 Para i-install: i-tap ang Share, tapos “Add to Home Screen”.</p>}
          <span className="muted small">Prototype · synthetic data</span>
        </div>
      </aside>

      <main className="main">
        {offline && <div className="offline-bar" role="status">Walang internet. Maaaring luma na ang nakikita mo, at hindi pa ito nag-a-update.</div>}
        {current ? (
          <MemberPage m={current} d={ds[current.id]} fam={fam} me={me} tab={route.tab} go={go} now={now} flash={flash} actions={actions} />
        ) : (
          <Home fam={fam} ds={ds} me={me} now={now} flash={flash} go={go} actions={actions} />
        )}
        <p className="disclaimer">Prototype for E-Konsulta Christmas Hackathon '26. All data is fictional. Alerts use fixed rules; summaries need a doctor's review. Not medical advice.</p>
      </main>

      <div className={`demo ${demoOpen ? "" : "closed"}`}>
        <button className="demo-head" onClick={() => setDemoOpen(!demoOpen)}>🎬 Demo panel {demoOpen ? "▾" : "▴"}</button>
        {demoOpen && (
          <div className="demo-body">
            <p className="muted small">Acts as {demoTarget.short}'s {demoTarget.device}{demoTarget.id === "lola" ? " (same as the real watch)" : ""}.</p>
            <button className="green" disabled={!dt.nextDue} onClick={() => sendAs(demoTarget, "dose", dt.nextDue.time)}>✓ Nainom ko na{dt.nextDue ? ` (${fmtHM(dt.nextDue.time)})` : ""}</button>
            <button onClick={() => sendAs(demoTarget, "mood", "😊 Mabuti")}>😊 Mabuti</button>
            <button disabled={demoTarget.hidden.meds || !demoTarget.schedule.length} onClick={() => post("/api/demo", { member: demoTarget.id }).catch((e) => showToast(e.message))}>⏰ Simulate a missed dose</button>
            <button className="red" onClick={() => sendAs(demoTarget, "unwell")}>😣 Masama pakiramdam ko</button>
            <button className="ghost" onClick={reset}>↺ Reset demo</button>
            {fam.demoKey && <p className="muted small">{fam.demoKey === "main" ? "Shared live demo." : "Your own private demo."} Code: <b>{fam.demoKey}</b></p>}
          </div>
        )}
      </div>

      {prize && !fam.members.some((m) => ds[m.id].activeAlert) && <Prize {...prize} onClose={() => setPrize(null)} />}
      {gardenNews && !toast && !prize && !fam.members.some(m => ds[m.id].activeAlert) && <div className="toast" role="status" style={{ pointerEvents: "none" }}>{gardenNews}</div>}
      {toast && <div className="toast">{toast}</div>}
      {rxMember && <RxCapture member={rxMember} viewerName={me.short} autoSample={rx.auto} onClose={() => setRx(null)} onSaved={load} />}
    </div>
  );
}

/* ---------------- derived data ---------------- */

function derive(m, now) {
  const today = m.events.filter((e) => isTodayIn(e.date, m.timeZone, now)); // the member's own day, not the viewer's
  const taken = m.takenToday;
  const schedule = m.schedule;
  const hm = local(now, m.timeZone).hm;
  const nextDue = schedule.find((x) => !taken[x.time] && x.time <= hm) || schedule.find((x) => !taken[x.time]) || null;
  const morning = schedule[0];
  const morningTaken = morning ? taken[morning.time] : null;
  const moodEvent = today.find((e) => e.type === "mood" || e.type === "unwell");
  const bp = m.bp.at(-1) || null;
  const bpHigh = !!bp && (bp.sys >= 140 || bp.dia >= 90);

  const alerts = m.events.filter((e) => e.type === "unwell").map((a) => {
    const ack = m.events.find((e) => e.type === "ack" && e.detail === a.id);
    const consult = m.events.find((e) => e.type === "consult" && new Date(e.date) > new Date(a.date));
    const age = now - new Date(a.date).getTime();
    return { ...a, ack, consult, escalated: !ack && age >= ESCALATE_MS, remaining: ESCALATE_MS - age };
  });
  const activeAlert = alerts.find((a) => !a.ack && isTodayIn(a.date, m.timeZone, now));

  const takenCount = m.doses.filter((x) => x.taken).length;
  const adherence = m.doses.length ? Math.round((takenCount / m.doses.length) * 100) : null;
  const missedCount = m.doses.length - takenCount;

  const lowMeds = m.meds.filter((x) => !x.asNeeded && !x.days && x.times.length)
    .map((x) => ({ ...x, daysLeft: Math.floor(x.left / x.times.length) })).filter((x) => x.daysLeft <= 5);

  // Insights: simple rules over the synthetic week, only from data this viewer can see.
  const insights = [];
  if (m.bp.length === 7) {
    const missedEvening = m.doses.filter((x) => x.time >= "18:00" && !x.taken);
    const after = missedEvening.map((x) => m.bp[6 - (x.daysAgo - 1)]).filter(Boolean);
    const high = after.filter((b) => b.sys >= 140).length;
    if (after.length && high) insights.push({ icon: "📈", tone: "warn", text: `BP was above 140 on ${high} of ${after.length} mornings after a missed evening dose.` });
  }
  if (m.bp.length === 7 && m.sleep.length === 7) {
    const short = m.sleep.map((x, i) => ({ ...x, bp: m.bp[i] })).filter((x) => x.value < 5.5);
    const rest = m.bp.filter((_, i) => m.sleep[i].value >= 5.5);
    if (short.length && rest.length) {
      const a = Math.round(short.reduce((s, x) => s + x.bp.sys, 0) / short.length);
      const b = Math.round(rest.reduce((s, x) => s + x.sys, 0) / rest.length);
      if (a - b >= 5) insights.push({ icon: "😴", tone: "warn", text: `After nights under 5.5h of sleep, morning BP averaged ${a} vs ${b} on other days.` });
    }
  }
  if (m.steps.length === 7) {
    const first = (m.steps[0].value + m.steps[1].value + m.steps[2].value) / 3;
    const last = (m.steps[4].value + m.steps[5].value + m.steps[6].value) / 3;
    if (last < first * 0.8) insights.push({ icon: "👣", tone: "warn", text: `Steps are down ${Math.round((1 - last / first) * 100)}% compared to early this week.` });
  }
  lowMeds.forEach((x) => insights.push({ icon: "💊", tone: "bad", text: `${x.name} runs out in ${x.daysLeft} days (${x.left} left). Refill before ${fmtDate(new Date(Date.now() + x.daysLeft * DAY).toISOString())}.` }));

  let level = "ok", title = `Okay si ${m.short} ngayon`, why = "Walang babala (no warnings).";
  if (activeAlert) {
    level = "danger";
    title = `Masama ang pakiramdam ni ${m.short}`;
    why = `Reported at ${fmtTime(activeAlert.date)} from ${m.device === "watch" ? "their watch" : "their phone"}${bpHigh ? `. BP this morning was high (${bp.sys}/${bp.dia}).` : "."}`;
  } else if (m.relay) {
    // Who gets asked is decided on the server (lib/relay.js).
    level = "warn";
    title = `Hindi pa naka-log ang ${fmtHM(m.relay.time)} na gamot ${m.isSelf ? "mo" : `ni ${m.short}`}`;
    why = relayWhy(m, now) + (bpHigh ? ` Mataas din ang huling BP: ${bp.sys}/${bp.dia}.` : "");
  } else if (bpHigh && morning && !morningTaken && morning.time <= hm) {
    level = "warn";
    title = `Bantayan: ${m.short}'s BP is high and the morning dose isn't logged`;
    why = `BP ${bp.sys}/${bp.dia} this morning. The ${fmtHM(morning.time)} medicines aren't marked as taken.`;
  } else if (bpHigh) {
    level = "warn";
    title = `Bantayan: ${m.short}'s BP is trending up`;
    why = `BP ${bp.sys}/${bp.dia} this morning.`;
  } else if (lowMeds.length) {
    level = "warn";
    title = `${m.short}'s ${lowMeds[0].name} is running out`;
    why = `${lowMeds[0].left} left, about ${lowMeds[0].daysLeft} days.`;
  }

  return { today, taken, schedule, hm, nextDue, morning, morningTaken, moodEvent, bp, bpHigh, alerts, activeAlert, adherence, missedCount, lowMeds, insights, level, title, why };
}

/** What the family should know about an unlogged dose. "Not logged" until someone has checked. */
function relayWhy(m, now) {
  const r = m.relay;
  if (r.status === "checked") return `Na-check ni ${r.by.short}: hindi pa nainom. Kung hindi sigurado kung iinom pa, itanong muna sa doktor o pharmacist.`;
  if (r.status === "claimed") return `Tinitingnan na ni ${r.by.short}.`;
  const who = r.everyone ? "Tinanong na ang buong pamilya." : `Tinanong na si ${r.asked.map((a) => a.short).join(" at si ")}.`;
  return who + (r.next ? ` Kung walang sasagot, ${r.next.short ? `si ${r.next.short}` : "ang buong pamilya"} ang susunod sa ${mmss(new Date(r.next.at) - now)}.` : "");
}

/** "8:00 AM sa Lipa · 4:00 AM sa Dubai", only when the two clocks differ. */
function twoClocks(m, me, now) {
  if (m.id === me.id || m.timeZone === me.timeZone) return null;
  const city = (x) => (x.place || x.timeZone.split("/").pop().replace("_", " ")).split(/,| \(/)[0];
  return `Ngayon: ${fmtHM(local(now, m.timeZone).hm)} sa ${city(m)} · ${fmtHM(local(now, me.timeZone).hm)} sa ${city(me)}`;
}

function RelayBanner({ m, d, me, now, actions, onOpen }) {
  const r = m.relay;
  const mine = r.by?.id === me.id;
  const clocks = twoClocks(m, me, now);
  return (
    <section className="alert warn relay">
      <span className="avatar big">{m.avatar}</span>
      <div className="grow">
        {r.youAsked && r.status === "asked" && <span className="chip asked">Ikaw ang tinatanong</span>}
        <h2>Hindi pa naka-log ang {fmtHM(r.time)} na gamot {m.isSelf ? "mo" : `ni ${m.short}`}</h2>
        <p>{relayWhy(m, now)}</p>
        <p className="muted small">{d.schedule.find((x) => x.time === r.time)?.meds.map((x) => `${x.name} ${x.dose}`).join(" + ")}{clocks && ` · ${clocks}`}{r.demo && " · demo: 30 segundo bawat hakbang"}</p>
      </div>
      <div className="alert-actions">
        {!m.isSelf && r.status === "asked" && <button className="primary" onClick={() => actions.relay(m, "claim")}>Ako ang titingin</button>}
        <button className={m.isSelf || r.status !== "asked" ? "primary" : ""} onClick={() => actions.relay(m, "dose")}>{m.isSelf ? "Nainom ko na ✓" : "Nainom na niya ✓"}</button>
        {!m.isSelf && r.status === "claimed" && mine && <button onClick={() => actions.relay(m, "checked")}>Hindi pa nainom</button>}
        {onOpen && <button className="ghost" onClick={onOpen}>Open {m.short}'s page →</button>}
      </div>
    </section>
  );
}

/** Who is asked, and in what order, when this member's dose isn't logged. */
function Helpers({ m, fam, me, actions }) {
  const byId = Object.fromEntries(fam.roster.map((r) => [r.id, r]));
  const toggle = (id) => actions.setHelpers(m, m.helpers.includes(id) ? m.helpers.filter((x) => x !== id) : [...m.helpers, id]);
  const others = fam.roster.filter((r) => r.id !== m.id);
  const helping = m.helpers.includes(me.id);
  return (
    <section className="card helpers">
      <h3>Mga katuwang {m.isSelf ? "mo" : `ni ${m.short}`}</h3>
      <p className="muted small">{m.hidden.meds || !m.sharing.meds ? "Naka-private ang gamot, kaya walang tatanungin." : "Kapag hindi naka-log ang gamot, sila ang tatanungin, ayon sa pagkakasunod."}</p>
      <div className="helper-list">
        {m.isSelf ? others.map((r) => {
          const i = m.helpers.indexOf(r.id);
          return <button key={r.id} aria-pressed={i >= 0} className={`helper ${i >= 0 ? "on" : ""}`} onClick={() => toggle(r.id)}>{r.avatar} {r.short}{i >= 0 && <b className="n">{i + 1}</b>}</button>;
        }) : m.helpers.map((id, i) => <span key={id} className="helper on">{byId[id]?.avatar} {byId[id]?.short}<b className="n">{i + 1}</b></span>)}
        {!m.isSelf && m.helpers.length === 0 && <span className="muted small">Wala pa. Ang buong pamilya ang tatanungin.</span>}
      </div>
      {m.isSelf
        ? <p className="muted small">I-tap para idagdag o alisin. Ang una mong pinili ang unang tatanungin.</p>
        : <button className={helping ? "" : "primary"} onClick={() => toggle(me.id)}>{helping ? "Alisin ako bilang katuwang" : `Tutulong ako kay ${m.short}`}</button>}
    </section>
  );
}

/* ---------------- family home ---------------- */

function Home({ fam, ds, me, now, flash, go, actions }) {
  const active = fam.members.filter((m) => ds[m.id].activeAlert);
  const feed = fam.members
    .flatMap((m) => m.events.map((e) => ({ e, m })))
    .sort((a, b) => b.e.date.localeCompare(a.e.date))
    .slice(0, 12);
  const names = fam.roster;
  const watch = fam.members.find((m) => ds[m.id].level === "warn");
  const calm = !active.length && !watch;
  // Doses this viewer is being asked about come first.
  const relays = fam.members.filter((m) => m.relay && !ds[m.id].activeAlert).sort((a, b) => b.relay.youAsked - a.relay.youAsked);

  return (
    <>
      <div className="topbar">
        <div>
          <h1>{fam.family.name}</h1>
          <div className="muted small">{fmtDate(new Date().toISOString())} · You're viewing as {me.avatar} {me.name}</div>
        </div>
        <div className={`live ${flash ? "on" : ""}`}><span className="dot" /> Live</div>
      </div>

      {calm && (
        <section className="alert ok">
          <img src="/stickers/pamilya.png" alt="" width="64" height="64" />
          <div className="grow"><h2>Okay ang lahat ngayon</h2><p>No one in the family needs help right now.</p></div>
        </section>
      )}
      {!calm && !active.length && !relays.length && <AlertBanner m={watch} d={ds[watch.id]} names={names} now={now} flash={false} actions={actions} onOpen={() => go(watch.id)} />}
      {active.map((m) => (
        <AlertBanner key={m.id} m={m} d={ds[m.id]} names={names} now={now} flash={flash} actions={actions} onOpen={() => go(m.id)} />
      ))}
      {relays.map((m) => <RelayBanner key={m.id} m={m} d={ds[m.id]} me={me} now={now} actions={actions} onOpen={() => go(m.id)} />)}

      <section className="family-grid">
        {fam.members.map((m) => <MemberCard key={m.id} m={m} d={ds[m.id]} onClick={() => go(m.id)} />)}
      </section>

      <section className="row">
        {!me.routine?.resting && <div className="grow"><GardenCard key={fam.demoKey} fam={fam} me={me} actions={actions} quiet={active.length > 0} /></div>}
        <div className="grow"><RoutineCard me={me} actions={actions} /></div>
      </section>

      <section className="row">
        <div className="card grow">
          <h3>Family activity</h3>
          {feed.length === 0 && <div className="empty"><img src="/stickers/wala-pang-balita.png" alt="" width="72" height="72" /><p className="muted">Wala pang balita ngayon. Lalabas dito ang mga tap mula sa relo at phone.</p></div>}
          <ul className="feed">
            {feed.map(({ e, m }) => (
              <li key={e.id} className={e.type} onClick={() => go(m.id)}>
                <span className="time">{fmtTime(e.date)}</span>
                <span className="mini-av">{m.avatar}</span>
                <span className="grow"><b>{m.short}</b> · {feedText(e, m)}</span>
                <span className="src">{e.source === "watch" ? "⌚" : ""}</span>
              </li>
            ))}
          </ul>
          <p className="muted small">You only see what each person chose to share.</p>
        </div>
        <Invite fam={fam} actions={actions} />
      </section>
    </>
  );
}

function feedText(e, m) {
  if (e.type === "ack") return `${e.by || "Family"} is calling ${m.short}`;
  if (e.type === "tasks") return "Natapos ang lahat ng gawain ngayon 🥭";
  if (e.type === "cheer") return `Pinalakpakan ni ${e.by} 👏`;
  if (e.type === "claim") return `Titingnan ni ${e.by} ang ${fmtHM(e.detail)} na gamot`;
  if (e.type === "checked") return `Na-check ni ${e.by}: hindi pa nainom ang ${fmtHM(e.detail)} na gamot`;
  if (e.type === "dose" && /^\d\d:\d\d$/.test(e.detail)) return `${e.label} (${fmtHM(e.detail)})${e.byId && e.byId !== m.id ? ` · ni-log ni ${e.by}` : ""}`;
  if (e.type === "rx") return `${e.label}${e.by ? ` by ${e.by}` : ""}: ${e.detail}`;
  return `${e.label}${e.detail ? ` · ${e.detail}` : ""}`;
}

function MemberCard({ m, d, onClick }) {
  const sharedCount = Object.values(m.sharing).filter(Boolean).length;
  const status = { danger: "😣 Needs help", warn: "⚠️ Bantayan", ok: "🟢 Okay" }[d.level];
  const lock = <span className="locked-val">🔒 Private</span>;
  return (
    <button className={`mcard ${d.level}`} onClick={onClick}>
      <div className="mcard-head">
        <span className="avatar">{m.avatar}</span>
        <span className="grow">
          <span className="mcard-name"><b>{m.short}</b>{m.isSelf && <span className="chip you">You</span>}</span>
          <span className="muted small">{m.relation}{m.age ? ` · ${m.age}` : ""}</span>
        </span>
        <span className="dev" title={m.device}>{m.device === "watch" ? "⌚" : "📱"}</span>
      </div>
      <div className={`status ${d.level}`}>{status}</div>
      <div className="mrow"><span>💊 Gamot</span>{m.hidden.meds ? lock : <b>{d.schedule.length ? `${Object.keys(d.taken).length}/${d.schedule.length} today` : "None"}</b>}</div>
      <div className="mrow"><span>❤️ BP</span>{m.hidden.vitals ? lock : <b className={d.bpHigh ? "warn-text" : ""}>{d.bp ? `${d.bp.sys}/${d.bp.dia}` : "—"}</b>}</div>
      <div className="mrow"><span>🙂 Check-in</span>{m.hidden.checkins ? lock : <b>{d.moodEvent ? (d.moodEvent.type === "unwell" ? "😣 Masama" : d.moodEvent.detail) : "None yet"}</b>}</div>
      <div className="muted small share-count">{m.isSelf ? "Your card" : `Shares ${sharedCount} of 4 with the family`}</div>
    </button>
  );
}

function Invite({ fam, actions }) {
  const [form, setForm] = useState({ name: "", relation: "Apo (grandchild)", avatar: "👦🏽", code: fam.family.code });
  const [open, setOpen] = useState(false);
  return (
    <div className="card side invite">
      <h3>Invite family</h3>
      <div className="code">{fam.family.code}</div>
      <p className="muted small">Share this code. Everyone who joins picks what they share; nothing about them is visible until they choose.</p>
      {!open ? (
        <button className="full" onClick={() => setOpen(true)}>Simulate someone joining</button>
      ) : (
        <form className="join" onSubmit={async (e) => { e.preventDefault(); if (await actions.join(form)) { setOpen(false); setForm({ ...form, name: "" }); } }}>
          <input className="in" placeholder="Name, e.g. Mark Santos" value={form.name} onChange={(e) => setForm({ ...form, name: e.target.value })} required />
          <select className="in" value={form.relation} onChange={(e) => setForm({ ...form, relation: e.target.value })}>
            {["Apo (grandchild)", "Anak (child)", "Kapatid (sibling)", "Pamangkin (niece/nephew)", "Asawa (spouse)", "Caregiver"].map((r) => <option key={r}>{r}</option>)}
          </select>
          <div className="av-pick">
            {["👦🏽", "👧🏽", "🧑🏽", "👨🏽", "👩🏽", "🧓🏽"].map((a) => (
              <button type="button" key={a} className={form.avatar === a ? "on" : ""} onClick={() => setForm({ ...form, avatar: a })}>{a}</button>
            ))}
          </div>
          <input className="in" value={form.code} onChange={(e) => setForm({ ...form, code: e.target.value })} aria-label="Family code" />
          <button className="primary" type="submit">Join {fam.family.name}</button>
        </form>
      )}
    </div>
  );
}

/* ---------------- member page ---------------- */

function MemberPage({ m, d, fam, me, tab, go, now, flash, actions }) {
  return (
    <>
      <div className="mhead">
        <button className="link" onClick={() => go(null)}>← {fam.family.name}</button>
        <div className="mhead-row">
          <span className="avatar big">{m.avatar}</span>
          <div className="grow">
            <h1>{m.name}{m.isSelf && <span className="chip you">You</span>}</h1>
            <div className="muted small">{m.relation}{m.age ? ` · ${m.age}` : ""}{m.place ? ` · ${m.place}` : ""} · {m.device === "watch" ? "⌚ Apple Watch" : "📱 Phone"}</div>
          </div>
          <div className={`live ${flash ? "on" : ""}`}><span className="dot" /> Live</div>
        </div>
        <div className="tabs">
          {TABS.map(([id, icon, label]) => (
            <button key={id} className={`tab ${tab === id ? "active" : ""}`} onClick={() => go(m.id, id)}>
              {icon} {label}
              {id === "alerts" && d.activeAlert && <span className="badge">1</span>}
              {((id === "gamot" && m.hidden.meds) || (id === "vitals" && m.hidden.vitals) || (id === "alerts" && m.hidden.alerts)) && <span className="lock-ic">🔒</span>}
            </button>
          ))}
        </div>
      </div>

      {tab === "overview" && <Overview m={m} d={d} fam={fam} me={me} now={now} flash={flash} actions={actions} go={go} />}
      {tab === "gamot" && (m.hidden.meds ? <Locked m={m} what="meds" /> : <Gamot m={m} d={d} actions={actions} />)}
      {tab === "vitals" && (m.hidden.vitals ? <Locked m={m} what="vitals" /> : <Vitals m={m} d={d} />)}
      {tab === "alerts" && (m.hidden.alerts ? <Locked m={m} what="alerts" /> : <Alerts m={m} d={d} actions={actions} />)}
      {tab === "brief" && <Brief m={m} d={d} actions={actions} />}
      {tab === "privacy" && <Privacy m={m} fam={fam} me={me} actions={actions} />}
    </>
  );
}

function Locked({ m, what }) {
  return (
    <section className="card locked">
      <div className="lock-big">🔒</div>
      <b>{m.short} keeps their {SHARE_LABEL[what]} private.</b>
      <p className="muted small">Only {m.short} can change this in their Privacy settings.</p>
    </section>
  );
}

function Overview({ m, d, fam, me, now, flash, actions, go }) {
  const lockTile = (label, what) => <Tile label={label} value="🔒 Private" sub={`${m.short} doesn't share ${SHARE_LABEL[what]}`} />;
  return (
    <>
      {m.hidden.alerts
        ? <section className="alert muted-alert"><div className="alert-icon">🔒</div><div><h2>Alerts are private</h2><p>{m.short} has turned off alert sharing, so the family isn't notified when they feel unwell.</p></div></section>
        : (!m.relay || d.activeAlert) && <AlertBanner m={m} d={d} names={fam.roster} now={now} flash={flash} actions={actions} />}
      {m.relay && <RelayBanner m={m} d={d} me={me} now={now} actions={actions} />}

      <section className="grid4">
        {m.hidden.meds ? lockTile("Gamot ngayon", "meds") : (
          <Tile label="Gamot ngayon" value={d.schedule.length ? `${Object.keys(d.taken).length}/${d.schedule.length} nainom` : "None"} sub={d.nextDue ? `Next: ${fmtHM(d.nextDue.time)} · ${d.nextDue.meds.map((x) => x.name).join(", ")}` : d.schedule.length ? "All done for today ✓" : "No scheduled medicines"} tone={d.nextDue && d.nextDue.time <= d.hm ? "warn" : "good"} onClick={() => go(m.id, "gamot")} />
        )}
        {m.hidden.checkins ? lockTile("Pakiramdam", "checkins") : (
          <Tile label="Pakiramdam" value={d.moodEvent ? (d.moodEvent.type === "unwell" ? "😣 Masama" : d.moodEvent.detail) : "—"} sub={d.moodEvent ? fmtTime(d.moodEvent.date) : "No check-in yet"} tone={d.moodEvent?.type === "unwell" ? "bad" : d.moodEvent ? "good" : ""} />
        )}
        {m.hidden.vitals ? lockTile("Blood pressure", "vitals") : (
          <Tile label="Blood pressure" value={d.bp ? `${d.bp.sys}/${d.bp.dia}` : "—"} sub={!d.bp ? "No readings yet" : d.bpHigh ? "Above 140/90" : "In range"} tone={d.bpHigh ? "warn" : d.bp ? "good" : ""} spark={m.bp.length > 1 ? m.bp.map((x) => x.sys) : null} onClick={() => go(m.id, "vitals")} />
        )}
        {m.hidden.vitals ? lockTile("Steps today", "vitals") : (
          <Tile label="Steps today" value={m.steps.length ? m.steps.at(-1).value.toLocaleString() : "—"} sub={m.steps.length ? `avg ${Math.round(m.steps.reduce((a, b) => a + b.value, 0) / m.steps.length).toLocaleString()} / day` : "No data yet"} spark={m.steps.length > 1 ? m.steps.map((x) => x.value) : null} onClick={() => go(m.id, "vitals")} />
        )}
      </section>

      <section className="row">
        <div className="card grow">
          <h3>Araw ni {m.short} (today)</h3>
          <DayTimeline m={m} d={d} />
        </div>
        <div className="card side">
          {d.insights.length > 0 ? (
            <>
              <h3>Napansin namin (this week)</h3>
              <ul className="insights">{d.insights.map((i, k) => <li key={k} className={i.tone}><span>{i.icon}</span>{i.text}</li>)}</ul>
              <p className="muted small">Patterns from simple rules, not a diagnosis.</p>
            </>
          ) : (
            <>
              <h3>Medical ID</h3>
              {m.hidden.meds ? <p className="muted small">🔒 {m.short} doesn't share medical details.</p> : (
                <>
                  <div className="kv"><span>Conditions</span><b>{m.conditions.join(", ") || "None listed"}</b></div>
                  <div className="kv"><span>Allergies</span><b>{m.allergies}</b></div>
                  <div className="kv"><span>Medicines</span><b>{m.meds.map((x) => x.name).join(", ") || "None"}</b></div>
                </>
              )}
            </>
          )}
        </div>
      </section>

      <Helpers m={m} fam={fam} me={me} actions={actions} />

      <section className="row">
        <div className="card grow">
          <div className="card-head"><h3>Blood pressure · 7 days</h3>{!m.hidden.vitals && <button className="link" onClick={() => go(m.id, "vitals")}>All vitals →</button>}</div>
          {m.hidden.vitals ? <p className="muted">🔒 {m.short} keeps their vitals private.</p> : m.bp.length > 1 ? <BPChart data={m.bp} /> : <p className="muted">No readings yet.</p>}
        </div>
        <div className="card side">
          <div className="card-head"><h3>{m.nextVisit ? "Next consult" : "Gamot"}</h3></div>
          {m.nextVisit && (
            <>
              <div className="big-date">{fmtDate(m.nextVisit)}</div>
              <p className="muted small">10:00 AM · Teleconsult with Dr. Reyes (sample)</p>
              <button className="primary full" onClick={() => go(m.id, "brief")}>Prepare visit brief</button>
            </>
          )}
          {!m.hidden.meds && <button className="full" onClick={() => actions.scan(m)}>📸 New prescription for {m.short}? Scan it</button>}
        </div>
      </section>
    </>
  );
}

function AlertBanner({ m, d, names, now, flash, actions, onOpen }) {
  const a = d.activeAlert;
  const others = names.filter((n) => n.id !== m.id).map((n) => n.short);
  return (
    <section className={`alert ${d.level} ${flash ? "pulse" : ""}`}>
      <div className="alert-icon">{d.level === "danger" ? "🚨" : d.level === "warn" ? "⚠️" : "✅"}</div>
      <div className="grow">
        <h2>{d.title}</h2>
        <p>{d.why}</p>
        {a && (
          <div className="escalation">
            <Step done text={`Family notified: ${others.join(", ")}`} time={fmtTime(a.date)} />
            <Step done={a.escalated} active={!a.escalated} text={a.escalated ? "No response yet: suggest a teleconsult" : `Suggests a teleconsult in ${mmss(a.remaining)} if no one responds`} />
          </div>
        )}
      </div>
      {!a && onOpen && <div className="alert-actions"><button onClick={onOpen}>Open {m.short}'s page →</button></div>}
      {a && (
        <div className="alert-actions">
          {!m.isSelf && <button className="primary" onClick={() => actions.ack(m, a.id)}>📞 Tatawagan ko si {m.short}</button>}
          <button onClick={() => actions.consult(m)}>🩺 Request teleconsult</button>
          {onOpen && <button className="ghost" onClick={onOpen}>Open {m.short}'s page →</button>}
        </div>
      )}
    </section>
  );
}

function Step({ done, active, text, time }) {
  return (
    <div className={`step ${done ? "done" : ""} ${active ? "active" : ""}`}>
      <span className="bullet">{done ? "✓" : "…"}</span>
      <span>{text}</span>
      {time && <span className="muted small">{time}</span>}
    </div>
  );
}

function DayTimeline({ m, d }) {
  const items = [
    ...(d.bp ? [{ time: d.bp.date, icon: "🩺", text: `BP reading ${d.bp.sys}/${d.bp.dia}`, tone: d.bpHigh ? "warn" : "" }] : []),
    ...d.today.filter((e) => e.type !== "consult").map((e) => ({
      time: e.date,
      icon: { dose: "💊", unwell: "😣", snooze: "⏰", rx: "🧾", ack: "📞", claim: "👀", checked: "👀", tasks: "🥭", cheer: "👏" }[e.type] || "🙂",
      text: feedText(e, m),
      tone: e.type === "unwell" ? "bad" : e.type === "dose" || e.type === "ack" ? "good" : "",
      src: e.source,
    })),
  ].sort((a, b) => new Date(a.time) - new Date(b.time));
  const upcoming = d.schedule.filter((x) => !d.taken[x.time]).map((x) => ({ label: fmtHM(x.time), text: x.meds.map((y) => `${y.name} ${y.dose}`).join(" + ") }));

  if (!items.length && !upcoming.length) {
    return <p className="muted">{m.hidden.meds && m.hidden.checkins ? `🔒 ${m.short} doesn't share daily activity.` : "Nothing yet today."}</p>;
  }
  return (
    <ol className="timeline">
      {items.map((i, k) => (
        <li key={k} className={i.tone}>
          <span className="t">{fmtTime(i.time)}</span>
          <span className="ic">{i.icon}</span>
          <span className="tx">{i.text}</span>
          {i.src === "watch" && <span className="src">⌚</span>}
        </li>
      ))}
      {upcoming.map((u, k) => (
        <li key={`u${k}`} className="upcoming">
          <span className="t">{u.label}</span>
          <span className="ic">○</span>
          <span className="tx">{u.text} <span className="muted small">· due</span></span>
        </li>
      ))}
    </ol>
  );
}

function Gamot({ m, d, actions }) {
  const byDay = new Map();
  for (const x of m.doses) {
    if (!byDay.has(x.daysAgo)) byDay.set(x.daysAgo, { date: x.date });
    byDay.get(x.daysAgo)[x.time] = x.taken;
  }
  const pastDays = [...byDay.entries()].sort((a, b) => b[0] - a[0]).map(([, v]) => v);
  const rows = [...new Set([...m.doses.map((x) => x.time), ...d.schedule.map((x) => x.time)])].sort();
  const hm = d.hm;
  return (
    <>
      <section className="scan-cta" onClick={() => actions.scan(m)}>
        <div className="scan-icon">📸</div>
        <div className="grow">
          <b>May bagong reseta si {m.short}? Kunan ng litrato.</b>
          <div className="small">AI reads the medicines and times, you check them, and {m.short}'s {m.device} reminds them automatically.</div>
        </div>
        <button className="primary">Scan prescription</button>
      </section>

      <section className="card">
        <h3>Ngayong araw · {Object.keys(d.taken).length} of {d.schedule.length} done</h3>
        {d.schedule.length === 0 && <p className="muted">No scheduled medicines yet. Scan a prescription to add some.</p>}
        <div className="sched">
          {d.schedule.map((slot) => {
            const done = d.taken[slot.time];
            const late = !done && slot.time <= hm;
            return (
              <div key={slot.time} className={`sched-row ${done ? "ok" : late ? "late" : ""}`}>
                <span className="t">{fmtHM(slot.time)}</span>
                <span className="grow">{slot.meds.map((x) => `${x.name} ${x.dose}`).join(" + ")}</span>
                <span className={`chip ${done ? "good" : late ? "warn" : ""}`}>{done ? `✓ Nainom ${fmtTime(done)}` : late ? "Due na" : "Mamaya"}</span>
              </div>
            );
          })}
        </div>
      </section>

      <section className="grid3">
        {m.meds.map((x) => {
          const perDay = Math.max(1, x.times.length);
          const daysLeft = Math.floor(x.left / perDay);
          const low = !x.asNeeded && !x.days && daysLeft <= 5;
          const allergy = allergyWarning(x.name, m.allergies, m.short);
          const ends = x.endsAt ? new Date(x.endsAt) : null;
          return (
            <div key={x.id} className={`card med ${x.source === "prescription" ? "new" : ""}`}>
              <div className="med-head">
                <span className="pillicon">💊</span>
                <div className="grow"><b>{x.name} {x.dose}</b><div className="muted small">{x.purpose || "—"}</div></div>
                {x.source === "prescription" && <span className="chip new">Bago</span>}
              </div>
              <div className="times">
                {x.asNeeded ? <span className="chip">Kapag kailangan</span> : x.times.map((t) => <span key={t} className="chip time">⏰ {fmtHM(t)}</span>)}
              </div>
              {!x.asNeeded && (
                <>
                  <div className="stock"><div className={`stock-bar ${low ? "low" : ""}`} style={{ width: `${Math.min(100, (x.left / 30) * 100)}%` }} /></div>
                  <div className="row-between">
                    <span className="small">{x.left} left</span>
                    <span className={`small ${low ? "bad-text" : "muted"}`}>{ends ? `until ${fmtDate(ends.toISOString())}` : `${daysLeft} days`}</span>
                  </div>
                </>
              )}
              {allergy && <div className="dangerbox small">🚫 {allergy}</div>}
              {low && <button className="primary full">Order refill (demo)</button>}
              {x.source === "prescription" && <button className="ghost small" onClick={() => actions.removeMed(m, x.id)}>Remove</button>}
            </div>
          );
        })}
        {d.adherence !== null && (
          <div className="card med">
            <div className="muted small">Taken this week</div>
            <div className="huge">{d.adherence}%</div>
            <div className="muted small">{d.missedCount} missed doses in the last 6 days</div>
          </div>
        )}
      </section>

      {pastDays.length > 0 && (
        <section className="card">
          <h3>Last 7 days</h3>
          <table className="adh-table">
            <thead><tr><th />{pastDays.map((x, i) => <th key={i}>{fmtDay(x.date)}</th>)}<th>Today</th></tr></thead>
            <tbody>
              {rows.map((t) => {
                const inToday = d.schedule.some((x) => x.time === t);
                return (
                  <tr key={t}>
                    <td className="muted small">{fmtHM(t)}</td>
                    {pastDays.map((x, i) => <td key={i}>{x[t] === undefined ? <span className="dotc p">–</span> : <span className={`dotc ${x[t] ? "y" : "n"}`}>{x[t] ? "✓" : "✕"}</span>}</td>)}
                    <td>{inToday ? <span className={`dotc ${d.taken[t] ? "y" : "p"}`}>{d.taken[t] ? "✓" : "·"}</span> : <span className="dotc p">–</span>}</td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </section>
      )}
    </>
  );
}

function Vitals({ m, d }) {
  if (!m.bp.length && !m.steps.length) return <section className="card"><p className="muted">No readings yet. Connect Apple Health or add a reading.</p></section>;
  const avg = (arr) => Math.round((arr.reduce((a, b) => a + b.value, 0) / arr.length) * 10) / 10;
  return (
    <>
      {m.bp.length > 1 && (
        <section className="card">
          <div className="card-head"><h3>Blood pressure</h3><span className={`chip ${d.bpHigh ? "warn" : "good"}`}>{d.bp.sys}/{d.bp.dia} today</span></div>
          <BPChart data={m.bp} />
        </section>
      )}
      <section className="grid3">
        {m.hr.length > 0 && <div className="card"><div className="card-head"><h3>Resting heart rate</h3><span className="muted small">avg {avg(m.hr)} bpm</span></div><Bars data={m.hr} warnAbove={80} /></div>}
        {m.sleep.length > 0 && <div className="card"><div className="card-head"><h3>Sleep</h3><span className="muted small">avg {avg(m.sleep)} h</span></div><Bars data={m.sleep} warnBelow={5.5} /></div>}
        {m.steps.length > 0 && <div className="card"><div className="card-head"><h3>Steps</h3><span className="muted small">avg {Math.round(avg(m.steps)).toLocaleString()}</span></div><Bars data={m.steps} warnBelow={1500} /></div>}
      </section>
      <p className="muted small">Source: Apple Health via {m.short}'s {m.device === "watch" ? "iPhone and Watch" : "phone"} (simulated readings).</p>
    </>
  );
}

function Alerts({ m, d, actions }) {
  return (
    <section className="card">
      <h3>Alert history</h3>
      {d.alerts.length === 0 && <p className="muted">No alerts yet. When {m.short} taps “Masama pakiramdam ko”, it shows here.</p>}
      <ul className="alert-list">
        {d.alerts.map((a) => (
          <li key={a.id} className={a.ack ? "resolved" : "open"}>
            <div className="grow">
              <b>😣 Masama ang pakiramdam</b>
              <div className="muted small">{fmtDate(a.date)} · {fmtTime(a.date)} · from {a.source === "watch" ? "watch ⌚" : "demo panel"}</div>
              <div className="small">
                {a.ack ? `✓ ${a.ack.by || "Family"} responded at ${fmtTime(a.ack.date)} (${Math.max(1, Math.round((new Date(a.ack.date) - new Date(a.date)) / 1000))}s later)`
                  : a.escalated ? "⚠ No response: teleconsult suggested" : `Waiting for a response · suggests a teleconsult in ${mmss(a.remaining)}`}
                {a.consult && " · 🩺 teleconsult requested"}
              </div>
            </div>
            {!a.ack && !m.isSelf && <button className="primary" onClick={() => actions.ack(m, a.id)}>📞 Tatawagan ko</button>}
          </li>
        ))}
      </ul>
      <h3 style={{ marginTop: 20 }}>Alert rules</h3>
      <ul className="rules small">
        <li><b>Red:</b> {m.short} taps “Masama pakiramdam ko” → everyone in the family is notified immediately.</li>
        <li><b>Escalation:</b> no response in 2 min (demo; 15 min in real life) → suggest a teleconsult.</li>
        <li><b>Missed dose:</b> not logged 30 min after its time → the first helper is asked, then the next one every 15 min, then the whole family. Times follow {m.short}'s own clock.</li>
        <li><b>Amber:</b> a dose not logged, BP ≥ 140/90, or medicine running out within 5 days.</li>
        <li>Rules are fixed and reviewable. AI never decides when to alert.</li>
      </ul>
    </section>
  );
}

function Brief({ m, d, actions }) {
  if (m.hidden.meds && m.hidden.vitals) return <Locked m={m} what="meds" />;
  const unwellToday = d.today.some((e) => e.type === "unwell");
  const q = [];
  if (d.bpHigh) q.push("Should the BP medicine change since BP is trending up?");
  if (d.missedCount > 0) q.push("What should we do when a dose is missed?");
  if (d.insights.some((i) => i.icon === "😴")) q.push("Could poor sleep be affecting BP?");
  if (unwellToday) q.push("Is today's “feeling unwell” related to the readings above?");
  if (!q.length) q.push("Is the current treatment still right, or can anything be reduced?");
  return (
    <section className="card brief">
      <div className="card-head">
        <h3>Visit brief · {fmtDate(new Date().toISOString())}</h3>
        <span className="chip warn">Draft · needs a doctor's review</span>
      </div>
      <div className="kv"><span>Patient</span><b>{m.name}{m.age ? `, ${m.age}` : ""}{m.conditions.length ? ` · ${m.conditions.join(", ")}` : ""}</b></div>
      {!m.hidden.meds && <div className="kv"><span>Allergies</span><b>{m.allergies}</b></div>}
      {!m.hidden.meds && <div className="kv"><span>Medicines</span><b>{m.meds.map((x) => `${x.name} ${x.dose} (${x.asNeeded ? "as needed" : x.times.map(fmtHM).join(", ")})${x.source === "prescription" ? " · new" : ""}`).join("; ") || "None"}</b></div>}
      <h4>Last 7 days</h4>
      <ul>
        {m.bp.length > 1 && <li>BP went from {m.bp[0].sys}/{m.bp[0].dia} to {d.bp.sys}/{d.bp.dia}; {m.bp.filter((x) => x.sys >= 140).length} of {m.bp.length} readings ≥ 140.</li>}
        {d.adherence !== null && <li>{d.adherence}% of doses taken; {d.missedCount} missed.</li>}
        {d.insights.map((i, k) => <li key={k}>{i.text}</li>)}
        {unwellToday && <li><b>Today:</b> reported feeling unwell.</li>}
        {(m.hidden.meds || m.hidden.vitals) && <li className="muted">🔒 Some details are private, so they're left out of this brief.</li>}
      </ul>
      <h4>Questions for the doctor</h4>
      <ul>{q.map((x) => <li key={x}>{x}</li>)}</ul>
      <div className="brief-actions">
        <button className="primary" onClick={() => actions.consult(m)}>🩺 Request teleconsult with this brief</button>
        <button onClick={() => window.print()}>🖨 Print / PDF</button>
      </div>
      <p className="note">Built from fixed rules today; an AI-written version (e.g. Claude) can come later, still with a doctor's review.</p>
    </section>
  );
}

function Privacy({ m, fam, me, actions }) {
  const others = fam.roster.filter((r) => r.id !== m.id);
  return (
    <>
      <section className="card">
        <h3>{m.isSelf ? "What you share with the family" : `What ${m.short} shares with the family`}</h3>
        <div className="share-list">
          {SHARE.map(([key, icon, label, desc]) => {
            const on = m.sharing[key];
            return (
              <div key={key} className="share-row">
                <span className="share-ic">{icon}</span>
                <div className="grow">
                  <b>{label}</b>
                  <div className="muted small">{desc}</div>
                  {m.isSelf && key === "alerts" && !on && <div className="warnbox small">If this is off, no one is notified when you feel unwell.</div>}
                </div>
                {m.isSelf ? (
                  <button role="switch" aria-checked={on} aria-label={label} className={`switch ${on ? "on" : ""}`} onClick={() => actions.setSharing({ [key]: !on })}><span /></button>
                ) : (
                  <span className={`chip ${on ? "good" : ""}`}>{on ? "Shared" : "🔒 Private"}</span>
                )}
              </div>
            );
          })}
        </div>
        <p className="muted small">{m.isSelf ? "Changes apply right away. Only you can change these." : `Only ${m.short} can change these. You're viewing as ${me.short}.`}</p>
      </section>
      <section className="card">
        <h3>Who can see {m.isSelf ? "your" : `${m.short}'s`} shared info</h3>
        <div className="who-list">
          {others.map((r) => <span key={r.id} className="chip who-chip">{r.avatar} {r.short}</span>)}
        </div>
        <p className="muted small">Everyone in {fam.family.name}. People outside the family never see anything.</p>
      </section>
    </>
  );
}

/* ---------------- small components ---------------- */

function Tile({ label, value, sub, tone = "", spark, onClick }) {
  return (
    <button className={`tile ${tone}`} onClick={onClick} disabled={!onClick}>
      <div className="muted small">{label}</div>
      <div className="big">{value}</div>
      <div className="row-between">
        <span className="muted small">{sub}</span>
        {spark && <Spark values={spark} />}
      </div>
    </button>
  );
}

function Spark({ values }) {
  const W = 60, H = 20, min = Math.min(...values), max = Math.max(...values);
  const pts = values.map((v, i) => `${(i * W) / (values.length - 1)},${H - ((v - min) / (max - min || 1)) * H}`).join(" ");
  return <svg width={W} height={H} className="spark"><polyline points={pts} /></svg>;
}

function BPChart({ data }) {
  const W = 620, H = 190, P = 30, min = 70, max = 170;
  const x = (i) => P + (i * (W - P * 2)) / (data.length - 1);
  const y = (v) => H - P - ((v - min) / (max - min)) * (H - P * 2);
  const line = (k) => data.map((d, i) => `${i ? "L" : "M"}${x(i)},${y(d[k])}`).join(" ");
  return (
    <svg viewBox={`0 0 ${W} ${H}`} className="chart" role="img" aria-label="Blood pressure chart">
      <rect x={P} y={y(170)} width={W - P * 2} height={y(140) - y(170)} className="zone" />
      <line x1={P} x2={W - P} y1={y(140)} y2={y(140)} className="limit" />
      <text x={W - P} y={y(140) - 5} className="lbl" textAnchor="end">140</text>
      <path d={line("sys")} className="sys" />
      <path d={line("dia")} className="dia" />
      {data.map((d, i) => (
        <g key={i}>
          <circle cx={x(i)} cy={y(d.sys)} r="4.5" className={d.sys >= 140 ? "pt hi" : "pt"} />
          <circle cx={x(i)} cy={y(d.dia)} r="3" className="pt d" />
          <text x={x(i)} y={H - 8} className="lbl" textAnchor="middle">{i === data.length - 1 ? "Today" : fmtDay(d.date)}</text>
          <text x={x(i)} y={y(d.sys) - 10} className={`lbl ${d.sys >= 140 ? "strong" : ""}`} textAnchor="middle">{d.sys}</text>
        </g>
      ))}
    </svg>
  );
}

function Bars({ data, warnAbove, warnBelow }) {
  const max = Math.max(...data.map((x) => x.value)) * 1.15;
  return (
    <div className="bars">
      {data.map((x, i) => {
        const warn = (warnAbove && x.value > warnAbove) || (warnBelow && x.value < warnBelow);
        return (
          <div key={i} className="bar-col">
            <span className="bar-val">{x.value >= 1000 ? `${(x.value / 1000).toFixed(1)}k` : x.value}</span>
            <div className="bar-track"><div className={`bar ${warn ? "warn" : ""}`} style={{ height: `${(x.value / max) * 100}%` }} /></div>
            <span className="muted small">{i === data.length - 1 ? "Today" : fmtDay(x.date)}</span>
          </div>
        );
      })}
    </div>
  );
}
