// What the parts of a build have in common (pictures.mjs, page.mjs)
import { appendFileSync } from "node:fs";
import { join } from "node:path";

/** How many minutes the pictures may take. Those that aren't there by then say so on the page */
export const MOST = 45;
/** And the ways through the app */
export const WALKS = 50;

export const sleep = (ms) => new Promise((yes) => setTimeout(yes, ms));

/** For the page: how long a part took */
export const took = (out, part, from) => appendFileSync(join(out, "times"), `${part} ${Math.round((Date.now() - from) / 1000)}\n`);
