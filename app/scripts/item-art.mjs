// Builds app/ui/src/itemArt.json: item base / unique name -> art path on RePoE's site.
// Images are served from https://repoe-fork.github.io/poe2/Art/2DItems/<path>.webp
//
//   git clone --depth 1 --filter=blob:none --no-checkout https://github.com/repoe-fork/poe2 /tmp/repoe2
//   (cd /tmp/repoe2 && git checkout HEAD -- data/base_items.json data/uniques.json && git ls-tree -r --name-only HEAD > files.txt)
//   node app/scripts/item-art.mjs /tmp/repoe2
import { readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const repoe = process.argv[2];
if (!repoe) throw new Error("usage: node item-art.mjs <path to repoe-fork/poe2 clone>");
const here = path.dirname(fileURLToPath(import.meta.url));

const gearClasses = new Set([
	"Body Armour", "Helmet", "Gloves", "Boots", "TowerShield", "Buckler", "Focus", "Targe", "CrestShield", "Shield",
	"One Hand Mace", "Two Hand Mace", "Warstaff", "Crossbow", "Two Hand Sword", "Spear", "Bow", "Talisman", "Ring",
	"One Hand Sword", "Amulet", "Dagger", "Belt", "One Hand Axe", "Two Hand Axe", "Flail", "Wand", "Staff", "Sceptre",
	"Claw", "UtilityFlask", "LifeFlask", "ManaFlask", "Quiver", "Jewel", "AbyssJewel", "AnimalCharm", "Charm",
]);

const available = new Set(
	readFileSync(path.join(repoe, "files.txt"), "utf8")
		.split("\n")
		.filter((f) => f.startsWith("data/Art/2DItems/") && f.endsWith(".webp"))
		.map((f) => f.slice("data/Art/2DItems/".length, -".webp".length)),
);

function artPath(dds) {
	if (!dds?.startsWith("Art/2DItems/")) return undefined;
	const p = dds.slice("Art/2DItems/".length).replace(/\.dds$/, "");
	return available.has(p) ? p : undefined;
}

const bases = {};
for (const item of Object.values(JSON.parse(readFileSync(path.join(repoe, "data/base_items.json"), "utf8")))) {
	if (!gearClasses.has(item.item_class) || item.release_state === "unreleased") continue;
	const p = artPath(item.visual_identity?.dds_file);
	if (p && item.name && !bases[item.name]) bases[item.name] = p;
}

const uniques = {};
for (const unique of Object.values(JSON.parse(readFileSync(path.join(repoe, "data/uniques.json"), "utf8")))) {
	if (unique.is_alternate_art) continue;
	const p = artPath(unique.visual_identity?.dds_file);
	if (p && unique.name && !uniques[unique.name]) uniques[unique.name] = p;
}

const out = path.join(here, "..", "ui", "src", "itemArt.json");
writeFileSync(out, JSON.stringify({ bases, uniques }));
console.log(`item art: ${Object.keys(bases).length} bases, ${Object.keys(uniques).length} uniques -> ${out}`);
