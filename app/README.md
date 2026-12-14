# PoB2 Simple (desktop app)

A new front end for Path of Building PoE2, designed for players who just want to know
whether an item is better and where to find an upgrade.

- **Engine:** Path of Building's own Lua calculations, unchanged, running headless
  (`engine/engine.lua`). Upstream PoB updates keep flowing in.
- **UI:** React + TypeScript (`ui/`), dark navy and gold, laid out like a tier list.
- **Shell:** Tauri 2 (Rust, `src-tauri/`). It runs the engine as a child process, decodes
  build codes, makes trade-site requests and opens links. No bundled browser, so the installer stays small.

```
UI (React)  ──invoke──▶  Rust shell  ──JSON lines──▶  LuaJIT + PoB src (engine.lua)
                              └──HTTPS──▶  pathofexile.com trade API, pobb.in
```

## What it does

1. **Bring in a build:** paste a build code or pobb.in link, or start an empty character.
2. **Gear tier list:** every slot scored by how much it contributes. "Shop first" is the empty
   or weakest slot.
3. **Is this item better?** Press Ctrl+V anywhere with an item copied from the game. You get
   Upgrade, Sidegrade or Downgrade, damage and survivability changes, and warnings about
   resistances, attributes or Spirit.
4. **Find me an upgrade:** pick a slot, a goal, a budget and up to three must-have stats with
   minimums. You get a weighted trade search link. When the trade site allows it, you also get
   the top listings, each rated for your build.

## Develop

Requirements: Node 22, LuaJIT 2.1 and the [lua-utf8](https://github.com/starwing/luautf8)
module. Add Rust and the Tauri prerequisites if you want to build the desktop app.

```sh
cd app
npm install
npm run build:ui
LUAJIT=/path/to/luajit LUA_CPATH="/path/to/luautf8/?.so;;" node dev/server.mjs
# open http://localhost:5174 in a browser. The dev server stands in for the Rust shell.
```

Tests:

```sh
LUAJIT=... LUA_CPATH=... npm test        # engine protocol tests against real PoB
node test/screens.mjs /tmp/shots         # screenshots of every screen (needs the dev server)
```

Desktop build (Windows): put `luajit.exe`, `lua51.dll` and `lua-utf8.dll` in
`src-tauri/luajit/`, then run `npx tauri build`. GitHub Actions does all of this on every push
to the `app` branch; see `.github/workflows/simple-app.yml`. A tag like `app-v0.1.0`
publishes the installer as a pre-release.

## Engine protocol

One JSON object per line. `{"id":1,"method":"checkItem","params":{"raw":"..."}}` gets the
reply `{"id":1,"result":{...}}` or `{"id":1,"error":"..."}`. Methods: `newBuild`, `loadXml`,
`loadCharacter`, `getState`, `checkItem`, `equipItem`, `unequip`, `setFight`, `setGoal`,
`setMainSkill`, `requiredStats`, `tradeQuery`, `rateTradeResults`, `exportXml`.
