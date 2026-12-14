// Engine tests: drive the real headless PoB through the JSON protocol.
//   LUAJIT=... LUA_CPATH=... node --test app/test/
import { test, before, after } from "node:test";
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { readFileSync } from "node:fs";
import readline from "node:readline";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const repo = path.resolve(here, "..", "..");
let proc, rl, nextId = 1;
const waiting = new Map();
let ready;

before(async () => {
	proc = spawn(process.env.LUAJIT || "luajit", [path.join(repo, "app/engine/engine.lua")], {
		cwd: path.join(repo, "src"),
		env: { ...process.env, LUA_PATH: "../runtime/lua/?.lua;../runtime/lua/?/init.lua;./?.lua;;" },
	});
	ready = new Promise((resolve) => {
		rl = readline.createInterface({ input: proc.stdout });
		rl.on("line", (line) => {
			const msg = JSON.parse(line);
			if (msg.event === "ready") return resolve();
			const w = waiting.get(msg.id);
			waiting.delete(msg.id);
			msg.error ? w.reject(new Error(msg.error)) : w.resolve(msg.result);
		});
	});
	await ready;
});
after(() => proc.kill());

function call(method, params = {}) {
	const id = nextId++;
	return new Promise((resolve, reject) => {
		waiting.set(id, { resolve, reject });
		proc.stdin.write(JSON.stringify({ id, method, params }) + "\n");
	});
}

const xml = readFileSync(path.join(here, "fixtures/sorceress.xml"), "utf8");
const ring = "Item Class: Rings\nRarity: Rare\nGale Coil\nGold Ring\n--------\n+60 to maximum Life\n+35% to Lightning Resistance\n+28% to Cold Resistance";

test("loads a build and describes the gear", async () => {
	const state = await call("loadXml", { xml });
	assert.equal(state.className, "Sorceress");
	assert.equal(state.level, 68);
	assert.equal(state.fight, "Boss");
	assert.ok(state.stats.find((s) => s.key === "damage").value > 0);
	const slots = state.slots.map((s) => s.slot);
	assert.ok(!slots.includes("Weapon 2"), "off-hand is hidden behind a two-handed staff");
	assert.equal(state.slots.find((s) => s.slot === "Weapon 1").item.title, "Oblivion Pole");
	assert.ok(state.shopFirst);
	assert.ok(state.classes.includes("Sorceress"));
});

test("rates a pasted ring for both ring slots, best first", async () => {
	const check = await call("checkItem", { raw: ring, goal: "BALANCED" });
	assert.equal(check.item.title, "Gale Coil");
	assert.equal(check.results.length, 2);
	assert.equal(check.best.verdict, "UPGRADE");
	assert.ok(check.results[0].score >= check.results[1].score);
});

test("shows the item it replaces and what each line adds", async () => {
	const check = await call("checkItem", { raw: ring + "\nThis line is not a real modifier", goal: "BALANCED" });
	assert.equal(check.current.title, "Venopuncture");
	assert.equal(check.why.length, 4);
	assert.equal(check.why[0].text, "+35% to Lightning Resistance");
	assert.ok(check.why[0].survival > 5);
	const fake = check.why.find((l) => l.unsupported);
	assert.equal(fake.score, 0);
});

test("explains when the text isn't an item", async () => {
	await assert.rejects(call("checkItem", { raw: "hello there" }), /doesn't look like/);
});

test("equips and removes an item", async () => {
	let state = await call("equipItem", { raw: ring, slot: "Ring 2" });
	assert.equal(state.slots.find((s) => s.slot === "Ring 2").item.title, "Gale Coil");
	state = await call("unequip", { slot: "Ring 2" });
	assert.equal(state.slots.find((s) => s.slot === "Ring 2").item, undefined);
	assert.equal(state.slots.find((s) => s.slot === "Ring 2").status, "EMPTY");
});

test("changes the fight and the goal", async () => {
	let state = await call("setFight", { fight: "Uber" });
	assert.equal(state.fight, "Uber");
	state = await call("setGoal", { goal: "TANKY" });
	assert.equal(state.goal, "TANKY");
	await call("setGoal", { goal: "BALANCED" });
});

test("lists must-have stats with the useful totals first", async () => {
	const list = await call("requiredStats", { slot: "Ring 1" });
	assert.match(list[0].label, /maximum Life/);
	assert.ok(list.length > 50);
});

test("builds a weighted trade query with the user's must-have stats", async () => {
	const { query } = await call("tradeQuery", {
		slot: "Ring 1", goal: "BALANCED", budget: 4, currency: "divine",
		required: [{ id: "pseudo.pseudo_total_life", label: "life", min: 60 }],
	});
	assert.equal(query.filters.type_filters.filters.category.option, "accessory.ring");
	assert.deepEqual(query.filters.trade_filters.filters.price, { max: 4, option: "divine" });
	const and = query.stats.find((g) => g.type === "and");
	assert.deepEqual(and.filters[0], { id: "pseudo.pseudo_total_life", value: { min: 60 } });
	assert.ok(query.stats.find((g) => g.type === "weight").filters.length > 3);
});

test("any-currency budget leaves the currency open", async () => {
	const { query } = await call("tradeQuery", { slot: "Belt", budget: 10, currency: "", required: [] });
	assert.deepEqual(query.filters.trade_filters.filters.price, { max: 10 });
});

test("rates trade listings against the build", async () => {
	const json = readFileSync(path.join(here, "fixtures/trade-fetch.json"), "utf8");
	const { items } = await call("rateTradeResults", { json, slot: "Ring 1", goal: "BALANCED" });
	assert.equal(items.length, 2);
	assert.equal(items[0].item.title, "Storm Loop");
	assert.deepEqual(items[0].price, { amount: 3, currency: "divine" });
	assert.equal(items[0].result.slot, "Ring 1");
	assert.ok(items[0].result.score > items[1].result.score);
});

test("explains a zero damage number", async () => {
	const state = await call("newBuild", { className: "Warrior" });
	assert.equal(state.className, "Warrior");
	assert.equal(state.skills.length, 0);
	assert.match(state.damageHint ?? "", /No skills yet/);
});

test("loads the example build", async () => {
	const state = await call("loadExample");
	assert.equal(state.className, "Sorceress");
	assert.ok(state.stats.find((s) => s.key === "damage").value > 0);
	assert.equal(state.damageHint, undefined);
	assert.ok(!state.attributes.some((a) => a.unmet), "example meets its requirements");
});

test("breaks resistances down and follows campaign progress", async () => {
	let state = await call("loadExample");
	const fire = () => state.resistances.find((r) => r.key === "fire");
	assert.equal(state.progress, "-60");
	assert.deepEqual(fire().sources, { gear: 90, tree: 0, quest: 10, penalty: -60, other: 0 });
	assert.equal(fire().value, 40);
	state = await call("setProgress", { progress: "-10" });
	assert.equal(fire().sources.penalty, -10);
	assert.equal(fire().sources.quest, 0, "the Act 3 fire reward isn't counted in Act 2");
	assert.equal(fire().value, 75);
	assert.equal(fire().total, 80);
	state = await call("setProgress", { progress: "-60" });
	state = await call("setQuestResists", { on: false });
	assert.equal(fire().value, 30);
	state = await call("setQuestResists", { on: true });
	assert.equal(fire().value, 40);
});

test("offers searches that work without signing in, strictest first", async () => {
	const { simpleQueries } = await call("tradeQuery", {
		slot: "Ring 2", required: [{ id: "pseudo.pseudo_total_life", min: 40 }],
	});
	assert.equal(simpleQueries.length, 3);
	const [strict, loose, mustOnly] = simpleQueries;
	assert.equal(strict.stats[0].type, "count");
	assert.equal(strict.stats[0].value.min, 2);
	assert.equal(strict.stats[0].filters.length, 6);
	assert.equal(loose.stats[0].value.min, 1);
	assert.equal(loose.stats[0].filters.length, 8);
	assert.deepEqual(mustOnly.stats, [{ type: "and", filters: [{ id: "pseudo.pseudo_total_life", value: { min: 40 } }] }]);
	for (const q of simpleQueries) assert.equal(q.status.option, "securable");
});

test("rates real trade site listings, with their icons", async () => {
	const json = readFileSync(path.join(here, "fixtures/trade-fetch-live.json"), "utf8");
	const { items } = await call("rateTradeResults", { json, slot: "Ring 2", goal: "BALANCED" });
	assert.equal(items.length, 3);
	assert.equal(items[0].item.title, "Mind Spiral");
	assert.ok(items[0].item.mods.some((m) => m.text === "+15% to Fire Resistance"), "trade markup is stripped");
	assert.match(items[0].icon, /^https:\/\/web\.poecdn\.com\//);
	assert.ok(items.every((i) => i.result && i.result.slot === "Ring 2"));
	assert.equal(items[0].seller, "Seller");
});

test("exports the build", async () => {
	const { xml: out } = await call("exportXml");
	assert.match(out, /<PathOfBuilding2>/);
	assert.match(out, /Oblivion Pole/);
});
