import React, { useEffect, useState } from "react";
import { LuExternalLink, LuSearch, LuX, LuCopy } from "react-icons/lu";
import type { BuildState, RatedListing, RequiredStat } from "../types";
import { api, openExternal, type TradeResults } from "../backend";
import { currencies, formatPct, pctTone, slotShort, verdictText } from "../format";
import { Pills } from "./Pills";
import { StatPicker } from "./StatPicker";
import { ItemCard } from "./ItemCard";

interface Props {
	state: BuildState;
	initialSlot: string;
	onClose: () => void;
	onCheck: (raw: string) => void;
}

const storage = {
	get(key: string, fallback: string) {
		try {
			return localStorage.getItem(key) ?? fallback;
		} catch {
			return fallback;
		}
	},
	set(key: string, value: string) {
		try {
			localStorage.setItem(key, value);
		} catch {
			/* storage unavailable */
		}
	},
};

export function FindUpgrade({ state, initialSlot, onClose, onCheck }: Props) {
	const [slot, setSlot] = useState(initialSlot);
	const [goal, setGoal] = useState(state.goal);
	const [budget, setBudget] = useState(storage.get("budget", "5"));
	const [currency, setCurrency] = useState(storage.get("currency", ""));
	const [league, setLeague] = useState(state.league || storage.get("league", ""));
	const [leagues, setLeagues] = useState<string[]>([]);
	const [statOptions, setStatOptions] = useState<RequiredStat[]>([]);
	const [required, setRequired] = useState<RequiredStat[]>([]);
	const [busy, setBusy] = useState<"" | "query" | "results">("");
	const [error, setError] = useState<string>();
	const [listError, setListError] = useState<string>();
	const [search, setSearch] = useState<{ query: unknown; simpleQueries: unknown[]; link: string }>();
	const [results, setResults] = useState<TradeResults>();
	const listings = results?.items;

	// Current leagues from the trade site; pick the challenge league unless the user chose one
	useEffect(() => {
		api.leagues().then(
			(list) => {
				setLeagues(list);
				setLeague((current) => (current && list.includes(current) ? current : list[0] || "Standard"));
			},
			() => setLeague((current) => current || "Standard"),
		);
	}, []);

	useEffect(() => {
		let live = true;
		setRequired([]);
		api.requiredStats(slot).then((list) => live && setStatOptions(list), () => live && setStatOptions([]));
		return () => {
			live = false;
		};
	}, [slot]);

	useEffect(() => {
		setSearch(undefined);
		setResults(undefined);
	}, [slot, goal, budget, currency, required, league]);

	const run = async () => {
		setError(undefined);
		setListError(undefined);
		setBusy("query");
		storage.set("budget", budget);
		storage.set("currency", currency);
		storage.set("league", league);
		try {
			const result = await api.tradeSearch({
				slot,
				goal,
				budget: parseFloat(budget) || undefined,
				currency,
				required,
				league,
			});
			setSearch(result);
			setBusy("results");
			try {
				setResults(await api.tradeResults({ query: result.query, simpleQueries: result.simpleQueries, league, slot, goal }));
			} catch (err) {
				const message = (err as Error).message;
				setListError(/fetch failed|network|ENOTFOUND|ECONN/i.test(message) ? "Couldn't reach the trade site to list items here." : message);
			}
		} catch (err) {
			setError((err as Error).message);
		} finally {
			setBusy("");
		}
	};

	const slotOptions = state.slots.map((s) => ({ id: s.slot, label: slotShort[s.slot] || s.slot }));

	return (
		<div className="drawer-backdrop" onMouseDown={onClose}>
			<aside className="drawer" onMouseDown={(e) => e.stopPropagation()} aria-label="Find me an upgrade">
				<header className="drawer-head">
					<div>
						<h2>Find me an upgrade</h2>
						<p className="muted">We weigh every stat against your build and search the official trade site, best value first.</p>
					</div>
					<button className="icon-btn" onClick={onClose} aria-label="Close">
						<LuX />
					</button>
				</header>

				<div className="field">
					<div className="field-label">Slot</div>
					<Pills size="sm" options={slotOptions} value={slot} onChange={setSlot} />
				</div>
				<div className="field">
					<div className="field-label">I want</div>
					<Pills size="sm" options={state.goals} value={goal} onChange={setGoal} />
				</div>
				<div className="field inline">
					<div>
						<div className="field-label">Budget up to</div>
						<div className="budget">
							<input inputMode="decimal" value={budget} onChange={(e) => setBudget(e.target.value)} aria-label="Budget" />
							<Pills size="sm" options={currencies} value={currency} onChange={setCurrency} />
						</div>
					</div>
					<div>
						<div className="field-label">League</div>
						{leagues.length ? (
							<select className="text-input" value={league} onChange={(e) => setLeague(e.target.value)} aria-label="League">
								{leagues.map((l) => (
									<option key={l} value={l}>
										{l}
									</option>
								))}
							</select>
						) : (
							<input className="text-input" value={league} onChange={(e) => setLeague(e.target.value)} aria-label="League" />
						)}
					</div>
				</div>
				<div className="field">
					<div className="field-label">
						Must have <span className="muted">(optional, up to 3)</span>
					</div>
					<StatPicker options={statOptions} value={required} onChange={setRequired} />
				</div>

				<div className="btn-row">
					<button className="primary-btn big" onClick={run} disabled={!!busy}>
						<LuSearch /> {busy === "query" ? "Weighing stats…" : busy === "results" ? "Loading listings…" : "Search"}
					</button>
				</div>

				{error && <div className="error-box">{error}</div>}

				{search && (
					<div className="trade-link">
						{results && results.tier > 0 ? (
							<>
								<button className="secondary-btn" onClick={() => openExternal(results.searchLink)}>
									<LuExternalLink /> See these listings on the trade site
								</button>
								<button className="ghost-btn" onClick={() => openExternal(search.link)} title="Needs you to be signed in on pathofexile.com">
									<LuExternalLink /> Full weighted search
								</button>
							</>
						) : (
							<button className="secondary-btn" onClick={() => openExternal(results?.searchLink || search.link)}>
								<LuExternalLink /> Open on the trade site
							</button>
						)}
						<button className="ghost-btn" onClick={() => navigator.clipboard?.writeText(results?.searchLink || search.link)}>
							<LuCopy /> Copy link
						</button>
						<span className="muted small">Instant buyout only. Copy any item there with Ctrl+C and paste it here to check it.</span>
						{listError && <span className="note small">{listError} The trade site link above still works.</span>}
					</div>
				)}

				{listings && (
					<div className="listings">
						<div className="section-label">Top listings, rated for your build</div>
						{results && results.tier > 0 && (
							<div className="muted small listing-note">
								{results.tier === 3
									? "No items for sale had your most useful stats together with your must-haves, so these are the cheapest items that match your must-haves, ranked by how much they help you."
									: "Without a Path of Exile sign-in the trade site only allows simple searches, so these are the cheapest items with your most useful stats, ranked here by how much they help you."}
							</div>
						)}
						{listings.length === 0 && <div className="muted">Nothing found. Try a bigger budget or fewer must-haves.</div>}
						{listings.map((l) => (
							<div key={l.index} className="listing">
								<div className="listing-side">
									{l.result && <span className={`tag tag-${l.result.verdict.toLowerCase()}`}>{verdictText[l.result.verdict]}</span>}
									<div className="price">
										{l.price.amount ?? "?"} <span className="muted">{l.price.currency}</span>
									</div>
									{l.result && (
										<div className="small">
											<div className={`tone-${pctTone(l.result.damagePct)}`}>Dmg {formatPct(l.result.damagePct)}</div>
											<div className={`tone-${pctTone(l.result.survivalPct)}`}>Surv {formatPct(l.result.survivalPct)}</div>
										</div>
									)}
								</div>
								<div className="listing-main">
									{l.item ? <ItemCard item={l.item} icon={l.icon} /> : <div className="muted">{l.error}</div>}
									<div className="btn-row">
										{l.item && (
											<button className="ghost-btn" onClick={() => onCheck(l.item!.raw)}>
												Compare in detail
											</button>
										)}
										{l.seller && l.item && (
											<button
												className="ghost-btn"
												onClick={async () => {
													const link = await api.itemLink(league, l);
													if (link) openExternal(link);
												}}
											>
												<LuExternalLink /> Find this item on the trade site
											</button>
										)}
										{l.whisper && (
											<button className="ghost-btn" onClick={() => navigator.clipboard?.writeText(l.whisper!)}>
												<LuCopy /> Copy whisper
											</button>
										)}
									</div>
								</div>
							</div>
						))}
					</div>
				)}
			</aside>
		</div>
	);
}
