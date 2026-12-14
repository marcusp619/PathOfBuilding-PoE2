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

export interface TradeResults {
	items: RatedListing[];
	// 0 = the full weighted search; 1-3 = the simpler searches used without a sign-in
	tier: number;
	// The search the listings came from, on the trade site
	searchLink: string;
}

function leagueSlug(league: string) {
	return encodeURIComponent(league).replace(/%20/g, "+");
}

// Trade site links carry the query gzipped and base64url encoded
async function tradeLink(league: string, query: unknown) {
	const packed = (await shell<{ value: string }>("gzip", { text: JSON.stringify(query) })).value;
	return `${TRADE}/trade2/search/poe2/${leagueSlug(league)}/${packed}`;
}

function tradeError(res: HttpResponse) {
	try {
		const message = JSON.parse(res.body)?.error?.message;
		if (message) return `The trade site said: ${message.replace(/\n/g, " ")}`;
	} catch {
		/* not JSON */
	}
	return `The trade site said no (${res.status}).`;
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
	setProgress: (progress: string) => engine<BuildState>("setProgress", { progress }),
	setQuestResists: (on: boolean) => engine<BuildState>("setQuestResists", { on }),

	// Current trade leagues, challenge league first
	async leagues(): Promise<string[]> {
		const res = await http({ url: `${TRADE}/api/trade2/data/leagues` });
		if (res.status !== 200) throw new Error(`leagues ${res.status}`);
		const list = (JSON.parse(res.body).result as { id: string; realm: string }[]).filter((l) => l.realm === "poe2").map((l) => l.id);
		const rank = (id: string) => (id === "Standard" ? 2 : id === "Hardcore" ? 3 : /^(HC|Hardcore|SSF)/i.test(id) ? 1 : 0);
		return list.sort((a, b) => rank(a) - rank(b));
	},
	setMainSkill: (index: number) => engine<BuildState>("setMainSkill", { index }),
	requiredStats: (slot: string) => engine<RequiredStat[]>("requiredStats", { slot }),
	checkUpdate: () => shell<UpdateInfo>("check_update", {}),
	// Downloads the new installer and starts it; the app closes itself
	installUpdate: (url: string) => shell<void>("install_update", { url }),

	// A build code, or a pobb.in link to one
	async importBuild(input: string): Promise<BuildState> {
		let code = input.trim();
		const pobbin = code.match(/pobb\.in\/(?:pob\/)?([\w-]+)/);
		if (pobbin) {
			const res = await http({ url: `https://pobb.in/${pobbin[1]}/raw` });
			if (res.status !== 200) throw new Error("Couldn't download that pobb.in build. Check the link.");
			code = res.body.trim();
		} else if (/poe\.ninja\//.test(code)) {
			throw new Error("poe.ninja links can't be loaded directly. Open your character on poe.ninja and copy the text in the \"Import Code for Path of Building\" box instead.");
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
		const { query, simpleQueries } = await engine<{ query: unknown; simpleQueries: unknown[] }>("tradeQuery", opts);
		return { query, simpleQueries, link: await tradeLink(opts.league, query) };
	},

	// Ask the trade API for listings and rate each one against the build.
	// The weighted search needs a signed-in account. Without one we try simpler searches, strictest first,
	// until one finds enough items, then rank those ourselves.
	async tradeResults(opts: { query: unknown; simpleQueries: unknown[]; league: string; slot: string; goal: string }): Promise<TradeResults> {
		const searchUrl = `${TRADE}/api/trade2/search/poe2/${encodeURIComponent(opts.league)}`;
		const post = (query: unknown, sort: unknown) =>
			http({ method: "POST", url: searchUrl, headers: { "content-type": "application/json" }, body: JSON.stringify({ query, sort }) });
		let search = await post(opts.query, { "statgroup.0": "desc" });
		let tier = 0;
		if (search.status === 400 && /too complex|Logging in/i.test(search.body)) {
			for (let i = 0; i < opts.simpleQueries.length; i++) {
				tier = i + 1;
				search = await post(opts.simpleQueries[i], { price: "asc" });
				if (search.status !== 200) break;
				const total = (JSON.parse(search.body) as { total?: number }).total ?? 0;
				if (total >= 5 || i === opts.simpleQueries.length - 1) break;
			}
		}
		if (search.status === 429) throw new Error("The trade site is busy right now. Wait a minute and try again.");
		if (search.status !== 200) throw new Error(tradeError(search));
		const found = JSON.parse(search.body) as { id: string; result: string[] };
		const searchLink = `${TRADE}/trade2/search/poe2/${leagueSlug(opts.league)}/${found.id}`;
		if (!found.result?.length) return { items: [], tier, searchLink };
		const take = found.result.slice(0, tier ? 20 : 10);
		const items: RatedListing[] = [];
		for (let i = 0; i < take.length; i += 10) {
			const fetched = await http({ url: `${TRADE}/api/trade2/fetch/${take.slice(i, i + 10).join(",")}?query=${found.id}` });
			if (fetched.status !== 200) break;
			const rated = await engine<{ items: RatedListing[] }>("rateTradeResults", { json: fetched.body, slot: opts.slot, goal: opts.goal });
			items.push(...rated.items);
		}
		// Best for the build first
		items.sort((a, b) => (b.result?.score ?? -1e9) - (a.result?.score ?? -1e9));
		return { items: items.slice(0, 10), tier, searchLink };
	},

	// A trade site search that finds one listing: same base (or unique name), same seller
	async itemLink(league: string, listing: RatedListing): Promise<string | undefined> {
		if (!listing.item || !listing.seller) return undefined;
		const unique = listing.item.rarity === "UNIQUE" || listing.item.rarity === "RELIC";
		const query: Record<string, unknown> = {
			status: { option: "securable" },
			type: listing.item.base,
			filters: { trade_filters: { filters: { account: { input: listing.seller } } } },
		};
		if (unique) query.name = listing.item.title;
		return tradeLink(league, query);
	},
};
