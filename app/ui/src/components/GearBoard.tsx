import React from "react";
import { LuSearch, LuCircleAlert } from "react-icons/lu";
import type { BuildState, GearSlot } from "../types";
import { formatPct, rarityClass, slotShort } from "../format";
import { ItemArt } from "./ItemArt";

interface Props {
	state: BuildState;
	selected?: string;
	onSelect: (slot: string) => void;
	onFind: (slot: string) => void;
}

interface Tier {
	id: string;
	tile: string;
	title: string;
	hint: string;
	slots: GearSlot[];
}

// Gear laid out like a tier list: what to fix first at the top
export function GearBoard({ state, selected, onSelect, onFind }: Props) {
	const shopFirst = state.slots.find((s) => s.slot === state.shopFirst);
	const rest = state.slots.filter((s) => s !== shopFirst);
	const tiers: Tier[] = [
		{
			id: "first",
			tile: "1",
			title: "Shop first",
			hint: shopFirst?.status === "EMPTY" ? "Empty slot. Anything decent here is a big jump." : "Your weakest item right now.",
			slots: shopFirst ? [shopFirst] : [],
		},
		{
			id: "next",
			tile: "2",
			title: "Upgrade next",
			hint: "Empty or pulling the least weight.",
			slots: rest.filter((s) => s.status !== "OK"),
		},
		{
			id: "fine",
			tile: "3",
			title: "Doing fine",
			hint: "Leave these for later.",
			slots: rest.filter((s) => s.status === "OK"),
		},
	];
	return (
		<section className="card gear-board">
			<header className="card-head">
				<h2>Your gear</h2>
				<span className="muted">Sorted by what to upgrade first</span>
			</header>
			{tiers
				.filter((tier) => tier.slots.length)
				.map((tier) => (
					<div key={tier.id} className={`tier tier-${tier.id}`}>
						<div className="tier-tile" aria-hidden>
							{tier.tile}
						</div>
						<div className="tier-body">
							<div className="tier-title">
								{tier.title} <span className="muted">{tier.hint}</span>
							</div>
							<div className="slot-grid">
								{tier.slots.map((slot) => (
									<SlotCard
										key={slot.slot}
										slot={slot}
										active={selected === slot.slot}
										onSelect={() => onSelect(slot.slot)}
										onFind={() => onFind(slot.slot)}
									/>
								))}
							</div>
						</div>
					</div>
				))}
		</section>
	);
}

function SlotCard({ slot, active, onSelect, onFind }: { slot: GearSlot; active: boolean; onSelect: () => void; onFind: () => void }) {
	const label = slotShort[slot.slot] || slot.slot;
	return (
		<div className={`slot-card status-${slot.status.toLowerCase()} ${active ? "active" : ""}`} onClick={onSelect} role="button" tabIndex={0}>
			<div className="slot-top">
				<span className="slot-name">{label}</span>
				<span className={`status-dot`} title={slot.status === "EMPTY" ? "Empty" : slot.status === "WEAK" ? "Weak" : "Fine"} />
			</div>
			{slot.item && (
				<div className="slot-art">
					<ItemArt item={slot.item} size={46} />
				</div>
			)}
			{slot.item ? (
				<>
					<div className={`slot-item ${rarityClass(slot.item.rarity)}`}>{slot.item.title}</div>
					<div className="slot-base">{slot.item.base}</div>
					<div className="chips">
						<span className="chip" title="Damage you'd lose without this item">
							Dmg {formatPct(slot.damagePct)}
						</span>
						<span className="chip" title="Survivability you'd lose without this item">
							Surv {formatPct(slot.survivalPct)}
						</span>
						{slot.item.unsupported > 0 && (
							<span className="chip warn" title="Some lines on this item aren't calculated yet">
								<LuCircleAlert /> {slot.item.unsupported}
							</span>
						)}
					</div>
				</>
			) : (
				<div className="slot-empty">Nothing equipped</div>
			)}
			<button
				className="ghost-btn slot-find"
				onClick={(e) => {
					e.stopPropagation();
					onFind();
				}}
			>
				<LuSearch /> Find upgrade
			</button>
		</div>
	);
}
