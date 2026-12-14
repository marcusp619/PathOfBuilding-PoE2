import React from "react";
import type { Item } from "../types";
import { rarityClass } from "../format";
import type { Mark } from "../compare";
import { ItemArt } from "./ItemArt";

const markTitle: Record<Mark, string> = {
	added: "Not on your current item",
	better: "Higher than on your current item",
	worse: "Lower than on your current item",
	same: "Same as your current item",
	lost: "You'd lose this line",
};

// The item tooltip, game-style but on our dark card. `marks` highlights lines against another item.
export function ItemCard({ item, compact = false, marks, label, icon }: { item: Item; compact?: boolean; marks?: Mark[]; label?: string; icon?: string }) {
	const groups: Record<string, (typeof item.mods[number] & { index: number })[]> = {};
	item.mods.forEach((mod, index) => (groups[mod.kind] ||= []).push({ ...mod, index }));
	const order: (keyof typeof groups)[] = ["enchant", "rune", "implicit", "explicit"];
	return (
		<div className={`item-card ${rarityClass(item.rarity)} ${compact ? "compact" : ""}`}>
			{label && <div className="item-label">{label}</div>}
			{!compact && <ItemArt item={item} src={icon} size={item.type?.match(/Ring|Amulet|Belt/) ? 52 : 72} className="card-art" />}
			<div className="item-head">
				{item.title !== item.base && <div className="item-title">{item.title}</div>}
				<div className="item-base">{item.base}</div>
			</div>
			{!compact &&
				order
					.filter((kind) => groups[kind]?.length)
					.map((kind, index) => (
						<div key={kind} className={`item-mods mods-${kind}`}>
							{index > 0 && <div className="item-sep" />}
							{groups[kind].map((mod) => {
								const mark = marks?.[mod.index];
								const classes = ["mod", mod.unsupported ? "unsupported" : "", mark ? `mark-${mark}` : ""].join(" ");
								const title = mod.unsupported
									? "Path of Building can't calculate this line yet, so it's ignored in the verdict."
									: mark && mark !== "same"
										? markTitle[mark]
										: undefined;
								return (
									<div key={mod.index} className={classes} title={title}>
										{mod.text}
									</div>
								);
							})}
						</div>
					))}
			{item.corrupted && !compact && <div className="item-corrupted">Corrupted</div>}
		</div>
	);
}
