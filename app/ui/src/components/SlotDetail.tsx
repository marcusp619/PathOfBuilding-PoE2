import React from "react";
import { LuSearch, LuX } from "react-icons/lu";
import type { GearSlot } from "../types";
import { formatPct, slotShort } from "../format";
import { ItemCard } from "./ItemCard";

const statusLine = {
	EMPTY: "Empty. Filling it is one of the cheapest ways to get stronger.",
	WEAK: "One of your weakest items. A good place to upgrade.",
	OK: "Pulling its weight compared to your other gear.",
};

export function SlotDetail({ slot, onFind, onRemove, onClose }: { slot: GearSlot; onFind: () => void; onRemove: () => void; onClose: () => void }) {
	return (
		<section className={`card slot-detail status-${slot.status.toLowerCase()}`}>
			<header className="card-head">
				<h2>{slotShort[slot.slot] || slot.slot}</h2>
				<button className="icon-btn" onClick={onClose} aria-label="Close">
					<LuX />
				</button>
			</header>
			<div className="status-line">{statusLine[slot.status]}</div>
			{slot.item && (
				<>
					<div className="delta-row">
						<div className="delta">
							<div className="delta-value">{formatPct(slot.damagePct)}</div>
							<div className="delta-label">of your damage</div>
						</div>
						<div className="delta">
							<div className="delta-value">{formatPct(slot.survivalPct)}</div>
							<div className="delta-label">of your survivability</div>
						</div>
					</div>
					<ItemCard item={slot.item} />
				</>
			)}
			{slot.tips.length > 0 && (
				<>
					<div className="section-label">What to look for</div>
					<ul className="tips">
						{slot.tips.map((t) => (
							<li key={t}>{t}</li>
						))}
					</ul>
				</>
			)}
			<div className="btn-row">
				<button className="primary-btn" onClick={onFind}>
					<LuSearch /> Find an upgrade
				</button>
				{slot.item && (
					<button className="ghost-btn" onClick={onRemove}>
						Take off
					</button>
				)}
			</div>
		</section>
	);
}
