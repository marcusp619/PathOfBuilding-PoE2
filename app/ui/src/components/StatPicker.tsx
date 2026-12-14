import React, { useMemo, useRef, useState } from "react";
import { LuPlus, LuX } from "react-icons/lu";
import type { RequiredStat } from "../types";

interface Props {
	options: RequiredStat[];
	value: RequiredStat[];
	onChange: (value: RequiredStat[]) => void;
	max?: number;
}

// "Must have" stats: type to search, pick, then set a minimum
export function StatPicker({ options, value, onChange, max = 3 }: Props) {
	const [query, setQuery] = useState("");
	const [open, setOpen] = useState(false);
	const [cursor, setCursor] = useState(0);
	const input = useRef<HTMLInputElement>(null);
	const matches = useMemo(() => {
		const words = query.toLowerCase().split(/\s+/).filter(Boolean);
		const taken = new Set(value.map((v) => v.id));
		return options
			.filter((o) => !taken.has(o.id))
			.filter((o) => words.every((w) => o.label.toLowerCase().includes(w)))
			.slice(0, 40);
	}, [query, options, value]);

	const add = (stat: RequiredStat) => {
		onChange([...value, { ...stat }]);
		setQuery("");
		setOpen(false);
		setCursor(0);
	};

	return (
		<div className="stat-picker">
			{value.map((stat, i) => (
				<div key={stat.id} className="picked">
					<span className="picked-label">{stat.label.replace(/#/g, "X")}</span>
					<input
						className="min-input"
						inputMode="numeric"
						placeholder="min"
						value={stat.min ?? ""}
						onChange={(e) => {
							const next = [...value];
							const n = parseFloat(e.target.value);
							next[i] = { ...stat, min: Number.isFinite(n) ? n : undefined };
							onChange(next);
						}}
						aria-label={`Minimum for ${stat.label}`}
					/>
					<button className="icon-btn" onClick={() => onChange(value.filter((_, j) => j !== i))} aria-label="Remove">
						<LuX />
					</button>
				</div>
			))}
			{value.length < max && (
				<div className="combo">
					<LuPlus className="combo-icon" />
					<input
						ref={input}
						value={query}
						placeholder={value.length ? "Add another stat" : "Type a stat, e.g. life or fire resistance"}
						onFocus={() => setOpen(true)}
						onBlur={() => setTimeout(() => setOpen(false), 150)}
						onChange={(e) => {
							setQuery(e.target.value);
							setOpen(true);
							setCursor(0);
						}}
						onKeyDown={(e) => {
							if (e.key === "ArrowDown") setCursor((c) => Math.min(c + 1, matches.length - 1));
							else if (e.key === "ArrowUp") setCursor((c) => Math.max(c - 1, 0));
							else if (e.key === "Enter" && matches[cursor]) add(matches[cursor]);
							else if (e.key === "Escape") setOpen(false);
						}}
					/>
					{open && matches.length > 0 && (
						<ul className="combo-list" role="listbox">
							{matches.map((m, i) => (
								<li
									key={m.id}
									role="option"
									aria-selected={i === cursor}
									className={i === cursor ? "on" : ""}
									onMouseDown={(e) => {
										e.preventDefault();
										add(m);
									}}
									onMouseEnter={() => setCursor(i)}
								>
									{m.label.replace(/#/g, "X")}
								</li>
							))}
						</ul>
					)}
				</div>
			)}
		</div>
	);
}
