import React, { useState } from "react";
import type { Item } from "../types";
import { artUrl } from "../art";

// The item's picture; quietly disappears if there's no art or it can't load
export function ItemArt({ item, src, size = 56, className = "" }: { item?: Pick<Item, "title" | "base" | "rarity">; src?: string; size?: number; className?: string }) {
	const [failed, setFailed] = useState(false);
	const url = src || artUrl(item);
	if (!url || failed) return null;
	return (
		<img
			className={`item-art ${className}`}
			src={url}
			alt=""
			loading="lazy"
			style={{ maxWidth: size, maxHeight: size * 2 }}
			onError={() => setFailed(true)}
		/>
	);
}
