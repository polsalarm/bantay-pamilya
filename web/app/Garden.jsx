"use client";

import { useEffect, useRef, useState } from "react";
import { ALBUM } from "../lib/tasks.js";

const ICON = { smile: "🙂", water: "💧", pulse: "🩺", foot: "🦶", stretch: "🙆", leaf: "🥬", rest: "☕", phone: "📞", walk: "🚶", chat: "💬" };
const FRUIT = [[150, 92], [118, 112], [184, 108], [138, 62], [172, 74], [104, 84], [196, 82], [152, 122], [126, 88], [166, 100], [150, 40], [186, 58]];
const SCALE = [0, 0.4, 0.62, 0.82, 1];

/** The family's mango tree. One mango for each task finished today. */
export function Tree({ g }) {
  const s = SCALE[g.stage];
  return (
    <svg viewBox="0 0 300 220" className="tree" role="img" aria-label={`Punong Mangga: ${g.name}, ${g.today} mangga ngayong araw`}>
      <defs>
        <radialGradient id="leafy" cx="40%" cy="30%"><stop offset="0" stopColor="#5fc59a" /><stop offset="1" stopColor="#17785a" /></radialGradient>
        <linearGradient id="bark" x1="0" x2="1"><stop offset="0" stopColor="#8a5a3a" /><stop offset="1" stopColor="#5f3b25" /></linearGradient>
      </defs>
      <ellipse cx="150" cy="200" rx="96" ry="13" fill="#c5d6e8" />
      <ellipse cx="150" cy="197" rx="44" ry="9" fill="#8a6a50" />
      {g.stage === 0 && <ellipse cx="150" cy="190" rx="13" ry="9" fill="#e8a832" />}
      <g style={{ transform: `translate(150px,198px) scale(${s}) translate(-150px,-198px)`, transition: "transform .8s cubic-bezier(.3,1.5,.5,1)" }}>
        <path d="M141 198 C144 160 143 140 138 112 L150 128 L164 108 C158 140 157 160 160 198 Z" fill="url(#bark)" />
        {[[112, 96, 38], [188, 94, 38], [150, 104, 42], [128, 62, 36], [174, 62, 36], [150, 40, 32]].map(([x, y, r]) => <circle key={`${x}${y}`} cx={x} cy={y} r={r} fill="url(#leafy)" />)}
        {FRUIT.slice(0, g.today).map(([x, y]) => <image key={`${x}${y}`} href="/stickers/mabuti.png" x={x - 15} y={y - 15} width="30" height="30" className="fruit" />)}
      </g>
    </svg>
  );
}

function TreeScene({ g, family, quiet }) {
  const canvas = useRef(null);
  const garden = useRef(null);
  const [ready, setReady] = useState(false);
  const [flower, setFlower] = useState("");
  const current = useRef(null);
  useEffect(() => {
    current.current = [g, family, quiet];
    garden.current?.update(g, family, quiet || matchMedia("(prefers-reduced-motion: reduce)").matches);
  }, [g, family, quiet]);

  useEffect(() => {
    const node = canvas.current;
    let hide;
    const show = (e) => {
      clearTimeout(hide);
      setFlower(e.detail);
      hide = setTimeout(() => setFlower(""), 2600);
    };
    node.addEventListener("flower", show);
    const motion = matchMedia("(prefers-reduced-motion: reduce)");
    let onScreen = false, requested = false, closed = false;
    const sync = () => {
      const visible = onScreen && !document.hidden;
      if (visible && !requested) {
        requested = true;
        import("./mangoScene").then(({createGarden}) => {
          if (closed) return;
          garden.current = createGarden(node);
          if (garden.current) { sync(); setReady(true); }
        }).catch(() => setReady(false));
      }
      garden.current?.show(visible);
      if (garden.current) {
        const [data, name, silent] = current.current;
        garden.current.update(data, name, silent || motion.matches);
      }
    };
    const observer = new IntersectionObserver(([entry]) => { onScreen = entry.isIntersecting; sync(); });
    observer.observe(node);
    const lost = () => { garden.current?.show(false); setReady(false); };
    const restored = () => { if (garden.current) { sync(); setReady(true); } };
    node.addEventListener("webglcontextlost", lost);
    node.addEventListener("webglcontextrestored", restored);
    motion.addEventListener("change", sync);
    document.addEventListener("visibilitychange", sync);
    return () => {
      closed = true;
      clearTimeout(hide);
      node.removeEventListener("flower", show);
      observer.disconnect();
      node.removeEventListener("webglcontextlost", lost);
      node.removeEventListener("webglcontextrestored", restored);
      document.removeEventListener("visibilitychange", sync);
      motion.removeEventListener("change", sync);
      garden.current?.dispose();
      garden.current = null;
    };
  }, []);
  return (
    <div className="garden-tree" data-season={g.season?.id} role="img"
      aria-label={[`Punong Mangga: ${g.name}, ${g.today} mangga ngayong araw`, g.season?.name,
        ...((g.decor ?? []).map(d => d.id === "karatula" ? d.name + " " + family : d.name)),
        ...((g.flowers ?? []).map(f => `Bulaklak ni ${f.member == null ? "Kapamilya" : f.short}, ${f.day}`))].filter(Boolean).join(". ")}>
      {!ready && <Tree g={g} />}
      <canvas ref={canvas} aria-hidden="true" style={{ visibility: ready ? "visible" : "hidden" }} />
      {flower && <span className="garden-season flower-label">{flower}</span>}
      {g.season && <span className="garden-season">{g.season.name.split(",")[0]}</span>}
      {ready && !quiet && <span aria-hidden="true" className="turn-tree">↔</span>}
    </div>
  );
}

export function GardenCard({ fam, me, actions, quiet }) {
  const g = fam.garden;
  const left = g.next ? g.next.at - g.total : 0;
  return (
    <section className="card garden">
      <h3>Punong Mangga ng {fam.family.name}</h3>
      <TreeScene g={g} family={fam.family.name} quiet={quiet} />
      <div className="grow">
        <div className="garden-stage">{g.name}<span>{g.today} mangga ngayon</span></div>
        <div className="meter" aria-label={g.name} role="progressbar" aria-valuenow={Math.max(g.from,g.total)} aria-valuemin={g.from} aria-valuemax={g.next?.at ?? Math.max(g.total,g.from)}><i style={{ width: `${g.next ? (Math.max(0, g.total - g.from) / (g.next.at - g.from)) * 100 : 100}%` }} /></div>
        <p className="muted small">{g.next ? `${left} gawain na lang, ${g.next.name} na!` : "Hitik sa bunga! Salamat sa buong pamilya."} Hindi ito nalalanta.</p>
        <div className="garden-history small"><b>{g.total} gawain</b> mula nang itanim{g.week != null && <> · <b>{g.week}</b> ngayong linggo</>}</div>
        {g.nextDecor && <div className="garden-next small">{g.nextDecor.at - g.total} na lang, may {g.nextDecor.name} na!</div>}
        <ul className="garden-who">
          {fam.members.map((m) => {
            const cheered = m.events.some((e) => e.type === "cheer" && e.byId === me.id && new Date(e.date).toDateString() === new Date().toDateString());
            return (
              <li key={m.id}>
                <span className="mini-av">{m.avatar}</span><b className="grow">{m.isSelf ? "Ikaw" : m.short}</b>
                {!m.routine ? <span className="muted small">🔒 Private</span> : m.routine.resting ? <span className="muted small">Nagpapahinga</span> : <span className="small">{m.routine.done}/{m.routine.total}</span>}
                {!m.isSelf && m.routine?.done > 0 && !m.routine.resting && <button disabled={cheered} onClick={() => actions.cheer(m)} aria-label={`Palakpakan si ${m.short}`}>👏{cheered ? " ✓" : ""}</button>}
              </li>
            );
          })}
        </ul>
      </div>
    </section>
  );
}

export function RoutineCard({ me, actions }) {
  const r = me.routine;
  const [open, setOpen] = useState(null);
  const cheers = me.events.filter((e) => e.type === "cheer" && new Date(e.date).toDateString() === new Date().toDateString()).map((e) => e.by);
  if (r.resting) return <section className="card routine rest"><img src="/stickers/pahinga.png" alt="" width="84" height="84" /><div><h3>Pahinga muna ngayon</h3><p className="muted">Walang gawain ngayong araw. Hindi mawawala ang puno at ang mga sticker mo.</p></div></section>;
  return (
    <section className="card routine">
      <div className="card-head"><h3>Mga gawain mo ngayon</h3><b className="small">{r.done}/{r.total}</b></div>
      {cheers.length > 0 && <p className="cheer">👏 Pumalakpak sa&apos;yo: {[...new Set(cheers)].join(", ")}</p>}
      <ul className="tasks">
        {r.list.map((t) => (
          <li key={t.id} className={t.done ? "done" : ""}>
            <button className="task" disabled={t.auto} aria-pressed={t.done} onClick={() => actions.task(t.id, t.done ? -1 : 1)}>
              <span className="task-ic">{ICON[t.icon]}</span>
              <span className="grow"><b>{t.title}</b>{t.auto && !t.done ? <span className="muted small">Sagutin ang “Kumusta ka?” sa ibaba.</span> : t.note && !t.done && <span className="muted small">{t.note}</span>}
                {t.goal > 1 && <span className="drops" aria-label={`${t.count} sa ${t.goal}`}>{Array.from({ length: t.goal }, (_, i) => <i key={i} className={i < t.count ? "on" : ""} />)}</span>}
              </span>
              <span className="check">{t.done ? "✓" : ""}</span>
            </button>
            {!t.auto && <button className="ghost more" aria-label={`Iba pa: ${t.title}`} onClick={() => setOpen(open === t.id ? null : t.id)}>⋯</button>}
            {open === t.id && <button className="swap" onClick={() => { setOpen(null); actions.taskOff(t.id, true); }}>Hindi para sa akin</button>}
          </li>
        ))}
      </ul>
      {!r.list.find((t) => t.auto)?.done && <div className="moods">{["😊 Mabuti", "😐 Okay lang", "😣 Hindi maganda"].map((x) => <button key={x} onClick={() => actions.mood(x)}>{x}</button>)}</div>}
      <div className="album">
        <b className="small">Sticker album · {r.stickers.length} sa {ALBUM.length}</b>
        <div>{ALBUM.map((s) => <img key={s} src={`/stickers/${s}.png`} alt={r.stickers.includes(s) ? s.replaceAll("-", " ") : "Hindi pa nakukuha"} width="44" height="44" className={r.stickers.includes(s) ? "" : "not-yet"} />)}</div>
      </div>
      <p className="muted small">Tapusin lahat para sa bagong sticker. Walang puntos ang gamot: inumin lang ito ayon sa reseta.{r.someOff && <> <button className="link" onClick={() => actions.taskOff(null, false)}>Ibalik ang mga inalis</button></>}</p>
    </section>
  );
}

/** A new sticker, shown once. */
export function Prize({ sticker, level, news, onClose }) {
  return (
    <div className="prize" role="dialog" aria-modal="true" aria-label="Bagong sticker" onClick={onClose}>
      <div onClick={(e) => e.stopPropagation()}>
        <div className="medallion"><img src={`/stickers/${sticker}.png`} alt={sticker.replaceAll("-", " ")} width="164" height="164" /></div>
        <h2>Tapos lahat! Bagong sticker!</h2>
        <p>{level ? `Lumaki rin ang puno: ${level} na siya!` : "Nadiligan mo ang puno ng pamilya."}</p>
        {news && <p role="status">{news}</p>}
        <button className="primary" autoFocus onClick={onClose}>Ayos!</button>
      </div>
    </div>
  );
}
