import React, { useState } from "react";
import { LuFileInput, LuUserPlus, LuShirt, LuClipboardPaste, LuSearch, LuSparkles } from "react-icons/lu";
import { Pills } from "./Pills";

interface Props {
	classes: string[];
	busy: boolean;
	error?: string;
	onImport: (code: string) => void;
	onNew: (className: string) => void;
	onExample: () => void;
}

export function Welcome({ classes, busy, error, onImport, onNew, onExample }: Props) {
	const [code, setCode] = useState("");
	const [className, setClassName] = useState(classes[0] || "");
	return (
		<div className="welcome">
			<div className="hero">
				<div className="eyebrow">Path of Exile 2</div>
				<h1>
					Is this item better? <span className="gold">Find out in one paste.</span>
				</h1>
				<p className="muted">
					The same calculations as Path of Building, without the 400 buttons. Bring in your build, paste an item, get a straight answer.
				</p>
				<div className="hero-cta">
					<button className="secondary-btn big" onClick={onExample} disabled={busy}>
						<LuSparkles /> Try it with an example character
					</button>
					<span className="muted small">No build code needed. Switch to your own any time.</span>
				</div>
			</div>

			<div className="how">
				<Step icon={<LuFileInput />} n={1} title="Bring in your build" text="Paste a build code from Path of Building, poe.ninja or a guide." />
				<Step icon={<LuClipboardPaste />} n={2} title="Paste an item" text="Hover it in game, Ctrl+C, then Ctrl+V here. You get Upgrade, Sidegrade or Downgrade." />
				<Step icon={<LuSearch />} n={3} title="Find an upgrade" text="Pick a slot and a budget. We search the trade site for the best value for your build." />
			</div>

			<div className="welcome-grid">
				<section className="card">
					<header className="card-head">
						<h2>
							<LuFileInput /> Paste a build
						</h2>
					</header>
					<textarea
						className="paste-box tall"
						placeholder="Paste a build code or a pobb.in link"
						value={code}
						onChange={(e) => setCode(e.target.value)}
						rows={5}
					/>
					{error && <div className="error-box">{error}</div>}
					<div className="btn-row">
						<button className="primary-btn big" disabled={!code.trim() || busy} onClick={() => onImport(code)}>
							{busy ? "Loading…" : "Load build"}
						</button>
					</div>
					<p className="muted small">
						Where to get one: in Path of Building use Import/Export → Generate code. On poe.ninja, open a character and choose Export to Path of Building.
					</p>
				</section>
				<section className="card">
					<header className="card-head">
						<h2>
							<LuUserPlus /> Start fresh
						</h2>
					</header>
					<p className="muted">Just want to check items for a new character? Pick a class.</p>
					<Pills options={classes.map((c) => ({ id: c, label: c }))} value={className} onChange={setClassName} />
					<div className="btn-row">
						<button className="secondary-btn big" disabled={!className || busy} onClick={() => onNew(className)}>
							<LuShirt /> Start with an empty {className}
						</button>
					</div>
				</section>
			</div>
		</div>
	);
}

function Step({ icon, n, title, text }: { icon: React.ReactNode; n: number; title: string; text: string }) {
	return (
		<div className="how-step">
			<div className="how-icon">{icon}</div>
			<div>
				<div className="how-title">
					<span className="gold">{n}.</span> {title}
				</div>
				<div className="muted small">{text}</div>
			</div>
		</div>
	);
}
