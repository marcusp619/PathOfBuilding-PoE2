// Bundles the UI into app/ui/dist with esbuild.  node app/ui/build.mjs [--watch]
import { build, context } from "esbuild";
import { copyFile, mkdir } from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const dist = path.join(here, "dist");
await mkdir(dist, { recursive: true });
await copyFile(path.join(here, "index.html"), path.join(dist, "index.html"));
await copyFile(path.join(here, "styles.css"), path.join(dist, "styles.css"));

const options = {
	entryPoints: [path.join(here, "src", "main.tsx")],
	outfile: path.join(dist, "app.js"),
	bundle: true,
	minify: !process.argv.includes("--watch"),
	sourcemap: true,
	target: "es2020",
	jsx: "transform",
	define: { "process.env.NODE_ENV": '"production"' },
	// lets the build find globally installed packages when node_modules is absent
	nodePaths: (process.env.NODE_PATH || "").split(path.delimiter).filter(Boolean),
	logLevel: "info",
};

if (process.argv.includes("--watch")) {
	const ctx = await context(options);
	await ctx.watch();
} else {
	await build(options);
}
