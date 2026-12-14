import type { Stat, Verdict } from "./types";

export function formatNumber(value: number): string {
	if (Math.abs(value) >= 1e6) return `${(value / 1e6).toFixed(2)}M`;
	if (Math.abs(value) >= 1e4) return `${(value / 1e3).toFixed(1)}k`;
	return Math.round(value).toLocaleString();
}

export function formatStat(stat: Stat): string {
	switch (stat.fmt) {
		case "2f":
			return stat.value.toFixed(2);
		case "pct1":
			return `${stat.value.toFixed(1)}%`;
		case "pctSigned":
			return `${stat.value >= 0 ? "+" : ""}${stat.value.toFixed(0)}%`;
		default:
			return formatNumber(stat.value);
	}
}

export function formatPct(value?: number): string {
	if (value === undefined || value === null) return "n/a";
	if (Math.abs(value) < 0.05) return "0%";
	return `${value > 0 ? "+" : ""}${value.toFixed(Math.abs(value) < 10 ? 1 : 0)}%`;
}

export function pctTone(value?: number): "up" | "down" | "flat" {
	if (value === undefined || value === null || Math.abs(value) < 0.5) return "flat";
	return value > 0 ? "up" : "down";
}

export const verdictText: Record<Verdict, string> = {
	UPGRADE: "Upgrade",
	SIDEGRADE: "Sidegrade",
	DOWNGRADE: "Downgrade",
};

export const slotShort: Record<string, string> = {
	"Weapon 1": "Weapon",
	"Weapon 2": "Off-hand",
	"Body Armour": "Body",
};

export function rarityClass(rarity?: string): string {
	return `rarity-${(rarity || "normal").toLowerCase()}`;
}

export const currencies = [
	{ id: "", label: "Exalted" },
	{ id: "divine", label: "Divine" },
	{ id: "chaos", label: "Chaos" },
];
