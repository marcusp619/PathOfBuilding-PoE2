import art from "./itemArt.json";
import type { Item } from "./types";

// Item pictures come from RePoE's export of the game files (see app/scripts/item-art.mjs)
const BASE_URL = "https://repoe-fork.github.io/poe2/Art/2DItems/";
const { bases, uniques } = art as { bases: Record<string, string>; uniques: Record<string, string> };

export function artUrl(item?: Pick<Item, "title" | "base" | "rarity">): string | undefined {
	if (!item) return undefined;
	const path = (item.rarity === "UNIQUE" || item.rarity === "RELIC" ? uniques[item.title] : undefined) ?? bases[item.base];
	return path ? `${BASE_URL}${path}.webp` : undefined;
}
