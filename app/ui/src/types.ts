export type Verdict = "UPGRADE" | "SIDEGRADE" | "DOWNGRADE";
export type SlotStatus = "EMPTY" | "WEAK" | "OK";
export type Rarity = "NORMAL" | "MAGIC" | "RARE" | "UNIQUE" | "RELIC";

export interface ModLine {
	text: string;
	kind: "enchant" | "rune" | "implicit" | "explicit";
	unsupported?: boolean;
	crafted?: boolean;
}

export interface Item {
	id?: number;
	title: string;
	base: string;
	name: string;
	rarity: Rarity;
	type?: string;
	corrupted?: boolean;
	mods: ModLine[];
	unsupported: number;
	raw: string;
}

export interface GearSlot {
	slot: string;
	item?: Item;
	status: SlotStatus;
	damagePct?: number;
	survivalPct?: number;
	tips: string[];
}

export interface Stat {
	key: string;
	label: string;
	value: number;
	fmt: "int" | "2f" | "pct1" | "pctSigned";
	group: "offence" | "defence";
	color?: "life" | "es" | "mana";
	warn?: boolean;
}

export interface ResistSources {
	gear: number;
	tree: number;
	quest: number;
	penalty: number;
	other: number;
}

export interface Resistance {
	key: string;
	label: string;
	value: number;
	max: number;
	total?: number;
	sources?: ResistSources;
	capped: boolean;
	negative: boolean;
}

export interface Attribute {
	key: string;
	label: string;
	value: number;
	required: number;
	unmet: boolean;
}

export interface Choice {
	id: string;
	label: string;
}

export interface BuildState {
	name: string;
	classes: string[];
	className?: string;
	ascendancy?: string;
	level: number;
	skills: { index: number; label: string }[];
	mainSkill: number;
	fight: string;
	fights: Choice[];
	goal: string;
	goals: Choice[];
	stats: Stat[];
	damageHint?: string;
	progress: string;
	progressList: { id: string; label: string; penalty: number }[];
	questResists: boolean;
	resistances: Resistance[];
	attributes: Attribute[];
	warnings: string[];
	slots: GearSlot[];
	extras: { slot: string; item?: Item }[];
	shopFirst?: string;
	league?: string;
}

export interface SlotResult {
	slot: string;
	replaces?: string;
	verdict: Verdict;
	score: number;
	damagePct?: number;
	survivalPct?: number;
	warnings: string[];
}

export interface LineImpact {
	text: string;
	kind: ModLine["kind"];
	unsupported?: boolean;
	damage?: number;
	survival?: number;
	score: number;
}

export interface ItemCheck {
	item: Item;
	results: SlotResult[];
	best?: SlotResult;
	current?: Item;
	why?: LineImpact[];
}

export interface RequiredStat {
	id: string;
	label: string;
	min?: number;
}

export interface RatedListing {
	index: number;
	id?: string;
	price: { amount?: number; currency?: string };
	icon?: string;
	seller?: string;
	whisper?: string;
	item?: Item;
	result?: SlotResult;
	error?: string;
}
