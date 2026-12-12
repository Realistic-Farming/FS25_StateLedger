# FS25_StateLedger

**Version:** 1.0.0.0
**Author:** TisonK

The disk I/O bedrock of the Realistic Farming mod ecosystem. StateLedger is mod 1 in the load order: it collapses every companion mod's savegame data into one atomic XML write and one atomic load. Without it, each mod writes its own file in one save window, and a crash or force-quit mid-window can corrupt the later files and lose progression permanently. StateLedger removes that failure mode by batching everything into a single file.

There are no settings and nothing to configure. Install it, keep it loaded, and let the companion mods use it.

## How companion mods use it

Read the handle from the mission, not from a bare global. `g_stateLedger` is set only inside StateLedger's own mod environment, so it is nil in your mod. `g_currentMission.stateLedger` is shared by every mod and exists from `Mission00.load` until the mission is deleted. Register when the handle is there, and try again on a later frame if it is not (the `Mission00.load` appends run in mod order):

```lua
local ledger = g_currentMission ~= nil and g_currentMission.stateLedger or nil
if ledger ~= nil then
    ledger:registerModule("MyMod_State", {
        serialize   = function()      return self:getStateTable() end,   -- return a plain table
        deserialize = function(data)  self:applyState(data) end,         -- data is nil when the ledger has no block for this module
    })
end
```

Register in `loadMission00Finished`, or in your first `update` if the handle is still nil. Do not register when your own file loads: no mission exists yet, so the handle is nil. The ledger keeps its registrations between missions in one game session, so a mod that registers again on a second career sees an "already registered, overwriting" warning in the log. It is harmless.

- **serialize** returns a plain Lua table (strings, numbers, booleans, nested tables). No handles, closures, or userdata. It runs inside the save window, so keep it fast. Called inside `pcall`; if it errors, that block is omitted and every other mod still saves.
- **deserialize** receives the exact table `serialize` returned on a resume, or `nil` when the ledger has no block for this module (a brand-new save, a save made before StateLedger was added, or a block left out because its `serialize` failed). It must handle `nil` by initializing defaults. Also called inside `pcall`.

A mod may register more than one module for schema isolation (for example a roster and a hire-hall kept in separate blocks), so a bad write in one cannot corrupt the other.

Registration works before or after the master file is parsed: each module is delivered its data exactly once, whichever order things load in.

## What it does NOT handle

Per-player local settings (HUD position, transparency, font size) are player-scoped and must not go through StateLedger, they would overwrite every player's local prefs with the last writer's values. Those stay in each mod's own local file (or in SettingsHub if per-player scope is added there).

## Save file

`<savegameDirectory>/RealisticFarming_MasterState.xml`, one `<module>` block per registered mod, written by the server only inside the `FSCareerMissionInfo:saveToXMLFile` hook. The root carries an integer `saveVersion`; per-mod schema versions live inside each mod's own state table (`data._version`).

## Console

- `slStatus` - list registered modules and their load state.
