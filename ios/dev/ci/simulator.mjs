// The simulators of a build, and the tools that work on them (pictures.mjs, walk.mjs)
import { execFile } from "node:child_process";
import { copyFileSync, existsSync, mkdirSync, readdirSync, statSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { promisify } from "node:util";

export const LATE = "there was no time left for it", run = promisify(execFile);
export const appIn = (out) => join(out, "sim/Build/Products/Debug-iphonesimulator/Ensemble.app");
export const bundleOf = async (app) => (await run("plutil", ["-extract", "CFBundleIdentifier", "raw", join(app, "Info.plist")])).stdout.trim();

/** `tool` and `simctl`, of which nothing outlasts `end` */
export function tools(end) {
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
  return { tool, simctl: (...args) => tool("xcrun", ["simctl", ...args]) };
}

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
function calm(udid, needs) {
  const folder = `/private/var/tmp/com.apple.CoreSimulator.SimDevice.${udid}`;
  mkdirSync(folder, { recursive: true });
  const all = IDLE.filter((x) => !needs.includes(x)).map((x) => `<key>com.apple.${x}</key><true/>`).join("\n");
  writeFileSync(join(folder, "disabled.plist"), `<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n<plist version="1.0">\n<dict>\n${all}\n</dict>\n</plist>\n`);
}

/** The simulator, started and with the app in it. `type`: what it is made of where the Mac hasn't one. `needs`: which of the services above it has to have */
export async function ready({ name, type, needs = [] }, { tool, simctl }, app) {
  const { devices } = JSON.parse(await simctl("list", "-j", "devices", "available"));
  const newest = Object.entries(devices).filter(([system]) => system.includes(".iOS-26-")).sort(([a], [b]) => b.localeCompare(a, "en", { numeric: true }));
  let udid = newest.flatMap(([, all]) => all).find((d) => d.name === name)?.udid;
  if (!udid && type && newest.length) udid = (await simctl("create", name, `com.apple.CoreSimulator.SimDeviceType.${type}`, newest[0][0])).trim();
  if (!udid) throw new Error(`this Mac has no simulator called ${name} with iOS 26 (DEVICES in ios/dev/ci/pages.mjs)`);
  if (process.env.GITHUB_ACTIONS) calm(udid, needs);
  const prepare = async () => {
    await tool("xcrun", ["simctl", "bootstatus", udid, "-b"], { most: 420 });
    await simctl("status_bar", udid, "override", "--time", "9:41", "--wifiBars", "3", "--cellularMode", "active", "--cellularBars", "4", "--batteryState", "discharging", "--batteryLevel", "100");
    // Or the first keyboard is covered by how to slide over it
    await simctl("spawn", udid, "defaults", "write", "com.apple.keyboard.preferences", "DidShowContinuousPathIntroduction", "-bool", "true");
    await simctl("install", udid, app);
  };
  // Now and then one gets stuck while it starts, or all of `simctl` with it: what stands behind that comes anew with the next call
  await prepare().catch(async (e) => {
    if (e.message === LATE) throw e;
    console.log(`${name}: ${e.message}. Once more`);
    const isStuck = await simctl("shutdown", udid).then(() => false, (e) => e.message.includes("took longer"));
    if (isStuck && process.env.GITHUB_ACTIONS) await tool("killall", ["-9", "com.apple.CoreSimulator.CoreSimulatorService"]).catch(() => {});
    await prepare();
  });
  return udid;
}

/** The Mac's keys aren't the simulator's: so the keyboard comes up on the screen */
export const ownKeyboard = async ({ tool }) => { if (process.env.GITHUB_ACTIONS) await tool("defaults", ["write", "com.apple.iphonesimulator", "ConnectHardwareKeyboard", "-bool", "false"]); };

/** The system's own reports of an app that ended since `from`, copied to `to` */
export function reports(from, to) {
  const at = join(homedir(), "Library/Logs/DiagnosticReports");
  const all = (existsSync(at) ? readdirSync(at) : []).filter((f) => f.startsWith("Ensemble") && f.endsWith(".ips") && statSync(join(at, f)).mtimeMs >= from);
  if (all.length) mkdirSync(to, { recursive: true });
  for (const f of all) copyFileSync(join(at, f), join(to, f));
  return all;
}
