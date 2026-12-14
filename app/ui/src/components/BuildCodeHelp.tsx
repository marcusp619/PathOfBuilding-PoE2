import React, { useState } from "react";
import { LuCircleHelp } from "react-icons/lu";
import { Pills } from "./Pills";

type Source = "pob" | "ninja" | "guide";

const sources: { id: Source; label: string }[] = [
	{ id: "pob", label: "Path of Building" },
	{ id: "ninja", label: "poe.ninja" },
	{ id: "guide", label: "A build guide" },
];

// Short, concrete steps for getting a build code from the places players already use
export function BuildCodeHelp() {
	const [open, setOpen] = useState(false);
	const [source, setSource] = useState<Source>("pob");
	return (
		<div className="code-help">
			<button className="link-btn" onClick={() => setOpen(!open)} aria-expanded={open}>
				<LuCircleHelp /> Where do I get a build code?
			</button>
			{open && (
				<div className="code-help-body">
					<Pills size="sm" options={sources} value={source} onChange={setSource} />
					{source === "pob" && (
						<ol className="steps">
							<li>Open your build in Path of Building (PoE2).</li>
							<li>
								Click <b>Import/Export Build</b> at the top left.
							</li>
							<li>
								Under Export, click <b>Generate</b>, then <b>Copy</b>.
							</li>
							<li>Paste it in the box above.</li>
						</ol>
					)}
					{source === "ninja" && (
						<ol className="steps">
							<li>
								On <b>poe.ninja → Builds</b>, search for your character name. (Your Path of Exile profile needs to be public, and the
								character has to be in a league poe.ninja tracks.)
							</li>
							<li>Open your character.</li>
							<li>
								Copy the text in the <b>Import Code for Path of Building</b> box.
							</li>
							<li>Paste it in the box above.</li>
						</ol>
					)}
					{source === "guide" && (
						<ol className="steps">
							<li>
								Most guides link a <b>pobb.in</b> page or show a Path of Building code.
							</li>
							<li>For pobb.in, copy the page address (or the code on the page).</li>
							<li>Paste it in the box above.</li>
						</ol>
					)}
					<p className="muted small">
						Tip: on poe.ninja, <b>Copy Path of Building item code</b> next to any item gives you text you can Ctrl+V here to
						check that item against your build.
					</p>
				</div>
			)}
		</div>
	);
}
