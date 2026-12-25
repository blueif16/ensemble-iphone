// What the ways through the app found, for the page (page.mjs): each way with what was pressed and what was seen then, each state with its picture or the
// reason why there is none, and what is read out on the main pages.
import { STATES } from "./ways.mjs";

const code = (s) => `${s}`.replace(/[&<>"]/g, (c) => `&#${c.charCodeAt(0)};`);
const jpg = (png) => `walk/${encodeURIComponent(png.replace(/png$/, "jpg"))}`;
const image = (png, alt) => `<a href="${jpg(png)}"><img src="${jpg(png)}" alt="${code(alt)}" loading="lazy"></a>`;

/** Why a way doesn't work, or nothing */
export function why({ why, lines }) {
  if (!lines.length) return why ?? "it was never begun";
  const bad = lines.filter((l) => l.ok === false && !l.ios);
  if (bad.length) return `${bad[0].did}: ${bad[0].why.split("\n")[0]}${bad.length > 1 ? `, and ${bad.length - 1} more` : ""}`;
  return lines.at(-1).ends ? null : `it was ended after “${lines.findLast((l) => l.did)?.did ?? "its beginning"}”`;
}

export function walked({ all, ended }) {
  const works = all.filter((w) => !why(w)).length, short = `${works} of ${all.length} ways work`;

  const step = (l, i) => {
    if (l.cannot) return "";
    if (l.order) return `<figure>${image(l.picture, l.order)}<figcaption>${code(l.order)}</figcaption></figure>`;
    const note = l.ok ? "" : `<b${l.ios ? ' class="quiet"' : ""}>${l.ios ? "Didn't get there: " : ""}${code(l.why)}</b>${l.tree ? `<a href="walk/${encodeURIComponent(l.tree)}">all that was there</a>` : ""}`;
    return (l.pictures ?? [l.picture]).map((p, k) => `<figure>${image(p, l.did)}${k ? "" : `<figcaption><i>${i + 1}. ${code(l.did)}</i>${code(l.sees)}${note}</figcaption>`}</figure>`).join("");
  };
  const ways = all.map((w) => {
    const bad = why(w);
    return `<h3 id="${w.name}"><span class="${bad ? "bad" : "good"}">${bad ? "Doesn't work" : "Works"}</span> ${code(w.words)} <code>${w.name}</code></h3>
${bad ? `<p class="bad">${code(bad)}</p>` : ""}<div class="row">${w.lines.filter((l) => l.did || l.order).map(step).join("")}</div>`;
  });

  // Of each state: its pictures, and why there is none
  const seen = {}, cant = {};
  for (const w of all) for (const l of w.lines) {
    if (l.cannot) cant[l.state] = l.cannot;
    else if (l.state) (seen[l.state] ??= []).push({ ...l, way: w.name });
  }
  const state = ([key, name]) => {
    const its = (seen[key] ?? []).filter((l) => l.ok || !l.ios);
    if (its.length) {
      return its.flatMap((l) => (l.pictures ?? [l.picture]).map((p, i) => `<figure>${image(p, name)}<figcaption><i>${code(name)}</i>${i ? "" : `${code(l.sees)}${l.ok ? "" : `<b>${code(l.why.split("\n")[0])}</b>`}<a href="#${l.way}">${l.way}</a>`}</figcaption></figure>`)).join("");
    }
    return `<figure><p class="missing">${code(cant[key] ?? "The way that leads there didn't come so far.")}</p><figcaption><i>${code(name)}</i></figcaption></figure>`;
  };
  const total = Object.values(STATES).flatMap(Object.keys), there = total.filter((k) => seen[k]?.some((l) => l.ok));
  const orders = all.flatMap((w) => w.lines.filter((l) => l.order));

  const html = `<h2 id="ways">Ways through the app</h2>
<p class="quiet">A program uses the app as a person does (ios/Walk/). Under each picture: what was pressed, and what a person expects then, which it looked for.</p>
<ul class="list">${all.map((w) => { const bad = why(w); return `<li><a href="#${w.name}">${code(w.words)}</a>: ${bad ? `<span class="bad">doesn't work.</span> ${code(bad)}` : "works"}</li>`; }).join("")}</ul>
${ended.length ? `<p class="bad">The app ended ${ended.length} times. The system's reports: ${ended.map((f) => `<a href="app/${encodeURIComponent(f)}">${code(f)}</a>`).join(", ")}</p>` : ""}
${ways.join("\n")}

<h2 id="states">States</h2>
<p class="quiet">${there.length} of ${total.length} are as they should be. In red: what was expected and isn't there.</p>
${Object.entries(STATES).map(([group, its]) => `<h3>${group}</h3>\n<div class="row">${Object.entries(its).map(state).join("")}</div>`).join("\n")}

<h2 id="order">The order in which it is read out</h2>
<p class="quiet">As iOS hands it to a test, with a few things that VoiceOver leaves out. VoiceOver itself isn't in a simulator: whether it goes the same way has to be heard on a phone.</p>
<div class="row">${orders.map((l) => `<div class="order"><b>${code(l.order)}</b><ol>${l.items.map((x) => `<li>${code(x)}</li>`).join("")}</ol></div>`).join("")}</div>`;

  const summary = `| | |\n|---|---|\n${all.map((w) => { const bad = why(w); return `| ${bad ? "doesn't" : "works"} | ${w.words}${bad ? `. ${bad.replaceAll("|", "\\|")}` : ""} |`; }).join("\n")}`;
  return { html, short: `${short}, ${there.length} of ${total.length} states`, summary };
}
