// Copies what the calculation engine needs into app/src-tauri/pob for bundling:
// PoB's Lua source and data, without images, exports or build files (447 MB -> ~100 MB).
//   node app/scripts/stage-engine.mjs
import { cp, rm, mkdir, readdir, stat } from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const repo = path.resolve(here, "..", "..");
const out = path.join(repo, "app", "src-tauri", "pob");

const skipDirs = new Set(["Export", "Builds", "Settings"]);
const skipExt = new Set([".png", ".jpg", ".jpeg", ".webp", ".dds", ".zst", ".ico", ".ttf"]);

function keep(source) {
	const rel = path.relative(path.join(repo, "src"), source);
	const top = rel.split(path.sep)[0];
	if (skipDirs.has(top)) return false;
	return !skipExt.has(path.extname(source).toLowerCase());
}

await rm(out, { recursive: true, force: true });
await mkdir(out, { recursive: true });
await cp(path.join(repo, "src"), path.join(out, "src"), { recursive: true, filter: keep });
await cp(path.join(repo, "runtime", "lua"), path.join(out, "runtime", "lua"), { recursive: true });
await cp(path.join(repo, "app", "engine"), path.join(out, "app", "engine"), { recursive: true });

async function size(dir) {
	let total = 0;
	for (const entry of await readdir(dir, { withFileTypes: true })) {
		const full = path.join(dir, entry.name);
		total += entry.isDirectory() ? await size(full) : (await stat(full)).size;
	}
	return total;
}
console.log(`staged engine: ${(await size(out) / 1e6).toFixed(0)} MB in ${out}`);
