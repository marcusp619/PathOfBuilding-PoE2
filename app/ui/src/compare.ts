import type { Item } from "./types";

export type Mark = "added" | "better" | "worse" | "same" | "lost";

const NUMBER = /[+-]?\d+(?:\.\d+)?/g;

function key(text: string) {
	return text.toLowerCase().replace(NUMBER, "#").trim();
}
function firstNumber(text: string) {
	const match = text.match(NUMBER);
	return match ? parseFloat(match[0]) : undefined;
}
// "reduced" / "less" lines read the other way round
function lowerIsBetter(text: string) {
	return /\b(reduced|less)\b/i.test(text) && !/\b(taken|cost)\b/i.test(text);
}

// Line-by-line comparison of a new item against the one it replaces.
// Same stat with a different number counts as better or worse; otherwise added or lost.
export function compareItems(next: Item, current?: Item) {
	const nextMarks: Mark[] = [];
	const currentMarks: Mark[] = [];
	if (!current) {
		return { nextMarks: next.mods.map((): Mark => "added"), currentMarks };
	}
	const unmatched = new Map<string, number[]>();
	current.mods.forEach((mod, i) => {
		const k = key(mod.text);
		unmatched.set(k, [...(unmatched.get(k) || []), i]);
		currentMarks[i] = "lost";
	});
	next.mods.forEach((mod, i) => {
		const k = key(mod.text);
		const candidates = unmatched.get(k);
		if (!candidates?.length) {
			nextMarks[i] = "added";
			return;
		}
		const j = candidates.shift()!;
		const a = firstNumber(mod.text);
		const b = firstNumber(current.mods[j].text);
		let mark: Mark = "same";
		if (a !== undefined && b !== undefined && a !== b) {
			const higher = a > b;
			mark = higher !== lowerIsBetter(mod.text) ? "better" : "worse";
		}
		nextMarks[i] = mark;
		currentMarks[j] = mark === "better" ? "worse" : mark === "worse" ? "better" : "same";
	});
	return { nextMarks, currentMarks };
}
