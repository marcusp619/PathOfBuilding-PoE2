import React, { useState } from "react";
import { LuClipboardPaste } from "react-icons/lu";

interface Props {
	busy: boolean;
	error?: string;
	hasResult: boolean;
	onCheck: (raw: string) => void;
}

// Where you paste an item. The result appears full-width above your gear.
export function ItemCheckPanel({ busy, error, hasResult, onCheck }: Props) {
	const [text, setText] = useState("");
	return (
		<section className="card item-check">
			<header className="card-head">
				<h2>Is this item better?</h2>
			</header>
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
				placeholder={hasResult ? "Paste another item to compare" : "…or paste the item text here"}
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
			{busy && <div className="muted pad">Calculating…</div>}
			{error && <div className="error-box">{error}</div>}
		</section>
	);
}
