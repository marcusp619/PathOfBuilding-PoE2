import React, { useCallback, useEffect, useState } from "react";
import { LuCopy, LuCheck, LuRotateCcw, LuSwords, LuDownload } from "react-icons/lu";
import type { BuildState, ItemCheck } from "./types";
import { api, engine, type UpdateInfo } from "./backend";
import { Pills } from "./components/Pills";
import { GearBoard } from "./components/GearBoard";
import { ItemCheckPanel } from "./components/ItemCheckPanel";
import { StatsPanel } from "./components/StatsPanel";
import { FindUpgrade } from "./components/FindUpgrade";
import { SlotDetail } from "./components/SlotDetail";
import { CompareCard } from "./components/CompareCard";
import { Welcome } from "./components/Welcome";

const SAVE_KEY = "lastBuildXml";

function save(key: string, value: string | null) {
	try {
		value === null ? localStorage.removeItem(key) : localStorage.setItem(key, value);
	} catch {
		/* storage unavailable */
	}
}
function load(key: string) {
	try {
		return localStorage.getItem(key);
	} catch {
		return null;
	}
}

export function App() {
	const [state, setState] = useState<BuildState>();
	const [loaded, setLoaded] = useState(false);
	const [booting, setBooting] = useState(true);
	const [busy, setBusy] = useState(false);
	const [error, setError] = useState<string>();
	const [check, setCheck] = useState<ItemCheck>();
	const [checkError, setCheckError] = useState<string>();
	const [checking, setChecking] = useState(false);
	const [selected, setSelected] = useState<string>();
	const [finder, setFinder] = useState<string>();
	const [copied, setCopied] = useState(false);
	const [update, setUpdate] = useState<UpdateInfo>();
	const [updating, setUpdating] = useState<string>();

	// Check GitHub for a newer version once per launch
	useEffect(() => {
		api.checkUpdate().then(setUpdate, () => undefined);
	}, []);

	const updateBar = (
		<UpdateBar
			update={update}
			status={updating}
			onInstall={async () => {
				if (!update?.download) return;
				setUpdating("Downloading the update… the installer opens in a moment.");
				try {
					await api.installUpdate(update.download);
				} catch (err) {
					setUpdating(`${(err as Error).message}. You can download it from the Releases page instead.`);
				}
			}}
		/>
	);

	// Keep the build between sessions
	const remember = useCallback(async () => {
		try {
			const { xml } = await engine<{ xml: string }>("exportXml");
			save(SAVE_KEY, xml);
		} catch {
			/* not fatal */
		}
	}, []);

	const apply = useCallback(
		async (work: Promise<BuildState>, persist = true) => {
			setBusy(true);
			setError(undefined);
			try {
				const next = await work;
				setState(next);
				setLoaded(true);
				if (persist) remember();
				return next;
			} catch (err) {
				setError((err as Error).message);
			} finally {
				setBusy(false);
			}
		},
		[remember],
	);

	useEffect(() => {
		const saved = load(SAVE_KEY);
		const start = saved
			? engine<BuildState>("loadXml", { xml: saved, name: "My build" }).then((s) => {
					setLoaded(true);
					return s;
				})
			: api.state();
		start
			.then(setState, () => api.state().then(setState))
			.catch((err) => setError(String(err.message || err)))
			.finally(() => setBooting(false));
	}, []);

	const runCheck = useCallback(
		async (raw: string) => {
			if (!state) return;
			setChecking(true);
			setCheckError(undefined);
			try {
				setCheck(await api.checkItem(raw, state.goal));
				window.scrollTo({ top: 0, behavior: "smooth" });
			} catch (err) {
				setCheck(undefined);
				setCheckError((err as Error).message);
			} finally {
				setChecking(false);
			}
		},
		[state],
	);

	// Ctrl+V anywhere checks the item on the clipboard
	useEffect(() => {
		const onPaste = (e: ClipboardEvent) => {
			const target = e.target;
			if (!loaded || (target instanceof Element && target.closest("input, textarea"))) return;
			const text = e.clipboardData?.getData("text") || "";
			if (/Item Class:|Rarity:/.test(text)) {
				e.preventDefault();
				setFinder(undefined);
				runCheck(text);
			}
		};
		window.addEventListener("paste", onPaste);
		return () => window.removeEventListener("paste", onPaste);
	}, [loaded, runCheck]);

	if (booting || !state) {
		return (
			<div className="boot">
				<div className="spinner" />
				<div className="muted">{error || "Starting the calculation engine…"}</div>
			</div>
		);
	}

	if (!loaded) {
		return (
			<Shell version={update?.current} banner={updateBar}>
				<Welcome
					classes={state.classes}
					busy={busy}
					error={error}
					onImport={(code) => apply(api.importBuild(code))}
					onNew={(className) => apply(api.newBuild(className))}
					onExample={() => apply(api.loadExample())}
				/>
			</Shell>
		);
	}

	const selectedSlot = state.slots.find((s) => s.slot === selected);
	const title = state.ascendancy || state.className || "Character";

	return (
		<Shell
			version={update?.current}
			banner={updateBar}
			actions={
				<>
					<button
						className="ghost-btn"
						onClick={async () => {
							const code = await api.exportCode();
							await navigator.clipboard?.writeText(code);
							setCopied(true);
							setTimeout(() => setCopied(false), 2000);
						}}
						title="Copy a build code you can paste into Path of Building or share"
					>
						{copied ? <LuCheck /> : <LuCopy />} {copied ? "Copied" : "Copy build code"}
					</button>
					<button
						className="ghost-btn"
						onClick={() => {
							save(SAVE_KEY, null);
							setLoaded(false);
							setCheck(undefined);
							setSelected(undefined);
						}}
					>
						<LuRotateCcw /> Change build
					</button>
				</>
			}
		>
			<section className="build-head">
				<div className="build-id">
					<div className="class-badge">{title.slice(0, 2)}</div>
					<div>
						<div className="build-title">
							{title} <span className="muted">Level {state.level}</span>
						</div>
						{state.skills.length > 0 && (
							<label className="skill-select">
								<LuSwords />
								<select value={state.mainSkill} onChange={(e) => apply(api.setMainSkill(Number(e.target.value)))} aria-label="Main skill">
									{state.skills.map((s) => (
										<option key={s.index} value={s.index}>
											{s.label}
										</option>
									))}
								</select>
							</label>
						)}
					</div>
				</div>
				<div className="filters">
					<Pills label="Fighting" options={state.fights} value={state.fight} onChange={(f) => apply(api.setFight(f))} />
					<Pills
						label="I want"
						options={state.goals}
						value={state.goal}
						onChange={(g) => {
							apply(api.setGoal(g), false);
							setCheck(undefined);
						}}
					/>
				</div>
			</section>
			{error && <div className="error-box">{error}</div>}
			{check && (
				<CompareCard
					check={check}
					onEquip={async (raw, slot) => {
						await apply(api.equip(raw, slot));
						setCheck(undefined);
					}}
					onClose={() => setCheck(undefined)}
				/>
			)}
			<div className={`main-grid ${busy ? "is-busy" : ""}`}>
				<GearBoard state={state} selected={selected} onSelect={(s) => setSelected(s === selected ? undefined : s)} onFind={setFinder} />
				<div className="side-col">
					<ItemCheckPanel busy={checking} error={checkError} hasResult={!!check} onCheck={runCheck} />
					{selectedSlot && (
						<SlotDetail
							slot={selectedSlot}
							onFind={() => setFinder(selectedSlot.slot)}
							onRemove={() => apply(api.unequip(selectedSlot.slot))}
							onClose={() => setSelected(undefined)}
						/>
					)}
					<StatsPanel state={state} onProgress={(p) => apply(api.setProgress(p))} onQuestResists={(on) => apply(api.setQuestResists(on))} />
				</div>
			</div>
			{finder && (
				<FindUpgrade
					state={state}
					initialSlot={finder}
					onClose={() => setFinder(undefined)}
					onCheck={(raw) => {
						setFinder(undefined);
						runCheck(raw);
					}}
				/>
			)}
		</Shell>
	);
}

function UpdateBar({ update, status, onInstall }: { update?: UpdateInfo; status?: string; onInstall: () => void }) {
	if (!update?.available) return null;
	return (
		<div className="update-bar" role="status">
			<LuDownload />
			<span>
				<strong>PoB2 Simple {update.version}</strong> is ready. {status || "It takes about a minute and keeps your build."}
			</span>
			{!status && (
				<button className="primary-btn" onClick={onInstall}>
					Update now
				</button>
			)}
		</div>
	);
}

function Shell({ children, actions, version, banner }: { children: React.ReactNode; actions?: React.ReactNode; version?: string; banner?: React.ReactNode }) {
	return (
		<div className="app">
			<header className="topbar">
				<div className="brand">
					<span className="brand-mark">P</span>
					<span className="brand-name">
						PoB2 <span className="gold">Simple</span>
					</span>
					{version && <span className="version">{/^\d/.test(version) ? `v${version}` : version}</span>}
				</div>
				<nav className="tabs">
					<span className="tab active">Gear</span>
				</nav>
				<div className="topbar-actions">{actions}</div>
			</header>
			{banner}
			<main className="content">{children}</main>
			<footer className="footer">
				Calculations by Path of Building Community. This product isn't affiliated with or endorsed by Grinding Gear Games in any way.
			</footer>
		</div>
	);
}
