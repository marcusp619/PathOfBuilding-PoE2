import React from "react";
import type { Item } from "../types";
import { rarityClass } from "../format";

// The item tooltip, game-style but on our dark card
export function ItemCard({ item, compact = false }: { item: Item; compact?: boolean }) {
	const groups: Record<string, typeof item.mods> = {};
	for (const mod of item.mods) (groups[mod.kind] ||= []).push(mod);
	const order: (keyof typeof groups)[] = ["enchant", "rune", "implicit", "explicit"];
	return (
		<div className={`item-card ${rarityClass(item.rarity)} ${compact ? "compact" : ""}`}>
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
							{groups[kind].map((mod, i) => (
								<div key={i} className={mod.unsupported ? "mod unsupported" : "mod"} title={mod.unsupported ? "Path of Building can't calculate this line yet, so it's ignored in the verdict." : undefined}>
									{mod.text}
								</div>
							))}
						</div>
					))}
			{item.corrupted && !compact && <div className="item-corrupted">Corrupted</div>}
		</div>
	);
}
