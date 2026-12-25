// The errors and warnings in what xcodebuild said (build.sh), each once, with its file and line: OUT/result/errors.txt for people, OUT/errors.json for the
// page (page.mjs).   node ios/dev/ci/errors.mjs OUT
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const repo = fileURLToPath(new URL("../../../", import.meta.url));
export const WHERE = { sim: "simulator", phone: "phone" };

/** `logs`: { sim, phone }, what xcodebuild said for each. `ended`: with which code. */
export function read(logs, ended) {
  const all = new Map();
  for (const [where, log] of Object.entries(logs)) {
    const lines = log.split("\n");
    let failed = false, target = "";
    const add = (kind, at, text) => {
      failed ||= kind === "error";
      const key = `${kind} ${at} ${text}`;
      if (!all.has(key)) all.set(key, { kind, at, text, in: [], targets: [] });
      const its = all.get(key);
      if (!its.in.includes(where)) its.in.push(where);
      if (target && !its.targets.includes(target)) its.targets.push(target);
    };
    lines.forEach((line, i) => {
      // Above what a step says stands the step: SwiftCompile normal arm64 … (in target 'EnsembleLive' from project 'Ensemble')
      target = / \(in target '(.+?)' from project '/.exec(line)?.[1] ?? target;
      // path:line:column: error: words    path: error: words    ld: error: words    error: words    but not the code it quotes: 12 | …
      const [, at = "", kind, text] = /^(?!\d+ \|)(?:(\S.*?): )?(?:fatal )?(error|warning): (.+)$/.exec(line) ?? [];
      if (kind) return add(kind, at.replace(repo, ""), text.replace(/ \(in target '.+?' from project '.+?'\)$/, ""));
      // The linker's: the names that are missing stand in the lines after it
      if (/^Undefined symbols for architecture/.test(line)) {
        for (const next of lines.slice(i + 1)) {
          if (!next.startsWith(" ")) break;
          const [, name] = /^  "(.+)", referenced from:/.exec(next) ?? [];
          if (name) add("error", "linker", `nothing has ${name}`);
        }
      }
    });
    // Never a failure without its reason
    if (ended[where] !== 0 && !failed) add("error", "xcodebuild", `it ended with ${ended[where]} and names no error. Its last lines:\n${lines.filter((l) => l.trim()).slice(-15).join("\n")}`);
  }
  // By file, and there by line
  const sorted = [...all.values()].sort((a, b) => a.at.localeCompare(b.at, "en", { numeric: true }));
  return { errors: sorted.filter((x) => x.kind === "error"), warnings: sorted.filter((x) => x.kind === "warning") };
}

export const count = (n, what) => `${n || "no"} ${what}${n === 1 ? "" : "s"}`;
/** An extension takes in files of the app too, where an error may be the extension's alone: it lacks what the app has beside them */
export const only = (x) => {
  const said = [!x.targets.includes("Ensemble") && x.targets.join(", "), x.in.length === 1 && `only for the ${WHERE[x.in[0]]}`].filter(Boolean);
  return said.length ? ` (${said.join(", ")})` : "";
};

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const out = process.argv[2], text = (name) => readFileSync(join(out, name), "utf8");
  const found = read({ sim: text("result/xcode/sim.txt"), phone: text("result/xcode/phone.txt") }, { sim: +text("sim.ended"), phone: +text("phone.ended") });
  const list = (all) => all.map((x) => `${x.at || "Xcode"}  ${x.text}${only(x)}`).join("\n");
  const said = [
    `${count(found.errors.length, "error")}, ${count(found.warnings.length, "warning")}, with ${text("xcode").trim()}: Debug for the simulator and Release for a phone.`,
    found.errors.length && `ERRORS\n${list(found.errors)}`,
    // Only then does the compiler look for them
    found.errors.length && "Data races show only once nothing else is wrong.",
    found.warnings.length && `WARNINGS\n${list(found.warnings)}`,
  ].filter(Boolean).join("\n\n");
  writeFileSync(join(out, "errors.json"), JSON.stringify(found));
  writeFileSync(join(out, "result/errors.txt"), `${said}\n`);
  console.log(said);
}
