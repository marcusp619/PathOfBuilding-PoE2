import React from "react";
import { LuTriangleAlert } from "react-icons/lu";
import type { BuildState } from "../types";
import { formatStat } from "../format";

export function StatsPanel({ state }: { state: BuildState }) {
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
