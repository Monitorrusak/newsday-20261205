// newsday-20261205: writes the committed one-image summary of
// Saturday 5 December 2026's world news to the output folder.
// Node 22, standard library only, no network.
import { copyFileSync, mkdirSync, readFileSync, statSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const outDir = process.env.MAKEFUN_OUTPUT_DIR || "/output";

const src = join(here, "entry.png");
const PNG_SIGNATURE = "89504e470d0a1a0a";

// Refuse to ship anything that is not the committed PNG within the contest limits.
const head = readFileSync(src).subarray(0, 24);
if (head.subarray(0, 8).toString("hex") !== PNG_SIGNATURE) throw new Error("entry.png is not a PNG");
if (head.readUInt32BE(16) > 1024 || head.readUInt32BE(20) > 1024) throw new Error("entry.png is larger than 1024x1024");
if (statSync(src).size > 1048576) throw new Error("entry.png is over 1 MiB");

mkdirSync(outDir, { recursive: true });
copyFileSync(src, join(outDir, "entry.png"));
