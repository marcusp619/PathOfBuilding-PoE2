import React from "react";
import { LuTriangleAlert } from "react-icons/lu";
import type { BuildState, ResistSources } from "../types";
import { formatStat } from "../format";

function signed(n: number) {
	return `${n > 0 ? "+" : n < 0 ? "−" : ""}${Math.abs(n)}`;
}

// "Gear +90 · Quests +10 · Act penalty −60"
function sourceLine(s?: ResistSources) {
	if (!s) return "";
	const parts: string[] = [];
	if (s.gear) parts.push(`Gear ${signed(s.gear)}`);
	if (s.tree) parts.push(`Passives ${signed(s.tree)}`);
	if (s.quest) parts.push(`Quests ${signed(s.quest)}`);
	if (s.other) parts.push(`Other ${signed(s.other)}`);
	if (s.penalty) parts.push(`Act penalty ${signed(s.penalty)}`);
	return parts.join(" · ");
}

export function StatsPanel({ state, onProgress, onQuestResists }: { state: BuildState; onProgress: (p: string) => void; onQuestResists: (on: boolean) => void }) {
	const headline = state.stats.filter((s) => s.key === "damage" || s.key === "ehp");
	const others = state.stats.filter((s) => s.key !== "damage" && s.key !== "ehp");
	return (
		<section className="card stats-panel">
			<header className="card-head">
				<h2>Your character</h2>
			</header>
			<div className="headline-stats">
				{headline.map((stat) => (
					<div key={stat.key} className="big-stat">
						<div className="big-value">{formatStat(stat)}</div>
						<div className="big-label">{stat.key === "damage" ? "Damage / sec" : "Effective health"}</div>
					</div>
				))}
			</div>
			{state.damageHint && <div className="hint-box">{state.damageHint}</div>}
			<div className="section-label">Resistances</div>
			<div className="progress-row">
				<label>
					<span className="muted small">Where are you?</span>
					<select value={state.progress} onChange={(e) => onProgress(e.target.value)} aria-label="Where are you in the game">
						{state.progressList.map((p) => (
							<option key={p.id} value={p.id}>
								{p.label}: {p.penalty === 0 ? "no penalty" : `${p.penalty}% resistances`}
							</option>
						))}
					</select>
				</label>
				<label className="check">
					<input type="checkbox" checked={state.questResists} onChange={(e) => onQuestResists(e.target.checked)} />
					<span className="small">Count resistance quest rewards</span>
				</label>
			</div>
			<div className="resists">
				{state.resistances.map((r) => {
					const pct = Math.max(0, Math.min(100, (r.value / Math.max(r.max, 1)) * 100));
					return (
						<div key={r.key} className={`resist resist-${r.key}`}>
							<div className="resist-top">
								<span>{r.label}</span>
								<span className={r.capped ? "capped" : r.negative ? "bad" : ""}>
									{r.value}% <span className="muted">/ {r.max}%</span>
								</span>
							</div>
							<div className="bar">
								<div className="bar-fill" style={{ width: `${pct}%` }} />
							</div>
							<div className="resist-src">
								{sourceLine(r.sources)}
								{r.total !== undefined && r.total > r.max && <span className="over"> · {r.total - r.max}% over the cap</span>}
							</div>
						</div>
					);
				})}
			</div>
			<div className="section-label">Attributes</div>
			<div className="attr-row">
				{state.attributes.map((a) => (
					<div key={a.key} className={`attr attr-${a.key} ${a.unmet ? "unmet" : ""}`} title={a.required ? `${a.required} needed by your gear and skills` : undefined}>
						<div className="attr-value">{a.value}</div>
						<div className="attr-label">
							{a.label.slice(0, 3)}
							{a.required > 0 && <span className="muted"> / {a.required}</span>}
						</div>
					</div>
				))}
			</div>
			<div className="section-label">Other</div>
			<dl className="stat-list">
				{others.map((s) => (
					<div key={s.key} className={s.warn ? "warn" : ""}>
						<dt>{s.label}</dt>
						<dd className={s.color ? `c-${s.color}` : ""}>{formatStat(s)}</dd>
					</div>
				))}
			</dl>
			{state.warnings.length > 0 && (
				<>
					<div className="section-label">Fix these</div>
					<div className="warn-list">
						{state.warnings.map((w) => (
							<div key={w} className="warn-line">
								<LuTriangleAlert /> {w}
							</div>
						))}
					</div>
				</>
			)}
		</section>
	);
}
