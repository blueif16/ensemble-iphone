// Photographs the app in simulators, filled with `Phone.sample`: every page of pages.mjs on every device, light and dark, and the main ones with the largest
// text. It takes OUT/sim, which build.sh has made:   node ios/dev/ci/pictures.mjs OUT
// OUT/result/pictures/DEVICE/PAGE-LOOK.jpg are the pictures, OUT/pictures.json says of each that isn't there why, and in OUT/result/app lies what the app
// itself said and the system's report when it ended. It ends with 1 when a picture is missing.
//
// The app is started once for all pages and goes to the address in a file (App/Sampled.swift), since on GitHub's Macs a start takes seconds. Whatever ends the
// app is said at the page where it happened, and the next page is tried with a new start.
import { execFile } from "node:child_process";
import { createHash } from "node:crypto";
import { copyFileSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { promisify } from "node:util";
import { DEVICES, LOOKS, PAGES } from "./pages.mjs";
import { MOST, sleep, took } from "./shared.mjs";

const out = process.argv[2], from = Date.now(), end = from + MOST * 60e3, run = promisify(execFile);
const app = join(out, "sim/Build/Products/Debug-iphonesimulator/Ensemble.app");
const raw = join(out, "raw");
const LATE = "there was no time left for it";

/** Nothing here outlasts the time there is */
async function tool(name, args, { most = 120, env } = {}) {
  const left = end - Date.now();
  if (left <= 0) throw new Error(LATE);
  try {
    return (await run(name, args, { timeout: Math.min(left, most * 1000), killSignal: "SIGKILL", maxBuffer: 64e6, env: { ...process.env, ...env } })).stdout;
  } catch (e) {
    if (Date.now() >= end) throw new Error(LATE);
    throw new Error(`${name} ${args.slice(0, 3).join(" ")} ${e.killed ? `took longer than ${most} seconds` : `failed: ${(e.stderr || e.message).trim().split("\n").slice(-3).join(" ")}`}`);
  }
}
const simctl = (...args) => tool("xcrun", ["simctl", ...args]);

// ---------- a simulator ----------

// What a new simulator does by itself in its first minutes (Siri, widgets, Photos, health …) has the three processors of GitHub's Mac at a load of several
// hundred. launchd reads here what not to start; `simctl boot --disabledJob` writes to a place where iOS 26 doesn't look. When it is ignored one day, the
// simulator is only slower. Which services an app can do without, and the place: github.com/MobAI-App/simslim (profiles.go, disabled_store.go).
const IDLE = `PosterBoard chronod liveactivitiesd navd linkd assistant_cdmd assistant_service siriactionsd siriinferenced siriknowledged sirittsd siri.context.service
  siri.acousticsignature corespeechd voiced voicebankingd speechmodeltrainingd intelligenceplatformd intelligencecontextd intelligenceflowd intelligencetasksd
  generativeexperiencesd knowledgeconstructiond naturallanguaged textunderstandingd modelcatalogd modelmanagerd mlhostd mlruntimed suggestd parsecd parsec-fbf
  proactiveeventtrackerd searchd searchtoold spotlightknowledged spotlightknowledged.updater corespotlightservice cloudd cloudphotod bird appstored
  appstorecomponentsd itunescloudd itunesstored storekitd email.maild exchangesyncd dataaccess.dataaccessd calaccessd remindd contacts.postersyncd peopled
  familycircled ScreenTimeAgent UsageTrackingAgent healthd healthappd healthcontentd healtheventsd healthrecordsd finhealthd homed homeeventsd fitcore
  fitcore.session fitnesscoachingd fitnessintelligenced activityawardsd activitysharingd photoanalysisd photosface mediaanalysisd mediaanalysisd.service
  medialibraryd assetsd assetsd.nebulad newsd weatherd Maps.mapssyncd Maps.mapspushd Maps.geocorrectiond maps.destinationd tipsd gamesaved ap.adprivacyd
  ap.promotedcontentd diagnosticextensionsd rtcreportingd geoanalyticsd triald followupd`.split(/\s+/);
function calm(udid) {
  const folder = `/private/var/tmp/com.apple.CoreSimulator.SimDevice.${udid}`;
  mkdirSync(folder, { recursive: true });
  const all = IDLE.map((x) => `<key>com.apple.${x}</key><true/>`).join("\n");
  writeFileSync(join(folder, "disabled.plist"), `<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n<plist version="1.0">\n<dict>\n${all}\n</dict>\n</plist>\n`);
}

/** The simulator, started and with the app in it */
async function ready({ name }) {
  const { devices } = JSON.parse(await simctl("list", "-j", "devices", "available"));
  const newest = Object.entries(devices).filter(([system]) => system.includes(".iOS-26-")).sort(([a], [b]) => b.localeCompare(a, "en", { numeric: true }));
  const its = newest.flatMap(([, all]) => all).find((d) => d.name === name);
  if (!its) throw new Error(`this Mac has no simulator called ${name} with iOS 26 (DEVICES in ios/dev/ci/pages.mjs)`);
  const { udid } = its;
  if (process.env.GITHUB_ACTIONS) calm(udid);
  const start = () => tool("xcrun", ["simctl", "bootstatus", udid, "-b"], { most: 420 });
  // Now and then one gets stuck while it starts
  await start().catch(async (e) => {
    if (e.message === LATE) throw e;
    await simctl("shutdown", udid).catch(() => {});
    await start();
  });
  await simctl("status_bar", udid, "override", "--time", "9:41", "--wifiBars", "3", "--cellularMode", "active", "--cellularBars", "4", "--batteryState", "discharging", "--batteryLevel", "100");
  // Or the first keyboard is covered by how to slide over it
  await simctl("spawn", udid, "defaults", "write", "com.apple.keyboard.preferences", "DidShowContinuousPathIntroduction", "-bool", "true");
  await simctl("install", udid, app);
  return udid;
}

// ---------- the pictures ----------

// All that there should be. Each gets its `file`, or `why` there is none
const all = DEVICES.flatMap(({ folder }) => LOOKS.flatMap((look) =>
  PAGES.filter((page) => look !== "largest-text" || page.main).map((page) => ({ device: folder, look, page: page.name, address: page.address }))));

async function photograph({ folder }, udid) {
  const bundle = (await tool("plutil", ["-extract", "CFBundleIdentifier", "raw", join(app, "Info.plist")])).trim();
  const file = join(out, `${folder}.at`), ended = new Map();
  let pid, said, inARow = 0;
  const lives = () => {
    try { return !!pid && process.kill(pid, 0); } catch { return false; }
  };
  // What the app said last: Swift says there why it ends
  const gone = () => new Error(["the app ended here", ...(existsSync(said) ? readFileSync(said, "utf8").trim().split("\n").slice(-3) : [])].filter(Boolean).join("\n"));

  async function start(look) {
    said = join(out, "result/app", `${folder}-${look}-${Date.now()}.txt`);
    // SIMCTL_CHILD_: for the app's own environment (`simctl help boot`)
    const text = await tool("xcrun", ["simctl", "launch", "--terminate-running-process", `--stderr=${said}`, udid, bundle], { env: { SIMCTL_CHILD_SAMPLE: file } });
    pid = +(/: (\d+)\s*$/.exec(text)?.[1] ?? 0);
    if (!pid) throw new Error(`the app didn't start: ${text.trim()}`);
  }

  async function take({ look, page, address }) {
    rmSync(`${file}.open`, { force: true });
    writeFileSync(file, address);
    if (!lives()) await start(look);
    for (const late = Date.now() + 60e3; !existsSync(`${file}.open`) || readFileSync(`${file}.open`, "utf8") !== address; await sleep(100)) {
      if (!lives()) throw gone();
      if (Date.now() > end) throw new Error(LATE);
      if (Date.now() > late) throw new Error("the app didn't open it within a minute");
    }
    // It has come once two pictures are the same. What never rests, as a turning ring, is taken as it is then
    await sleep(400);
    const picture = join(raw, folder, `${page}-${look}.png`);
    let last, now;
    for (let n = 0; n < 6 && !(last && last.equals(now)); n++) {
      if (n) await sleep(200);
      await simctl("io", udid, "screenshot", picture);
      [last, now] = [now, readFileSync(picture)];
    }
    if (lives()) return createHash("sha256").update(now).digest("hex");
    rmSync(picture);
    throw gone();
  }

  mkdirSync(join(raw, folder), { recursive: true });
  mkdirSync(join(out, "result/app"), { recursive: true });
  for (const look of LOOKS) {
    const seen = new Map();
    await simctl("ui", udid, "appearance", look === "dark" ? "dark" : "light");
    if (look === "largest-text") {
      await simctl("ui", udid, "content_size", "accessibility-extra-extra-extra-large");
      pid = 0; // started anew, as by somebody who always has it so
    }
    for (const its of all.filter((x) => x.device === folder && x.look === look)) {
      if (ended.has(its.page)) {
        its.why = `not tried again: ${ended.get(its.page)}`;
        continue;
      }
      try {
        const hash = await take(its);
        its.file = `pictures/${folder}/${its.page}-${look}.jpg`;
        if (seen.has(hash)) its.same = seen.get(hash); // then one of the two isn't what it says
        seen.set(hash, its.page);
        inARow = 0;
      } catch (e) {
        if (e.message === LATE) throw e;
        its.why = e.message;
        if (e.message.startsWith("the app")) {
          ended.set(its.page, e.message);
          pid = 0;
          if (++inARow === 3) throw new Error(`given up after three pages in a row: ${e.message}`);
        }
      }
      console.log(`${folder}, ${look}: ${its.page}${its.why ? `. ${its.why}` : ""}`);
    }
  }
}

// ---------- one device after the other, and while one is photographed the next one starts ----------

// The Mac's keys aren't the simulator's: so the keyboard comes up on the screen
if (process.env.GITHUB_ACTIONS) await tool("defaults", ["write", "com.apple.iphonesimulator", "ConnectHardwareKeyboard", "-bool", "false"]);
const prepare = (device) => device && ready(device).then((udid) => ({ udid }), (e) => ({ why: e.message }));
let next = prepare(DEVICES[0]);
for (const [i, device] of DEVICES.entries()) {
  let { udid, why } = await next;
  next = prepare(DEVICES[i + 1]);
  if (udid) why = await photograph(device, udid).catch((e) => e.message);
  const over = why?.startsWith("given up");
  for (const x of all) if (!x.file && (over || x.device === device.folder)) x.why ??= why;
  if (why) console.log(`${device.name}: ${why}`);
  if (over) break;
  if (udid) simctl("shutdown", udid).catch(() => {});
}

// ---------- what goes to the page ----------

// Smaller, and as JPEG. Not by `tool`: it has to be done also when the time is up
for (const { folder, width } of DEVICES) {
  const files = all.filter((x) => x.device === folder && x.file).map((x) => join(raw, folder, `${x.page}-${x.look}.png`));
  if (!files.length) continue;
  mkdirSync(join(out, "result/pictures", folder), { recursive: true });
  await run("sips", ["-s", "format", "jpeg", "-s", "formatOptions", "75", "--resampleWidth", `${width}`, ...files, "--out", join(out, "result/pictures", folder)], { maxBuffer: 64e6 });
}
// The system's own reports of an app that ended
const reports = join(homedir(), "Library/Logs/DiagnosticReports");
for (const f of existsSync(reports) ? readdirSync(reports) : []) {
  if (!f.startsWith("Ensemble-") || !f.endsWith(".ips") || statSync(join(reports, f)).mtimeMs < from) continue;
  copyFileSync(join(reports, f), join(out, "result/app", f));
}
writeFileSync(join(out, "pictures.json"), JSON.stringify(all));
took(out, "Pictures", from);
const there = all.filter((x) => x.file).length;
console.log(`${there} of ${all.length} pictures`);
process.exit(there === all.length ? 0 : 1);
