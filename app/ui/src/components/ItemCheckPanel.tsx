import React, { useState } from "react";
import { LuClipboardPaste, LuTriangleAlert, LuX } from "react-icons/lu";
import type { ItemCheck } from "../types";
import { formatPct, pctTone, slotShort, verdictText } from "../format";
import { ItemCard } from "./ItemCard";

interface Props {
	check?: ItemCheck;
	busy: boolean;
	error?: string;
	onCheck: (raw: string) => void;
	onEquip: (raw: string, slot: string) => void;
	onClear: () => void;
}

export function ItemCheckPanel({ check, busy, error, onCheck, onEquip, onClear }: Props) {
	const [text, setText] = useState("");
	const best = check?.best;
	return (
		<section className="card item-check">
			<header className="card-head">
				<h2>Is this item better?</h2>
				{check && (
					<button className="icon-btn" onClick={onClear} aria-label="Clear">
						<LuX />
					</button>
				)}
			</header>
			{!check && (
				<>
					<ol className="steps">
						<li>
							In game, hover an item and press <kbd>Ctrl</kbd>+<kbd>C</kbd>
						</li>
						<li>
							Come back and press <kbd>Ctrl</kbd>+<kbd>V</kbd> anywhere
						</li>
					</ol>
					<textarea
						className="paste-box"
						placeholder="…or paste the item text here"
						value={text}
						onChange={(e) => setText(e.target.value)}
						onPaste={(e) => {
							const pasted = e.clipboardData.getData("text");
							if (pasted.trim()) {
								e.preventDefault();
								setText("");
								onCheck(pasted);
							}
						}}
						rows={3}
					/>
					{text.trim() && (
						<button className="primary-btn" onClick={() => onCheck(text)} disabled={busy}>
							<LuClipboardPaste /> Check item
						</button>
					)}
				</>
			)}
			{busy && <div className="muted pad">Calculating…</div>}
			{error && <div className="error-box">{error}</div>}
			{check && best && (
				<div className="verdict-wrap">
					<div className={`verdict verdict-${best.verdict.toLowerCase()}`}>
						<div className="verdict-word">{verdictText[best.verdict]}</div>
						<div className="verdict-sub">
							{best.replaces ? `vs your ${best.replaces}` : `fills your empty ${slotShort[best.slot] || best.slot}`}
						</div>
					</div>
					<div className="delta-row">
						<Delta label="Damage" value={best.damagePct} />
						<Delta label="Survivability" value={best.survivalPct} />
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
					{check.results.length > 1 && (
						<div className="other-slots">
							{check.results.slice(1).map((r) => (
								<div key={r.slot} className="other-slot">
									<span>{slotShort[r.slot] || r.slot}</span>
									<span className={`tag tag-${r.verdict.toLowerCase()}`}>{verdictText[r.verdict]}</span>
									<span className={`tone-${pctTone(r.damagePct)}`}>Dmg {formatPct(r.damagePct)}</span>
									<span className={`tone-${pctTone(r.survivalPct)}`}>Surv {formatPct(r.survivalPct)}</span>
								</div>
							))}
						</div>
					)}
					<ItemCard item={check.item} />
					{check.item.unsupported > 0 && (
						<div className="muted small">
							{check.item.unsupported} line{check.item.unsupported > 1 ? "s" : ""} on this item can't be calculated yet and
							{check.item.unsupported > 1 ? " are" : " is"} ignored above.
						</div>
					)}
					<div className="btn-row">
						<button className="primary-btn" onClick={() => onEquip(check.item.raw, best.slot)}>
							Equip in {slotShort[best.slot] || best.slot}
						</button>
					</div>
				</div>
			)}
			{check && !best && <div className="error-box">This item doesn't fit any of your gear slots.</div>}
		</section>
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
