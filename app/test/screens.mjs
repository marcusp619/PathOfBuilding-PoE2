// Screenshots of each screen against the dev bridge.  node app/test/screens.mjs [outDir]
import { chromium } from "playwright";
import { readFile } from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const out = process.argv[2] || "/tmp/app-shots";
const base = process.env.APP_URL || "http://localhost:5174";
const code = await readFile(path.join(here, "fixtures", "sorceress.code"), "utf8");
const ring = "Item Class: Rings\nRarity: Rare\nGale Coil\nGold Ring\n--------\n+60 to maximum Life\n+35% to Lightning Resistance\n+28% to Cold Resistance\nThis line is not a real modifier";

const browser = await chromium.launch({ executablePath: process.env.CHROME || undefined });
const page = await browser.newPage({ viewport: { width: 1440, height: 940 }, deviceScaleFactor: 1 });
// REPOE_DIR=/path/to/repoe-fork/poe2 clone serves item art locally (no network needed)
if (process.env.REPOE_DIR) {
	await page.route("https://repoe-fork.github.io/poe2/**", async (route) => {
		const rel = decodeURIComponent(new URL(route.request().url()).pathname.replace(/^\/poe2\//, ""));
		try {
			await route.fulfill({ body: await readFile(path.join(process.env.REPOE_DIR, "data", rel)), contentType: "image/webp" });
		} catch {
			await route.fulfill({ status: 404 });
		}
	});
}
await page.route("https://web.poecdn.com/**", async (route) => {
	const name = new URL(route.request().url()).pathname.split("/").pop().replace(".png", "");
	const local = process.env.REPOE_DIR && path.join(process.env.REPOE_DIR, "data/Art/2DItems/Rings/Basetypes", `${name}.webp`);
	try {
		await route.fulfill({ body: await readFile(local), contentType: "image/webp" });
	} catch {
		await route.fulfill({ status: 404 });
	}
});
const errors = [];
page.on("pageerror", (e) => errors.push(String(e)));
page.on("console", (m) => m.type() === "error" && errors.push(m.text()));

await page.goto(base);
await page.evaluate(() => localStorage.clear());
await page.reload();
await page.waitForSelector(".welcome");
await page.screenshot({ path: `${out}/1_welcome.png` });

if (process.env.USE_CODE) {
	await page.fill(".welcome textarea", code);
	await page.click("text=Load build");
} else {
	await page.click("text=Try it with an example character");
}
await page.waitForSelector(".gear-board", { timeout: 30000 });
await page.screenshot({ path: `${out}/2_gear.png`, fullPage: true });

// paste an item anywhere
await page.evaluate((text) => {
	const data = new DataTransfer();
	data.setData("text", text);
	window.dispatchEvent(new ClipboardEvent("paste", { clipboardData: data }));
}, ring);
await page.waitForSelector(".verdict", { timeout: 30000 });
await page.screenshot({ path: `${out}/3_check.png` });

// slot detail
await page.click(".slot-card >> nth=0");
await page.waitForSelector(".slot-detail");
await page.screenshot({ path: `${out}/4_slot.png`, fullPage: true });

// find an upgrade
await page.click(".slot-detail >> text=Find an upgrade");
await page.waitForSelector(".drawer");
await page.click(".combo input");
await page.fill(".combo input", "life");
await page.waitForSelector(".combo-list li");
await page.screenshot({ path: `${out}/5_finder.png` });
await page.keyboard.press("Enter");
await page.fill(".min-input", "60");
await page.click(".drawer button.primary-btn");
await page.waitForSelector(".trade-link, .error-box", { timeout: 120000 });
await page.waitForSelector(".listing, .note, .drawer .error-box", { timeout: 120000 });
await page.waitForTimeout(800);
await page.screenshot({ path: `${out}/6_finder_result.png` });
const itemLinks = await page.locator("text=Find this item on the trade site").count();
if (!itemLinks) errors.push("no per-item trade links");
await page.locator(".listing").first().screenshot({ path: `${out}/6b_listing.png` });
await page.click(".drawer .icon-btn");

// resistances: campaign progress
await page.selectOption(".progress-row select", "-20");
await page.waitForTimeout(1200);
await page.locator(".stats-panel").screenshot({ path: `${out}/7_resists.png` });

console.log(JSON.stringify({ errors }, null, 1));
await browser.close();
