# PoB2 Simple

**Is this item better? Find out in one paste.**
A beginner-friendly desktop app for Path of Exile 2 gear decisions. It tells you in plain words whether an item is an upgrade, which gear slot to fix first, and finds upgrades on the trade site for your build.
The calculations come from [Path of Building 2 Community](https://github.com/PathOfBuildingCommunity/PathOfBuilding-PoE2) and are unchanged. This app only replaces the screens.

> This is a test build for friends. Thanks for trying it! Your feedback decides what changes next.

![Start screen](docs/screenshots/welcome.png)

## Install (Windows 10 or 11)

1. Download **`PoB2.Simple_x.y.z_x64-setup.exe`** from the [Releases page](https://github.com/marcusp619/PathOfBuilding-PoE2/releases).
2. Run it. Windows may show **"Windows protected your PC"** because the app isn't signed yet. Click **More info**, then **Run anyway**.
3. Open **PoB2 Simple** from the Start menu.

No Path of Building install is needed. Everything is included.

**Updates:** when a new version is out, a bar at the top of the app says so. Click **Update now** and the installer runs for you. Your build is kept. (Version 0.1.0 doesn't have this yet. If you have it, download the new installer once by hand.)

## How to use it

**1. Bring in your build.** Paste a build code, or a pobb.in link. **Where do I get a build code?** on the start screen walks you through it:
in Path of Building, *Import/Export Build → Generate → Copy*; on poe.ninja, open your character and copy the *Import Code for Path of Building* box.
No build handy? Click **Try it with an example character** to play with a ready-made Sorceress, or pick a class under **Start fresh**.

**2. Check your gear.** Your gear is sorted like a tier list:
**1 Shop first** (empty or your weakest slot), **2 Upgrade next**, **3 Doing fine**.
Each card shows how much damage and survivability that item gives you. Click a card to see what to look for on that slot.

![Gear screen](docs/screenshots/gear.png)

**3. Is this item better?** In game, hover an item and press **Ctrl+C**. Come back and press **Ctrl+V** anywhere.
You get **Upgrade**, **Sidegrade** or **Downgrade**, the change in damage and survivability, and a warning if a resistance drops or you'd miss an attribute requirement.
The new item sits next to the one it replaces, with differences highlighted: green for new or higher lines, red for lower lines or ones you'd lose. **Why** shows what each line is worth to your build, biggest first, so you learn which stats matter for you. Click **Equip** to try it on.

![Item check](docs/screenshots/item-check.png)

**4. Find me an upgrade.** Pick a slot, what you want more of (*Balanced*, *More damage*, *Tankier*, *Fix resists*), a budget, the league, and up to three **must-have stats** with minimums (for example "+60 total maximum Life").
We weigh every stat against your build and build a search for the official trade site, best value first. The top listings also appear right in the app, each rated **Upgrade / Sidegrade / Downgrade** for your build. Without a Path of Exile sign-in the trade site only allows simpler searches, so the in-app list shows the cheapest items with your most useful stats (or just your must-haves, if nothing has both), ranked by how much they help you.
**Find this item on the trade site** under a listing opens that exact item so you can buy it. **See these listings on the trade site** opens the same search the list came from, and **Full weighted search** opens the best-value search (the trade site may ask you to sign in for that one).

![Find me an upgrade](docs/screenshots/find-upgrade.png)

**Resistances:** the game lowers your elemental resistances as you go: −10% for each of Acts 2–4, then −40% to −60% through the interludes and endgame. Set **Where are you?** under *Your character* to match where you're playing, and each resistance shows where it comes from (gear, passives, quest rewards, act penalty).
Quest rewards (+10% cold in Act 1, lightning in Act 2, fire in Act 3) are counted up to your act. Untick **Count resistance quest rewards** if you skipped them.

**Also:** set **Fighting** to *Maps*, *Boss*, *Pinnacle* or *Uber* so the numbers match what you're fighting. **Copy build code** gives you a code to paste back into Path of Building or share.

## Tell me how it went

Send me a message with:

- How long steps 1, 3 and 4 took.
- The most confusing moment, in your own words.
- A screenshot of anything that looks wrong or cut off.

## Good to know

- The damage and defence numbers are the same as Path of Building's.
- Item pictures come from [RePoE](https://repoe-fork.github.io/), loaded from the internet.
- This product isn't affiliated with or endorsed by Grinding Gear Games in any way.
- Your build is remembered between sessions. **Change build** starts over.
- If damage shows close to 0, the app tells you why (usually the build code had no skills).
- The version number is next to the logo. Please include it when you report a problem.
- Not in this version yet: signing in with your Path of Exile account to import a character (paste a build code instead), and the passive tree.
- Windows only for now.

## For developers

The app lives in [`app/`](app/): React + TypeScript UI, a Tauri (Rust) shell, and PoB's Lua engine running headless behind a small JSON bridge. See [app/README.md](app/README.md) to run it locally. Every push to `main` runs the engine tests and builds the Windows installer ([workflow](.github/workflows/simple-app.yml)). Tag a commit `app-vX.Y.Z` to publish it on the Releases page.

<details>
<summary>Older version: Simple mode inside Path of Building</summary>

The first version of this project changed Path of Building itself (a "Simple view" with the same verdicts). It still works but won't get new features.

### Install (Windows, about 3 minutes)

1. Download the official **portable** Path of Building for PoE2 (the `.zip`, not the installer) from the
   [Path of Building 2 releases page](https://github.com/PathOfBuildingCommunity/PathOfBuilding-PoE2/releases).
2. Unzip it into a new folder, for example `C:\Games\PoB2-Simple`.
3. Download **[PoB2-SimpleMode-patch.zip](https://github.com/marcusp619/PathOfBuilding-PoE2/raw/main/tester/PoB2-SimpleMode-patch.zip)**
   and unzip it into that same folder. Choose **Replace** when Windows asks.
4. Run `Path of Building-PoE2.exe`. If a small "Update available" message appears in the bottom-left, click it and let it restart.

That's it. New fixes arrive automatically through that same update message.

### What to try

1. **Get your character in:** click **Bring in my character** and sign in with your Path of Exile account, or **Paste a build from a guide** (copy the build code or pobb.in / pob.codes link first).
2. **Follow the "What's next" checklist** in the side bar. **Show me around** replays a quick tour of the Gear screen.
3. **Pick what you're fighting** in the side bar: **Fighting: Maps / Boss / Pinnacle**.
4. **Is this item better?** In game, hover an item and press **Ctrl+C**. In Path of Building open **Gear** and press **Ctrl+V**.
   The item card says **Upgrade**, **Sidegrade** or **Downgrade**, shows the Damage and Survivability change, and warns you if a resistance drops or you'd miss a requirement.
5. **Which slot should I fix?** On the Gear screen, the coloured square next to each slot means red = empty, orange = one of your weakest items, green = fine.
   Hover a slot to see what to look for. **Shop first** names the slot to upgrade first.
6. **Find me an upgrade:** pick a slot, what you want more of, and a budget. Results open in the Trader, best value first, each marked Upgrade, Sidegrade or Downgrade.
   Sign in under Import to see results inside Path of Building; otherwise you get a link to the trade site.
7. **Want every tab and number?** Click **Advanced view**. Click **Simple view** to go back.

### Tell me how it went

Send me a message with:

- How long steps 1, 4 and 6 took.
- The most confusing moment, in your own words.
- A screenshot of anything that looks wrong or cut off.

### Good to know

- Builds you make here open in the normal Path of Building and the other way round.
- Simple mode only changes what you see. The damage and defence numbers are the same as normal Path of Building.
- Windows only for now.

</details>

---

# About Path of Building 2 Community

## Welcome to Path of Building 2, an offline build planner for Path of Exile 2!

<p float="middle">
  <img alt="Tree tab" src="https://github.com/user-attachments/assets/225bf25f-1ac4-4639-b280-565a24d2a2fc" width="48%" />
  <img alt="Items tab" src="https://github.com/user-attachments/assets/de8e6dc0-1e1a-46c5-b8a4-18877e67d48d" width="48%" />
</p>

## Download
Head over to the [Releases](https://github.com/PathOfBuildingCommunity/PathOfBuilding-PoE2/releases) page to download the install wizard or portable zip.

## Features
* Comprehensive offence + defence calculations:
  * Calculate your skill DPS, damage over time, life/mana/ES totals and much more!
  * Can factor in auras, buffs, charges, curses, monster resistances and more, to estimate your effective DPS
  * Also calculates life/mana reservations
  * Shows a summary of character stats in the side bar, as well as a detailed calculations breakdown tab which can show you how the stats were derived
  * Supports all skills and support gems, and most passives and item modifiers
    * Throughout the program, supported modifiers will show in blue and unsupported ones in red
  * Full support for minions
  * Support for party play and support builds
* Passive skill tree planner:
  * Support for jewels including most radius/conversion and timeless jewels
  * Features alternate path tracing (mouse over a sequence of nodes while holding shift, then click to allocate them all)
  * Fully integrated with the offence/defence calculations; see exactly how each node will affect your character!
  * Can import PathOfExile.com and PoEPlanner.com passive tree links; links shortened with PoEURL.com also work
* Skill planner:
  * Add any number of main or supporting skills to your build
  * Supporting skills (auras, curses, buffs) can be toggled on and off
  * Automatically applies Socketed Gem modifiers from the item a skill is socketed into
  * Automatically applies support gems granted by items
* Item planner:
  * Add items from in game by copying and pasting them straight into the program!
  * Automatically adds quality to non-corrupted items
  * Search the trade site for the most impactful items
  * Fully integrated with the offence/defence calculations; see exactly how much of an upgrade a given item is!
  * Contains a searchable database of all uniques that are currently in game (and some that aren't yet!)
    * You can choose the modifier rolls when you add a unique to your build
    * Includes all league-specific items and legacy variants
  * Features an item crafting system:
    * You can select from any of the game's base item types
    * You can select prefix/suffix modifiers from lists
    * Custom modifiers can be added, with Master and Essence modifiers available
  * Also contains a database of rare item templates:
    * Allows you to create rare items for your build to approximate the gear you will be using
    * Choose which modifiers appear on each item, and the rolls for each modifier, to suit your needs
    * Has templates that should cover the majority of builds
* Other features:
  * You can import passive tree, items, and skills from existing characters
  * Share builds with other users by generating a share code
  * Automatic updating; most updates will only take a couple of seconds to apply

## Changelog
You can find the full version history [here](CHANGELOG.md).

## Contribute
You can find instructions on how to contribute code and bug reports [here](CONTRIBUTING.md).

## Licence
[MIT](https://opensource.org/licenses/MIT)

For 3rd-party licences, see [LICENSE](LICENSE.md).
The licencing information is considered to be part of the documentation.
