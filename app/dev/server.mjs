// Development bridge: serves the UI in a normal browser and stands in for the Tauri shell.
// It runs the same engine (headless PoB under LuaJIT) and offers the same three services
// the Rust shell does: engine calls, build-code encode/decode, and outbound HTTP.
//
//   node app/dev/server.mjs            (then open http://localhost:5174)
//   LUAJIT=/path/to/luajit  LUA_CPATH="/path/to/?.so;;"  to point at your Lua install
import http from "node:http";
import { spawn } from "node:child_process";
import { readFile } from "node:fs/promises";
import { existsSync } from "node:fs";
import path from "node:path";
import zlib from "node:zlib";
import { fileURLToPath } from "node:url";
import readline from "node:readline";

const here = path.dirname(fileURLToPath(import.meta.url));
const repo = path.resolve(here, "..", "..");
const srcDir = path.join(repo, "src");
const distDir = path.join(repo, "app", "ui", "dist");
const port = Number(process.env.PORT || 5174);
const luajit = process.env.LUAJIT || "luajit";

class Engine {
	constructor() {
		this.nextId = 1;
		this.pending = new Map();
		this.start();
	}
	start() {
		this.ready = new Promise((resolve) => (this.markReady = resolve));
		this.proc = spawn(luajit, [path.join(repo, "app", "engine", "engine.lua")], {
			cwd: srcDir,
			env: {
				...process.env,
				LUA_PATH: "../runtime/lua/?.lua;../runtime/lua/?/init.lua;./?.lua;;",
			},
			stdio: ["pipe", "pipe", "pipe"],
		});
		readline.createInterface({ input: this.proc.stdout }).on("line", (line) => {
			let message;
			try {
				message = JSON.parse(line);
			} catch {
				return;
			}
			if (message.event === "ready") {
				this.markReady();
				return;
			}
			const waiter = this.pending.get(message.id);
			if (waiter) {
				this.pending.delete(message.id);
				message.error ? waiter.reject(new Error(message.error)) : waiter.resolve(message.result);
			}
		});
		this.proc.stderr.on("data", (chunk) => {
			if (process.env.ENGINE_LOG) process.stderr.write(chunk);
		});
		this.proc.on("exit", (code) => {
			console.error(`engine exited (${code}), restarting`);
			for (const waiter of this.pending.values()) waiter.reject(new Error("The engine restarted. Please try again."));
			this.pending.clear();
			setTimeout(() => this.start(), 500);
		});
	}
	async call(method, params) {
		await this.ready;
		const id = this.nextId++;
		return new Promise((resolve, reject) => {
			this.pending.set(id, { resolve, reject });
			this.proc.stdin.write(JSON.stringify({ id, method, params: params ?? {} }) + "\n");
		});
	}
}

// Build codes: XML -> zlib deflate -> base64url
export function decodeBuildCode(code) {
	const clean = code.trim().replace(/-/g, "+").replace(/_/g, "/");
	return zlib.inflateSync(Buffer.from(clean, "base64")).toString("utf8");
}
export function encodeBuildCode(xml) {
	return zlib.deflateSync(Buffer.from(xml, "utf8")).toString("base64").replace(/\+/g, "-").replace(/\//g, "_");
}
// Trade-site links carry the query gzipped and base64url encoded
export function gzipBase64Url(text) {
	return zlib.gzipSync(Buffer.from(text, "utf8")).toString("base64").replace(/\+/g, "-").replace(/\//g, "_");
}

const allowedHosts = new Set(["www.pathofexile.com", "pathofexile.com", "pobb.in"]);

// TRADE_FIXTURES=1 answers trade-site calls from app/test/fixtures, for offline testing.
// Like the real site without a sign-in, it refuses weighted searches as "too complex".
async function fixtureTrade(target, body) {
	const fixtures = path.join(repo, "app", "test", "fixtures");
	if (target.pathname.endsWith("/data/leagues")) {
		return { status: 200, body: JSON.stringify({ result: [{ id: "Standard", realm: "poe2" }, { id: "Conquerors of Wraeclast", realm: "poe2" }, { id: "Hardcore", realm: "poe2" }] }) };
	}
	if (target.pathname.includes("/search/")) {
		const query = JSON.parse(body).query;
		if (query.stats.some((g) => g.type === "weight")) {
			return { status: 400, body: JSON.stringify({ error: { code: 2, message: "Query is too complex. Please reduce the amount of filters used.\nLogging in will increase this limit." } }) };
		}
		// Strict searches find nothing, so the app has to fall back to looser ones
		if (query.stats.some((g) => g.type === "count" && g.value.min >= 2)) {
			return { status: 200, body: JSON.stringify({ id: "fixture-strict", total: 0, result: [] }) };
		}
		const live = JSON.parse(await readFile(path.join(fixtures, "trade-fetch-live.json"), "utf8"));
		const tier = query.stats.some((g) => g.type === "count") ? "loose" : "must";
		return { status: 200, body: JSON.stringify({ id: `fixture-${tier}`, total: live.result.length, result: live.result.map((r) => r.id) }) };
	}
	if (target.pathname.includes("/fetch/")) {
		return { status: 200, body: await readFile(path.join(fixtures, "trade-fetch-live.json"), "utf8") };
	}
	return { status: 404, body: "" };
}

async function outbound({ method = "GET", url, body, headers = {} }) {
	const target = new URL(url);
	if (process.env.TRADE_FIXTURES && target.hostname.endsWith("pathofexile.com")) return fixtureTrade(target, body);
	if (target.protocol !== "https:" || !allowedHosts.has(target.hostname)) {
		throw new Error(`Not allowed to contact ${target.hostname}`);
	}
	const response = await fetch(target, {
		method,
		body,
		headers: { "User-Agent": "PoB2-Simple/0.1 (github.com/marcusp619/PathOfBuilding-PoE2)", ...headers },
	});
	return { status: response.status, body: await response.text() };
}

const engine = new Engine();

const routes = {
	"/api/engine": ({ method, params }) => engine.call(method, params),
	"/api/decode": ({ code }) => ({ xml: decodeBuildCode(code) }),
	"/api/encode": ({ xml }) => ({ code: encodeBuildCode(xml) }),
	"/api/gzip": ({ text }) => ({ value: gzipBase64Url(text) }),
	"/api/http": (request) => outbound(request),
	// The desktop app updates itself from GitHub releases; nothing to do in the browser
	// FAKE_UPDATE=1 shows the update banner for testing
	"/api/check_update": () =>
		process.env.FAKE_UPDATE
			? { available: true, current: "0.1.0", version: "0.1.1", download: "https://example.invalid/setup.exe" }
			: { available: false, current: "dev" },
};

const types = { ".html": "text/html", ".js": "text/javascript", ".css": "text/css", ".svg": "image/svg+xml", ".woff2": "font/woff2" };

http
	.createServer(async (req, res) => {
		const url = new URL(req.url, "http://localhost");
		if (req.method === "POST" && routes[url.pathname]) {
			let raw = "";
			for await (const chunk of req) raw += chunk;
			try {
				const result = await routes[url.pathname](JSON.parse(raw || "{}"));
				res.writeHead(200, { "content-type": "application/json" });
				res.end(JSON.stringify({ result }));
			} catch (err) {
				res.writeHead(200, { "content-type": "application/json" });
				res.end(JSON.stringify({ error: String(err.message || err) }));
			}
			return;
		}
		let file = path.join(distDir, url.pathname === "/" ? "index.html" : url.pathname);
		if (!file.startsWith(distDir) || !existsSync(file)) file = path.join(distDir, "index.html");
		res.writeHead(200, { "content-type": types[path.extname(file)] || "application/octet-stream" });
		res.end(await readFile(file));
	})
	.listen(port, () => console.log(`PoB2 Simple dev server on http://localhost:${port}`));
