# Comforts — port notes

> **Read [`## Migration to the SDK format`](#migration-to-the-sdk-format-020-2026-11-18) first:**
> it is the current state — version 0.2.0, one flat SDK `.hmod` at `0b14f8a`, the file map, the
> helper→hook table, the measured ladder and every trap. Everything above it is the history of
> the retired `.hnmod` bundle (pin `1d63e0a5`, `mixins/`, the staged ladder, the 0.1.0 in-game
> runs) and describes paths that no longer exist in this port.

Ported from **Comforts 9.0.5+1.21.1** (`illusivesoulworks/comforts`,
**LGPL-3.0-or-later**). Upstream analysis point: commit
`5ee1465755dcbfc0e47b5d53a1c61ad0b70cf178` (branch `1.21.1`, `gradle.properties`
`version=9.0.5+1.21.1`); [`FINDINGS.md`](FINDINGS.md) has the behaviour extracted
from it and the jar evidence.

**Class + tier:** content · **logic** (`ports/ledger.csv`), so the slice is
content (a bed-shaped block) plus behaviour hooks — no block entity. Approach
from `horizon/docs/modpacks.md` §"Tiers": *logic* = content + use/place/break
hooks + config; the tier is not re-tiered.

**Licence + rank:** **LGPL-3.0-or-later**, rank **1** (copyleft: publishable
under the same licence with the complete corresponding source). Read from the
jar's `META-INF/neoforge.mods.toml` (`license = "LGPL-3.0-or-later"`) and its
`LICENSE`/`COPYING.LESSER`. **Local-only** until the maintainer approves
publishing (ARCHITECTURE.md §8).

**Target:** Horizon **26.3** at the campaign pin
**`1d63e0a5a37a7a708eb0b32b49bf0dfeb28ed8a9`** (432 hooks / 174 helpers) with
horizon-mixins **`5a64af938ec86b00d53d16a408aabc0038fb3e57`** (schema 6), read
from the read-only checkouts `../_shared/pins/horizon-1d63e0a` and
`../_shared/pins/horizon-mixins-5a64af9`. Migration recipe:
`../_shared/repin-1d63e0a.md`. Slice 1 was implemented at `41f822b`; this is
**slice 2**, its migration to the pin and its delivery as one `.hnmod`.

**Status: slice 2 delivered and verified in game** (the ledger row moves to
`ported-partial` when the orchestrator records it). A sleeping bag that sleeps
through the night and **never sets the respawn point**, with upstream's config
keys, shipped as **one `.hnmod`** that carries and loads its own content (the
AE2 pattern). Day sleeping as a block type, hammocks, the 16 dyed bags, luck,
wake effects and the SLP statistic stay gaps (below).

## Why the earlier block was lifted

The 2026-11-05 probe ([`FINDINGS.md`](FINDINGS.md) §2) found the pin
`c9d474d`'s 108 hooks had no sleep/bed/time/spawn API, so the port was
`blocked(no-sleep-api)`. The campaign pin `41f822b` (schema 6) carries the
hooks that were added on 2026-11-02; the catalog is byte-identical at
`1d63e0a` (`repin-1d63e0a.md` §1), so the whole hook set still resolves at the
current pin. Each is re-verified here against `game.rs` of
`ports/_shared/pins/horizon-1d63e0a`:

| Hook | Dispatch at the pin | Used for |
|---|---|---|
| `can_player_sleep` (API 393) | `game.rs:15842` (`try_sleep`) | the bag's time window (`ComfortsEvents.checkTime`) and `restrictSleeping` |
| `player_bed_enter` (API 251) | `game.rs:15881` | remember the sleeper (start time, dimension, phantom-rest value) |
| `player_bed_leave` (API 252) | `game.rs:15946` (`wake_up`), `game/lan_actions.rs` (guest wake) | break chance on waking, phantom-rest restore |
| `player_deep_sleep` (API 256) | `game/lan_actions.rs:4709` | 100 ticks asleep: put the phantom-rest timer back |
| `player_spawn_point_set` (API 277) | `game.rs:15790` (`try_sleep`) | **cancel** the bag's bed spawn (the mod's whole point) |
| `sleep_finished_time` (API 308) | `game.rs:15991` (`tick_sleep`) | upstream's day/night wake offsets |
| `time_skip` (API 301) | `game.rs:15995` | **not used** — upstream has no veto, and cancelling would block `/time` |
| `register_configs` / `config_loading` / `config_reloading` / `config_unloading` (API 397) | `game/native_configs.rs` | `config/comforts-server.toml` |

Hook ids in the bundle: `embedded-content`, `register-configs`, `config-loading`,
`config-reloading`, `config-unloading`, `can-player-sleep`, `bed-enter`,
`bed-leave`, `deep-sleep`, `spawn-point`, `sleep-finished` (11 injections,
2 modules). `embedded-content` is the one **target** injection (a
`content_root` HEAD, as AE2 and Charging Gadgets use); the other ten name
stamped hooks.

### Two pin facts that shaped the port

1. **A bed is recognised by its id.** `tick_sleep` (`game.rs:15956`) and the
   guest sleep tick wake a sleeper whose block name does not end in `_bed`, and
   `respawn_anchor::is_bed` uses the same suffix. A bed-shaped content block
   therefore **must** end in `_bed`, so the block is `comforts:sleeping_bed`,
   not upstream's `comforts:sleeping_bag_<colour>` (the display name is still
   "Sleeping Bag"; recorded in `content/README.md`).
2. **Name comparisons make the vanilla no-spawn rule unreachable.**
   `bed_sets_spawn` and the free/destroy rules compare the *id* with
   `minecraft:straw_bed`, and a content block's facts are renamed to the mod
   id, so a mod bed sets the spawn unless `player_spawn_point_set` cancels it.
   That hook is the port's no-spawn rule; the e2e proves the vanilla-bed
   control still sets one.

## Implemented behaviour (slice 1, shipped by slice 2)

- **One block** `comforts:sleeping_bed` on the `minecraft:white_bed` template
  (bed class, `facing`/`part`/`occupied`), 3 px high (`shapes` and
  `collision_shapes`), hardness 0.1, wool sounds, `occludes: false`,
  head-only self-drop, 3 white wool → 1 recipe, `comforts:sleeping_bags`
  block/item tags, a creative tab and its item icon from upstream.
- **Sleeping** uses the engine's bed path (`Class::AbstractBed` →
  `PlayerEffect::Sleep` → `try_sleep`), so reach, obstruction, the monster
  check, the sleep list, the stat and the `slept_in_bed` trigger are vanilla's.
- **No spawn point**: `player_spawn_point_set` cancels the `bed` cause when
  the block at the position is a `comforts:*_bed` (upstream `canSetSpawn`).
- **The night is skipped** by the engine; `sleep_finished_time` applies
  upstream's offsets (`getWakeTime`). A day sleeper (`sleepingBagUse = DAY`)
  wakes at the coming dusk, 11 999 — also proven in the e2e.
- **Time window**: `can_player_sleep` maps `checkTime`'s ALLOW/DEFAULT/DENY
  onto the hook's `problem` (`None` / leave / `not_possible_now`).
- **Config** `config/comforts-server.toml` (a world's `serverconfig/` copy
  wins, as the pin's config dir does), written from upstream's defaults,
  re-read on change:
  | key | default | slice effect |
  |---|---|---|
  | `sleepingBagUse` | `NIGHT` | the time check (`NONE`/`DAY`/`NIGHT`/`DAY_OR_NIGHT`; all four proven in game, D3 for NONE/DAY_OR_NIGHT) |
  | `daySleepingPercentage` | `-1` | **accepted, inert** (day sleeping as a block type is deferred; the pin has no sleep-count override) |
  | `dayWakeTimeOffset` | `0` | wake time of a normal (night) sleep and the day span's start (1000 proven in game, D4) |
  | `nightWakeTimeOffset` | `0` | wake time of a day sleep and the day span's end (upstream swaps the two names; the port follows the code; 1000 proven in game, D4/D5) |
  | `restrictSleeping` | `false` | refuses a sleep while `tired_until` has not passed |
  | `sleepingBagsStopPhantoms` | `true` | `false` puts the pre-sleep `time_since_rest` back |
  | `sleepingBagBreakChance` | `0` | after >500 ticks slept, breaks both halves with no drop |
- **`restMultiplier`** is fixed at upstream's default 2.0 (a slept-away night
  makes a player tired for half of it); the key is not registered (gap).

## Slice 2 — pin migration and the one-file delivery

- `compatibility.json` and the plan moved to `1d63e0a5` / `5a64af93`; the
  `game.rs` sha256 is the pin's (`64813cf4…f80f`), so staging fails loudly on
  the wrong checkout.
- **Embedded content (AE2 pattern):** `mixins/comforts/embedded_content.rs` +
  one `content_root` HEAD injection write `data/comforts-content.hmod` (the
  built `content/comforts.hmod`) to `.horizon-cache/` at start and append it
  to the dev-mod list. `tools/package.py` packs `mixins/<id>/data/` and
  refuses a copy that differs from the built `.hmod`; `tools/package.sh` does
  build → sync → package → `cargo horizon-mod check --kind native-mod`.
- **Content version normalised to the port's `0.1.0`** (the registry entry,
  the file and the release must agree); the plan's `[mod] version` is the same.
- `tools/horizon.py` gained the pin default and the `ctl` action (the port's
  own control client), and the embedded test filter is `game::comforts`, which
  covers both modules.
- Five support functions carry a narrow
  `#[expect(private_interfaces, reason = …)]`: the injected module is
  `pub(crate) mod comforts_state` under `crate::game` while the pin keeps
  `struct Game` private to that module, so the lint asks us to hide a function
  the helpers must call. They are our own glue, never a public API.
- The stale template tools (`tools/test_template.py`, `tools/test_stage.py`,
  `tools/probe.sh`) are the template's own fixtures from slice 1 and are not
  run for this port: `test_template.py` asserts the template's single
  `break_block` injection, which this bundle has not had since slice 1.

## Runtime TDD

`mixins/comforts/runtime.rs` is the pure engine and the standalone Cargo lib.
Slice 1 wrote its tests first and watched them fail (71 `E0425`/`E0433` errors)
before implementing. Slice 2 adds no rule, so the 15 runtime tests remain the
contract; support's 2 tests cover the config registration and the
loading/reloading/unloading path. Every number comes from the jar or upstream
source (`ComfortsConfig.java:68-152`, `ComfortsEvents.checkTime`/`getWakeTime`/
`onSleep`/`onWakeUp`, `SleepingBagBlock.canRest`).

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-port

## Verification

| step | command | result |
|---|---|---|
| runtime + glue unit tests (standalone) | `cargo test --locked --offline` (in a slot) | **15/15 passed** |
| fmt / clippy | `cargo fmt --all`, `cargo clippy --all-targets --locked --offline -- -D warnings` | clean, **0 warnings** |
| stage | `tools/horizon.py stage` | exit 0, pin `1d63e0a5`, stage 120–170 s |
| check (staged game) | `tools/horizon.py check` | `cargo_exit: 0`, **0 warnings** (`../_shared/evidence/comforts/check.log`) |
| test (embedded) | `tools/horizon.py test` | **17 passed; 0 failed; 1240 filtered** (`game::comforts::tests` 15 + `game::comforts_state::tests` 2; `../_shared/evidence/comforts/test.log`) |
| build (fast) | `tools/horizon.py build` | `cargo_exit: 0` |
| content build + check | `tools/package.sh` (pin's `cargo-horizon-mod`) | `comforts 0.1.0 (mod, API 0.2, both)`, **4,379 B**, `66fe01d9…80f4d`, 14 entries, "no code: content only" |
| `.hnmod` package + check | `tools/package.sh`, then `horizon-mod check … --kind native-mod` | **18,403 B**, `247d7937…6b210`, 16 entries, `native-1/1d63e0a5…/5a64af93…`, reproducible (two runs, same sha256) |
| in-game e2e, embedded | `build-slot.sh e2e -- tools/e2e.sh` | **PASS + EXIT:0** — `../_shared/evidence/comforts/e2e-embedded.log` |
| in-game e2e, selftest | `env SELFTEST=1 tools/e2e.sh` | **FAIL + EXIT:1** (the no-spawn assertion inverted) — `…/e2e-embedded-selftest.log` |

Delivered: `content/comforts.hmod` (4,379 B, `66fe01d9…`) and
`comforts.hnmod` (18,403 B, `247d7937…`, carrying
`mixins/comforts/data/comforts-content.hmod`). Both live in the port, not in
`target/`.

### What the e2e proves

- **EMBEDDED (default, no `--dev-mod`)**: the bundle writes
  `.horizon-cache/comforts-embedded-content.hmod`, byte-identical to
  `content/comforts.hmod`, and the game logs `content from 1 mod(s)`; the bag
  item and block exist.
- **CONTROL**: the same binary with `.horizon-cache` a plain file cannot write
  its content, and both ids are unknown (`Unknown item 'comforts:sleeping_bed'`,
  `Unknown block type 'comforts:sleeping_bed'`, the helper's warning in
  `latest.log`) — so the embedded leg is not vacuous.
- **A/B**: a night sleep in the bag skips the night (`day_time 18007 → 24009`,
  `time_of_day 10`), no "Respawn point set" line, no `respawn` key in the
  player NBT, and after a death the player respawns at the world spawn
  (`respawn_radius` set to 0, so it is exact) — not at the bag.
- **C** (differential): the vanilla white bed in the same world at the same
  hour shows "Respawn point set", writes `respawn` in the NBT and respawns the
  player at the bed. An implementation that ignored `player_spawn_point_set`
  fails B while C still passes.
- **D**: noon with `sleepingBagUse=NIGHT` is refused ("You can sleep only at
  night or during thunderstorms"); with `DAY` the same bag sleeps at noon and
  the day sleep skips to the dusk (`time_of_day 12008`, upstream's
  `getWakeTime`), then refuses at night — the config is live.
- **D2**: `restrictSleeping=true` refuses the next sleep ("You are not sleepy
  yet"); with it false the same click sleeps.
- **E**: `sleepingBagBreakChance=100` breaks both halves on waking with **no
  item dropped** (the floor count of bag items is unchanged), while the
  chance-0 bag from A survived.
- **F**: breaking the bag by hand returns one item (head-only loot table).

### Harness facts learned here (keep them)

- A single player's **Shift does not wake a sleeper** at this pin: the server's
  guest sleep tick only wakes a dead sleeper or one whose bed is gone, and the
  server `Game`'s own key state is empty. The e2e lets a sleep finish on its
  own (`finish_sleep`) instead of faking a wake-up.
- `respawn_radius` defaults to 10, and vanilla's `PlayerSpawnFinder` starts on
  a **random column** in that radius, so "respawned at the world spawn" is only
  an exact claim after `gamerule respawn_radius 0`.
- A survival death drops the inventory, so a later "the bag dropped nothing"
  check must count *bag items on the floor* before and after, not the presence
  of any bag entity; the e2e clears item entities first too.
- `ctl place` places against a face the player can see: teleport to the target
  minus two on one axis and aim at the top of the floor block under it.
- The arena is built around wherever the player spawned (a stone floor one
  block below the feet, six blocks of air), so the run never depends on the
  seed's terrain height. It is in the **Overworld**, not the End: a bed in the
  Nether or the End destroys itself on use (`beds_destroy_on_use`,
  `respawn_anchor.rs:287`), so sleeping cannot be observed there; the arena
  clears non-player entities and checks `screen == playing` before the input
  phases, which is what the End arena is for elsewhere.

## Deviations and gaps

- **Block id** `comforts:sleeping_bed` (upstream `comforts:sleeping_bag_white`)
  because of the pin's `_bed` suffix rule (above). Only the plain white variant
  is carried; the other 15 dyed bags, the 16 hammocks, `rope_and_nail`, the
  sleeping-bag **item** (auto-use on placement) and the block-entity model are
  deferred.
- **The bag's model is the port's**: upstream draws it from a Java
  `LayerDefinition` (a block-entity renderer, deep/client tier) which a data
  model cannot carry; the port draws a flat 3 px body and a pillow with vanilla
  wool textures and carries upstream's item icon.
- **`daySleepingPercentage` is inert** and **day sleeping is not enabled** by
  default (upstream's `DAY`/`DAY_OR_NIGHT` paths exist in the runtime and are
  triggered by config, but no hammock exists yet). The pin has no sleep-count
  override, so upstream's `MixinSleepStatus` share of the day percentage cannot
  be ported.
- **`sleepingBagsStopPhantoms=false`** is restored through `player_deep_sleep`
  (exact to a tick) and through `player_bed_leave` for a sleeper who wakes
  before 100 ticks (that path loses the ticks slept, under a thousand). The
  e2e does not exercise it: the phantom timer is not observable through
  `horizon-ctl` at this pin.
- **The SLP statistic** (the sleep custom stat) is provided by the pin's own bed path and
  is now proven in game (D9, the top-up slice below). The sleep-wake/tired-time
  capability stays blocked: the tired time lives in memory for the session (`PLAYERS`),
  so it resets on restart, unlike upstream's player capability
  (`blocked(player-attachment-not-saved)`, re-checked at the pin). Wake effects and the
  luck multiplier *were* on this list; 0.2.12 ports them (below).
- **The recipe is unconditional**: upstream gates it behind the
  `comforts:sleeping_bag_enabled` condition and the `enableSleepingBagRecipes`
  common config; 26.3 content has no recipe conditions, so there is no common
  config either.
- **Breaking a bed in survival leaves its other half standing** at this pin
  (the pin removes it only in creative). That is engine behaviour, not the
  port's; the e2e records it and finishes the foot off itself.
- Clients without the mod are refused (content `side = "both"`); the native
  bundle is not yet in the mod list, as for every port.
- The jar was re-fetched for this slice (the cached copy was gone): Modrinth
  project `SaCpeal4`, version `3kpPjcTc` (`9.0.5+1.21.1`), SHA-1
  `21d6bee3…087f` = the published record; kept at
  `carry-work/comforts-neoforge-9.0.5+1.21.1.jar` (this job may not write
  `ports/_shared/licence-cache/`).

## Files

```
ports/comforts/
├── Cargo.toml                     standalone lib (runtime.rs) + audit workspace
├── compatibility.json             pin 1d63e0a / mixins 5a64af9, game.rs hash
├── mixins/comforts/
│   ├── horizon-mixin.toml         2 modules + 11 injections
│   ├── runtime.rs                 pure sleep rules + 15 unit tests
│   ├── support.rs                 config, per-sleeper record, hook effects (+2 tests)
│   ├── embedded_content.rs        the content_root HEAD: writes and loads data/*.hmod
│   ├── data/comforts-content.hmod the built content mod inside the bundle
│   └── {register_configs,config_loading,config_reloading,config_unloading,
│        sleep_check,bed_enter,bed_leave,deep_sleep,spawn_point,sleep_finished}.rs
├── content/                       the .hmod sources + comforts.hmod (see its README)
├── comforts.hnmod                 the one deliverable (code + content)
├── carry-work/comforts-neoforge-9.0.5+1.21.1.jar   the jar this slice was read from
├── tools/{horizon.py,package.py,package.sh,e2e.sh}
└── notes.md / FINDINGS.md / VALIDATION.md / PLAN-slice2.md
```

## Skills and references used

- **superpowers** (loaded before acting): `using-superpowers`, `brainstorming`
  (re-scoped the slice from the jar inventory: the 16 bags/16 hammocks/rope set
  vs the one plain bag), `writing-plans` (`PLAN-slice2.md`),
  `test-driven-development` (the slice's rule set already had red→green tests;
  no rule changed), `systematic-debugging` (four e2e failures: the control
  world's terrain, the random spawn column, the sneak wake, the death drops —
  each traced to its cause before the fix), `verification-before-completion`
  (every claim below is a command and its output).
- **Beautiful Rust** (`rust-best-practices`, `rust-port`): expressive enums
  (`TimeUse`, `SleepCheck`), `Option` over sentinels, one private helper per
  hook, a narrow `#[expect(…, reason = …)]` instead of `allow`, `cargo fmt` /
  `clippy -D warnings` / `cargo test`.
- Campaign docs read: `AGENTS.md`, `ARCHITECTURE.md` §3–§10,
  `ports/comforts/{notes,FINDINGS,VALIDATION}.md`, the pin's `docs/modpacks.md`
  (tiers / carry-over / harness), `docs/mods.md` §content mods (API 0.2),
  `docs/native-mods.md` (the hook catalogue, "Data files", the one-`.hmod`
  ruling), `docs/datapack-upgrade.md`, `docs/horizon-ctl-commands.md`,
  `ports/_shared/AGENT_MOD_STRUCTURE.md`, `ports/_shared/build-slots-usage.md`,
  `ports/_shared/repin-1d63e0a.md`, `ports/_shared/remote-build.md`, the
  ledger row, the source-map row, and the reference ports `charginggadgets`
  (the embedded pattern it proved) and `restrictions`.

## Upstream source analysis (recorded per AGENTS.md)

| | |
|---|---|
| Repo | <https://github.com/illusivesoulworks/comforts> |
| Commit | `5ee1465755dcbfc0e47b5d53a1c61ad0b70cf178` (branch `1.21.1`, version 9.0.5+1.21.1) |
| Jar | `comforts-neoforge-9.0.5+1.21.1.jar`, 422,658 B, SHA-256 `6b0fd35a…e9615`, SHA-1 `21d6bee3…087f` (Modrinth `SaCpeal4`, version `3kpPjcTc`) |
| Files read | `common/.../ComfortsConfig.java`, `ComfortsEvents.java`, `block/BaseComfortsBlock.java`, `block/SleepingBagBlock.java`, `block/HammockBlock.java`, `item/SleepingBagItem.java`, `common/capability/*`; `forge/.../ForgeSleepEvents.java`; `common/src/main/resources/{assets,data}/comforts/**`; `neoforge/src/generated/resources/data/comforts/recipe/*`; the jar's `META-INF/neoforge.mods.toml`, `LICENSE`, `COPYING.LESSER` |
| Behaviours extracted | time window + two offsets (`checkTime`), wake time (`getWakeTime`), no-spawn (`canSetSpawn`), sleep flags (`restrictSleeping`, `sleepingBagsStopPhantoms`, break chance and its `>500` gate), config defaults and key names, the white-wool recipe and head-only loot |
| Where the rewrite differs | the block id (`_bed`), the model (data instead of a renderer), the tiered omissions above |
| Clone | `ports/_shared/upstream/comforts/` (gitignored) — analysis only, deleted after the findings |

The Java source is an analysis aid only: the port is a clean-room Rust rewrite
against the pin's hooks (no translated code, no decompiled jar).

## Review repairs (PR #664)

1. Staging is the orchestrator's (horizon-mods#686).
2. *"Correct the original-project URL … from relative `illusivesoulworks/comforts`"*
   — the entry links `https://github.com/illusivesoulworks/comforts`.
3. *"Resolve license evidence: entry/body say LGPL-3.0-or-later, but the linked
   repository root LICENSE contains MIT terms … Do not simply relabel derived
   LGPL code MIT."* — the jar's `META-INF/neoforge.mods.toml` says
   `license = "LGPL-3.0-or-later"` and its bundled `LICENSE` (Copyright (C)
   2017-2022 Illusive Soulworks) grants the LGPL; the jar also ships `COPYING`
   (GPL v3) and `COPYING.LESSER`. The repository `LICENSE` was the stale MIT
   text; it is now the **full GNU LGPL v3** (additional permissions followed by
   the GPL v3) with Illusive Soulworks' notice, and `LICENSE-NOTICE.md` records
   the evidence. Entry and files agree with upstream. The archive carries both.

### Verification after the repairs

- Artifact: `comforts.hnmod`, 48,941 B, SHA-256 `9a210bc9d6d1c5f7e2d10486bb15aca6c78e4b156e0c0b5bd0f952edd91c2c06` (rebuilt twice, identical bytes; `tools/package.py`; the embedded content equals `content/comforts.hmod`).
- `upstream_ready.py comforts --copyleft` exits 0 (READY, LGPL-3.0-or-later). `check-skills.py --notes ports/comforts` exits 0.

## Migration to the SDK format (0.2.0, 2026-11-18)

Horizon's mod-API merge (#16941, launcher ≥ 0.2.70, PR #17992) retired the `.hnmod`
container, and the registry closed every `.hnmod` submission on 2026-11-18 with one reason.
This port's former submission, **PR #797** (`comforts` 0.1.0), was closed by that purge;
**0.2.0** is the same behaviour republished as one flat SDK `.hmod`. The changelog text for the
resubmission is at the end of this section.

Pins: SDK nightly **`0b14f8acfd97fa2c750e42795249dcc981178ca4`** (2026-11-18,
`package_format` 6, `content_api` "0.2"), mixins
**`e59da9094f0c2fdda6c627fe9eff22dec6a906f0`**, `cargo-horizon-mod` from
`horizon-rust/horizon@main`. **No `horizon-launcher` is installed here**, so no game exists at
`0b14f8a`: the in-game leg is a recorded gap, not a claim (see *Gaps after the migration*).

**Order followed:** the retired paths were **moved** to
`../_shared/evidence/comforts/retired-hnmod-0.1.0/` *before* the first `cargo horizon-mod`
command, `src/runtime.rs` was copied with `cp` and proved with `cmp` + `sha256sum`, `cargo test`
ran on the new crate with **only** `src/runtime.rs` in it (15/15 green), and only then was the
glue written — first as `todo!()` stubs with its 8 tests (red: `not yet implemented`), then
implemented (23/23 green).

### File map

| 0.1.0 path | Now | Evidence |
|---|---|---|
| `mixins/comforts/runtime.rs` | `src/runtime.rs`, **byte-identical** (sha256 `9959046c…0bc5`) | `retired-hnmod-0.1.0/mixins/comforts/runtime.rs` |
| `mixins/comforts/support.rs` + 11 hook helpers | `src/lib.rs` (the one `Hooks`, the `Mod` state, the glue and 8 tests) | `retired-hnmod-0.1.0/mixins/comforts/` |
| `mixins/comforts/horizon-mixin.toml` (2 `[[module]]`, 11 `[[injection]]`) | no plan: typed `Hooks` methods; nothing is a Part | `retired-hnmod-0.1.0/mixins/` |
| `mixins/comforts/data/comforts-content.hmod` + `embedded_content.rs` (the AE2 write-out) | **gone**: `assets/` and `data/` are inside the one package | `retired-hnmod-0.1.0/mixins/` |
| `content/` (`horizon-mod.toml`, `assets/`, `data/`, `comforts.hmod`, `README.md`) | the port root: `assets/`, `data/`; the content manifest merged into the root `horizon-mod.toml` | `retired-hnmod-0.1.0/content/` |
| `comforts.hnmod` (48,941 B, carried the content) | `comforts.hmod` (39,570 B, code + content) | `retired-hnmod-0.1.0/comforts.hnmod` |
| `compatibility.json`, `rust-toolchain.toml` | `[native]` in `horizon-mod.toml`; the pinned commit decides the toolchain | `retired-hnmod-0.1.0/` |
| `tools/horizon.py`, `package.py`, `package.sh`, `test_stage.py`, `test_template.py`, `add-notices.py`, `tools/audit/`, `.github/workflows/ci.yml`, `probe.sh` | deleted: staging, `.hnmod` packaging, the plugin audit and the template's fixtures belong to the retired format | `retired-hnmod-0.1.0/tools/`, `…/.github/`, `…/probe.sh` |
| `carry-work/comforts-neoforge-9.0.5+1.21.1.jar` | the jar is evidence, not a package path: moved to `../_shared/evidence/comforts/carry-work/` | that folder |
| `PLAN-slice2.md`, the old repo `AGENTS.md` | historical (both told the reader to open `compatibility.json` and run `tools/horizon.py`) | `retired-hnmod-0.1.0/`; a new `AGENTS.md` describes the SDK package |
| `Cargo.lock` | not kept: it is packed and changes the artifact (trap 3) | not kept |

**Kept and updated:** `tools/e2e.sh` (same scenario and assertions; it now takes `GAME=` for a
launcher-built game, an optional `CONTROL_GAME=`, and keeps `SELFTEST=1`), `notes.md`,
`README.md` (rewritten for the flat package **before** the first build), `FINDINGS.md`,
`VALIDATION.md` (marked historical), `LICENSE`, `LICENSE-NOTICE.md`.

**Carried content is unchanged:** all 13 files of `content/{assets,data}` match their package-root
copies byte for byte (`../_shared/evidence/comforts/sdk-carried-files.txt`: 13 × `unchanged`).

### Manifest mapping

- identity: `id = "comforts"` (also the resource namespace), `name = "Comforts"`,
  `version = "0.2.0"` (the port's version — a resubmission is always a new version),
  `authors = ["Illusive Soulworks", "AdLf0208"]`, `description` naming the slice boundary.
- `api = "0.2"` (exact), `side = "both"` (an integrated server belongs to the client
  installation, so single player and a LAN host need it), `capabilities = ["registries"]`
  (the schema's one value; this package really does declare a block).
- `[native] game = "26.3"`, `horizon = "0b14f8a…"`, `mixins = "e59da90…"` replace
  `[compatibility] horizon_revision` and the bundle's `5a64af93` mixins revision.
- `[mod] priority = 100` is gone; nothing in this slice needs ordering.
- `license`, `homepage` and `issues` are **not** manifest fields at this schema; the licence
  travels as `Cargo.toml`'s `license` plus the two licence files inside the package.

### Helper → hook table

Every retired injection has a home; **no hook is a gap**.

| Retired injection (pin `1d63e0a5`) | SDK 0.2 | Mapping notes |
|---|---|---|
| `[[module]] runtime` | `src/runtime.rs` as an ordinary module (`pub mod runtime;`) | byte-identical |
| `[[module]] state` (`support.rs`, `static CONFIG`/`PLAYERS`) | `Mod { config: Mutex<Option<Config>>, players: Mutex<BTreeMap<u128, PlayerSleep>> }` | `Hooks` is `Send + Sync`; a `Mutex`, never a `RefCell` |
| `embedded-content` (`content_root` HEAD, wrote `data/*.hmod`) | **none** — the flat package ships `assets/` + `data/` itself | — |
| `register-configs` (`NativeConfig::new(Server, DEFAULT_CONFIG)`) | `Hooks::register_configs` → `ModConfig::new("comforts", ConfigKind::Server, DEFAULT_CONFIG)` | same `config/comforts-server.toml`, same defaults text |
| `config-loading`, `config-reloading` (`NativeConfigFile`) | `Hooks::config_loading`, `Hooks::config_reloading` → `read_config` | `ConfigFile { mod_id, kind, text }`; another mod's file is ignored |
| `config-unloading` | `Hooks::config_unloading` → `drop_config` | defaults again, sleepers cleared |
| `can-player-sleep` (API 393) | `Hooks::can_player_sleep` → `problem_after` | writes `event.problem`; `NotSleepy` also sends the action-bar line |
| `bed-enter` (API 251) | `Hooks::player_bed_enter` (returns `Flow`) | always `Continue`; records dimension/start/whether the sleep skips the day |
| `bed-leave` (API 252) | `Hooks::player_bed_leave` → `take_sleeper`, `should_break`, `break_bag` | break roll from the level's own random, both halves set to air, wool break sound |
| `deep-sleep` (API 256) | `Hooks::player_deep_sleep` → `deep_delta` | `player.stat` / `player.award_stat` on `minecraft:time_since_rest` |
| `spawn-point` (`player_spawn_point_set`, API 277) | `Hooks::player_set_spawn` (returns `Flow`) | the retired hook named `cause = "bed"`; this one names `pos: Option<[i32;3]>`, so the block there answers it |
| `sleep-finished` (`sleep_finished_time` v1, API 308) | `Hooks::sleep_finished_time` **v2** → `wake_target` | writes `ClockAdjustment::Absolute(target)`, not `new_time` |

### Behaviour changes caused by the mapping (deliberate)

1. **The action-bar line goes through the player handle.** `tell_sleeper` used to push a guest
   packet by hand for a LAN guest and set `self.message` for the host; `PlayerRef::action_bar`
   with the same translatable key (`capability.comforts.not_sleepy`,
   `block.comforts.sleeping_bag.broke`, both in the carried `en_us.json`) is the SDK path and
   covers host and guests alike.
2. **The break roll draws from the level's stream and stores it back.** `level.random(host)` is
   a *copy*; drawing without `set_random` would leave vanilla's later draws unmoved. A level
   whose stream cannot be read does **not** break the bag (`should_break(…, None)` is false)
   instead of treating a missing roll as `0.0`, which would break at every non-zero chance.
3. **Block writes are flags `NEIGHBORS | CLIENTS`** (`3`, the retired `REMOVE_FLAGS`) through
   `LevelRef::set_block`, with `minecraft:air` resolved by `host.block_state_id`.
4. **The foot is found from the state's `facing`, not an internal helper.** `level.block_property(pos,
   "facing")` feeds `foot_pos`, a port copy of the pin's own `bed_forward` table and the only
   place the mapping table lives; it has a unit test.
5. **The spawn rule no longer keys on a `cause`.** It cancels when the block at the new point is
   one of the port's beds. That also cancels a `/spawnpoint` aimed at a bag, which is what
   upstream's `canSetSpawn` does (it tests the block), so this is the faithful reading rather
   than a widening.
6. **The wake time is an adjustment.** Contract v2 hands `new_time` read-only and
   `adjustment: &mut ClockAdjustment`; `Absolute(target)` from `runtime::wake_time` is the same
   clock move the v1 write made. `current` is now the level's own clock time.
7. **`day_time` is fallible.** `level.day_time(host) -> Option<i64>`; `None` leaves the decision
   to vanilla rather than running the rules at 0.
8. **Stats are the player handle's.** `game.stats.get/add("custom", …)` became
   `player.stat` / `player.award_stat(StatType::Custom, "minecraft:time_since_rest")`.

### Build and verify (measured 2026-11-18)

Every command ran inside a `ports/tools/build-slot.sh` lease with `BUILD_LOCAL=1` (the job id
`comforts-sdk`, steps `test`, `lint`, `fmt`, `build`, `check`), **directly in the port** — there is
no staging step and no staged tree in the SDK format. `CARGO_INCREMENTAL=0`, no `--target-dir`.

| Step | Command | Result |
|---|---|---|
| runtime only, before glue | `cargo test --offline` | **15 passed**, 0 failed (`evidence/comforts/sdk-test-runtime-only.log`) |
| glue red | `cargo test --offline` with `todo!()` stubs | **15 passed; 8 failed**, `not yet implemented` (`sdk-test-red-glue.log`) |
| runtime + glue | `cargo test --offline` | **23 passed**, 0 failed (`sdk-test.log`) |
| lints | `cargo clippy --all-targets --offline -- -D warnings` | exit 0, **0 warnings** (`sdk-clippy.log`) |
| format | `cargo fmt --check` (**not** `--all`) | clean (`sdk-fmt.log`; the pre-format diff is `sdk-fmt-before.log`) |
| package | `rm -f Cargo.lock && cargo horizon-mod build` | `Built ./target/horizon-mod/comforts.hmod` (`sdk-build.log`) |
| reproducible | second `rm -f Cargo.lock && cargo horizon-mod build` | **same bytes** (`cmp` clean), same 39,570 B, same sha256 (`sdk-build-second.log`) |
| registry check | `cargo horizon-mod check comforts.hmod` | exit 0, output below (`sdk-check.log`) |
| fits the build | `cargo horizon-mod fits comforts.hmod --build nightly` | exit 0, output below |
| `runtime.rs` untouched | `cmp` + `unzip -p comforts.hmod src/runtime.rs \| sha256sum` | `9959046ca5a8eb3ac67aa52b6f2841602cf8344c7017fd5e9f161f9d18009bc5`, both (`sdk-runtime-carry.log`) |
| uses | `unzip -p comforts.hmod uses.json` | 169 entries (`sdk-uses.json`, `sdk-uses-summary.txt`) |
| skills line | `python3 ports/tools/check-skills.py --notes ports/comforts` | `Skills line present`, **SKILLS GATE: PASS** |

`check` (verbatim):

```
comforts 0.2.0 (native-mod, format native-1/0b14f8acfd97fa2c750e42795249dcc981178ca4/e59da9094f0c2fdda6c627fe9eff22dec6a906f0, for 26.3)
  39570 bytes, SHA-256 b9f3b8963a47e6069a4a94da87b905d396bf278a17445296a8a6b465924d38ef, unsigned
  native source: unsandboxed; not executed by the registry check. Compile and test against the exact pinned Horizon and Mixins revisions before review.
```

`fits` (verbatim):

```
Comforts:
0b14f8a  made for
```

### Package

`comforts.hmod` — **39,570 B**, SHA-256
`b9f3b8963a47e6069a4a94da87b905d396bf278a17445296a8a6b465924d38ef`, **21 entries**, built twice
with identical bytes. Entries: `horizon-mod.toml`, `Cargo.toml`, `LICENSE`, `LICENSE-NOTICE.md`,
`README.md`; `src/lib.rs`, `src/runtime.rs`; 7 `assets/comforts/**` (blockstate, item, lang, two
models, item model, texture); 6 `data/comforts/**` (block declaration, creative tab, loot table,
recipe, two tags); `uses.json`. **No `Cargo.lock`** (`sdk-entries.log`).

`uses.json` is 169 entries: 11 hook names (our ten plus an over-approximated `hook:play_sound`),
19 hook fields, 17 methods, 28 handle methods, 79 types, 12 traits, `capability:registries`,
`macro:horizon_mod` and `part:block`. The checker over-approximates from names in the source (it
also lists `method:Hooks::play_sound` and `ServicesServerHost::players`, which this mod never
calls as hooks), so `sdk-uses-summary.txt` is the honest reading; `check` passes with them.

Evidence: [`ports/_shared/evidence/comforts/`](../_shared/evidence/comforts/) — the `sdk-*.log`
files above, `sdk-uses.json`, `sdk-uses-summary.txt`, `sdk-sha256.txt`, `sdk-entries.log`,
`sdk-carried-files.txt`, `sdk-runtime-carry.log`, and the retired tree under
`retired-hnmod-0.1.0/`.

### Traps this migration hit (new to this port)

1. **`ConfigFile` is `#[non_exhaustive]`: a test cannot build one.** `ConfigFile { … }` is
   `E0639`. Split the matching rule out of the hook (`read_config_text`/`drop_config_of` taking
   `(mod_id, kind, text)`) instead of reaching for a fake file.
2. **`sleep_finished_time` v2 does not accept a written time.** `*event.new_time = …` does not
   compile (`i64` is read-only); the field you write is `*event.adjustment =
   ClockAdjustment::Absolute(…)`, and it is a `&mut` behind the event (one deref, not two).
3. **`player_set_spawn` has no `cause`.** The retired hook's `cause == "bed"` test has no
   counterpart; `pos` is `Option<[i32;3]>` (None for a player with no point), so the rule is the
   block at `pos`. Any port that copies `cause` from the `.hnmod` glue will not compile.
4. **`level.random()` is a copy.** Draw from it and `set_random` it back, or vanilla's later
   draws do not move; a `None` stream must not be read as a `0.0` roll (it would break the bag
   at any non-zero chance).
5. **`host.level(dimension)` is on `EntitiesHost` and `host.dimension()` on `ConfigHost`.**
   Neither is where "levels" suggests; both arrive through `Host`.
6. **A `BlockKey::id(host)` is a `String`.** Perfectly fine per check, but do not hold one across
   a write — the checks here re-read the block each time.
7. **`carry-work/` is not a package path either.** The jar had to move to evidence with the rest;
   keeping it in the port would fail `cargo horizon-mod build` the same way `mixins/` did.
8. **Stale root documents get packed.** `probe.sh`, `PLAN-slice2.md` and the old `AGENTS.md` were
   the template's/slice's leftovers; every root document that is not a package file still ends up
   in the zip, so they moved out and `README.md` was rewritten **before** the first build.
9. **The content manifest must not be copied to the root.** `content/horizon-mod.toml` declares
   `id`/`version` for the content half; the root manifest is the only identity, so its fields
   were merged (and `[native]` added) instead of both files shipping.
10. **`cargo horizon-mod build` really does pack a `Cargo.lock`.** The first exploratory build
    (before `rm -f Cargo.lock`) produced 22 entries with a 8,829 B lock and a different hash;
    every recorded build starts with `rm -f Cargo.lock`. `/.gitignore` carries `/Cargo.lock`.
11. **The 0.1.0 e2e cannot run the new package.** It launched a game built by `tools/horizon.py`
    and loaded the bundle's embedded content; the SDK package needs
    `horizon-launcher native-build`, which is not installed here. The script now takes `GAME=`
    and an optional `CONTROL_GAME=`, and keeps `SELFTEST=1`.
12. **`can_player_sleep` has three answers, not two.** Returning "keep vanilla's problem" is
    right only for `SleepCheck::Default`; an **allowed** sleep must set `problem = None`, or a
    `DAY` bag cannot sleep through vanilla's own refusal. A direct port of the 0.1.0 `match`
    loses that if the enum is collapsed to keep/refuse.

### One mapping bug found by self-review before delivery

The first glue draft modelled the hook's answer as *keep / refuse-now / not-sleepy* and left a
vanilla problem in place when the config **allowed** the sleep. Upstream's `checkTime` clears it
(`problem = None`), which is exactly what makes a `sleepingBagUse = DAY` bag work at noon with
vanilla's "not possible now" in the way. The port now has `Problem::Clear` (`*event.problem =
None`), with the two assertions that would have caught it (an allowed day sleep clears vanilla's
problem, the monster check included; `restrictSleeping` still applies after the window allows).
Written test-first: the assertions failed to compile (`no variant Clear`) before the fix.

### Gaps after the migration

Everything in *Deviations and gaps* above still stands (the block id, the port model,
`daySleepingPercentage` inert, the session-only tired timer, wake effects/luck/SLP, the
unconditional recipe, the pin's half-breaking bed). Added by this format:

1. **No in-game run at `0b14f8a`.** No `horizon-launcher` and no game binary at this build, so
   no `ctl` transcript exists for 0.2.0. What is proven here: every retired hook maps to a typed
   method at the same vanilla call site, the glue type-checks against the pinned SDK, the 23
   tests pass, the package passes `check`/`fits`, and every rule is byte-identical. The 0.1.0
   runs (`e2e-embedded.log`, `e2e-embedded-selftest.log`, `check-e2e-logs.py comforts --strict`
   → 2/2) remain the behaviour's evidence for a `runtime.rs` that did not change; they are marked
   historical, not re-claimed.
2. **No logger.** The SDK exports none and a native mod may not add a crate, so the retired
   `log::warn!` on a failed block write is dropped (the write's `Result` is ignored). The e2e
   already asserts the *effect*, not the log line.
3. **The tired timer is session state.** Unchanged from 0.1.0: it is a `Mutex<BTreeMap<…>>` field
   and resets on restart; upstream keeps it in a player capability.
4. **`player.award_stat` with a negative delta** is how the phantom timer is put back (the retired
   `stats.add` did the same). The SDK documents the additive call, so a negative amount is the
   same arithmetic but is unproven in game here (recorded, not faked).

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-port

### Changelog for the resubmission (0.2.0)

> **0.2.0 — republished as an SDK `.hmod`.** Horizon's mod-API merge (launcher ≥ 0.2.70)
> retired `.hnmod` and closed **#797** (`comforts` 0.1.0); this version supersedes it. One flat
> `comforts.hmod` now carries the code *and* the content (block, models, item icon, recipe, loot,
> tags, lang, creative tab), so the embedded-content injection and the AE2 cache write are gone.
> The ten stamped hooks are typed `Hooks` methods: `can_player_sleep`, `player_bed_enter`,
> `player_bed_leave`, `player_deep_sleep`, `player_set_spawn` (the retired
> `player_spawn_point_set`, which no longer carries a `cause`, so the block at the point answers
> the no-spawn rule) and `sleep_finished_time` at contract **v2**, which moves the clock through
> `ClockAdjustment::Absolute` instead of writing `new_time`; the config is registered and
> reloaded through the four config hooks, and the break roll draws from the level's own random
> stream and stores it back. `runtime.rs` and its 15 tests are byte-identical to 0.1.0, so the
> time window, the wake offsets, `restrictSleeping`, the phantom restore and the break chance
> behave exactly as before. Built against SDK `0b14f8a` / mixins `e59da90` for 26.3; the in-game
> leg still needs a launcher-built game (no `horizon-launcher` here) and is the one recorded gap.

## 26.3 dialect sweep (2026-11-21) — carried recipes and loot tables, proven in game (0.2.1)

The shared checker `ports/tools/check_261_dialect.py` (generalised from `ports/modularrouters/tools/data_shape.py`
and `ports/createaddition/tools/data_shape.py`) found the 1.21.1 forms still in the package that had shipped
at **0.2.0**; `cargo horizon-mod check`, `fits` and every unit test had passed on them, and the content
was dead in game (a recipe returns nothing; a block drops empty).

| Family | Files | 1.21.1 form that shipped | 26.3 form |
|---|---|---|---|
| recipe ingredients | 1 (`sleeping_bed`): `{"item": "minecraft:white_wool"}` in `key` | `{"item": "…"}` / `{"tag": "…"}` | `"minecraft:…"` / `"#c:…"` |
| loot pools | none (already in the 26.3 form, including the head-only entry condition) | `"conditions": [ … ]`, `bonus_rolls`, `"rolls": 1.0` | one `"condition": {"type": "minecraft:…"}`, no `bonus_rolls`, `"rolls": 1` |

The loot phase reports n/a; the bag's table was already correct and is untouched.

**Red, kept:** `ports/_shared/evidence/comforts/dialect-check-red.log` — the checker exits 1 on the pre-fix
package itself (`dialect-prefix-0.2.0.hmod`, 0.2.0, kept in the same folder), naming every file.
A reconstructed fixture carrying all three loot shapes plus a `requires_tool` block with no mineable tag is
red too (`../../morered/dialect-check-fixture-red.log`). The checker's `--selftest` fails when any shape is
accepted.

  `recipe sleeping_bed.json: crafting_shaped -> {"count": 1, "item": "comforts:sleeping_bed", "slot": 200}`; `the result reached the inventory (1 comforts:sleeping_bed), the grid emptied, and minecraft:white_wool was consumed`

  `n/a: this port's loot tables were already in the 26.3 form`

The in-game leg is `tools/e2e-dialect.sh` (`ports/_shared/evidence/comforts/e2e-dialect.log`): `PASS` + `EXIT:0`,
and `SELFTEST=1` inverts the expectation and ends `FAIL` + `EXIT:1` (`e2e-dialect-selftest.log`).
`check-e2e-logs.py comforts --strict` exits 0.

**Ladder** (all in `build-slot.sh` leases, `CARGO_INCREMENTAL=0`, `BUILD_LOCAL=1`):

| Step | Command | Result |
|---|---|---|
| tests | `cargo test --offline` | **23 passed**, 0 failed (`dialect-test.log`) |
| package | `rm -f Cargo.lock && cargo horizon-mod build` (twice) | built against **0a875da** (re-pinned from 0b14f8a), second build `cmp`-identical (`dialect-build-1.log`, `dialect-build-2.log`) |
| registry check | `cargo horizon-mod check comforts.hmod` | `comforts 0.2.1 (native-mod, format native-1/0a875da…/e59da90…, for 26.3)`, **39,557 B**, sha256 `1bec3751abbd…` (`dialect-check.log`) |
| fits the pin | `cargo horizon-mod fits comforts.hmod --build 0a875da` | `0a875da  made for`, exit 0 (`dialect-fits-0a875da.log`) |
| fits the previous build | `… --build 0b14f8a` | `does not fit`, exit 1 (`dialect-fits-0b14f8a.log`) |
| the gate | `python3 ports/tools/verify-sdk-package.py comforts` | **1/1** (`dialect-gate.log`) |

Package 0.2.1: **39,557 B**, SHA-256 `1bec3751abbdd259ada3e9cc10f1f02b1618209cd971e50b6c5a9e9293196bb9`.

Skills: superpowers/using-superpowers,systematic-debugging,test-driven-development,verification-before-completion; BeautifulRust/none (no Rust change)

## Top-up slice (2026-12-16) — the 15 dyed bags, re-cut at 7ec3f5b (0.2.2)

Gate (`../_shared/evidence/comforts/slice-comforts-topup-gate.log`): this file's tail had no
`## Next slice` section, so the scoped goal is the next workable Gaps row, quoted there:
"Only the plain white variant is carried; the other 15 dyed bags, the 16 hammocks,
`rope_and_nail`, the sleeping-bag **item** (auto-use on placement) and the block-entity model
are deferred." Per-part verdicts:

| Part | Verdict |
|---|---|
| 15 dyed bags | **ported** (this slice): `<colour>_sleeping_bed` on `minecraft:<colour>_bed`, 3 matching wool shaped + dye-over-any-other-bag shapeless recipes, head-only loot, lang/tab/tags. `runtime::is_sleeping_bed` (`comforts:` + `_bed`) already recognised them — **no Rust change**, runtime.rs byte-identical. Generated by `tools/gen_dyed_bags.py` (`--check` green); item icons taken from the LGPL jar (`sleeping_bag_<colour>.png`, same provenance as the white icon). |
| 16 hammocks + `rope_and_nail` | `blocked(hammock-wall-face-placement)`: upstream places on a horizontal-face click against a `rope_and_nail` pair and needs its own `hammockUse` config (no such field in `runtime.rs`) and `c:strings`/`c:rods/wooden` tags (absent from the prepared 26.3 root). Bed templates place on floor tops only. |
| sleeping-bag item auto-use | `blocked(place-then-sleep)`: upstream tries to sleep on placement; the SDK sleep entry is the engine bed path behind `can_player_sleep`/`player_bed_enter`, with no place-then-enter-sleep hook. |
| block-entity cloth model | `blocked(block-entity-renderer-part)`: upstream draws the cloth with a block-entity renderer; the SDK parts are block/block_entity/entity/fluid/item/menu and there is no such renderer part for this block. The flat data models stand. |

Recut: the manifest named the retired pin `0a875da…` (assets 404), so `repin-port.sh comforts
--bump patch --apply` re-cut it to `7ec3f5b46c…`/`e59da909…` as **0.2.2** (unused on main:
head is 0.2.1 `1bec3751…`). Licence LGPL-3.0-or-later rank 1; `licence-gate.py` exit 0,
`dispatch-gate.py` exit 0 (OURS on main — Update route). Author repo `AdLf0208/comforts`
exists; no open comforts PR on `horizon-rust/horizon-mods`.

Deviations in this slice: dyed ids are `<colour>_sleeping_bed` (upstream
`sleeping_bag_<colour>`) for the pin's `_bed` rule, as with the white bag; dye recipes take the
concrete `minecraft:<colour>_dye` item instead of upstream's `c:dyes/<colour>` tag (no `c:`
dyes tags were declared; the prepared root ships only `minecraft:dyes` uncoloured); upstream's
recipe conditions (`sleeping_bag_enabled`) stay uncarried, as before.

Upgrading notes for the port's record are in the slice report
(`var/migration/slice-comforts-topup.md`); hosted ladder/e2e numbers are appended there and
mirrored under `../_shared/evidence/github-actions-probes/comforts/`.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices (no Rust change; checked fmt/clippy/test unchanged)

## Hammock slice (2026-12-16) — the white hammock + `rope_and_nail` (0.2.3)

Continuation of the topup slice's `## Next slice` (the resume agent's work, finished from its
checkpoint in this session). Gate (`../_shared/evidence/comforts/slice-hammock-gate.log`): the
next workable Gaps row is the hammock family; the gate's per-part verdicts are carried there
(hammock placement on partnered ropes, rope wall placement, `hammockUse`/`hammocksStopPhantoms`
and the DAY sleep to dusk are EXPRESSIBLE; auto-use item and BER cloth model stay blocked).

**What this slice carries:** `comforts:white_hammock_bed` on the `minecraft:white_bed` template
(foot/head, `facing`, `occupied`; a 1 px slung cloth shape) and `comforts:rope_and_nail` on the
`minecraft:lever` template (`face`/`facing`/`powered`; our wall-only box). `src/lib.rs` adds the
`RopePart` (`state_for_placement`: wall faces only, facing away from the clicked wall; the
support property is tracked in an in-memory supporting set), the hammock placement in
`use_item_on_block` (partnered rope pair three cells apart, both halves replaceable, consume
one, mark both supporting; upstream's refusal messages), the destroy-side support rule
(`player_destroyed_block`: a broken hammock half releases both ropes, a broken supporting rope
drops the hammock halves) and the hammock config keys. `src/runtime.rs` adds
`hammockUse`/`hammocksStopPhantoms`, `block_time_check` (a hammock reads `hammockUse`), the
`is_hammock_bed`/`partner_pos`/`hammock_cells`/`ropes_partner`/`rope_ends` rules and 7 tests
(22 runtime tests now); `src/lib.rs` has 13 glue tests (35 in total).

Deviations (recorded): one hammock colour only (white; the other 15 and the dye-hammock recipes
are not carried); the rope is the lever template, so its `supporting`/`horizontal facing`/
`waterlogged` properties are a session-only in-memory set plus `facing`/`powered` (a broken
supporting rope's hammock halves are set to air without drops, where upstream drops the head's
loot); recipe conditions (`hammock_enabled`) are uncarried as before; the recipes take concrete
items (`minecraft:string`, `minecraft:iron_ingot`, `minecraft:stick`) instead of upstream's
`c:strings`/`c:ingots/iron`/`c:rods/wooden` tags (the prepared 26.3 root declares no such `c:`
tags; the same deviation as the dye recipes).

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

Final acceptance run **49774276396** (`ports/tools/gh-slice.sh`, mirrored at
`../_shared/evidence/github-actions-probes/comforts/run-49774276396/`):
e2e **PASS + EXIT:0**, inverted SELFTEST **FAIL + EXIT:1**
(`FAIL: SELFTEST: expected the bag's NBT to carry a respawn point; it does not, so assertion B
can fail (this exit 1 is the proof)`); ladder: `cargo test` **35 passed, 0 failed**, clippy
`-D warnings` **EXIT:0**, fmt **EXIT:0**, native-build **EXIT:0**. The earlier runs this
session and their fixes, each kept as history:
49765291255 (FAIL: rope recipe grid had three strings; the pattern needs four at 100 101 103 108),
49769296761 (FAIL: the ceiling click consumed a rope with no block at the placement cell),
49771079619 (FAIL at G2: the red bag was given into the main inventory; a `clear @s` before each
phase's gives fixes it).

### Harness fixes made here (all in `tools/e2e.sh`)

1. **Re-hang geometry.** After the hammock head broke, the re-hang clicked rope A from an exactly
   aligned column; a wall lever's box is 0.5 high and the eye ray is at 0.62, so the ray missed
   (`no face … is visible`). It now stands one cell east (the geometry the second click already
   hit from) and calls `look-at-block` first; it also asserts both ropes are still there.
2. **Rope recipe grid.** `place_into "minecraft:string" 100 101 108` missed slot 103; the
   upstream pattern `AA `/`AX `/`  A` needs four strings (`100 101 103 108`) and one iron (104).
3. **Hotbar determinism.** `clear @s` before G2's and H's gives (a full hotbar sends the give to
   the main inventory, and `ctl place --item` refuses there).

### Shots (read-opened, verdict recorded, PNGs deleted)

Frames are exported per run (`e2e-shots-<runid>`); each was opened with the read tool against the
parsed assertions at that point. Final run 49774276396: `red_sleeping_bed.png` sha256
`cea614e18124d11227d385a9bb802fce45935b853c4c08e5a478bea01a28a36d` (the red bag placed on the
arena floor as the G2 replies read it back) and `white_hammock_bed.png` sha256
`34f98ad47b2e8fb2a43afc4e92e3031ea87e3ee3b47889243054592ac954450b` (the white hammock slung
between the two wall-mounted ropes, matching `foot … part=foot` / `head … part=head`,
`facing=east`). Also read and deleted from the first green run 49767232958
(`53c9e027bdf7508fad577882e6a138d763141bc9e13d655ac33384fa2ab1d472`,
`55c12cb481f9309343253959b3cb3e7b82d44123b2a3c6868c59f080f8950bcd`) and from 49737742061
(`f1d666dd95f86ddda9aeb6e0ce60c1e1b72ac7ab8849a17720646bb056ada4c5`,
`f4c7bf8845e7b7e2d450d65ada1af0768b516e90d358f04456910d284195ce77`).

### Coverage

| Jar family | Verdict |
|---|---|
| white hammock block/item (model, head-only loot, tags, lang, tab) | **tested** (H: foot/head read back, head break drops one, re-hang) |
| hammock on a partnered rope pair | **tested** (H: hangs, one consumed, second click refused, re-hang after release) |
| refusals: no rope / missing partner / no space | **partial** (plain-stone no-rope click tested; missing-partner and no-space only unit-covered) |
| rope wall placement | **tested** (H: mounts on both wall faces, facing away) |
| rope vertical refusal | **NOT proven** (see the open gap below; the leg's click never lands) |
| rope/hammock recipes | **tested** (H: both craft, ingredients consumed) |
| `hammockUse=DAY` noon sleep → dusk, night refusal | **tested** (H: time_of_day 12004 after the skip; night refused) |
| `hammocksStopPhantoms` | **not ported to an in-game check** (the phantom timer is not observable through `horizon-ctl`; the config is read in `player_bed_enter`) |
| hammock break chance / luck / wake effects | **N/A by design** (upstream breaks only sleeping bags; the port branches on the block class) |
| other 15 hammock colours + dye-hammock recipes | **not ported** (one colour this slice) |
| sleeping-bag item auto-use | **blocked(place-then-sleep)** |
| block-entity cloth model | **blocked(block-entity-renderer-part)** |
| waterlogged rope/bed variants | **not ported** (the lever/bed templates carry no waterlogged path; recorded) |
| broken supporting rope drops the hammock halves | **implemented, not tested in game** (the pin's no-drop nuance is recorded) |

### Open gap (honest)

The vertical-refusal leg is not evidence yet. A ceiling click two blocks up (run 49769296761)
reached the block on its bottom face and consumed a rope, but no rope was at the placement cell
afterwards (it was placed and popped, or consumed another way) — never diagnosed further. A
floor-top click (final run, line `rope on a floor (top face): {"error":"no face of block
[-7, 92, 2] is visible from here: minecraft:stone at [-9, 93, 2] is in the way"}`) never
produced a click, so it proved nothing. Next slice: settle it with a `ctl state` read after the
tp and a placement-cell scan, and treat a consumed-but-absent rope as a product bug to fix.

### Package and gates

`comforts.hmod` **110,834 B**, SHA-256
`1ac1c243cb525455e6eac5b2f63bfc0864c25d3c4c56ea1e7f5c3d1405ed288f`, version **0.2.3** at
`7ec3f5b46c…`/`e59da909…`, 191 entries. The pin recut and the hammock content were built by
the resume agent's hosted ladder; this session re-verified the static gates:
`verify-sdk-package.py comforts` **1/1** (35 tests, 0 clippy warnings after refreshing
`sdk-test.log`/`sdk-clippy.log` from run-49774276396; the 0.2.0 copies are kept as
`sdk-test-0.2.0.log`), `check_261_dialect.py comforts.hmod` exit 0 (51 recipe/loot files),
`check-slice.py comforts` **ok** (evidence under `../_shared/evidence/comforts/repin-7ec3f5b/`),
`check-e2e-logs.py comforts --strict` **7/7**, `check-skills.py --notes ports/comforts --strict`
**PASS**, `gen_hammock.py --check` and `gen_dyed_bags.py --check` green.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Next slice

> Historical (kept as the record): every item below was executed by the 0.2.4 hammock-colours
> slice (the 15 colours, the 32 recipes, the vertical-refusal evidence) and the later slices
> (0.2.5 rope drops, 0.2.6 waterlogged, 0.2.7 rope `supporting`). The current next slice is the
> tail of `var/migration/slice-comforts-topup.md`.

- **Family:** the other 15 hammock colours + the dye-hammock recipes (`dye_hammock_<colour>` in
  the jar), then `rope_and_nail`'s remaining semantics.
- **Gap line:** "one hammock colour only (white; the other 15 and the dye-hammock recipes are not
  carried)" and the coverage table's open rows above.
- **Tier fit:** logic, same shape as the white hammock; the dyed bags' generator pattern
  (`tools/gen_dyed_bags.py`) generalises.
- **First, not last:** settle the vertical-refusal evidence (a `ctl state` read after the tp and
  a scan of the placement cell; a consumed-but-absent rope is a product bug, fix it), then add
  the colours.
- **In-game assertion:** place a second colour, read both halves back, dye one hammock into
  another with the recipe, sleep at noon and assert the dusk skip; inverted SELFTEST exits 1.

- **Family:** hammocks (one colour first, e.g. white) — the only unported block family left in
  the quoted Gaps row above.
- **Gap line:** "the 16 hammocks, `rope_and_nail` … are deferred" (notes.md §Deviations and gaps).
- **Tier fit:** logic (content + use/place hooks), same shape as the bags; needs a floor-placed
  deviation decision or a wall-face placement hook first, plus `hammockUse` in `runtime.rs`.
- **In-game assertion:** place `comforts:white_hammock_bed` (or the chosen id) at noon with the
  default config, `ctl interact` its head, assert `state.sleeping != null` and the clock skips
  to the dusk (`time_of_day` ≈ 11999), while the same click on the white sleeping bag at noon is
  refused; inverted SELFTEST exits 1.

## Top-up slice 2 (2026-12-17) — the 15 other hammock colours, the vertical-rope refusal fixed (0.2.4)

The previous hammock slice's `## Next slice` executed: the other 15 hammock colours + the
dye-hammock recipes, then `rope_and_nail`'s remaining semantics (the vertical-refusal evidence).

**Gate** (`../_shared/evidence/comforts/slice-comforts-hammock-colours-gate.log`): the tail
`## Next slice` quoted there; `licence-gate.py` exit 0 (LGPL-3.0-or-later rank 1),
`dispatch-gate.py` exit 0 (OURS on main -> Update route), no open comforts MR, main head 0.2.1
(`1bec3751…`) so **0.2.4 is unused** (0.2.2/0.2.3 were never published). Jar inventory re-derived
at the gate: 16 `hammock_<colour>` blockstates/models/item icons, `rope_and_nail` (two models),
16 `hammock_<colour>` shaped recipes (`" X "`/`"S#S"`/`" X "`) and 16 `dye_hammock_<colour>`
shapeless ones (dye + any of the other 15 hammocks) — all already carried by
`tools/gen_hammock.py` (`--check` green; no content change this slice).

**Root cause found by the vertical leg (the open gap):** the rope's wall-only rule lived only in
`RopePart::state_for_placement`, and that Part is **authoritative-server only** (the SDK hook doc).
The client therefore predicted a vanilla floor-lever placement on a top-face click and consumed
the rope optimistically; the server refused and sent block corrections only
(`lan_actions/interaction.rs` corrects `hit.pos` and `hit.beside()`, never the stack), so the
inventory stayed shrunk (run 49902557938: one rope gone, no rope placed). The refusal now lives
in the both-sided `use_item_on_block` hook (`InteractionResult::Fail` + `Flow::Cancel`), so
neither side places or consumes; the Part keeps the wall state. Measured: `ropes client 1 -> 1,
server 1 -> 1` with a vanilla lever on the same top face placing as the geometry control.

**Rust:** `runtime::is_vertical_face` (click face with Y != 0) + test written red first
(6 x E0425, `hammock-topup2-test-red.log`), `refused_rope_click` in `src/lib.rs` + its glue test
(`hammock-topup2-test-green.log`, **38 passed**). `runtime.rs`'s other rules are untouched.

### Harness fixes (all `tools/e2e.sh`; each kept with the failing run)

- H-section raw `ctl tp` calls -> the verified `tp_to` (negative-arg trap: `ctl tp -13 ...` is
  read as a flag and silently does nothing; the vertical leg now leaves the player far away).
- The H2 hang click passes **no explicit face**: from the exact-`tp` column the rope's east face
  is hidden behind its north face (`aim_block`, run 49961623122 `no face ... visible`).
- The H2 head break mines **until the head cell is air**: the foot's thin cloth can take the
  crosshair break (the foot's loot table drops nothing) and leave the head standing (runs
  49978077972 brown, 49994054492 lime).
- The head-drop count polls a bounded window (item-entity spawn lag).
- The SELFTEST failure message carries the workflow's exact marker `(selftest, must fail)`;
  run 49970029149 had the leg correctly exit 1 but failed the run on the marker text alone.

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

Final acceptance run **49996074442** (`ports/tools/gh-slice.sh`, conclusion **success**, mirrored
at `../_shared/evidence/github-actions-probes/comforts/run-49996074442/`):

- e2e **PASS + EXIT:0** (`e2e-topup2-final.log`); inverted SELFTEST **FAIL + EXIT:1**
  (`e2e-topup2-final-selftest-verdict.log`: "…so assertion B can fail (selftest, must fail). This
  exit 1 is the proof.").
- ladder: `cargo test` **38 passed, 0 failed**, clippy `-D warnings` **EXIT:0**, fmt **EXIT:0**,
  native-build **EXIT:0**.
- the vertical leg: `vertical leg control (vanilla lever): ... -> minecraft:lever[face=floor,
  facing=south,powered=false]`; `rope on a floor (top face): ...; ropes client 1 -> 1, server 1
  -> 1`; `ropes around the clicked block: none`; `vertical click refused, stack kept (client 1
  -> 1, server 1 -> 1)`.
- H2: `all 15 hammock colours hung, read back, slept (red) and dropped`; H3: `all 16 shaped and
  16 dye hammock recipes crafted with ingredients consumed`.

Earlier runs this slice, kept as history: 49950948276 (vertical leg not landed: raw tp),
49952844710 (SIGPIPE on an events dump under `pipefail`), 49961623122 (H2 east face hidden),
49970029149 (e2e PASS, run failed on the SELFTEST marker), 49978077972 (brown head break hit the
foot), 49994054492 (lime, same cause).

### Coverage

| Jar family | Verdict |
|---|---|
| 16 hammock block/item, models, head-only loot, tags, lang, tab | **tested** (H2: each colour hung between the ropes, both halves read back, one consumed, head break drops one) |
| 16 shaped hammock recipes | **tested** (H3: each crafts, output id/count asserted, wool consumed) |
| 16 dye-hammock recipes | **tested** (H3: dye + another colour -> this colour, dye consumed) |
| vertical rope click | **tested** (H4: lever control places; rope places nothing, client and server counts unchanged) |
| rope wall placement, hammock on the pair, noon sleep -> dusk, re-hang | **tested** (H, as in 0.2.3) |
| hammock block-entity cloth renderer | **blocked(block-entity-renderer-part)** |
| sleeping-bag item auto-use | **blocked(place-then-sleep)** |
| `hammocksStopPhantoms` | **not ported to an in-game check** (the phantom timer is unobservable through `horizon-ctl`; the key is read in `player_bed_enter`) |
| waterlogged rope/bed variants | **not ported** (the lever/bed templates carry no waterlogged path) |
| broken supporting rope drops the hammock halves | **implemented, not tested in game** (the pin's no-drop nuance is recorded) |

**Package:** `comforts.hmod` **166,314 B**, SHA-256
`e1d6e2c8eda31acffbbbfc6e07e1a7d91198e989432c096fd49531e5dd9f70a4`, version **0.2.4** at
`7ec3f5b46c…`/`e59da909…`, 342 entries, built twice byte-identical. `check`: `comforts 0.2.4
(native-mod, format native-1/7ec3f5b…/e59da909…, for 26.3)`, 166314 bytes. `fits --build 7ec3f5b`:
`7ec3f5b  made for`.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 2 frame(s), sha256 3483a5d319b03f0a3e6ec20cfdc2c1da72ce75a814261aa25c336c114437c5c2, 88f52c7d00f452637dec7e7d2e9507ea6757e5ee63dabfec68419515cf66c201, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full run=49996074442); single backend: no other backend tried

## Rope-support drop slice (2026-12-17) — the wall-popped rope and the head's loot (0.2.5)

The 0.2.4 report's `## Next slice` executed: `rope_and_nail`'s remaining semantics and the hammock
drop path. **Gate** (`../_shared/evidence/comforts/slice-comforts-rope-drop-gate.log`): the tail
quoted there; `licence-gate.py` exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py` exit 0 (OURS
on main -> Update), PR **#2721** (`Update comforts 0.2.4`) OPEN, main head 0.2.3, so **0.2.5 is
unused**. Upstream re-read at the gate (`illusivesoulworks/comforts` `5ee1465`):
`RopeAndNailBlock.dropHammock` (101-123) removes the hammock half in front of a broken rope, calls
`dropResources` for the **head's** loot, clears the other rope's `SUPPORTING`, and
`HammockBlock.dropRopeSupport` only clears that flag.

### Two findings, one of them a real gap

1. **The recorded no-drop deviation was stale at this pin (H5).** The notes said a broken
   supporting rope set the halves to air *without* drops. Measured, not assumed: the H5 leg ran
   on the pre-fix source (hosted run **50007084502**, PASS) and found exactly one hammock on the
   floor after the rope break. The pin's bed removal destroys the partner half through its shape
   update (`Level.update_neighbour_shapes` -> `update_or_destroy` -> `destroy_block(drop=true)`),
   so the head's loot already dropped. H5 now keeps that proof in game, with its differential
   (a rope with no hammock drops only its rope) - the deviation line is corrected, not carried.
2. **A supporting rope popped by its wall left the hammock standing (H6, the real gap).** A rope
   whose wall goes away is removed by the level's shape update, never through
   `player_destroyed_block`, so the destroy-side rule never ran. Upstream's
   `RopeAndNailBlock.canSurvive` -> `dropHammock` covers that path. Measured red on the pre-fix
   source: run **50015986699**, `FAIL: H6: the popped rope left the hammock foot standing` (wall
   air, rope A air, foot and head still `comforts:red_hammock_bed`).

### Rust (TDD, red first)

- `runtime::rope_support_gone(half, part, facing, changed, neighbour_is_rope)`: the changed
  neighbour is one of the half's two rope cells (`rope_ends`) and no longer holds a rope. Its
  test was written first and failed with **6 x E0425** (`rope-drop-test-red.log`), then 39 tests
  passed (`rope-drop-test-green.log`).
- `HammockPart` (`update_shape`) is attached to the 16 hammock blocks by id (no dependency on a
  content tag resolving at registration). It answers `minecraft:air`, so the level breaks the
  half with its drops, exactly as the partner-shape path already did for a player break.
- The Mod's rope-support set is shared with the Part (`Arc<Mutex<BTreeSet<...>>>`): the Part
  releases both cells' flags when it breaks the hammock, or a rope rebuilt at the same cell
  could never take a hammock again (the popped rope never reaches the destroy hook).

### Harness (tools/e2e.sh, both legs in the same run)

- **H5:** hang a red hammock, break supporting rope A with a pickaxe, assert both cells air and
  exactly one hammock dropped while rope B survives and the no-hammock rope break drops only a
  rope. The crosshair is asserted on the rope first (`ctl looking-at`).
- **H6:** re-mount the pair, hang red again, break the **wall** behind rope A from its far side
  (so the rope can never take the crosshair break), assert wall air, rope A popped, both hammock
  cells air and the head's loot dropped once; then break the other wall and assert rope B pops,
  drops a rope, and drops no hammock.

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

Final acceptance run **50023504387** (`ports/tools/gh-slice.sh`, conclusion **success**, mirrored
at `../_shared/evidence/github-actions-probes/comforts/run-50023504387/`): e2e **PASS +
EXIT:0**, inverted SELFTEST **FAIL + EXIT:1** ("…so assertion B can fail (selftest, must fail).
This exit 1 is the proof."), ladder `unit.log` **39 passed** EXIT:0, `clippy.log` EXIT:0,
`fmt.log` EXIT:0, `native-build.log` EXIT:0. H6's lines: "after the wall under rope A went: wall
minecraft:air, rope A minecraft:air, foot minecraft:air, head minecraft:air", "the head's loot
dropped after the wall pop: 1 x hammock", "control: the other rope popped and dropped a rope (0
-> 1), no hammock".

Runs kept as history: **50007084502** (H5 only, pre-fix, PASS - the stale-deviation measurement)
and **50015986699** (H6 red, pre-fix).

### Coverage

| Jar family | Verdict |
|---|---|
| broken supporting rope drops the hammock halves + head's loot | **tested** (H5: both cells air, exactly one hammock on the floor; a plain rope drops only its rope) |
| supporting rope popped by its wall going away | **tested** (H6: both cells air, head's loot dropped; the other rope's pop drops a rope and no hammock) |
| waterlogged rope/bed variants | **not ported** (the lever/bed templates carry no waterlogged path) |
| hammock block-entity cloth renderer | **blocked(block-entity-renderer-part)** |
| sleeping-bag item auto-use | **blocked(place-then-sleep)** |
| `hammocksStopPhantoms` | **not ported to an in-game check** (the phantom timer is unobservable through `horizon-ctl`) |

**Package:** `comforts.hmod` **168,073 B**, SHA-256
`9bd671d98e270ffe0aa4995251b94de1533312fcb6c143be3567f1559a4b54d2`, version **0.2.5** at
`7ec3f5b46c…`/`e59da909…`, built twice byte-identical. `check`: `comforts 0.2.5 (native-mod,
format native-1/7ec3f5b…/e59da909…, for 26.3)`, 168073 bytes. `fits --build 7ec3f5b`:
`7ec3f5b  made for`. Dialect check: 97 recipe/loot files, all 26.3.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 2 frame(s), sha256 780c6d7b4903ac0b14c50a252252d27b138f64d39dac824d488eb740e0e66d09, 9f0741f0fc232266758e2326b227c1bb99ba1829b7fef879e9a17d8063d96e78, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full run=50023504387); single backend: no other backend tried

## Waterlogged slice (2026-12-17) — the rope's real waterlogged state (0.2.6)

The 0.2.5 report's `## Next slice` executed: "the waterlogged rope/bed variants". **Gate**
(`../_shared/evidence/comforts/slice-comforts-waterlogged-gate.log`): the tail quoted there;
`licence-gate.py` exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py` exit 0 (OURS on main ->
Update), PR **#2721** (`Update comforts 0.2.5`) OPEN and carrying 0.2.3/0.2.4/0.2.5, main head
0.2.3, so **0.2.6 is unused**. Upstream re-read at the gate (`illusivesoulworks/comforts`
`5ee1465`): `RopeAndNailBlock implements SimpleWaterloggedBlock` (WATERLOGGED + SUPPORTING +
HORIZONTAL_FACING) and `BaseComfortsBlock extends BedBlock implements SimpleWaterloggedBlock`
(both bags and hammocks), so the family is the rope, the bags and the hammocks.

### What changed

- **The rope moved from the `minecraft:lever` template to `minecraft:ladder`** (facing +
  waterlogged). The ladder's own placement is upstream's rule (horizontal direction, facing away
  from the clicked wall, `canSurvive`, waterlogged from the cell's fluid), and its waterlogged
  property is real: fluid state, bucket fill/pickup and the water tick. The `RopePart`
  (server-only `state_for_placement` forcing `face=wall`) is **retired**; nothing needs it.
  The vertical-click refusal stays (`refused_rope_click` in the both-sided use hook, 0.2.4), and
  the in-memory `supporting` set stays (the template has no such property).
- **The hammock/bag waterlogged half is a recorded refusal**, `blocked(no-fluid-state-part)`:
  every vanilla bed template declares only `facing`/`occupied`/`part`, and although the content
  schema can declare a state property of the mod's own (`content-mods.md`,
  "state_properties"), the pin exposes no BlockPart that answers a block's fluid state
  (`getFluidState`), so a declared flag could never hold or flow water.
- `tools/gen_hammock.py`: ladder template + 8 blockstate variants (facing × waterlogged);
  `--check` green. `tools/e2e.sh`: the new phase H7 (below) and the `SELFTEST` leg name no longer
  collides for family inversions (`[ "$SELFTEST" != 0 ]`).

### H7, in game (the assertion written first)

Mount a rope pair; assert both states carry `waterlogged=false`; hang a hammock and assert both
halves carry **no** waterlogged property; a water bucket on the hammock leaves it unchanged
(recorded refusal); an empty bucket on the dry rope changes nothing (differential); a water bucket
on rope A turns `waterlogged=false -> true` and the bucket into an empty one; a hole under each
rope then fills with `minecraft:water` under the waterlogged rope and stays `minecraft:air` under
the dry one (water-flow differential). `SELFTEST=waterlogged` inverts the bucket expectation and
must fail with the workflow's `(selftest: must fail)` marker.

**Red, kept:** hosted run **50042362395** (branch 641560c, the unfixed lever package):
`FAIL: H7: the rope state carries no waterlogged=false (state
'comforts:rope_and_nail[face=wall,facing=east,powered=false]')`, `EXIT:1`.

### Harness fix

The first fixed run **50047748002** failed earlier at H's head break: `FAIL: breaking the
hammock head dropped no hammock (observed 0)`. The known flake (the foot's thin cloth takes the
crosshair break and the foot's loot table drops nothing - runs 49978077972 brown, 49994054492
lime in H2) now hits H too, so H mines the head until its cell is air and polls for the drop,
exactly as H2 already did. No product change from that run.

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

Final acceptance run **50056467042** (`gh-slice.sh`, conclusion **success**, mirrored at
`../_shared/evidence/github-actions-probes/comforts/run-50056467042/`):

- e2e **PASS + EXIT:0** (`EXIT:0` in `e2e-human.log`); inverted SELFTEST **FAIL + EXIT:1**
  ("SELFTEST: expected the bag's NBT to carry a respawn point; it does not, so assertion B can
  fail (selftest, must fail). This exit 1 is the proof.").
- ladder: `cargo test` **39 passed, 0 failed**, clippy `-D warnings` **EXIT:0**, fmt **EXIT:0**,
  native-build **EXIT:0**.
- H7 lines: `the rope state carries waterlogged=false: comforts:rope_and_nail[facing=east,waterlogged=false]`;
  `the hammock halves carry no waterlogged property (recorded refusal)`; `water bucket on the
  hammock: ... -> comforts:red_hammock_bed[facing=east,occupied=false,part=head]` (unchanged);
  `empty bucket on rope B: ... -> comforts:rope_and_nail[facing=west,waterlogged=false]`;
  `water bucket on rope A: ... comforts:rope_and_nail[facing=east,waterlogged=false] ->
  comforts:rope_and_nail[facing=east,waterlogged=true]` (`minecraft:bucket:1`,
  `minecraft:water_bucket:-1`); `under the waterlogged rope: minecraft:water; under the dry
  rope: minecraft:air`.

### Coverage

| Jar family | Verdict |
|---|---|
| rope waterlogged (bucket fill, fluid source, water flow) | **tested** (H7: state true after the bucket; hole under it fills while the dry rope's stays air) |
| rope waterlogged at placement, pickup | **tested** (H9, 2026-12-17: a rope placed into a water cell reads waterlogged=true; broken, the cell is minecraft:water again and exactly one rope drops; the dry differential reads waterlogged=false, breaks to air and drops exactly one) |
| bag/hammock waterlogged | **blocked(no-fluid-state-part)** (H7: bucket click leaves the hammock unchanged; no bed template declares the property) |
| supporting rope popped by its near wall | **tested** (H6, 0.2.5) |
| supporting rope popped by its far wall with a hammock | **tested** (H8, run 50086773869: wall air, rope B air, both halves air, exactly one hammock dropped; the same far wall break with no hammock dropped only a rope) |
| hammock block-entity cloth renderer | **blocked(block-entity-renderer-part)** |
| sleeping-bag item auto-use | **blocked(place-then-sleep)** |
| `hammocksStopPhantoms` | **not ported to an in-game check** (the phantom timer is unobservable through `horizon-ctl`) |

**Package:** `comforts.hmod` **166,944 B**, SHA-256
`89289c5dfe388611616d1e2bea372bc979cb6d505900df4398e6ee2ce7281648`, version **0.2.6** at
`7ec3f5b46c…`/`e59da909…`, built twice byte-identical (`package-manifest.txt`: `BUILD_CMP=identical`).
`check`: `comforts 0.2.6 (native-mod, format native-1/7ec3f5b…/e59da909…, for 26.3)`, 166944 bytes.
`fits --build 7ec3f5b`: `7ec3f5b  made for`.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 2 frame(s), sha256 248562a49d7406b128c8dee42dc2a8d69efe76b8a87ae5fa3f76a23e23e17dd1, 262883c799a0757a32d2f859595d1cc095784650dc31135ad17e8519a80fa588, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full run=50056467042); single backend: no other backend tried

## Far-rope pop slice (2026-12-17) — the far wall with a hammock hanging (evidence-only)

The 0.2.6 section's untested row executed: "supporting rope popped by its far wall with a hammock
| not tested (H6's far rope was the no-hammock control)". **Gate**
(`../_shared/evidence/comforts/slice-comforts-far-rope-gate.log`): `licence-gate.py` exit 0
(LGPL-3.0-or-later rank 1), `dispatch-gate.py` exit 0 (OURS on main -> Update), PR **#2721**
(`Update comforts 0.2.6`) OPEN and **not merged** (`mergedAt` null), main head 0.2.3. No version
is spent: this slice changes no product (AGENTS.md "An evidence-only slice is not a version").

### H8, in game (the assertion written first)

H6 popped rope A - the hammock's near rope - and broke the other wall (behind rope B) only as its
no-hammock control, so the direction where the **head** hears the rope shape update first was
never exercised. H8 rebuilds the row, mounts the pair, hangs a red hammock, and breaks the wall
behind **rope B from its far side** (rope B can never take the crosshair break): wall air, rope B
air, foot air, head air, exactly one hammock on the floor. The differential re-mounts rope B with
no hammock and repeats the far wall break: the rope pops and drops a rope, and no hammock appears.

No product change was needed: `HammockPart::update_shape` already asks
`runtime::rope_support_gone`, which checks **both** rope cells through `rope_ends` for either
half, and the partner half is destroyed by the pin's own bed shape update. `src/lib.rs` and
`src/runtime.rs` are untouched; the port stays at 39 unit tests.

### Hosted evidence (Tier G queue; `test/github-actions-comforts`, pin 7ec3f5b)

Run **50086773869** (`gh-slice.sh`; `ROUTE_DECISION backend=sengi kind=full
runner_label=sengi-basic-4-ubuntu-2404` - GitHub was at 21 active jobs, over its 20-job limit,
Cloudflare is platform-ineligible for a slice, so the queue's third choice ran it; conclusion
**success**, mirrored at `../_shared/evidence/github-actions-probes/comforts/run-50086773869/`):

- e2e **PASS + EXIT:0**; inverted SELFTEST **FAIL + EXIT:1** ("… (selftest, must fail). This
  exit 1 is the proof.").
- ladder: `cargo test` **39 passed, 0 failed**, clippy `-D warnings` **EXIT:0**, fmt **EXIT:0**,
  native-build **EXIT:0**.
- H8 lines: "after the far wall under rope B went: wall minecraft:air, rope B minecraft:air,
  foot minecraft:air, head minecraft:air"; "the head's loot dropped after the far wall pop: 1 x
  hammock"; "control: the far rope popped with no hammock and dropped a rope (0 -> 1), no
  hammock".

### Package

Unchanged: `comforts.hmod` **166,944 B**, SHA-256
`89289c5dfe388611616d1e2bea372bc979cb6d505900df4398e6ee2ce7281648`, version **0.2.6**
(`package-manifest.txt`: `BUILD_CMP=identical`, both runner builds the delivered sha,
`CHECK_EXIT=0`, `FITS_EXIT=0`; the mirror re-deployed the hosted artifact to the port).
`README.md` travels inside the package, so an evidence-only slice leaves it untouched - a README
edit would change the delivered 0.2.6 bytes.

### Coverage

| Jar family | Verdict |
|---|---|
| supporting rope popped by its far wall with a hammock | **tested** (H8: wall air, rope B air, both halves air, exactly one hammock dropped; the same far wall break with no hammock drops only a rope) |
| supporting rope popped by its near wall with a hammock | **tested** (H6, 0.2.5) |
| bag/hammock waterlogged | **blocked(no-fluid-state-part)** (H7, 0.2.6) |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices (no Rust change; fmt/clippy/test unchanged)

Visual: screenshots read-open 3 frame(s), sha256 102d84f6968d0254abc2f0bfe6d08fd28a4dc3c3a62264eb1a71638ca79d96d6, 87384801cfc9f9bdc52857fe139265fe1d818c7f54c046c7b6e99cee6d9e4d8f, 89f8a6f2c9e688bde0e95b946724807eee597e571d14331e178a22fc10259055, verdict recorded, PNGs deleted

CI: backend=sengi (ROUTE_DECISION backend=sengi kind=full runner_label=sengi-basic-4-ubuntu-2404 run=50086773869); single backend: no other backend tried

## Waterlogged placement slice (2026-12-17) — the rope placed into water (evidence-only)

The 0.2.6 coverage row "rope waterlogged at placement, pickup" executed: the ladder template's
own placement/pickup rule proved in game. **Gate**
(`../_shared/evidence/comforts/slice-comforts-waterlogged-placement-gate.log`): the row quoted
there; `licence-gate.py` exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py` exit 0 (OURS on
main -> Update), PR **#2721** (`Update comforts 0.2.6`) OPEN and **not merged** (`mergedAt`
null), main head 0.2.3, so 0.2.7 is unused - but no version is spent: no product changed
(AGENTS.md "An evidence-only slice is not a version"). Ownership: no build/ctl process on the
port, the newest port mtime was the finished far-rope slice; this session is the only writer.

### H9, in game (the assertion written first)

A fresh pocket: a stone wall, a placement cell beside it, a player column three cells away.
**The dry differential runs first** (so the later water cannot pollute it): the rope places
`waterlogged=false`, breaking it leaves `minecraft:air` and exactly one rope is yielded. Then
the placement cell becomes `minecraft:water` (walled north/south so the source can only flow
east): the rope places `comforts:rope_and_nail[facing=east,waterlogged=true]`, one consumed;
breaking it leaves `minecraft:water[level=0]` and exactly one rope is yielded. The crosshair is
asserted on the rope before each break, so a wall break (whose rope pop would fake both checks)
cannot pass.

No product change: `minecraft:ladder` owns the rule (`getStateForPlacement` sets WATERLOGGED from
the cell's fluid; removal schedules the water back). `src/lib.rs` and `src/runtime.rs` are
untouched; the port stays at 39 unit tests.

### Harness fixes (all `tools/e2e.sh`; each kept with its failing run)

- H8's pre-check counted the partner half's drop: clearing a hammock half makes the pin destroy
  the partner **with its loot** after the earlier item sweep (run 50097858986, sengi). The sweep
  now runs again after the clear.
- H5/H6/H8's control rope assertions read only the floor 6 ticks after the break (run
  50102130812 read `0 -> 0`). They now poll and count **floor + inventory** gain
  (`rope_gain`/`wait_rope_gain`): a picked-up rope is still a yielded rope.
- H2's per-colour head break now aims explicitly and counts floor + inventory delta (run
  50106331059: pink yielded no drop).
- H9's water reads poll (run 50120892370: the read lagged the setblock by a tick and the fail
  message's own read showed the water), and `break_rope_at` keeps the crosshair on the rope,
  fanning the pitch because the rope's declared box is a small nub at the wall.

### Hosted evidence (Tier G queue; `test/github-actions-comforts`, pin 7ec3f5b)

Final acceptance run **50132231653** (`ports/tools/gh-slice.sh`, `ROUTE_DECISION backend=github
kind=full runner_label=ubuntu-24.04`, conclusion **success**, mirrored at
`../_shared/evidence/github-actions-probes/comforts/run-50132231653/`):

- e2e **PASS + EXIT:0** (`e2e-human.log`); inverted SELFTEST **FAIL + EXIT:1** ("SELFTEST:
  expected the bag's NBT to carry a respawn point; ... (selftest, must fail). This exit 1 is the
  proof.", `e2e-selftest.log`).
- ladder: `cargo test` **39 passed, 0 failed**, clippy `-D warnings` EXIT:0, fmt EXIT:0,
  native-build EXIT:0.
- H9 lines: `dry placement: ... -> comforts:rope_and_nail[facing=east,waterlogged=false]`;
  `dry rope: waterlogged=false; broken -> air, 1 rope dropped`; `water placement: ... ->
  comforts:rope_and_nail[facing=east,waterlogged=true]`; `placed into water: waterlogged=true,
  one rope consumed (3 -> 2)`; `after breaking the waterlogged rope: minecraft:water[level=0]`;
  `waterlogged rope broken: minecraft:water back, 1 rope dropped`.

Earlier runs this slice, kept as history: **50097858986** (sengi; H8 partner-half sweep),
**50102130812** (github; H5 control rope), **50106331059** (github; H2 pink head),
**50120892370** (github; H9 water read lag).

### Coverage

| Jar family | Verdict |
|---|---|
| rope waterlogged at placement (water cell -> waterlogged=true) | **tested** (H9: one rope consumed; the dry cell reads false) |
| rope waterlogged at pickup (break -> water back, one rope yielded) | **tested** (H9: `minecraft:water[level=0]` after the break; the dry break leaves air and yields one rope) |

### Package

Unchanged: `comforts.hmod` **166,944 B**, SHA-256
`89289c5dfe388611616d1e2bea372bc979cb6d505900df4398e6ee2ce7281648`, version **0.2.6**
(`package-manifest.txt`: `BUILD_CMP=identical`, `CHECK_EXIT=0`, `FITS_EXIT=0`; the hosted
workflow rebuilt it twice and the mirror re-deployed the identical artifact). `README.md`
travels inside the package, so an evidence-only slice leaves it untouched.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices (no Rust change; fmt/clippy/test unchanged)

Visual: screenshots read-open 3 frame(s), sha256 fc0dc52b77e22f4c7bdb0151a6824811225cd77dee276066b0af70999b97efd7, cc9ccf247a428f7f0c2d8ec6549d0b632ba6ff451e4c2bcc619815b45f10f6e5, 74e5505e57d1bbe70804f8b52a86390918c7c07a7be47dd2b68bb0279f924dfd, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full run=50132231653; earlier queue routes used the sengi/groundbox runner labels on the same GitHub Actions backend, runs 50097858986/50117053374); single backend: no other backend tried

## Sleep-window slice (2026-12-17) — `sleepingBagUse` NONE and DAY_OR_NIGHT proven in game (evidence-only)

The 0.2.6 config table's `sleepingBagUse` row executed: the e2e proved only NIGHT (D: noon
refused) and DAY (D: noon sleeps to the dusk, night refused); NONE and DAY_OR_NIGHT were covered
only by the runtime unit tests. **Gate**
(`../_shared/evidence/comforts/slice-comforts-sleep-window-gate.log`): the row quoted there;
`licence-gate.py` exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py` exit 0 (OURS on main ->
Update), PR **#2721** (`Update comforts 0.2.6`) **MERGED** at 2026-12-17T18:19:47Z, main head
0.2.6, no open comforts MR. 0.2.7 is unused but **no version is spent**: no product changed
(AGENTS.md "An evidence-only slice is not a version"). Upstream re-read at the gate
(`illusivesoulworks/comforts` `5ee1465`, through the recorded FINDINGS.md analysis):
`checkTime` refuses at every hour for `ComfortsTimeUse.NONE`, allows inside the day span for
`DAY_OR_NIGHT` and leaves vanilla's answer otherwise; `runtime::time_check` matches exactly and
its unit tests already cover both values.

### D3, in game (the assertion written first)

One helper (`click_bag_head`) clicks a bag head from two cells away and echoes the
`ctl state` reply; every step asserts `ctl state` `sleeping`.

- First bag, head `-12 93 5`: at 18000 under **NIGHT** (the baseline)
  `sleeping=[-12,93,5]` and the night finishes; under **NONE** the same click at the same hour is
  `sleeping=null` with actionbar
  'You can sleep only at night or during thunderstorms'.
- Second fresh bag (the refused attempt may leave `occupied` set), head `-8 93 5`, under
  **DAY_OR_NIGHT**: at noon it sleeps and the day sleep skips to the dusk
  (`time_of_day 12010` in the family run, `12004` in the acceptance run); at night it sleeps
  again (vanilla's answer).
- Differential: under **NIGHT** the same noon click is `sleeping=null` with the same message, so
  the noon sleep is the DAY_OR_NIGHT value, not a spot that always sleeps.
- `SELFTEST=sleep-window` inverts the NONE expectation and must fail; the generic
  `SELFTEST=1` remains the suite inversion.

### Harness fix

The first hosted run **50141076343** (kept as history) had D3 green but died in G2:
`FAIL: place_bed: ctl place comforts:red_sleeping_bed at -12 93 8 failed: ... no visible face ...
(state: {"screen":"playing","player":[-4.0,93.0,5.0]})` - `place_bed`'s raw `ctl tp` had not
moved the player (the recorded tp trap). `place_bed` now uses the verified `tp_to` (position
check, then the server-authoritative `tp @s` fallback); the green runs' chat shows
"Teleported … to -11.5, 93.0, 6.5" from that fallback. No product change.

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

`ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04` (GH queued: active 31 >=
limit 20; Cloudflare ineligible for a slice; Sengi at capacity 9/8; Groundbox at capacity 7/4;
BuildPulse probe HTTP 401; CircleCI token invalid/suspended).

- Family-inversion run **50145015548** (`selftest_name=sleep-window`, conclusion **success**,
  mirrored at `../_shared/evidence/github-actions-probes/comforts/run-50145015548/`): default e2e
  **PASS + EXIT:0**; the inverted family leg **FAIL** + **EXIT:1** with
  `D3: SELFTEST expected the NONE bag to sleep at night, it refused (selftest: must fail)` -
  the red-first proof that D3 can fail. Ladder: `cargo test` **39 passed, 0 failed**, clippy
  `-D warnings` EXIT:0, fmt EXIT:0, native-build EXIT:0.
- Acceptance run **50149594102** (`selftest_name=1`, conclusion **success**, mirrored at
  `run-50149594102/`): e2e **PASS + EXIT:0**; inverted SELFTEST **FAIL + EXIT:1**
  ("SELFTEST: expected the bag's NBT to carry a respawn point; it does not, so assertion B can
  fail (selftest, must fail). This exit 1 is the proof."). Ladder: 39 passed, 0 failed, clippy
  EXIT:0, fmt EXIT:0, native-build EXIT:0.

### Coverage

| Jar family | Verdict |
|---|---|
| `sleepingBagUse=NONE` | **tested** (D3: the night click refused while the same bag slept under NIGHT) |
| `sleepingBagUse=DAY_OR_NIGHT` | **tested** (D3: noon sleep to the dusk and the night sleep; NIGHT refuses the same noon click) |
| `sleepingBagUse=NIGHT` / `DAY` | **tested** (D, as before) |

### Package and gates

Unchanged: `comforts.hmod` **166,944 B**, SHA-256
`89289c5dfe388611616d1e2bea372bc979cb6d505900df4398e6ee2ce7281648`, version **0.2.6** at
`7ec3f5b46c…`/`e59da909…` (`package-manifest.txt`: two package runs, `BUILD_CMP=identical`, both
runs the delivered sha, `CHECK_EXIT=0`, `FITS_EXIT=0`; `fits`: `7ec3f5b  made for`; the mirror
re-deployed the identical artifact). Final gates: `check-slice.py comforts --strict` exit 0,
`check-e2e-logs.py comforts --strict` 9/9 exit 0, `verify-sdk-package.py comforts` 1/1 exit 0,
`check_261_dialect.py comforts.hmod` exit 0, `gen_hammock.py --check` / `gen_dyed_bags.py --check`
exit 0, `check-skills.py --notes ports/comforts --strict` PASS,
`check-skills.py --vision/--ci` on this report and on this section exit 0.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices (no Rust change; the harness `tools/e2e.sh` only)

Visual: screenshots read-open 6 frame(s), sha256 61008ba2cf7c81a8444ac567e02d643b9f8cf613c03e3ab48eb93133bc10ac8f, 106f20c8cce893b72363544e7006fd3704bb4738aedd6aadec0b5d91c3a37688, fc89b5a8fbaa1a5f06a415683d286c34130c5ca65a4ea79ebb9ddb7009ecfa81, d60093451e9594acc51f9d852bdf275eea414a4b55ea02b24ef96181a718c003, eea15e760509ac488ec530d512f012acd1dc2a01a320617066bdd20a2f39ac0d, 77548e64dbcccc9245ef66ab03cd8554697d3a5b519753514ba203ebad3e17ae, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04 run=50149594102); single backend: no other backend tried

## Wake-offset slice (2026-12-18) — `dayWakeTimeOffset` and `nightWakeTimeOffset` proven in game (evidence-only)

The sleep-window report's `## Next slice` executed: the two wake-time config values the e2e never
varied. **Gate** (`../_shared/evidence/comforts/slice-comforts-wake-offset-gate.log`): the config
rows and the report's `## Next slice` quoted there; `licence-gate.py` exit 0 (LGPL-3.0-or-later rank
1), `dispatch-gate.py` exit 0 (OURS on main -> Update), main head 0.2.6 (`89289c5d…`), no open
comforts PR (#2721 merged 2026-12-17T18:19:47Z). 0.2.7 is unused but **no version is spent**: no
product changed (AGENTS.md "An evidence-only slice is not a version"). Upstream re-read at the gate
(`illusivesoulworks/comforts` `5ee1465`, through the recorded FINDINGS.md analysis): `getWakeTime`
adds `nightWakeTimeOffset` to a day sleeper's coming night and `dayWakeTimeOffset` to the normal
morning, and `checkTime` moves the day span's start/end with the same two values (upstream's names
are swapped relative to the sleep kind; the port follows the code). `runtime::wake_time` and
`runtime::day_span` match exactly and their unit tests already cover both.

### D4, in game (the assertion written first)

Five real sleeps in one phase, each read back from `ctl state`:

- **`dayWakeTimeOffset` on the night wake:** at the defaults the night sleep woke at
  `time_of_day` **11**; with `dayWakeTimeOffset = 1000` the same bag at the same hour woke at
  **1009** (acceptance run; 1011 in the family run) - the morning plus the offset.
- **`dayWakeTimeOffset` on the day span's start:** under the default span (100,11900) a DAY bag
  slept at time 500; with the offset the start is 1100, and the same click at 500 was refused
  (`sleeping=null`, actionbar 'You can sleep only at night or during thunderstorms').
- **`nightWakeTimeOffset` on the day wake:** a noon day sleep woke at `time_of_day` **12010** with
  the offset 0 and at **13010** with `nightWakeTimeOffset = 1000` - the dusk (11999) plus the offset.
- `SELFTEST=wake-offset` inverts the night-wake expectation and must fail; the generic
  `SELFTEST=1` remains the suite inversion.

No product change: `runtime.rs`/`lib.rs` are untouched and the port stays at 39 unit tests.

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

Both runs dispatched with `gh workflow run -f selftest_name=…` (the helper's `dispatch` has no
input for it) and watched/mirrored through `ports/tools/gh-slice.sh`; GitHub Actions is the
backend for both (`ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04`).

- **Red-first family-inversion run 50161108648** (`selftest_name=wake-offset`, conclusion
  **success**, mirrored at `../_shared/evidence/github-actions-probes/comforts/run-50161108648/`):
  default e2e **PASS + EXIT:0**; the inverted family leg **FAIL + EXIT:1**:
  `D4: SELFTEST expected the day offset not to move the night wake, it did (time_of_day 1011) (selftest: must fail)`
  - the proof the new assertion can fail. Ladder: 39 passed / 0 failed, clippy EXIT:0, fmt EXIT:0,
  native-build EXIT:0. (The push-triggered twin 50161039248 was cancelled by the workflow's
  concurrency group when the family run was dispatched.)
- **Acceptance run 50168714473** (`selftest_name=1`, conclusion **success**, mirrored at
  `run-50168714473/`): e2e **PASS + EXIT:0**; inverted SELFTEST **FAIL + EXIT:1** ("SELFTEST:
  expected the bag's NBT to carry a respawn point; it does not, so assertion B can fail
  (selftest, must fail). This exit 1 is the proof."). Ladder: 39 passed / 0 failed, clippy
  EXIT:0, fmt EXIT:0, native-build EXIT:0.

### Coverage

| Jar family | Verdict |
|---|---|
| `dayWakeTimeOffset` (night wake) | **tested** (D4: 11 -> 1009; the offset-0 baseline is in the same phase) |
| `dayWakeTimeOffset` (day span start) | **tested** (D4: the 500 click slept under the default span and was refused with the offset) |
| `nightWakeTimeOffset` (day wake) | **tested** (D4: 12010 -> 13010) |

### Package and gates

Unchanged: `comforts.hmod` **166,944 B**, SHA-256
`89289c5dfe388611616d1e2bea372bc979cb6d505900df4398e6ee2ce7281648`, version **0.2.6** at
`7ec3f5b46c…`/`e59da909…` (`package-manifest.txt`: `BUILD_CMP=identical`, both builds the delivered
sha, `CHECK_EXIT=0`, `FITS_EXIT=0`; `fits`: `7ec3f5b  made for`; the mirror re-deployed the
identical artifact). Final gates: `check-slice.py comforts --strict` exit 0,
`check-e2e-logs.py comforts --strict` 9/9 exit 0, `verify-sdk-package.py comforts` 1/1,
`check_261_dialect.py comforts.hmod` exit 0, `gen_hammock.py --check` /
`gen_dyed_bags.py --check` exit 0, `check-skills.py --notes ports/comforts --strict` PASS,
`--brief` on the refreshed brief PASS, `--vision`/`--ci` on this section and the report exit 0.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices (no Rust change; the harness `tools/e2e.sh` only)

Visual: screenshots read-open 6 frame(s), sha256 3651e72a9197b10c98b6034324063be6fcaf2fad22f4b2d179d3d3c39b1ec8ba, 8873848215071c827d25bc2aeced9716fed42ebed3710cac9955a8bc83de12dc, a8cfa0e2be53ff7f5e5a23367e9a419e2b236c82c46fd0243bbd8948af4d3fbc, 1575b87ae75708433f9c65e06a1703dda5e189ce91cde563a0357e733282d4cb, 56a5e5d491028c216c18545d13c87b05ee7dba26dd131c2796d2fbb2e9dbddc9, c84e50f47ead274f641569fd8bba5f84a64419da2a7cabcc97a83fe974891a57, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04 run=50168714473; the family-inversion run 50161108648 used the same backend and label); single backend: no other backend tried

## Wake-offset-end slice (2026-12-18) — `nightWakeTimeOffset`'s day-span end proven in game (evidence-only)

The wake-offset report's `## Next slice` executed: D4 proved `dayWakeTimeOffset` on the day span's **start**,
but no leg clicked between the default end (11900) and the moved one (12900). **Gate**
(`../_shared/evidence/comforts/slice-comforts-wake-offset-end-gate.log`): the config row and the
`## Next slice` quoted there; `licence-gate.py` exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py`
exit 0 (OURS on main -> Update), main head 0.2.6 (`89289c5d…`), no open comforts PR (#2721 merged
2026-12-17T18:19:47Z), re-checked at recording (`raw.githubusercontent` main entry: 0.2.6,
`gh pr list`: `[]`). 0.2.7 is unused but **no version is spent**: no product changed (AGENTS.md
"An evidence-only slice is not a version"). Upstream re-read at the gate (jar sha256
`6b0fd35a…9615`; FINDINGS.md analysis of `ComfortsEvents.checkTime:61-87`): the day span is
`[100 + dayWakeTimeOffset, 11900 + nightWakeTimeOffset]`, exclusive at both ends;
`runtime::day_span` matches exactly (`start = (100 + day).max(1)`,
`end = (11900 + night).max(start + 1)`) and its unit test `the_day_span_follows_the_offsets`
already covers it.

### D5, in game (the assertion written first)

A fresh bag at time 12000 with `sleepingBagUse = "DAY"`: under the default end it is **refused**
(`sleeping=null`, actionbar 'You can sleep only at night or during thunderstorms'), and with
`nightWakeTimeOffset = 1000` (end 12900) the same click on a fresh bag **sleeps**
(`sleeping=[-8,93,-2]`, actionbar 'Sleeping through this night') and the day sleep skips to the
moved dusk: `time_of_day` **13009** (acceptance) / **13012** (family run), i.e. 11999 + 1000 + the
skip's own few ticks. `SELFTEST=wake-offset-end` inverts the baseline refusal and must fail.

No product change: `src/lib.rs`/`src/runtime.rs` are untouched and the port stays at 39 unit tests.

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

- **Red-first family-inversion run 50198888924** (`ROUTE_DECISION backend=github kind=full
  runner_label=ubuntu-24.04`, conclusion **success**, mirrored at
  `../_shared/evidence/github-actions-probes/comforts/run-50198888924/`): default e2e **PASS +
  EXIT:0**; the inverted family leg **FAIL + EXIT:1**:
  `D5: SELFTEST expected the 12000 click to sleep under the default span, it was refused (selftest: must fail)`
  - the proof the new assertion can fail. Ladder: 39 passed / 0 failed, clippy EXIT:0, fmt EXIT:0,
  native-build EXIT:0.
- **Acceptance run 50203385909** (`ROUTE_DECISION backend=groundbox kind=full
  runner_label=groundbox-2vcpu-ubuntu-2404`, conclusion **success**, mirrored at
  `run-50203385909/`): e2e **PASS + EXIT:0**; inverted generic SELFTEST **FAIL + EXIT:1**
  ("SELFTEST: expected the bag's NBT to carry a respawn point; it does not, so assertion B can
  fail (selftest, must fail). This exit 1 is the proof."). Ladder: 39 passed / 0 failed, clippy
  EXIT:0, fmt EXIT:0, native-build EXIT:0 (`native-7ec3f5b-9d7839de5da6`).

Earlier attempts this slice, kept as history: **50195781182** (failed at D5's head read) and
**50197122712** (failed at D3's head read: the bed faced west, `minecraft:air` at the hardcoded
`+z` neighbour). The fix is `head_near`'s four-neighbour scan (the bed's head follows the
placement facing, which follows the player's yaw), recorded in the harness comment.

### Coverage

| Jar family | Verdict |
|---|---|
| `nightWakeTimeOffset` (day span end) | **tested** (D5: the 12000 DAY click refused at the default end slept at the moved end and woke at `time_of_day` ~12999) |
| `nightWakeTimeOffset` (day wake) | **tested** (D4: 12010 -> 13010) |
| `dayWakeTimeOffset` (night wake, day span start) | **tested** (D4) |

### Package and gates

Unchanged: `comforts.hmod` **166,944 B**, SHA-256
`89289c5dfe388611616d1e2bea372bc979cb6d505900df4398e6ee2ce7281648`, version **0.2.6** at
`7ec3f5b46c…`/`e59da909…` (`package-manifest.txt`: `BUILD_CMP=identical`, both builds the delivered
sha, `CHECK_EXIT=0`, `FITS_EXIT=0`; `fits`: `7ec3f5b  made for`; the mirror re-deployed the
identical artifact). Final gates: `check-slice.py comforts --strict` exit 0,
`check-e2e-logs.py comforts --strict` 9/9 exit 0, `verify-sdk-package.py comforts` 1/1,
`check_261_dialect.py comforts.hmod` exit 0, `gen_hammock.py --check` / `gen_dyed_bags.py --check`
exit 0, `check-skills.py --notes ports/comforts --strict` PASS, `--brief` on the refreshed brief
PASS, `--vision`/`--ci` on this section and the report exit 0.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices (no Rust change; the harness `tools/e2e.sh` only)

Visual: screenshots read-open 6 frame(s), sha256 3a4a10b148ab5df28735000f89efb2a95df0f56ba5b06c14ab39f9d655bbf53b, b39c1e8fbbf72d0778e4bb046c4f964da7e5dca5f4157513d8df57eac4dafcf4, eea9206dead5125453fba6f7fb04445ccc7b741e350ac13ed7a1ca95b7f95dad, 4eadbd56ae5c03dce958b8cc28f1d7c3ee73b26745a5015b0085e71bb8edc5dd, cc301004f779bc69a2f1bf50aa6075ce0c914a23baa343ec548276d7aae7131f, 9ae348e6a9598614a1ce538e22475dc1b62c0dac00efc22e4923f00ff5154224, verdict recorded, PNGs deleted

CI: backend=groundbox (ROUTE_DECISION backend=groundbox kind=full runner_label=groundbox-2vcpu-ubuntu-2404 run=50203385909; the family-inversion run 50198888924 used backend=github runner_label=ubuntu-24.04); single backend: no other backend tried

## Rope-support slice (2026-12-18) — the rope's `supporting` state is real (0.2.7)

The previous `## Next slice`'s remaining family executed: `rope_and_nail`'s remaining semantics,
the rope's support record. The 15 hammock colours and their 32 recipes were already delivered at
0.2.4 (H2/H3) and the vertical-refusal evidence was settled there too (H4), so nothing was
redone: this slice replaces the session-only in-memory support set with upstream's own
`SUPPORTING` block state.

**Gate** (`../_shared/evidence/comforts/slice-comforts-supporting-gate.log`): the family rows
quoted there; `licence-gate.py` exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py` exit 0
(OURS on main -> Update), main head **0.2.6** (`89289c5d…`), no open comforts PR, so **0.2.7 is
unused**. The jar re-read at the gate shows `RopeAndNailBlock`'s state keyed on
`facing,supporting,waterlogged` (16 variants, `supporting=true` drawing `rope_and_nail_s`),
which is upstream's `SUPPORTING` property that the port had recorded as an in-memory deviation.

### What changed

- `data/comforts/horizon/block/rope_and_nail.json` declares
  `state_properties: {"supporting": {"type": "boolean"}}` (default false) on top of the ladder
  template's `facing`/`waterlogged`; `assets/comforts/blockstates/rope_and_nail.json` carries
  all 16 variants. `tools/gen_hammock.py` generates both (`--check` green).
- `src/lib.rs`: the `Mod` no longer keeps a `supporting` set. `place_hammock` reads the two
  ropes' `supporting` properties - a claim counts only while a complete hammock stands
  (`runtime::support_holds`), so a stale claim never blocks a re-hang - and writes
  `supporting=true` on both after a hang. `on_block_destroyed` clears the claim through
  `set_block_property`. A new `RopePart` (`update_shape`) drops a rope's own claim when one of
  its hammock cells changed and no complete hammock remains - the shape update is where
  upstream's `canSurvive` -> `dropHammock` runs, and a wall-pop never reaches the destroy hook.
- `src/runtime.rs`: `support_holds(claimed, foot_half, head_half)` and
  `support_clears(supporting, rope, facing, changed, foot_half, head_half)` with two tests,
  written red first (10 x E0425, run **50268161819**, `EXIT:101`).

### H10, in game (the assertion written first)

Hanging a hammock claims both ropes (`supporting=true`, in the H phase); breaking its head
releases them (`supporting=false`); the re-hang claims them again; and the surviving rope of a
far-wall pop drops its claim through its own shape update (H8). `SELFTEST=supporting` inverts
the claim expectation and must fail.

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

- Red run **50268161819** (ladder only; e2e gated on it): exactly the two new tests failed,
  10 x E0425 (`support_holds`/`support_clears` not found), `EXIT:101`; mirrored at
  `../_shared/evidence/github-actions-probes/comforts/run-50268161819/`.
- Acceptance run **50268915774** (push-triggered on the default ubuntu-24.04 runner,
  conclusion **success**, mirrored at `run-50268915774/`): e2e **PASS + EXIT:0**; inverted
  SELFTEST **FAIL + EXIT:1** ("SELFTEST: expected the bag's NBT to carry a respawn point; it
  does not, so assertion B can fail (selftest, must fail). This exit 1 is the proof.").
  Ladder: `cargo test` **41 passed, 0 failed**, clippy `-D warnings` `EXIT:0`, fmt `EXIT:0`,
  native-build `EXIT:0`.
- H10 lines in that run: "both ropes carry supporting=true while the hammock hangs" (rope A
  `…[facing=east,supporting=false,waterlogged=false]` -> `supporting=true` on the hang),
  "both ropes released their support claim after the head break", "the released ropes
  accepted a hammock again and claim it", "the surviving rope dropped its supporting claim
  after the pop" (H8).
- A sengi-queued dispatch of the red bytes (50263939675) never started and was cancelled
  after 25 minutes; the red run above is the GitHub-hosted re-dispatch of the same bytes.
- Family-inversion run **50273950889** (`selftest_name=supporting`, conclusion
  **success**, mirrored at `run-50273950889/`): default e2e **PASS + EXIT:0**; the inverted leg
  **FAIL + EXIT:1**: `FAIL: H: SELFTEST expected the rope at -13 NOT to carry supporting=true
  after the hang (selftest: must fail)` - the proof the H10 claim assertion can fail. Ladder:
  41 passed / 0 failed, clippy `EXIT:0`, fmt `EXIT:0`, native-build `EXIT:0`; the package it
  built is the same 167,904 B / `ee663f99…`.

### Shots (read-open, verdict recorded, PNGs deleted)

3 frames from run 50268915774 (`red_sleeping_bed.png`, `white_hammock_bed.png`,
`red_hammock_far_rope.png`), each read against the parsed assertion at that point; none
contradicted it. Hashes and verdicts are kept as text in
`../_shared/evidence/comforts/shots-50268915774/verdict.txt`; the PNGs are deleted.

### Coverage

| Jar family | Verdict |
|---|---|
| rope `supporting` state (hang claims, break releases, re-hang re-claims) | **tested** (H10: both ropes true on the hang, false after the head break, true after the re-hang) |
| rope `supporting` cleared by a shape-driven pop | **tested** (H8: the surviving rope reads supporting=false) |
| stale claim ignored while placing | **unit-covered** (`support_holds`; the H2 cycle keeps hanging even when the rope read does not echo the claim) |
| rope waterlogged / wall placement / vertical refusal / drop paths | **tested** (H4, H5-H9, as before) |
| hammock block-entity cloth renderer | **blocked(block-entity-renderer-part)** |
| sleeping-bag item auto-use | **blocked(place-then-sleep)** |
| `hammocksStopPhantoms` | **not ported to an in-game check** (unobservable through `horizon-ctl`) |
| bag/hammock waterlogged | **blocked(no-fluid-state-part)** |
| the rope's `supporting=true` model (`rope_and_nail_s`) | **not ported** (the port draws its own rope model for both states) |

### Package and gates

**Package:** `comforts.hmod` **167,904 B**, SHA-256
`ee663f99d4a5d71a7b0a02b7841297496b1429735c6621948d3629053106320e`, version **0.2.7** at
`7ec3f5b46c…`/`e59da909…`, built twice byte-identical (`package-manifest.txt`:
`BUILD_CMP=identical`, both builds the delivered sha). `check`: `comforts 0.2.7 (native-mod,
format native-1/7ec3f5b…/e59da909…, for 26.3)`, 167904 bytes, `CHECK_EXIT=0`. `fits --build
7ec3f5b`: `7ec3f5b  made for`, `FITS_EXIT=0`. The mirror deployed the hosted artifact to
`ports/comforts/comforts.hmod`.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 3 frame(s), sha256 e42b91d97761890d185657dd1545a3983e459baa0e5b81c7f9f7f1056d39eafc, 007a85dab62498d0071d554b2ba30c823a6c85d881437355ccddf31901677c35, 3eefee6f805e9ad72cdafb4a5721b21305504feeeb4a6472377b5ffa0d001c53, verdict recorded, PNGs deleted

CI: backend=github (push-triggered run 50268915774 on the default ubuntu-24.04 runner); single backend: no other backend tried (the sengi-queued duplicate 50263939675 never started and was cancelled)

## Hammock-refusal slice (2026-12-19) - missing-partner and no-space clicks proven in game (0.2.8)

The hammock coverage row "refusals: no rope / missing partner / no space | **partial**"
executed: the missing-partner and no-space clicks were only unit-covered, the no-rope click was
in game at 0.2.3. **Gate** (`../_shared/evidence/comforts/slice-comforts-refusal-gate.log`):
`licence-gate.py comforts` exit 0 (LGPL-3.0-or-later, rank 1), `dispatch-gate.py comforts` exit 0
(OURS on main -> Update route), main `mods/comforts.toml` newest version **0.2.7** (PR #2891
merged 2026-12-18T11:04:28Z), no open comforts PR, so 0.2.8 is the next unused version. Jar
re-read: `comforts-neoforge-9.0.5+1.21.1.jar`, 422,658 B, sha256 `6b0fd35a…9615`; the three
refusal lang keys are carried (`no_rope`, `missing_rope`, `no_space`).

### What changed (0.2.8 is this slice's product)

The in-game assertion found a real defect, so this slice is a **product change**, not the
evidence-only pass the gap line expected: on a hammock click the client predicted a vanilla bed
placement and shrank the stack, while the server refused and kept it (red run below). `src/lib.rs`
now cancels that prediction in the both-sided `use_item_on_block` path: when the server side is
absent and `hammock_verdict` answers `Err`, the client sets `InteractionResult::Fail` +
`Flow::Cancel` (the click still reaches the server). `src/runtime.rs` is untouched; the port stays
at **41 unit tests**. `tools/e2e.sh` gained the **H11** phase and the `SELFTEST=hammock-refusal`
family inversion; the rope is placed by command (run 50295394904 failed the aim-dependent mount,
not the refusal) and the control asserts the settled world, not the 2-tick reply.

### Red first (hosted)

Run **50283956029** (ladder success; e2e **failure**; the pre-fix source - manifest still
0.2.7 with the H11 harness in it - package 167,775 B `8ef6338d…`):
`FAIL: H11 missing partner: not a clean refusal (want clicked comforts:rope_and_nail, ok=true,
changed=false, no inventory change, state unchanged): … "inventory_change":{"comforts:white_hammock_bed":-1} …`
- the client consumed the hammock on the refused click.

### Green (hosted)

Run **50367425953** (head `9d8ff9d7`, conclusion **success**, mirrored at
`../_shared/evidence/github-actions-probes/comforts/run-50367425953/`): ladder `cargo test`
**41 passed, 0 failed**, clippy `-D warnings` **EXIT:0** (0 warnings), fmt **EXIT:0**, native-build
**EXIT:0**; e2e **PASS + EXIT:0**; family inversion **FAIL + EXIT:1**:
`FAIL: H11: SELFTEST expected the missing-partner click to hang a hammock, it was refused
(selftest: must fail)`.

Measured H11 lines: missing partner ->
`{"ok":true,"changed":false,"inventory_change":{},"block":{…"state":"comforts:rope_and_nail[facing=east,supporting=false,waterlogged=false]"}}`,
actionbar `'There must also be a rope and nail on the other end to hang the hammock'`, stack kept
(client 2, server 2); head cell stone -> same clean refusal, actionbar
`'There is not enough space to fit the hammock'`; foot cell stone -> same; control (both cells
clear) -> foot and head `comforts:white_hammock_bed[facing=east,…,part=foot/head]`, one consumed
(2 -> 1), both ropes claimed (`supporting=true`).

### Coverage

| Jar family | Verdict |
|---|---|
| hammock refusal: missing partner | **tested** (H11: parsed reply ok=true/changed=false/no inventory change on client and server, upstream actionbar, no half placed) |
| hammock refusal: no space (head cell) | **tested** (H11: same clean refusal, `no_space` actionbar) |
| hammock refusal: no space (foot cell) | **tested** (H11: the other branch of the same check) |
| control: a clear partnered pair hangs | **tested** (H11: both halves placed, one consumed, both ropes claimed) |
| hammock refusal: no rope | **tested** (0.2.3, plain-stone click) |
| client prediction on a refused hammock click | **tested** (H11: stack kept on the client, red at 0.2.8-pre-fix run 50283956029) |

### Package and gates

**Package:** `comforts.hmod` **168,458 B**, SHA-256
`16fc0e0be9d6127b4611f4f5d0133477334e0eb808cb26f5911d8e866308ad41`, version **0.2.8** at
`7ec3f5b46c…`/`e59da909…`, 342 entries, built twice byte-identical
(`package-manifest.txt`: `BUILD_CMP=identical`, both builds the delivered sha). `check`:
`comforts 0.2.8 (native-mod, format native-1/7ec3f5b…/e59da909…, for 26.3)`, 168458 bytes,
`CHECK_EXIT=0`; `fits --build 7ec3f5b`: `7ec3f5b  made for`, `FITS_EXIT=0`; the mirror deployed
the hosted artifact to `ports/comforts/comforts.hmod`. Final gates: `check-slice.py comforts
--strict` exit 0, `check-e2e-logs.py comforts --strict` 9/9 exit 0, `verify-sdk-package.py
comforts` 1/1 exit 0, `check-skills.py --notes ports/comforts --strict` PASS, `--vision`/`--ci`
on this section and the report exit 0, `check_261_dialect.py comforts.hmod` exit 0,
`gen_hammock.py --check` / `gen_dyed_bags.py --check` exit 0.

### Changelog (0.2.8)

> **0.2.8 - hammock refusal proven, and the refused click no longer eats the hammock.** A
> hammock click with a missing partner rope or an obstructed foot/head cell is refused with
> upstream's own actionbar text and no block change; the client no longer predicts a vanilla bed
> placement for that refused click, so the stack stays whole on both sides (it shrank on the
> client before). The control hangs the same partnered pair with clear cells, consumes exactly
> one hammock and claims both ropes. No runtime rule changed.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 3 frame(s), sha256 9247b3fc72d2e68826f99cbe1b4e3be02cf5ad112ea29e1dcbeecdadf4a89a41, 9a16e54b77c4e3b475eda4a4520fdc49455fad8ab4576f3095610b3fbd759c9f, cebd610c056421795600de00004f9370b4fef8bba94d8c21c66952a0a49b3d2b, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full run=50367425953); single backend: no other backend tried

## Supporting-model slice (2026-12-19) - the rope's `_s` model carried (0.2.9)

The hammock-refusal section's `## Next slice` executed: the rope's `supporting=true` model, the coverage row "not ported (the port draws its own rope model for both states)". **Gate** (`../_shared/evidence/comforts/slice-comforts-supporting-model-gate.log`): `licence-gate.py comforts` exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py comforts` exit 0 (OURS on main -> Update), main head **0.2.8** (`16fc0e0b…`, the delivered package's sha), no open comforts PR, so **0.2.9 is unused**. Jar re-read at the gate: the jar's blockstate maps every `supporting=true` variant to `comforts:block/rope_and_nail_s`, and the jar carries `models/block/rope_and_nail_s.json` (4,759 B, `92775cb2…`) and `textures/block/nail.png` (129 B, `cd628c95…`).

### What changed

- `tools/gen_hammock.py` carries the supporting model and its nail texture, and selects the blockstate variant by state:
  - `assets/comforts/models/block/rope_and_nail_s.json`: the jar's model with one 26.3 path fix, `minecraft:entity/lead_knot` -> `minecraft:entity/lead_knot/lead_knot` (26.3 moved entity textures into per-entity folders; the 1.21.1 path resolves to nothing). Generated text sha256 `49345e21…`; the pin's model loader supports element/face rotation and `render_type`.
  - `assets/comforts/textures/block/nail.png` carried from the jar (`cd628c95…`).
  - `assets/comforts/blockstates/rope_and_nail.json`: `supporting=true` variants -> `rope_and_nail_s` with the jar's own rotations (north 180, east 270, south none, west 90 - the jar's model is drawn with the wall on its north side); the `false` variants keep the port's model and rotations.
  - `--check` verifies the delivered model's digest and the nail's sha without the jar, like the hammock icons.
- `horizon-mod.toml`/`Cargo.toml` version **0.2.9**; `README.md` (packed into the package) names the `_s` model.
- **No Rust change:** `src/lib.rs` and `src/runtime.rs` are untouched; the port stays at **41 unit tests**.
- Deviation kept: the plain state still draws the port's own rope model (this slice carries only the `_s` model the row names); upstream's plain model remains a separate row.

### H12, in game (the assertion written first)

While the hammock hangs, the variant the shipped blockstate selects for each rope's live state (facing/supporting/waterlogged) must be `comforts:block/rope_and_nail_s` with the jar's y (rope A facing east 270, rope B facing west 90); after the head break both must select `comforts:block/rope_and_nail` (east 90, west 270). A frame of each state is captured in the same leg. `SELFTEST=supporting-model` inverts the expectation and must fail with the workflow's `(selftest: must fail)` marker.

**Red, kept:** run **50468546475** (ladder success, e2e failure): `FAIL: H12: the rope at -13 selects 'comforts:block/rope_and_nail y=90', not comforts:block/rope_and_nail_s y=270 (state supporting)`, `EXIT:1`. (The first attempt 50466010170 died in phase F on an unrelated ctl flake and proved nothing; kept as history.)

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

- Family-inversion run **50469833363** (conclusion **success**, mirrored at `../_shared/evidence/github-actions-probes/comforts/run-50469833363/`): default e2e **PASS + EXIT:0**; family leg **FAIL + EXIT:1**: `FAIL: H12: SELFTEST expected the rope at -13 NOT to select comforts:block/rope_and_nail_s, it did (selftest: must fail)`. Ladder: 41 passed / 0 failed, clippy `-D warnings` EXIT:0, fmt EXIT:0, native-build EXIT:0. Measured H12: `rope at -13: variant 'comforts:block/rope_and_nail_s y=270' (state supporting, expected comforts:block/rope_and_nail_s y=270)`; `rope at -10: variant 'comforts:block/rope_and_nail_s y=90'`; after the break `rope at -13: variant 'comforts:block/rope_and_nail y=90' (state plain …)`; `rope at -10: variant 'comforts:block/rope_and_nail y=270'`.
- Acceptance run **50476228967** (conclusion **success**, mirrored at `run-50476228967/`): e2e **PASS + EXIT:0**; inverted generic SELFTEST **FAIL + EXIT:1** ("SELFTEST: expected the bag's NBT to carry a respawn point; … (selftest, must fail). This exit 1 is the proof."). Ladder: 41 passed / 0 failed, clippy/fmt/native-build EXIT:0.

### Coverage

| Jar family | Verdict |
|---|---|
| the rope's `supporting=true` model (`rope_and_nail_s`) | **tested** (H12: supporting -> `_s` with the jar's y, released -> plain; both frames read-open; red at 50468546475, green at 50469833363/50476228967) |
| the rope's `supporting` state (claim/release/re-claim, shape pop) | **tested** (H10/H8, 0.2.7) |
| hammock refusals, waterlogged rope, drop paths | **tested** (H5-H11, as before) |

### Package and gates

**Package:** `comforts.hmod` **169,925 B**, SHA-256 `4c5995bfbf8392c0d548002e2166f45f2433e5c3699447bb9bc32d9081861fc5`, version **0.2.9** at `7ec3f5b46c…`/`e59da909…`, built twice byte-identical in both runs (`BUILD_CMP=identical`, both builds the delivered sha), `CHECK_EXIT=0` (`comforts 0.2.9 (native-mod, format native-1/7ec3f5b…/e59da909…, for 26.3)`), `FITS_EXIT=0` (`7ec3f5b  made for`); the mirror deployed the hosted artifact to `ports/comforts/comforts.hmod`.

Final gates: `check-slice.py comforts --strict` exit 0, `check-e2e-logs.py comforts --strict` exit 0, `verify-sdk-package.py comforts` exit 0, `check-skills.py --notes ports/comforts --strict` PASS, `--vision`/`--ci` on this section and the report exit 0, `gen_hammock.py --check` exit 0.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/none (no Rust change)

Visual: screenshots read-open 5 frame(s), sha256 da63cd6131ab177144ff8eea51b893c5bd3c15c1cb17742b045550e79fbcb2b4, 9fb1a35c960ab4c1555f8252e09899361598dbb650271eba199a88d4236bd0ce, fd291ea6d9f3db77f1c069160f6ef8933e64aff1687f26d042b1ea8535c6784e, 1d0d87c226d5e489861723848da4d14270d75a51948771685a5e80187c7241fb, 9ab42317ffaaa35bfd7432a07100fda3dd0a1674d17b446db15463d12b23959d, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04 run=50476228967); single backend: no other backend tried (the red run 50468546475 was routed to the Groundbox managed runner label on the same GitHub Actions workflow while GitHub sat at its queued-backlog cap: ROUTE_DECISION backend=groundbox kind=full runner_label=groundbox-2vcpu-ubuntu-2404)

## Plain-model slice (2026-12-19) - the jar's plain rope model carried (0.2.10)

The supporting-model section's `## Next slice` executed: the plain (`supporting=false`) rope
state, the coverage row "the plain state still draws the port's own rope model". **Gate**
(`../_shared/evidence/comforts/slice-comforts-plain-model-gate.log`): `licence-gate.py
comforts` exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py comforts` exit 0 (OURS on main ->
Update), main head **0.2.9** (`4c5995bf…`), no open comforts PR, so **0.2.10 is unused**;
`precheck-mod.py` exits 3 with the continuation-slice verdict ("already ported ... work only
continuation slices"), not a licence refusal. Jar re-read at the gate: the jar's
`models/block/rope_and_nail.json` sha256 `6e2eb0b3…`, its blockstate maps
`facing=east,supporting=false,waterlogged=false` to y=270 (west 90, north 180, south none), and
`textures/block/nail.png` is `cd628c95…` (both rope models share it).

### What changed

- `tools/gen_hammock.py` carries **both** jar rope models with recorded sha256s (plain
  `6e2eb0b3…` -> generated `b1d1591a…`, `_s` `92775cb2…` -> `49345e21…`) and one 26.3 path fix
  (`minecraft:entity/lead_knot` -> `minecraft:entity/lead_knot/lead_knot`; 26.3 moved entity
  textures into per-entity folders). `--check` verifies the delivered digests and the nail's sha
  without the jar.
- `assets/comforts/blockstates/rope_and_nail.json`: the plain variants now carry the jar
  blockstate's own rotations (east 270, west 90, north 180, south none). The port's old plain
  model was drawn with the wall on the opposite side, which is why its rotations were swapped -
  the red run below measured y=90 where the jar says 270.
- `horizon-mod.toml`/`Cargo.toml` version **0.2.10**; `README.md` names both models.
- **No Rust change:** `src/lib.rs` and `src/runtime.rs` are untouched; the port stays at
  **41 unit tests**.

### H13, in game (the assertion written first)

A fresh rope (no hammock) on each wall face: the full `ctl block` state must read
`comforts:rope_and_nail[facing=<f>,supporting=false,waterlogged=false]`, the shipped blockstate
must answer that key with `comforts:block/rope_and_nail y=<jar turn>` (east 270, west 90), and a
frame is captured for read-open in the same leg. `SELFTEST=plain-model` inverts both
expectations.

**Red, kept:** run **50483885154** (ladder success, e2e failure):
`FAIL: H13: the fresh rope at -13 selects 'comforts:block/rope_and_nail y=90', not comforts:block/rope_and_nail y=270`, `EXIT:1`.
(Later run 50492070474 failed in phase H on an unrelated hammock-foot placement flake; kept as history.)

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

- Acceptance run **50496399493** (push-triggered, branch head `47b6e6cb`, conclusion **success**, mirrored at
  `../_shared/evidence/github-actions-probes/comforts/run-50496399493/`): e2e **PASS + EXIT:0**;
  inverted generic SELFTEST **FAIL + EXIT:1** ("SELFTEST: expected the bag's NBT to carry a
  respawn point; it does not, so assertion B can fail (selftest, must fail). This exit 1 is the
  proof."). Ladder: `cargo test` **41 passed, 0 failed**, clippy `-D warnings` **EXIT:0** (0
  warnings), fmt **EXIT:0**, native-build **EXIT:0**, package x2 byte-identical with
  `CHECK_EXIT=0` / `FITS_EXIT=0`.
  H13 lines: `fresh rope at -13: state 'comforts:rope_and_nail[facing=east,supporting=false,waterlogged=false]', variant 'comforts:block/rope_and_nail y=270'`; `fresh rope at -10: state 'comforts:rope_and_nail[facing=west,supporting=false,waterlogged=false]', variant 'comforts:block/rope_and_nail y=90'`.
- Family-inversion run **50500421208** (`selftest_name=plain-model`, a workflow_dispatch of the
  same branch head, conclusion **success**): default e2e **PASS + EXIT:0**; the inverted leg
  **FAIL + EXIT:1**:
  `FAIL: H13: SELFTEST expected the fresh rope at -13 NOT to read the plain state, it did (selftest: must fail)`
  - the proof the H13 assertion can fail. Ladder: every step `EXIT:0`.

### Coverage

| Jar family | Verdict |
|---|---|
| the rope's plain model (`rope_and_nail`) + blockstate rotations | **tested** (H13: full state string and shipped variant, east 270 / west 90; frame read-open; red at 50483885154, green at 50496399493) |
| the rope's `supporting=true` model (`rope_and_nail_s`) | **tested** (H12, 0.2.9) |
| the rope's `supporting` state, waterlogged rope, drop paths, hammock refusals | **tested** (H5-H11, as before) |

### Package and gates

**Package:** `comforts.hmod` **170,370 B**, SHA-256
`384ba51bac8bfded021d157cb0708c88b905feeb37a9ea642c51535e03ae13dd`, version **0.2.10** at
`7ec3f5b46c…`/`e59da909…`, built twice byte-identical (`BUILD_CMP=identical`, both builds the
delivered sha), `CHECK_EXIT=0` (`comforts 0.2.10 (native-mod, format
native-1/7ec3f5b…/e59da909…, for 26.3)`), `FITS_EXIT=0` (`7ec3f5b  made for`); the mirror
deployed the hosted artifact to `ports/comforts/comforts.hmod`.

Final gates: `check-slice.py comforts --strict --shots` exit 0, `check-e2e-logs.py comforts
--strict --shots` 12/12 exit 0, `verify-sdk-package.py comforts` 1/1 exit 0, `check-skills.py
--notes ports/comforts --strict` PASS, `--vision`/`--ci` on this section and the report exit 0,
`check_261_dialect.py comforts.hmod` exit 0 (97 recipe/loot files), `gen_hammock.py --check` /
`gen_dyed_bags.py --check` exit 0.

Gap kept: the packed `README.md` title line still reads "(0.2.9, SDK format)" while the manifest
is 0.2.10 - a cosmetic prose lag; fixing it changes the delivered bytes and needs a new hosted
run, so it is recorded for the next version instead of being spent here.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices (no Rust change; the harness and generated content only)

Visual: screenshots read-open 6 frame(s), sha256 06cc8821dfa51725ae6788386a017d1ca609c4d139d7145dd2cebf5fd641bca1, a86d56d758346850e4928d8de970868e9a05e8158669ca0b37ff1c31c38dfc67, 673182ddc05c8d1e16d32dabaef876ea1fe3e4160051de59cc12542cb8844e1b, fc8fd378c44882cb5ff31f7b66a16be16c5cb6c3df07a6e0cf5088aedb3017bc, a724473bfbff620308248a0b50ba1d7fcb1133480e258195585682384e6cf330, c8067185a049ae2549478a3500795eda0151e05f98402330da2ba8fd04465682, verdict recorded, PNGs deleted

CI: backend=github (push-triggered run 50496399493 on the default ubuntu-24.04 runner; the family-inversion run 50500421208 was a workflow_dispatch of the same branch head); single backend: no other backend tried

## Rest-multiplier slice (2026-12-20) - `restMultiplier` is a real config key (0.2.11)

The 0.2.10 report's `## Next slice` executed: the `restMultiplier` key, hardcoded since slice 1
(`REST_MULTIPLIER` in `src/lib.rs`, "Not configurable in this slice"). **Gate**
(`../_shared/evidence/comforts/slice-comforts-rest-multiplier-gate.log`): `licence-gate.py
comforts` exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py comforts` exit 0 (OURS on main ->
Update), main head **0.2.10** (`384ba51b…`), no open comforts PR, so **0.2.11 is unused**.
Upstream re-read at the gate (`illusivesoulworks/comforts` `5ee1465`): `ComfortsConfig.Server`
declares `restMultiplier` with `defineInRange("restMultiplier", 2.0D, 1.0D, 20.0D)`,
`ComfortsEvents.onWakeUp` stores `wakeTime + timeSlept / restMultiplier`, and `onSleep` refuses
while that tired time is ahead of the clock and `restrictSleeping` is set.

### What changed

- `src/runtime.rs`: `Config.rest_multiplier` (default 2.0), the `restMultiplier` /
  `rest_multiplier` parse arm clamped to upstream's `[1.0, 20.0]` (non-finite keeps the
  default), the default file line, and the pure rule `tired_until_after(now, slept, multiplier)`.
- `src/lib.rs`: the `REST_MULTIPLIER` constant is gone; `player_bed_leave` calls
  `runtime::tired_until_after(now, slept, config.rest_multiplier)`.
- The brief's in-game value `restMultiplier = 1000` is outside upstream's range (the spec
  clamps it to 20), so the leg uses **20**, the maximum, keeping the assertion shape: the same
  distance from the wake, refused at 2.0 and sleeping at 20.
- `horizon-mod.toml`/`Cargo.toml` version **0.2.11**; `README.md` names the key and its title lag
  ("(0.2.9, SDK format)") is fixed.

### TDD

- Red, hosted: run **50540336524** (branch `81e156a`) - ladder failure, exactly the new
  symbols: 5 x `E0425 tired_until_after`, 6 x `E0609 rest_multiplier`, `EXIT:101`; the e2e job
  skipped by the `needs: ladder` gate.
- Green, hosted: run **50540967069** - ladder `cargo test` **43 passed, 0 failed**, clippy
  `-D warnings` EXIT:0 (0 warnings), fmt EXIT:0, native-build EXIT:0; e2e **PASS + EXIT:0**.
  D6: at `restMultiplier=2.0` a sleep of 6006 ticks, the click 600 ticks after the wake refused
  (`sleeping=null`, actionbar 'You are not sleepy yet'; window ~3003); at `20` a sleep of 6000
  ticks, the same click 600 ticks after the wake slept (`sleeping=[-4,93,-3]`; window ~300).
- Family inversion: run **50544195371** (`selftest_name=rest-multiplier`; the push twin
  50544180609 was cancelled by the concurrency group): default e2e **PASS + EXIT:0** (the summary
  line now names D6); the inverted leg **FAIL + EXIT:1**:
  `FAIL: D6: SELFTEST expected the tired click to sleep at restMultiplier=2.0, it was refused (selftest: must fail)`.

### Coverage

| Jar family | Verdict |
|---|---|
| `restMultiplier` key (parse + clamp) | **tested** (unit: 5 -> 5.0, 10.5, 1000 -> 20.0, 0.5 -> 1.0, `nope`/NaN -> 2.0) |
| the tired window after a sleep | **tested** (D6: refused at 2.0 and slept at 20.0 at the same distance from the wake; the not-sleepy actionbar asserted) |
| `SELFTEST=rest-multiplier` inversion | **tested** (run 50544195371: EXIT:1 with the marker) |

### Package and gates

**Package:** `comforts.hmod` **171,100 B**, SHA-256
`127fcc2378dd3c5378f0ff6d546b299891416190169f84c1e64f2c2b94095257`, version **0.2.11** at
`7ec3f5b46c…`/`e59da909…`, 344 entries, built twice byte-identical (`package-manifest.txt`:
`BUILD_CMP=identical`, both builds the delivered sha). `check`: `comforts 0.2.11 (native-mod,
format native-1/7ec3f5b46c2cd06bff377e8080bffef3e7edff19/e59da9094f0c2fdda6c627fe9eff22dec6a906f0,
for 26.3)`, 171100 bytes, `CHECK_EXIT=0`. `fits --build 7ec3f5b`: `7ec3f5b  made for`,
`FITS_EXIT=0`. The mirror deployed the hosted artifact to `ports/comforts/comforts.hmod`.

Final gates: `verify-sdk-package.py comforts` **1/1** exit 0, `check_261_dialect.py
comforts.hmod` exit 0 (97 recipe/loot files), `gen_hammock.py --check` / `gen_dyed_bags.py
--check` exit 0, `check-e2e-logs.py comforts --strict --shots` 12/12 exit 0, `check-slice.py
comforts --strict --shots` exit 0, `check-skills.py --notes ports/comforts --strict` PASS,
`--vision`/`--ci` on this section and the report exit 0.

### Changelog (0.2.11)

> **0.2.11 - `restMultiplier` is a real server config key.** The tired window after a sleep is
> `timeSlept / restMultiplier` (upstream's `defineInRange(..., 2.0, 1.0, 20.0)`), so the default
> keeps the old 2.0 behaviour and a larger value lets players sleep sooner. Proven in game: a
> click 600 ticks after a night sleep is refused at 2.0 with upstream's "You are not sleepy yet"
> and sleeps at 20.0; `SELFTEST=rest-multiplier` inverts the 2.0 refusal and exits 1. The packed
> README's title lag is fixed too.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 7 frame(s), sha256 ac3b83dd7cef9caec3d3bd31a30669b1688bbe6dc58a61b628ae996af2e5aacb, 9ba7af71a63057c9ec31230db49c77e006042f04203b9e08dfe139fa2f9eff36, 0bf72e84dfb460fb2deab7b61e88febce1e639cadad62fcf12cce9567c21e161, ae2b1ee244c49ac03cba5cb1e05040f8aeda7ae4c155d2e0d3a163e273d976db, 8fd8bb23519aa044abf59e17aea34788599922c9d400e37212e3103713e06185, 824adc0363ce1955b3f405eff7821aeaf672ec035f869815cb901003c15357c5, 136624e396a49bcc2a77337c29a3c811ca030a6d31cd2f2a559698ada4c9dda3, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04 run=50544195371; the acceptance run 50540967069 used the same backend and label, and the red run 50540336524 too); single backend: no other backend tried

## Wake-effects slice (2026-12-20) - `sleepingBagEffects` and the luck multiplier ported (0.2.12)

The 0.2.11 report's `## Next slice` executed: the wake effects and the luck multiplier.
**Gate** (`../_shared/evidence/comforts/slice-comforts-wake-effects-gate.log`): the gap line quoted
there; `licence-gate.py comforts` exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py comforts`
exit 0 (OURS on main -> Update), main head **0.2.11** (PR #3119 merged 2026-12-19T22:42:19Z), no
open comforts PR, so **0.2.12 is unused**. The jar is the recorded 422,658 B
`comforts-neoforge-9.0.5+1.21.1.jar`; upstream re-read at the gate
(`illusivesoulworks/comforts` `5ee1465`): `ComfortsConfig.Server` declares
`sleepingBagBreakChanceLuckMultiplier` (`defineInRange(..., 0.0, -1.0, 1.0)`) and
`sleepingBagEffects` (a list validated as `effect;secs;power`), and `ComfortsEvents.onWakeUp`
- for a `SleepingBagBlock`, after `timeSlept > 500` - applies each effect
(`duration * 20`, `power - 1`), subtracts `luckMultiplier * luck` from the break chance when the
multiplier is positive, and breaks the bag on `level.random.nextDouble() < breakChance`.

### What changed

- `src/runtime.rs`: `WakeEffect { id, duration_ticks, amplifier }`; `Config` gains
  `sleeping_bag_break_chance_luck_multiplier` (clamped -1..1) and `sleeping_bag_effects`; the
  `sleepingBagEffects` list parser (seconds clamped 1..1600 then x 20, power clamped 1..4 then
  -1, an unreadable entry skipped) and the `break_chance_percent(chance, multiplier, luck)` rule;
  three new tests (46 runtime+glue tests in total).
- `src/lib.rs`: `player_bed_leave` now applies the effects after a long bag sleep
  (`mod_api::ActiveEffect` through `LivingRef::add_effect`, the effect key resolved with
  `host.effect_key`) and reads the player's `minecraft:luck` attribute into the break rule; the
  break stays a sleeping-bag-only rule (a hammock gets neither effects nor a break).
- `tools/e2e.sh`: the **D7** phase (the header rows and the summary line).
- `horizon-mod.toml`/`Cargo.toml` **0.2.12**; `README.md` (packed) names both keys and drops them
  from its Not-carried list.

### D7, in game (the assertion written first)

The default empty list leaves no `minecraft:speed` after a full bag night. With
`sleepingBagEffects = ["minecraft:speed;10;1"]` the same wake reads `speed` in `ctl state`
(`"189 0"` duration/amplifier in the acceptance run) with duration in (0, 200] and amplifier 0,
the NBT carries `id: "minecraft:speed"`, and at `sleepingBagBreakChance = 100` with
`sleepingBagBreakChanceLuckMultiplier = 1` a luck of 1 keeps the bag while luck 0 breaks it.
`SELFTEST=wake-effects` inverts the presence expectation.

**Red first, hosted (run ids kept as history):** 50550020391 (the new tests and glue did not
exist: 21 compile errors), 50551992558 (fmt: 4 rustfmt diffs), 50559837914 (the round-trip test
caught a real parser bug: the quoted list left a trailing quote on the id), 50560269945 (the same
class on the power field), 50560877096 (fmt on one helper), 50561308698 (e2e: the D7 read used
`.player.effects[].id` as a namespaced id, but the pin's state carries vanilla's bare name
`speed`; the NBT in the same log already proved the effect was applied - a harness read fix, no
product change).

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

- **Green / acceptance: run 50563785146** (`ROUTE_DECISION backend=github kind=full
  runner_label=ubuntu-24.04`, conclusion **success**, mirrored at
  `../_shared/evidence/github-actions-probes/comforts/run-50563785146/`): ladder `cargo test`
  **46 passed, 0 failed**, clippy `-D warnings` **EXIT:0** (0 warnings), fmt **EXIT:0**,
  native-build **EXIT:0**; e2e **PASS + EXIT:0**; inverted generic SELFTEST **FAIL + EXIT:1**
  ("SELFTEST: expected the bag's NBT to carry a respawn point; it does not, so assertion B can
  fail (selftest, must fail). This exit 1 is the proof."). `SHOT_GATE=PASS frames=8`.
- **Family inversion: run 50566745229** (`gh workflow run -f selftest_name=wake-effects`,
  conclusion **success**, mirrored at `run-50566745229/`): default e2e **PASS + EXIT:0**; the
  inverted leg **FAIL + EXIT:1**:
  `FAIL: D7: SELFTEST expected the wake to apply no speed effect, it did (duration 188, amplifier 0) (selftest: must fail)`.

### Coverage

| Jar family | Verdict |
|---|---|
| `sleepingBagEffects` list (parse, clamps, apply on waking) | **tested** (unit: parse/clamp/skip; D7: speed with amplifier 0 and duration in (0,200] after a bag wake, none with the empty default, NBT carries minecraft:speed) |
| `sleepingBagBreakChanceLuckMultiplier` | **tested** (unit: clamp -1..1, only a positive multiplier adjusts; D7: luck 1 cancels a 100% break chance, luck 0 breaks the bag) |
| `SELFTEST=wake-effects` inversion | **tested** (run 50566745229: EXIT:1 with the marker) |
| wake effects on a hammock | **N/A by design** (upstream applies them in the SleepingBagBlock arm only; the port branches on the block class) |
| SLP statistic / sleep-wake/tired-time capability | **not ported** (the tired timer is session state in `PLAYERS`) |

### Package and gates

**Package:** `comforts.hmod` **173,980 B**, SHA-256
`f9a05271866c93d16a351341d4256997fa126d79a659029a5da5773e06f67d39`, version **0.2.12** at
`7ec3f5b46c…`/`e59da909…`, built twice byte-identical (`package-manifest.txt`:
`BUILD_CMP=identical`, both builds the delivered sha). `check`: `comforts 0.2.12 (native-mod,
format native-1/7ec3f5b46c2cd06bff377e8080bffef3e7edff19/e59da9094f0c2fdda6c627fe9eff22dec6a906f0,
for 26.3)`, 173980 bytes, `CHECK_EXIT=0`. `fits --build 7ec3f5b`: `7ec3f5b  made for`,
`FITS_EXIT=0`. The mirror deployed the hosted artifact to `ports/comforts/comforts.hmod`.

Final gates: `check-slice.py comforts --strict --shots` exit 0, `check-e2e-logs.py comforts
--strict --shots` exit 0, `verify-sdk-package.py comforts` 1/1 exit 0, `check_261_dialect.py
comforts.hmod` exit 0, `gen_hammock.py --check` / `gen_dyed_bags.py --check` exit 0,
`check-skills.py --notes ports/comforts --strict` PASS, `--vision`/`--ci` on this section and the
report exit 0.

### Changelog (0.2.12)

> **0.2.12 - wake effects and the luck-adjusted break chance.** `sleepingBagEffects`
> (`effect;duration(secs);power`, upstream's clamps: seconds 1..1600 x 20 ticks, power 1..4 minus
> one) is applied when a sleeper wakes from a long sleeping-bag sleep, and
> `sleepingBagBreakChanceLuckMultiplier` (clamped -1..1) subtracts `multiplier x luck` from the
> break chance, both as upstream's `ComfortsEvents.onWakeUp` does. Proven in game: speed after a
> bag wake with amplifier 0 and duration under 200 ticks and none at the empty default, and a
> 100% break chance that luck 1 cancels while luck 0 breaks the bag; `SELFTEST=wake-effects`
> inverts the effect expectation and exits 1.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 8 frame(s), sha256 20e43d4c77eb84320997af302c043dcf4d69402712b5a09d8fde0adaf18d31b4, 85611591ae1f2ba739f13f85865881fa034f8e3489acf3f136da6db0ae0aad5b, fee7c4d7f07ee4e4cb768bad8d895d95e32d608a4acbc654b942bd68f6c9ab5b, f595d7a733c51078df3528919e23ac8ed47ae7792476482438f34ec3579a430c, 50b5586cb1a7a19564757bcb9fccbda2a4a674e0e859d3d719629ab8d907e144, 1306c27b91700990a51ca56a4bf62da4cd91a5e7f3b1c1b72b6f64a98ec867e4, 4e8d0037094470278d657f3a8b7ddfb42356e879effd1308b7f05efa6ba930d4, 3a9bf15940b4be1b6ec6480d032c075f76aa4df95dfbe70f10d8fb32288314ba, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04 run=50563785146; the family-inversion run 50566745229 used the same backend and label); single backend: no other backend tried

## Tired-attachment slice (2026-12-20) - blocked(player-attachment-not-saved): the tired window does not survive a world restart

The 0.2.12 report's `## Next slice` executed at pin `7ec3f5b`: persist `tired_until`
(upstream's `ISleepData.tiredTime`) through the pin's typed player attachment instead of the
session `PLAYERS` map.

**Gate** (`../_shared/evidence/comforts/slice-comforts-tired-attachment-gate.log`):
`licence-gate.py comforts` exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py comforts` exit 0
(OURS on main -> Update), registry main head **0.2.11**, open PR **#3168**
(`Update comforts 0.2.12`), so 0.2.13 was the next unused version - and is **not spent**
(a blocked/evidence-only result keeps the delivered version). Jar census:
`SleepDataAttachment.class`, `capability/{ISleepData,SleepDataImpl}.class`; upstream `5ee1465`
saves `wakeTime`/`tiredTime`/`sleepTime` as longs and copies the data on death
(`CapabilitySleepData.onPlayerClone`, `isWasDeath`).

### What was attempted (all measured, hosted)

- `TIRED_UNTIL: AttachmentType<i64>` (`comforts`/`tired_until`, codec `{tiredTime: long}`,
  `copy_on_death = true` because upstream copies on death, `sync = false`), read in
  `can_player_sleep`/`can_continue_sleeping`, written in `player_bed_leave`, merged with the
  session copy by `runtime::tired_until_merge`, and retried on `player_tick_post` (the pattern
  a proven port documents for the pin's per-holder store).
- The ladder was green on it (48 unit tests, clippy/fmt/package x2/check/fits), so the code
  compiles and the rules are unit-proven.

### Why it is blocked

The new e2e phase D8: with `restrictSleeping = true` and `restMultiplier = 1`, a full night in
a bag (6000 ticks slept) followed by a quit + relaunch of the same world still sleeps on the
next click, 600 ticks into the tired window.

Measured evidence from run **50608070559** (a temporary debug channel wrote
`<save>/horizon-mod-data/comforts/debug.txt`, printed by the harness, then removed):
- in session: `set uuid=725b97cc... value=29973 result=Ok(())` - the pin accepts the write;
- after the relaunch: `reconcile uuid=725b97cc... saved=None session=0` - a fresh session
  reads nothing back;
- the world's saved player file (`players/data/<uuid>.dat`, plain NBT at this pin) carries no
  `tired_until`/`tiredTime` key, while the probe's control key (`Health`) proves the file was
  read;
- the in-game red on the unchanged 0.2.12 package (run **50574870529**): after the restart
  the click slept (`sleeping=[-6,93,-4]`, actionbar 'Sleeping through this night') exactly as
  on the attempt.

So the player-holder attachment is accepted in memory but is not what the player save writes
at this pin in this environment. The exact pin-side reason was not resolved (the save path
pairs the live attachment map with the owner uuid, and two player identities appear in the
save folder - recorded, not interpreted further). No invented workaround was shipped.

**Outcome:** blocked, no version spent. `src/lib.rs`, `src/runtime.rs`, `tools/e2e.sh`, the
manifest and the README were reverted byte-for-byte to the delivered 0.2.12 sources (diffed
against the sources embedded in `comforts.hmod`), and the delivered package was restored from
the `comforts-0.2.12` release asset (173,980 B, `f9a05271...`). The `test/github-actions-comforts`
branch still carries the blocked attempt's bytes; the next `prepare` force-pushes it.

### Coverage

| Jar family | Verdict |
|---|---|
| `ISleepData.tiredTime` persisted across a world restart | **blocked(player-attachment-not-saved)** (D8 red on 0.2.12 and on the attempt; set Ok, post-restart read None, no saved key) |
| the SLP statistic | **not ported** (unchanged) |
| every other 0.2.12 coverage row | unchanged (tested rows stay tested) |

### Package and gates

Unchanged: `comforts.hmod` **173,980 B**, SHA-256
`f9a05271866c93d16a351341d4256997fa126d79a659029a5da5773e06f67d39`, version **0.2.12** at
`7ec3f5b46c…`/`e59da909…`. Final gates: `check-slice.py comforts --strict --shots` exit 0,
`check-e2e-logs.py comforts --strict --shots` exit 0, `verify-sdk-package.py comforts` 1/1
exit 0, `check-skills.py --notes ports/comforts --strict` PASS, `--vision`/`--ci` on this
section and the report exit 0.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 9 frame(s), sha256 bf5da44ec5c456f1d293d1389111d4767675dd142583bd1a65a3cad600f09282, 1bcabd6f20164bf4d8b0d83b57d22fb220ead85956c8591e15c7b759ee83d5f6, 253310037fdcb9897a5df6a435250f19c73bcbad47cf4d568fb6cbc87da92291, 5803f85cc7b715396ad1fec6bd2c3f192f750ebe8c3eb14636cb9cd4863d202d, 606ff7eb6b8527b62f318af285b547e01f1615ce5aba00c6ab86beec10b9376a, e87074c39761e6689f710b0d09d760e2d8949675865779a84dabe7113ee0c7e6, 79c2d59e9dcade7962f6e07c1e044abbd89bff7d1e16fbae7883fc96bab75309, 15cc3f8724182f5babee05477dd802ae1060e9e1336ebf3c7119d6195888a759, eefa1b59110dc35165026938cff22c0a6e3c772c318a718019ed9cd0e82b0af6, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04 run=50608070559; the earlier runs 50574870529/50597316671 used the same backend and label); single backend: no other backend tried

## Top-up slice (2026-12-20) - the sleep statistic read back in game; the tired-attachment row re-checked at the pin

The 0.2.12 wake-effects report's `## Next slice` first half executed: the SLP statistic,
the sleep custom stat upstream awards as `Stats.SLEEP_IN_BED` (`minecraft:sleep_in_bed`
at 26.3; the brief's `minecraft:times_slept_in_bed`-style id), read back in game after a
bag sleep with a vanilla bed as the differential. The second half - the
`blocked(player-attachment-not-saved)` row - was re-checked at the pin and stays blocked.
**No product bytes changed**: the pin already awards the statistic in its own bed path
(`try_sleep`: `award_custom_stat(slept_in_bed_stat(bed), 1)`), so this is an evidence-only
slice; the delivered 0.2.12 package stands.

**Gate** (`../_shared/evidence/comforts/slice-comforts-topup-gate.log`):
`licence-gate.py comforts` exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py comforts`
exit 0 (OURS on main -> Update), registry main head **0.2.12**, no open comforts PR,
delivered `comforts.hmod` 173,980 B `f9a05271...`, manifest 0.2.12. The jar is the recorded
422,658 B `comforts-neoforge-9.0.5+1.21.1.jar`; upstream re-read at the gate
(`illusivesoulworks/comforts` `5ee1465`): `BaseComfortsBlock.trySleep:211` awards
`Stats.SLEEP_IN_BED`, and the pin's `try_sleep` does the same for every non-straw bed.

### What changed

- `tools/e2e.sh`: the **D9** phase (header rows, the `slp` scoreboard objective on
  `minecraft.custom:minecraft.sleep_in_bed`, the before/after reads around phase A's bag
  night, phase C's vanilla bed night and phase D's refused noon click, a sidebar frame,
  and the `SELFTEST=slp-stat` inversion). The PASS summary names it.
- **No Rust change:** `src/lib.rs` and `src/runtime.rs` are untouched (46 unit tests, the
  same count); no version bump (`horizon-mod.toml`/`Cargo.toml` stay 0.2.12).

### D9, in game (the assertion written first)

A scoreboard objective on the statistic's criterion is the read-back. Measured in run
**50614244844**: `objective slp: {"chat":["Created new objective [slp]"],"ok":true}`;
`bag night: sleep_in_bed 0 -> 1 (delta 1)`; `vanilla bed night: sleep_in_bed 1 -> 2
(delta 1)` - the differential: the vanilla bed moves the same counter by one, so the bag's
one is the game's shared statistic (a port that awarded it a second time would read two);
`refused noon click: sleep_in_bed 2 -> 2 (delta 0)`.

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

- Acceptance run **50614244844** (`ROUTE_DECISION backend=github kind=full
  runner_label=ubuntu-24.04`, conclusion **success**, mirrored at
  `../_shared/evidence/github-actions-probes/comforts/run-50614244844/`): ladder
  `cargo test` **46 passed, 0 failed**, clippy `-D warnings` EXIT:0 (0 warnings), fmt
  EXIT:0, native-build EXIT:0; the package built twice byte-identical
  (`BUILD_CMP=identical`, 173,980 B, `f9a05271...`), `CHECK_EXIT=0` / `FITS_EXIT=0`;
  e2e **PASS + EXIT:0**; inverted generic SELFTEST **FAIL + EXIT:1**;
  `SHOT_GATE=PASS frames=9`.
- Family inversion run **50617894961** (`gh workflow run -f selftest_name=slp-stat`,
  conclusion **success**, mirrored at `run-50617894961/`): default e2e **PASS + EXIT:0**;
  the inverted leg **FAIL + EXIT:1**:
  `FAIL: D9: SELFTEST expected the bag night not to move the sleep statistic, it moved by 1 (selftest: must fail)`.

### The tired-attachment row, re-checked

The pin revision `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` is the revision the block was
measured at (`git rev-parse HEAD`), so the source surface is byte-identical. Exact symbols
(all in the gate log): `AttachmentType` (SDK `horizon-mod-runtime/src/attachments.rs:364`,
codec / `copy_on_death` / `sync`), the player save's `horizon:attachments` key
(`horizon-mod-runtime/src/attachments.rs:123`) written from
`live.unwrap_or(&guest.attachments)` (`lan/playerdata.rs:895-902`) and read back at load
(`lan/playerdata.rs:362-367`), with the owner save passing
`Some(&self.player_state.attachments)` (`game/network/lan/mod.rs:1616`). The standing
measurement (run 50608070559) is unchanged: the set is `Ok(())` in session, the
post-relaunch read is `saved=None`, and the player file carries no `tired_until`/`tiredTime`
while its `Health` control proves the file was read.
**blocked(player-attachment-not-saved)** - the port cannot change the pin's save path, and
no invented workaround is shipped.

### Coverage

| Jar family | Verdict |
|---|---|
| SLP statistic (`minecraft:sleep_in_bed`, upstream's `Stats.SLEEP_IN_BED`) | **tested** (D9: 0 -> 1 after a bag night, 1 -> 2 after a vanilla bed night, 0 on a refused noon click; frames read-open; run 50614244844) |
| `SELFTEST=slp-stat` inversion | **tested** (run 50617894961: EXIT:1 with the D9 marker) |
| `ISleepData.tiredTime` persisted across a world restart | **blocked(player-attachment-not-saved)** (re-checked at 7ec3f5b: same revision and symbols; the D8 red stands) |
| the packed README's "and the SLP statistic" line | **stale prose** (the stat is provided through the engine; the line is inside the delivered package, so it is fixed with the next product build, not this evidence-only slice) |

### Package and gates

**Package:** unchanged - `comforts.hmod` **173,980 B**, SHA-256
`f9a05271866c93d16a351341d4256997fa126d79a659029a5da5773e06f67d39`, version **0.2.12** at
`7ec3f5b46c...`/`e59da909...`; both hosted runs rebuilt it twice byte-identical and
deployed the same bytes (`package-manifest.txt` / `package-deployed.txt` in both run
dirs).

Final gates: `verify-sdk-package.py comforts` 1/1 exit 0, `check-e2e-logs.py comforts
--strict --shots` 12/12 exit 0, `check-slice.py comforts --strict --shots` exit 0,
`check-skills.py --notes ports/comforts --strict` PASS, `--vision`/`--ci` on this section
and the report exit 0, `check_261_dialect.py comforts.hmod` exit 0, `gen_hammock.py
--check` / `gen_dyed_bags.py --check` exit 0.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices (no Rust change; the harness only)

Visual: screenshots read-open 18 frame(s) (9 in each of runs 50614244844 and 50617894961), sha256 27b451122d841ac0959cd510b5792a9e75a9306b5b5d6dd803ef55b246b54f98, be2d146b740c4833deb78cf8726652fd5089d7b92a38c60bcd363725cdcf3e14, 3bfba8f49b4a26c22ad4e30572ef82536873fe4ae0b8a14096e21b6b8bea0034, e44cd1ffa36316c9b230259094455269332b975816d5abf79df2b16ab3f862e9, ae6a7c82ba9d13e04d54f7e83f508ac45c3f4e5aa5769385f439ef4df7b84c79, a63333b47646838d44132bb3bd0279445034912f8e188157f603925b8f7a00c8, de296b5e22d539c8fcc03b473a61ee73700160059ddcdf540e8cabb9c4b46c45, 8ec18e10071134c328df7574da9fbc3e2acfea20fcd855c74cb231be44b43b99, 60833639245564da221408166735da7be570cb2cca373f5ab6b3220e48ad604c, 1ac3494bc85fe9de5039c5bc1cf7bf6786481cee50ab9ae286eb978834c958ba, 631dd66a4e07f9a9eeeac3525f6c9ae4d90ec228fe73c5e06a562b8f67901871, 9929f6b5afe9b44eb4352a04ba45d443bfa3f6e04ac8a7f65c348e1ba8f6836c, d0c3599718e45d5638235ecfa70db3651757b2600317a26943c4ecc473566c9b, 774f42e163b97baf05c5eb8dd3b2d0413dc577b0cc13104bc9c9a0edf9849592, 979c12a9f3f9f0546f4661e17f0e2c772d47c0300aff4e6f10e71d9062aa6202, 7928b05da7412aceb46c307e4c556f3b7e83a405cbb499ec29cdc59b3c87bae9, 9de04307b84ee452607d308ee161ee25d03610b7d70f1ba33c4dd17e3266bbe0, 06eaa47b0e6ab2dad246339b1628297ac09f0da3ae8295116be922c493bc69a1, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04 run=50614244844; the family-inversion run 50617894961 was a workflow_dispatch of the same branch head); single backend: no other backend tried

## Phantom-rest slice (2026-12-20) - the phantom timer proved in game and restored exactly (0.2.13)

The 0.2.12 report's `## Next slice` executed: the phantom-rest restore
(`sleepingBagsStopPhantoms` / `hammocksStopPhantoms`) proved in game through a
`minecraft.custom:minecraft.time_since_rest` scoreboard objective - the coverage row
"the e2e does not exercise it: the phantom timer is not observable through horizon-ctl".
**Gate** (`../_shared/evidence/comforts/slice-comforts-phantom-rest-gate.log`):
`licence-gate.py comforts` exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py comforts`
exit 0 (OURS on main -> Update), registry main head **0.2.12** (`f9a05271...`), no open
comforts PR, so **0.2.13 is unused**. Pin surface re-read at the gate
(`ports/_shared/pins/horizon-7ec3f5b`): `try_sleep` resets the counter when the sleep
starts (`game.rs:8251`) and `count_tick_stats` awards it only out of bed
(`game/interface/stats.rs:227-230`), so at deep sleep the counter is whatever the reset
left - not 100; the scoreboard criterion exists (`horizon-client-core/src/scoreboard.rs:228-233`).

### The defect the new unit test found (red first)

`deep_delta` added `DEEP_SLEEP_TICKS` (100) to the restore: `before + 100 - current`.
That is only right if the counter reads 100 at deep sleep, which the pin never does. The
family rule as a property - `current + deep_delta(before, current) == before` - failed on
the delivered 0.2.12 code:

- Red run **50624395217**: exactly the new test failed (`46 passed; 1 failed`),
  `assertion left == right failed: before 1000, current 0 - left: 1100 - right: 1000`.
  (The first attempt **50623597014** was the test's own compile error, E0689 ambiguous
  numeric type; kept as history, the run after the type annotation is the red.)
- Fix: `deep_delta = before.saturating_sub(current)` (the `DEEP_SLEEP_TICKS` constant is
  gone; `leave_delta` was already exact). The older test's expected values follow.
- `src/runtime.rs` is untouched; the port is at **47 unit tests** (46 + 1).

### D10, in game (the assertion written first)

A `tsr` objective on `minecraft.custom:minecraft.time_since_rest` (created with `slp`).
- default `sleepingBagsStopPhantoms=true`: the counter drops over a bag night
  (`7238 -> 10`) - vanilla's reset stands;
- `sleepingBagsStopPhantoms=false`: the wake reads at or above the pre-sleep value
  (`312 -> 340`, delta 28 = the wake's own ticks; the pre-fix +100 would read ~412) and
  the delta must stay under 90;
- `hammocksStopPhantoms=false` for a noon hammock sleep on the H11 control hammock:
  `568 -> 598` (delta 30).
`SELFTEST=phantom-rest` inverts the false expectation and must fail.

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

- Acceptance run **50627153412** (`ROUTE_DECISION backend=github kind=full
  runner_label=ubuntu-24.04`, conclusion **success**, mirrored at
  `../_shared/evidence/github-actions-probes/comforts/run-50627153412/`): ladder
  `cargo test` **47 passed, 0 failed**, clippy `-D warnings` EXIT:0 (0 warnings), fmt
  EXIT:0, native-build EXIT:0; the package built twice byte-identical
  (`BUILD_CMP=identical`, `CHECK_EXIT=0`, `FITS_EXIT=0`); e2e **PASS + EXIT:0**;
  inverted generic SELFTEST **FAIL + EXIT:1** ("SELFTEST: expected the bag's NBT to
  carry a respawn point; ... (selftest, must fail). This exit 1 is the proof.");
  `SHOT_GATE=PASS frames=10`.
- Family inversion run **50630779027** (`gh workflow run -f selftest_name=phantom-rest`,
  conclusion **success**): default e2e **PASS + EXIT:0**; the inverted leg
  **FAIL + EXIT:1**: `FAIL: D10: SELFTEST expected the restore not to put the phantom
  timer back, it did (312 -> 340) (selftest: must fail)`. Ladder: 47 passed / 0 failed,
  clippy/fmt/native-build EXIT:0; the package is the same 174,144 B / `77ed2440...`.
- Kept as history: **50623597014** (the test's compile error), **50624973460** (e2e
  aborted at phase E on a raw `ctl tp`; the harness now uses the verified `tp_to` there
  and echoes the interact reply - the recorded negative-arg trap. Ladder green, package
  already deployed).

### Coverage

| Jar family | Verdict |
|---|---|
| `sleepingBagsStopPhantoms=true` (vanilla reset stands) | **tested** (D10: 7238 -> 10) |
| `sleepingBagsStopPhantoms=false` (the restore) | **tested** (D10: 312 -> 340, delta 28 < 90; the exact rule unit-proved) |
| `hammocksStopPhantoms=false` (the restore) | **tested** (D10: 568 -> 598, delta 30) |
| `deep_delta` exactness | **tested** (unit: `current + deep_delta(before, current) == before`; red run 50624395217) |
| `SELFTEST=phantom-rest` inversion | **tested** (run 50630779027: EXIT:1 with the marker) |

The 0.1.0-era deviation line "The e2e does not exercise it" is superseded by D10.

### Package and gates

**Package:** `comforts.hmod` **174,144 B**, SHA-256
`77ed2440453b72812d019b78c55dae975f11bcd16adaf30b172f325ed2ac05d8`, version **0.2.13** at
`7ec3f5b46c…`/`e59da909…`, built twice byte-identical (`package-manifest.txt`:
`BUILD_CMP=identical`, both builds the delivered sha). `check`: `comforts 0.2.13 (native-mod,
format native-1/7ec3f5b46c2cd06bff377e8080bffef3e7edff19/e59da9094f0c2fdda6c627fe9eff22dec6a906f0,
for 26.3)`, 174144 bytes, `CHECK_EXIT=0`; `fits --build 7ec3f5b`: `7ec3f5b  made for`,
`FITS_EXIT=0`. The mirror deployed the hosted artifact to `ports/comforts/comforts.hmod`.
`README.md` (packed): the title is 0.2.13 and the stale "and the SLP statistic" Not-carried
line is gone.

Final gates: `check-slice.py comforts --strict --shots` exit 0, `check-e2e-logs.py
comforts --strict --shots` exit 0, `verify-sdk-package.py comforts` 1/1 exit 0,
`check-skills.py --notes ports/comforts --strict` PASS, `--vision`/`--ci` on this section
and the report exit 0.

### Changelog (0.2.13)

> **0.2.13 - the phantom timer is restored exactly.** `sleepingBagsStopPhantoms=false`
> (and `hammocksStopPhantoms=false`) puts `time_since_rest` back to the value read before
> the sleep; the restore used to overshoot it by 100 ticks. Proven in game through a
> scoreboard objective on the statistic: a default bag night drops the counter
> (7238 -> 10), the disabled key leaves it at the pre-sleep value plus the wake's ticks
> (312 -> 340; hammock 568 -> 598), and `SELFTEST=phantom-rest` inverts that and exits 1.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 20 frame(s) (10 in each of runs 50627153412 and 50630779027), sha256 5901157a2064446e327bd33d0f9e4178d3e5b7fa69369a135655045cafe911fe, d3866ba39f1e49fcd9338970452f4b70571085910c663556dc6641363fda9ede, b70f019422ff32483246a035705b0a4373005ce0d951389d56d52ab7c85cfd48, f9b76cd37272cc4dad33f9bfee326c40a99a054b05e27f021b1cbb3316c40f31, 3d1cc9d977fbdf4c23b333cfef2f2ba2dff98d03355c3a565f8205caa5c52b0a, f161c7600b78742203aa7b523e2bec17a12f0f0a79d969e80ef4f9d6211580e6, 2c9ec3cef10c937b8195ac0e6b9f9d0cf0b69d7a4169d85080d808fb6ab32523, 12bd49946159feed3dd750e7812ab7606e7ac9c9d331addb423b12c5619d58db, 97c00a6d0ee3ede8518bf7ba4389a3b851c76b2e8d17e38efcb72236e8b97134, 812dd326336d120c5ee4b015bdc3ae0317de8eee271bdfe0fa1820ebce721e1e, 3ff80550f5bc9888649f22d161b05c8e19c7f3533ece5af2f402b3ed9de917fd, 98452ca32039e244754aca46149a0eb20577d10cca84fe03e3409982fbe1757a, 34af8a40ab5cf192245489718ddfa87674a456df42f88d907e1c79314f8e72cc, f48cd9edd9d0bf3e78ca301545b985bd1a352a31cba3f5c4d1ca49428ba863b7, 7f5f1156074e325ee97f790e660d6bd6d6a3d8828b1cf17223500e818b258b30, a53c81b4c9b60a8113258f86cedec3b8460c575ab5139e8101f9c943322206cd, 1b5972e393d9cc47bda50ff7a775a291738d69be7655a9cfa5789a9d5909746f, 2fbcad70d302d976a13b62105ad7aa21d1b20fe23a4cf6b691d5c93084e87b6f, 8623b1d242b4c17dd2571a1c1dd9208749ba04444052631ebbba2ef295031319, 620a927955a26bb03381cd23ab4c29e27ca75a8a354c64ae116a22fc37e1ca56, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04 run=50627153412; the family-inversion run 50630779027 was a workflow_dispatch of the same branch head, and the red runs 50623597014/50624395217 and the aborted e2e 50624973460 used the same backend and label); single backend: no other backend tried

## Hammock-window slice (2026-12-20) - `hammockUse` NONE and DAY_OR_NIGHT proven in game (evidence-only)

The 0.2.13 report's `## Next slice` executed: the hammock's remaining time-window values,
`hammockUse = "NONE"` and `"DAY_OR_NIGHT"` - the only two never exercised in game (D3 proved the
bag's NONE/DAY_OR_NIGHT; the hammock had DAY at noon and the night refusal). **Gate**
(`../_shared/evidence/comforts/slice-comforts-hammock-window-gate.log`): `licence-gate.py
comforts` exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py comforts` exit 0 (OURS on main ->
Update), registry main head **0.2.13** (`77ed2440...`), no open comforts PR, delivered
`comforts.hmod` 174,144 B `77ed2440...`, manifest 0.2.13. **No version is spent**: no product
changed (AGENTS.md "An evidence-only slice is not a version"). The jar is the recorded 422,658 B
`comforts-neoforge-9.0.5+1.21.1.jar` (sha256 `6b0fd35a...9615`); `ComfortsConfig$Server` declares
`hammockUse` and `ComfortsTimeUse` carries NONE/DAY/NIGHT/DAY_OR_NIGHT.
`runtime::block_time_check` already reads `hammock_use` for a hammock and its unit tests cover
the values (`the_hammock_time_check_uses_hammock_use_not_the_bags` flips NONE,
`parsing_reads_the_hammock_keys` parses DAY_OR_NIGHT), so **no Rust changed**; the port stays at
47 unit tests.

### H14, in game (the assertion written first)

On the H11 cells (`HFOOT`/`HHEAD` between the partnered rope pair), a fresh unoccupied hammock
pair is placed by command per leg (the family is the time window, not the hang - H/H2 prove the
hang - and H11 places its ropes by command for the same reason), the player is teleported by
command and every `ctl` reply is echoed:

- **NONE at noon:** the click is refused - `sleeping=null`, the interact reply `ok=true,
  changed=false, inventory_change={}`, the actionbar 'You can sleep only at night or during
  thunderstorms' (the pin's `block.minecraft.bed.no_sleep` text for `not_possible_now`).
- **DAY at the same hour (control):** the same hammock at the same spot sleeps
  (`sleeping=[-11,93,2]`, 'Sleeping through this night') and the day sleep skips to the dusk
  (`time_of_day` 12008).
- **DAY_OR_NIGHT:** sleeps at noon (woke at `time_of_day` 12008) and at night (woke on the
  morning, `time_of_day` 7).
- `SELFTEST=hammock-window` inverts the NONE expectation and must fail.

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

- **Family-inversion run 50665981372** (conclusion **success**, mirrored at
  `../_shared/evidence/github-actions-probes/comforts/run-50665981372/`): default e2e **PASS +
  EXIT:0**; the inverted leg **FAIL + EXIT:1**: `FAIL: H14: SELFTEST expected the NONE hammock
  to sleep at noon, it refused (selftest: must fail)`. Ladder: `cargo test` **47 passed, 0
  failed**, clippy `-D warnings` EXIT:0, fmt EXIT:0, native-build EXIT:0; `SHOT_GATE=PASS
  frames=11`.
- **Acceptance run 50674919464** (conclusion **success**, mirrored at `run-50674919464/`): e2e
  **PASS + EXIT:0**; inverted generic SELFTEST **FAIL + EXIT:1** ("SELFTEST: expected the bag's
  NBT to carry a respawn point; it does not, so assertion B can fail (selftest, must fail). This
  exit 1 is the proof."). Ladder: 47 passed / 0 failed, clippy/fmt/native-build EXIT:0;
  `SHOT_GATE=PASS frames=11`.
- Kept as history: **50643051586** (the first H14 attempt died on an unguarded ctl call whose
  reply was hidden; the harness now places the pair, teleports by command and echoes every
  reply), **50648072304** (H9's waterlogged drop-count flake: 0 after 40 ticks), **50654173445**
  (the SELFTEST branch was written the wrong way round, so the inverted leg passed and the run
  failed).

### Harness changes (`tools/e2e.sh`)

- The **H14** phase (header row, the `SELFTEST=hammock-window` usage line, the PASS summary
  clause).
- H14 places the hammock pair deterministically at the H11 cells, teleports by command and
  echoes every `ctl` reply (the first attempt's failure was undiagnosable because an unguarded
  call's reply went to /dev/null).
- H9's waterlogged drop count now polls 8 x 10 ticks (was 4) and prints the floor/inventory
  numbers on failure (run 50648072304 read 0 after 40 ticks).

### Coverage

| Jar family | Verdict |
|---|---|
| `hammockUse=NONE` | **tested** (H14: the noon click refused with `sleeping=null` and the not-possible-now actionbar, while the same hammock at the same hour slept under DAY) |
| `hammockUse=DAY_OR_NIGHT` | **tested** (H14: noon sleep to the dusk, night sleep) |
| `hammockUse=DAY` | **tested** (H: noon sleep to the dusk, night refusal) |
| `SELFTEST=hammock-window` inversion | **tested** (run 50665981372: EXIT:1 with the marker) |
| the bag's `sleepingBagUse` values | tested (D/D3, as before) |

### Package and gates

Unchanged: `comforts.hmod` **174,144 B**, SHA-256
`77ed2440453b72812d019b78c55dae975f11bcd16adaf30b172f325ed2ac05d8`, version **0.2.13** at
`7ec3f5b46c...`/`e59da909...`; both hosted runs rebuilt it twice byte-identical
(`package-manifest.txt`: `BUILD_CMP=identical`, both builds the delivered sha, `CHECK_EXIT=0`,
`FITS_EXIT=0`) and the mirror re-deployed the same bytes. Final gates: `check-slice.py comforts
--strict --shots` exit 0, `check-e2e-logs.py comforts --strict --shots` exit 0,
`verify-sdk-package.py comforts` 1/1 exit 0, `check-skills.py --notes ports/comforts --strict`
PASS, `--vision`/`--ci` on this section and the report exit 0.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices (no Rust change; the harness only)

Visual: screenshots read-open 11 frame(s), sha256 a31eae4f2095885c025f9d15788ceb1d9c76e6cd15988c64c4eaf72cfea013c6, 66c31dbfde084ecdf6157f0f5fc746010026db34fb29a1083dbdd103d3a3a290, 64c74de6a0b4bd46f3c7d1042f41b0c50ec1a5f86e256313a6e8e25d56201713, b57fadf5ed3098b6c6d2cd3397e0d618059d85269fe58c10494f97e0db414e40, bae769be352373d379a72091a41aff54db94775a33ef69fd3d4cd7e98ff75f54, 6ffc336be1794248b14e0fedf324860cc2755f9c11ccaa8960013e8f1b919476, f54c438b9a8f49df4cf4d3a9c0c614ae4c209a8f70c3d5cb41201166f94ab53b, 38bf0c0084f42fa369850a0c8028678174a218ebcc16fa5327acfe7a17e6a45e, 1fb530c01c880f1fcc0eb9c3f801908faf9a830995f73de6aef3503a632624ce, bba0ee5f6830d983f29779d985a1d034f4f7977c6714c5e7ec46ad6144f1ed2f, 34b29083cc5d5fa8e0c68eeda83a526b5b1a7f8fc72f936502f6751918808a16, verdict recorded, PNGs deleted

CI: backend=github (GitHub Actions on the default ubuntu-24.04 runner, dispatched with `gh workflow run -f selftest_name=...` because the helper's dispatch has no input for it; watch-status backend=github, acceptance run=50674919464, family-inversion run=50665981372; runs 50643051586/50648072304/50654173445 kept as history); single backend: no other backend tried

## Hammock-exempt slice (2026-12-21) - the hammock's break/effect exemption proven in game (evidence-only)

The previous `## Next slice` executed: the coverage row "hammock break chance / luck / wake
effects | N/A by design (upstream breaks only sleeping bags; the port branches on the block
class)" - a claim with no in-game proof. **Gate**
(`../_shared/evidence/comforts/slice-comforts-hammock-exempt-gate.log`): `licence-gate.py
comforts` exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py comforts` exit 0 (OURS on main ->
Update), registry main head **0.2.13** (`77ed2440...`), no open comforts PR, delivered
`comforts.hmod` 174,144 B `77ed2440...`, manifest 0.2.13. **No version is spent**: no product
changed (AGENTS.md "An evidence-only slice is not a version"). Upstream re-read at the gate
(jar sha256 `6b0fd35a...9615`; FINDINGS.md analysis of `ComfortsEvents.onWakeUp:128-204`): the
effects and the break roll run only for a `SleepingBagBlock`, after `timeSlept > 500`.

### H15, in game (the assertion written first)

With `sleepingBagBreakChance = 100` and `sleepingBagEffects = ["minecraft:speed;10;1"]`, a
hammock noon sleep leaves **both halves standing** (`foot/head 'comforts:white_hammock_bed'`)
and applies **no effect** (`player.effects` `[]`), while a bag night at the SAME config is the
positive control: its head cell is air after the wake and it carries `minecraft:speed`
(`179 0`, duration/amplifier). The same config in both arms proves the hammock's survival is
the block-class branch, not a dead config. `SELFTEST=hammock-exempt` inverts the survival
expectation and must fail.

### Harness

- `tools/e2e.sh`: the H15 phase (header block, the `SELFTEST=hammock-exempt` usage line, the
  PASS summary clause) and one more frame (`hammock_exempt.png`). The pre-edit inspection the
  owner's screenshot ruling asks for: the harness already launches with `--offscreen` and had
  12 `ctl screenshot` calls into `SHOT_DIR`; this slice adds the 13th in the same default leg
  (no harness defect to fix).
- No Rust change: `src/lib.rs` and `src/runtime.rs` are untouched; the port stays at **47
  unit tests** (the H15 assertion is harness-only, and it can fail - the red run and the
  SELFTEST run below prove it).

### Red first (hosted)

Run **50681744226** (ladder success, e2e failure, branch `5b125ed`): H15 itself was green
(hammock survived, `effects []`, hammock frame captured) but the bag control line
`[ "$(block_of "$d15_head")" = ... ]` had unquoted expansions and died
`tools/e2e.sh: line 366: $2: unbound variable` -> `FAIL: line 366: 'jq -r '.state // ""'' exited 1`,
`EXIT:1`. The reply object was still logged: the bag had broken and carried speed - the
assertion was right, the call was not. Fixed: `block_of $d15_head` / `block_state $d15_head`
(the id is one word). No product change.

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

- **Green / acceptance: run 50698618573** (push-triggered default run on the fixed bytes,
  branch head `1135bfc`, `ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04`,
  conclusion **success**, mirrored at
  `../_shared/evidence/github-actions-probes/comforts/run-50698618573/`): ladder `cargo test`
  **47 passed, 0 failed**, clippy `-D warnings` EXIT:0, fmt EXIT:0, native-build EXIT:0; the
  package built twice byte-identical and deployed unchanged (174,144 B, `77ed2440...`,
  `CHECK_EXIT=0`, `FITS_EXIT=0`); e2e **PASS + EXIT:0**; inverted generic SELFTEST
  **FAIL + EXIT:1** ("SELFTEST: expected the bag's NBT to carry a respawn point; ... (selftest,
  must fail). This exit 1 is the proof."); `SHOT_GATE=PASS frames=12`.
  H15 lines: `noon with breakChance=100 (hammock): sleeping=[-11,93,2]`;
  `H15 hammock noon: woke, day_time 12004, time_of_day 12007`;
  `hammock after a noon sleep at breakChance=100 + speed: foot 'comforts:white_hammock_bed',
  head 'comforts:white_hammock_bed', effects []`;
  `H15 bag at breakChance=100 + speed: woke, day_time 18010 -> 24016, time_of_day 18`;
  `bag after a night at the same config: head '-16 93 10' is air, minecraft:speed '179 0'`.
- **Family inversion: run 50687536934** (`gh workflow run -f selftest_name=hammock-exempt`
  of the same branch head, conclusion **success**, mirrored at `run-50687536934/`): default
  e2e **PASS + EXIT:0**; the inverted leg **FAIL + EXIT:1**:
  `FAIL: H15: SELFTEST expected the hammock to break at sleepingBagBreakChance=100, it
  survived (selftest: must fail)` - the proof the H15 survival assertion can fail. Ladder:
  47 passed / 0 failed, clippy/fmt/native-build EXIT:0.

### Coverage

| Jar family | Verdict |
|---|---|
| hammock break chance / luck / wake effects | **tested** (H15: at breakChance=100 + speed the hammock halves stand and no effect is applied; the bag at the same config breaks and carries speed; red 50681744226 harness error, green 50698618573, `SELFTEST=hammock-exempt` 50687536934) |
| `SELFTEST=hammock-exempt` inversion | **tested** (run 50687536934: EXIT:1 with the marker) |
| the bag's own break/effect arm | tested (D7/E, as before) |

### Package and gates

**Package:** unchanged - `comforts.hmod` **174,144 B**, SHA-256
`77ed2440453b72812d019b78c55dae975f11bcd16adaf30b172f325ed2ac05d8`, version **0.2.13** at
`7ec3f5b46c...`/`e59da909...`; both hosted runs rebuilt it twice byte-identical and deployed
the same bytes (`package-manifest.txt` / `package-deployed.txt`).

Final gates: `check-slice.py comforts --strict --shots` exit 0, `check-e2e-logs.py comforts
--strict --shots` exit 0, `verify-sdk-package.py comforts` 1/1 exit 0, `check_261_dialect.py
comforts.hmod` exit 0, `gen_hammock.py --check` / `gen_dyed_bags.py --check` exit 0,
`check-skills.py --notes ports/comforts --strict` PASS, `--vision`/`--ci` on this section and
the report exit 0.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices (no Rust change; the harness only)

Visual: screenshots read-open 24 frame(s) (12 in each of runs 50698618573 and 50687536934), sha256 51b630381914d005ea9ce09b5807fb54f0d4c348b30a6f9e74626eb4cf974c0d, 36381d9fccea0a7232976948177e73bcd49dd91b1b7eb397f5eb645c23b1a078, 0e196ecb754a899d4e2f13ea1906c3f5c368e8bf14720358a1c7f940aabc531d, 34bf2fff6c358fc35f46c4670c5770f8f9481198ec8aefcdfb5e35222e0997b7, 73f8439072ed9d3e8b5d7be576ba289a78d79b1b904cde6826a8fbf7ee3cd518, c434f436e7d09f1e8cf74569050037dd98148699ce86cfa8bd4e83f3e75545de, 6f6bc95d4e36f475d216dab0207a2ba33c37543419c3a68ebd50d0789f3b4796, 518bd3cdbdc65fc2fad7be85991bbca5f64410ab2ce65dedcfc7053f5bd0dbf4, 0fee2c9e6febb9a8b693fed286b524a3f7daa4ddd5f5af79c9f1d0f70fe8934c, e32b8af08f784d28a4d08165a77ed8aa8e721ba1eaf9198c0e9af00e5e1ca8f6, 718bcec2a515f55cff177b0d642115f34391fc7e4ea107d71e99d7e692d0d0e8, 1207037581428857fcbfe7d6b7f44efae1dccba55fc822a327327a232d4a8f7f, 63df7fe99172cb2fce07317368696b256989c284384c607b24b04bba9d321e36, 4ca10d03fcb76d74bbf1fc34de5552e6fff0f70fd43d2d6427b950aadd81e3bc, a6e29a70fc5dd0f24645340c27882db4343ee05a951e656889412284d16d4571, 9fc3fb9d35340676240c930a134ac4d5690d3c78571f71edfc57db8c419dd807, 63df4d6caa0b2daadc9c1026be95787e352dbb7c8b38c26cac7c4b986732fcf7, 1d8e1e046ae890aac947f23b58256f32e299ca6bb4c765ddb6b4273fb285bb05, caff92c5de7c47688bd677cdc71609ab6e2716205809eba797b597d57722b5cc, 4ff86828fb0a73be5b3d7c8ff3b3278c74208dd54a570cf12aef3253aacf1005, 1f8df6ff0e0ccc8f7ce4d51b4cad825928718e196d59d9d65c60da0da2944040, df297926858c5fd96351398eae3bad7ca1934dae271955dcfb5e0a0253444bd3, 68158f0f427c8235df77d9330b05f28dd7e7802c6809c2897868513ab3141168, e8e2825f6dc3e03730ef97d34b4a6db4ab4cae92842937599a2012be3ef174af, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04 run=50698618573; the family-inversion run 50687536934 was a workflow_dispatch of the same branch head and the red 50681744226 used the same backend and label); single backend: no other backend tried

## Phantom-default slice (2026-12-21) - the hammock's default arm of the phantom differential proven in game (evidence-only)

The 0.2.13 report's `## Next slice` executed: the hammock's own `minecraft:time_since_rest`
restore is **skipped** when `hammocksStopPhantoms` is left at its default. D10 already proved the
false arm (the restore) and the default arm only for the bag; the hammock had no default-arm
differential. **Gate** (`../_shared/evidence/comforts/slice-comforts-phantom-default-gate.log`):
`licence-gate.py comforts` exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py comforts` exit 0
(OURS on main -> Update), registry main head **0.2.13** (`77ed2440...`), no open comforts PR,
delivered `comforts.hmod` 174,144 B `77ed2440...`, manifest 0.2.13. **No version is spent**: no
product changed (AGENTS.md "An evidence-only slice is not a version"); the harness is not packed.

### What changed (`tools/e2e.sh` only)

- The **D10** default hammock arm: a fresh unoccupied pair is placed at the H11 cells, the time
  is set to noon, `wait_tsr_over 300` reads the counter, the hammock head is clicked and the
  sleep finishes; with the default `hammocksStopPhantoms=true` the wake must read **below** the
  pre-sleep value (vanilla's reset stands), beside D10's existing `hammocksStopPhantoms=false`
  restore arm - both arms in one run.
- `SELFTEST=hammock-phantom-default` inverts the drop expectation and must fail with the
  workflow's `(selftest: must fail)` marker.
- The D10 header block, the SELFTEST usage list and the PASS summary clause updated.
- **No Rust change:** `src/lib.rs` and `src/runtime.rs` are untouched; the port stays at **47
  unit tests**. The rule was already unit-covered (`a_hammock_sleeper_is_a_day_sleeper_at_the_defaults`,
  `the_deep_sleep_restore_puts_the_pre_sleep_value_back`); this slice gives it its in-game proof.

### D10, in game (the assertion written first)

Acceptance run 50712067974: default hammock noon sleep `824 -> 10` (the drop), the false arm at
the same run `570 -> 600` (delta 30, the restore), the bag's default `7336 -> 10` and its false
arm `312 -> 340` (delta 28). The two hammock arms are the differential: the default keeps
vanilla's reset, the false key puts the exact pre-sleep value back.

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

- **Acceptance run 50712067974** (push-triggered on the prepared branch head `6419709`,
  conclusion **success**, mirrored at `../_shared/evidence/github-actions-probes/comforts/run-50712067974/`):
  ladder `cargo test` **47 passed, 0 failed**, clippy `-D warnings` **EXIT:0** (0 warnings), fmt
  **EXIT:0**, native-build **EXIT:0**; the package built twice byte-identical
  (`BUILD_CMP=identical`, 174,144 B, `77ed2440...`), `CHECK_EXIT=0`, `FITS_EXIT=0`; e2e
  **PASS + EXIT:0**; inverted generic SELFTEST **FAIL + EXIT:1** ("SELFTEST: expected the bag's
  NBT to carry a respawn point; ... (selftest, must fail). This exit 1 is the proof.");
  `SHOT_GATE=PASS frames=12`.
- **Family-inversion run 50716900404** (`gh workflow run -f selftest_name=hammock-phantom-default`
  of the same branch head, conclusion **success**, mirrored at `run-50716900404/`): default e2e
  **PASS + EXIT:0**; the inverted leg **FAIL + EXIT:1**:
  `FAIL: D10: SELFTEST expected the default hammock sleep to keep the phantom timer, it dropped (822 -> 10) (selftest: must fail)`
  - the proof the drop assertion can fail. Ladder: 47 passed / 0 failed, clippy/fmt/native-build
  `EXIT:0`; the package is the same 174,144 B / `77ed2440...`.

### Coverage

| Jar family | Verdict |
|---|---|
| `hammocksStopPhantoms=true` (default: vanilla reset stands) | **tested** (D10: 824 -> 10) |
| `hammocksStopPhantoms=false` (the restore) | **tested** (D10: 570 -> 600, delta 30 < 90) |
| `SELFTEST=hammock-phantom-default` inversion | **tested** (run 50716900404: EXIT:1 with the marker) |
| `sleepingBagsStopPhantoms` default/restore (bag) | tested (D10, 0.2.13) |

### Package and gates

**Package:** unchanged - `comforts.hmod` **174,144 B**, SHA-256
`77ed2440453b72812d019b78c55dae975f11bcd16adaf30b172f325ed2ac05d8`, version **0.2.13** at
`7ec3f5b46c...`/`e59da909...`; both hosted runs rebuilt it twice byte-identical and the mirror
re-deployed the same bytes (`package-manifest.txt` / `package-deployed.txt`).

Final gates: `check-slice.py comforts --strict --shots` exit 0, `check-e2e-logs.py comforts
--strict --shots` exit 0, `verify-sdk-package.py comforts` 1/1 exit 0, `check-skills.py
--notes ports/comforts --strict` PASS, `--vision`/`--ci` on this section and the report exit 0.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices (no Rust change; the harness only)

Visual: screenshots read-open 24 frame(s) (12 in each of runs 50712067974 and 50716900404), sha256 376a44bcdc9e51512fbdecf5885786368ebb94526b0967222a387cfdd4884bf2, 393809ac5ab9b00fd61f5e4602ee950bf60c37c51ae5ef79c1b83c46b64adea0, f03d6dd40207bc415d5c3bfe3c013f1bb54b89ad18e01ba63e0ad2090d2083b2, 040dd9b09564ac8d0160dd696382c5aa520c9ff26b3984f9bbc8bfe472f1fb7d, 28d13f1454dc4c4fb93803e4cd43df70246f53e3c602ca8ee5ab4b802375729c, a718792a4c2a5e9f495e402899217b9f36a0f28ca927a6fbdc3061f157f02d2d, 49201c77f123ba58af33a0e40ca57c3ab9e05612187f722516ce80a5962c8518, 2479bd0858bd269c0c89cc818789effcdbf066e7dd82a57bbc8dadf4a2e2c817, 0faa24d6e89afa744f5ef46b22c17831c5bfa2cae986a8fa212cba6030ea6cb9, 731359af401f9b75463d7bc288fa704a153cf426a273ecee50ac13d0b193399d, 6b08662d273a470d6d85928496606fbfcfc7369c851b666b913046310044f033, 379ce2ff3642c3a9fff137f28fb7cfff07728e9d6a00b32f1071ba4b9bdca98a, 6eda70ca36cf3a0b5915600c679a617b56b01f336227ae9be4cd0665b77aa486, e5c3ba22cbd55f1824a9bbe2849ad153653dbe471d87ad672a08223ee3da62a9, f01da965a5eb330f5efd063b5e80b885016c07a06323ec536549a554854d6634, 600feca6f7fe8cff042fc4b8ea206a06ce509da80a52f7d88bcb26ce94694fc4, 1f5ad1ec8a359a8e75d62d705a278c105659e47489577a35ff09f006c576c6c8, f8f2015125b0cbd805f1e664a718737c75a94cfe236e538be2c1e36740af9042, 87c857704257e638a34c0c582215b8b5ff7b00465c22ebea1d76863594177863, 77b0d7cda53bc7b86fdadc54ccb72ec01e1393395dc6ffb390cad768332358bf, 82d96801fc13cf661ca21b239e702b6e31d018f772a73364a57c9b39913d7991, 4dbe5717f24d6ad385f433f105e121463b0d10395c9823438a2e63809c4f5231, b23fe17ec497458b73bded0066a6b95eb2ce7e09720cfc788d493325b804d4b7, eaa340c8bd958fc945eadea19e2997d552a5f4dd16d53b78816c43799a5a4b89, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04 run=50712067974 was push-triggered on the prepared branch; the family-inversion run 50716900404 was a workflow_dispatch of the same branch head on the same backend and label); single backend: no other backend tried

## Stale-support slice (2026-12-21) - the stale rope claim ignored while placing, proven in game (evidence-only)

The 0.2.7 section's coverage row "stale claim ignored while placing | unit-covered" executed:
`support_holds` already ignores a rope's claim while no complete hammock stands, and its unit
test covers it, so this slice adds the in-game proof only. **Gate**
(`../_shared/evidence/comforts/slice-comforts-stale-support-gate.log`): `licence-gate.py
comforts` exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py comforts` exit 0 (OURS on main ->
Update), registry main head **0.2.13** (`77ed2440...`), no open comforts PR, delivered
`comforts.hmod` 174,144 B `77ed2440...`, manifest 0.2.13. **No version is spent**: no product
changed (AGENTS.md "An evidence-only slice is not a version"). Jar census at the gate: the
recorded 422,658 B jar, sha256 `6b0fd35a...9615`; its `rope_and_nail` blockstate is keyed
`facing,supporting,waterlogged` (16 variants, `rope_and_nail_s` for `supporting=true`).

### H16, in game (the assertion written first)

Both H11 ropes are written `[facing=east,supporting=true]` / `[facing=west,supporting=true]`
while both hammock cells are air - a claim no hammock backs. A white hammock click then hangs
(foot and head placed, exactly one consumed on client and server), both ropes read
`supporting=true` after the hang, and breaking the head reads both `supporting=false` (the
claim is re-derived, not left stale). `SELFTEST=stale-support` inverts the hang expectation.

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

- **Family-inversion run 50728395003** (conclusion **success**, mirrored at
  `../_shared/evidence/github-actions-probes/comforts/run-50728395003/`): default e2e **PASS +
  EXIT:0**; the inverted leg **FAIL + EXIT:1**:
  `FAIL: H16: SELFTEST expected the stale claim to block the hang, it hung (selftest: must fail)`
  - the proof the H16 assertion can fail. Ladder: `cargo test` **47 passed, 0 failed**, clippy
  `-D warnings` **EXIT:0**, fmt **EXIT:0**, native-build **EXIT:0**; the package built twice
  byte-identical (`BUILD_CMP=identical`, 174,144 B, `77ed2440...`), `CHECK_EXIT=0`,
  `FITS_EXIT=0`; `SHOT_GATE=PASS frames=13`.
- Measured H16 lines: `stale claims with both cells air: A
  'comforts:rope_and_nail[facing=east,supporting=true,waterlogged=false]', B
  'comforts:rope_and_nail[facing=west,supporting=true,waterlogged=false]'`; the click reply
  carries `"inventory_change":{"comforts:white_hammock_bed":-1}` and `-> foot
  comforts:white_hammock_bed[facing=east,occupied=false,part=foot], head
  comforts:white_hammock_bed[facing=east,occupied=false,part=head]`; `hung over the stale
  claims, one consumed (2 -> 1), both ropes supporting=true`; `head break released both claims
  (supporting=false on A and B)`.
- **Acceptance twin not dispatched:** the generic-inversion re-dispatch was refused by the
  shared GitHub queue-stall circuit (GitHub primary circuit open; Sengi credits exhausted;
  Groundbox quota exhausted): `ROUTE_ADMISSION backend=github allowed=no
  reason=circuit-open: queue-stalled backend=github run=50733068076 status=queued age=1831s
  (circuit cooldown 14361s remaining)`. The family run's default leg is the full green
  scenario on the exact slice bytes; the orchestrator can dispatch the generic twin when the
  shared circuit clears.

### Coverage

| Jar family | Verdict |
|---|---|
| stale claim ignored while placing | **tested** (H16: forced `supporting=true` on both ropes with both cells air still hung the hammock, exactly one consumed on client and server, both ropes re-claimed; the head break released both; `SELFTEST=stale-support` run 50728395003 `EXIT:1` with the marker) |
| rope `supporting` state (claim/release/re-claim, shape pop) | tested (H10/H8, 0.2.7) |
| rope `supporting` models, hammock refusals | tested (H12/H13/H11, as before) |

### Package and gates

**Package:** unchanged - `comforts.hmod` **174,144 B**, SHA-256
`77ed2440453b72812d019b78c55dae975f11bcd16adaf30b172f325ed2ac05d8`, version **0.2.13** at
`7ec3f5b46c...`/`e59da909...`; the hosted run rebuilt it twice byte-identical and the mirror
re-deployed the same bytes (`package-manifest.txt` / `package-deployed.txt`).

Final gates: `check-slice.py comforts --strict --shots` exit 0, `check-e2e-logs.py comforts
--strict --shots` exit 0, `verify-sdk-package.py comforts` 1/1 exit 0, `check_261_dialect.py
comforts.hmod` exit 0, `gen_hammock.py --check` / `gen_dyed_bags.py --check` exit 0,
`check-skills.py --notes ports/comforts --strict` PASS, `--vision`/`--ci` on this section and
the report exit 0.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,verification-before-completion; BeautifulRust/rust-best-practices (no Rust change; the harness only)

Visual: screenshots read-open 13 frame(s), sha256 71dfb4daf1471a4d4df67b3f6d53ff3c4109c8cd06fcc2c9fd0cc9292fe34abe, 0edd1e75645326c3f71ad76ee05bdaa303900a854cdf220e6dcb44efcd085557, 4ff1fd320ef1540e9d14cfb4db8774c7896d1d00d35ddb1f98eb1b2c94de2aa6, 3483a38aef538e4b0ffcc9acb4a6ea90920925a1efaba0b05ff82eb164ddf981, bbdd06cd6f92e207be122a75947488654013beea170bd0806de2eb66e378b371, 5b08a284ba3fc3897c48c654d3ad93c30fc0a1cfd0b38e5fd998558db00ee787, 686ee1ba556505781eb5ac045144294b298b37b876699ca325f9a5877aed165c, 0fd6d233e775ddf8038b204564b6f274375d4d9b9ecc8b2f2389013ec2adedce, 097b7482bbf2c416cf70364b0d068c438f5e7a3db1d39aac9ff0f5d694a11422, 582a83ddf42d79434bdde7194d4deae9cb3a67e36721088d3c4b10f38774f66c, 22dfd207fcc4480d101d25c860d23582325f1f42a33411fe6986e8d970bd77cb, a17bf03fb7e6b63da6d6fde6a5177acb6bbcaf65b28172cf23c73c5d2c9835bc, 6e32a01596858755af26e98f8ac5786dc0a4110bfdd2991746637aee6e79d162, verdict recorded, PNGs deleted

CI: backend=github (the workflow test-pipeline ran on AdLf0208/comforts on the GitHub-hosted ubuntu-24.04 runner, run=50728395003, dispatched manually with `gh workflow run` - a manual dispatch prints no ROUTE_DECISION line; the refused acceptance re-dispatch's route printed ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04 and then ROUTE_ADMISSION backend=github allowed=no reason=circuit-open: queue-stalled backend=github run=50733068076 status=queued age=1831s); single backend: no other backend tried

## Early-wake slice (2026-12-21) - an early wake restores the phantom timer even when the bed is gone (0.2.14)

The 0.2.13 report's `## Next slice` executed: the sleeping-bag phantom restore on an **early wake**
(`player_bed_leave`'s `leave_delta`, a wake before the 100-tick deep sleep). **Gate**
(`../_shared/evidence/comforts/slice-comforts-early-wake-gate.log`): `licence-gate.py comforts`
exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py comforts` exit 0 (OURS on main -> Update),
registry main head **0.2.13** (`77ed2440...`), no open comforts PR, delivered `comforts.hmod`
174,144 B `77ed2440...`, manifest 0.2.13, so **0.2.14 is unused**.

### The defect (root cause read from the pin, not guessed)

A bed-gone wake fires `player_bed_leave` with the **head** position, which is air by then:
`tick_sleep` sees `bed_gone` and calls `wake_up(true, true)`, and
`native_acting_bed_leave` passes `self.sleeping` (`game/native_hooks/player_bed_leave.rs:20-24`).
The delivered `player_bed_leave` returned at its `is_sleeping_bed` check **before** the phantom
restore, so a sleeper who woke before deep sleep with the bed removed lost the restore. D10 had
only exercised the deep-sleep restore and the completed-sleep wake.

### What changed

- `src/lib.rs`: `WakeDuties { bag, hammock, restore }` and `wake_duties(block_id,
  phantom_before)`; `player_bed_leave` reads the block once, runs the bag's own arm (wake effects,
  break roll) only while the bag is there, and restores the recorded phantom value regardless of
  it (`!broke`, as before). `leave_delta` is unchanged and exact.
- `tools/e2e.sh`: the **D11** phase - `sleepingBagsStopPhantoms=false`, a fresh night bag, `tsr`
  read before the sleep, the head set to air ~20 ticks later (before the 100-tick deep sleep), the
  wake asserted at or above the pre-sleep value with a delta under 90; `SELFTEST=early-wake`
  inverts it; `early_wake.png` captured in the same leg. The harness already ran `--offscreen`
  with 13 `ctl screenshot` calls into `SHOT_DIR` (pre-edit inspection); this adds the 14th.
- `horizon-mod.toml` / `Cargo.toml` **0.2.14**; `README.md` (packed) title 0.2.14.

### TDD, hosted (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

- **Red: run 50762495269** (branch `de13d29`, the test only): ladder failure - exactly the new
  test, **5 x `E0425 wake_duties`**, `EXIT:101`; fmt `EXIT:0`; the e2e job skipped by the
  `needs: ladder` gate. Mirrored at `../_shared/evidence/github-actions-probes/comforts/run-50762495269/`.
- **Green / acceptance: run 50773363712** (branch `36f2c0f`, push-triggered, conclusion
  **success**, mirrored at `run-50773363712/`): `cargo test` **48 passed, 0 failed**, clippy
  `-D warnings` `EXIT:0`, fmt `EXIT:0`, native-build `EXIT:0`; the package built twice
  byte-identical; e2e **PASS + EXIT:0**; inverted generic SELFTEST **FAIL + EXIT:1** ("SELFTEST:
  expected the bag's NBT to carry a respawn point; ... (selftest, must fail). This exit 1 is the
  proof."); `SHOT_GATE=PASS frames=14`.
  D11 measured: "the bed is gone (head at -3 93 10 reads 'minecraft:air') and the sleeper woke";
  "early wake: time_since_rest 306 -> 338 (delta 32)".
- **Family inversion: run 50779972208** (`gh workflow run -f selftest_name=early-wake` of the
  same head, conclusion **success**, mirrored at `run-50779972208/`): default e2e **PASS +
  EXIT:0**; the inverted leg **FAIL + EXIT:1**:
  `FAIL: D11: SELFTEST expected the early wake not to restore the phantom timer, it did (308 -> 340) (selftest: must fail)`
  - the proof the D11 restore assertion can fail. Ladder: 48 passed / 0 failed, clippy/fmt/
  native-build `EXIT:0`; `SHOT_GATE=PASS frames=14`.
- Dispatch note: the shared GitHub queue-stall circuit and then the queue-backlog cap refused
  `gh-slice.sh dispatch` earlier; the runs were dispatched with `gh workflow run` (the recorded
  manual fallback; a manual dispatch prints no `ROUTE_DECISION`).

### Coverage

| Jar family | Verdict |
|---|---|
| `sleepingBagsStopPhantoms=false` on an early wake, bed removed (the leave restore) | **tested** (D11: pre-sleep 306, head set to air, wake 338 delta 32; the restore is not the bag's arm) |
| `SELFTEST=early-wake` inversion | **tested** (run 50779972208: EXIT:1 with the marker, 308 -> 340) |
| `sleepingBagsStopPhantoms` at deep sleep / completed sleep (bag) | tested (D10, 0.2.13) |
| `hammocksStopPhantoms` default/restore (hammock) | tested (D10) |

### Shots (read-open, verdict recorded, PNGs deleted)

14 frames from run 50773363712 (`early_wake.png` sha256 `d6ee23f2...` shows the `tsr` sidebar at
346 with the chat reads 306 -> 338 after the bed was removed) and 14 from run 50779972208; each
was opened with the read tool against the parsed assertion at that point. The verdicts and
hashes are text in `../_shared/evidence/comforts/shots-50773363712/verdict.txt` and
`shots-50779972208/verdict.txt`; the PNGs are deleted.

### Package and gates

**Package:** `comforts.hmod` **174,807 B**, SHA-256
`0b73e5eccbad6adde39a495b4912257a76c257e0878f32cd6cbe62f48ee7bd0b`, version **0.2.14** at
`7ec3f5b46c...`/`e59da909...`, built twice byte-identical in both runs (`BUILD_CMP=identical`,
both builds the delivered sha), `CHECK_EXIT=0`, `FITS_EXIT=0` (`7ec3f5b  made for`); the mirror
deployed the hosted artifact to `ports/comforts/comforts.hmod`.

Final gates: `check-slice.py comforts --strict --shots` exit 0, `check-e2e-logs.py comforts
--strict --shots` exit 0, `verify-sdk-package.py comforts` 1/1 exit 0, `check-skills.py --notes
ports/comforts --strict` PASS, `--vision`/`--ci` on this section and the report exit 0,
`check_261_dialect.py comforts.hmod` exit 0, `gen_hammock.py --check` / `gen_dyed_bags.py
--check` exit 0.

### Changelog (0.2.14)

> **0.2.14 - the early-wake phantom restore runs even when the bed is gone.** A sleeper who wakes
> before deep sleep now gets `time_since_rest` put back even if the bed disappeared while
> sleeping (the wake names the now-air head, and the restore used to sit behind the bag's block
> check). Proven in game: pre-sleep 306, head removed, wake 338 (delta 32) instead of the reset
> few ticks; `SELFTEST=early-wake` inverts that and exits 1.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 28 frame(s) (14 in each of runs 50773363712 and 50779972208), sha256 d6ee23f234ecb3dc19ed6b12ee1f4075d4c64f49b503a61ed6b3af3a5c8a7695, 9ed90c24e070782fd7f2fb44d47b54a76df8f99de930e84e3dc784f6af67f146, 348084d71744c26297a9f92ff6e0e8f1eec3d55ab523056fa8d45420fe424cdb, a64f53c4f7ffb6b3aaca1f6c97ebb2f68981916e7baf1402a9a4e1c3da49ed45, 3301c80b537ea380713461c2fbf6db05f6ef33532634e48fe483a27319cb8772, 534c831288a582ab4c1f5086fc8457752344efed6719669204c52b89393591eb, f3d68413a987375acfd1dd2938af8655c13ab25d0fd7f177434733acf4e4bab9, ddc742a2152d1f48b15861a4c4cab6ee1348770c0f87e4f73b75dfd16074fb51, c71a7f147236821ebbd0ce2a1283064ceb0133a270c73c09d96b86ccff8f8780, 95527b0a30a30230688bed3d8086f6e63ab63487856ffb8322f4ad7049934d11, ccd871c31eadabc230e456eb627255bc8043b02c88fd78932b8d09c78e50d61b, 91c37592c0b0dad201b05a80dba159eb0b5eff5d56cb0ce29e4cdfab400316c1, c6447634be9a6c633b6f0fe69bfc3f2f71a6a35e5cce731e1bcf589ad91193a7, 48a40af2c2c239f69029f094019860a3ad2c3fe6cec006dd085fc19760a89549, and the 14 of run 50779972208 in shots-50779972208/verdict.txt, verdict recorded, PNGs deleted

CI: backend=github (both runs dispatched with `gh workflow run` on AdLf0208/comforts, so no ROUTE_DECISION line was printed; the refused helper dispatch had printed ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04; acceptance run=50773363712, family-inversion run=50779972208, red run=50762495269); single backend: no other backend tried

## Hammock-early-wake slice (2026-12-21) - the hammock's early-wake phantom restore proven in game (evidence-only)

The 0.2.14 report's `## Next slice` executed: the early-wake phantom restore for a **hammock**
(`hammocksStopPhantoms=false`, a wake before deep sleep with the hammock removed) - D11 covered
the bag only, and D10's hammock arms were a deep sleep and a completed sleep. **Gate**
(`../_shared/evidence/comforts/slice-comforts-hammock-early-wake-gate.log`): `licence-gate.py
comforts` exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py comforts` exit 0 (OURS on main ->
Update), registry main head **0.2.13** (`77ed2440...`), no open comforts PR, delivered
`comforts.hmod` 174,807 B `0b73e5ec...`, manifest 0.2.14. **No version is spent**: no product
changed (AGENTS.md "An evidence-only slice is not a version"); 0.2.14 stays delivered (queued for
fresh publication in batch-10). Jar census at the gate: the recorded 422,658 B jar, sha256
`6b0fd35a...9615`; `HammockBlock.canRest` gates the phantom reset (FINDINGS.md §1:
HammockBlock.java:74-77).

### What changed (`tools/e2e.sh` only)

- The **D12** phase: `hammocksStopPhantoms=false`, a fresh unoccupied hammock pair at the H11
  cells, `tsr` read at noon, the head clicked (a stick hand), the head set to air ~20 ticks later
  (before the 100-tick deep sleep), the wake asserted at or above the pre-sleep value with a delta
  under 90, and `hammock_early_wake.png` captured in the same default leg (the harness already
  ran `--offscreen` with 14 `ctl screenshot` calls into `SHOT_DIR`; this is the 15th).
- `SELFTEST=hammock-early-wake` inverts the restore expectation and must fail.
- The D12 header block, the SELFTEST usage list and the PASS summary clause.
- **No Rust change:** `src/lib.rs` and `src/runtime.rs` are untouched; the port stays at
  **48 unit tests** (`cargo test`: 48 passed, 0 failed). The rule was already unit-covered
  (`a_wake_restores_the_phantom_timer_even_when_the_bag_is_gone` asserts the restore is
  independent of the block at the wake, hammock included); this slice gives the hammock path
  its in-game proof.

### D12, in game (the assertion written first)

Acceptance run 50841407496: `before the hammock early-wake sleep: time_since_rest 796`;
`hammock asleep at [-11,93,2] (head -11)`; `the hammock head is gone (reads
'minecraft:air') and the sleeper woke`; `hammock early wake: time_since_rest 796 -> 840
(delta 44)`. The family-inversion run 50810430087 measured `794 -> 836 (delta 42)` in its
default leg and `792 -> 834 (delta 42)` in the inverted leg, whose assertion then failed with
the marker. A skipped restore would read the reset few ticks (~20); the delta < 90 bound
rejects the old +100 overshoot too.

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

- **Family-inversion run 50810430087** (branch `87bcbb1`, `gh workflow run -f
  selftest_name=hammock-early-wake`, conclusion **success**, mirrored at
  `../_shared/evidence/github-actions-probes/comforts/run-50810430087/`): default e2e
  **PASS + EXIT:0**; the inverted leg **FAIL + EXIT:1**:
  `FAIL: D12: SELFTEST expected the hammock early wake not to restore the phantom timer, it
  did (792 -> 834) (selftest: must fail)` - the proof the D12 restore assertion can fail.
  Ladder: `cargo test` **48 passed, 0 failed**, clippy `-D warnings` **EXIT:0**, fmt
  **EXIT:0**, native-build **EXIT:0**; the package built twice byte-identical (174,807 B,
  `0b73e5ec...`), `CHECK_EXIT=0`, `FITS_EXIT=0`; `SHOT_GATE=PASS frames=15`.
- **Acceptance run 50841407496** (same branch head `87bcbb1`, `gh workflow run` with the
  default `selftest_name=1`, conclusion **success**, mirrored at `run-50841407496/`): ladder
  `cargo test` **48 passed, 0 failed**, clippy `-D warnings` **EXIT:0**, fmt **EXIT:0**,
  native-build **EXIT:0**; the package built twice byte-identical
  (`BUILD_CMP=identical`), `CHECK_EXIT=0`, `FITS_EXIT=0`; e2e **PASS + EXIT:0**; inverted
  generic SELFTEST **FAIL + EXIT:1** ("SELFTEST: expected the bag's NBT to carry a respawn
  point; ... (selftest, must fail). This exit 1 is the proof."); `SHOT_GATE=PASS frames=15`;
  the mirror re-deployed the same package.
- **Dispatch note:** `gh-slice.sh dispatch` was refused by the shared GitHub queue-stall
  circuit and backlog cap (`ROUTE_ADMISSION backend=github allowed=no
  reason=circuit-open: queue-stalled backend=github run=50804059647 status=queued age=1808s
  (circuit cooldown 14271s remaining)`; the route had printed `ROUTE_DECISION backend=github
  kind=full runner_label=ubuntu-24.04`), so both runs were dispatched manually with `gh
  workflow run` on `AdLf0208/comforts` (the recorded manual-dispatch procedure; a manual
  dispatch prints no ROUTE_DECISION).

### Coverage

| Jar family | Verdict |
|---|---|
| `hammocksStopPhantoms=false` on an early wake, hammock removed (the leave restore) | **tested** (D12: pre-sleep 796, head set to air, wake 840 delta 44; family run 792 -> 834) |
| `SELFTEST=hammock-early-wake` inversion | **tested** (run 50810430087: EXIT:1 with the marker) |
| `hammocksStopPhantoms` default/restore at a deep sleep / completed sleep (hammock) | tested (D10) |
| `sleepingBagsStopPhantoms=false` on an early wake (bag) | tested (D11, 0.2.14) |

### Package and gates

**Package:** unchanged - `comforts.hmod` **174,807 B**, SHA-256
`0b73e5eccbad6adde39a495b4912257a76c257e0878f32cd6cbe62f48ee7bd0b`, version **0.2.14** at
`7ec3f5b46c...`/`e59da909...`; both hosted runs rebuilt it twice byte-identical and the
mirror re-deployed the same bytes (`package-manifest.txt` / `package-deployed.txt`).

Final gates: `check-slice.py comforts --strict --shots` exit 0, `check-e2e-logs.py comforts
--strict --shots` exit 0, `verify-sdk-package.py comforts` 1/1 exit 0, `check_261_dialect.py
comforts.hmod` exit 0, `gen_hammock.py --check` / `gen_dyed_bags.py --check` exit 0,
`check-skills.py --notes ports/comforts --strict` PASS, `--vision`/`--ci` on this section and
the report exit 0.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices (no Rust change; the harness only)

Visual: screenshots read-open 30 frame(s) (15 in each of runs 50810430087 and 50841407496), sha256 769372779fbfc085bf5a3c6c2f952bc61c8492702139fb2dc32489c95426ad75, db660d8c8a7fc0d68956d04eb99daa2e877296a0333afe9daf9dfbdbc1f445f3, adb5bd138d162232d4fa8c220b1df7739396dfc41badf40efb8009d7176ddcac, e9b0c527fb533677e426b312ff7d696bead5ac4c81d0083a782fe0455c729b92, 62ec64a0ce46da31a68da04d3003b98b33af3a579646f0be0fb561ac5bdf4f5f, f458e08dfbf1a3b0d6161e0077b6daae2c2d21f2c3e0cd53992fa43b7a4b27a3, f6391d6a446d7ac21218f1cbf5807fc7377c372fc129689224eadf8dbeb7a533, a86180fa0d5489d5d4da46603cf867eb991cf959b8dffed3821c2de38708ca9a, e5f9c765f3f58bb1ae131a4e84964d3a4b049e65f9eb1e251a2082b6d6550a54, 5d1c9e3c7387f72d2e67bd04925ab87b44251b9646eb073f6ff793716ebba814, 9189ddcff74cfeec012b3e1fe3c8049f3af77c710e293d139fa875fac2628019, e55044f9cc9ae25d340a6896b68f85f77b22cd2beda7defc8abd9f7b8752a761, 27e78ece1e35b143f3fc82c9f00084ee76a047c44aafdd14f70373334f789c9c, 66c3ba88c8bf2cf98ea88b032f680e7a3ff836ac9c1fb7abd7ba3e204902a188, ef07b509670e21fde59f574a68a3161ad1fa3ed09202e75455b2009c6ec2861b, 148f0f077a732e4ee7d09db2bfab5ddb01d8e050d69db7c3fbb7a801019a0438, d075e0a589c1c43629e513ec3ed85901c99d2076c51534a15e96ed5d1bf270da, 40dcb81c63b6f4651ed98dc9b107270d378fcd0ada30c34649a3b1b313481250, 0620477fc74777ae067a04df98129862d3d0114cab8edd51cd8c68f43ff1841c, 05532220ad12491dd19170e07e9c3084d9697541d14f8d5e79c5d61aa000c083, cd46515caad9c272e9aa639e0fee2fe096a5ad04e75280f6143b4b77940b625b, 64881127adb39556749cda214cd609e55809089179291191f979196714382d2f, 77913cfcf193c0acf7aaa3b9839ef7f66341f0ce093f410d145d5597a48cdfd7, f2079e25b0c195c0ca060199848c5f5260632dff67d71d7ec750570039b5c8bd, cdb37fa6ac7d00852693c3fd131b9ad33e3a5dc0b4425846532c6590710eea6e, 49f27b4405765cc5b1fbc5035bc2ecdb55ff10d35a15616ab08d6689ed7155d5, a33ef780879953b36899e60a81b928d7c696153d8e07f14645a20f6c35440557, 9dfe5178a3d35a1b77e5102cf3891a1a21fc7eed7e366f1bd12f874e3d89721d, 4b441222214830d4ead8e80b9ecd983e3814cbb5bb0892c68c30f8363daf66c0, 1fec2d19961d9521e03c4226ca4250ddab35a86e1dfa98fa1e653951266710c1, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04 was printed by the refused helper dispatch; both runs were dispatched manually with gh workflow run on AdLf0208/comforts, so they print no ROUTE_DECISION - acceptance run=50841407496, family-inversion run=50810430087); single backend: no other backend tried

## Hammock-early-wake-default slice (2026-12-22) - the hammock's default arm of the early-wake phantom differential proven in game (evidence-only)

The D12 report's `## Next slice` executed: the hammock's **default** arm on the same early wake
(`hammocksStopPhantoms=true`), the differential that proves D12's restore is the config and not
the wake path itself. **Gate**
(`../_shared/evidence/comforts/slice-comforts-hammock-early-wake-default-gate.log`):
`licence-gate.py comforts` exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py comforts` exit 0
(OURS on main -> Update), registry main head **0.2.14** (`0b73e5ec...`), no open comforts PR,
delivered `comforts.hmod` 174,807 B `0b73e5ec...`, manifest 0.2.14. **No version is spent**: no
product changed (AGENTS.md "An evidence-only slice is not a version"); the harness is not packed.

### What changed (`tools/e2e.sh` only)

- The **D12 default arm**: after the false-arm D12, a fresh unoccupied pair is placed at the
  H11 cells, the time is set to noon, `wait_tsr_over 300` reads the counter, the head is
  clicked, the head is set to air ~20 ticks later (before the 100-tick deep sleep), and the
  wake must read **below** the pre-sleep value with the default `hammocksStopPhantoms=true`
  (vanilla's reset stands) - the differential beside the restore arm, in the same run.
- `SELFTEST=hammock-early-wake-default` inverts the drop expectation; the D12 header block, the
  SELFTEST usage list and the PASS summary name it; `hammock_early_wake_default.png` is the
  16th frame in the same default leg (the pre-edit inspection found `--offscreen` and 15
  `ctl screenshot` calls into `SHOT_DIR`; this slice adds the 16th, no harness defect).
- **No Rust change:** `src/lib.rs`/`src/runtime.rs` are untouched; the port stays at
  **48 unit tests** (48 passed, 0 failed). The rule is already unit-covered
  (`a_wake_restores_the_phantom_timer_even_when_the_bag_is_gone`); this arm gives the default
  expectation its in-game proof.
- The arm was in the tree at gate from the interrupted attempt of this slice; it was verified
  here by `bash -n`, by the adaptation diff (the branch copy of `tools/e2e.sh` differs from the
  port only in the standard `CLONE`/`PORT` rewrite; every packed source is byte-identical on
  the branch) and by the mirrored run below.

### D12 default, in game (the assertion written first)

Run 50856872222's default leg: `before the default hammock early-wake sleep: time_since_rest
1094`; `hammock asleep at [-11,93,2] (head -11)`; `the hammock head is gone (reads
'minecraft:air') and the sleeper woke`; `hammock early wake (default): time_since_rest 1094 ->
16`. A skipped reset (a restore still firing at the default) would read at or above 1094; the
inverted leg measured `1086 -> 16` and failed on it, so the drop assertion can fail.

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

- **Family-inversion run 50856872222** (branch `cad8c463`, `gh workflow run -f
  selftest_name=hammock-early-wake-default`, conclusion **success**, mirrored at
  `../_shared/evidence/github-actions-probes/comforts/run-50856872222/`): default e2e
  **PASS + EXIT:0**; the inverted leg **FAIL + EXIT:1**:
  `FAIL: D12: SELFTEST expected the default hammock early wake to keep the phantom timer, it
  dropped (1086 -> 16) (selftest: must fail)` - the proof the D12 default assertion can fail.
  Ladder: `cargo test` **48 passed, 0 failed**, clippy `-D warnings` **EXIT:0** (0 warnings),
  fmt **EXIT:0**, native-build **EXIT:0**; the package built twice byte-identical (174,807 B,
  `0b73e5ec...`), `CHECK_EXIT=0`, `FITS_EXIT=0`; `SHOT_GATE=PASS frames=16`; the mirror
  re-deployed the same package.
- **Acceptance twin refused:** `gh-slice.sh dispatch comforts` printed `ROUTE_DECISION
  backend=github kind=full runner_label=ubuntu-24.04` and then `ROUTE_ADMISSION backend=github
  allowed=no reason=queue-backlog (running 14/20 queued 22 >= 20)` (Sengi credits-exhausted,
  Groundbox quota-exhausted, Circle token invalid); no queued job was created. The family
  run's default leg is the full green scenario on the exact slice bytes; the orchestrator can
  dispatch the generic twin when the shared backlog clears.
- Dispatch note: the family-inversion run was a manual `gh workflow run` (the helper's dispatch
  has no `selftest_name` input), so it prints no `ROUTE_DECISION`.

### Coverage

| Jar family | Verdict |
|---|---|
| `hammocksStopPhantoms=true` on an early wake (the default drop) | **tested** (D12 default: 1094 -> 16; the false arm in the same run restored 796 -> 840) |
| `SELFTEST=hammock-early-wake-default` inversion | **tested** (run 50856872222: EXIT:1 with the marker, 1086 -> 16) |
| `hammocksStopPhantoms=false` on an early wake, hammock removed | tested (D12, 0.2.14) |
| `hammocksStopPhantoms` default/restore at a deep/completed sleep | tested (D10) |
| `sleepingBagsStopPhantoms` early wake (bag) | tested (D11, 0.2.14) |

### Package and gates

**Package:** unchanged - `comforts.hmod` **174,807 B**, SHA-256
`0b73e5eccbad6adde39a495b4912257a76c257e0878f32cd6cbe62f48ee7bd0b`, version **0.2.14** at
`7ec3f5b46c...`/`e59da909...`; the hosted run rebuilt it twice byte-identical and the mirror
re-deployed the same bytes (`package-manifest.txt` / `package-deployed.txt`).

Final gates: `check-slice.py comforts --strict --shots` exit 0, `check-e2e-logs.py comforts
--strict --shots` exit 0, `verify-sdk-package.py comforts` 1/1 exit 0, `check-skills.py --notes
ports/comforts --strict` PASS, `--vision`/`--ci` on this section and the report exit 0.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices (no Rust change; the harness only)

Visual: screenshots read-open 16 frame(s), sha256 75ab07351a68a9c2823d0ac829ff23c23f08f30647cde6dac7a2231515d9bffe, 5a7f1c3c448750e62ebabb112ec24f78a6a0f615542985387c31dafbce935135, 934447239bb87e53f5fef27d029527ff84450cc2cf4bde0bb4f40a2c1556a306, afd2c7e02949177a0f1c203389048d5af6498a8e9eb6b7cec789b862b9555413, fd95d4d7b7766c6b25c70b052d123239c99b70eb1a20558f3bc4aa61e05e9ce7, d3c1629cfd262ffbefe8a00280c2bc9c159d7ab7414fdb2928c5200edf3c31f4, 14f1f15d14a99a42c58786bce87d65157b1c17d048a9ef40ab53089a8e14349f, 09e2a2d0cad16382c8e77a3b3a0f1ec3f431d0ada5b263205c7e3d13ce10d53b, 0deceb8d9c41a2d4a83a78efbb0e853f68f46b0a95aee712c0e7a83809b3b363, 1391d3bdc8480fefea9e91708df172560815b1f5d0d47f02cbef2ddef386a870, 179958fbf5eb1842236fbcf6945118b1ecb06114d23538c1fa02db368331c1c2, a3e44e24c5d0bed91c5ae27fd8c8d2b63f7dd096d71350f4188094a3070d53db, b29bb777ee0ae7fb9770e812099f839d7fbec06c6d2005dad10860a8e6402b98, 71f9cd29174a6ad2c28f675614886cc48d20a8bd262fcf47821351c08ea25642, 57517ead2c3e2e565a30bb36c14ab00fe2e03a43fc64f4830ff40724af6356f3, 2d8705ba156cb994290724a5e660d55deca2affae7f6388083ddbeb6b260e9df, verdict recorded, PNGs deleted

CI: backend=github (run 50856872222 on AdLf0208/comforts was dispatched manually with gh workflow run -f selftest_name=hammock-early-wake-default, so it prints no ROUTE_DECISION; the refused helper dispatch printed ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04 then ROUTE_ADMISSION backend=github allowed=no reason=queue-backlog (running 14/20 queued 22 >= 20)); single backend: no other backend tried

## Sleeping-bag-default-early-wake slice (2026-12-22) - the bag's default arm of the early-wake phantom differential proven in game (evidence-only)

The hammock-early-wake-default section's `## Next slice` executed: the sleeping bag's **default**
arm on the same early wake (`sleepingBagsStopPhantoms=true`), the last arm of the early-wake
differential - D11 proved the bag's restore on an early wake (`false`) and D10 the bag's default at
a deep/completed sleep, so the bag's default at the **leave** was the one combination untested.
**Gate** (`../_shared/evidence/comforts/slice-comforts-early-wake-default-gate.log`):
`licence-gate.py comforts` exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py comforts` exit 0
(OURS on main -> Update), registry main head **0.2.14** (`0b73e5ec...`), no open comforts PR,
delivered `comforts.hmod` 174,807 B `0b73e5ec...`, manifest 0.2.14. **No version is spent**: no
product changed (AGENTS.md "An evidence-only slice is not a version"); the harness is not packed.

### What changed (`tools/e2e.sh` only)

- The **D11 default arm**: after D11's false-arm, a fresh bag is placed, the time is set to night,
  `wait_tsr_over 300` reads the counter, the head is clicked, the head is set to air ~20 ticks
  later (before the 100-tick deep sleep), and the wake must read **below** the pre-sleep value
  with the default `sleepingBagsStopPhantoms=true` (vanilla's reset stands) - the differential
  beside the restore arm, in the same run.
- `SELFTEST=early-wake-default` inverts the drop expectation; the D11 header block, the SELFTEST
  usage list and the PASS summary name it; `early_wake_default.png` is the 17th frame in the same
  default leg (the pre-edit inspection found `--offscreen` and 16 `ctl screenshot` calls into
  `SHOT_DIR`; this slice adds the 17th, no harness defect).
- **No Rust change:** `src/lib.rs`/`src/runtime.rs` are untouched; the port stays at **48 unit
  tests** (48 passed, 0 failed). The rule is already unit-covered
  (`a_wake_restores_the_phantom_timer_even_when_the_bag_is_gone`); this arm gives the default
  expectation its in-game proof.
- The arm was in the tree at gate from the interrupted attempt of this slice; it was verified
  here by the adaptation diff (the branch copy of `tools/e2e.sh` differs from the port only in
  the standard `CLONE`/`PORT` preamble; every other line is byte-identical) and by the mirrored
  runs below.

### D11 default, in game (the assertion written first)

Acceptance run 50931685018's default leg: `before the default early-wake sleep: time_since_rest
640`; `early wake default: the bag sleeps: sleeping=[-3,93,10] actionbar='Sleeping through this
night'`; `the default bag's bed is gone (head at -3 93 10 reads 'minecraft:air') and the sleeper
woke`; `early wake (default): time_since_rest 640 -> 16`. The family-inversion leg measured
`644 -> 16` and failed on it, so the drop assertion can fail.

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

- **Acceptance run 50931685018** (push-triggered, branch head `cb17623e`, conclusion
  **success**, mirrored at `../_shared/evidence/github-actions-probes/comforts/run-50931685018/`):
  ladder `cargo test` **48 passed, 0 failed**, clippy `-D warnings` **EXIT:0** (0 warnings), fmt
  **EXIT:0**, native-build **EXIT:0**; the package built twice byte-identical (`BUILD_CMP=identical`,
  174,807 B, `0b73e5ec...`), `CHECK_EXIT=0`, `FITS_EXIT=0`; e2e **PASS + EXIT:0**; inverted generic
  SELFTEST **FAIL + EXIT:1** ("SELFTEST: expected the bag's NBT to carry a respawn point; ...
  (selftest, must fail). This exit 1 is the proof."); `SHOT_GATE=PASS frames=17`.
- **Family-inversion run 50941074554** (`gh workflow run -f selftest_name=early-wake-default` of
  the same branch head, conclusion **success**, mirrored at `run-50941074554/`): default e2e
  **PASS + EXIT:0**; the inverted leg **FAIL + EXIT:1**:
  `FAIL: D11: SELFTEST expected the default early wake to keep the phantom timer, it dropped (644 -> 16) (selftest: must fail)`
  - the proof the D11 default assertion can fail. Ladder: 48 passed / 0 failed, clippy/fmt/
  native-build `EXIT:0`; `SHOT_GATE=PASS frames=17`.
- The acceptance run was already in flight when this session resumed (reconciled, not
  re-dispatched); the family run was dispatched after a GitHub API rate-limit backoff
  (HTTP 403 on observation only; the run itself was unaffected).

### Coverage

| Jar family | Verdict |
|---|---|
| `sleepingBagsStopPhantoms=true` on an early wake (the default drop) | **tested** (D11 default: 640 -> 16; the false arm in the same run restored 306 -> 338) |
| `SELFTEST=early-wake-default` inversion | **tested** (run 50941074554: EXIT:1 with the marker, 644 -> 16) |
| `sleepingBagsStopPhantoms=false` on an early wake, bag removed | tested (D11, 0.2.14) |
| `sleepingBagsStopPhantoms` default/restore at a deep/completed sleep | tested (D10) |
| `hammocksStopPhantoms` early-wake default/restore (hammock) | tested (D12 + its default arm) |

### Package and gates

**Package:** unchanged - `comforts.hmod` **174,807 B**, SHA-256
`0b73e5eccbad6adde39a495b4912257a76c257e0878f32cd6cbe62f48ee7bd0b`, version **0.2.14** at
`7ec3f5b46c...`/`e59da909...`; both hosted runs rebuilt it twice byte-identical and the mirror
re-deployed the same bytes (`package-manifest.txt` / `package-deployed.txt`).

Final gates: `check-slice.py comforts --strict --shots` exit 0, `check-e2e-logs.py comforts
--strict --shots` exit 0, `verify-sdk-package.py comforts` 1/1 exit 0, `check-skills.py --notes
ports/comforts --strict` PASS, `--vision`/`--ci` on this section and the report exit 0.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,verification-before-completion; BeautifulRust/rust-best-practices (no Rust change; the harness only)

Visual: screenshots read-open 34 frame(s) (17 in each of runs 50931685018 and 50941074554), sha256 b92e02dbce8971809bf39b63e793b4a3815ae1ed0ffabc169aee6b16f2e71535, a8290e0a03f91d42308d735a8eb4304aa0d956aea61e64d0a8e142b0f29ec364, 2e69ceee7d76ac0876b42367eb5ddf383f87467fc0e484e91c179fe0dc71f7b7, 36e96a9b6215c4372f92906dace07a6aa246a1553c0ffe4b5d30d5d3989bb04b, a702700d0fc2c8885e4e4e7f0e5bcc75ba9c4794ae994ad1e872a10e15fd586a, 5cb83ab38369470aa3000ec6a52e985f5188895ae069cd3187e70bc0b7f5d5e7, f52f286e284062187e582a754e3b433304caf1a7ca7a23aad00c90c2fbcf4f83, 10d92905628caa441dcae661b99ecc9f0cb5ca6c7b43b65164c12e4b02de65ce, d56ae07a4a53d15407b701de25b2381deab5665e7f7bd58cc76a53d164749b71, e3294ceb579aa5e368b7a601892b742ccf54971ca69024d0504b27d13c3bd1b7, d272cf7ba101193b1f6c599ed31287474a23e354f2e55188bb029a59e0932ca4, c5c2eb0f5dbf4e6936d260bfa693fc167d64a4637389296c93f0d236baf6405b, d6b17367790fe4e0c18642447409b41e9f4e30ef1658b8a1fd7aebff94bbc4af, 65f3b56c164b61f048ba6b302b5110b9a4f07cba1d7c5c100de2c9bbcc186c78, a3af7ee776c312e3cc3e2745fe32fdded48ded276745e35224d768ab23048053, b6b41439bce0f3c5e3aee871a3b188fb9cc1a5ed4f08bbc67d6820593885aee5, 7f00b997f4667f9ca421110bfb470eb3c09be06218e95498dfb2489a22321dbd, 223d3cb0d172d199430de48c6b93f05565e4373168c8f979452e7c87e59396af, 565b8336da426f599db7f8c76216afb8f6e874998cf4158c49ffb6c8c53aa4c0, 5ecd6d5876056524866e264a0207bc241e5177c91f29e9cda1f964621ee8f0a7, 9787c3b169a31004d7b2e6cae281bf87be5b06f76fbdbbed72898e4a4ed4108d, 301ac69c8d8c56d0a0e02a222766cb0fa7d410b80aa13a9f219aee76ab81a9bf, 80389a4022c06b9aabe1a4c3e08e1a71e7ed5401672c9cbed92dfe42cf869d38, f88243c2b82b16690ea79bfe584d8d640e71247a8fd94329918dc816872dc55f, 6b656bb07fe4c14c7cca6c8162429a26f44b2f734b782047d6665c72a07e9cb2, 32628ac9d853db08a5c90a6af08bde39b16ff58772cea13ba8116de0eb54f6ec, 8ffbe38a23ce4ba582db1b9f2c6096f9a1431598500ca1af081d0182a887fb2c, ba09dd90a506365b6f97bba901f5eeaba5345f854fae1ad0be437398feecff35, 215d7601084484bb804aa6b5cae2f0d0de23edae04c4924b073ec48807898bab, 74a84efed6c57659e44e3cb08dcfd635f7a8ab8c3dd58a2020e24248caa8bda6, c96432f07dc0ae724f1bb58ead7f2c4d36c947e29fabeaef61dba09855fa9550, 25b5f5790fef9fd860a49db090effc2985e53a76fee1e4b70c285937c77012e8, 952131ff82e5245fb2b02c8d9ee9246943476e459325dd271af67788736d2e92, 2c9f870b65dcce2fade4bb115299d09f37f01e58466e95f686cd2008d2df74bc, verdict recorded, PNGs deleted

CI: backend=github (no ROUTE_DECISION line was printed this slice: the acceptance run 50931685018 was push-triggered and the family-inversion run 50941074554 was a manual gh workflow run -f selftest_name=early-wake-default on the same branch head; both on the default ubuntu-24.04 runner); single backend: no other backend tried

## Short-sleep-gate slice (2026-12-22) - the bag's >500-tick wake gate proved on its lower side (evidence-only)

The tail `## Next slice` of the top-up report executed: the bag's **`>500`-tick gate on its wake
arm** (`ComfortsEvents.onWakeUp:141` puts the wake effects, the luck adjustment and the break roll
behind `timeSlept > 500L`), its **lower side**. E and D7 had proved the arm after a long sleep; a
short sleep at `sleepingBagBreakChance = 100` had never been clicked, so "the gate exists in the
port" was a reading of the runtime. **Gate**
(`../_shared/evidence/comforts/slice-comforts-short-sleep-gate.log`): `licence-gate.py comforts`
exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py comforts` exit 0 (OURS on main -> Update),
main head **0.2.14** (`0b73e5ec...`), no open comforts PR, delivered `comforts.hmod` 174,807 B
`0b73e5ec...`, manifest 0.2.14. **No version is spent**: no product changed (AGENTS.md "An
evidence-only slice is not a version"); the harness is not packed. Jar census at the gate: the
recorded 422,658 B `comforts-neoforge-9.0.5+1.21.1.jar` (`6b0fd35a...9615`, `license =
"LGPL-3.0-or-later"`); upstream re-read at `5ee1465`: `timeSlept > 500L` inside the
`SleepingBagBlock` arm.

### What changed (`tools/e2e.sh` only)

- The **D13** phase: `sleepingBagBreakChance = 100`, `sleepingBagEffects =
  ["minecraft:speed;10;1"]`, `sleepingBagsStopPhantoms = false`; a fresh night bag is clicked,
  woken ~20 ticks later by the **Escape** leave-bed key (`play_keys.rs:34`), and the head must
  still read `comforts:sleeping_bed[...part=head]` with no `minecraft:speed`. The
  `sleepingBagsStopPhantoms=false` restore of `time_since_rest` is the **hook-ran proof**: it is
  only observable when `player_bed_leave` ran on that wake, so a wake that skipped the hook
  cannot make the leg green. The long-sleep control at the SAME config then breaks its bag and
  carries the effect.
- `SELFTEST=short-sleep-gate` inverts the survival expectation and must fail; the D13 header
  block, the SELFTEST usage list and the PASS summary name it; `short_sleep_gate.png` is the
  18th frame in the same default leg (the pre-edit inspection found `--offscreen` and 17
  `ctl screenshot` calls into `SHOT_DIR`; this slice adds the 18th, no harness defect).
- **No Rust change:** `src/lib.rs`/`src/runtime.rs` are untouched; the port stays at **48 unit
  tests** (48 passed, 0 failed). The rule is already unit-covered
  (`the_bag_breaks_only_after_the_long_sleep_and_by_chance`: 500 does not break, 501 does);
  this slice gives the lower side its in-game proof.

### D13, in game (the assertion written first)

Acceptance run 50966766300: `short-sleep bag asleep at -8 93 3 (day_time 18011,
time_since_rest 728)`; `woke by the Escape leave-bed key after 50 ticks: head
'comforts:sleeping_bed[facing=south,occupied=false,part=head]' (comforts:sleeping_bed),
minecraft:speed '', effects [], time_since_rest 728 -> 752`; the long-sleep control:
`woke, day_time 18009 -> 24015, time_of_day 17` and `head '-5 93 4' is 'minecraft:air',
minecraft:speed '179 0'`.

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

- **Red, kept (harness error, no product change): run 50956250073** (push-triggered, conclusion
  **failure**): ladder success, package identical; e2e failed at `FAIL: the D13 bag head is not
  at -8 93 3 (state '')` - the new phase passed the whole position quoted to `block_of`
  (the helpers take `x y z` separately, as D11's `block_of $head` does). Fixed to explicit
  coordinates.
- **Acceptance run 50966766300** (push-triggered on branch head `a96bb18`, conclusion
  **success**, mirrored at `../_shared/evidence/github-actions-probes/comforts/run-50966766300/`):
  ladder `cargo test` **48 passed, 0 failed**, clippy `-D warnings` **EXIT:0** (0 warnings), fmt
  **EXIT:0**, native-build **EXIT:0**; the package built twice byte-identical
  (`BUILD_CMP=identical`, 174,807 B, `0b73e5ec...`), `CHECK_EXIT=0`, `FITS_EXIT=0`; e2e
  **PASS + EXIT:0**; inverted generic SELFTEST **FAIL + EXIT:1** ("SELFTEST: expected the bag's
  NBT to carry a respawn point; ... (selftest, must fail). This exit 1 is the proof.");
  `SHOT_GATE=PASS frames=18`.
- **Family-inversion run 50975255486** (`gh workflow run -f selftest_name=short-sleep-gate` of
  the same branch head, conclusion **success**, mirrored at `run-50975255486/`): default e2e
  **PASS + EXIT:0**; the inverted leg **FAIL + EXIT:1**:
  `FAIL: D13: SELFTEST expected the short-sleep bag to break at sleepingBagBreakChance=100, it survived (selftest: must fail)`
  - the proof the survival assertion can fail (that leg woke at 50 ticks with the head standing
  and tsr 734 -> 758). Ladder: 48 passed / 0 failed, clippy/fmt/native-build `EXIT:0`;
  `SHOT_GATE=PASS frames=18`.

### Coverage

| Jar family | Verdict |
|---|---|
| the bag's `>500` gate, lower side (short sleep at breakChance=100 + speed list) | **tested** (D13: 50 ticks slept, head standing `part=head`, no `minecraft:speed`, effects `[]`; the same config after a full night broke its bag and carried speed `179 0`) |
| the leave hook on the Escape wake (the hook-ran proof) | **tested** (D13: `time_since_rest` 728 -> 752 with `sleepingBagsStopPhantoms=false`) |
| `SELFTEST=short-sleep-gate` inversion | **tested** (run 50975255486: EXIT:1 with the marker) |
| the bag's `>500` gate, upper side (break + effects after a long sleep) | tested (E, D7, and D13's own long-sleep control) |

### Package and gates

**Package:** unchanged - `comforts.hmod` **174,807 B**, SHA-256
`0b73e5eccbad6adde39a495b4912257a76c257e0878f32cd6cbe62f48ee7bd0b`, version **0.2.14** at
`7ec3f5b46c2cd06bff377e8080bffef3e7edff19`/`e59da9094f0c2fdda6c627fe9eff22dec6a906f0`; both
hosted runs rebuilt it twice byte-identical and the mirror re-deployed the same bytes
(`package-manifest.txt` / `package-deployed.txt`).

Final gates: `check-slice.py comforts --strict --shots` exit 0, `check-e2e-logs.py comforts
--strict --shots` exit 0, `verify-sdk-package.py comforts` 1/1 exit 0, `check-skills.py --notes
ports/comforts --strict` PASS, `--vision`/`--ci` on this section and the report exit 0.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices (no Rust change; the harness only)

Visual: screenshots read-open 36 frame(s) (18 in each of runs 50966766300 and 50975255486), sha256 8d13d9121b949093513c27a694b55226e7fdac90ad93daed14973dd63d258643, 8af507a917da16695035ee7acff7144153b77ecaaebf2980c1da6754022dc311, 1868aa4f5fdf4efba3bec6dbe8b432aa242f77bbd341c237016f1d83dc794d26, 2e4a97a5e5b707d13e5cd24156e42a4271778b7a4238f8f5eb2b9f94506a0328, 9d71483144709cb1ad5e4e81486be10644d24c1eadc94c55a7976f2a65ac678c, 91fd834b7248be0103ef53debb02d6a3226b2beb55773de39d7e58de5ddb17ab, 9a33fdf3cebee77622a5364d48f721391d81f45e599141b2e1abeece5bd1359f, 387d6193a63e308ddf152ef73d920e8469e21e0be83c893aa99e6d03d0345c73, fedd1c3d44b52e3918ab2f4f503a10dd5148004730a80c849ec1088c81621db6, 4452dbd1319a0204b5078e0dd80b4ba94ba38b2e757230e2aba73ccce6bb138a, 6a5b6e8ca3ce4f183ae7dc695ee7f83be2f35eb43262e4857a45689acec53142, ac89856979564368315a050127e179e99997b02be6746178bbd0f1d2589053eb, 4fe1668c4f6af02c0a2ee15c9d5f1e2c9b15cd4c15f4d1f49944f288ad1d8c2c, c46d550a3192fe26a0c8ef894e4b5fc3964b1286da6ca9cf8d85fce8bf576553, c28251c79079c8b49b6fb83564df7b358ecbbdbad7df9b63c1dbcec466175220, d3b693bd8b4197485987d5317c7ee507395d8a8aa28195d65aa9c30d9ea45da3, 09a15b8602770a5453be7e2a2fd3f0d37f3357dd53ed605663778e5b1f4b5ba4, dc02312c55d6a81abb919b9ad8ff43944e627d5d89bb080e5b5bab6730ab1b5d, 787577a837fc5dad826f831ee55eeab83cbea6033c2ea4671aaf9d59a353b44a, 43d28c8e6781bee0f55e2c5652faf12074feced91e59a019c3acd359f758be70, adb0ab5224342da461404d5d263cdb2c251eca15abeb267c50e4540b2b37017b, 3cd5262245530d8463fb174e364a7f32e8f066f0abddb31ce7c4847c9042caa5, d8d4e73c8c020e4c4bb59a55ddf408d0558b2d2caef88c81719a066a3e037382, aafa6e469a7062681349d22211f60ef741fd244a78ab4e4354267ba1548de5d1, 38c0c42d7723f1b5efb6389fbc8676ea4b1a24c5287b92b3346bbd912c53b71b, e9ae93253daed34af0092b3c91848fa63d2e675a9d4f142450c9e421f8ad079f, 7e87bab54c16e1158e5e7783aa62f34fb75a8ab54f931593c0f37e658da8dccb, 0c7ab1cdf8058cb2235af06c86aff71b01c31baeedf4dba2023023661d8355c8, be7781a18e30a5af7945df6b828996ee01b874738c189d51d6caed90cd470711, 0a8b97ec8023eba00ffe98ca7877337507d219e9f5181734bc2cb591511d5b68, 7e4c9c70288393170ced61d6962f4a9c128d74c85777c23960f0990109ce863c, 186fde8fb6f0efb6f43ccd35886b3335f4ea59414f4a0b320ddb79bfe12a83a4, 02317897997309a278b44197ccb6ade704905157afb80b984ddb479978244d77, c9b9aaed26a29ebeeb7e921c842c3b95ef484dfce549d4c6e70b220f077c50e4, 5ab8fdec96d5f7d1c8c7df76f01118df304102720f6111f91f401e853474d1c2, 75a24d6b2b06a5feb5db63fda670ff056d9a77b34e375a93f4eeb8e86806d809, verdict recorded, PNGs deleted

CI: backend=github (no ROUTE_DECISION line was printed this slice: the acceptance run 50966766300 was push-triggered and the family-inversion run 50975255486 was a manual gh workflow run -f selftest_name=short-sleep-gate on the same branch head; the red run 50956250073 was push-triggered too; all on the default ubuntu-24.04 runner); single backend: no other backend tried

## Effects-clamp slice (2026-12-22) - the `sleepingBagEffects` clamps and the unknown-entry skip proven in game (evidence-only)

The short-sleep-gate report's `## Next slice` executed: the `sleepingBagEffects`
list's clamps and its skip. D7 proved one entry (`speed;10;1`) and the empty
default; the clamp and skip arms were unit-covered only. **Gate**
(`../_shared/evidence/comforts/slice-comforts-effects-clamp-gate.log`):
`licence-gate.py comforts` exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py
comforts` exit 0 (OURS on main -> Update), registry main head **0.2.14**
(`0b73e5ec...`), no open comforts PR, delivered `comforts.hmod` 174,807 B
`0b73e5ec...`, manifest 0.2.14. **No version is spent**: no product changed
(AGENTS.md "An evidence-only slice is not a version"); the harness is not packed.
Jar census at the gate: the recorded 422,658 B
`comforts-neoforge-9.0.5+1.21.1.jar` (`6b0fd35a...9615`), its
`ComfortsEvents.class` and `ComfortsConfig$Server.class` present; upstream
`5ee1465` clamps each `effect;secs;power` entry (secs 1..1600 x 20 ticks, power
1..4 minus one) and skips an id the registry does not know.

### What changed (`tools/e2e.sh` only)

- The **D14** phase: `sleepingBagEffects = ["minecraft:speed;5000;9",
  "minecraft:not_a_real_effect;10;1", "minecraft:haste;2;2"]`, a full night in a
  fresh bag, and ONE `ctl state` read right after the wake (haste's 40 ticks
  decay fast): `minecraft:speed` must read amplifier **3** (power 9 clamped to 4,
  minus one) with `duration_ticks` in **(31_900, 32_000]** (5000 s clamped to
  1600 s x 20), `minecraft:haste` amplifier **1** with duration in **(0, 40]**
  (2 s x 20), and no entry whose id mentions `not_a_real_effect` (the registry
  lookup skips it).
- `SELFTEST=effects-clamp` inverts the speed amplifier expectation and must
  fail; the D14 header block, the SELFTEST usage list and the PASS summary name it;
  `effects_clamp.png` is the 19th frame in the same default leg (the pre-edit
  inspection found `--offscreen` and 18 `ctl screenshot` calls into `SHOT_DIR`;
  this slice adds the 19th, no harness defect).
- **No Rust change:** `src/lib.rs`/`src/runtime.rs` are untouched; the port stays
  at **48 unit tests** (48 passed, 0 failed). The rule is already unit-covered
  (`parsing_reads_and_clamps_the_wake_effects`: `speed;0;0` -> 20 ticks / amp 0,
  `haste;5000;9` -> 32_000 ticks / amp 3, a broken entry skipped); this slice
  gives it its in-game proof.

### D14, in game (the assertion written first)

Acceptance run 50989833149: `D14 woke, day_time 18009 -> 24012, time_of_day 14;
sleepingBagEffects=[speed;5000;9, not_a_real_effect;10;1, haste;2;2]:
speed '31991 3', haste '31 1', unregistered entries 0; all effects:
[{"amplifier":3,"duration_ticks":31991,"id":"speed"},
{"amplifier":1,"duration_ticks":31,"id":"haste"}]`.

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

- **Acceptance run 50989833149** (`ROUTE_DECISION backend=sengi kind=full
  runner_label=sengi-basic-4-ubuntu-2404`, conclusion **success**, mirrored at
  `../_shared/evidence/github-actions-probes/comforts/run-50989833149/`): ladder
  `cargo test` **48 passed, 0 failed**, clippy `-D warnings` **EXIT:0** (0 warnings),
  fmt **EXIT:0**, native-build **EXIT:0**; the package built twice byte-identical
  (`BUILD_CMP=identical`, 174,807 B, `0b73e5ec...`), `CHECK_EXIT=0`, `FITS_EXIT=0`;
  e2e **PASS + EXIT:0**; inverted generic SELFTEST **FAIL + EXIT:1** ("SELFTEST:
  expected the bag's NBT to carry a respawn point; ... (selftest, must fail). This
  exit 1 is the proof."); `SHOT_GATE=PASS frames=19`.
- **Family-inversion run 50996845919** (`GHSLICE_SELFTEST_NAME=effects-clamp`,
  `ROUTE_DECISION backend=sengi kind=full runner_label=sengi-basic-4-ubuntu-2404`,
  conclusion **success**, mirrored at `run-50996845919/`): default e2e
  **PASS + EXIT:0**; the inverted leg **FAIL + EXIT:1**:
  `FAIL: D14: SELFTEST expected the speed amplifier NOT to be clamped to 3, it was
  (31991 3) (selftest: must fail)` - the proof the D14 assertion can fail. Ladder:
  48 passed / 0 failed, clippy/fmt/native-build `EXIT:0`; `SHOT_GATE=PASS frames=19`.

### Coverage

| Jar family | Verdict |
|---|---|
| `sleepingBagEffects` seconds clamp (1..1600 x 20) | **tested** (D14: `speed;5000;9` read duration 31991, in (31900, 32000]; the unit test's 32_000 exact) |
| `sleepingBagEffects` power clamp (1..4, minus one) | **tested** (D14: amplifier 3 from power 9; `haste;2;2` amplifier 1) |
| `sleepingBagEffects` unknown-entry skip | **tested** (D14: `minecraft:not_a_real_effect;10;1` left no entry; the entry parses, so the skip is the registry lookup) |
| `SELFTEST=effects-clamp` inversion | **tested** (run 50996845919: EXIT:1 with the marker, `(31991 3)`) |
| `sleepingBagEffects` single entry + empty default | tested (D7, as before) |
| `sleepingBagEffects` on a hammock | N/A by design (H15, as before) |

### Package and gates

**Package:** unchanged - `comforts.hmod` **174,807 B**, SHA-256
`0b73e5eccbad6adde39a495b4912257a76c257e0878f32cd6cbe62f48ee7bd0b`, version **0.2.14** at
`7ec3f5b46c...`/`e59da909...`; both hosted runs rebuilt it twice byte-identical
(`package-manifest.txt`: `BUILD_CMP=identical`, both builds the delivered sha, `CHECK_EXIT=0`,
`FITS_EXIT=0`) and the mirror re-deployed the same bytes.

Final gates: `check-slice.py comforts --strict --shots` exit 0, `check-e2e-logs.py comforts
--strict --shots` exit 0, `verify-sdk-package.py comforts` 1/1 exit 0, `check-skills.py --notes
ports/comforts --strict` PASS, `--vision`/`--ci` on this section and the report exit 0.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices (no Rust change; the harness only)

Visual: screenshots read-open 38 frame(s) (19 in each of runs 50989833149 and 50996845919), sha256 717c905247be150478892c07022e528082c5940f47bff1146a5e9b52bb371939, d888b0a401b1cd3fade86a07882bc2d474c60319cea5a65e941648c6e67aaeb3 (effects_clamp.png of each; every frame's hash and verdict is in shots-50989833149/verdict.txt and shots-50996845919/verdict.txt), verdict recorded, PNGs deleted

CI: backend=sengi (ROUTE_DECISION backend=sengi kind=full runner_label=sengi-basic-4-ubuntu-2404, acceptance run=50989833149; the family-inversion run 50996845919 was routed the same way); single backend: no other backend tried

## Break-chance-clamp slice (2026-12-22) - the `sleepingBagBreakChance` clamp proved in game at both ends (evidence-only)

The effects-clamp report's `## Next slice` executed: the `sleepingBagBreakChance` clamp
(0..100). `runtime::parse_config` reads the file value with `n.clamp(0.0, 100.0)`, so 250
behaves as 100 and -5 as 0; the unit test
`parsing_ignores_unknown_keys_and_clamps_values` proves 250 -> 100 and the negative end
shares that one clamp, and E/D7/D13 proved the break arm after a long sleep - the two ends
were unit-covered only. **Gate**
(`../_shared/evidence/comforts/slice-comforts-break-chance-clamp-gate.log`):
`licence-gate.py comforts` exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py comforts`
exit 0 (OURS on main -> Update), registry main head **0.2.14** (`0b73e5ec...`), no open
comforts PR, delivered `comforts.hmod` 174,807 B `0b73e5ec...`, manifest 0.2.14. **No
version is spent**: no product changed (AGENTS.md "An evidence-only slice is not a
version"); the harness is not packed. Jar census at the gate: the recorded 422,658 B
`comforts-neoforge-9.0.5+1.21.1.jar` (`6b0fd35a...9615`), `ComfortsConfig$Server.class` /
`ComfortsEvents.class` present; upstream `5ee1465` defines the chance in the 0..100
percent range and applies it only after >500 ticks slept. **Pin surface re-checked at
7ec3f5b**: `register_configs`/`config_loading`/`config_reloading`/`config_unloading` are
present (`mod_api_generated.rs:7519,7541`, `hooks/mod_configs.rs:19,56`) - the clamp itself
is the port's parse, so no new pin symbol is needed and the slice is expressible.

### What changed (`tools/e2e.sh` only)

- The **D15** phase: `sleepingBagBreakChance = 250` (clamped 100) and a full night in a
  fresh bag - the head AND foot must read `minecraft:air` afterwards; then
  `sleepingBagBreakChance = -5` (clamped 0) and the same full night in a fresh bag - the
  head must still read `comforts:sleeping_bed[...part=head]`. The two clamped ends in one
  run, each a certain outcome instead of a roll.
- `SELFTEST=break-chance-clamp` inverts the break expectation (the 250 bag must NOT
  break) and must fail; the D15 header block, the SELFTEST usage list and the PASS summary
  name it; `break_chance_clamp.png` is the 20th frame in the same default leg (the pre-edit
  inspection found `--offscreen` and 19 `ctl screenshot` calls into `SHOT_DIR`; this slice
  adds the 20th, no harness defect).
- **No Rust change:** `src/lib.rs`/`src/runtime.rs` are untouched; the port stays at
  **48 unit tests** (48 passed, 0 failed). The rule is already unit-covered
  (`parsing_ignores_unknown_keys_and_clamps_values`: 250 -> 100) and E/D13 cover the break
  arm; this slice gives the clamp its in-game proof.

### D15, in game (the assertion written first)

Acceptance run 51010903449: `break-chance-250 bag asleep at -16 93 0 (day_time 18009)`;
`D15 break-chance-250: woke, day_time 18009 -> 24015, time_of_day 17`;
`after a full night at sleepingBagBreakChance=250: head 'minecraft:air', foot 'minecraft:air'`;
`D15 break-chance-negative: woke, day_time 18009 -> 24015, time_of_day 17`;
`after a full night at sleepingBagBreakChance=-5: head
'comforts:sleeping_bed[facing=south,occupied=false,part=head]'`.

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin 7ec3f5b)

- **Acceptance run 51010903449** (push-triggered on branch head `14f8d063`, conclusion
  **success**, mirrored at `../_shared/evidence/github-actions-probes/comforts/run-51010903449/`):
  ladder `cargo test` **48 passed, 0 failed**, clippy `-D warnings` **EXIT:0** (0 warnings), fmt
  **EXIT:0**, native-build **EXIT:0**; the package built twice byte-identical
  (`BUILD_CMP=identical`, 174,807 B, `0b73e5ec...`), `CHECK_EXIT=0`, `FITS_EXIT=0`; e2e
  **PASS + EXIT:0**; inverted generic SELFTEST **FAIL + EXIT:1** ("SELFTEST: expected the bag's
  NBT to carry a respawn point; ... (selftest, must fail). This exit 1 is the proof.");
  `SHOT_GATE=PASS frames=20`.
- **Family-inversion run 51019596354** (`GHSLICE_SELFTEST_NAME=break-chance-clamp`,
  `ROUTE_DECISION backend=sengi kind=full run=51019596354 runner_label=sengi-basic-4-ubuntu-2404`,
  conclusion **success**, mirrored at `run-51019596354/`): default e2e **PASS + EXIT:0**;
  the inverted leg **FAIL + EXIT:1**:
  `FAIL: D15: SELFTEST expected the break-chance-250 bag NOT to break, it broke (selftest: must fail)`
  - the proof the D15 assertion can fail. Ladder: 48 passed / 0 failed, clippy/fmt/native-build
  `EXIT:0`; `SHOT_GATE=PASS frames=20`.

### Coverage

| Jar family | Verdict |
|---|---|
| `sleepingBagBreakChance` high clamp (250 -> 100) | **tested** (D15: a full night broke both halves, head and foot air) |
| `sleepingBagBreakChance` low clamp (-5 -> 0) | **tested** (D15: the same night left the head standing `part=head`) |
| `SELFTEST=break-chance-clamp` inversion | **tested** (run 51019596354: EXIT:1 with the marker) |
| `sleepingBagBreakChance` unclamped in-range value (100 breaks / 0 survives) | tested (E, D13, D7) |

### Package and gates

**Package:** unchanged - `comforts.hmod` **174,807 B**, SHA-256
`0b73e5eccbad6adde39a495b4912257a76c257e0878f32cd6cbe62f48ee7bd0b`, version **0.2.14** at
`7ec3f5b46c2cd06bff377e8080bffef3e7edff19`/`e59da9094f0c2fdda6c627fe9eff22dec6a906f0`; both
hosted runs rebuilt it twice byte-identical (`package-manifest.txt`: `BUILD_CMP=identical`, both
builds the delivered sha, `CHECK_EXIT=0`, `FITS_EXIT=0`) and the mirror re-deployed the same bytes.

Final gates: `check-slice.py comforts --strict --shots` exit 0, `check-e2e-logs.py comforts
--strict --shots` exit 0, `verify-sdk-package.py comforts` 1/1 exit 0, `check-skills.py --notes
ports/comforts --strict` PASS, `--vision`/`--ci` on this section and the report exit 0.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices (no Rust change; the harness only)

Visual: screenshots read-open 40 frame(s) (20 in each of runs 51010903449 and 51019596354), sha256 e544e7a562dacb6a7634f74833ba791e33c1576f1fe5b1035b20ddfb7c9be71e, 10c9b9b4186d6bf0d66ed2f1a92027de64df21e48f7b32179d6c9db61f86df91 (break_chance_clamp.png of each; all 40 hashes and verdicts are in ../_shared/evidence/comforts/shots-51010903449/verdict.txt and shots-51019596354/verdict.txt), verdict recorded, PNGs deleted

CI: backend=sengi (ROUTE_DECISION backend=sengi kind=full run=51019596354 runner_label=sengi-basic-4-ubuntu-2404; the acceptance run 51010903449 was push-triggered and printed no ROUTE_DECISION); single backend: no other backend tried

## Effects-lower-clamp slice (2026-12-25) - the `sleepingBagEffects` lower clamps proven in game, re-cut at ee172b7 (0.2.15)

The break-chance-clamp report's `## Next slice` executed: the `sleepingBagEffects` **lower**
clamps, and the port was re-cut to the new campaign pin `ee172b7` / game `26.4.1` (0.2.15).
**Gate** (`../_shared/evidence/comforts/slice-comforts-hy4-gate.log`): `licence-gate.py comforts`
exit 0 (LGPL-3.0-or-later rank 1), `dispatch-gate.py comforts` exit 0 (OURS on main -> Update),
`precheck-mod.py` exit 3 (continuation slice), registry main head **0.2.14** (`0b73e5ec...`), no
open comforts PR, delivered `comforts.hmod` 174,807 B `0b73e5ec...`, manifest 0.2.14 at
`7ec3f5b`/26.3. `repin-port.sh comforts --bump patch --apply` moved the manifest to **0.2.15**,
game **26.4.1**, horizon `ee172b7b...`, mixins `4b21053b...` and staged `.horizon/sdk/` from
`ports/_shared/sdk/ee172b7/` (never double-bumped). Jar census at the gate: the recorded 422,658 B
`comforts-neoforge-9.0.5+1.21.1.jar` (`6b0fd35a...9615`), `ComfortsConfig$Server.class` /
`ComfortsEvents.class` present; upstream `5ee1465` parses `effect;secs;power`, clamps seconds
1..1600 x 20 ticks and power 1..4 minus one, and skips an unknown id.

### D16, in game (the assertion written first)

With `sleepingBagEffects = ["minecraft:speed;0;0"]`, a full night in a fresh bag, ONE `ctl state`
read right after the wake: `minecraft:speed` reads amplifier **0** (power 0 clamped to 1, minus
one) and `duration_ticks` in **(0, 20]** (0 s clamped to 1 s x 20). `SELFTEST=effects-lower-clamp`
inverts the duration bound and must fail. The D16 harness existed from the interrupted 2026-12-23
attempt (acceptance run 51230487498 green but never published); this slice carried it through the
26.4.1 harness fixes and proved it again at the pin.

### Harness fixes at 26.4.1 (all `tools/e2e.sh`; each kept with its failing run)

- H head break: at 26.4.1 the drop can be picked up while mining, so the floor-only count read 0
  (red run 51676039817: `FAIL: breaking the hammock head dropped no hammock (observed 0)`); now
  counts floor + inventory delta like H2/H16 and aims with `look-at-block`.
- `ctl break` needs the camera aimed: phase F broke the bag without aiming (run 51681233035:
  `FAIL: line 310: '"" --socket "" ""' exited 1`); every remaining un-aimed `ctl break`
  site now calls `ctl look-at-block` first (F, G, H2, foot halves, vertical lever control, H16).
- D16 wake poll: the sleep skip at 26.4.1 can outlast the old 40 x 1-tick poll (run 51685660712:
  `FAIL: D16: still asleep after the night`, all other phases through D15 green); widened to
  240 x 1-tick iterations (the same-state effect read is kept).

### Hosted evidence (Tier G; `test/github-actions-comforts`, pin ee172b7)

- **Acceptance run 51692815407** (`ROUTE_DECISION backend=github kind=full run=51692815407
  runner_label=ubuntu-24.04`, conclusion **success**, mirrored at
  `../_shared/evidence/github-actions-probes/comforts/run-51692815407/`): ladder `cargo test`
  **48 passed, 0 failed**, clippy `-D warnings` **EXIT:0** (0 warnings), fmt **EXIT:0**,
  native-build **EXIT:0** (`native-ee172b7-b80f5c020eae`); the package built twice byte-identical
  (`BUILD_CMP=identical`, 174,949 B, `e15255f07b9f...`), `CHECK_EXIT=0` (`comforts 0.2.15
  (native-mod, format native-1/ee172b7b.../4b21053b..., for 26.4.1)`), `FITS_EXIT=0` (`ee172b7
  made for`); e2e **PASS + EXIT:0**; inverted generic SELFTEST **FAIL + EXIT:1** ("SELFTEST:
  expected the bag's NBT to carry a respawn point; ... (selftest, must fail). This exit 1 is the
  proof."); `SHOT_GATE=PASS frames=21`.
- **Family-inversion run 51698065301** (manual `gh workflow run -f selftest_name=effects-lower-clamp`
  of the same branch head `1576744`, conclusion **success**, mirrored at `run-51698065301/`):
  default e2e **PASS + EXIT:0**; the inverted leg **FAIL + EXIT:1**:
  `FAIL: D16: SELFTEST expected the speed duration NOT to be clamped to (0, 20], it was (17 0) (selftest: must fail)`
  - the proof the D16 assertion can fail. Ladder: 48 passed / 0 failed, clippy/fmt/native-build
  `EXIT:0`; `SHOT_GATE=PASS frames=21`.
- D16 lines, acceptance: `lower-clamped-effects bag asleep at 3 93 8 (day_time 18007)`;
  `D16 woke, day_time 18007 -> 24004; sleepingBagEffects=[speed;0;0]: speed '18 0'; all effects:
  [{"amplifier":0,"duration_ticks":18,"id":"speed"}]`. Family run: `speed '17 0'`, day_time
  18008 -> 24005. H fix line (acceptance): `head break yielded 1 x comforts:white_hammock_bed
  (floor+inventory)`.

### Coverage

| Jar family | Verdict |
|---|---|
| `sleepingBagEffects` seconds lower clamp (0 -> 1 s x 20) | **tested** (D16: `speed;0;0` read duration 18 / 17, in (0, 20]) |
| `sleepingBagEffects` power lower clamp (0 -> 1 minus one) | **tested** (D16: amplifier 0) |
| `SELFTEST=effects-lower-clamp` inversion | **tested** (run 51698065301: EXIT:1 with the marker, `(17 0)`) |
| every earlier coverage row at the new pin ee172b7 / 26.4.1 | **tested** (the full default leg in both runs: bags, hammocks, ropes, configs, D1-D16, H-H16) |
| harness: head-break drop counts floor + inventory; aimed breaks | **tested** (51676039817 red, 51681233035 red, 51692815407 green) |

### Package and gates

**Package:** `comforts.hmod` **174,949 B**, SHA-256
`e15255f07b9f919859bcc8da44d30438873f7f93d81701cfa1f9af2f4ff837dd`, version **0.2.15** at
`ee172b7b26ebc080a62d0914363e5e3c4de68c84`/`4b21053b491513f3991272cca1898e39889de06c`; both hosted
runs rebuilt it twice byte-identical (`package-manifest.txt`: `BUILD_CMP=identical`, both builds
the delivered sha, `CHECK_EXIT=0`, `FITS_EXIT=0`) and the mirror re-deployed the same bytes.

Final gates: `check-slice.py comforts --strict --shots` exit 0, `check-e2e-logs.py comforts
--strict --shots` exit 0, `verify-sdk-package.py comforts` 1/1 exit 0, `check_261_dialect.py
comforts.hmod` exit 0, `gen_hammock.py --check` / `gen_dyed_bags.py --check` exit 0,
`check-skills.py --notes ports/comforts --strict` PASS, `--vision`/`--ci` on this section and
the report exit 0, `--cf` on this section and the report exit 0.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices (no Rust change; the harness only)

Visual: screenshots read-open 42 frame(s) (21 in each of runs 51692815407 and 51698065301), sha256 271ddb01b588dd152e5a2e8afe918643d3122163ec494eaa77b34442b7c9a673, d49788207f21dd608bfafeaf68a91f04e0a5a450cd90bdcab9ff889cb0a8485a, cb8efee3da7446a9aaaa034111cdc720c9a8a9c528b932bc2cd56005d37fca3e, a938846d94a53ad6fda90ff04f948433cd89a699890d86000b88660ff0590cfd, 027ab692986e4c62080705e077b1429fce1f59cbec45ea843087bfe0c2c8ace3, cc2036afd0c3b6178616ef2a4e4249dea92f74f6c21ab481cd04e95b5dc7355e, 82b08fdb925fbde55350a428ec882f006461396295d1ef0b37389d9ad25ff1fd, 7923aead990408f80ccc2930fa5a6127cebb3d38a0d9129ee3cd119e10ade93a, a96eb60b692fbc8b47fb368d159f0e12bc345d443c36f06c88b6b65396f30377, c6b24a1a5911a830940a8b6dd39802d94ca9ad887c61ebd71eec105728ab27a9, 8d7818d6444d656980af15fc1f472211d5eb8e15901675ff1fe0f98463fcf12a, 27b9b5c97c7df73c774f8874e7a1dcb1759fb4542f407dc12edcf4d47367e5fe, 4b3b07e5f3e23f868feb9edc0d0ef51b2c5794e5605df3790ca61ecbb4fb23b9, 257d463a7d78bd474907784b58b75d0260629e74eeb94aa5a7c87f314402fcb1, 7ef740f8afb06afe29721593bed9deeec23d2c20d6ae395f16df5e5264989f01, 151ac35fc1804b743bac046fc105dc84967b5b7aa29e0b243a34e2e710ca5523, 0448cb0cdab8eceb8c27cfef9edca318377c553a43456076f3fe6f1e3182c3cb, 9e3b4a336daf5be30efbec7f43c5038a40784e5ae4af3e051771b48ac3f76ea7, 7d542fa6c9a3cd06e0a428496bc68122dd7a5b41cee3175ab0bdd1be149aebf8, e0a408aa7bac7d3342ce6c3a4f19adda664335bc60e1e67251e735cf29aea3d5, 9dd139882c28e512e1144f48b71e46331790a0bf1281aeab6b93471ad4e59f51, 41dcb37b0f2cea60f5cab37ec1aaf5c75f6bb314eb0eaf7522b275c707ab563d, 3ec041f80b10c6d4f0c58034ef8fd08b8b65f1c8b18d888f4dd1a1ddc627ec26, 69328c36cca40b7e035c066e9e8f2a15869cd554c017ceaa9e3e714dba3b40f1, ba15b10c4d55164f593ec645d0976adb7954c1738646f0399e6016769d907e14, fc5c181c59f685d94e54b00d2bcd3a65eac80e9fb12a1169270822c63689641c, d0001a58b1a17350888020c218b4279ddf2db5d88fea8f0f4cdb6c85c3c10ba5, daae08a2fa487f793e92be0ac505936f2a1697e3e9f8044b246f6407ad612e6a, e10a0dc5b5246b37fba2b14907a29d97d6ee9a8a1feeb64378bed0b9979bb0af, 05a5f6c517cf1446f11ced63a8968f66039f9239b321a73be258234cffd9a4ff, e021eab586a56c8234f53c96a0f101550d3047727aa7ee40a29fe6a3a4ca6c4c, 52eeb43da61d26b1a5bee95bb99687a9c30f377080a60c435d72d3f62c8410b5, d0e513c20a52db47ec1437e31b40bbe38f8eae226b63c5ff5d3c3f196d3eec74, 052369753ab763989d640133aea32535ae18a2778dbc405a3e545b26b88a242e, fa6689e2e85508be91005963ab54664cc2048240a2fb1dc7cbf3cd0660381479, 7eb8e73e44bc9e58d1032f4e8d3fa7e828199dc1e1f5e77f1f756d43573aa02e, 29c3ba4b6cb2d8ecdc53d8361bddd334d2054f171da1f27751cbd09d5ca81252, aa62dcb87b0d830ddbd21d318cc521487536d1e9e1aaec1f8b11eeeab00c7fe1, b86f12cacac2eab440d64fafbf9269de214f012303e89c0d08721babc403c85d, f6207ea1ca0a83131aeee1edfed2aef1d33b3b8d1696cc1172e695fedd425677, 424f599a715a4011a5b21edbd7c249cf73056847482fe895dc4cff9fe49a164a, 01b5fa5455d8036bfea1018051ff187705987f0ab934120a68e5872def30a789 (every frame's hash and verdict is in ../_shared/evidence/comforts/shots-51692815407/verdict.txt and shots-51698065301/verdict.txt), verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full run=51692815407 runner_label=ubuntu-24.04; the family-inversion run 51698065301 was a manual gh workflow run -f selftest_name=effects-lower-clamp of the same branch head 1576744 and printed no ROUTE_DECISION line); single backend: no other backend tried
