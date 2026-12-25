// A run is done in parts, each on a Mac of its own and all at the same time (.github/workflows/iphone.yml). Each compiles the app for itself, so none waits
// for another. This takes what each has found to the one page of all.
//   node ios/dev/ci/parts.mjs says OUT PART      on a part's Mac: what lies in OUT, for the last job, as the output PART (GITHUB_OUTPUT)
//   node ios/dev/ci/parts.mjs joins OUT          in the last job: PARTS, the outputs of all parts, become in OUT what page.mjs reads. It ends with 1 when a part is missing
// The pictures don't go this way but in the parts' folders, which GitHub puts together.
import { appendFileSync, existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { gunzipSync, gzipSync } from "node:zlib";
import { WAYS } from "./ways.mjs";

const WALKS = [...new Set(WAYS.map((w) => w.part))];
/** What a run is done in, by what it was asked for. The workflow has the same lists. `asked`: only the ways that were named */
export const partsOf = (part, ways) => (ways ? ["asked"] : [...(part === "walk" ? [] : ["pictures"]), ...(part === "pictures" ? [] : WALKS)]);

const FILES = ["errors.json", "walk.json", "pictures.json", "times", "xcode"];

function says(out, part) {
  const its = Object.fromEntries(FILES.filter((f) => existsSync(join(out, f))).map((f) => [f, readFileSync(join(out, f), "utf8")]));
  appendFileSync(process.env.GITHUB_OUTPUT, `${part}=${gzipSync(JSON.stringify(its)).toString("base64")}\n`);
}

function joins(out) {
  const { PARTS, PART = "all", WAYS: named = "" } = process.env, said = JSON.parse(PARTS), parts = partsOf(PART, named);
  const all = parts.filter((p) => said[p]).map((part) => ({ part, ...JSON.parse(gunzipSync(Buffer.from(said[part], "base64"))) })), missing = parts.filter((p) => !said[p]);
  const have = (file) => all.filter((x) => x[file]).map((x) => JSON.parse(x[file]));
  mkdirSync(join(out, "result"), { recursive: true });
  const put = (file, its) => its && writeFileSync(join(out, file), typeof its === "string" ? its : JSON.stringify(its));

  // All compile the same
  const errors = have("errors.json");
  put("errors.json", errors.find((x) => x.errors.length) ?? errors[0]);
  put("xcode", all.find((x) => x.xcode)?.xcode);
  put("pictures.json", have("pictures.json")[0]);
  put("times", all.flatMap((x) => (x.times ?? "").split("\n").filter(Boolean).map((l) => `${x.part}: ${l}\n`)).join(""));
  const walks = have("walk.json"), gone = new Map(walks.flatMap((x) => x.all).map((w) => [w.name, w]));
  const asked = WAYS.filter((w) => (named ? named.split(/\s+/).includes(w.name) : parts.includes(w.part)));
  if (walks.length) put("walk.json", { all: asked.map((w) => gone.get(w.name) ?? { ...w, lines: [], why: "the part of the run that goes it didn't come to its end" }), ended: walks.flatMap((x) => x.ended) });
  if (missing.length) console.log(`Of these parts nothing came: ${missing.join(", ")}`);
  return missing.length ? 1 : 0;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const [does, out, part] = process.argv.slice(2);
  process.exit(does === "says" ? says(out, part) : joins(out));
}
