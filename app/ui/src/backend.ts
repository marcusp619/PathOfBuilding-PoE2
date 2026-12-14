// Talks to the app shell: Tauri (Rust) in the desktop app, or the Node dev bridge in a browser.
import type { BuildState, ItemCheck, RatedListing, RequiredStat } from "./types";

declare global {
	interface Window {
		__TAURI__?: { core: { invoke: (cmd: string, args?: Record<string, unknown>) => Promise<unknown> } };
	}
}

async function shell<T>(command: string, args: Record<string, unknown>): Promise<T> {
	const tauri = window.__TAURI__;
	if (tauri) {
		// Rust commands return the value or reject with an error string
		return (await tauri.core.invoke(command, args)) as T;
	}
	const response = await fetch(`/api/${command}`, {
		method: "POST",
		headers: { "content-type": "application/json" },
		body: JSON.stringify(args),
	});
	const payload = await response.json();
	if (payload.error) throw new Error(payload.error);
	return payload.result as T;
}

// Open a web page in the user's browser
export async function openExternal(url: string) {
	if (window.__TAURI__) {
		await shell("open_url", { url });
	} else {
		window.open(url, "_blank", "noopener");
	}
}

export function engine<T>(method: string, params: Record<string, unknown> = {}): Promise<T> {
	return shell<T>("engine", { method, params });
}

interface HttpResponse {
	status: number;
	body: string;
}
function http(request: { method?: string; url: string; body?: string; headers?: Record<string, string> }) {
	return shell<HttpResponse>("http", request);
}

const TRADE = "https://www.pathofexile.com";

export interface UpdateInfo {
	available: boolean;
	current: string;
	version?: string;
	notes?: string;
	page?: string;
	download?: string;
}

export const api = {
	state: () => engine<BuildState>("getState"),
	newBuild: (className?: string) => engine<BuildState>("newBuild", { className }),
	loadExample: () => engine<BuildState>("loadExample"),
	checkItem: (raw: string, goal: string) => engine<ItemCheck>("checkItem", { raw, goal }),
	equip: (raw: string, slot: string) => engine<BuildState>("equipItem", { raw, slot }),
	unequip: (slot: string) => engine<BuildState>("unequip", { slot }),
	setFight: (fight: string) => engine<BuildState>("setFight", { fight }),
	setGoal: (goal: string) => engine<BuildState>("setGoal", { goal }),
	setMainSkill: (index: number) => engine<BuildState>("setMainSkill", { index }),
	requiredStats: (slot: string) => engine<RequiredStat[]>("requiredStats", { slot }),
	checkUpdate: () => shell<UpdateInfo>("check_update", {}),
	// Downloads the new installer and starts it; the app closes itself
	installUpdate: (url: string) => shell<void>("install_update", { url }),

	// A build code, or a pobb.in / poe.ninja link to one
	async importBuild(input: string): Promise<BuildState> {
		let code = input.trim();
		const pobbin = code.match(/pobb\.in\/(?:pob\/)?([\w-]+)/);
		if (pobbin) {
			const res = await http({ url: `https://pobb.in/${pobbin[1]}/raw` });
			if (res.status !== 200) throw new Error("Couldn't download that pobb.in build. Check the link.");
			code = res.body.trim();
		} else if (/^https?:\/\//.test(code)) {
			throw new Error("Links from pobb.in work directly. For other sites, copy the build code (the long text) instead.");
		}
		let xml: string;
		try {
			xml = (await shell<{ xml: string }>("decode", { code })).xml;
		} catch {
			throw new Error("That doesn't look like a build code. In Path of Building or on a guide site, use Export / Copy code and paste it here.");
		}
		return engine<BuildState>("loadXml", { xml, name: "Imported build" });
	},

	async exportCode(): Promise<string> {
		const { xml } = await engine<{ xml: string }>("exportXml");
		return (await shell<{ code: string }>("encode", { xml })).code;
	},

	async tradeSearch(opts: {
		slot: string;
		goal: string;
		budget?: number;
		currency?: string;
		required: RequiredStat[];
		league: string;
	}) {
		const { query } = await engine<{ query: unknown }>("tradeQuery", opts);
		const league = encodeURIComponent(opts.league).replace(/%20/g, "+");
		const packed = (await shell<{ value: string }>("gzip", { text: JSON.stringify(query) })).value;
		return { query, link: `${TRADE}/trade2/search/poe2/${league}/${packed}` };
	},

	// Ask the trade API for the top listings and rate each one against the build.
	// Works without signing in for light use; the trade site may refuse when busy.
	async tradeResults(opts: { query: unknown; league: string; slot: string; goal: string }): Promise<RatedListing[]> {
		const league = encodeURIComponent(opts.league);
		const search = await http({
			method: "POST",
			url: `${TRADE}/api/trade2/search/poe2/${league}`,
			headers: { "content-type": "application/json" },
			body: JSON.stringify({ query: opts.query, sort: { "statgroup.0": "desc" } }),
		});
		if (search.status === 429) throw new Error("The trade site is busy. Wait a minute, or open the search on the trade site.");
		if (search.status !== 200) throw new Error(`The trade site said no (${search.status}). Open the search on the trade site instead.`);
		const found = JSON.parse(search.body) as { id: string; result: string[] };
		if (!found.result?.length) return [];
		const hashes = found.result.slice(0, 10).join(",");
		const fetched = await http({ url: `${TRADE}/api/trade2/fetch/${hashes}?query=${found.id}` });
		if (fetched.status !== 200) throw new Error(`Couldn't load the listings (${fetched.status}).`);
		const { items } = await engine<{ items: RatedListing[] }>("rateTradeResults", {
			json: fetched.body,
			slot: opts.slot,
			goal: opts.goal,
		});
		return items;
	},
};
