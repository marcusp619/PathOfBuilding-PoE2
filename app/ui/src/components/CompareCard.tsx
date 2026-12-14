import React from "react";
import { LuTriangleAlert, LuX, LuArrowRight } from "react-icons/lu";
import type { ItemCheck, LineImpact } from "../types";
import { formatPct, pctTone, slotShort, verdictText } from "../format";
import { compareItems } from "../compare";
import { ItemCard } from "./ItemCard";

interface Props {
	check: ItemCheck;
	onEquip: (raw: string, slot: string) => void;
	onClose: () => void;
}

// Full-width result of "Is this item better?": verdict, both items side by side, and why
export function CompareCard({ check, onEquip, onClose }: Props) {
	const best = check.best;
	if (!best) {
		return (
			<section className="card compare-card">
				<header className="card-head">
					<h2>Is this item better?</h2>
					<button className="icon-btn" onClick={onClose} aria-label="Close">
						<LuX />
					</button>
				</header>
				<div className="error-box">This item doesn't fit any of your gear slots.</div>
				<ItemCard item={check.item} />
			</section>
		);
	}
	const { nextMarks, currentMarks } = compareItems(check.item, check.current);
	const slotName = slotShort[best.slot] || best.slot;
	return (
		<section className={`card compare-card verdict-edge-${best.verdict.toLowerCase()}`}>
			<div className="compare-top">
				<div className={`verdict verdict-${best.verdict.toLowerCase()}`}>
					<div className="verdict-word">{verdictText[best.verdict]}</div>
					<div className="verdict-sub">{best.replaces ? `vs your ${best.replaces}` : `fills your empty ${slotName}`}</div>
				</div>
				<div className="delta-row compact">
					<Delta label="Damage" value={best.damagePct} />
					<Delta label="Survivability" value={best.survivalPct} />
				</div>
				<div className="compare-actions">
					<button className="primary-btn" onClick={() => onEquip(check.item.raw, best.slot)}>
						Equip in {slotName}
					</button>
					<button className="icon-btn" onClick={onClose} aria-label="Close">
						<LuX />
					</button>
				</div>
			</div>

			{best.warnings.length > 0 && (
				<div className="warn-list">
					{best.warnings.map((w) => (
						<div key={w} className="warn-line">
							<LuTriangleAlert /> {w}
						</div>
					))}
				</div>
			)}

			<div className="compare-body">
				<div className="compare-items">
					<ItemCard item={check.item} marks={nextMarks} label="This item" />
					<div className="compare-arrow" aria-hidden>
						<LuArrowRight />
					</div>
					{check.current ? (
						<ItemCard item={check.current} marks={currentMarks} label={`Your ${slotName}`} />
					) : (
						<div className="item-card empty-card">
							<div className="item-label">Your {slotName}</div>
							<div className="muted">Nothing equipped</div>
						</div>
					)}
				</div>
				<Why lines={check.why || []} />
			</div>
			<div className="legend small muted">
				<span className="lg lg-added" /> new line <span className="lg lg-better" /> higher <span className="lg lg-worse" /> lower{" "}
				<span className="lg lg-lost" /> you'd lose it
			</div>

			{check.results.length > 1 && (
				<div className="other-slots">
					{check.results.slice(1).map((r) => (
						<div key={r.slot} className="other-slot">
							<span>In {slotShort[r.slot] || r.slot}</span>
							<span className={`tag tag-${r.verdict.toLowerCase()}`}>{verdictText[r.verdict]}</span>
							<span className={`tone-${pctTone(r.damagePct)}`}>Dmg {formatPct(r.damagePct)}</span>
							<span className={`tone-${pctTone(r.survivalPct)}`}>Surv {formatPct(r.survivalPct)}</span>
						</div>
					))}
				</div>
			)}
		</section>
	);
}

// What each line of the new item is worth, biggest first
function Why({ lines }: { lines: LineImpact[] }) {
	if (!lines.length) return null;
	const max = Math.max(...lines.map((l) => Math.abs(l.score)), 0.01);
	return (
		<div className="why">
			<div className="section-label">Why: what each line adds</div>
			{lines.map((line, i) => {
				const width = Math.round((Math.abs(line.score) / max) * 100);
				const parts: string[] = [];
				if (line.damage && Math.abs(line.damage) >= 0.05) parts.push(`Dmg ${formatPct(line.damage)}`);
				if (line.survival && Math.abs(line.survival) >= 0.05) parts.push(`Surv ${formatPct(line.survival)}`);
				return (
					<div key={i} className={`why-line ${line.score < 0 ? "neg" : ""}`}>
						<div className="why-text">{line.text}</div>
						<div className="why-bar">
							<div className="why-fill" style={{ width: `${width}%` }} />
						</div>
						<div className="why-value">
							{line.unsupported ? <span className="bad">not calculated yet</span> : parts.length ? parts.join(" · ") : <span className="muted">no effect for you</span>}
						</div>
					</div>
				);
			})}
		</div>
	);
}

function Delta({ label, value }: { label: string; value?: number }) {
	return (
		<div className={`delta tone-${pctTone(value)}`}>
			<div className="delta-value">{formatPct(value)}</div>
			<div className="delta-label">{label}</div>
		</div>
	);
}
