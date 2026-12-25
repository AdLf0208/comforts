#!/usr/bin/env bash
# In-game check for the Comforts sleeping-bag port (SDK package, mod API 0.2).
#
# NEEDS A LAUNCHER-BUILT GAME. The retired `.hnmod` was compiled into a game by the
# staging tools; the flat SDK package is built by the launcher instead:
#
#   horizon-launcher native-build ports/comforts --instance <instance> --trust-native-code
#   GAME=<instance>/horizon-client tools/e2e.sh
#
# The package carries its own content (assets/ + data/ are inside `comforts.hmod`), so there is
# no `--dev-mod` leg and no embedded-content leg any more. `CONTROL_GAME=` optionally names the
# same build WITHOUT the mod: the run then checks that both ids are unknown there, so the
# default leg's bag cannot come from a vanilla world. Without it the control is skipped and
# SELFTEST=1 stays the fail-capable proof.
#
# The scenario, once the bag is known:
#  A. Night sleep in the bag skips the night (the clock reaches the next morning) and the
#     player wakes up again.
#  B. That sleep does NOT set the respawn point: no "Respawn point set" line, no `respawn` in
#     the player's NBT, and after a death the player respawns at the world spawn, not at the bag.
#  C. The vanilla bed control DOES set the spawn: the same night sleep shows the message, the
#     NBT carries `respawn`, and the death respawns at the bed. An implementation that ignored
#     `player_set_spawn` fails B while C still passes — so the scenario is fail-capable.
#  D. A daytime sleep in the bag is refused with the default `sleepingBagUse`
#     ("NIGHT"); with `sleepingBagUse = "DAY"` the same bag sleeps by day and refuses at night
#     (the config is live, not a constant).
#  D2. `restrictSleeping = true` refuses a second sleep right after the first; with it false
#     the same click sleeps again (the config again).
#  D3. The sleeping window's other two values: `sleepingBagUse = "NONE"` refuses the night
#     click that NIGHT grants (same bag, same hour), and `DAY_OR_NIGHT` sleeps at noon (to the
#     dusk) and at night, while the same noon click under NIGHT is refused.
#     SELFTEST=sleep-window inverts the NONE expectation and must fail.
#  D4. The wake-time offsets: with `dayWakeTimeOffset = 1000` a night sleep wakes at
#     time_of_day ~1000 (the offset-0 baseline reads < 400) and the day span starts at 1100,
#     so a time-500 click that sleeps under the default span is refused; with
#     `nightWakeTimeOffset = 1000` a noon day sleep wakes at ~12999 (the baseline reads
#     ~11999). SELFTEST=wake-offset inverts the day-offset expectation and must fail.
#  D5. The day span's end: with `sleepingBagUse = "DAY"` a time-12000 click is refused under
#     the default end (11900) and sleeps with `nightWakeTimeOffset = 1000` (end 12900, waking
#     at ~12999). SELFTEST=wake-offset-end inverts the baseline refusal and must fail.
#  D6. `restMultiplier` (upstream clamps it to 1.0..20.0): with `restrictSleeping = true` a
#     click some ticks after a night sleep is refused at the default 2.0 (the tired window
#     is slept/2) but sleeps at 20.0 (slept/20) at the same distance from the wake; the
#     refusal's actionbar is upstream's not-sleepy text. SELFTEST=rest-multiplier inverts
#     the 2.0 refusal and must fail.
#  D7. `sleepingBagEffects` (a list of `effect;duration(secs);power`) applies on waking
#     from a bag: the default empty list leaves no speed after a full night, and
#     `["minecraft:speed;10;1"]` gives minecraft:speed with amplifier 0 and a duration
#     up to 200 ticks (10 s x 20), read from the state and the player NBT.
#     `sleepingBagBreakChanceLuckMultiplier` moves the break chance: at chance 100 and
#     multiplier 1, luck 1 cancels the break and luck 0 keeps it.
#     SELFTEST=wake-effects inverts the effects expectation and must fail.
#  D9. The sleep statistic: a scoreboard objective on
#     `minecraft.custom:minecraft.sleep_in_bed` reads the pin's own counter. A bag
#     night moves it by exactly one, a vanilla bed night moves it by exactly one too
#     (the differential: the counter is the game's shared statistic, so an extra port
#     award would read two), and a refused noon click moves it by nothing.
#     SELFTEST=slp-stat inverts the bag expectation and must fail.
#  D10. The phantom-rest restore: a scoreboard objective on
#     `minecraft.custom:minecraft.time_since_rest` mirrors the counter the port
#     corrects. A bag night at the default `sleepingBagsStopPhantoms=true` keeps
#     vanilla's reset (the counter drops to the wake's few ticks); with the key
#     false the pre-sleep value is put back, so the wake reads at or above it
#     (and not 100 ticks above: the restore is exact). The H11 control's
#     hammock proves the same for `hammocksStopPhantoms=false` at noon, and
#     its DEFAULT (true) keeps vanilla's reset for the hammock too (the
#     counter drops), so the hammock has both arms of the differential.
#     SELFTEST=phantom-rest inverts the false expectation and must fail;
#     SELFTEST=hammock-phantom-default inverts the hammock default drop.
#  D11. An EARLY wake (before the 100-tick deep sleep) restores the phantom
#     timer too: with `sleepingBagsStopPhantoms=false` a bag night is started,
#     the head is set to air ~20 ticks later (the pin wakes a sleeper whose
#     bed is gone, naming the now-air head), and the wake reads at or above
#     the pre-sleep value instead of the reset few ticks. The restore is not
#     the bag's own arm, so a gone bed must not skip it.
#     SELFTEST=early-wake inverts the restore expectation and must fail.
#     The DEFAULT arm runs the same early wake with `sleepingBagsStopPhantoms`
#     left true: vanilla's reset stands and the wake reads below the pre-sleep
#     value - the differential proving the restore above is the config, not the
#     wake path itself. SELFTEST=early-wake-default inverts that drop.
#  D12. The same EARLY wake for a hammock: with `hammocksStopPhantoms=false` a
#     noon hammock sleep is started on a fresh pair at the H11 cells, its head
#     is set to air ~20 ticks later (before the 100-tick deep sleep), and the
#     wake reads at or above the pre-sleep value instead of the reset few
#     ticks. The hammock key is read at enter like the bag's, and the leave
#     restore is shared, so a gone hammock must not skip it.
#     SELFTEST=hammock-early-wake inverts the restore expectation and must fail.
#     The DEFAULT arm runs the same early wake with `hammocksStopPhantoms`
#     left true: vanilla's reset stands and the wake reads below the pre-sleep
#     value - the differential proving the restore above is the config, not the
#     wake path itself. SELFTEST=hammock-early-wake-default inverts that drop.
#  D13. The bag's `>500`-tick gate on its wake arm (the config table's
#     `sleepingBagBreakChance` row, its lower side): with
#     `sleepingBagBreakChance = 100` and `sleepingBagEffects =
#     ["minecraft:speed;10;1"]`, a bag clicked at night and woken ~20 ticks
#     later by the leave-bed key (Escape, `play_keys.rs:34`) keeps its head
#     standing and applies no speed, while the same config after a full night
#     (the control in this run) breaks the bag and carries the effect.
#     `sleepingBagsStopPhantoms = false` in the short arm is the hook-ran
#     proof: the leave restore of `time_since_rest` is only observable if
#     `player_bed_leave` really ran on that wake, so the gate cannot be
#     vacuous (a wake that skipped the hook would also skip the bag arm).
#     SELFTEST=short-sleep-gate inverts the survival expectation and must fail.
#  D14. The `sleepingBagEffects` list's clamps and its unknown-entry skip:
#     with `["minecraft:speed;5000;9", "minecraft:not_a_real_effect;10;1",
#     "minecraft:haste;2;2"]` a full night in a bag reads back speed with
#     amplifier 3 (power 9 clamped to 4, minus one) and a duration in
#     (31900, 32000] (5000 s clamped to 1600 s x 20), haste with amplifier 1
#     and a duration in (0, 40] (2 s x 20), and no entry at all for the
#     unregistered id (the registry lookup skips it).
#     SELFTEST=effects-clamp inverts the speed amplifier expectation and must
#     fail.
#  D15. The `sleepingBagBreakChance` clamp: the file's value is clamped to
#     0..100 when it is read (`runtime.rs` parse_config), so 250 behaves as 100
#     and -5 as 0. The unit test proves the parse; this clicks both ends: one
#     full night at 250 must break BOTH halves, the same night at -5 must leave
#     the head standing as the head half.
#     SELFTEST=break-chance-clamp inverts the break expectation and must fail.
#  D16. The `sleepingBagEffects` LOWER clamps: D14 proved the upper side; with
#     `["minecraft:speed;0;0"]` a full night in a bag reads speed back with
#     amplifier 0 (power 0 clamped to 1, minus one) and a duration in
#     (0, 20] (0 s clamped to 1 s, x 20), from ONE state read right after the
#     wake because the 20-tick duration decays fast.
#     SELFTEST=effects-lower-clamp inverts the duration bound and must fail.
#  E. `sleepingBagBreakChance = 100` makes the bag break on waking (both halves gone, nothing
#     dropped); the bag from A survived its night at the default 0, which is the differential.
#  F. Breaking the bag by hand returns one item (the 26.3 loot table's head-only self-drop).
#  G. (0.2.2 dyed bags) Each of the 15 dyed colours: give counts in the inventory,
#     place reads back head+foot ids, breaking the head drops the same id; the red
#     bag sleeps at night and does not replace the vanilla-bed respawn point from C
#     (death respawns at that bed, >3 blocks from the red bag); every shaped and
#     dye recipe crafts in the grid (output asserted, ingredients consumed).
#     A screenshot of the placed red bag is taken in-run.
#  H. (0.2.3 white hammock) A hammock click on plain stone is refused (no rope);
#     a rope mounts on a wall face only (a floor click is refused); clicking a
#     partnered rope pair hangs the hammock between them (both halves read
#     back, one hammock consumed, a second click refused); the hammock sleeps
#     at noon to the dusk under the default hammockUse=DAY and refuses at
#     night; breaking its head drops it and releases the ropes (it re-hangs);
#     the rope and hammock recipes craft with ingredients consumed. The
#     sleeping-bag differential at noon is phase D above.
#  H2. (0.2.4) Every other hammock colour hangs on the same partnered ropes,
#     reads back on both halves, consumes one, drops on a head break; the red
#     one sleeps at noon to the dusk and refuses at night.
#  H4. (0.2.4) The vertical rope click: a vanilla lever on the same top face is
#     the geometry control (it places); a rope click there places nothing and
#     keeps the stack on BOTH sides (the server's count read through a
#     `clear … 0` command, the client's through the harness inventory).
#  H3. (0.2.4) All 16 hammock shaped recipes and all 16 dye recipes craft in
#     the grid (output asserted, ingredients consumed).
#  H5. (0.2.5) Breaking a rope that supports a hammock removes BOTH hammock
#     halves and drops the head's loot exactly once (the port used to set them
#     to air with no drops); the partner rope survives. Differential: breaking
#     a rope with no hammock drops no hammock, but does drop its rope.
#  H6. (0.2.5) A supporting rope popped by its WALL going away (the level's
#     shape update, not a player break) still takes the hammock down and drops
#     the head's loot; the other rope's pop with no hammock drops only a rope.
#  H7. (0.2.6) The rope is waterlogged: a water bucket on it reads back
#     waterlogged=true and it acts as a water source (a hole under it fills,
#     while a hole under a dry rope stays air); the empty-bucket click on the
#     dry rope changes nothing. A hammock hung on the pair carries no
#     waterlogged property and a bucket cannot change it - the recorded
#     refusal for the bed family (no bed template declares waterlogged).
#     SELFTEST=waterlogged inverts the bucket expectation and must fail.
#  H8. (evidence) A supporting rope popped by its FAR wall (the wall behind
#     the hammock's other rope) still takes BOTH halves down and drops the
#     head's loot exactly once; the same far wall break with no hammock drops
#     only its rope. H6 popped the near rope with a hammock hanging and the far
#     rope as its no-hammock control; this is the untested far-rope direction
#     (the head hears the shape update first and the partner must follow).
#  H9. (evidence) The rope's waterlogged state at PLACEMENT and PICKUP: a rope
#     placed against a wall into a water cell reads waterlogged=true; broken,
#     the cell reads minecraft:water again and exactly one rope drops. The
#     differential is a dry cell: placed waterlogged=false, broken it leaves
#     air and drops exactly one rope. The ladder template owns the rule.
#     SELFTEST=waterlogged-placement inverts H9's wet expectation and must fail.
#  H10. (0.2.7) The rope's upstream SUPPORTING state is a real declared
#     property: hanging a hammock claims both ropes (supporting=true), breaking
#     it releases them (false), a re-hang claims them again, and the surviving
#     rope of a popped pair drops its claim through its own shape update (H8).
#     SELFTEST=supporting inverts the claim expectation and must fail.
#  H11. (evidence) The hammock placement refusals: a hammock click against a
#     single rope (no partner) is refused with the parsed reply (changed=false,
#     no inventory change, clicked state unchanged), no block placed, the stack
#     kept on BOTH sides and upstream's missing_rope actionbar; a partnered
#     pair whose foot or head cell is obstructed by stone is refused the same
#     way with the no_space actionbar; the same pair with both cells cleared
#     hangs the hammock (one consumed, both ropes claimed) as the control.
#     SELFTEST=hammock-refusal inverts the missing-partner expectation and
#     must fail.
#  H12. (0.2.9) The supporting state's own model: while a hammock hangs, both
#     ropes select the jar's `rope_and_nail_s` variant; after the head break
#     they select the plain `rope_and_nail` one. The variant is read from the
#     shipped blockstate (model + y rotation), and a frame of each state is
#     captured for read-open. SELFTEST=supporting-model inverts the expectation
#     and must fail.
#  H13. (0.2.10) The plain state draws the jar's own `rope_and_nail` model with
#     the jar blockstate's own rotations: on a fresh rope (no hammock) the full
#     `ctl block` state reads facing/supporting=false/waterlogged=false, the
#     shipped blockstate answers east with y=270 and west with y=90, and a frame
#     is captured for read-open. The port's old plain model was drawn with the
#     wall on the opposite side, which is why its rotations were swapped.
#     SELFTEST=plain-model inverts the expectation and must fail.
#  H14. (evidence) The hammock's time window beyond DAY: on the H11 control
#     hammock at noon, `hammockUse = "NONE"` refuses the click `DAY` grants
#     (sleeping=null, the vanilla not-possible-now actionbar), and
#     `DAY_OR_NIGHT` sleeps at noon (to the dusk) and at night. The bag's
#     NONE/DAY_OR_NIGHT were proved in D3; this is the hammock's own key.
#     SELFTEST=hammock-window inverts the NONE expectation and must fail.
#  H15. (evidence) The hammock's break/effect exemption: at
#     `sleepingBagBreakChance = 100` with `sleepingBagEffects =
#     ["minecraft:speed;10;1"]`, a noon hammock sleep leaves BOTH halves
#     standing and applies no effect, while a bag night at the SAME config
#     breaks the bag and carries minecraft:speed (the positive control that
#     the config is live). `player_bed_leave` applies both inside its
#     sleeping-bag arm only. SELFTEST=hammock-exempt inverts the survival
#     expectation and must fail.
#  H16. (evidence) A stale support claim does not block a hang, and the claim
#     is re-derived: both H11 ropes are left `supporting=true` with both
#     hammock cells air (a claim no hammock backs), a white hammock still hangs
#     (foot and head placed, exactly one consumed on client and server - the
#     stale claim must not block it), both ropes read supporting=true after
#     the hang, and breaking the head reads both supporting=false. The 0.2.7
#     coverage row "stale claim ignored while placing" was unit-covered only
#     (`support_holds`); SELFTEST=stale-support inverts the hang expectation
#     and must fail.
#
#   GAME=… tools/e2e.sh                  # the scenario (+ CONTROL_GAME= control when given)
#   SELFTEST=1 GAME=… tools/e2e.sh       # corrupt expectation: the bag MUST have set a spawn,
#                                        # which is impossible; exits 1, proving B can fail
#   SELFTEST=sleep-window GAME=… tools/e2e.sh  # inverts D3's NONE expectation; must fail
#   SELFTEST=wake-offset GAME=… tools/e2e.sh   # inverts D4's day-offset wake expectation; must fail
#   SELFTEST=wake-offset-end GAME=… tools/e2e.sh  # inverts D5's span-end refusal; must fail
#   SELFTEST=rest-multiplier GAME=… tools/e2e.sh  # inverts D6's tired-window refusal; must fail
#   SELFTEST=wake-effects GAME=… tools/e2e.sh     # inverts D7's wake-effect expectation; must fail
#   SELFTEST=supporting GAME=… tools/e2e.sh      # inverts H10's rope-support claim; must fail
#   SELFTEST=hammock-refusal GAME=… tools/e2e.sh # inverts H11's missing-partner refusal; must fail
#   SELFTEST=supporting-model GAME=… tools/e2e.sh # inverts H12's model expectation; must fail
#   SELFTEST=plain-model GAME=… tools/e2e.sh       # inverts H13's plain-model expectation; must fail
#   SELFTEST=hammock-window GAME=… tools/e2e.sh    # inverts H14's NONE expectation; must fail
#   SELFTEST=hammock-exempt GAME=… tools/e2e.sh    # inverts H15's hammock survival; must fail
#   SELFTEST=slp-stat GAME=… tools/e2e.sh          # inverts D9's sleep-stat expectation; must fail
#   SELFTEST=phantom-rest GAME=… tools/e2e.sh      # inverts D10's restore expectation; must fail
#   SELFTEST=hammock-phantom-default GAME=… tools/e2e.sh  # inverts D10's hammock-default drop; must fail
#   SELFTEST=early-wake GAME=… tools/e2e.sh        # inverts D11's early-wake restore; must fail
#   SELFTEST=early-wake-default GAME=… tools/e2e.sh  # inverts D11's default bag drop; must fail
#   SELFTEST=hammock-early-wake GAME=… tools/e2e.sh  # inverts D12's hammock early-wake restore; must fail
#   SELFTEST=hammock-early-wake-default GAME=… tools/e2e.sh  # inverts D12's default hammock drop; must fail
#   SELFTEST=short-sleep-gate GAME=… tools/e2e.sh  # inverts D13's short-sleep survival; must fail
#   SELFTEST=effects-clamp GAME=… tools/e2e.sh     # inverts D14's speed amplifier clamp; must fail
#   SELFTEST=break-chance-clamp GAME=… tools/e2e.sh # inverts D15's break at 250 (clamped 100); must fail
#   SELFTEST=effects-lower-clamp GAME=… tools/e2e.sh # inverts D16's duration lower bound; must fail
#   SELFTEST=stale-support GAME=… tools/e2e.sh     # inverts H16's stale-claim hang; must fail
#
# The 0.1.0 runs in ../_shared/evidence/comforts/ (e2e-embedded*.log) are historical: they drive
# the retired bundle's embedded-content path, which no longer exists in the SDK package.
#
# Harness notes: this port registers no commands, so `ctl command` is used rather than
# `ctl chat "/cmd"`. The world is survival (loot tables and mining behave as for a player) on a
# stone floor at y=63; `ctl place` places against a neighbour face, so the player stands two
# blocks west and aims at the floor. A bed sets `part=head`/`part=foot`, so every check finds
# the halves by reading the block state instead of assuming the placement direction.
set -Eeuo pipefail

CLONE=${CLONE:-$PWD}
PORT=${PORT:-$CLONE}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-/tmp/opencode/comforts-e2e.sock}
GAME=${GAME:-}
CONTROL_GAME=${CONTROL_GAME:-}
SELFTEST=${SELFTEST:-0}
KEEP=${KEEP:-0}
CTL=${CTL:-$PORT/target/horizon-cargo/fast/horizon-ctl}
EVIDENCE=$CLONE/ports/_shared/evidence/comforts
LEG=sdk
[ "$SELFTEST" != 0 ] && LEG="$LEG-selftest"
LOG=${LOG:-$EVIDENCE/e2e-$LEG.log}

mkdir -p "$EVIDENCE" "$(dirname "$LOG")"
# The log is the evidence: everything the run says goes to it, and the last line
# is the exit status `check-e2e-logs.py` reads.
exec > >(tee "$LOG") 2>&1

command -v jq >/dev/null || { echo "missing jq (every assertion parses a ctl reply)" >&2; exit 1; }
[ -n "$GAME" ] || {
    echo "GAME is required: the SDK package is built into a game by the launcher," >&2
    echo "  horizon-launcher native-build ports/comforts --instance <i> --trust-native-code" >&2
    exit 1
}
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; exit 1; }
[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL (set CTL= to the launcher's)" >&2; exit 1; }

SCRATCH=$(mktemp -d /tmp/opencode/comforts-home.XXXXXX)
export HORIZON_HOME=$SCRATCH/game
export HORIZON_LAUNCHER_HOME=$SCRATCH/launcher
export XDG_DATA_HOME=$SCRATCH/data
export XDG_CONFIG_HOME=$SCRATCH/config
export HORIZON_NO_AUDIO=1
mkdir -p "$(dirname "$SOCK")" "$XDG_CONFIG_HOME"
rm -f "$SOCK"
# The game's folder is the working directory (its `config/`, `saves/` and
# `.horizon-cache/` live beside it), so the run never touches player data.
cd "$SCRATCH"
# The game's cwd is its game home ($HORIZON_HOME, set above from the prepared
# resources beside the launcher-built binary), so its config/ is
# $SCRATCH/game/config — writing one level up is invisible to it.
CONFIG=$SCRATCH/game/config/comforts-server.toml
mkdir -p "$SCRATCH/game/config"

ctl() { "$CTL" --socket "$SOCK" "$@"; }
fail() { echo "FAIL: $*" >&2; ctl logs --lines 40 >&2 || true; exit 1; }
on_error() { echo "FAIL: line $1: '$2' exited $?" >&2; ctl logs --lines 40 >&2 || true; }
trap 'on_error "$LINENO" "$BASH_COMMAND"' ERR

cleanup() {
    local status=$?
    ctl quit >/dev/null 2>&1 || true
    sleep 1
    if [ "$KEEP" = 1 ]; then
        echo "kept scratch: $SCRATCH" >&2
    else
        rm -rf "$SCRATCH" 2>/dev/null || true
    fi
    echo "EXIT:$status"
}
trap cleanup EXIT

write_config() { # write_config [extra line ...]
    # Mirrored to both candidate game cwds ($SCRATCH and $SCRATCH/game = the
    # $HORIZON_HOME game home): ctl's launch cwd depends on whether prepared
    # resources sit beside the game binary, and config/ follows the cwd.
    local body
    body=$( {
        echo '# Comforts server rules for the e2e.'
        printf 'sleepingBagUse = "NIGHT"\n'
        printf 'daySleepingPercentage = -1\n'
        printf 'dayWakeTimeOffset = 0\n'
        printf 'nightWakeTimeOffset = 0\n'
        printf 'restrictSleeping = false\n'
        printf 'sleepingBagsStopPhantoms = true\n'
        printf 'sleepingBagBreakChance = 0\n'
        for line in "$@"; do printf '%s\n' "$line"; done
    } )
    mkdir -p "$(dirname "$CONFIG")" "$SCRATCH/config"
    printf '%s\n' "$body" > "$CONFIG"
    printf '%s\n' "$body" > "$SCRATCH/config/comforts-server.toml"
    # Self-discovery: the game's cwd (hence config/) depends on ctl's launch
    # install resolution, so also mirror into every plausible config dir found
    # from the launched world (level.dat) and beside the game binary. Extra
    # copies are inert; the tracked one picks the change up on its poll.
    local ld w d
    for ld in $(find "$SCRATCH" -name level.dat 2>/dev/null | head -3); do
        w=$(dirname "$ld")
        for d in "$w/serverconfig" "$(dirname "$w")/config" "$(dirname "$(dirname "$w")")/config"; do
            mkdir -p "$d" 2>/dev/null || true
            printf '%s\n' "$body" > "$d/comforts-server.toml" 2>/dev/null || true
        done
        echo "  config mirror: world at $w" >&2
    done
    if [ -n "${GAME:-}" ]; then
        d="$(dirname "$GAME")/config"
        mkdir -p "$d" 2>/dev/null || true
        printf '%s\n' "$body" > "$d/comforts-server.toml" 2>/dev/null || true
    fi
}
write_config

launch() { # launch <world> [game]
    local world=$1 game=${2:-$GAME}
    rm -f "$SOCK"
    local args=(--game "$game" --world "$world" --seed 20261106 --offscreen --wait)
    [ -d "$RES/assets" ] && args+=(--resources "$RES")
    echo "  launch: $game (world $world)" >&2
    "$CTL" --socket "$SOCK" launch "${args[@]}" >/dev/null
    ctl wait-ready 120
    ctl wait 40
    [ "$(ctl state | jq -r '.screen')" = "playing" ] || fail "the game is not playing after launch"
}

state() { ctl state; }
sleeping_pos() { state | jq -c '.sleeping'; }
time_of_day() { state | jq -r '.time.time_of_day'; }
day_time() { state | jq -r '.time.day_time'; }
position() { state | jq -c '.player.position'; }
chat_text() { ctl messages 60 | jq -r '.chat | join("\n")'; }
player_nbt() { ctl command "data get entity @s" 2>&1; }
# The player's score on the `slp` objective, which follows the pin's own
# `minecraft:sleep_in_bed` statistic (the counter `try_sleep` awards through
# `AbstractBedBlock.getSleptInBedStatType`, and upstream awards as
# `Stats.SLEEP_IN_BED`). A holder with no score yet reads as 0.
slp_get() {
    local out
    out=$(ctl command "scoreboard players get @s slp" 2>&1 || true)
    printf '%s' "$out" | sed -n 's/.* has \(-\?[0-9]\+\).*/\1/p' | head -1 | grep . || echo 0
}
# after - before, echoed with both reads; prints the delta.
slp_delta() { # slp_delta <before> <label>
    local before=$1 label=$2 after delta
    after=$(slp_get)
    delta=$((after - before))
    echo "  $label: sleep_in_bed $before -> $after (delta $delta)" >&2
    printf '%s' "$delta"
}
wait_ticks() { ctl wait "$1" >/dev/null; }
# The player's score on `tsr`, the objective that mirrors the pin's own
# `minecraft:time_since_rest` counter (the one the port corrects at deep sleep
# and on leaving the bed). A holder with no score yet reads as 0.
tsr_get() {
    local out
    out=$(ctl command "scoreboard players get @s tsr" 2>&1 || true)
    printf '%s' "$out" | sed -n 's/.* has \(-\?[0-9]\+\).*/\1/p' | head -1 | grep . || echo 0
}
# Wait until the time-since-rest counter is above <floor>, so "the restore put
# it back" cannot pass on a tiny value; echoes the read value (the last one on
# timeout, exit 1).
wait_tsr_over() { # wait_tsr_over <floor>
    local floor=$1 v i
    for i in 1 2 3 4 5 6 7 8 9 10; do
        v=$(tsr_get)
        if [ "$v" -gt "$floor" ]; then printf '%s' "$v"; return 0; fi
        wait_ticks 40
    done
    printf '%s' "$v"
    return 1
}
# `ctl tp` silently does nothing when a coordinate argument starts with `-`
# (the CLI reads it as a flag; recorded in notes as the negative-arg trap).
# Verify the move and fall back to the console command path, which is proven
# (craft_setup uses `tp @s`).
tp_to() { # tp_to <x> <y> <z>
    local x=$1 y=$2 z=$3 p
    ctl tp "$x" "$y" "$z" >/dev/null 2>&1 || true
    wait_ticks 2
    p=$(ctl state | jq -r '.player.position | "\(.[0]) \(.[2])"')
    if ! awk -v p="$p" -v x="$x" -v z="$z" \
        'BEGIN { split(p, a, " "); exit !((a[1] - x) ^ 2 + (a[2] - z) ^ 2 < 1) }'; then
        ctl command "tp @s $x $y $z" >/dev/null
        wait_ticks 2
    fi
    wait_ticks 3
}
block_of() { ctl block "$1" "$2" "$3" | jq -r '.block // ""'; }
block_state() { ctl block "$1" "$2" "$3" | jq -r '.state // ""'; }
# The rope's shipped blockstate variant for its live state: "<model> y=<y|none>".
# A variant selector is data, so a stale mapping (supporting=true still drawn with
# the plain model) fails here even when the state itself is right.
rope_variant() { # rope_variant <x> <y> <z>
    local st f s w
    st=$(block_state "$1" "$2" "$3")
    f=$(printf '%s' "$st" | sed -n 's/.*facing=\([a-z]*\).*/\1/p')
    s=$(printf '%s' "$st" | sed -n 's/.*supporting=\([a-z]*\).*/\1/p')
    w=$(printf '%s' "$st" | sed -n 's/.*waterlogged=\([a-z]*\).*/\1/p')
    [ -n "$f" ] && [ -n "$s" ] && [ -n "$w" ] || { echo "unreadable rope state '$st'"; return 0; }
    jq -r --arg k "facing=$f,supporting=$s,waterlogged=$w" \
        '.variants[$k] // "NO-VARIANT" | if type == "string" then . else "\(.model) y=\(.y // "none")" end' \
        "$PORT/assets/comforts/blockstates/rope_and_nail.json"
}
check_rope_model() { # check_rope_model <x> <y> <z> <supporting|plain> <expected y>
    local got want
    got=$(rope_variant "$1" "$2" "$3")
    if [ "$4" = supporting ]; then want=comforts:block/rope_and_nail_s
    else want=comforts:block/rope_and_nail; fi
    echo "  rope at $1: variant '$got' (state $4, expected $want y=$5)" >&2
    if [ "$SELFTEST" = supporting-model ]; then
        # The inversion asserts the WRONG model: a correct world must fail it.
        [ "$got" != "$want y=$5" ] \
            || fail "H12: SELFTEST expected the rope at $1 NOT to select $want, it did (selftest: must fail)"
    else
        [ "$got" = "$want y=$5" ] \
            || fail "H12: the rope at $1 selects '$got', not $want y=$5 (state $4)"
    fi
}
# H13: a fresh rope (supporting=false) draws the jar's plain `rope_and_nail`
# model at the jar blockstate's own y. Both the full `ctl block` state string
# and the shipped variant are asserted; SELFTEST=plain-model inverts them.
check_plain_model() { # check_plain_model <x> <y> <z> <facing> <expected y>
    local state got want
    state=$(block_state "$1" "$2" "$3")
    got=$(rope_variant "$1" "$2" "$3")
    want="comforts:block/rope_and_nail y=$5"
    echo "  fresh rope at $1: state '$state', variant '$got' (expected comforts:rope_and_nail[facing=$4,supporting=false,waterlogged=false], $want)" >&2
    if [ "$SELFTEST" = plain-model ]; then
        [ "$state" != "comforts:rope_and_nail[facing=$4,supporting=false,waterlogged=false]" ] \
            || fail "H13: SELFTEST expected the fresh rope at $1 NOT to read the plain state, it did (selftest: must fail)"
        [ "$got" != "$want" ] \
            || fail "H13: SELFTEST expected the fresh rope at $1 NOT to select $want, it did (selftest: must fail)"
    else
        [ "$state" = "comforts:rope_and_nail[facing=$4,supporting=false,waterlogged=false]" ] \
            || fail "H13: the fresh rope at $1 reads '$state', not comforts:rope_and_nail[facing=$4,supporting=false,waterlogged=false]"
        [ "$got" = "$want" ] \
            || fail "H13: the fresh rope at $1 selects '$got', not $want"
    fi
}
# How many sleeping bags lie on the floor (dropped items), summed over stacks.
bag_drops() {
    ctl entities 12 item \
        | jq '[.entities[] | select(.item.item == "comforts:sleeping_bed") | .item.count] | add // 0'
}

arena() {
    ctl command "gamemode survival"
    ctl command "difficulty peaceful"
    ctl command "weather clear"
    ctl command "kill @e[type=!player]"
    # A world-spawn respawn otherwise lands on a random column within the
    # `respawn_radius` (vanilla's PlayerSpawnFinder); 0 makes "respawned at the
    # world spawn" an exact, fail-capable assertion.
    ctl command "gamerule respawn_radius 0"
    # Build the arena around wherever the player spawned, so the run never
    # depends on the seed's terrain height: a stone floor one block below the
    # feet and six blocks of air above, then the world spawn on it.
    local pos
    pos=$(position)
    AX=$(printf '%s' "$pos" | jq -r '.[0] | floor')
    AY=$(printf '%s' "$pos" | jq -r '.[1] | floor')
    AZ=$(printf '%s' "$pos" | jq -r '.[2] | floor')
    WSX=$((AX))
    WSZ=$((AZ))
    ctl fill $((AX - 8)) $((AY - 1)) $((AZ - 6)) $((AX + 8)) $((AY - 1)) $((AZ + 10)) minecraft:stone
    ctl fill $((AX - 8)) $((AY)) $((AZ - 6)) $((AX + 8)) $((AY + 6)) $((AZ + 10)) minecraft:air
    ctl command "kill @e[type=!player]"
    ctl command "setworldspawn $AX $AY $AZ"
    ctl tp "$AX" "$AY" "$AZ"
    wait_ticks 20
    [ "$(ctl state | jq -r '.screen')" = "playing" ] || fail "the screen is not playing"
    [ "$(block_of "$AX" $((AY - 1)) "$AZ")" = "minecraft:stone" ] \
        || fail "the arena floor is not stone"
    [ "$(block_of "$AX" "$AY" "$AZ")" = "minecraft:air" ] \
        || fail "the arena air above the floor is not air"
    echo "  arena at $AX $AY $AZ (world spawn $WSX $WSZ)" >&2
}

bag_positions() {
    ctl find-block comforts:sleeping_bed 12 \
        | jq -r '.nearest[].pos | "\(.[0]) \(.[1]) \(.[2])"'
}
part_of() { # part_of <x> <y> <z> -> head|foot|""
    block_state "$1" "$2" "$3" | grep -o 'part=[a-z]*' | head -1 | cut -d= -f2
}
bag_half() { # bag_half <head|foot>: the half of that part nearest the player
    # (find-block's list order is a scan order, not distance: with several bags
    # down, the first head found was the wrong bag at phase D.)
    local want=$1 x y z px py pz best="" bestd=999999999
    local ppos
    ppos=$(position)
    px=$(printf '%s' "$ppos" | jq -r '.[0] | floor')
    py=$(printf '%s' "$ppos" | jq -r '.[1] | floor')
    pz=$(printf '%s' "$ppos" | jq -r '.[2] | floor')
    while read -r x y z; do
        [ -n "$x" ] || continue
        [ "$(part_of "$x" "$y" "$z")" = "$want" ] || continue
        local d=$(( (x - px) * (x - px) + (y - py) * (y - py) + (z - pz) * (z - pz) ))
        if [ "$d" -lt "$bestd" ]; then bestd=$d; best="$x $y $z"; fi
    done < <(bag_positions)
    [ -n "$best" ] || return 1
    echo "$best"
}
head_of_bag() { bag_half head; }
foot_of_bag() { bag_half foot; }

place_bed() { # place_bed <item> <x> <z>
    local item=$1 x=$2 z=$3 out
    tp_to "$x" "$AY" $((z - 2))
    ctl give "$item" 1 >/dev/null 2>&1 || true
    wait_ticks 10
    ctl inventory | jq -e --arg i "$item" '.counts[$i] // 0 | . >= 1' >/dev/null \
        || { ctl give "$item" 1 >/dev/null 2>&1 || true; wait_ticks 10; }
    ctl look-at-block "$x" $((AY - 1)) "$z" up >/dev/null 2>&1 || ctl look 0 20 >/dev/null
    out=$(ctl place "$x" "$AY" "$z" --item "$item" 2>&1) \
        || fail "place_bed: ctl place $item at $x $AY $z failed: $out (state: $(ctl state | jq -c '{screen, player: .player.position}'))"
    echo "  place $item at $x $AY $z: $out" >&2
    wait_ticks 10
}

head_near() { # head_near <foot x> <y> <foot z>: the head half beside a placed foot
    # A bed's head extends along the placement facing, which follows the
    # player's yaw - not always south (run 50197122712 placed the D3 bed
    # facing west and a hardcoded +z head read minecraft:air). Read the
    # actual state of the four neighbours instead of assuming the direction.
    local x=$1 y=$2 z=$3 d
    for d in -1 1; do
        [ "$(part_of $((x + d)) "$y" "$z")" = "head" ] && { echo "$((x + d)) $y $z"; return 0; }
        [ "$(part_of "$x" "$y" $((z + d)))" = "head" ] && { echo "$x $y $((z + d))"; return 0; }
    done
    return 1
}

sleep_in_bag() { # sleep_in_bag <label>: sleeps in the nearest bag
    local label=$1 head hx hz sleeping
    head=$(head_of_bag) || fail "$label: no sleeping bag head found"
    hx=$(echo "$head" | cut -d' ' -f1)
    hz=$(echo "$head" | cut -d' ' -f3)
    ctl tp "$hx" "$AY" $((hz - 2)) >/dev/null
    wait_ticks 6
    ctl interact $head >/dev/null
    wait_ticks 6
    sleeping=$(sleeping_pos)
    [ "$sleeping" != "null" ] || fail "$label: did not fall asleep (sleeping=$sleeping)"
    echo "  $label: asleep at $sleeping (head $head)" >&2
}

# Let a sleep run to its own end. A bed's wake-up is the engine's (enough
# sleepers, 100 ticks deep), so the scenario never has to fake one; a single
# player's Shift cannot wake it (the server's sleep tick only wakes a dead
# sleeper or one whose bed is gone).
finish_sleep() { # finish_sleep <label>
    local label=$1 i
    for i in $(seq 1 24); do
        wait_ticks 10
        [ "$(sleeping_pos)" = "null" ] && break
    done
    [ "$(sleeping_pos)" = "null" ] || fail "$label: still asleep after 240 ticks"
    echo "  $label: woke, day_time $(day_time), time_of_day $(time_of_day)" >&2
}

wait_for_morning() { # wait_for_morning <label> <before day_time>
    local label=$1 before=$2 i
    for i in $(seq 1 24); do
        wait_ticks 10
        [ "$(sleeping_pos)" = "null" ] && break
    done
    [ "$(sleeping_pos)" = "null" ] || fail "$label: still asleep after 240 ticks"
    local after tod
    after=$(day_time)
    tod=$(time_of_day)
    echo "  $label: woke, day_time $before -> $after, time_of_day $tod" >&2
    awk -v a="$after" -v b="$before" 'BEGIN { exit !(a > b && a < b + 12000) }' \
        || fail "$label: the night was not skipped (day_time $before -> $after)"
    awk -v t="$tod" 'BEGIN { exit !(t >= 0 && t < 400) }' \
        || fail "$label: woke at time_of_day $tod, not the morning"
}

distance() { # distance <x1> <z1> <x2> <z2>
    awk -v ax="$1" -v az="$2" -v bx="$3" -v bz="$4" \
        'BEGIN { dx = ax - bx; dz = az - bz; printf "%.2f", sqrt(dx * dx + dz * dz) }'
}

die_and_respawn() {
    ctl command "kill @s" >/dev/null
    wait_ticks 20
    ctl respawn >/dev/null
    wait_ticks 20
    position
}

# CONTROL_GAME=: the same build without the mod must not know either id, so the default
# leg's bag cannot come from a vanilla world.
control_leg() {
    echo "== control: a game without the mod does not know the bag =="
    [ -n "$CONTROL_GAME" ] || { echo "  CONTROL_GAME unset: control skipped (SELFTEST=1 is the fail-capable proof)" >&2; return 0; }
    [ -x "$CONTROL_GAME" ] || { echo "missing CONTROL_GAME: $CONTROL_GAME" >&2; exit 1; }
    launch ComfortsControl "$CONTROL_GAME"
    ctl command "kill @e[type=!player]" >/dev/null || true
    local give set name
    give=$(ctl command "item replace entity @s hotbar.0 with comforts:sleeping_bed 1" 2>&1 || true)
    case "$give" in
        *"Unknown item 'comforts:sleeping_bed'"*) ;;
        *) fail "the control game knows the bag item: $give" ;;
    esac
    set=$(ctl command "setblock 2 64 0 comforts:sleeping_bed" 2>&1 || true)
    case "$set" in
        *"Unknown block type 'comforts:sleeping_bed'"*) ;;
        *) fail "the control game knows the bag block: $set" ;;
    esac
    name=$(block_of 2 64 0)
    [ "$name" != "comforts:sleeping_bed" ] || fail "the control game holds the bag block"
    echo "  without the mod: 'Unknown item' and 'Unknown block type', the block at 2 64 0 is $name" >&2
    ctl quit >/dev/null 2>&1 || true
    sleep 1
}

echo "== launch (Overworld arena, launcher-built game) =="
control_leg
launch ComfortsE2E
arena

echo "== content: the bag is a block and an item =="
ctl give comforts:sleeping_bed 6 >/dev/null || fail "cannot give comforts:sleeping_bed"
ctl give minecraft:white_bed 2 >/dev/null || fail "cannot give the control bed"
ctl give minecraft:stone_pickaxe 1 >/dev/null || fail "cannot give the pickaxe"
wait_ticks 5
inv=$(ctl inventory)
bags=$(printf '%s' "$inv" | jq -r '.counts["comforts:sleeping_bed"] // 0')
[ "$bags" -ge 6 ] || fail "comforts:sleeping_bed is missing from the inventory"
echo "  inventory: comforts:sleeping_bed=$bags" >&2

echo "== SLP: the sleep statistic objective (minecraft:sleep_in_bed) =="
# The pin awards the bed's own statistic when the player lies down
# (`try_sleep`: `award_custom_stat(slept_in_bed_stat(bed), 1)`, the id
# `minecraft:sleep_in_bed` for every bed but a straw one); upstream awards
# `Stats.SLEEP_IN_BED` itself. A scoreboard objective on the statistic's
# criterion is the in-game read-back of that counter.
slp_add=$(ctl command "scoreboard objectives add slp minecraft.custom:minecraft.sleep_in_bed" 2>&1) \
    || fail "the sleep-stat objective was refused (the pin must know minecraft.custom:minecraft.sleep_in_bed): $slp_add"
echo "  objective slp: $slp_add" >&2
# D10's read-back: the phantom timer's own counter. The pin resets it when a
# sleep starts and counts it only out of bed, and the port corrects it at deep
# sleep / on leaving the bed when the config says not to stop phantoms.
tsr_add=$(ctl command "scoreboard objectives add tsr minecraft.custom:minecraft.time_since_rest" 2>&1) \
    || fail "the time-since-rest objective was refused (the pin must know minecraft.custom:minecraft.time_since_rest): $tsr_add"
echo "  objective tsr: $tsr_add" >&2

echo "== A/B: night sleep in the bag skips the night and sets no spawn =="
place_bed comforts:sleeping_bed "$AX" $((AZ + 7))
head=$(head_of_bag) || fail "the placed bag has no head half"
foot=$(foot_of_bag) || fail "the placed bag has no foot half"
[ "$(block_of $head)" = "comforts:sleeping_bed" ] || fail "the head is not a comforts bed"
echo "  placed: foot $foot, head $head" >&2
ctl command "time set 18000"
wait_ticks 5
before=$(day_time)
slp_before=$(slp_get)
sleep_in_bag "bag"
wait_for_morning "bag" "$before"
bag_head=$head
bag_foot=$foot
# D9: one night in the bag is exactly one `minecraft:sleep_in_bed`.
slp_d=$(slp_delta "$slp_before" "bag night")
if [ "$SELFTEST" = slp-stat ]; then
    [ "$slp_d" -eq 0 ] \
        || fail "D9: SELFTEST expected the bag night not to move the sleep statistic, it moved by $slp_d (selftest: must fail)"
else
    [ "$slp_d" -eq 1 ] \
        || fail "D9: a bag night moved the sleep statistic by $slp_d, expected exactly 1"
fi
SHOT_DIR=${SHOT_DIR:-$EVIDENCE/shots}
mkdir -p "$SHOT_DIR"
ctl command "scoreboard objectives setdisplay sidebar slp" >/dev/null 2>&1 || true
wait_ticks 2
if ! ctl screenshot "$SHOT_DIR/sleep_stat.png" >/dev/null 2>&1; then
    echo "  screenshot failed (no frame); continuing on parsed assertions only" >&2
else
    echo "  screenshot: $SHOT_DIR/sleep_stat.png" >&2
fi
ctl command "scoreboard objectives setdisplay sidebar" >/dev/null 2>&1 || true

log=$(chat_text)
case "$log" in
    *"Respawn point set"*) fail "the sleeping bag set a respawn point: $log" ;;
esac
echo "  no 'Respawn point set' line in the chat log" >&2

nbt=$(player_nbt)
echo "  player NBT respawn read: $(printf '%s' "$nbt" | head -c 240)" >&2
case "$nbt" in
    *respawn*) fail "the sleeping bag wrote a respawn point: $nbt" ;;
esac
if [ "$SELFTEST" = "1" ]; then
    fail "SELFTEST: expected the bag's NBT to carry a respawn point; it does not, so assertion B can fail (selftest, must fail). This exit 1 is the proof."
fi

respawn_pos=$(die_and_respawn)
rx=$(printf '%s' "$respawn_pos" | jq -r '.[0]')
rz=$(printf '%s' "$respawn_pos" | jq -r '.[2]')
hx=$(echo "$head" | cut -d' ' -f1)
hz=$(echo "$head" | cut -d' ' -f3)
to_spawn=$(distance "$rx" "$rz" "$WSX" "$WSZ")
to_bag=$(distance "$rx" "$rz" "$hx" "$hz")
echo "  respawned at $respawn_pos: $to_spawn from the world spawn, $to_bag from the bag" >&2
awk -v d="$to_spawn" 'BEGIN { exit !(d <= 2.0) }' \
    || fail "respawn was not at the world spawn ($respawn_pos)"
awk -v d="$to_bag" 'BEGIN { exit !(d > 3.0) }' \
    || fail "respawn used the sleeping bag as the spawn point ($respawn_pos)"

[ "$(block_of $bag_head)" = "comforts:sleeping_bed" ] \
    || fail "the bag disappeared after a night at break chance 0"
echo "  the bag survived the night (break chance 0)" >&2

echo "== C: the vanilla bed control does set the spawn =="
place_bed minecraft:white_bed $((AX + 4)) $((AZ + 4))
bed_head=$(ctl find-block minecraft:white_bed 12 \
    | jq -r --argjson y "$AY" '.nearest[] | select(.pos[1] == $y) | .pos | "\(.[0]) \(.[1]) \(.[2])"' | head -1)
[ -n "$bed_head" ] || fail "the vanilla bed did not place"
ctl command "time set 18000"
wait_ticks 5
before=$(day_time)
bhx=$(echo "$bed_head" | cut -d' ' -f1)
bhz=$(echo "$bed_head" | cut -d' ' -f3)
ctl tp "$bhx" "$AY" $((bhz - 2)) >/dev/null
wait_ticks 6
slp_before=$(slp_get)
ctl interact $bed_head >/dev/null
wait_ticks 6
[ "$(sleeping_pos)" != "null" ] || fail "the vanilla bed control did not put the player to sleep"
wait_for_morning "vanilla bed" "$before"
# D9 differential: the vanilla bed moves the same counter by exactly one, so
# the bag's one is the game's shared statistic (an extra port award would be 2).
slp_d=$(slp_delta "$slp_before" "vanilla bed night")
[ "$slp_d" -eq 1 ] \
    || fail "D9: the vanilla bed night moved the sleep statistic by $slp_d, expected exactly 1 (the differential)"
log=$(chat_text)
case "$log" in
    *"Respawn point set"*) echo "  'Respawn point set' seen (vanilla bed)" >&2 ;;
    *) fail "the vanilla bed did not report a respawn point: $log" ;;
esac
nbt=$(player_nbt)
case "$nbt" in
    *respawn*) echo "  the player NBT carries a respawn point (vanilla bed)" >&2 ;;
    *) fail "the vanilla bed wrote no respawn point: $nbt" ;;
esac
respawn_pos=$(die_and_respawn)
rx=$(printf '%s' "$respawn_pos" | jq -r '.[0]')
rz=$(printf '%s' "$respawn_pos" | jq -r '.[2]')
to_bed=$(distance "$rx" "$rz" "$bhx" "$bhz")
to_spawn=$(distance "$rx" "$rz" "$WSX" "$WSZ")
echo "  respawned at $respawn_pos: $to_bed from the bed, $to_spawn from the world spawn" >&2
awk -v d="$to_bed" 'BEGIN { exit !(d <= 3.0) }' \
    || fail "the vanilla bed did not become the respawn point ($respawn_pos)"
awk -v d="$to_spawn" 'BEGIN { exit !(d > 2.0) }' \
    || fail "the vanilla bed control respawned at the world spawn ($respawn_pos)"

echo "== D: daytime sleep is refused (NIGHT), and the config is live =="
place_bed comforts:sleeping_bed $((AX - 4)) $((AZ + 4))
day_head=$(head_of_bag) || fail "the daytime bag has no head half"
ctl command "time set 6000"
wait_ticks 5
ctl tp $((AX - 4)) "$AY" $((AZ + 2)) >/dev/null
wait_ticks 5
slp_before=$(slp_get)
ctl interact $day_head >/dev/null
wait_ticks 6
[ "$(sleeping_pos)" = "null" ] || fail "the bag let the player sleep at noon"
slp_d=$(slp_delta "$slp_before" "refused noon click")
[ "$slp_d" -eq 0 ] \
    || fail "D9: a refused noon click moved the sleep statistic by $slp_d, expected 0"
echo "  noon with sleepingBagUse=NIGHT: refused (actionbar '$(ctl messages 5 | jq -r '.actionbar // ""')')" >&2

echo "  -- sleepingBagUse = DAY (config reload) --" >&2
write_config 'sleepingBagUse = "DAY"'
echo "  config file now: $(grep sleepingBagUse "$CONFIG" | tail -1) (path $CONFIG)" >&2
wait_ticks 200
# A fresh bag placed after the rewrite: the noon-refused bag may carry a stuck
# occupied state from the refused attempt, so the DAY proof clicks a clean one.
place_bed comforts:sleeping_bed $((AX - 6)) $((AZ + 7))
# Several bags are down by now and a nearest/first scan picks the wrong one,
# so derive the head from the just-placed foot (its direction is the
# placement facing, which head_near reads back instead of assuming).
day_head=$(head_near $((AX - 6)) "$AY" $((AZ + 7))) \
    || fail "the fresh DAY bag has no head beside its foot at $((AX - 6)) $AY $((AZ + 7))"
[ "$(block_of $day_head)" = "comforts:sleeping_bed" ] && [ "$(part_of $day_head)" = "head" ] \
    || fail "the fresh DAY bag head is not at $day_head (state '$(block_state $day_head)')"
echo "  fresh DAY bag head $day_head state '$(block_state $day_head)'" >&2
ctl command "time set 6000"
wait_ticks 5
day_hx=$(echo "$day_head" | cut -d' ' -f1)
day_hz=$(echo "$day_head" | cut -d' ' -f3)
for attempt in 1 2 3; do
    ctl tp "$day_hx" "$AY" $((day_hz - 2)) >/dev/null
    wait_ticks 10
    out=$(ctl interact $day_head 2>&1 || true)
    echo "  DAY attempt $attempt interact: $out" >&2
    for poll in 1 2 3 4 5 6 7 8 9 10; do
        wait_ticks 2
        echo "    +$((poll * 2))t sleeping=$(sleeping_pos) keys=$(state | jq -c '.keys // .input.keys // null') screen=$(state | jq -r '.screen') health=$(state | jq -r '.player.health // .health // null')" >&2
    done
    echo "  DAY attempt $attempt done: sleeping=$(sleeping_pos) actionbar='$(ctl messages 5 | jq -r '.actionbar // ""')' head-state='$(block_state $day_head)'" >&2
    ev=$(ctl events --limit 30 2>&1 || true); echo "${ev:0:1200}" >&2
    [ "$(sleeping_pos)" != "null" ] && break
    wait_ticks 40
done
if [ "$(sleeping_pos)" = "null" ]; then
    echo "  live reload did not apply within 200+ ticks; relaunching with the DAY file in place (load-time proof)" >&2
    ctl quit >/dev/null 2>&1 || true
    sleep 2
    launch ComfortsE2E
    place_bed comforts:sleeping_bed $((AX + 6)) $((AZ + 7))
    day_head=$(head_near $((AX + 6)) "$AY" $((AZ + 7))) \
        || fail "after relaunch, the DAY bag has no head beside $((AX + 6)) $AY $((AZ + 7))"
    day_hx=$(echo "$day_head" | cut -d' ' -f1); day_hz=$(echo "$day_head" | cut -d' ' -f3)
    [ "$(block_of $day_head)" = "comforts:sleeping_bed" ] && [ "$(part_of $day_head)" = "head" ] \
        || fail "after relaunch, the DAY bag head is not at $day_head (state '$(block_state $day_head)')"
    ctl command "time set 6000"
    wait_ticks 5
    ctl tp "$day_hx" "$AY" $((day_hz - 3)) >/dev/null
    wait_ticks 6
    ctl interact $day_head >/dev/null
    wait_ticks 10
    echo "  after relaunch: sleeping=$(sleeping_pos) actionbar='$(ctl messages 5 | jq -r '.actionbar // ""')'" >&2
fi
[ "$(sleeping_pos)" != "null" ] || fail "sleepingBagUse=DAY did not allow a daytime sleep (live reload nor load-time; config file: $(grep sleepingBagUse "$CONFIG" | tail -1), head state $(block_state $day_head))"
echo "  noon with sleepingBagUse=DAY: asleep" >&2
finish_sleep "day sleep"
# Upstream's `getWakeTime` for a day sleeper: the coming dusk (11 999), not the
# next morning. The night offset is 0 here, so the clock lands exactly there.
tod=$(time_of_day)
awk -v t="$tod" 'BEGIN { exit !(t >= 11990 && t <= 12040) }' \
    || fail "a day sleep woke at time_of_day $tod, not the dusk (11999)"
echo "  the day sleep skipped to the dusk (time_of_day $tod)" >&2

ctl command "time set 18000"
wait_ticks 5
ctl interact $day_head >/dev/null
wait_ticks 6
[ "$(sleeping_pos)" = "null" ] || fail "sleepingBagUse=DAY let the player sleep at night"
echo "  night with sleepingBagUse=DAY: refused (the config drives the window)" >&2

echo "== D2: restrictSleeping refuses the next sleep, and only while set =="
write_config
wait_ticks 120
ctl tp "$day_hx" "$AY" $((day_hz - 3)) >/dev/null
ctl command "time set 18000"
wait_ticks 5
before=$(day_time)
sleep_in_bag "restrict control"
wait_for_morning "restrict control" "$before"
echo "  after a full night the player is tired: a second sleep should be refused" >&2
ctl command "time set 18000"
wait_ticks 5
write_config 'restrictSleeping = true'
wait_ticks 200
ctl interact $day_head >/dev/null
wait_ticks 6
[ "$(sleeping_pos)" = "null" ] || fail "restrictSleeping=true allowed a sleep while tired"
echo "  restrictSleeping=true: refused (actionbar '$(ctl messages 5 | jq -r '.actionbar // ""')')" >&2
write_config
wait_ticks 200
ctl interact $day_head >/dev/null
wait_ticks 6
[ "$(sleeping_pos)" != "null" ] || fail "restrictSleeping=false still refused the tired sleep"
echo "  restrictSleeping=false: the same click slept" >&2
finish_sleep "restricted-off sleep"

echo "== D3: sleepingBagUse NONE refuses the night click NIGHT grants; DAY_OR_NIGHT sleeps at noon and at night =="
# One click on a bag head from two cells away; every reply is echoed for the log.
click_bag_head() { # click_bag_head <head> <label>
    local head=$1 label=$2 hx hz
    hx=$(echo "$head" | cut -d' ' -f1)
    hz=$(echo "$head" | cut -d' ' -f3)
    ctl tp "$hx" "$AY" $((hz - 2)) >/dev/null
    wait_ticks 10
    ctl interact "$head" >/dev/null
    wait_ticks 6
    echo "  $label: sleeping=$(sleeping_pos) actionbar='$(ctl messages 5 | jq -r '.actionbar // ""')'" >&2
}

place_bed comforts:sleeping_bed $((AX - 2)) $((AZ + 4))
d3_head=$(head_near $((AX - 2)) "$AY" $((AZ + 4))) \
    || fail "the D3 bag has no head beside its foot at $((AX - 2)) $AY $((AZ + 4))"
[ "$(block_of $d3_head)" = "comforts:sleeping_bed" ] && [ "$(part_of $d3_head)" = "head" ] \
    || fail "the D3 bag head is not at $d3_head (state '$(block_state $d3_head)')"
# Baseline: the config file already carries NIGHT (D2 ended on it), and this exact
# bag sleeps at night under it, so the NONE refusal below is the window, not the spot.
ctl command "time set 18000"
wait_ticks 5
click_bag_head "$d3_head" "night with sleepingBagUse=NIGHT (baseline)"
[ "$(sleeping_pos)" != "null" ] || fail "the NIGHT baseline did not sleep at night (head $d3_head)"
finish_sleep "D3 NIGHT baseline"
# NONE: the same click at the same hour is refused.
write_config 'sleepingBagUse = "NONE"'
wait_ticks 200
ctl command "time set 18000"
wait_ticks 5
click_bag_head "$d3_head" "night with sleepingBagUse=NONE"
if [ "$SELFTEST" = sleep-window ]; then
    if [ "$(sleeping_pos)" = "null" ]; then
        fail "D3: SELFTEST expected the NONE bag to sleep at night, it refused (selftest: must fail)"
    fi
else
    [ "$(sleeping_pos)" = "null" ] || fail "D3: sleepingBagUse=NONE let the player sleep at night (sleeping=$(sleeping_pos))"
fi
# DAY_OR_NIGHT: a fresh bag (the refused attempt may leave its `occupied` set)
# sleeps both at noon and at night.
write_config 'sleepingBagUse = "DAY_OR_NIGHT"'
wait_ticks 200
place_bed comforts:sleeping_bed $((AX + 2)) $((AZ + 4))
d3_head2=$(head_near $((AX + 2)) "$AY" $((AZ + 4))) \
    || fail "the D3 DAY_OR_NIGHT bag has no head beside its foot at $((AX + 2)) $AY $((AZ + 4))"
[ "$(block_of $d3_head2)" = "comforts:sleeping_bed" ] && [ "$(part_of $d3_head2)" = "head" ] \
    || fail "the D3 DAY_OR_NIGHT bag head is not at $d3_head2 (state '$(block_state $d3_head2)')"
ctl command "time set 6000"
wait_ticks 5
click_bag_head "$d3_head2" "noon with sleepingBagUse=DAY_OR_NIGHT"
[ "$(sleeping_pos)" != "null" ] || fail "sleepingBagUse=DAY_OR_NIGHT did not clear vanilla's noon refusal (head $d3_head2)"
finish_sleep "D3 DAY_OR_NIGHT noon"
tod=$(time_of_day)
awk -v t="$tod" 'BEGIN { exit !(t >= 11990 && t <= 12040) }' \
    || fail "the DAY_OR_NIGHT noon sleep woke at time_of_day $tod, not the dusk (11999)"
echo "  the DAY_OR_NIGHT noon sleep skipped to the dusk (time_of_day $tod)" >&2
ctl command "time set 18000"
wait_ticks 5
click_bag_head "$d3_head2" "night with sleepingBagUse=DAY_OR_NIGHT"
[ "$(sleeping_pos)" != "null" ] || fail "sleepingBagUse=DAY_OR_NIGHT did not sleep at night (head $d3_head2)"
finish_sleep "D3 DAY_OR_NIGHT night"
# Differential: the same noon click under NIGHT is refused, so the noon sleep
# above is the DAY_OR_NIGHT value, not a spot that sleeps at any hour.
write_config
wait_ticks 200
ctl command "time set 6000"
wait_ticks 5
click_bag_head "$d3_head2" "noon with sleepingBagUse=NIGHT (differential)"
[ "$(sleeping_pos)" = "null" ] || fail "sleepingBagUse=NIGHT let the player sleep at noon (the DAY_OR_NIGHT noon proof would be vacuous)"

echo "== D4: the wake offsets move the wake readout and the day span =="
# The config table's other two numeric rows: dayWakeTimeOffset moves a normal
# (night) sleep's wake and the day span's start; nightWakeTimeOffset moves a day
# sleep's wake and the day span's end (upstream's key names are swapped relative
# to the sleep kind; the port follows the code). Both default to 0, so every
# earlier wake in this run is an offset-0 readout too - but each leg below repeats
# its own baseline so the differential is in the same phase.
place_bed comforts:sleeping_bed $((AX + 4)) $((AZ + 2))
d4_head=$(head_near $((AX + 4)) "$AY" $((AZ + 2))) \
    || fail "the D4 bag has no head beside its foot at $((AX + 4)) $AY $((AZ + 2))"
[ "$(block_of $d4_head)" = "comforts:sleeping_bed" ] && [ "$(part_of $d4_head)" = "head" ] \
    || fail "the D4 bag head is not at $d4_head (state '$(block_state $d4_head)')"

# --- dayWakeTimeOffset: a night sleep wakes 1000 ticks into the morning ---
write_config
wait_ticks 200
ctl command "time set 18000"
wait_ticks 5
click_bag_head "$d4_head" "night with dayWakeTimeOffset=0 (baseline)"
[ "$(sleeping_pos)" != "null" ] || fail "the D4 baseline did not sleep at night (head $d4_head)"
finish_sleep "D4 baseline"
tod=$(time_of_day)
echo "  dayWakeTimeOffset=0: woke at time_of_day $tod" >&2
awk -v t="$tod" 'BEGIN { exit !(t >= 0 && t < 400) }' \
    || fail "the D4 baseline woke at time_of_day $tod, not the plain morning"

write_config 'dayWakeTimeOffset = 1000'
wait_ticks 200
ctl command "time set 18000"
wait_ticks 5
click_bag_head "$d4_head" "night with dayWakeTimeOffset=1000"
[ "$(sleeping_pos)" != "null" ] || fail "the dayWakeTimeOffset=1000 bag did not sleep at night (head $d4_head)"
finish_sleep "D4 day offset"
tod=$(time_of_day)
echo "  dayWakeTimeOffset=1000: woke at time_of_day $tod" >&2
if [ "$SELFTEST" = wake-offset ]; then
    awk -v t="$tod" 'BEGIN { exit !(!(t >= 1000 && t <= 1060)) }' \
        || fail "D4: SELFTEST expected the day offset not to move the night wake, it did (time_of_day $tod) (selftest: must fail)"
else
    awk -v t="$tod" 'BEGIN { exit !(t >= 1000 && t <= 1060) }' \
        || fail "the dayWakeTimeOffset=1000 night sleep woke at time_of_day $tod, not ~1000"
fi

# --- dayWakeTimeOffset moves the day span's start (checkTime) ---
# Under the default span (100,11900) a DAY bag sleeps at time 500; with
# dayWakeTimeOffset=1000 the start is 1100, so the same click at 500 is refused.
write_config 'sleepingBagUse = "DAY"'
wait_ticks 200
ctl command "time set 500"
wait_ticks 5
click_bag_head "$d4_head" "time 500 with sleepingBagUse=DAY (default span)"
[ "$(sleeping_pos)" != "null" ] || fail "sleepingBagUse=DAY did not sleep at time 500 inside the default span (100,11900)"
finish_sleep "D4 span baseline"
tod=$(time_of_day)
echo "  default span: the 500 click slept and woke at time_of_day $tod" >&2
write_config 'sleepingBagUse = "DAY"' 'dayWakeTimeOffset = 1000'
wait_ticks 200
ctl command "time set 500"
wait_ticks 5
click_bag_head "$d4_head" "time 500 with dayWakeTimeOffset=1000 (span starts at 1100)"
[ "$(sleeping_pos)" = "null" ] || fail "dayWakeTimeOffset=1000 did not move the day span's start: the 500 click slept"
echo "  the moved span refuses the 500 click (start 100+1000)" >&2

# --- nightWakeTimeOffset: a day sleep wakes 1000 ticks later ---
place_bed comforts:sleeping_bed $((AX + 6)) $((AZ + 2))
d4_head2=$(head_near $((AX + 6)) "$AY" $((AZ + 2))) \
    || fail "the D4 night-offset bag has no head beside its foot at $((AX + 6)) $AY $((AZ + 2))"
[ "$(block_of $d4_head2)" = "comforts:sleeping_bed" ] && [ "$(part_of $d4_head2)" = "head" ] \
    || fail "the D4 night-offset bag head is not at $d4_head2 (state '$(block_state $d4_head2)')"
write_config 'sleepingBagUse = "DAY"'
wait_ticks 200
ctl command "time set 6000"
wait_ticks 5
click_bag_head "$d4_head2" "noon with nightWakeTimeOffset=0 (baseline)"
[ "$(sleeping_pos)" != "null" ] || fail "the nightWakeTimeOffset baseline did not sleep at noon (head $d4_head2)"
finish_sleep "D4 noon baseline"
tod=$(time_of_day)
echo "  nightWakeTimeOffset=0: noon sleep woke at time_of_day $tod" >&2
awk -v t="$tod" 'BEGIN { exit !(t >= 11990 && t <= 12040) }' \
    || fail "the nightWakeTimeOffset=0 noon sleep woke at time_of_day $tod, not the dusk (11999)"
write_config 'sleepingBagUse = "DAY"' 'nightWakeTimeOffset = 1000'
wait_ticks 200
ctl command "time set 6000"
wait_ticks 5
click_bag_head "$d4_head2" "noon with nightWakeTimeOffset=1000"
[ "$(sleeping_pos)" != "null" ] || fail "the nightWakeTimeOffset=1000 bag did not sleep at noon (head $d4_head2)"
finish_sleep "D4 night offset"
tod=$(time_of_day)
echo "  nightWakeTimeOffset=1000: noon sleep woke at time_of_day $tod" >&2
awk -v t="$tod" 'BEGIN { exit !(t >= 12990 && t <= 13040) }' \
    || fail "the nightWakeTimeOffset=1000 noon sleep woke at time_of_day $tod, not ~12999"
write_config
wait_ticks 200

echo "== D5: nightWakeTimeOffset moves the day span's end =="
# checkTime's end is 11900 + nightWakeTimeOffset: a DAY bag at time 12000 is
# outside the default span (refused) and inside the moved one (sleeps). D4
# proved the span's START with dayWakeTimeOffset; this is the other edge.
place_bed comforts:sleeping_bed $((AX - 2)) $((AZ - 3))
d5_head=$(head_near $((AX - 2)) "$AY" $((AZ - 3))) \
    || fail "the D5 bag has no head beside its foot at $((AX - 2)) $AY $((AZ - 3))"
[ "$(block_of $d5_head)" = "comforts:sleeping_bed" ] && [ "$(part_of $d5_head)" = "head" ] \
    || fail "the D5 bag head is not at $d5_head (state '$(block_state $d5_head)')"
write_config 'sleepingBagUse = "DAY"'
wait_ticks 200
ctl command "time set 12000"
wait_ticks 5
click_bag_head "$d5_head" "time 12000 with sleepingBagUse=DAY (default span end 11900)"
if [ "$SELFTEST" = wake-offset-end ]; then
    [ "$(sleeping_pos)" != "null" ] \
        || fail "D5: SELFTEST expected the 12000 click to sleep under the default span, it was refused (selftest: must fail)"
else
    [ "$(sleeping_pos)" = "null" ] \
        || fail "D5: the default span end (11900) let the player sleep at time 12000 (sleeping=$(sleeping_pos))"
fi
write_config 'sleepingBagUse = "DAY"' 'nightWakeTimeOffset = 1000'
wait_ticks 200
# A fresh bag: the refused attempt may leave `occupied` set.
place_bed comforts:sleeping_bed $((AX + 2)) $((AZ - 3))
d5_head2=$(head_near $((AX + 2)) "$AY" $((AZ - 3))) \
    || fail "the D5 offset bag has no head beside its foot at $((AX + 2)) $AY $((AZ - 3))"
[ "$(block_of $d5_head2)" = "comforts:sleeping_bed" ] && [ "$(part_of $d5_head2)" = "head" ] \
    || fail "the D5 offset bag head is not at $d5_head2 (state '$(block_state $d5_head2)')"
ctl command "time set 12000"
wait_ticks 5
click_bag_head "$d5_head2" "time 12000 with nightWakeTimeOffset=1000 (span ends at 12900)"
[ "$(sleeping_pos)" != "null" ] \
    || fail "D5: nightWakeTimeOffset=1000 did not move the day span's end: the 12000 click was refused"
finish_sleep "D5 span-end sleep"
tod=$(time_of_day)
echo "  nightWakeTimeOffset=1000: the 12000 click slept and woke at time_of_day $tod" >&2
awk -v t="$tod" 'BEGIN { exit !(t >= 12990 && t <= 13040) }' \
    || fail "the D5 span-end sleep woke at time_of_day $tod, not ~12999"
write_config
wait_ticks 200

echo "== D6: restMultiplier sets the tired window after a sleep =="
# `ComfortsEvents.onWakeUp` stores `wakeTime + timeSlept / restMultiplier`, and
# upstream clamps the key to [1.0, 20.0] (`defineInRange("restMultiplier",
# 2.0, 1.0, 20.0)`): a slept-away night (~6000 ticks) leaves the player tired
# for ~3000 ticks at the default 2.0 but only ~300 at 20.0. restrictSleeping
# makes that window observable: after a night sleep, the same click at the same
# morning hour is refused at 2.0 and sleeps at 20.0. DAY_OR_NIGHT lets the
# morning hour through, so only the tired check can refuse (the actionbar text
# is asserted to tell the two refusals apart). A restMultiplier=1000 would read
# as 20 by upstream's clamp, so the maximum is the honest strong value.
d6_click() { # d6_click <head> <label>: one click from two cells away, reply echoed
    local head=$1 label=$2 hx hz
    hx=$(echo "$head" | cut -d' ' -f1)
    hz=$(echo "$head" | cut -d' ' -f3)
    tp_to "$hx" "$AY" $((hz - 2))
    wait_ticks 10
    ctl interact "$head" >/dev/null
    wait_ticks 6
    echo "  $label: sleeping=$(sleeping_pos) actionbar='$(ctl messages 5 | jq -r '.actionbar // ""')'" >&2
}
write_config 'sleepingBagUse = "DAY_OR_NIGHT"'
wait_ticks 200
place_bed comforts:sleeping_bed $((AX - 6)) $((AZ - 4))
d6_head=$(head_near $((AX - 6)) "$AY" $((AZ - 4))) \
    || fail "the D6 bag has no head beside its foot at $((AX - 6)) $AY $((AZ - 4))"
[ "$(block_of $d6_head)" = "comforts:sleeping_bed" ] && [ "$(part_of $d6_head)" = "head" ] \
    || fail "the D6 bag head is not at $d6_head (state '$(block_state $d6_head)')"
ctl command "time set 18000"
wait_ticks 5
before=$(day_time)
d6_click "$d6_head" "night sleep at restMultiplier=2.0"
[ "$(sleeping_pos)" != "null" ] || fail "D6: the baseline bag did not sleep at night (head $d6_head)"
finish_sleep "D6 baseline"
after=$(day_time)
slept=$((after - before))
echo "  slept $slept ticks; at restMultiplier=2.0 the tired window is ~$((slept / 2)) ticks" >&2
[ "$slept" -gt 1000 ] || fail "D6: the baseline sleep was only $slept ticks, too short for the window proof"
write_config 'sleepingBagUse = "DAY_OR_NIGHT"' 'restrictSleeping = true'
wait_ticks 200
wait_ticks $((slept / 10))
d6_click "$d6_head" "tired click at restMultiplier=2.0 ($((slept / 10)) ticks after the wake)"
if [ "$SELFTEST" = rest-multiplier ]; then
    [ "$(sleeping_pos)" != "null" ] \
        || fail "D6: SELFTEST expected the tired click to sleep at restMultiplier=2.0, it was refused (selftest: must fail)"
else
    [ "$(sleeping_pos)" = "null" ] \
        || fail "D6: restMultiplier=2.0 did not leave the player tired: the click slept ($(sleeping_pos))"
    bar=$(ctl messages 5 | jq -r '.actionbar // ""')
    [ "$bar" = "You are not sleepy yet" ] \
        || fail "D6: the tired refusal's actionbar is '$bar', expected 'You are not sleepy yet'"
fi
SHOT_DIR=${SHOT_DIR:-$EVIDENCE/shots}
mkdir -p "$SHOT_DIR"
if ! ctl screenshot "$SHOT_DIR/rest_multiplier.png" >/dev/null 2>&1; then
    echo "  screenshot failed (no frame); continuing on parsed assertions only" >&2
else
    echo "  screenshot: $SHOT_DIR/rest_multiplier.png" >&2
fi
write_config 'sleepingBagUse = "DAY_OR_NIGHT"' 'restMultiplier = 20'
wait_ticks 200
place_bed comforts:sleeping_bed $((AX + 6)) $((AZ - 4))
d6_head2=$(head_near $((AX + 6)) "$AY" $((AZ - 4))) \
    || fail "the D6 multiplier-20 bag has no head beside its foot at $((AX + 6)) $AY $((AZ - 4))"
[ "$(block_of $d6_head2)" = "comforts:sleeping_bed" ] && [ "$(part_of $d6_head2)" = "head" ] \
    || fail "the D6 multiplier-20 bag head is not at $d6_head2 (state '$(block_state $d6_head2)')"
ctl command "time set 18000"
wait_ticks 5
before2=$(day_time)
d6_click "$d6_head2" "night sleep at restMultiplier=20"
[ "$(sleeping_pos)" != "null" ] || fail "D6: the restMultiplier=20 bag did not sleep at night (head $d6_head2)"
finish_sleep "D6 multiplier 20"
after2=$(day_time)
slept2=$((after2 - before2))
echo "  slept $slept2 ticks; at restMultiplier=20 the tired window is ~$((slept2 / 20)) ticks" >&2
write_config 'sleepingBagUse = "DAY_OR_NIGHT"' 'restrictSleeping = true' 'restMultiplier = 20'
wait_ticks 200
wait_ticks $((slept2 / 10))
d6_click "$d6_head2" "tired click at restMultiplier=20 ($((slept2 / 10)) ticks after the wake)"
[ "$(sleeping_pos)" != "null" ] \
    || fail "D6: restMultiplier=20 still refused the tired click ($((slept2 / 10)) ticks after the wake, window ~$((slept2 / 20))): the key did not move the window"
finish_sleep "D6 multiplier-20 tired sleep"
write_config
wait_ticks 200

echo "== D7: sleepingBagEffects applies on waking and the luck multiplier moves the break chance =="
# `ComfortsEvents.onWakeUp` (a sleeping bag only, after >500 ticks slept)
# applies every configured `effect;duration(secs);power` (duration x 20 ticks,
# power - 1), then subtracts `luckMultiplier x luck` from the break chance.
# The default file carries neither key's value, so the baseline wake has no
# speed; the configured wake has exactly one, and a luck of 1 cancels a 100%
# break chance while luck 0 leaves it.
player_effects() { state | jq -c '.player.effects'; }
effect_read() { # effect_read <id> -> "duration amplifier" or empty
    # The state's effect id is vanilla's without the namespace ('speed'); a
    # content mod's keeps its own. Accept both spellings of the given id.
    player_effects \
        | jq -r --arg id "$1" \
            '[.[] | select(.id == $id or .id == ($id | sub("^minecraft:"; ""))) | "\(.duration_ticks) \(.amplifier)"] | first // empty'
}
bag_sleep_at() { # bag_sleep_at <x> <z> <label> -> the head position
    local x=$1 z=$2 label=$3 head before
    place_bed comforts:sleeping_bed "$x" "$z"
    head=$(head_near "$x" "$AY" "$z") \
        || fail "$label: no bag head beside $x $AY $z"
    [ "$(block_of $head)" = "comforts:sleeping_bed" ] && [ "$(part_of $head)" = "head" ] \
        || fail "$label: the bag head is not at $head (state '$(block_state $head)')"
    ctl tp "$x" "$AY" $((z - 2)) >/dev/null
    wait_ticks 6
    ctl command "time set 18000" >/dev/null
    wait_ticks 5
    before=$(day_time)
    ctl interact $head >/dev/null
    wait_ticks 6
    [ "$(sleeping_pos)" != "null" ] || fail "$label: did not fall asleep (head $head)"
    wait_for_morning "$label" "$before"
    echo "$head"
}
write_config
wait_ticks 200
bag_sleep_at $((AX - 8)) $((AZ + 1)) "D7 baseline" >/dev/null
speed=$(effect_read minecraft:speed)
[ -z "$speed" ] || fail "D7: the default empty sleepingBagEffects gave speed ('$speed')"
echo "  D7 baseline (empty list): no minecraft:speed after the wake" >&2
write_config 'sleepingBagEffects = ["minecraft:speed;10;1"]'
wait_ticks 200
bag_sleep_at $((AX - 8)) $((AZ - 3)) "D7 wake effects" >/dev/null
speed=$(effect_read minecraft:speed)
dur=$(printf '%s' "$speed" | cut -d' ' -f1)
amp=$(printf '%s' "$speed" | cut -d' ' -f2)
nbt_effects=$(ctl command "data get entity @s active_effects" 2>&1)
nbt_effects=${nbt_effects:0:400}
echo "  D7 with sleepingBagEffects=[speed;10;1]: minecraft:speed '$speed' (duration amplifier); all effects: $(player_effects); NBT: $nbt_effects" >&2
if [ "$SELFTEST" = wake-effects ]; then
    [ -z "$speed" ] \
        || fail "D7: SELFTEST expected the wake to apply no speed effect, it did (duration $dur, amplifier $amp) (selftest: must fail)"
else
    [ -n "$speed" ] \
        || fail "D7: sleepingBagEffects=[minecraft:speed;10;1] applied no minecraft:speed on waking"
    [ "$amp" = 0 ] || fail "D7: the speed amplifier is $amp, expected 0 (power 1 - 1)"
    [ "$dur" -gt 0 ] && [ "$dur" -le 200 ] \
        || fail "D7: the speed duration $dur is not in (0, 200] (10 s x 20 at the wake)"
    case "$nbt_effects" in
        *minecraft:speed*) echo "  the player NBT active_effects carries minecraft:speed" >&2 ;;
        *) fail "D7: the player NBT active_effects does not carry minecraft:speed: $nbt_effects" ;;
    esac
fi
SHOT_DIR=${SHOT_DIR:-$EVIDENCE/shots}
mkdir -p "$SHOT_DIR"
if ! ctl screenshot "$SHOT_DIR/wake_effects.png" >/dev/null 2>&1; then
    echo "  screenshot failed (no frame); continuing on parsed assertions only" >&2
else
    echo "  screenshot: $SHOT_DIR/wake_effects.png" >&2
fi
ctl command "attribute @s minecraft:luck base set 1" >/dev/null
wait_ticks 3
echo "  luck read back: $(ctl command "attribute @s minecraft:luck get" 2>&1)" >&2
write_config 'sleepingBagBreakChance = 100' 'sleepingBagBreakChanceLuckMultiplier = 1'
wait_ticks 200
d7_lucky=$(bag_sleep_at $((AX + 8)) $((AZ + 5)) "D7 lucky bag")
[ "$(block_of $d7_lucky)" = "comforts:sleeping_bed" ] \
    || fail "D7: the bag broke at breakChance=100 with luck 1 and multiplier 1 (luck did not cancel it)"
echo "  luck 1: the bag survived breakChance=100 (100% - 1 x 100% = 0)" >&2
ctl command "attribute @s minecraft:luck base set 0" >/dev/null
wait_ticks 3
d7_unlucky=$(bag_sleep_at $((AX + 8)) $((AZ + 9)) "D7 unlucky bag")
[ "$(block_of $d7_unlucky)" = "minecraft:air" ] \
    || fail "D7: the bag survived breakChance=100 at luck 0 (the luck differential is vacuous)"
echo "  luck 0: the same bag broke (the luck is what saved the first)" >&2
write_config
wait_ticks 200

echo "== E: sleepingBagBreakChance = 100 breaks the bag on waking =="
# The earlier deaths dropped the inventory on the floor; clear it so "the bag
# dropped nothing" counts only what this sleep produces.
ctl command "kill @e[type=item]" >/dev/null
wait_ticks 10
bag_drops_before=$(bag_drops)
echo "  bag item entities on the floor before the sleep: $bag_drops_before" >&2
write_config 'sleepingBagBreakChance = 100'
wait_ticks 200
# The verified tp_to (position check + server-authoritative fallback): a raw
# `ctl tp` silently misses on negative coordinates (run 50624973460 aborted
# here on the following ctl call, the recorded negative-arg trap).
tp_to "$day_hx" "$AY" $((day_hz - 2))
ctl command "time set 18000"
wait_ticks 5
before=$(day_time)
# Deterministic head (sleep_in_bag's nearest-head scan picks the old D bag here).
out=$(ctl interact $day_head 2>&1) || fail "break test: ctl interact $day_head failed: $out"
echo "  break test interact: $out" >&2
wait_ticks 10
[ "$(sleeping_pos)" != "null" ] || fail "break test: did not fall asleep in the day bag (sleeping=$(sleeping_pos))"
echo "  break test: asleep at $day_head" >&2
wait_for_morning "break test" "$before"
[ "$(block_of $day_head)" = "minecraft:air" ] \
    || fail "the bag did not break at sleepingBagBreakChance=100"
echo "  the bag broke on waking (block at $day_head is air)" >&2
bag_drops_after=$(bag_drops)
echo "  bag item entities on the floor after the sleep: $bag_drops_after" >&2
[ "$bag_drops_after" -eq "$bag_drops_before" ] \
    || fail "the broken bag dropped items ($bag_drops_before -> $bag_drops_after bag items on the floor)"
echo "  the broken bag dropped nothing (as upstream's removeBlock)" >&2

echo "== F: breaking the bag by hand returns one item =="
write_config
wait_ticks 200
tp_to "$AX" "$AY" $((AZ + 5))
before_bags=$(ctl inventory | jq -r '.counts["comforts:sleeping_bed"] // 0')
bhx=$(echo "$bag_head" | cut -d' ' -f1)
bhy=$(echo "$bag_head" | cut -d' ' -f2)
bhz=$(echo "$bag_head" | cut -d' ' -f3)
# At 26.4.1 `ctl break` needs the crosshair on the target block; the H phase
# fix (run 51681233035) proved `look-at-block` is required after a bare tp.
ctl look-at-block "$bhx" "$bhy" "$bhz" >/dev/null 2>&1 || true
ctl break "$bhx" "$bhy" "$bhz" >/dev/null
wait_ticks 10
grounded=$(ctl entities 6 item)
case "$grounded" in
    *comforts:sleeping_bed*) echo "  the head dropped a bag on the ground" >&2 ;;
    *) fail "breaking the bag dropped nothing: $grounded" ;;
esac
tp_to "$bhx" "$AY" "$bhz"
after_bags=$before_bags
for poll in 1 2 3 4 5 6 7 8 9 10; do
    wait_ticks 20
    after_bags=$(ctl inventory | jq -r '.counts["comforts:sleeping_bed"] // 0')
    [ "$after_bags" -gt "$before_bags" ] && break
    echo "  pickup poll $poll: bags $before_bags -> $after_bags" >&2
done
echo "  bags in the inventory: $before_bags -> $after_bags" >&2
if [ "$after_bags" -le "$before_bags" ]; then
    # Walking-over pickup is flaky timing (run 49729902198: the drop was on
    # the ground but 200 ticks over it did not pick it up). The loot return
    # is the dropped entity itself; re-count it at the head cell.
    dropped_now=$(ctl entities 6 item \
        | jq '[.entities[] | select(.item.item == "comforts:sleeping_bed") | .item.count] | add // 0')
    echo "  pickup not observed in inventory; sleeping_bed items on the ground at the head: $dropped_now" >&2
    [ "$dropped_now" -ge 1 ] \
        || fail "breaking the bag returned no item (inventory $before_bags -> $after_bags, ground $dropped_now)"
fi
[ "$(block_of $bag_head)" = "minecraft:air" ] || fail "breaking the head left the block"
# The pin removes a bed's other half only in creative (hooks.rs:459), so a
# survival break leaves the foot standing; the port reports that as a pin gap
# and finishes it off here (the foot drops nothing: head-only loot table).
if [ "$(block_of $bag_foot)" = "comforts:sleeping_bed" ]; then
    echo "  the pin left the foot half standing after the head broke (pin gap)" >&2
    ctl look-at-block $bag_foot >/dev/null 2>&1 || true
    ctl break $(echo "$bag_foot" | cut -d' ' -f1) $(echo "$bag_foot" | cut -d' ' -f2) \
        $(echo "$bag_foot" | cut -d' ' -f3) >/dev/null
    wait_ticks 10
fi
[ "$(block_of $bag_foot)" = "minecraft:air" ] || fail "breaking the foot left the block"

echo "== G: every dyed bag gives, places, reads back and drops itself =="
# Start from an empty inventory: a full hotbar sends `ctl give` to the main
# inventory, and `ctl place --item` refuses there (run 49888591575, cyan).
ctl command "clear @s" >/dev/null; wait_ticks 3
COLOURS="orange magenta light_blue yellow lime pink gray light_gray cyan purple blue brown green red black"
find_half() { # find_half <id> <head|foot>
    local id=$1 want=$2 x y z
    while read -r x y z; do
        [ -n "$x" ] || continue
        if [ "$(part_of "$x" "$y" "$z")" = "$want" ] && [ "$(block_of "$x" "$y" "$z")" = "$id" ]; then
            echo "$x $y $z"
            return 0
        fi
    done < <(ctl find-block "$id" 12 \
        | jq -r '.nearest[].pos | "\(.[0]) \(.[1]) \(.[2])"')
    return 1
}
for colour in $COLOURS; do
    id="comforts:${colour}_sleeping_bed"
    ctl give "$id" 1 >/dev/null 2>&1 || true
    wait_ticks 3
    cnt=$(ctl inventory | jq -r --arg id "$id" '.counts[$id] // 0')
    [ "$cnt" -ge 1 ] || fail "dyed bag $id is missing from the inventory (observed count $cnt; the game must refuse the unknown id comforts:${colour}_sleeping_bed on the pre-slice package)"
    echo "  $id in inventory: $cnt" >&2
    place_bed "$id" $((AX + 6)) $((AZ + 7))
    head=$(find_half "$id" head) || fail "$colour: the placed bag has no head half reading $id"
    foot=$(find_half "$id" foot) || fail "$colour: the placed bag has no foot half reading $id"
    [ "$(block_of $head)" = "$id" ] || fail "$colour: head block is not $id"
    echo "  $id placed: foot $foot, head $head" >&2
    ctl command "kill @e[type=item]" >/dev/null
    wait_ticks 5
    ctl look-at-block $head >/dev/null 2>&1 || true
    ctl break $head >/dev/null
    wait_ticks 10
    dropped=$(ctl entities 6 item \
        | jq --arg id "$id" '[.entities[] | select(.item.item == $id) | .item.count] | add // 0')
    [ "$dropped" -ge 1 ] || fail "$colour: breaking the head dropped no $id (observed dropped=$dropped)"
    echo "  $colour: breaking the head dropped $dropped x $id" >&2
    if [ "$(block_of $foot)" = "$id" ]; then
        ctl look-at-block $foot >/dev/null 2>&1 || true
        ctl break $foot >/dev/null
        wait_ticks 5
    fi
    # Do not let the drop return to the inventory (the next tp stands beside
    # it): 16 colours of pickups fill the hotbar and the later gives overflow.
    ctl command "kill @e[type=item]" >/dev/null
done

echo "== G2: the red dyed bag sleeps at night and sets no spawn =="
write_config
wait_ticks 120
# A fresh spot, proven air first: AX-4,AZ+4 still holds phase D's bag, and
# negative-z tp/aim args do not move or aim the player (run 49728691100).
[ "$(block_of $((AX - 2)) "$AY" $((AZ + 8)))" = "minecraft:air" ] \
    || fail "the G2 spot $((AX - 2)) $AY $((AZ + 8)) is not air before placement"
# Phase G leaves 15 dropped-and-picked bags in the inventory; a give into a full
# hotbar lands in the main inventory and `ctl place --item` then refuses
# ("... is in the main inventory, not the hotbar", run 49769296761).
ctl command "clear @s" >/dev/null; wait_ticks 3
place_bed comforts:red_sleeping_bed $((AX - 2)) $((AZ + 8))
red_head=$(find_half comforts:red_sleeping_bed head) || fail "red dyed bag has no head half after placement"
rhx=$(echo "$red_head" | cut -d' ' -f1)
rhz=$(echo "$red_head" | cut -d' ' -f3)
ctl tp "$rhx" "$AY" $((rhz - 2)) >/dev/null
ctl look-at-block $red_head >/dev/null 2>&1 || true
wait_ticks 10
SHOT_DIR=${SHOT_DIR:-$EVIDENCE/shots}
mkdir -p "$SHOT_DIR"
if ! ctl screenshot "$SHOT_DIR/red_sleeping_bed.png" >/dev/null 2>&1; then
    echo "  screenshot failed (no frame); continuing on parsed assertions only" >&2
else
    echo "  screenshot: $SHOT_DIR/red_sleeping_bed.png" >&2
fi
ctl command "time set 18000"
wait_ticks 5
before=$(day_time)
for attempt in 1 2 3; do
    ctl tp "$rhx" "$AY" $((rhz - 2)) >/dev/null
    wait_ticks 6
    ctl look-at-block $red_head >/dev/null 2>&1 || true
    ctl interact $red_head >/dev/null
    wait_ticks 10
    [ "$(sleeping_pos)" != "null" ] && break
    echo "  red-bag attempt $attempt: not asleep (actionbar '$(ctl messages 5 | jq -r '.actionbar // ""')')" >&2
done
[ "$(sleeping_pos)" != "null" ] || fail "the red dyed bag did not put the player to sleep at night (sleeping=$(sleeping_pos))"
wait_for_morning "red dyed bag" "$before"
# The respawn point now held is the vanilla bed's from phase C. A red bag that
# (wrongly) set a spawn would move it to the bag; death must still land at the
# vanilla bed (bhx/bhz from C) and >3 blocks from the red bag head.
respawn_pos=$(die_and_respawn)
rx=$(printf '%s' "$respawn_pos" | jq -r '.[0]')
rz=$(printf '%s' "$respawn_pos" | jq -r '.[2]')
to_redbag=$(distance "$rx" "$rz" "$rhx" "$rhz")
to_vbed=$(distance "$rx" "$rz" "$bhx" "$bhz")
echo "  after the red-bag sleep, death respawned at $respawn_pos: $to_vbed from the vanilla bed, $to_redbag from the red bag" >&2
awk -v d="$to_redbag" 'BEGIN { exit !(d > 3.0) }' \
    || fail "the red dyed bag became the respawn point ($respawn_pos, $to_redbag from the bag)"
# Bed respawns scatter a few blocks around the bed each death (run
# 49731588959 landed 4.30 from the head), so the bound is loose; a respawn
# at the red bag would be ~10 blocks from the vanilla bed and fail both.
awk -v d="$to_vbed" 'BEGIN { exit !(d <= 7.0) }' \
    || fail "respawn was not at the vanilla bed from phase C ($respawn_pos, $to_vbed from it)"
echo "  the red dyed bag set no spawn (respawn point unchanged: the vanilla bed)" >&2

echo "== G3: every dyed shaped + dye recipe crafts =="
# Self-contained crafting proof (the hosted runner has no campaign tree):
# replace the table block, give the exact ingredients, click them into the
# grid (100..108, result 200), shift-click the result, then assert the result
# reached the inventory, the grid emptied and the counted ingredient is gone.
TBLX=$((AX + 7)); TBLZ=$((AZ + 5))
craft_setup() {
    # The proven laserbridges pattern: fresh table, stand beside it, open it
    # with interact. (Standing inside the table cell made interact exit 1.)
    ctl close >/dev/null 2>&1 || true
    wait_ticks 3
    ctl setblock "$TBLX" "$AY" "$TBLZ" minecraft:air >/dev/null 2>&1 || true
    ctl setblock "$TBLX" "$AY" "$TBLZ" minecraft:crafting_table >/dev/null
    wait_ticks 2
    ctl command "tp @s $((TBLX - 1)).5 $AY ${TBLZ}.5" >/dev/null
    wait_ticks 3
    ctl command "clear @s" >/dev/null
    wait_ticks 3
    ctl interact "$TBLX" "$AY" "$TBLZ" >/dev/null
    wait_ticks 5
    ctl screen | jq -e '.slots' >/dev/null || fail "the crafting table did not open at $TBLX $AY $TBLZ"
}
find_slot() { # find_slot <item> -> inventory slot id holding it
    ctl screen | jq -r --arg i "$1" '.slots[] | select(.item == $i) | .slot' | head -1
}
place_into() { # place_into <item> <targets...>
    local item=$1; shift
    local slot t
    for t in "$@"; do
        slot=$(find_slot "$item")
        [ -n "$slot" ] || fail "crafting: ingredient $item not found in the open menu"
        ctl click-slot "$slot" >/dev/null; wait_ticks 1
        ctl click-slot "$t" right >/dev/null; wait_ticks 1
        ctl click-slot "$slot" >/dev/null; wait_ticks 1
    done
}
craft_assert() { # craft_assert <label> <result id> <consumed item>
    local label=$1 want=$2 consume=$3 got made left grid_left
    got=$(ctl screen | jq -c '[.slots[] | select(.slot == 200) | select(.item != null)][0] // null')
    echo "  recipe $label -> $got" >&2
    [ "$got" != "null" ] || fail "recipe $label produced no result (result slot empty)"
    [ "$(printf '%s' "$got" | jq -r '.item')" = "$want" ] \
        || fail "recipe $label produced $(printf '%s' "$got" | jq -r '.item'), expected $want"
    ctl click-slot 200 shift >/dev/null; wait_ticks 4
    made=$(ctl inventory | jq -r --arg i "$want" '.counts[$i] // 0')
    grid_left=$(ctl screen | jq '[.slots[] | select(.slot >= 100 and .slot <= 108) | select(.item != null)] | length')
    left=$(ctl inventory | jq -r --arg i "$consume" '.counts[$i] // 0')
    [ "$made" -ge 1 ] || fail "recipe $label: crafted $want did not reach the inventory (count $made)"
    [ "$grid_left" -eq 0 ] || fail "recipe $label: grid still holds $grid_left ingredient stack(s) after crafting"
    [ "$left" -eq 0 ] || fail "recipe $label: ingredient $consume was not consumed ($left left)"
    echo "  recipe $label: $made x $want in inventory, grid empty, $consume consumed" >&2
    ctl close >/dev/null 2>&1 || true
}
for colour in $COLOURS; do
    craft_setup
    ctl give "minecraft:${colour}_wool" 3 >/dev/null; wait_ticks 4
    place_into "minecraft:${colour}_wool" 101 104 107
    craft_assert "${colour}_sleeping_bed (shaped)" "comforts:${colour}_sleeping_bed" "minecraft:${colour}_wool"
    craft_setup
    ctl give "minecraft:${colour}_dye" 1 >/dev/null
    ctl give comforts:sleeping_bed 1 >/dev/null; wait_ticks 4
    place_into "minecraft:${colour}_dye" 100
    place_into comforts:sleeping_bed 101
    craft_assert "dye_${colour}_sleeping_bed (shapeless)" "comforts:${colour}_sleeping_bed" "minecraft:${colour}_dye"
done
echo "  all 15 shaped and 15 dye recipes crafted with ingredients consumed" >&2

echo "== H: the white hammock hangs between partnered ropes and sleeps by day =="
write_config
wait_ticks 120
# Along +x at this row: stone wall, rope, foot, head, partner rope, stone wall.
WALL_A=$((AX - 4)); ROPE_A=$((AX - 3)); HFOOT=$((AX - 2)); HHEAD=$((AX - 1))
ROPE_B=$((AX)); WALL_B=$((AX + 1)); HZ=$((AZ + 2))
for cx in "$WALL_A" "$ROPE_A" "$HFOOT" "$HHEAD" "$ROPE_B" "$WALL_B"; do
    ctl setblock "$cx" "$AY" "$HZ" minecraft:air >/dev/null 2>&1 || true
done
ctl setblock "$WALL_A" "$AY" "$HZ" minecraft:stone >/dev/null
ctl setblock "$WALL_B" "$AY" "$HZ" minecraft:stone >/dev/null
# G3's crafted stacks may fill the hotbar; clear so every give below is hotbar-held.
ctl command "clear @s" >/dev/null; wait_ticks 3
ctl give comforts:white_hammock_bed 3 >/dev/null
ctl give comforts:rope_and_nail 3 >/dev/null
wait_ticks 5
hammock_count() { ctl inventory | jq -r '.counts["comforts:white_hammock_bed"] // 0'; }
count_of() { ctl inventory | jq -r --arg i "$1" '.counts[$i] // 0'; }
rope_count() { ctl inventory | jq -r '.counts["comforts:rope_and_nail"] // 0'; }
# The authoritative server's rope count, through a `clear … 0` that removes
# nothing and reports how many match: the harness inventory is the client's,
# which a refused click can leave shrunk by prediction (run 49902557938).
srv_rope_count() {
    local out n
    out=$(ctl command "clear @s comforts:rope_and_nail 0" 2>&1 || true)
    n=$(printf '%s' "$out" | grep -o 'Found [0-9]\+' | grep -o '[0-9]\+' | head -1)
    printf '%s' "${n:-0}"
}

echo "  -- a hammock click on plain stone is refused (no rope) --" >&2
tp_to $((WALL_A + 2)) "$AY" "$HZ"
ctl select comforts:white_hammock_bed >/dev/null; wait_ticks 2
before_h=$(hammock_count)
out=$(ctl interact "$WALL_A" "$AY" "$HZ" east 2>&1 || true); wait_ticks 5
echo "  hammock on plain stone: $out" >&2
[ "$(block_of "$HFOOT" "$AY" "$HZ")" = "minecraft:air" ] \
    || fail "the no-rope click placed a hammock at $HFOOT $AY $HZ"
[ "$(hammock_count)" -ge "$before_h" ] \
    || fail "the refused no-rope click consumed a hammock ($before_h -> $(hammock_count))"
echo "  refused on plain stone, stack kept ($before_h)" >&2

echo "  -- ropes mount on wall faces only --" >&2
ctl select comforts:rope_and_nail >/dev/null; wait_ticks 2
tp_to $((WALL_A + 2)) "$AY" "$HZ"
out=$(ctl interact "$WALL_A" "$AY" "$HZ" east 2>&1 || true); wait_ticks 5
echo "  rope on the west wall's east face: $out -> $(block_state "$ROPE_A" "$AY" "$HZ")" >&2
[ "$(block_of "$ROPE_A" "$AY" "$HZ")" = "comforts:rope_and_nail" ] \
    || fail "the rope did not mount east of the west wall"
block_state "$ROPE_A" "$AY" "$HZ" | grep -q 'facing=east' \
    || fail "rope A does not face east (state '$(block_state "$ROPE_A" "$AY" "$HZ")')"
tp_to $((WALL_B - 2)) "$AY" "$HZ"
out=$(ctl interact "$WALL_B" "$AY" "$HZ" west 2>&1 || true); wait_ticks 5
echo "  rope on the east wall's west face: $out -> $(block_state "$ROPE_B" "$AY" "$HZ")" >&2
[ "$(block_of "$ROPE_B" "$AY" "$HZ")" = "comforts:rope_and_nail" ] \
    || fail "the rope did not mount west of the east wall"
block_state "$ROPE_B" "$AY" "$HZ" | grep -q 'facing=west' \
    || fail "rope B does not face west (state '$(block_state "$ROPE_B" "$AY" "$HZ")')"
# H13: both ropes are fresh (no hammock) here, and the vertical leg below
# re-establishes the camera, so this check cannot disturb the hang click.
echo "  -- a fresh rope draws the jar's plain model at the jar's rotations --" >&2
check_plain_model "$ROPE_A" "$AY" "$HZ" east 270
check_plain_model "$ROPE_B" "$AY" "$HZ" west 90
SHOT_DIR=${SHOT_DIR:-$EVIDENCE/shots}
mkdir -p "$SHOT_DIR"
tp_to "$ROPE_A" "$AY" $((HZ - 2))
ctl look-at-block "$ROPE_A" "$AY" "$HZ" >/dev/null 2>&1 || true
wait_ticks 3
if ! ctl screenshot "$SHOT_DIR/rope_plain_fresh.png" >/dev/null 2>&1; then
    echo "  screenshot failed (no frame); continuing on parsed assertions only" >&2
else
    echo "  screenshot: $SHOT_DIR/rope_plain_fresh.png" >&2
fi
before_r=$(rope_count)
# A vertical click must be refused. Geometry: a lone stone block in a cleared
# pocket far from the H row's walls, the player two cells north of it at eye
# height, so the TOP face is the only visible face and the placement cell above
# it is air and unobstructed (run 49769296761 reused a row with other phases'
# walls and could not be aimed; the click must be proven, not assumed).
VX=$((AX + 3)); VY=$AY; VZ=$((HZ + 6))
ctl fill $((VX - 1)) "$VY" $((VZ - 1)) $((VX + 1)) $((VY + 2)) $((VZ + 1)) minecraft:air >/dev/null
ctl setblock "$VX" $((VY - 1)) "$VZ" minecraft:stone >/dev/null
tp_to "$VX" "$VY" $((VZ - 2))
echo "  vertical leg: state after tp: $(ctl state | jq -c '{position: .player.position, target: .target}')" >&2
ctl look-at-block "$VX" $((VY - 1)) "$VZ" up >/dev/null 2>&1 || true
echo "  vertical leg: looking-at: $(ctl looking-at 2>&1 | head -c 300)" >&2
[ "$(block_of "$VX" "$VY" "$VZ")" = "minecraft:air" ] \
    || fail "the vertical leg's placement cell $VX $VY $VZ is not air before the click"
# The geometry control first: a vanilla lever on the same top face places
# normally, so a refusal below is the port's rule, not an unreachable click.
ctl give minecraft:lever 1 >/dev/null; wait_ticks 3
ctl select minecraft:lever >/dev/null; wait_ticks 2
out=$(ctl interact "$VX" $((VY - 1)) "$VZ" up 2>&1 || true); wait_ticks 5
echo "  vertical leg control (vanilla lever): $out -> $(block_state "$VX" "$VY" "$VZ")" >&2
[ "$(block_of "$VX" "$VY" "$VZ")" = "minecraft:lever" ] \
    || fail "the vanilla lever control did not place on the top face (geometry, not the port)"
ctl look-at-block "$VX" "$VY" "$VZ" >/dev/null 2>&1 || true
ctl break "$VX" "$VY" "$VZ" >/dev/null; wait_ticks 5
[ "$(block_of "$VX" "$VY" "$VZ")" = "minecraft:air" ] \
    || fail "the vanilla lever control left a block at the placement cell"
ctl select comforts:rope_and_nail >/dev/null; wait_ticks 2
before_r=$(rope_count); before_s=$(srv_rope_count)
out=$(ctl interact "$VX" $((VY - 1)) "$VZ" up 2>&1 || true); wait_ticks 5
after_r=$(rope_count); after_s=$(srv_rope_count)
echo "  rope on a floor (top face): $out; ropes client $before_r -> $after_r, server $before_s -> $after_s" >&2
found=""
for dx in -1 0 1; do for dy in -1 0 1; do for dz in -1 0 1; do
    id=$(block_of $((VX + dx)) $((VY - 1 + dy)) $((VZ + dz)))
    case "$id" in comforts:rope_and_nail*) found="$found $((VX + dx)),$((VY - 1 + dy)),$((VZ + dz))=$id";; esac
done; done; done
echo "  ropes around the clicked block:${found:- none}" >&2
[ -z "$found" ] || fail "a rope appeared around the vertical-click target:$found"
[ "$after_s" -eq "$before_s" ] \
    || fail "PRODUCT BUG: the refused vertical rope click consumed $((before_s - after_s)) rope(s) on the server (ropes $before_s -> $after_s)"
[ "$after_r" -eq "$before_r" ] \
    || fail "the refused vertical rope click shrank the client's stack ($before_r -> $after_r): it must be refused before prediction"
echo "  vertical click refused, stack kept (client $before_r -> $after_r, server $before_s -> $after_s)" >&2

echo "  -- clicking rope A hangs the hammock between the pair --" >&2
ctl select comforts:white_hammock_bed >/dev/null; wait_ticks 2
tp_to "$ROPE_A" "$AY" $((HZ - 2))
before_h=$(hammock_count)
out=$(ctl interact "$ROPE_A" "$AY" "$HZ" east 2>&1 || true); wait_ticks 6
echo "  hammock on rope A: $out" >&2
echo "  foot $(block_state "$HFOOT" "$AY" "$HZ"), head $(block_state "$HHEAD" "$AY" "$HZ")" >&2
[ "$(block_of "$HFOOT" "$AY" "$HZ")" = "comforts:white_hammock_bed" ] \
    || fail "the hammock foot did not place at $HFOOT $AY $HZ"
[ "$(part_of "$HFOOT" "$AY" "$HZ")" = "foot" ] \
    || fail "the hammock foot half does not read part=foot ('$(block_state "$HFOOT" "$AY" "$HZ")')"
[ "$(block_of "$HHEAD" "$AY" "$HZ")" = "comforts:white_hammock_bed" ] \
    || fail "the hammock head did not place at $HHEAD $AY $HZ"
[ "$(part_of "$HHEAD" "$AY" "$HZ")" = "head" ] \
    || fail "the hammock head half does not read part=head ('$(block_state "$HHEAD" "$AY" "$HZ")')"
block_state "$HFOOT" "$AY" "$HZ" | grep -q 'facing=east' \
    || fail "the hammock does not face east ('$(block_state "$HFOOT" "$AY" "$HZ")')"
after_h=$(hammock_count)
[ "$after_h" -eq $((before_h - 1)) ] \
    || fail "placing the hammock consumed $((before_h - after_h)) items, expected 1 ($before_h -> $after_h)"
echo "  hung between the ropes, one hammock consumed ($before_h -> $after_h)" >&2
# Upstream's SUPPORTING is a real rope state here: hanging a hammock claims both
# ropes. SELFTEST=supporting inverts it, so the claim assertion is fail-capable.
want=true
[ "$SELFTEST" = supporting ] && want=false
for rope in "$ROPE_A" "$ROPE_B"; do
    if [ "$want" = true ]; then
        block_state "$rope" "$AY" "$HZ" | grep -q 'supporting=true' \
            || fail "H: the rope at $rope does not carry supporting=true while the hammock hangs ('$(block_state "$rope" "$AY" "$HZ")')"
    else
        if block_state "$rope" "$AY" "$HZ" | grep -q 'supporting=true'; then
            fail "H: SELFTEST expected the rope at $rope NOT to carry supporting=true after the hang (selftest: must fail)"
        fi
    fi
done
echo "  both ropes carry supporting=$want while the hammock hangs" >&2
SHOT_DIR=${SHOT_DIR:-$EVIDENCE/shots}
mkdir -p "$SHOT_DIR"
tp_to "$HFOOT" "$AY" $((HZ - 2))
wait_ticks 3
ctl look-at-block "$HFOOT" "$AY" "$HZ" >/dev/null 2>&1 || true
if ! ctl screenshot "$SHOT_DIR/white_hammock_bed.png" >/dev/null 2>&1; then
    echo "  screenshot failed (no frame); continuing on parsed assertions only" >&2
else
    echo "  screenshot: $SHOT_DIR/white_hammock_bed.png" >&2
fi
# H12: the supporting state draws the jar's own `rope_and_nail_s` model, the
# released rope the plain one; SELFTEST=supporting-model inverts it.
check_rope_model "$ROPE_A" "$AY" "$HZ" supporting 270
check_rope_model "$ROPE_B" "$AY" "$HZ" supporting 90
tp_to "$ROPE_A" "$AY" $((HZ - 2))
ctl look-at-block "$ROPE_A" "$AY" "$HZ" >/dev/null 2>&1 || true
wait_ticks 3
if ! ctl screenshot "$SHOT_DIR/rope_supporting.png" >/dev/null 2>&1; then
    echo "  screenshot failed (no frame); continuing on parsed assertions only" >&2
else
    echo "  screenshot: $SHOT_DIR/rope_supporting.png" >&2
fi
out=$(ctl interact "$ROPE_A" "$AY" "$HZ" east 2>&1 || true); wait_ticks 5
echo "  second hammock click on the supporting ropes: $out" >&2
[ "$(hammock_count)" -eq "$after_h" ] \
    || fail "the second click on supporting ropes consumed a hammock"
[ "$(block_of "$HFOOT" "$AY" "$HZ")" = "comforts:white_hammock_bed" ] \
    || fail "the second click disturbed the hung hammock"
echo "  the supporting pair refused a second hammock, stack kept" >&2

echo "  -- the hammock sleeps at noon (hammockUse=DAY) and refuses at night --" >&2
ctl command "time set 6000"; wait_ticks 5
before=$(day_time)
# Upstream refuses a hammock-item click on the head too (it is not a rope):
# sleep with a stick in hand, as a player would (G3 cleared the inventory,
# pickaxe included).
ctl give minecraft:stick 1 >/dev/null; wait_ticks 3
ctl select minecraft:stick >/dev/null; wait_ticks 2
tp_to "$HHEAD" "$AY" $((HZ - 2))
ctl look-at-block "$HHEAD" "$AY" "$HZ" >/dev/null 2>&1 || true
ctl interact "$HHEAD" "$AY" "$HZ" >/dev/null; wait_ticks 10
[ "$(sleeping_pos)" != "null" ] \
    || fail "the hammock did not put the player to sleep at noon (sleeping=$(sleeping_pos), actionbar '$(ctl messages 5 | jq -r '.actionbar // ""')')"
echo "  hammock at noon: asleep at $(sleeping_pos)" >&2
finish_sleep "hammock day sleep"
tod=$(time_of_day)
awk -v t="$tod" 'BEGIN { exit !(t >= 11990 && t <= 12040) }' \
    || fail "the hammock sleep woke at time_of_day $tod, not the dusk (11999)"
echo "  the hammock sleep skipped to the dusk (time_of_day $tod)" >&2
ctl command "time set 18000"; wait_ticks 5
ctl interact "$HHEAD" "$AY" "$HZ" >/dev/null; wait_ticks 6
[ "$(sleeping_pos)" = "null" ] || fail "hammockUse=DAY let the player sleep at night"
echo "  hammock at night: refused" >&2

echo "  -- breaking the head drops the hammock and releases the ropes --" >&2
ctl command "kill @e[type=item]" >/dev/null; wait_ticks 5
tp_to "$HHEAD" "$AY" $((HZ - 2))
ctl look-at-block "$HHEAD" "$AY" "$HZ" >/dev/null 2>&1 || true
# Mine the head itself. The foot stands beside the head and its cloth is a thin
# sliver, so a single crosshair break can take the FOOT (whose loot table drops
# nothing) and leave the head standing - measured in run 50047748002 and in the
# H2 loop before it (runs 49978077972 brown, 49994054492 lime). Break until the
# head cell is air; count the floor AND the inventory delta, because at 26.4.1
# the player can pick the drop up while mining (red run 51676039817: floor-only
# read 0 while the head cell broke cleanly).
held_before=$(hammock_count)
for _ in 1 2 3; do
    [ "$(block_of "$HHEAD" "$AY" "$HZ")" = "comforts:white_hammock_bed" ] || break
    ctl break "$HHEAD" "$AY" "$HZ" >/dev/null; wait_ticks 10
done
[ "$(block_of "$HHEAD" "$AY" "$HZ")" != "comforts:white_hammock_bed" ] \
    || fail "the white hammock head would not break from the north column"
dropped=0
for _ in 1 2 3 4; do
    dropped=$(( $(ctl entities 6 item \
        | jq '[.entities[] | select(.item.item == "comforts:white_hammock_bed") | .item.count] | add // 0') \
        + $(hammock_count) - held_before ))
    [ "$dropped" -ge 1 ] && break
    wait_ticks 10
done
[ "$dropped" -ge 1 ] || fail "breaking the hammock head dropped no hammock (observed floor+inventory delta $dropped)"
echo "  head break yielded $dropped x comforts:white_hammock_bed (floor+inventory)" >&2
if [ "$(block_of "$HFOOT" "$AY" "$HZ")" = "comforts:white_hammock_bed" ]; then
    echo "  the pin left the foot half standing; finishing it off for the re-hang" >&2
    ctl look-at-block "$HFOOT" "$AY" "$HZ" >/dev/null 2>&1 || true
    ctl break "$HFOOT" "$AY" "$HZ" >/dev/null; wait_ticks 5
fi
[ "$(block_of "$ROPE_A" "$AY" "$HZ")" = "comforts:rope_and_nail" ] \
    || fail "rope A is gone after the head break; the pair cannot re-hang"
[ "$(block_of "$ROPE_B" "$AY" "$HZ")" = "comforts:rope_and_nail" ] \
    || fail "rope B is gone after the head break; the pair cannot re-hang"
for rope in "$ROPE_A" "$ROPE_B"; do
    block_state "$rope" "$AY" "$HZ" | grep -q 'supporting=false' \
        || fail "H: the rope at $rope still claims support after the hammock was broken ('$(block_state "$rope" "$AY" "$HZ")')"
done
echo "  both ropes released their support claim after the head break" >&2
# H12 (second half): the released ropes select the plain model again, now at
# the jar blockstate's own rotations for that model (east 270, west 90).
check_rope_model "$ROPE_A" "$AY" "$HZ" plain 270
check_rope_model "$ROPE_B" "$AY" "$HZ" plain 90
tp_to "$ROPE_A" "$AY" $((HZ - 2))
ctl look-at-block "$ROPE_A" "$AY" "$HZ" >/dev/null 2>&1 || true
wait_ticks 3
if ! ctl screenshot "$SHOT_DIR/rope_plain.png" >/dev/null 2>&1; then
    echo "  screenshot failed (no frame); continuing on parsed assertions only" >&2
else
    echo "  screenshot: $SHOT_DIR/rope_plain.png" >&2
fi
ctl give comforts:white_hammock_bed 1 >/dev/null; wait_ticks 3
ctl select comforts:white_hammock_bed >/dev/null; wait_ticks 2
# Stand one cell east of rope A (the geometry the second click already hit from)
# and aim at it: a wall lever's box is a few pixels and an exactly aligned
# column grazes its edge.
tp_to "$HFOOT" "$AY" $((HZ - 2))
ctl look-at-block "$ROPE_A" "$AY" "$HZ" >/dev/null 2>&1 || true
out=$(ctl interact "$ROPE_A" "$AY" "$HZ" east 2>&1 || true); wait_ticks 5
echo "  re-hang after release: $out -> foot $(block_state "$HFOOT" "$AY" "$HZ")" >&2
[ "$(block_of "$HFOOT" "$AY" "$HZ")" = "comforts:white_hammock_bed" ] \
    || fail "the hammock did not re-hang after its ropes were released"
block_state "$ROPE_A" "$AY" "$HZ" | grep -q 'supporting=true' \
    || fail "H: the re-hung hammock did not claim its ropes again ('$(block_state "$ROPE_A" "$AY" "$HZ")')"
echo "  the released ropes accepted a hammock again and claim it" >&2

echo "  -- the rope and hammock recipes craft --" >&2
craft_setup
ctl give minecraft:string 4 >/dev/null; ctl give minecraft:iron_ingot 1 >/dev/null; wait_ticks 4
# the pattern is "AA " / "AX " / "  A": four strings (100 101 103 108), one iron (104)
place_into "minecraft:string" 100 101 103 108
place_into "minecraft:iron_ingot" 104
craft_assert "rope_and_nail (shaped)" "comforts:rope_and_nail" "minecraft:string"
craft_setup
ctl give minecraft:stick 2 >/dev/null; ctl give minecraft:string 2 >/dev/null
ctl give minecraft:white_wool 1 >/dev/null; wait_ticks 4
place_into "minecraft:stick" 101 107
place_into "minecraft:string" 103 105
place_into "minecraft:white_wool" 104
craft_assert "white_hammock_bed (shaped)" "comforts:white_hammock_bed" "minecraft:white_wool"

echo "== H2: every hammock colour hangs, reads back and drops; red sleeps by day =="
# The H phase leaves the white hammock re-hung; free the pair first (a hammock
# needs both cells replaceable), which also releases both ropes' support.
tp_to "$HHEAD" "$AY" $((HZ - 2))
ctl look-at-block "$HHEAD" "$AY" "$HZ" >/dev/null 2>&1 || true
ctl break "$HHEAD" "$AY" "$HZ" >/dev/null; wait_ticks 10
if [ "$(block_of "$HFOOT" "$AY" "$HZ")" = "comforts:white_hammock_bed" ]; then
    ctl break "$HFOOT" "$AY" "$HZ" >/dev/null; wait_ticks 5
fi
[ "$(block_of "$HFOOT" "$AY" "$HZ")" = "minecraft:air" ] || fail "the H2 free-up left a block at the foot cell"
[ "$(block_of "$HHEAD" "$AY" "$HZ")" = "minecraft:air" ] || fail "the H2 free-up left a block at the head cell"
ctl command "kill @e[type=item]" >/dev/null; wait_ticks 3
# Every other colour is hung in turn on the same partnered ropes, read back on
# both halves, broken (which releases the pair), and the pair is asserted to
# survive.
ctl command "clear @s" >/dev/null; wait_ticks 3
for colour in $COLOURS; do
    id="comforts:${colour}_hammock_bed"
    ctl give "$id" 1 >/dev/null 2>&1 || true
    wait_ticks 3
    [ "$(count_of "$id")" -ge 1 ] || fail "$id is missing from the inventory"
    ctl select "$id" >/dev/null; wait_ticks 2
    tp_to "$ROPE_A" "$AY" $((HZ - 2))
    ctl look-at-block "$ROPE_A" "$AY" "$HZ" >/dev/null 2>&1 || true
    before_h=$(count_of "$id")
    # No explicit face: the hammock rule reads the rope's own facing, and from
    # this exact-tp column the east face hides behind the north one (run
    # 49961623122: "no face ... visible"), so let the aim pick a visible face.
    echo "  $id before: player $(position), rope $(block_state "$ROPE_A" "$AY" "$HZ")" >&2
    out=$(ctl interact "$ROPE_A" "$AY" "$HZ" 2>&1 || true); wait_ticks 6
    echo "  $id on rope A: $out -> foot $(block_state "$HFOOT" "$AY" "$HZ"), head $(block_state "$HHEAD" "$AY" "$HZ")" >&2
    [ "$(block_of "$HFOOT" "$AY" "$HZ")" = "$id" ] || fail "$colour: the hammock foot is not $id"
    [ "$(part_of "$HFOOT" "$AY" "$HZ")" = "foot" ] || fail "$colour: the foot half does not read part=foot"
    [ "$(block_of "$HHEAD" "$AY" "$HZ")" = "$id" ] || fail "$colour: the hammock head is not $id"
    [ "$(part_of "$HHEAD" "$AY" "$HZ")" = "head" ] || fail "$colour: the head half does not read part=head"
    [ "$(count_of "$id")" -lt "$before_h" ] || fail "$colour: hanging did not consume one $id"
    if [ "$colour" = red ]; then
        ctl command "time set 6000"; wait_ticks 5
        ctl give minecraft:stick 1 >/dev/null; wait_ticks 3
        ctl select minecraft:stick >/dev/null; wait_ticks 2
        tp_to "$HHEAD" "$AY" $((HZ - 2))
        ctl look-at-block "$HHEAD" "$AY" "$HZ" >/dev/null 2>&1 || true
        ctl interact "$HHEAD" "$AY" "$HZ" >/dev/null; wait_ticks 10
        [ "$(sleeping_pos)" != "null" ] \
            || fail "the red hammock did not sleep at noon (sleeping=$(sleeping_pos), actionbar '$(ctl messages 5 | jq -r '.actionbar // ""')')"
        echo "  red hammock at noon: asleep at $(sleeping_pos)" >&2
        finish_sleep "red hammock noon sleep"
        tod=$(time_of_day)
        awk -v t="$tod" 'BEGIN { exit !(t >= 11990 && t <= 12040) }' \
            || fail "the red hammock sleep woke at time_of_day $tod, not the dusk (11999)"
        echo "  the red hammock sleep skipped to the dusk (time_of_day $tod)" >&2
        ctl command "time set 18000"; wait_ticks 5
        ctl interact "$HHEAD" "$AY" "$HZ" >/dev/null; wait_ticks 6
        [ "$(sleeping_pos)" = "null" ] || fail "hammockUse=DAY let the red hammock sleep at night"
    fi
    ctl command "kill @e[type=item]" >/dev/null; wait_ticks 5
    tp_to "$HHEAD" "$AY" $((HZ - 2))
    ctl look-at-block "$HHEAD" "$AY" "$HZ" >/dev/null 2>&1 || true
    # Mine the head itself. The foot stands between the player and the head and
    # its cloth is a thin sliver, so a single crosshair break can take the FOOT
    # (whose loot table drops nothing) and leave the head standing (runs
    # 49978077972 brown, 49994054492 lime). Break until the head cell is air;
    # the drop is counted from the floor AND the inventory delta below, because
    # the player can pick it up while mining.
    held_before=$(count_of "$id")
    for _ in 1 2 3; do
        [ "$(block_of "$HHEAD" "$AY" "$HZ")" = "$id" ] || break
        ctl break "$HHEAD" "$AY" "$HZ" >/dev/null; wait_ticks 10
    done
    [ "$(block_of "$HHEAD" "$AY" "$HZ")" != "$id" ] \
        || fail "$colour: the head would not break from the north column"
    dropped=0
    for _ in 1 2 3 4; do
        dropped=$(( $(ctl entities 6 item \
            | jq --arg id "$id" '[.entities[] | select(.item.item == $id) | .item.count] | add // 0') \
            + $(count_of "$id") - held_before ))
        [ "$dropped" -ge 1 ] && break
        wait_ticks 10
    done
    [ "$dropped" -ge 1 ] || fail "$colour: breaking the head yielded no $id (observed floor+inventory delta $dropped)"
    if [ "$(block_of "$HFOOT" "$AY" "$HZ")" = "$id" ]; then
        ctl break "$HFOOT" "$AY" "$HZ" >/dev/null; wait_ticks 5
    fi
    [ "$(block_of "$ROPE_A" "$AY" "$HZ")" = "comforts:rope_and_nail" ] \
        || fail "$colour: rope A disappeared after the hammock break"
done
echo "  all 15 hammock colours hung, read back, slept (red) and dropped" >&2

echo "== H3: all 16 hammock shaped recipes and all 16 dye recipes craft =="
ALL_COLOURS="white $COLOURS"
next_of() { # next_of <colour> -> the following colour (cyclic), a valid dye ingredient
    local list i
    list=( $ALL_COLOURS )
    for i in "${!list[@]}"; do
        if [ "${list[$i]}" = "$1" ]; then
            echo "${list[$(( (i + 1) % ${#list[@]} ))]}"
            return
        fi
    done
}
for colour in $ALL_COLOURS; do
    cid="${colour}_hammock_bed"
    craft_setup
    ctl give "minecraft:${colour}_wool" 1 >/dev/null
    ctl give minecraft:string 2 >/dev/null
    ctl give minecraft:stick 2 >/dev/null
    wait_ticks 4
    place_into "minecraft:${colour}_wool" 104
    place_into "minecraft:string" 103 105
    place_into "minecraft:stick" 101 107
    craft_assert "$cid (shaped)" "comforts:$cid" "minecraft:${colour}_wool"
done
for colour in $ALL_COLOURS; do
    cid="${colour}_hammock_bed"
    other=$(next_of "$colour")
    craft_setup
    ctl give "minecraft:${colour}_dye" 1 >/dev/null
    ctl give "comforts:${other}_hammock_bed" 1 >/dev/null
    wait_ticks 4
    place_into "minecraft:${colour}_dye" 100
    place_into "comforts:${other}_hammock_bed" 101
    craft_assert "dye_$cid (shapeless)" "comforts:$cid" "minecraft:${colour}_dye"
done
echo "  all 16 shaped and 16 dye hammock recipes crafted with ingredients consumed" >&2

echo "== H5: a broken supporting rope removes the hammock and drops the head's loot =="
# The H2 loop left the rope pair standing and released; hang a red hammock on
# it again, then break the rope that supports it.
ctl command "clear @s" >/dev/null; wait_ticks 3
ctl command "kill @e[type=item]" >/dev/null; wait_ticks 3
hammock_floor() { # hammock items on the floor, summed over stacks
    ctl entities 8 item \
        | jq '[.entities[] | select(.item.item | endswith("_hammock_bed")) | .item.count] | add // 0'
}
rope_floor() {
    ctl entities 8 item \
        | jq '[.entities[] | select(.item.item == "comforts:rope_and_nail") | .item.count] | add // 0'
}
# A broken rope's item can still be on the floor, or already picked up by the
# player standing at the cell: count both, with a bounded poll (the item entity
# spawns a tick or two after the break; run 50102130812 read 0 -> 0 at 6 ticks).
rope_gain() { # rope_gain <before_floor> <before_held>
    echo $(( $(rope_floor) - $1 + $(rope_count) - $2 ))
}
wait_rope_gain() { # wait_rope_gain <before_floor> <before_held> -> the gain
    local bf=$1 bh=$2 g=0
    for _ in 1 2 3 4 5 6; do
        g=$(rope_gain "$bf" "$bh")
        [ "$g" -gt 0 ] && break
        wait_ticks 10
    done
    printf '%s' "$g"
}
ctl give comforts:red_hammock_bed 1 >/dev/null; wait_ticks 3
ctl select comforts:red_hammock_bed >/dev/null; wait_ticks 2
tp_to "$ROPE_A" "$AY" $((HZ - 2))
ctl look-at-block "$ROPE_A" "$AY" "$HZ" >/dev/null 2>&1 || true
ctl interact "$ROPE_A" "$AY" "$HZ" >/dev/null; wait_ticks 6
[ "$(block_of "$HFOOT" "$AY" "$HZ")" = "comforts:red_hammock_bed" ] \
    || fail "H5: the red hammock did not hang on the surviving pair (foot '$(block_state "$HFOOT" "$AY" "$HZ")')"
[ "$(block_of "$HHEAD" "$AY" "$HZ")" = "comforts:red_hammock_bed" ] \
    || fail "H5: the red hammock head is missing (head '$(block_state "$HHEAD" "$AY" "$HZ")')"
echo "  hung red again: foot $(block_state "$HFOOT" "$AY" "$HZ"), head $(block_state "$HHEAD" "$AY" "$HZ")" >&2
[ "$(hammock_floor)" -eq 0 ] || fail "H5: a hammock was on the floor before the rope break"
ctl give minecraft:stone_pickaxe 1 >/dev/null; wait_ticks 3
ctl select minecraft:stone_pickaxe >/dev/null; wait_ticks 2
tp_to "$ROPE_A" "$AY" $((HZ - 2))
ctl look-at-block "$ROPE_A" "$AY" "$HZ" >/dev/null 2>&1 || true
at=$(ctl looking-at 2>&1 || true)
echo "  crosshair before the rope break: $at" >&2
case "$at" in
    *rope_and_nail*) ;;
    *) fail "H5: the crosshair is not on rope A, so a break would prove nothing: $at" ;;
esac
ctl break "$ROPE_A" "$AY" "$HZ" >/dev/null; wait_ticks 6
echo "  after breaking supporting rope A: foot $(block_state "$HFOOT" "$AY" "$HZ"), head $(block_state "$HHEAD" "$AY" "$HZ"), rope B $(block_state "$ROPE_B" "$AY" "$HZ")" >&2
[ "$(block_of "$HFOOT" "$AY" "$HZ")" = "minecraft:air" ] \
    || fail "H5: the broken supporting rope left the hammock foot standing"
[ "$(block_of "$HHEAD" "$AY" "$HZ")" = "minecraft:air" ] \
    || fail "H5: the broken supporting rope left the hammock head standing"
[ "$(block_of "$ROPE_B" "$AY" "$HZ")" = "comforts:rope_and_nail" ] \
    || fail "H5: the partner rope is gone after the supporting rope break"
dropped=0
for _ in 1 2 3 4; do
    dropped=$(hammock_floor)
    [ "$dropped" -ge 1 ] && break
    wait_ticks 10
done
[ "$dropped" -eq 1 ] \
    || fail "H5: the supporting rope break dropped $dropped hammock item(s), expected exactly the head's 1"
echo "  the head's loot dropped: $dropped x hammock on the floor" >&2
# Differential: a rope with no hammock has nothing to drop. Break rope B (now
# released, not supporting) and assert no hammock appeared while its own rope
# item did drop - so the zero is a real break, not a missed click.
held_red=$(count_of comforts:red_hammock_bed)
ctl command "kill @e[type=item]" >/dev/null; wait_ticks 3
before_ropes=$(rope_floor); held_ropes=$(rope_count)
tp_to "$ROPE_B" "$AY" $((HZ - 2))
ctl look-at-block "$ROPE_B" "$AY" "$HZ" >/dev/null 2>&1 || true
ctl break "$ROPE_B" "$AY" "$HZ" >/dev/null; wait_ticks 6
after_red=$(count_of comforts:red_hammock_bed)
after_floor=$(hammock_floor)
[ "$after_floor" -eq 0 ] && [ "$after_red" -eq "$held_red" ] \
    || fail "H5: breaking a rope with no hammock dropped a hammock (floor $after_floor, held $held_red -> $after_red)"
[ "$(block_of "$ROPE_B" "$AY" "$HZ")" = "minecraft:air" ] \
    || fail "H5: the control rope did not break"
rope_gained=$(wait_rope_gain "$before_ropes" "$held_ropes")
[ "$rope_gained" -gt 0 ] \
    || fail "H5: the control rope break yielded no rope (floor $before_ropes -> $(rope_floor), inventory $held_ropes -> $(rope_count)): the control is vacuous"
echo "  control: a rope with no hammock broke and yielded a rope (floor $before_ropes -> $(rope_floor), inventory $held_ropes -> $(rope_count)), no hammock" >&2

echo "== H6: a supporting rope popped by its wall still drops the hammock =="
# H5 broke both ropes; the walls stand. Re-mount the pair, hang a hammock, then
# remove the wall behind rope A: the rope pops through the level's shape update
# (not a player break), which the destroy hook never hears - upstream's
# RopeAndNailBlock.canSurvive -> dropHammock must still take the hammock down.
ctl command "clear @s" >/dev/null; wait_ticks 3
ctl command "kill @e[type=item]" >/dev/null; wait_ticks 3
ctl give comforts:rope_and_nail 2 >/dev/null
ctl give comforts:red_hammock_bed 1 >/dev/null
ctl give minecraft:stone_pickaxe 1 >/dev/null
wait_ticks 4
ctl select comforts:rope_and_nail >/dev/null; wait_ticks 2
tp_to $((WALL_A + 2)) "$AY" "$HZ"
out=$(ctl interact "$WALL_A" "$AY" "$HZ" east 2>&1 || true); wait_ticks 5
echo "  rope A re-mounted: $out -> $(block_state "$ROPE_A" "$AY" "$HZ")" >&2
[ "$(block_of "$ROPE_A" "$AY" "$HZ")" = "comforts:rope_and_nail" ] || fail "H6: rope A did not re-mount"
tp_to $((WALL_B - 2)) "$AY" "$HZ"
out=$(ctl interact "$WALL_B" "$AY" "$HZ" west 2>&1 || true); wait_ticks 5
echo "  rope B re-mounted: $out -> $(block_state "$ROPE_B" "$AY" "$HZ")" >&2
[ "$(block_of "$ROPE_B" "$AY" "$HZ")" = "comforts:rope_and_nail" ] || fail "H6: rope B did not re-mount"
ctl select comforts:red_hammock_bed >/dev/null; wait_ticks 2
tp_to "$ROPE_A" "$AY" $((HZ - 2))
ctl look-at-block "$ROPE_A" "$AY" "$HZ" >/dev/null 2>&1 || true
ctl interact "$ROPE_A" "$AY" "$HZ" >/dev/null; wait_ticks 6
[ "$(block_of "$HFOOT" "$AY" "$HZ")" = "comforts:red_hammock_bed" ] \
    || fail "H6: the hammock did not hang on the re-mounted pair"
[ "$(block_of "$HHEAD" "$AY" "$HZ")" = "comforts:red_hammock_bed" ] \
    || fail "H6: the hammock head is missing"
[ "$(hammock_floor)" -eq 0 ] || fail "H6: a hammock was on the floor before the wall break"
ctl select minecraft:stone_pickaxe >/dev/null; wait_ticks 2
# Break the wall from its far side, so the rope (one cell in front of it on the
# hammock side) can never take the crosshair break instead.
tp_to $((WALL_A - 2)) "$AY" "$HZ"
ctl look-at-block "$WALL_A" "$AY" "$HZ" >/dev/null 2>&1 || true
at=$(ctl looking-at 2>&1 || true)
echo "  crosshair before the wall break: $at" >&2
case "$at" in
    *stone*) ;;
    *) fail "H6: the crosshair is not on the wall: $at" ;;
esac
ctl break "$WALL_A" "$AY" "$HZ" >/dev/null; wait_ticks 8
echo "  after the wall under rope A went: wall $(block_state "$WALL_A" "$AY" "$HZ"), rope A $(block_state "$ROPE_A" "$AY" "$HZ"), foot $(block_state "$HFOOT" "$AY" "$HZ"), head $(block_state "$HHEAD" "$AY" "$HZ")" >&2
[ "$(block_of "$WALL_A" "$AY" "$HZ")" = "minecraft:air" ] \
    || fail "H6: the wall did not break, so the rope pop is not tested"
[ "$(block_of "$ROPE_A" "$AY" "$HZ")" = "minecraft:air" ] \
    || fail "H6: rope A did not pop when its wall went (geometry, not the port)"
[ "$(block_of "$HFOOT" "$AY" "$HZ")" = "minecraft:air" ] \
    || fail "H6: the popped rope left the hammock foot standing"
[ "$(block_of "$HHEAD" "$AY" "$HZ")" = "minecraft:air" ] \
    || fail "H6: the popped rope left the hammock head standing"
dropped=0
for _ in 1 2 3 4; do
    dropped=$(hammock_floor)
    [ "$dropped" -ge 1 ] && break
    wait_ticks 10
done
[ "$dropped" -eq 1 ] \
    || fail "H6: the popped rope dropped $dropped hammock item(s), expected exactly the head's 1"
echo "  the head's loot dropped after the wall pop: $dropped x hammock" >&2
# Differential: the other rope, with no hammock left, pops without a hammock
# drop while its own rope item does drop.
ctl command "kill @e[type=item]" >/dev/null; wait_ticks 3
before_ropes=$(rope_floor); held_ropes=$(rope_count)
tp_to $((WALL_B + 2)) "$AY" "$HZ"
ctl look-at-block "$WALL_B" "$AY" "$HZ" >/dev/null 2>&1 || true
ctl break "$WALL_B" "$AY" "$HZ" >/dev/null; wait_ticks 8
[ "$(block_of "$ROPE_B" "$AY" "$HZ")" = "minecraft:air" ] \
    || fail "H6: rope B did not pop when its wall went"
after_ropes=$(rope_floor)
[ "$(hammock_floor)" -eq 0 ] || fail "H6: a rope pop with no hammock dropped a hammock"
rope_gained=$(wait_rope_gain "$before_ropes" "$held_ropes")
[ "$rope_gained" -gt 0 ] \
    || fail "H6: the control rope pop yielded no rope (floor $before_ropes -> $(rope_floor), inventory $held_ropes -> $(rope_count)): the control is vacuous"
echo "  control: the other rope popped and yielded a rope (floor $before_ropes -> $(rope_floor), inventory $held_ropes -> $(rope_count)), no hammock" >&2

echo "== H7: the rope waterlogs from a bucket and holds water; the hammock cannot =="
# H6 broke both walls; rebuild the pair for the waterlogged leg.
ctl command "clear @s" >/dev/null; wait_ticks 3
ctl command "kill @e[type=item]" >/dev/null; wait_ticks 3
ctl setblock "$WALL_A" "$AY" "$HZ" minecraft:stone >/dev/null
ctl setblock "$WALL_B" "$AY" "$HZ" minecraft:stone >/dev/null
ctl give comforts:rope_and_nail 2 >/dev/null
ctl give comforts:red_hammock_bed 1 >/dev/null
ctl give minecraft:water_bucket 1 >/dev/null
ctl give minecraft:bucket 1 >/dev/null
wait_ticks 4
ctl select comforts:rope_and_nail >/dev/null; wait_ticks 2
tp_to $((WALL_A + 2)) "$AY" "$HZ"
out=$(ctl interact "$WALL_A" "$AY" "$HZ" east 2>&1 || true); wait_ticks 5
echo "  H7 rope A: $out -> $(block_state "$ROPE_A" "$AY" "$HZ")" >&2
[ "$(block_of "$ROPE_A" "$AY" "$HZ")" = "comforts:rope_and_nail" ] || fail "H7: rope A did not mount"
tp_to $((WALL_B - 2)) "$AY" "$HZ"
out=$(ctl interact "$WALL_B" "$AY" "$HZ" west 2>&1 || true); wait_ticks 5
echo "  H7 rope B: $out -> $(block_state "$ROPE_B" "$AY" "$HZ")" >&2
[ "$(block_of "$ROPE_B" "$AY" "$HZ")" = "comforts:rope_and_nail" ] || fail "H7: rope B did not mount"
# Upstream's rope is a SimpleWaterloggedBlock whose WATERLOGGED starts false.
h7_a=$(block_state "$ROPE_A" "$AY" "$HZ")
case "$h7_a" in
    *waterlogged=false*) ;;
    *) fail "H7: the rope state carries no waterlogged=false (state '$h7_a')" ;;
esac
echo "  the rope state carries waterlogged=false: $h7_a" >&2
# Hang a hammock on the pair and read both halves back; upstream's bed family
# is waterlogged too, but no bed template here declares the property, so a
# bucket cannot change it (recorded refusal).
ctl give comforts:red_hammock_bed 1 >/dev/null; wait_ticks 3
ctl select comforts:red_hammock_bed >/dev/null; wait_ticks 2
tp_to "$ROPE_A" "$AY" $((HZ - 2))
ctl look-at-block "$ROPE_A" "$AY" "$HZ" >/dev/null 2>&1 || true
out=$(ctl interact "$ROPE_A" "$AY" "$HZ" 2>&1 || true); wait_ticks 6
hf=$(block_state "$HFOOT" "$AY" "$HZ"); hh=$(block_state "$HHEAD" "$AY" "$HZ")
echo "  hammock on the pair: $out -> foot $hf, head $hh" >&2
[ "$(block_of "$HFOOT" "$AY" "$HZ")" = "comforts:red_hammock_bed" ] \
    || fail "H7: the hammock did not hang on the pair"
[ "$(block_of "$HHEAD" "$AY" "$HZ")" = "comforts:red_hammock_bed" ] \
    || fail "H7: the hammock head is missing"
case "$hf$hh" in
    *waterlogged*) fail "H7: the hammock declares waterlogged ($hf / $hh) - the refusal record is stale" ;;
esac
echo "  the hammock halves carry no waterlogged property (recorded refusal)" >&2
ctl select minecraft:water_bucket >/dev/null; wait_ticks 2
tp_to "$HHEAD" "$AY" $((HZ - 2))
ctl look-at-block "$HHEAD" "$AY" "$HZ" >/dev/null 2>&1 || true
out=$(ctl interact "$HHEAD" "$AY" "$HZ" 2>&1 || true); wait_ticks 5
hh2=$(block_state "$HHEAD" "$AY" "$HZ")
echo "  water bucket on the hammock: $out -> $hh2" >&2
[ "$hh2" = "$hh" ] || fail "H7: the water bucket changed the hammock state ($hh -> $hh2)"
# Differential first: an empty bucket on the dry rope changes nothing.
ctl select minecraft:bucket >/dev/null; wait_ticks 2
tp_to "$ROPE_B" "$AY" $((HZ - 2))
ctl look-at-block "$ROPE_B" "$AY" "$HZ" >/dev/null 2>&1 || true
out=$(ctl interact "$ROPE_B" "$AY" "$HZ" 2>&1 || true); wait_ticks 5
h7_b=$(block_state "$ROPE_B" "$AY" "$HZ")
echo "  empty bucket on rope B: $out -> $h7_b" >&2
printf '%s' "$h7_b" | grep -q 'waterlogged=false' \
    || fail "H7: the empty bucket changed the dry rope ($h7_b)"
# A water bucket on rope A fills it (upstream's waterlogged placement path).
ctl give minecraft:water_bucket 1 >/dev/null; wait_ticks 3
ctl select minecraft:water_bucket >/dev/null; wait_ticks 2
tp_to "$ROPE_A" "$AY" $((HZ - 2))
ctl look-at-block "$ROPE_A" "$AY" "$HZ" >/dev/null 2>&1 || true
out=$(ctl interact "$ROPE_A" "$AY" "$HZ" 2>&1 || true); wait_ticks 5
h7_a=$(block_state "$ROPE_A" "$AY" "$HZ")
echo "  water bucket on rope A: $out -> $h7_a" >&2
want=true
[ "$SELFTEST" = waterlogged ] && want=false
if ! printf '%s' "$h7_a" | grep -q "waterlogged=$want"; then
    if [ "$SELFTEST" = waterlogged ]; then
        fail "H7: SELFTEST expected waterlogged=$want after the water bucket, found '$h7_a' (selftest: must fail)"
    fi
    fail "H7: the water bucket did not waterlog rope A (want waterlogged=$want, state '$h7_a')"
fi
echo "  rope A is waterlogged" >&2
# The waterlogged rope is a water source: open a hole under each rope and only
# the waterlogged one fills. The dry hole is sealed but for its rope, so the
# water spreading from A cannot reach it: this is the water-flow differential.
ctl setblock "$ROPE_A" $((AY - 1)) "$HZ" minecraft:air >/dev/null
ctl setblock "$ROPE_B" $((AY - 1)) "$HZ" minecraft:air >/dev/null
wait_ticks 20
below_a=$(block_of "$ROPE_A" $((AY - 1)) "$HZ")
below_b=$(block_of "$ROPE_B" $((AY - 1)) "$HZ")
echo "  under the waterlogged rope: $below_a; under the dry rope: $below_b" >&2
[ "$below_a" = "minecraft:water" ] \
    || fail "H7: no water flowed out of the waterlogged rope (got '$below_a')"
[ "$below_b" = "minecraft:air" ] \
    || fail "H7: the dry rope produced water (got '$below_b')"

echo "== H8: a supporting rope popped by its FAR wall takes the hammock down =="
# H6 popped rope A (the hammock's near rope) with a hammock hanging, and broke
# the other wall only as its no-hammock control. Here the hammock hangs and the
# FAR wall (behind rope B) goes away, so the HEAD hears the rope shape update
# first: both halves must still go and the head's loot drop exactly once.
ctl command "clear @s" >/dev/null; wait_ticks 3
ctl command "kill @e[type=item]" >/dev/null; wait_ticks 3
# H7 left a hammock hanging (rope A waterlogged): clear the row and rebuild it.
for cx in "$ROPE_A" "$HFOOT" "$HHEAD" "$ROPE_B"; do
    ctl setblock "$cx" "$AY" "$HZ" minecraft:air >/dev/null 2>&1 || true
done
# Clearing a hammock half makes the pin destroy the partner with its loot
# (the 0.2.5 finding), so those drops appear AFTER the kill above. Sweep
# again, or the "no hammock on the floor" assertion below counts them
# (run 50097858986 failed exactly there).
wait_ticks 5
ctl command "kill @e[type=item]" >/dev/null; wait_ticks 3
ctl setblock "$WALL_A" "$AY" "$HZ" minecraft:stone >/dev/null
ctl setblock "$WALL_B" "$AY" "$HZ" minecraft:stone >/dev/null
ctl give comforts:rope_and_nail 2 >/dev/null
ctl give comforts:red_hammock_bed 1 >/dev/null
ctl give minecraft:stone_pickaxe 1 >/dev/null
wait_ticks 4
ctl select comforts:rope_and_nail >/dev/null; wait_ticks 2
tp_to $((WALL_A + 2)) "$AY" "$HZ"
out=$(ctl interact "$WALL_A" "$AY" "$HZ" east 2>&1 || true); wait_ticks 5
echo "  H8 rope A: $out -> $(block_state "$ROPE_A" "$AY" "$HZ")" >&2
[ "$(block_of "$ROPE_A" "$AY" "$HZ")" = "comforts:rope_and_nail" ] || fail "H8: rope A did not mount"
tp_to $((WALL_B - 2)) "$AY" "$HZ"
out=$(ctl interact "$WALL_B" "$AY" "$HZ" west 2>&1 || true); wait_ticks 5
echo "  H8 rope B: $out -> $(block_state "$ROPE_B" "$AY" "$HZ")" >&2
[ "$(block_of "$ROPE_B" "$AY" "$HZ")" = "comforts:rope_and_nail" ] || fail "H8: rope B did not mount"
ctl select comforts:red_hammock_bed >/dev/null; wait_ticks 2
tp_to "$ROPE_A" "$AY" $((HZ - 2))
ctl look-at-block "$ROPE_A" "$AY" "$HZ" >/dev/null 2>&1 || true
out=$(ctl interact "$ROPE_A" "$AY" "$HZ" 2>&1 || true); wait_ticks 6
echo "  H8 hammock: $out -> foot $(block_state "$HFOOT" "$AY" "$HZ"), head $(block_state "$HHEAD" "$AY" "$HZ")" >&2
[ "$(block_of "$HFOOT" "$AY" "$HZ")" = "comforts:red_hammock_bed" ] \
    || fail "H8: the hammock did not hang on the rebuilt pair"
[ "$(block_of "$HHEAD" "$AY" "$HZ")" = "comforts:red_hammock_bed" ] \
    || fail "H8: the hammock head is missing"
[ "$(hammock_floor)" -eq 0 ] || fail "H8: a hammock was on the floor before the far wall break"
SHOT_DIR=${SHOT_DIR:-$EVIDENCE/shots}
mkdir -p "$SHOT_DIR"
tp_to "$HFOOT" "$AY" $((HZ - 2)); wait_ticks 3
ctl look-at-block "$HFOOT" "$AY" "$HZ" >/dev/null 2>&1 || true
if ! ctl screenshot "$SHOT_DIR/red_hammock_far_rope.png" >/dev/null 2>&1; then
    echo "  screenshot failed (no frame); continuing on parsed assertions only" >&2
else
    echo "  screenshot: $SHOT_DIR/red_hammock_far_rope.png" >&2
fi
ctl select minecraft:stone_pickaxe >/dev/null; wait_ticks 2
# Break the wall behind rope B from its far side, so rope B can never take the
# crosshair break instead of the wall.
tp_to $((WALL_B + 2)) "$AY" "$HZ"
ctl look-at-block "$WALL_B" "$AY" "$HZ" >/dev/null 2>&1 || true
at=$(ctl looking-at 2>&1 || true)
echo "  crosshair before the far wall break: $at" >&2
case "$at" in
    *stone*) ;;
    *) fail "H8: the crosshair is not on the far wall: $at" ;;
esac
ctl break "$WALL_B" "$AY" "$HZ" >/dev/null; wait_ticks 8
echo "  after the far wall under rope B went: wall $(block_state "$WALL_B" "$AY" "$HZ"), rope B $(block_state "$ROPE_B" "$AY" "$HZ"), foot $(block_state "$HFOOT" "$AY" "$HZ"), head $(block_state "$HHEAD" "$AY" "$HZ")" >&2
[ "$(block_of "$WALL_B" "$AY" "$HZ")" = "minecraft:air" ] \
    || fail "H8: the far wall did not break, so the rope pop is not tested"
[ "$(block_of "$ROPE_B" "$AY" "$HZ")" = "minecraft:air" ] \
    || fail "H8: rope B did not pop when its wall went (geometry, not the port)"
[ "$(block_of "$HFOOT" "$AY" "$HZ")" = "minecraft:air" ] \
    || fail "H8: the far rope pop left the hammock foot standing"
[ "$(block_of "$HHEAD" "$AY" "$HZ")" = "minecraft:air" ] \
    || fail "H8: the far rope pop left the hammock head standing"
dropped=0
for _ in 1 2 3 4; do
    dropped=$(hammock_floor)
    [ "$dropped" -ge 1 ] && break
    wait_ticks 10
done
[ "$dropped" -eq 1 ] \
    || fail "H8: the far rope pop dropped $dropped hammock item(s), expected exactly the head's 1"
echo "  the head's loot dropped after the far wall pop: $dropped x hammock" >&2
# The surviving rope's own shape update drops its claim, so a rope left
# standing never claims a hammock it no longer holds.
block_state "$ROPE_A" "$AY" "$HZ" | grep -q 'supporting=false' \
    || fail "H8: the surviving rope still claims support after the far pop ('$(block_state "$ROPE_A" "$AY" "$HZ")')"
echo "  the surviving rope dropped its supporting claim after the pop" >&2
# Differential: the same far wall break with no hammock drops only its rope.
ctl command "kill @e[type=item]" >/dev/null; wait_ticks 3
ctl setblock "$WALL_B" "$AY" "$HZ" minecraft:stone >/dev/null
ctl give comforts:rope_and_nail 1 >/dev/null; wait_ticks 3
ctl select comforts:rope_and_nail >/dev/null; wait_ticks 2
tp_to $((WALL_B - 2)) "$AY" "$HZ"
out=$(ctl interact "$WALL_B" "$AY" "$HZ" west 2>&1 || true); wait_ticks 5
[ "$(block_of "$ROPE_B" "$AY" "$HZ")" = "comforts:rope_and_nail" ] \
    || fail "H8: rope B did not re-mount for the control ($out)"
before_ropes=$(rope_floor); held_ropes=$(rope_count)
ctl select minecraft:stone_pickaxe >/dev/null; wait_ticks 2
tp_to $((WALL_B + 2)) "$AY" "$HZ"
ctl look-at-block "$WALL_B" "$AY" "$HZ" >/dev/null 2>&1 || true
ctl break "$WALL_B" "$AY" "$HZ" >/dev/null; wait_ticks 8
[ "$(block_of "$ROPE_B" "$AY" "$HZ")" = "minecraft:air" ] \
    || fail "H8: the control rope B did not pop when its wall went"
after_ropes=$(rope_floor)
[ "$(hammock_floor)" -eq 0 ] || fail "H8: the far wall pop with no hammock dropped a hammock"
rope_gained=$(wait_rope_gain "$before_ropes" "$held_ropes")
[ "$rope_gained" -gt 0 ] \
    || fail "H8: the control far rope pop yielded no rope (floor $before_ropes -> $(rope_floor), inventory $held_ropes -> $(rope_count)): the control is vacuous"
echo "  control: the far rope popped with no hammock and yielded a rope (floor $before_ropes -> $(rope_floor), inventory $held_ropes -> $(rope_count)), no hammock" >&2

echo "== H9: a rope placed into water is waterlogged; broken, it returns the water =="
# The 0.2.6 coverage row "rope waterlogged at placement, pickup" is partial (only
# the bucket fill is exercised). The rope rides minecraft:ladder, whose own
# placement sets WATERLOGGED from the fluid at the placement cell and whose
# removal puts the water source back; this leg proves both in game, with a dry
# cell as the differential (run first, so the later water cannot pollute it).
break_rope_at() { # break_rope_at <x> <y> <z>
    # The rope's declared box is a small nub at the wall (0.25 x 0.5 x 0.25), so
    # a cell-centre aim can pass above it and hit the wall behind. Keep the
    # crosshair asserted on the rope: a wrong target would make the "water came
    # back" / "rope dropped" checks pass for the wrong reason (the wall's pop).
    local x=$1 y=$2 z=$3 at pitch
    ctl look-at-block "$x" "$y" "$z" >/dev/null 2>&1 || true
    at=$(ctl looking-at 2>&1 || true)
    case "$at" in
        *rope_and_nail*) ;;
        *)
            # Stand-off column: eye AY+1.62, box centre AY+0.25, entry face
            # ~2.25 away -> pitch ~31 down; try a small fan before giving up.
            for pitch in 31 28 34 25; do
                ctl look 90 "$pitch" >/dev/null 2>&1 || true
                wait_ticks 1
                at=$(ctl looking-at 2>&1 || true)
                case "$at" in *rope_and_nail*) break ;; esac
            done
            ;;
    esac
    echo "  crosshair before breaking the rope at $x $y $z: $at" >&2
    case "$at" in
        *rope_and_nail*) ;;
        *) fail "the crosshair is not on the rope at $x $y $z: $at" ;;
    esac
    ctl break "$x" "$y" "$z" >/dev/null; wait_ticks 8
}
W9X=$((AX + 3)); W9Z=$((HZ + 7)); P9X=$((W9X + 1)); D9Z=$((W9Z + 2))
# A fluid's ctl block reply can carry the level in the id itself
# ('minecraft:water[level=0]' was measured here), so match the family, not one
# exact string.
is_water_cell() { # is_water_cell <x> <y> <z>
    case "$(block_state "$1" "$2" "$3")" in
        minecraft:water*) return 0 ;;
    esac
    return 1
}
ctl fill $((W9X - 1)) $((AY - 1)) $((W9Z - 1)) $((W9X + 4)) $((AY + 2)) $((W9Z + 3)) minecraft:air >/dev/null
ctl fill $((W9X - 1)) $((AY - 1)) $((W9Z - 1)) $((W9X + 4)) $((AY - 1)) $((W9Z + 3)) minecraft:stone >/dev/null
ctl setblock "$W9X" "$AY" "$W9Z" minecraft:stone >/dev/null
ctl setblock "$W9X" "$AY" "$D9Z" minecraft:stone >/dev/null
ctl command "clear @s" >/dev/null; wait_ticks 3
ctl give comforts:rope_and_nail 4 >/dev/null; wait_ticks 3
ctl select comforts:rope_and_nail >/dev/null; wait_ticks 2
# -- differential: a DRY cell --
ctl command "kill @e[type=item]" >/dev/null; wait_ticks 3
[ "$(block_of "$P9X" "$AY" "$D9Z")" = "minecraft:air" ] \
    || fail "H9: the dry placement cell is not air ('$(block_state "$P9X" "$AY" "$D9Z")')"
tp_to $((W9X + 3)) "$AY" "$D9Z"
ctl look-at-block "$W9X" "$AY" "$D9Z" >/dev/null 2>&1 || true
before_r=$(rope_count)
out=$(ctl interact "$W9X" "$AY" "$D9Z" east 2>&1 || true); wait_ticks 5
dry_state=$(block_state "$P9X" "$AY" "$D9Z")
echo "  dry placement: $out -> $dry_state" >&2
[ "$(block_of "$P9X" "$AY" "$D9Z")" = "comforts:rope_and_nail" ] \
    || fail "H9: the rope did not place in the dry cell ('$dry_state')"
printf '%s' "$dry_state" | grep -q 'waterlogged=false' \
    || fail "H9: the dry rope is not waterlogged=false ('$dry_state')"
after_r=$(rope_count)
[ "$after_r" -eq $((before_r - 1)) ] \
    || fail "H9: the dry placement consumed $((before_r - after_r)) ropes, expected 1"
held_b=$(rope_count)
break_rope_at "$P9X" "$AY" "$D9Z"
[ "$(block_of "$P9X" "$AY" "$D9Z")" = "minecraft:air" ] \
    || fail "H9: the broken dry rope left '$(block_state "$P9X" "$AY" "$D9Z")', expected air"
dry_drop=0
for _ in 1 2 3 4; do
    dry_drop=$(( $(rope_floor) + $(rope_count) - held_b ))
    [ "$dry_drop" -ge 1 ] && break
    wait_ticks 10
done
[ "$dry_drop" -eq 1 ] \
    || fail "H9: the dry rope break yielded $dry_drop rope item(s), expected 1"
echo "  dry rope: waterlogged=false; broken -> air, $dry_drop rope dropped" >&2
# -- the water cell: walls beside it, so the source can only flow east --
ctl setblock "$P9X" "$AY" $((W9Z - 1)) minecraft:stone >/dev/null
ctl setblock "$P9X" "$AY" $((W9Z + 1)) minecraft:stone >/dev/null
ctl command "kill @e[type=item]" >/dev/null; wait_ticks 3
tp_to $((W9X + 3)) "$AY" "$W9Z"
ctl look-at-block "$W9X" "$AY" "$W9Z" >/dev/null 2>&1 || true
ctl setblock "$P9X" "$AY" "$W9Z" minecraft:water >/dev/null
water_ok=0
for _ in 1 2 3 4 5; do
    is_water_cell "$P9X" "$AY" "$W9Z" && { water_ok=1; break; }
    wait_ticks 2
done
[ "$water_ok" = 1 ] \
    || fail "H9: the water cell did not fill ('$(block_state "$P9X" "$AY" "$W9Z")')"
before_r=$(rope_count)
out=$(ctl interact "$W9X" "$AY" "$W9Z" east 2>&1 || true); wait_ticks 5
wet_state=$(block_state "$P9X" "$AY" "$W9Z")
echo "  water placement: $out -> $wet_state" >&2
[ "$(block_of "$P9X" "$AY" "$W9Z")" = "comforts:rope_and_nail" ] \
    || fail "H9: the rope did not place into the water cell ('$wet_state')"
want=true
[ "$SELFTEST" = waterlogged-placement ] && want=false
if ! printf '%s' "$wet_state" | grep -q "waterlogged=$want"; then
    if [ "$SELFTEST" = waterlogged-placement ]; then
        fail "H9: SELFTEST expected waterlogged=$want after placing into water, found '$wet_state' (selftest: must fail)"
    fi
    fail "H9: the rope placed into water is not waterlogged=true ('$wet_state')"
fi
after_r=$(rope_count)
[ "$after_r" -eq $((before_r - 1)) ] \
    || fail "H9: the water placement consumed $((before_r - after_r)) ropes, expected 1"
echo "  placed into water: waterlogged=$want, one rope consumed ($before_r -> $after_r)" >&2
# Pickup: breaking the waterlogged rope must put its water source back and
# drop exactly one rope.
tp_to $((W9X + 3)) "$AY" "$W9Z"
held_b=$(rope_count)
break_rope_at "$P9X" "$AY" "$W9Z"
back_ok=0
for _ in 1 2 3 4 5 6; do
    is_water_cell "$P9X" "$AY" "$W9Z" && { back_ok=1; break; }
    wait_ticks 5
done
wet_after=$(block_state "$P9X" "$AY" "$W9Z")
echo "  after breaking the waterlogged rope: $wet_after" >&2
[ "$back_ok" = 1 ] \
    || fail "H9: breaking the waterlogged rope left '$wet_after', expected minecraft:water"
wet_drop=0
wet_floor_before=$(rope_floor)
for _ in 1 2 3 4 5 6 7 8; do
    wet_drop=$(( $(rope_floor) + $(rope_count) - held_b ))
    [ "$wet_drop" -ge 1 ] && break
    wait_ticks 10
done
[ "$wet_drop" -eq 1 ] \
    || fail "H9: the waterlogged rope break yielded $wet_drop rope item(s), expected 1 (floor $wet_floor_before -> $(rope_floor), inventory $held_b -> $(rope_count))"
echo "  waterlogged rope broken: minecraft:water back, $wet_drop rope dropped" >&2
ctl setblock "$P9X" "$AY" "$W9Z" minecraft:air >/dev/null

echo "== H11: hammock placement refusals (missing partner / no space) and the control =="
# The 0.2.3 coverage row "refusals: no rope / missing partner / no space" is
# partial: only the plain-stone no-rope click was in game; the other two were
# unit-covered. This leg proves both in game against a valid placement control,
# from the parsed `ctl interact` reply (changed / inventory_change / clicked
# state) and upstream's own actionbar text, keeping the stack on BOTH sides.
ctl command "clear @s" >/dev/null; wait_ticks 3
ctl command "kill @e[type=item]" >/dev/null; wait_ticks 3
for cx in "$WALL_A" "$ROPE_A" "$HFOOT" "$HHEAD" "$ROPE_B" "$WALL_B"; do
    ctl setblock "$cx" "$AY" "$HZ" minecraft:air >/dev/null
done
ctl setblock "$WALL_A" "$AY" "$HZ" minecraft:stone >/dev/null
# The rope MOUNT (a wall-face placement) is H's and H7's assertion; this family
# is the hammock refusal, so the one rope is placed deterministically by
# command instead of an aim-dependent click (run 50295394904 failed the mount,
# not the refusal).
ctl command "setblock $ROPE_A $AY $HZ comforts:rope_and_nail[facing=east]" >/dev/null
ctl give comforts:white_hammock_bed 2 >/dev/null
wait_ticks 4
[ "$(block_of "$ROPE_A" "$AY" "$HZ")" = "comforts:rope_and_nail" ] \
    || fail "H11: rope A did not read back as a rope ('$(block_state "$ROPE_A" "$AY" "$HZ")')"
block_state "$ROPE_A" "$AY" "$HZ" | grep -q 'facing=east' \
    || fail "H11: rope A does not face east ('$(block_state "$ROPE_A" "$AY" "$HZ")')"
srv_item_count() { # srv_item_count <item id>: the server's count, via a `clear … 0` that removes nothing
    local out n
    out=$(ctl command "clear @s $1 0" 2>&1 || true)
    n=$(printf '%s' "$out" | grep -o 'Found [0-9]\+' | grep -o '[0-9]\+' | head -1)
    printf '%s' "${n:-0}"
}
read_actionbar() { # the latest actionbar text, polled briefly
    local bar="" _
    for _ in 1 2 3 4; do
        bar=$(ctl messages 5 2>/dev/null | jq -r '.actionbar // ""' || true)
        [ -n "$bar" ] && break
        wait_ticks 2
    done
    printf '%s' "$bar"
}
assert_clean_refusal() { # assert_clean_refusal <label> <reply> <clicked block id>
    local label=$1 reply=$2 clicked=$3
    printf '%s' "$reply" | jq -e --arg id "$clicked" \
        '.ok == true and .changed == false and (.inventory_change == {})
         and (.block.block == $id) and (.block.state == .block_before)' >/dev/null \
        || fail "$label: not a clean refusal (want clicked $clicked, ok=true, changed=false, no inventory change, state unchanged): $reply"
}
MISSING_ROPE_TXT="There must also be a rope and nail on the other end to hang the hammock"
NO_SPACE_TXT="There is not enough space to fit the hammock"
HAM=comforts:white_hammock_bed
# -- one rope mounted, no partner: the hammock click is refused --
ctl select "$HAM" >/dev/null; wait_ticks 2
tp_to "$ROPE_A" "$AY" $((HZ - 2))
ctl look-at-block "$ROPE_A" "$AY" "$HZ" >/dev/null 2>&1 || true
echo "  H11 crosshair on rope A: $(ctl looking-at 2>&1 | head -c 200)" >&2
before_c=$(hammock_count); before_s=$(srv_item_count "$HAM")
out=$(ctl interact "$ROPE_A" "$AY" "$HZ" 2>&1 || true); wait_ticks 5
bar=$(read_actionbar)
echo "  missing partner: $out; actionbar '$bar'" >&2
assert_clean_refusal "H11 missing partner" "$out" comforts:rope_and_nail
[ "$(block_of "$HFOOT" "$AY" "$HZ")" = "minecraft:air" ] \
    || fail "H11: the missing-partner click placed a hammock foot at $HFOOT $AY $HZ"
[ "$(block_of "$HHEAD" "$AY" "$HZ")" = "minecraft:air" ] \
    || fail "H11: the missing-partner click placed a hammock head at $HHEAD $AY $HZ"
[ "$(block_of "$ROPE_B" "$AY" "$HZ")" = "minecraft:air" ] \
    || fail "H11: a partner rope appeared from the missing-partner click"
[ "$(hammock_count)" -eq "$before_c" ] \
    || fail "H11: the missing-partner click consumed a hammock on the client ($before_c -> $(hammock_count))"
[ "$(srv_item_count "$HAM")" -eq "$before_s" ] \
    || fail "H11: the missing-partner click consumed a hammock on the server ($before_s -> $(srv_item_count "$HAM"))"
[ "$bar" = "$MISSING_ROPE_TXT" ] \
    || fail "H11: the missing-partner actionbar is '$bar', expected '$MISSING_ROPE_TXT'"
echo "  missing partner refused: no block, stack kept (client $before_c, server $before_s), actionbar quoted" >&2
if [ "$SELFTEST" = hammock-refusal ]; then
    # Inverted expectation: the refusal above must be what makes this leg fail.
    if printf '%s' "$out" | jq -e '.changed == false and (.inventory_change == {})' >/dev/null; then
        fail "H11: SELFTEST expected the missing-partner click to hang a hammock, it was refused (selftest: must fail)"
    fi
fi
# -- the partner rope stands but the head cell is stone: no space --
ctl setblock "$WALL_B" "$AY" "$HZ" minecraft:stone >/dev/null
ctl command "setblock $ROPE_B $AY $HZ comforts:rope_and_nail[facing=west]" >/dev/null
wait_ticks 3
[ "$(block_of "$ROPE_B" "$AY" "$HZ")" = "comforts:rope_and_nail" ] \
    || fail "H11: the partner rope did not read back ('$(block_state "$ROPE_B" "$AY" "$HZ")')"
block_state "$ROPE_B" "$AY" "$HZ" | grep -q 'facing=west' \
    || fail "H11: the partner rope does not face west ('$(block_state "$ROPE_B" "$AY" "$HZ")')"
ctl setblock "$HHEAD" "$AY" "$HZ" minecraft:stone >/dev/null
wait_ticks 3
tp_to "$ROPE_A" "$AY" $((HZ - 2))
ctl look-at-block "$ROPE_A" "$AY" "$HZ" >/dev/null 2>&1 || true
ctl select "$HAM" >/dev/null; wait_ticks 2
before_c=$(hammock_count); before_s=$(srv_item_count "$HAM")
out=$(ctl interact "$ROPE_A" "$AY" "$HZ" 2>&1 || true); wait_ticks 5
bar=$(read_actionbar)
echo "  head cell obstructed: $out; actionbar '$bar'" >&2
assert_clean_refusal "H11 no space (head)" "$out" comforts:rope_and_nail
[ "$(block_of "$HFOOT" "$AY" "$HZ")" = "minecraft:air" ] \
    || fail "H11: the head-obstructed click placed a hammock foot"
[ "$(block_of "$HHEAD" "$AY" "$HZ")" = "minecraft:stone" ] \
    || fail "H11: the head-obstructed click changed the head cell"
[ "$(hammock_count)" -eq "$before_c" ] \
    || fail "H11: the head-obstructed click consumed a hammock on the client"
[ "$(srv_item_count "$HAM")" -eq "$before_s" ] \
    || fail "H11: the head-obstructed click consumed a hammock on the server"
[ "$bar" = "$NO_SPACE_TXT" ] \
    || fail "H11: the no-space actionbar is '$bar', expected '$NO_SPACE_TXT'"
echo "  no space refused (head cell stone): no block, stack kept, actionbar quoted" >&2
# -- the foot cell obstructed: the other branch of the same check --
ctl setblock "$HHEAD" "$AY" "$HZ" minecraft:air >/dev/null
ctl setblock "$HFOOT" "$AY" "$HZ" minecraft:stone >/dev/null
wait_ticks 3
ctl look-at-block "$ROPE_A" "$AY" "$HZ" >/dev/null 2>&1 || true
before_c=$(hammock_count); before_s=$(srv_item_count "$HAM")
out=$(ctl interact "$ROPE_A" "$AY" "$HZ" 2>&1 || true); wait_ticks 5
bar=$(read_actionbar)
echo "  foot cell obstructed: $out; actionbar '$bar'" >&2
assert_clean_refusal "H11 no space (foot)" "$out" comforts:rope_and_nail
[ "$(block_of "$HHEAD" "$AY" "$HZ")" = "minecraft:air" ] \
    || fail "H11: the foot-obstructed click placed a hammock head"
[ "$(block_of "$HFOOT" "$AY" "$HZ")" = "minecraft:stone" ] \
    || fail "H11: the foot-obstructed click changed the foot cell"
[ "$(hammock_count)" -eq "$before_c" ] \
    || fail "H11: the foot-obstructed click consumed a hammock on the client"
[ "$(srv_item_count "$HAM")" -eq "$before_s" ] \
    || fail "H11: the foot-obstructed click consumed a hammock on the server"
[ "$bar" = "$NO_SPACE_TXT" ] \
    || fail "H11: the foot-obstructed actionbar is '$bar', expected '$NO_SPACE_TXT'"
echo "  no space refused (foot cell stone): no block, stack kept, actionbar quoted" >&2
# -- the control: the same partnered pair with both cells cleared hangs it --
ctl setblock "$HFOOT" "$AY" "$HZ" minecraft:air >/dev/null
wait_ticks 3
ctl look-at-block "$ROPE_A" "$AY" "$HZ" >/dev/null 2>&1 || true
before_c=$(hammock_count); before_s=$(srv_item_count "$HAM")
out=$(ctl interact "$ROPE_A" "$AY" "$HZ" 2>&1 || true); wait_ticks 8
echo "  control (both cells clear): $out -> foot $(block_state "$HFOOT" "$AY" "$HZ"), head $(block_state "$HHEAD" "$AY" "$HZ")" >&2
# The reply is read two ticks after the click, before the server's rope-state
# write can reach the client (the halves read placed because the client
# predicts them); the control asserts the settled world instead.
[ "$(block_of "$HFOOT" "$AY" "$HZ")" = "$HAM" ] || fail "H11: the control placed no foot"
[ "$(block_of "$HHEAD" "$AY" "$HZ")" = "$HAM" ] || fail "H11: the control placed no head"
after_c=$(hammock_count)
[ "$after_c" -eq $((before_c - 1)) ] \
    || fail "H11: the control consumed $((before_c - after_c)) hammocks on the client, expected 1"
after_s=$(srv_item_count "$HAM")
[ "$after_s" -eq $((before_s - 1)) ] \
    || fail "H11: the control consumed $((before_s - after_s)) hammocks on the server, expected 1"
for rope in "$ROPE_A" "$ROPE_B"; do
    claimed=0
    for _ in 1 2 3 4 5; do
        if block_state "$rope" "$AY" "$HZ" | grep -q 'supporting=true'; then claimed=1; break; fi
        wait_ticks 2
    done
    [ "$claimed" = 1 ] \
        || fail "H11: the control did not claim the rope at $rope ('$(block_state "$rope" "$AY" "$HZ")')"
done
echo "  control: the same pair with clear cells hung the hammock, one consumed ($before_c -> $after_c), both ropes claimed" >&2

echo "== D10: the phantom-rest restore (time_since_rest) =="
# The coverage row "sleepingBagsStopPhantoms=false ... the e2e does not
# exercise it: the phantom timer is not observable through horizon-ctl"
# executed: the `tsr` objective (created with `slp` above) mirrors the pin's
# own counter, which a sleep resets. With the default true vanilla's reset
# stands (the wake reads well below the pre-sleep value); with the key false
# the port puts the pre-sleep value back, so the wake reads at or above it -
# and not ~100 above it, which would be the old +DEEP_SLEEP_TICKS overshoot.
# SELFTEST=phantom-rest inverts the false expectation and must fail.
write_config
wait_ticks 200
# A clean strip the earlier phases cannot have filled (their beds sit elsewhere
# at this row): the bed, and the cell the click stands in, are deterministic.
ctl fill $((AX - 8)) "$AY" $((AZ + 6)) $((AX + 8)) "$AY" $((AZ + 10)) minecraft:air >/dev/null
# A clean spot the earlier phases do not use; the bed's head direction follows
# the placement facing, so head_near reads it back.
place_bed comforts:sleeping_bed $((AX + 7)) $((AZ + 9))
d10_head=$(head_near $((AX + 7)) "$AY" $((AZ + 9))) \
    || fail "the D10 bag has no head beside its foot at $((AX + 7)) $AY $((AZ + 9))"
[ "$(block_of $d10_head)" = "comforts:sleeping_bed" ] && [ "$(part_of $d10_head)" = "head" ] \
    || fail "the D10 bag head is not at $d10_head (state '$(block_state $d10_head)')"
# The H11 control left a hammock item selected; a hammock-item click on a bag
# is refused by the placement hook and would cancel the sleep.
ctl give minecraft:stick 1 >/dev/null; wait_ticks 3
ctl select minecraft:stick >/dev/null; wait_ticks 2

echo "  -- the default sleepingBagsStopPhantoms=true: vanilla's reset stands --" >&2
ctl command "time set 18000"
wait_ticks 5
before=$(wait_tsr_over 300) \
    || fail "D10: time_since_rest stayed at $before (not over 300): the counter is not observable"
echo "  before the default bag night: time_since_rest $before" >&2
before_dt=$(day_time)
click_bag_head "$d10_head" "phantom-rest: the default (true) bag night"
[ "$(sleeping_pos)" != "null" ] || fail "the D10 bag did not sleep at night under the default config"
wait_for_morning "phantom-rest true" "$before_dt"
after=$(tsr_get)
echo "  sleepingBagsStopPhantoms=true: time_since_rest $before -> $after" >&2
[ "$after" -lt "$before" ] \
    || fail "D10: sleepingBagsStopPhantoms=true did not keep vanilla's reset ($before -> $after)"

echo "  -- sleepingBagsStopPhantoms=false puts the pre-sleep value back --" >&2
write_config 'sleepingBagsStopPhantoms = false'
wait_ticks 200
ctl command "time set 18000"
wait_ticks 5
before=$(wait_tsr_over 300) \
    || fail "D10: time_since_rest stayed at $before (not over 300): the counter is not observable"
echo "  before the false bag night: time_since_rest $before" >&2
before_dt=$(day_time)
click_bag_head "$d10_head" "phantom-rest: sleepingBagsStopPhantoms=false bag night"
[ "$(sleeping_pos)" != "null" ] || fail "the D10 bag did not sleep at night with stopPhantoms=false"
wait_for_morning "phantom-rest false" "$before_dt"
after=$(tsr_get)
delta=$((after - before))
echo "  sleepingBagsStopPhantoms=false: time_since_rest $before -> $after (delta $delta)" >&2
SHOT_DIR=${SHOT_DIR:-$EVIDENCE/shots}
mkdir -p "$SHOT_DIR"
ctl command "scoreboard objectives setdisplay sidebar tsr" >/dev/null 2>&1 || true
wait_ticks 2
if ! ctl screenshot "$SHOT_DIR/phantom_rest.png" >/dev/null 2>&1; then
    echo "  screenshot failed (no frame); continuing on parsed assertions only" >&2
else
    echo "  screenshot: $SHOT_DIR/phantom_rest.png" >&2
fi
ctl command "scoreboard objectives setdisplay sidebar" >/dev/null 2>&1 || true
if [ "$SELFTEST" = phantom-rest ]; then
    [ "$after" -lt "$before" ] \
        || fail "D10: SELFTEST expected the restore not to put the phantom timer back, it did ($before -> $after) (selftest: must fail)"
else
    [ "$after" -ge "$before" ] \
        || fail "D10: sleepingBagsStopPhantoms=false did not put the phantom timer back ($before -> $after)"
    [ "$delta" -lt 90 ] \
        || fail "D10: the restore overshot the pre-sleep value by $delta ticks (the counter is put back, not +100)"
fi

echo "  -- hammocksStopPhantoms=false does the same for the H11 control hammock --" >&2
[ "$(block_of "$HHEAD" "$AY" "$HZ")" = "$HAM" ] \
    || fail "D10: the H11 control hammock is gone from $HHEAD $AY $HZ ('$(block_state "$HHEAD" "$AY" "$HZ")')"
write_config 'hammocksStopPhantoms = false'
wait_ticks 200
ctl command "time set 6000"
wait_ticks 5
before=$(wait_tsr_over 300) \
    || fail "D10: time_since_rest stayed at $before (not over 300): the counter is not observable"
echo "  before the hammock noon sleep: time_since_rest $before" >&2
# Clear the column the click stands in (H's own noon sleep stood there, but
# later phases may have left something at this row).
ctl fill "$HFOOT" "$AY" $((HZ - 2)) "$HHEAD" "$AY" $((HZ - 2)) minecraft:air >/dev/null
tp_to "$HHEAD" "$AY" $((HZ - 2))
ctl look-at-block "$HHEAD" "$AY" "$HZ" >/dev/null 2>&1 || true
ctl interact "$HHEAD" "$AY" "$HZ" >/dev/null; wait_ticks 10
[ "$(sleeping_pos)" != "null" ] \
    || fail "the hammock did not put the player to sleep at noon with hammocksStopPhantoms=false (sleeping=$(sleeping_pos), actionbar '$(ctl messages 5 | jq -r '.actionbar // ""')')"
finish_sleep "phantom-rest hammock"
after=$(tsr_get)
delta=$((after - before))
echo "  hammocksStopPhantoms=false: time_since_rest $before -> $after (delta $delta)" >&2
[ "$after" -ge "$before" ] \
    || fail "D10: hammocksStopPhantoms=false did not put the phantom timer back ($before -> $after)"
[ "$delta" -lt 90 ] \
    || fail "D10: the hammock restore overshot the pre-sleep value by $delta ticks (the counter is put back, not +100)"

echo "  -- hammocksStopPhantoms=true (the default) keeps vanilla's reset for the hammock --" >&2
write_config
wait_ticks 200
# A fresh unoccupied pair at the H11 cells: the false-arm sleep may leave
# `occupied` set (H14 re-places for the same reason).
ctl setblock "$HFOOT" "$AY" "$HZ" "comforts:white_hammock_bed[facing=east,occupied=false,part=foot]" >/dev/null
ctl setblock "$HHEAD" "$AY" "$HZ" "comforts:white_hammock_bed[facing=east,occupied=false,part=head]" >/dev/null
wait_ticks 3
ctl command "time set 6000"
wait_ticks 5
before=$(wait_tsr_over 300) \
    || fail "D10: time_since_rest stayed at $before (not over 300): the counter is not observable"
echo "  before the default hammock noon sleep: time_since_rest $before" >&2
ctl fill "$HFOOT" "$AY" $((HZ - 2)) "$HHEAD" "$AY" $((HZ - 2)) minecraft:air >/dev/null
tp_to "$HHEAD" "$AY" $((HZ - 2))
ctl look-at-block "$HHEAD" "$AY" "$HZ" >/dev/null 2>&1 || true
ctl interact "$HHEAD" "$AY" "$HZ" >/dev/null; wait_ticks 10
[ "$(sleeping_pos)" != "null" ] \
    || fail "the hammock did not put the player to sleep at noon with the default hammocksStopPhantoms (sleeping=$(sleeping_pos), actionbar '$(ctl messages 5 | jq -r '.actionbar // ""')')"
finish_sleep "phantom-default hammock"
after=$(tsr_get)
echo "  hammocksStopPhantoms=true (default): time_since_rest $before -> $after" >&2
if [ "$SELFTEST" = hammock-phantom-default ]; then
    # Inverted expectation: on a correct world the default keeps vanilla's
    # reset (after < before), so this leg must fail to prove the drop can fail.
    [ "$after" -ge "$before" ] \
        || fail "D10: SELFTEST expected the default hammock sleep to keep the phantom timer, it dropped ($before -> $after) (selftest: must fail)"
else
    [ "$after" -lt "$before" ] \
        || fail "D10: hammocksStopPhantoms=true did not keep vanilla's reset ($before -> $after)"
fi

echo "== D11: an early wake (before deep sleep) restores the phantom timer even when the bed is removed =="
# D10 proved the restore at deep sleep and at a normal morning wake; the
# early-wake path (`player_bed_leave`'s leave_delta, before 100 ticks) was
# never exercised. The pin wakes a sleeper whose bed disappeared
# (`tick_sleep`: bed_gone -> `wake_up`) and names the head position, which is
# air by then - so the restore must not sit behind the bag's own block check.
# SELFTEST=early-wake inverts the restore expectation and must fail.
write_config 'sleepingBagsStopPhantoms = false'
wait_ticks 200
# The same clean strip and click column as D10 (its own bag is cleared first).
ctl fill $((AX - 8)) "$AY" $((AZ + 6)) $((AX + 8)) "$AY" $((AZ + 10)) minecraft:air >/dev/null
place_bed comforts:sleeping_bed $((AX + 7)) $((AZ + 9))
d11_head=$(head_near $((AX + 7)) "$AY" $((AZ + 9))) \
    || fail "the D11 bag has no head beside its foot at $((AX + 7)) $AY $((AZ + 9))"
[ "$(block_of $d11_head)" = "comforts:sleeping_bed" ] && [ "$(part_of $d11_head)" = "head" ] \
    || fail "the D11 bag head is not at $d11_head (state '$(block_state $d11_head)')"
ctl give minecraft:stick 1 >/dev/null; wait_ticks 3
ctl select minecraft:stick >/dev/null; wait_ticks 2
ctl command "time set 18000"
wait_ticks 5
before=$(wait_tsr_over 300) \
    || fail "D11: time_since_rest stayed at $before (not over 300): the counter is not observable"
echo "  before the early-wake sleep: time_since_rest $before" >&2
click_bag_head "$d11_head" "early wake: the bag sleeps"
[ "$(sleeping_pos)" != "null" ] || fail "the D11 bag did not sleep at night with stopPhantoms=false"
# Wake before the deep-sleep moment (100 ticks): remove the head.
wait_ticks 15
ctl setblock "$d11_head" minecraft:air >/dev/null
for i in $(seq 1 20); do
    wait_ticks 5
    [ "$(sleeping_pos)" = "null" ] && break
done
[ "$(sleeping_pos)" = "null" ] \
    || fail "D11: the sleeper did not wake after its bag's head was removed (sleeping=$(sleeping_pos))"
echo "  the bed is gone (head at $d11_head reads '$(block_of $d11_head)') and the sleeper woke" >&2
after=$(tsr_get)
delta=$((after - before))
echo "  early wake: time_since_rest $before -> $after (delta $delta)" >&2
SHOT_DIR=${SHOT_DIR:-$EVIDENCE/shots}
mkdir -p "$SHOT_DIR"
ctl command "scoreboard objectives setdisplay sidebar tsr" >/dev/null 2>&1 || true
wait_ticks 2
if ! ctl screenshot "$SHOT_DIR/early_wake.png" >/dev/null 2>&1; then
    echo "  screenshot failed (no frame); continuing on parsed assertions only" >&2
else
    echo "  screenshot: $SHOT_DIR/early_wake.png" >&2
fi
ctl command "scoreboard objectives setdisplay sidebar" >/dev/null 2>&1 || true
if [ "$SELFTEST" = early-wake ]; then
    # Inverted expectation: a correct world restores the timer, so requiring
    # the reset makes this leg fail and proves the restore assertion can fail.
    [ "$after" -lt "$before" ] \
        || fail "D11: SELFTEST expected the early wake not to restore the phantom timer, it did ($before -> $after) (selftest: must fail)"
else
    [ "$after" -ge "$before" ] \
        || fail "D11: the early wake lost the phantom restore ($before -> $after); the bed-gone leave skips it"
    [ "$delta" -lt 90 ] \
        || fail "D11: the early-wake restore overshot the pre-sleep value by $delta ticks"
fi
write_config
wait_ticks 200

echo "  -- sleepingBagsStopPhantoms=true (the default) keeps vanilla's reset on the same early wake --" >&2
# The differential of the false arm above: the same early wake with the
# default config must keep vanilla's reset (the counter drops), so the restore
# proved above is the config and not the wake path itself.
ctl fill $((AX - 8)) "$AY" $((AZ + 6)) $((AX + 8)) "$AY" $((AZ + 10)) minecraft:air >/dev/null
place_bed comforts:sleeping_bed $((AX + 7)) $((AZ + 9))
d11d_head=$(head_near $((AX + 7)) "$AY" $((AZ + 9))) \
    || fail "the D11 default bag has no head beside its foot at $((AX + 7)) $AY $((AZ + 9))"
[ "$(block_of $d11d_head)" = "comforts:sleeping_bed" ] && [ "$(part_of $d11d_head)" = "head" ] \
    || fail "the D11 default bag head is not at $d11d_head (state '$(block_state $d11d_head)')"
ctl give minecraft:stick 1 >/dev/null; wait_ticks 3
ctl select minecraft:stick >/dev/null; wait_ticks 2
ctl command "time set 18000"
wait_ticks 5
before=$(wait_tsr_over 300) \
    || fail "D11 default: time_since_rest stayed at $before (not over 300): the counter is not observable"
echo "  before the default early-wake sleep: time_since_rest $before" >&2
click_bag_head "$d11d_head" "early wake default: the bag sleeps"
[ "$(sleeping_pos)" != "null" ] || fail "the D11 default bag did not sleep at night"
# Wake before the deep-sleep moment (100 ticks): remove the head.
wait_ticks 15
ctl setblock "$d11d_head" minecraft:air >/dev/null
for i in $(seq 1 20); do
    wait_ticks 5
    [ "$(sleeping_pos)" = "null" ] && break
done
[ "$(sleeping_pos)" = "null" ] \
    || fail "D11 default: the sleeper did not wake after its bag's head was removed (sleeping=$(sleeping_pos))"
echo "  the default bag's bed is gone (head at $d11d_head reads '$(block_of $d11d_head)') and the sleeper woke" >&2
after=$(tsr_get)
echo "  early wake (default): time_since_rest $before -> $after" >&2
SHOT_DIR=${SHOT_DIR:-$EVIDENCE/shots}
mkdir -p "$SHOT_DIR"
ctl command "scoreboard objectives setdisplay sidebar tsr" >/dev/null 2>&1 || true
wait_ticks 2
if ! ctl screenshot "$SHOT_DIR/early_wake_default.png" >/dev/null 2>&1; then
    echo "  screenshot failed (no frame); continuing on parsed assertions only" >&2
else
    echo "  screenshot: $SHOT_DIR/early_wake_default.png" >&2
fi
ctl command "scoreboard objectives setdisplay sidebar" >/dev/null 2>&1 || true
if [ "$SELFTEST" = early-wake-default ]; then
    # Inverted expectation: the default keeps vanilla's reset (after < before),
    # so requiring the timer to survive makes this leg fail and proves the drop
    # assertion can fail.
    [ "$after" -ge "$before" ] \
        || fail "D11: SELFTEST expected the default early wake to keep the phantom timer, it dropped ($before -> $after) (selftest: must fail)"
else
    [ "$after" -lt "$before" ] \
        || fail "D11: sleepingBagsStopPhantoms=true (default) did not keep vanilla's reset on the early wake ($before -> $after)"
fi

echo "== D12: the early-wake phantom restore for a hammock (hammocksStopPhantoms=false) =="
# D11 proved the early wake for a sleeping bag; D10's hammock arms were a deep
# sleep and a completed sleep. The hammock reads its own stop-phantoms key at
# enter (`hammocks_stop_phantoms`) and the leave restore is shared, so an early
# hammock wake must put the timer back too.
# SELFTEST=hammock-early-wake inverts the restore expectation and must fail.
write_config 'hammocksStopPhantoms = false'
wait_ticks 200
# A fresh unoccupied pair at the H11 cells: the D10/H14 sleeps may leave
# `occupied` set on the old halves.
ctl setblock "$HFOOT" "$AY" "$HZ" "comforts:white_hammock_bed[facing=east,occupied=false,part=foot]" >/dev/null
ctl setblock "$HHEAD" "$AY" "$HZ" "comforts:white_hammock_bed[facing=east,occupied=false,part=head]" >/dev/null
wait_ticks 3
[ "$(block_of "$HHEAD" "$AY" "$HZ")" = "$HAM" ] \
    || fail "D12: the hammock pair did not read back (head '$(block_state "$HHEAD" "$AY" "$HZ")')"
# A hammock item in hand would be refused by its placement hook and cancel the sleep.
ctl give minecraft:stick 1 >/dev/null; wait_ticks 3
ctl select minecraft:stick >/dev/null; wait_ticks 2
ctl command "time set 6000"
wait_ticks 5
before=$(wait_tsr_over 300) \
    || fail "D12: time_since_rest stayed at $before (not over 300): the counter is not observable"
echo "  before the hammock early-wake sleep: time_since_rest $before" >&2
ctl fill "$HFOOT" "$AY" $((HZ - 2)) "$HHEAD" "$AY" $((HZ - 2)) minecraft:air >/dev/null
tp_to "$HHEAD" "$AY" $((HZ - 2))
ctl look-at-block "$HHEAD" "$AY" "$HZ" >/dev/null 2>&1 || true
ctl interact "$HHEAD" "$AY" "$HZ" >/dev/null; wait_ticks 10
[ "$(sleeping_pos)" != "null" ] \
    || fail "D12: the hammock did not sleep at noon with hammocksStopPhantoms=false (sleeping=$(sleeping_pos), actionbar '$(ctl messages 5 | jq -r '.actionbar // ""')')"
echo "  hammock asleep at $(sleeping_pos) (head $HHEAD)" >&2
# Wake before the deep-sleep moment (100 ticks): remove the head.
wait_ticks 15
ctl setblock "$HHEAD" "$AY" "$HZ" minecraft:air >/dev/null
for i in $(seq 1 20); do
    wait_ticks 5
    [ "$(sleeping_pos)" = "null" ] && break
done
[ "$(sleeping_pos)" = "null" ] \
    || fail "D12: the sleeper did not wake after the hammock head was removed (sleeping=$(sleeping_pos))"
echo "  the hammock head is gone (reads '$(block_of "$HHEAD" "$AY" "$HZ")') and the sleeper woke" >&2
after=$(tsr_get)
delta=$((after - before))
echo "  hammock early wake: time_since_rest $before -> $after (delta $delta)" >&2
SHOT_DIR=${SHOT_DIR:-$EVIDENCE/shots}
mkdir -p "$SHOT_DIR"
ctl command "scoreboard objectives setdisplay sidebar tsr" >/dev/null 2>&1 || true
wait_ticks 2
if ! ctl screenshot "$SHOT_DIR/hammock_early_wake.png" >/dev/null 2>&1; then
    echo "  screenshot failed (no frame); continuing on parsed assertions only" >&2
else
    echo "  screenshot: $SHOT_DIR/hammock_early_wake.png" >&2
fi
ctl command "scoreboard objectives setdisplay sidebar" >/dev/null 2>&1 || true
if [ "$SELFTEST" = hammock-early-wake ]; then
    # Inverted expectation: a correct world restores the timer, so requiring
    # the reset makes this leg fail and proves the restore assertion can fail.
    [ "$after" -lt "$before" ] \
        || fail "D12: SELFTEST expected the hammock early wake not to restore the phantom timer, it did ($before -> $after) (selftest: must fail)"
else
    [ "$after" -ge "$before" ] \
        || fail "D12: the hammock early wake lost the phantom restore ($before -> $after); the leave restore must not be the bag's arm"
    [ "$delta" -lt 90 ] \
        || fail "D12: the hammock early-wake restore overshot the pre-sleep value by $delta ticks"
fi
write_config
wait_ticks 200

echo "  -- hammocksStopPhantoms=true (the default) keeps vanilla's reset on the same early wake --" >&2
# The differential of the false arm above: the same early wake with the
# default config must keep vanilla's reset (the counter drops), so the restore
# proved above is the config and not the wake path itself.
ctl setblock "$HFOOT" "$AY" "$HZ" "comforts:white_hammock_bed[facing=east,occupied=false,part=foot]" >/dev/null
ctl setblock "$HHEAD" "$AY" "$HZ" "comforts:white_hammock_bed[facing=east,occupied=false,part=head]" >/dev/null
wait_ticks 3
[ "$(block_of "$HHEAD" "$AY" "$HZ")" = "$HAM" ] \
    || fail "D12 default: the hammock pair did not read back (head '$(block_state "$HHEAD" "$AY" "$HZ")')"
ctl give minecraft:stick 1 >/dev/null; wait_ticks 3
ctl select minecraft:stick >/dev/null; wait_ticks 2
ctl command "time set 6000"
wait_ticks 5
before=$(wait_tsr_over 300) \
    || fail "D12 default: time_since_rest stayed at $before (not over 300): the counter is not observable"
echo "  before the default hammock early-wake sleep: time_since_rest $before" >&2
ctl fill "$HFOOT" "$AY" $((HZ - 2)) "$HHEAD" "$AY" $((HZ - 2)) minecraft:air >/dev/null
tp_to "$HHEAD" "$AY" $((HZ - 2))
ctl look-at-block "$HHEAD" "$AY" "$HZ" >/dev/null 2>&1 || true
ctl interact "$HHEAD" "$AY" "$HZ" >/dev/null; wait_ticks 10
[ "$(sleeping_pos)" != "null" ] \
    || fail "D12 default: the hammock did not sleep at noon with the default hammocksStopPhantoms (sleeping=$(sleeping_pos), actionbar '$(ctl messages 5 | jq -r '.actionbar // ""')')"
echo "  hammock asleep at $(sleeping_pos) (head $HHEAD)" >&2
# Wake before the deep-sleep moment (100 ticks): remove the head.
wait_ticks 15
ctl setblock "$HHEAD" "$AY" "$HZ" minecraft:air >/dev/null
for i in $(seq 1 20); do
    wait_ticks 5
    [ "$(sleeping_pos)" = "null" ] && break
done
[ "$(sleeping_pos)" = "null" ] \
    || fail "D12 default: the sleeper did not wake after the hammock head was removed (sleeping=$(sleeping_pos))"
echo "  the hammock head is gone (reads '$(block_of "$HHEAD" "$AY" "$HZ")') and the sleeper woke" >&2
after=$(tsr_get)
echo "  hammock early wake (default): time_since_rest $before -> $after" >&2
SHOT_DIR=${SHOT_DIR:-$EVIDENCE/shots}
mkdir -p "$SHOT_DIR"
ctl command "scoreboard objectives setdisplay sidebar tsr" >/dev/null 2>&1 || true
wait_ticks 2
if ! ctl screenshot "$SHOT_DIR/hammock_early_wake_default.png" >/dev/null 2>&1; then
    echo "  screenshot failed (no frame); continuing on parsed assertions only" >&2
else
    echo "  screenshot: $SHOT_DIR/hammock_early_wake_default.png" >&2
fi
ctl command "scoreboard objectives setdisplay sidebar" >/dev/null 2>&1 || true
if [ "$SELFTEST" = hammock-early-wake-default ]; then
    # Inverted expectation: the default keeps vanilla's reset (after < before),
    # so requiring the timer to survive makes this leg fail and proves the drop
    # assertion can fail.
    [ "$after" -ge "$before" ] \
        || fail "D12: SELFTEST expected the default hammock early wake to keep the phantom timer, it dropped ($before -> $after) (selftest: must fail)"
else
    [ "$after" -lt "$before" ] \
        || fail "D12: hammocksStopPhantoms=true (default) did not keep vanilla's reset on the early wake ($before -> $after)"
fi

echo "== H14: the hammock time window: NONE refuses the noon click DAY grants; DAY_OR_NIGHT sleeps at noon and night =="
# hammockUse is the hammock's own key (`block_time_check`): the bag's
# NONE/DAY_OR_NIGHT were proved in D3, while the hammock had only DAY at noon
# (H) and the night refusal. The H11 cells (HFOOT/HHEAD between the rope pair)
# are reused, with the pair re-placed fresh: this family is the time WINDOW,
# not the hang (H/H2 prove the hang), H11 places its ropes by command for the
# same reason, and D10 just slept in the old hammock - a fresh unoccupied pair
# keeps each leg's state its own. Every ctl reply is echoed.
HHX=$(echo "$HHEAD" | cut -d' ' -f1)
h14_place() { # a fresh, unoccupied hammock pair at the H11 cells
    ctl setblock "$HFOOT" "$AY" "$HZ" "comforts:white_hammock_bed[facing=east,occupied=false,part=foot]" >/dev/null
    ctl setblock "$HHEAD" "$AY" "$HZ" "comforts:white_hammock_bed[facing=east,occupied=false,part=head]" >/dev/null
    wait_ticks 3
    [ "$(block_of "$HFOOT" "$AY" "$HZ")" = "$HAM" ] \
        || fail "H14: the foot did not read back at $HFOOT $AY $HZ ('$(block_state "$HFOOT" "$AY" "$HZ")')"
    [ "$(block_of "$HHEAD" "$AY" "$HZ")" = "$HAM" ] \
        || fail "H14: the head did not read back at $HHEAD $AY $HZ ('$(block_state "$HHEAD" "$AY" "$HZ")')"
    echo "  pair: foot $(block_state "$HFOOT" "$AY" "$HZ"), head $(block_state "$HHEAD" "$AY" "$HZ")" >&2
}
h14_click() { # h14_click <label>: stand two cells north of the head, click it, echo every reply
    local label=$1 out
    out=$(ctl command "tp @s $HHX $AY $((HZ - 2))" 2>&1) || fail "H14: $label: the tp failed: $out"
    wait_ticks 5
    echo "  H14 $label at $(position): sleeping=$(sleeping_pos), head $(block_state "$HHEAD" "$AY" "$HZ")" >&2
    out=$(ctl interact "$HHEAD" "$AY" "$HZ" 2>&1) || fail "H14: $label: the interact could not run: $out"
    echo "  H14 $label interact: $out" >&2
    wait_ticks 6
    echo "  $label: sleeping=$(sleeping_pos) actionbar='$(ctl messages 5 | jq -r '.actionbar // ""')'" >&2
}
# A hammock item in hand would be refused by its placement hook and cancel the
# sleep; a stick is the neutral hand the H/H2 sleep legs use.
ctl give minecraft:stick 1 >/dev/null; wait_ticks 3
ctl select minecraft:stick >/dev/null; wait_ticks 2
# 1. NONE at noon: refused, with vanilla's not-possible-now text.
write_config 'hammockUse = "NONE"'
wait_ticks 200
ctl command "time set 6000"
wait_ticks 5
h14_place
h14_click "noon with hammockUse=NONE"
if [ "$SELFTEST" = hammock-window ]; then
    # The inversion expects the wrong outcome (NONE sleeps): the refusal is
    # what makes this leg fail, proving the assertion above can fail.
    [ "$(sleeping_pos)" != "null" ] \
        || fail "H14: SELFTEST expected the NONE hammock to sleep at noon, it refused (selftest: must fail)"
else
    [ "$(sleeping_pos)" = "null" ] \
        || fail "H14: hammockUse=NONE let the player sleep at noon (sleeping=$(sleeping_pos))"
    bar=$(read_actionbar)
    [ "$bar" = "You can sleep only at night or during thunderstorms" ] \
        || fail "H14: the NONE refusal's actionbar is '$bar', expected the vanilla not-possible-now text"
fi
SHOT_DIR=${SHOT_DIR:-$EVIDENCE/shots}
mkdir -p "$SHOT_DIR"
if ! ctl screenshot "$SHOT_DIR/hammock_window_none.png" >/dev/null 2>&1; then
    echo "  screenshot failed (no frame); continuing on parsed assertions only" >&2
else
    echo "  screenshot: $SHOT_DIR/hammock_window_none.png" >&2
fi
# 2. DAY (the default) grants the same click at the same hour: the control.
write_config
wait_ticks 200
ctl command "time set 6000"
wait_ticks 5
h14_place
h14_click "noon with hammockUse=DAY (control)"
[ "$(sleeping_pos)" != "null" ] || fail "H14: hammockUse=DAY did not sleep at noon (head $HHEAD)"
finish_sleep "H14 DAY noon"
tod=$(time_of_day)
echo "  hammockUse=DAY: the noon sleep woke at time_of_day $tod" >&2
awk -v t="$tod" 'BEGIN { exit !(t >= 11990 && t <= 12040) }' \
    || fail "H14: the DAY noon sleep woke at time_of_day $tod, not the dusk (11999)"
# 3. DAY_OR_NIGHT sleeps at noon (to the dusk) and at night.
write_config 'hammockUse = "DAY_OR_NIGHT"'
wait_ticks 200
ctl command "time set 6000"
wait_ticks 5
h14_place
h14_click "noon with hammockUse=DAY_OR_NIGHT"
[ "$(sleeping_pos)" != "null" ] || fail "H14: hammockUse=DAY_OR_NIGHT did not sleep at noon (head $HHEAD)"
finish_sleep "H14 DAY_OR_NIGHT noon"
tod=$(time_of_day)
echo "  hammockUse=DAY_OR_NIGHT: the noon sleep woke at time_of_day $tod" >&2
awk -v t="$tod" 'BEGIN { exit !(t >= 11990 && t <= 12040) }' \
    || fail "H14: the DAY_OR_NIGHT noon sleep woke at time_of_day $tod, not the dusk (11999)"
ctl command "time set 18000"
wait_ticks 5
h14_place
h14_click "night with hammockUse=DAY_OR_NIGHT"
[ "$(sleeping_pos)" != "null" ] || fail "H14: hammockUse=DAY_OR_NIGHT did not sleep at night (head $HHEAD)"
finish_sleep "H14 DAY_OR_NIGHT night"
write_config
wait_ticks 200

echo "== H15: a hammock gets neither the bag's wake effects nor its break roll =="
# The coverage row "hammock break chance / luck / wake effects | N/A by design":
# `player_bed_leave` applies `sleepingBagEffects` and the break roll inside its
# sleeping-bag arm only (`if !hammock`). At a 100% break chance with a speed
# effect configured, a hammock noon sleep must leave both halves standing and
# apply nothing; a bag night at the SAME config is the positive control that
# breaks and carries the effect, so the hammock's survival is not a dead config.
# SELFTEST=hammock-exempt inverts the survival expectation and must fail.
write_config 'sleepingBagBreakChance = 100' 'sleepingBagEffects = ["minecraft:speed;10;1"]'
wait_ticks 200
ctl command "time set 6000"
wait_ticks 5
h14_place
h14_click "noon with breakChance=100 (hammock)"
[ "$(sleeping_pos)" != "null" ] \
    || fail "H15: the hammock did not sleep at noon (sleeping=$(sleeping_pos), actionbar '$(ctl messages 5 | jq -r '.actionbar // ""')')"
finish_sleep "H15 hammock noon"
h15_effects=$(player_effects)
h15_foot=$(block_of "$HFOOT" "$AY" "$HZ")
h15_head=$(block_of "$HHEAD" "$AY" "$HZ")
echo "  hammock after a noon sleep at breakChance=100 + speed: foot '$h15_foot', head '$h15_head', effects $h15_effects" >&2
SHOT_DIR=${SHOT_DIR:-$EVIDENCE/shots}
mkdir -p "$SHOT_DIR"
tp_to "$HHEAD" "$AY" $((HZ - 2))
ctl look-at-block "$HHEAD" "$AY" "$HZ" >/dev/null 2>&1 || true
wait_ticks 3
if ! ctl screenshot "$SHOT_DIR/hammock_exempt.png" >/dev/null 2>&1; then
    echo "  screenshot failed (no frame); continuing on parsed assertions only" >&2
else
    echo "  screenshot: $SHOT_DIR/hammock_exempt.png" >&2
fi
if [ "$SELFTEST" = hammock-exempt ]; then
    # Inverted expectation: on a correct world the hammock survives, so this
    # leg must fail and prove the survival assertion can fail.
    [ "$h15_head" != "$HAM" ] \
        || fail "H15: SELFTEST expected the hammock to break at sleepingBagBreakChance=100, it survived (selftest: must fail)"
else
    [ "$h15_foot" = "$HAM" ] \
        || fail "H15: the hammock foot broke at sleepingBagBreakChance=100 ('$h15_foot')"
    [ "$h15_head" = "$HAM" ] \
        || fail "H15: the hammock head broke at sleepingBagBreakChance=100 ('$h15_head')"
    [ "$h15_effects" = "[]" ] \
        || fail "H15: the hammock wake applied effects ($h15_effects): sleepingBagEffects is a bag-only rule"
fi
# The same config in a sleeping bag: it breaks and carries the speed effect.
ctl fill $((AX - 8)) "$AY" $((AZ + 7)) $((AX - 4)) "$AY" $((AZ + 10)) minecraft:air >/dev/null
d15_head=$(bag_sleep_at $((AX - 6)) $((AZ + 9)) "H15 bag at breakChance=100 + speed")
[ "$(block_of $d15_head)" = "minecraft:air" ] \
    || fail "H15: the bag survived sleepingBagBreakChance=100 ('$(block_state $d15_head)')"
h15_speed=$(effect_read minecraft:speed)
echo "  bag after a night at the same config: head '$d15_head' is air, minecraft:speed '$h15_speed'" >&2
[ -n "$h15_speed" ] \
    || fail "H15: the bag wake at sleepingBagEffects=[speed;10;1] applied no minecraft:speed"
write_config
wait_ticks 200

echo "== H16: a stale support claim does not block a hang, and the claim is re-derived =="
# The 0.2.7 coverage row "stale claim ignored while placing | unit-covered"
# executed: `support_holds` ignores a rope's claim while no complete hammock
# stands, so a rope left supporting=true by a shape-driven removal must still
# accept a hammock. Hanging it re-claims both ropes, and breaking the head
# releases them (the claim is re-derived from the world, not left stale).
# SELFTEST=stale-support inverts the hang expectation and must fail.
ctl command "kill @e[type=item]" >/dev/null; wait_ticks 3
# Clear the halves FIRST (their change can clear a rope's claim through its
# own shape update), then write the stale claim onto both ropes while both
# hammock cells are air.
ctl setblock "$HFOOT" "$AY" "$HZ" minecraft:air >/dev/null
ctl setblock "$HHEAD" "$AY" "$HZ" minecraft:air >/dev/null
wait_ticks 3
ctl command "setblock $ROPE_A $AY $HZ comforts:rope_and_nail[facing=east,supporting=true]" >/dev/null
ctl command "setblock $ROPE_B $AY $HZ comforts:rope_and_nail[facing=west,supporting=true]" >/dev/null
wait_ticks 3
for rope in "$ROPE_A" "$ROPE_B"; do
    [ "$(block_of "$rope" "$AY" "$HZ")" = "comforts:rope_and_nail" ] \
        || fail "H16: the rope at $rope did not read back as a rope ('$(block_state "$rope" "$AY" "$HZ")')"
    block_state "$rope" "$AY" "$HZ" | grep -q 'supporting=true' \
        || fail "H16: the setup did not leave a stale claim on the rope at $rope ('$(block_state "$rope" "$AY" "$HZ")')"
done
[ "$(block_of "$HFOOT" "$AY" "$HZ")" = "minecraft:air" ] && [ "$(block_of "$HHEAD" "$AY" "$HZ")" = "minecraft:air" ] \
    || fail "H16: the hammock cells are not air before the hang"
echo "  stale claims with both cells air: A '$(block_state "$ROPE_A" "$AY" "$HZ")', B '$(block_state "$ROPE_B" "$AY" "$HZ")'" >&2
ctl command "clear @s" >/dev/null; wait_ticks 3
ctl give comforts:white_hammock_bed 2 >/dev/null; wait_ticks 4
ctl select comforts:white_hammock_bed >/dev/null; wait_ticks 2
tp_to "$ROPE_A" "$AY" $((HZ - 2))
ctl look-at-block "$ROPE_A" "$AY" "$HZ" >/dev/null 2>&1 || true
before_c=$(hammock_count); before_s=$(srv_item_count "$HAM")
out=$(ctl interact "$ROPE_A" "$AY" "$HZ" 2>&1 || true)
# The client inventory lags the server's confirmation on a loaded runner (the
# same lag H10 documents two ticks after its click): run 51039301498 read the
# hammock count 2 -> 2 eight ticks after the hang had already placed both
# halves (its reply carried inventory_change -1). Poll the count with a bound
# instead of one fixed sleep, then assert as before.
for _ in $(seq 1 40); do
    [ "$(hammock_count)" -eq $((before_c - 1)) ] && break
    wait_ticks 2
done
echo "  hang over stale claims: $out -> foot $(block_state "$HFOOT" "$AY" "$HZ"), head $(block_state "$HHEAD" "$AY" "$HZ")" >&2
if [ "$SELFTEST" = stale-support ]; then
    # Inverted expectation: on a correct world the stale claim is ignored and
    # the hammock hangs, so this leg must fail and prove the hang can fail.
    [ "$(block_of "$HFOOT" "$AY" "$HZ")" != "$HAM" ] \
        || fail "H16: SELFTEST expected the stale claim to block the hang, it hung (selftest: must fail)"
else
    [ "$(block_of "$HFOOT" "$AY" "$HZ")" = "$HAM" ] \
        || fail "H16: the stale claim blocked the foot placement at $HFOOT $AY $HZ ('$(block_state "$HFOOT" "$AY" "$HZ")')"
    [ "$(block_of "$HHEAD" "$AY" "$HZ")" = "$HAM" ] \
        || fail "H16: the stale claim blocked the head placement at $HHEAD $AY $HZ ('$(block_state "$HHEAD" "$AY" "$HZ")')"
    [ "$(hammock_count)" -eq $((before_c - 1)) ] \
        || fail "H16: the hang over stale claims consumed $((before_c - $(hammock_count))) hammocks on the client, expected 1 ($before_c -> $(hammock_count))"
    [ "$(srv_item_count "$HAM")" -eq $((before_s - 1)) ] \
        || fail "H16: the hang over stale claims consumed $((before_s - $(srv_item_count "$HAM"))) hammocks on the server, expected 1 ($before_s -> $(srv_item_count "$HAM"))"
fi
for rope in "$ROPE_A" "$ROPE_B"; do
    block_state "$rope" "$AY" "$HZ" | grep -q 'supporting=true' \
        || fail "H16: the rope at $rope does not carry supporting=true after the hang ('$(block_state "$rope" "$AY" "$HZ")')"
done
echo "  hung over the stale claims, one consumed ($before_c -> $(hammock_count)), both ropes supporting=true" >&2
SHOT_DIR=${SHOT_DIR:-$EVIDENCE/shots}
mkdir -p "$SHOT_DIR"
if ! ctl screenshot "$SHOT_DIR/stale_support.png" >/dev/null 2>&1; then
    echo "  screenshot failed (no frame); continuing on parsed assertions only" >&2
else
    echo "  screenshot: $SHOT_DIR/stale_support.png" >&2
fi
# Break the head: the destroy hook releases both ropes, so the claim is
# re-derived from the world, not left stale.
tp_to "$HHEAD" "$AY" $((HZ - 2))
ctl look-at-block "$HHEAD" "$AY" "$HZ" >/dev/null 2>&1 || true
for _ in 1 2 3; do
    [ "$(block_of "$HHEAD" "$AY" "$HZ")" = "$HAM" ] || break
    ctl break "$HHEAD" "$AY" "$HZ" >/dev/null; wait_ticks 10
done
[ "$(block_of "$HHEAD" "$AY" "$HZ")" != "$HAM" ] \
    || fail "H16: the hammock head would not break from the north column"
for rope in "$ROPE_A" "$ROPE_B"; do
    released=0
    for _ in 1 2 3 4 5; do
        if block_state "$rope" "$AY" "$HZ" | grep -q 'supporting=false'; then released=1; break; fi
        wait_ticks 2
    done
    [ "$released" = 1 ] \
        || fail "H16: the rope at $rope still claims support after the head break ('$(block_state "$rope" "$AY" "$HZ")')"
done
echo "  head break released both claims (supporting=false on A and B)" >&2

echo "== D13: a short sleep stays under the bag's >500-tick wake gate =="
# The config table's sleepingBagBreakChance row, lower side: upstream applies the
# wake effects and rolls the break chance only when `timeSlept > 500L`
# (`ComfortsEvents.onWakeUp:141`, re-read from the upstream clone at the gate).
# E and D7 proved the arm after a long sleep; this clicks the other side. The
# wake is the leave-bed key path (`play_keys.rs:34`, Escape): it keeps the bed,
# so the bag's own arm really runs - a bed-gone wake names an air head and skips
# it, which the standing-head assertion below rejects. The phantom restore
# (sleepingBagsStopPhantoms=false) is the hook-ran proof: it is only observable
# when `player_bed_leave` ran on THIS wake, so a wake that skipped the hook
# cannot make this leg green.
# SELFTEST=short-sleep-gate inverts the survival expectation and must fail.
write_config 'sleepingBagBreakChance = 100' 'sleepingBagEffects = ["minecraft:speed;10;1"]' 'sleepingBagsStopPhantoms = false'
wait_ticks 200
ctl command "effect clear @s" >/dev/null 2>&1 || true
ctl command "clear @s" >/dev/null
wait_ticks 3
[ "$(player_effects)" = "[]" ] \
    || fail "D13: effects are not empty before the short sleep ($(player_effects))"
ctl fill $((AX + 1)) "$AY" $((AZ + 1)) $((AX + 7)) "$AY" $((AZ + 4)) minecraft:air >/dev/null
place_bed comforts:sleeping_bed $((AX + 2)) $((AZ + 2))
d13_head=$(head_near $((AX + 2)) "$AY" $((AZ + 2))) \
    || fail "the D13 bag has no head beside its foot at $((AX + 2)) $AY $((AZ + 2))"
d13_hx=$(printf '%s' "$d13_head" | cut -d' ' -f1)
d13_hz=$(printf '%s' "$d13_head" | cut -d' ' -f3)
[ "$(block_of "$d13_hx" "$AY" "$d13_hz")" = "comforts:sleeping_bed" ] && [ "$(part_of "$d13_hx" "$AY" "$d13_hz")" = "head" ] \
    || fail "the D13 bag head is not at $d13_head (state '$(block_state "$d13_hx" "$AY" "$d13_hz")')"
ctl give minecraft:stick 1 >/dev/null; wait_ticks 3
ctl select minecraft:stick >/dev/null; wait_ticks 2
tp_to "$d13_hx" "$AY" $((d13_hz - 2))
ctl command "time set 18000"
wait_ticks 5
d13_tsr=$(wait_tsr_over 300) \
    || fail "D13: time_since_rest stayed at $d13_tsr (not over 300): the counter is not observable"
d13_start=$(day_time)
ctl interact "$d13_head" >/dev/null
wait_ticks 6
[ "$(sleeping_pos)" != "null" ] \
    || fail "D13: the bag did not sleep at night (sleeping=$(sleeping_pos), actionbar '$(ctl messages 5 | jq -r '.actionbar // ""')')"
echo "  short-sleep bag asleep at $d13_head (day_time $d13_start, time_since_rest $d13_tsr)" >&2
wait_ticks 12
ctl key esc tap >/dev/null
for _ in $(seq 1 20); do
    wait_ticks 2
    [ "$(sleeping_pos)" = "null" ] && break
done
[ "$(sleeping_pos)" = "null" ] \
    || fail "D13: the sleeper did not wake after the Escape leave-bed key (sleeping=$(sleeping_pos))"
wait_ticks 3
[ "$(ctl state | jq -r '.screen')" = "playing" ] \
    || fail "D13: the screen is not playing after the Escape wake ($(ctl state | jq -r '.screen'))"
d13_wake=$(day_time)
d13_slept=$((d13_wake - d13_start))
d13_tsr_after=$(tsr_get)
d13_head_state=$(block_state "$d13_hx" "$AY" "$d13_hz")
d13_head_after=$(block_of "$d13_hx" "$AY" "$d13_hz")
d13_speed=$(effect_read minecraft:speed)
echo "  woke by the Escape leave-bed key after $d13_slept ticks: head '$d13_head_state' ($d13_head_after), minecraft:speed '$d13_speed', effects $(player_effects), time_since_rest $d13_tsr -> $d13_tsr_after" >&2
[ "$d13_slept" -gt 0 ] && [ "$d13_slept" -lt 500 ] \
    || fail "D13: the short-sleep leg slept $d13_slept ticks - not a real sleep under the 500-tick gate"
[ "$d13_tsr_after" -ge "$d13_tsr" ] \
    || fail "D13: the leave hook did not run on this wake: the phantom timer was not restored ($d13_tsr -> $d13_tsr_after)"
[ $((d13_tsr_after - d13_tsr)) -lt 90 ] \
    || fail "D13: the leave restore overshot by $((d13_tsr_after - d13_tsr)) ticks"
SHOT_DIR=${SHOT_DIR:-$EVIDENCE/shots}
mkdir -p "$SHOT_DIR"
if ! ctl screenshot "$SHOT_DIR/short_sleep_gate.png" >/dev/null 2>&1; then
    echo "  screenshot failed (no frame); continuing on parsed assertions only" >&2
else
    echo "  screenshot: $SHOT_DIR/short_sleep_gate.png" >&2
fi
if [ "$SELFTEST" = short-sleep-gate ]; then
    # Inverted expectation: on a correct world the short bag survives, so this
    # leg must fail and prove the survival assertion can fail.
    [ "$d13_head_after" != "comforts:sleeping_bed" ] \
        || fail "D13: SELFTEST expected the short-sleep bag to break at sleepingBagBreakChance=100, it survived (selftest: must fail)"
else
    [ "$d13_head_after" = "comforts:sleeping_bed" ] \
        || fail "D13: the short-sleep bag did not stand after the wake ('$d13_head_state')"
    [ "$(part_of "$d13_hx" "$AY" "$d13_hz")" = "head" ] \
        || fail "D13: the standing half at $d13_head is not the head ('$d13_head_state')"
    [ -z "$d13_speed" ] \
        || fail "D13: a short sleep applied minecraft:speed ('$d13_speed'): the >500 gate did not hold"
fi
# The control at the SAME config after a full night: the gate's upper side.
place_bed comforts:sleeping_bed $((AX + 5)) $((AZ + 3))
d13_long_head=$(head_near $((AX + 5)) "$AY" $((AZ + 3))) \
    || fail "the D13 long-sleep bag has no head beside its foot at $((AX + 5)) $AY $((AZ + 3))"
d13_lx=$(printf '%s' "$d13_long_head" | cut -d' ' -f1)
d13_lz=$(printf '%s' "$d13_long_head" | cut -d' ' -f3)
[ "$(block_of "$d13_lx" "$AY" "$d13_lz")" = "comforts:sleeping_bed" ] && [ "$(part_of "$d13_lx" "$AY" "$d13_lz")" = "head" ] \
    || fail "the D13 long-sleep bag head is not at $d13_long_head (state '$(block_state "$d13_lx" "$AY" "$d13_lz")')"
tp_to "$d13_lx" "$AY" $((d13_lz - 2))
ctl command "time set 18000"
wait_ticks 5
d13_long_before=$(day_time)
ctl interact "$d13_long_head" >/dev/null
wait_ticks 6
[ "$(sleeping_pos)" != "null" ] \
    || fail "D13: the long-sleep control bag did not sleep (sleeping=$(sleeping_pos))"
wait_for_morning "D13 long-sleep control" "$d13_long_before"
d13_long_head_after=$(block_of "$d13_lx" "$AY" "$d13_lz")
d13_long_speed=$(effect_read minecraft:speed)
echo "  long-sleep control at the same config: head '$d13_long_head' is '$d13_long_head_after', minecraft:speed '$d13_long_speed'" >&2
[ "$d13_long_head_after" = "minecraft:air" ] \
    || fail "D13: the long-sleep bag survived sleepingBagBreakChance=100 ('$(block_state "$d13_lx" "$AY" "$d13_lz")')"
[ -n "$d13_long_speed" ] \
    || fail "D13: the long-sleep control applied no minecraft:speed: the config is not live"
write_config
wait_ticks 200

echo "== D14: the sleepingBagEffects clamps and an unknown entry are real in game =="
# `ComfortsEvents.initializeEffects` clamps every entry (seconds 1..1600, x 20
# ticks; power 1..4, minus one) and `onWakeUp` resolves each id in the registry,
# skipping an unknown one (a null lookup). The unit test proves the parse; this
# clicks it: 5000 s / power 9 reads as amplifier 3 with a ~32000-tick duration,
# 2 s / power 2 as amplifier 1 with a short duration, and the unregistered id
# leaves no entry at all.
# SELFTEST=effects-clamp inverts the speed amplifier expectation and must fail.
write_config 'sleepingBagEffects = ["minecraft:speed;5000;9", "minecraft:not_a_real_effect;10;1", "minecraft:haste;2;2"]'
wait_ticks 200
ctl command "effect clear @s" >/dev/null 2>&1 || true
wait_ticks 3
[ "$(player_effects)" = "[]" ] \
    || fail "D14: effects are not empty before the clamped-effects sleep ($(player_effects))"
# A free pocket: (-3, +6) and its neighbours are cleared so no earlier bed sits there.
ctl fill $((AX - 5)) "$AY" $((AZ + 4)) $((AX - 1)) "$AY" $((AZ + 8)) minecraft:air >/dev/null
place_bed comforts:sleeping_bed $((AX - 3)) $((AZ + 6))
d14_head=$(head_near $((AX - 3)) "$AY" $((AZ + 6))) \
    || fail "the D14 bag has no head beside its foot at $((AX - 3)) $AY $((AZ + 6))"
d14_hx=$(printf '%s' "$d14_head" | cut -d' ' -f1)
d14_hz=$(printf '%s' "$d14_head" | cut -d' ' -f3)
[ "$(block_of "$d14_hx" "$AY" "$d14_hz")" = "comforts:sleeping_bed" ] && [ "$(part_of "$d14_hx" "$AY" "$d14_hz")" = "head" ] \
    || fail "the D14 bag head is not at $d14_head (state '$(block_state "$d14_hx" "$AY" "$d14_hz")')"
ctl give minecraft:stick 1 >/dev/null; wait_ticks 3
ctl select minecraft:stick >/dev/null; wait_ticks 2
tp_to "$d14_hx" "$AY" $((d14_hz - 2))
ctl command "time set 18000"
wait_ticks 5
d14_before=$(day_time)
ctl interact "$d14_head" >/dev/null
for _ in $(seq 1 60); do
    wait_ticks 2
    [ "$(sleeping_pos)" = "null" ] && break
done
[ "$(sleeping_pos)" = "null" ] || fail "D14: still asleep after the night"
# ONE state read right after the wake: haste (40 ticks configured) decays fast.
d14_effects=$(player_effects)
d14_after=$(day_time)
d14_tod=$(time_of_day)
d14_speed=$(printf '%s' "$d14_effects" | jq -r '[.[] | select(.id == "minecraft:speed" or .id == "speed") | "\(.duration_ticks) \(.amplifier)"] | first // empty')
d14_haste=$(printf '%s' "$d14_effects" | jq -r '[.[] | select(.id == "minecraft:haste" or .id == "haste") | "\(.duration_ticks) \(.amplifier)"] | first // empty')
d14_unknown=$(printf '%s' "$d14_effects" | jq -r '[.[] | select((.id // "") | test("not_a_real_effect"))] | length')
d14_sdur=$(printf '%s' "$d14_speed" | cut -d' ' -f1)
d14_samp=$(printf '%s' "$d14_speed" | cut -d' ' -f2)
d14_hdur=$(printf '%s' "$d14_haste" | cut -d' ' -f1)
d14_hamp=$(printf '%s' "$d14_haste" | cut -d' ' -f2)
echo "  D14 woke, day_time $d14_before -> $d14_after, time_of_day $d14_tod; sleepingBagEffects=[speed;5000;9, not_a_real_effect;10;1, haste;2;2]: speed '$d14_speed', haste '$d14_haste', unregistered entries $d14_unknown; all effects: $d14_effects" >&2
awk -v a="$d14_after" -v b="$d14_before" 'BEGIN { exit !(a > b && a < b + 12000) }' \
    || fail "D14: the night was not skipped (day_time $d14_before -> $d14_after)"
if [ "$SELFTEST" = effects-clamp ]; then
    # Inverted expectation: on a correct world the speed amplifier IS 3, so
    # this leg must fail and prove the clamp assertion can fail.
    [ "$d14_samp" != 3 ] \
        || fail "D14: SELFTEST expected the speed amplifier NOT to be clamped to 3, it was ($d14_speed) (selftest: must fail)"
else
    [ -n "$d14_speed" ] \
        || fail "D14: the list's speed entry applied no minecraft:speed"
    [ "$d14_samp" = 3 ] \
        || fail "D14: the speed amplifier is $d14_samp, expected 3 (power 9 clamped to 4, minus one)"
    [ "$d14_sdur" -gt 31900 ] && [ "$d14_sdur" -le 32000 ] \
        || fail "D14: the speed duration $d14_sdur is not in (31900, 32000] (5000 s clamped to 1600 s x 20)"
    [ -n "$d14_haste" ] \
        || fail "D14: the list's haste entry applied no minecraft:haste"
    [ "$d14_hamp" = 1 ] \
        || fail "D14: the haste amplifier is $d14_hamp, expected 1 (power 2, minus one)"
    [ "$d14_hdur" -gt 0 ] && [ "$d14_hdur" -le 40 ] \
        || fail "D14: the haste duration $d14_hdur is not in (0, 40] (2 s x 20)"
    [ "$d14_unknown" = 0 ] \
        || fail "D14: an unregistered effect id was applied ($d14_effects)"
fi
SHOT_DIR=${SHOT_DIR:-$EVIDENCE/shots}
mkdir -p "$SHOT_DIR"
if ! ctl screenshot "$SHOT_DIR/effects_clamp.png" >/dev/null 2>&1; then
    echo "  screenshot failed (no frame); continuing on parsed assertions only" >&2
else
    echo "  screenshot: $SHOT_DIR/effects_clamp.png" >&2
fi
write_config
wait_ticks 200

echo "== D15: the sleepingBagBreakChance clamp (0..100) is real in game =="
# The config table's sleepingBagBreakChance row: the read clamps the file's
# value to 0..100 (`runtime.rs` parse_config, `n.clamp(0.0, 100.0)`), so 250
# behaves as 100 and -5 as 0. The unit test
# (`parsing_ignores_unknown_keys_and_clamps_values`: 250 -> 100) proves the
# parse; this clicks both ends - a full night at 250 must break BOTH halves,
# the same night at -5 must leave the head standing.
# SELFTEST=break-chance-clamp inverts the break expectation and must fail.
write_config 'sleepingBagBreakChance = 250' 'sleepingBagEffects = []'
wait_ticks 200
ctl command "effect clear @s" >/dev/null 2>&1 || true
# A free pocket: (-6, -1), every head neighbour and the player's standing
# cells are cleared first, so a leftover half from an earlier phase (D6 placed
# a bag at (-6, -4)) cannot be read as this bag's head or block the tp.
ctl fill $((AX - 8)) "$AY" $((AZ - 5)) $((AX - 4)) "$AY" $((AZ + 1)) minecraft:air >/dev/null
place_bed comforts:sleeping_bed $((AX - 6)) $((AZ - 1))
d15_head=$(head_near $((AX - 6)) "$AY" $((AZ - 1))) \
    || fail "the D15 bag has no head beside its foot at $((AX - 6)) $AY $((AZ - 1))"
d15_hx=$(printf '%s' "$d15_head" | cut -d' ' -f1)
d15_hz=$(printf '%s' "$d15_head" | cut -d' ' -f3)
[ "$(block_of "$d15_hx" "$AY" "$d15_hz")" = "comforts:sleeping_bed" ] && [ "$(part_of "$d15_hx" "$AY" "$d15_hz")" = "head" ] \
    || fail "the D15 bag head is not at $d15_head (state '$(block_state "$d15_hx" "$AY" "$d15_hz")')"
ctl give minecraft:stick 1 >/dev/null; wait_ticks 3
ctl select minecraft:stick >/dev/null; wait_ticks 2
tp_to "$d15_hx" "$AY" $((d15_hz - 2))
ctl command "time set 18000"
wait_ticks 5
d15_before=$(day_time)
ctl interact "$d15_head" >/dev/null
wait_ticks 6
[ "$(sleeping_pos)" != "null" ] \
    || fail "D15: the break-chance-250 bag did not sleep at night (sleeping=$(sleeping_pos), actionbar '$(ctl messages 5 | jq -r '.actionbar // ""')')"
echo "  break-chance-250 bag asleep at $d15_head (day_time $d15_before)" >&2
wait_for_morning "D15 break-chance-250" "$d15_before"
d15_head_after=$(block_of "$d15_hx" "$AY" "$d15_hz")
d15_foot_after=$(block_of $((AX - 6)) "$AY" $((AZ - 1)))
echo "  after a full night at sleepingBagBreakChance=250: head '$d15_head_after', foot '$d15_foot_after'" >&2
if [ "$SELFTEST" = break-chance-clamp ]; then
    # Inverted expectation: on a correct world 250 is clamped to 100, so the
    # bag breaks; this leg must fail and prove the break assertion can fail.
    [ "$d15_head_after" != "minecraft:air" ] \
        || fail "D15: SELFTEST expected the break-chance-250 bag NOT to break, it broke (selftest: must fail)"
else
    [ "$d15_head_after" = "minecraft:air" ] \
        || fail "D15: the head survived sleepingBagBreakChance=250 ('$(block_state "$d15_hx" "$AY" "$d15_hz")'): the high end did not clamp to 100"
    [ "$d15_foot_after" = "minecraft:air" ] \
        || fail "D15: only one half broke at sleepingBagBreakChance=250 (foot '$d15_foot_after')"
fi
# The same night at -5 (clamped to 0): the bag never breaks.
write_config 'sleepingBagBreakChance = -5' 'sleepingBagEffects = []'
wait_ticks 200
place_bed comforts:sleeping_bed $((AX - 6)) $((AZ - 1))
d15_head=$(head_near $((AX - 6)) "$AY" $((AZ - 1))) \
    || fail "the D15 negative-chance bag has no head beside its foot at $((AX - 6)) $AY $((AZ - 1))"
d15_hx=$(printf '%s' "$d15_head" | cut -d' ' -f1)
d15_hz=$(printf '%s' "$d15_head" | cut -d' ' -f3)
tp_to "$d15_hx" "$AY" $((d15_hz - 2))
ctl command "time set 18000"
wait_ticks 5
d15_neg_before=$(day_time)
ctl interact "$d15_head" >/dev/null
wait_ticks 6
[ "$(sleeping_pos)" != "null" ] \
    || fail "D15: the break-chance-negative bag did not sleep at night (sleeping=$(sleeping_pos))"
wait_for_morning "D15 break-chance-negative" "$d15_neg_before"
d15_neg_state=$(block_state "$d15_hx" "$AY" "$d15_hz")
echo "  after a full night at sleepingBagBreakChance=-5: head '$d15_neg_state'" >&2
[ "$(block_of "$d15_hx" "$AY" "$d15_hz")" = "comforts:sleeping_bed" ] \
    || fail "D15: the head broke at sleepingBagBreakChance=-5 ('$d15_neg_state'): the low end did not clamp to 0"
[ "$(part_of "$d15_hx" "$AY" "$d15_hz")" = "head" ] \
    || fail "D15: the standing half at $d15_head is not the head ('$d15_neg_state')"
SHOT_DIR=${SHOT_DIR:-$EVIDENCE/shots}
mkdir -p "$SHOT_DIR"
if ! ctl screenshot "$SHOT_DIR/break_chance_clamp.png" >/dev/null 2>&1; then
    echo "  screenshot failed (no frame); continuing on parsed assertions only" >&2
else
    echo "  screenshot: $SHOT_DIR/break_chance_clamp.png" >&2
fi
write_config
wait_ticks 200

echo "== D16: the sleepingBagEffects lower clamps are real in game =="
# `ComfortsEvents.initializeEffects` clamps every entry (seconds 1..1600, x 20
# ticks; power 1..4, minus one) and `onWakeUp` resolves each id in the registry.
# D14 proved the upper side; this clicks the lower one: 0 s reads as 1 s x 20
# ticks and power 0 as amplifier 0. The unit test
# (`parsing_reads_and_clamps_the_wake_effects`: speed;0;0 -> 20 ticks / amp 0)
# proves the parse; this reads ONE state right after the wake (the 20-tick
# duration decays fast).
# SELFTEST=effects-lower-clamp inverts the duration bound and must fail.
write_config 'sleepingBagEffects = ["minecraft:speed;0;0"]'
wait_ticks 200
ctl command "effect clear @s" >/dev/null 2>&1 || true
wait_ticks 3
[ "$(player_effects)" = "[]" ] \
    || fail "D16: effects are not empty before the lower-clamped sleep ($(player_effects))"
# A free pocket: (+2, +8) and its neighbours are cleared so no earlier bed sits there.
ctl fill $((AX + 1)) "$AY" $((AZ + 7)) $((AX + 3)) "$AY" $((AZ + 9)) minecraft:air >/dev/null
place_bed comforts:sleeping_bed $((AX + 2)) $((AZ + 8))
d16_head=$(head_near $((AX + 2)) "$AY" $((AZ + 8))) \
    || fail "the D16 bag has no head beside its foot at $((AX + 2)) $AY $((AZ + 8))"
d16_hx=$(printf '%s' "$d16_head" | cut -d' ' -f1)
d16_hz=$(printf '%s' "$d16_head" | cut -d' ' -f3)
[ "$(block_of "$d16_hx" "$AY" "$d16_hz")" = "comforts:sleeping_bed" ] && [ "$(part_of "$d16_hx" "$AY" "$d16_hz")" = "head" ] \
    || fail "the D16 bag head is not at $d16_head (state '$(block_state "$d16_hx" "$AY" "$d16_hz")')"
ctl give minecraft:stick 1 >/dev/null; wait_ticks 3
ctl select minecraft:stick >/dev/null; wait_ticks 2
tp_to "$d16_hx" "$AY" $((d16_hz - 2))
ctl command "time set 18000"
wait_ticks 5
d16_before=$(day_time)
ctl interact "$d16_head" >/dev/null
wait_ticks 6
[ "$(sleeping_pos)" != "null" ] \
    || fail "D16: the lower-clamped-effects bag did not sleep at night (sleeping=$(sleeping_pos), actionbar '$(ctl messages 5 | jq -r '.actionbar // ""')')"
echo "  lower-clamped-effects bag asleep at $d16_head (day_time $d16_before)" >&2
# The wake, polled one tick at a time: the 20-tick speed decays fast, so the
# effects come from the SAME state call that sees the wake (a second call is
# another round trip and can outlive a 20-tick effect on a loaded runner),
# polling on until the speed entry actually appears (the effect packet may
# trail the wake packet by a tick).
d16_effects=""
# The sleep skip can take more than 40 ticks on the 26.4.1 software renderer
# (red run 51685660712: "D16: still asleep after the night"); the other phases
# use 240 ticks (finish_sleep). Poll up to 240 one-tick iterations so the SAME
# state call that first sees the wake still reads the 20-tick speed effect.
for _ in $(seq 1 240); do
    wait_ticks 1
    d16_state=$(state)
    [ "$(printf '%s' "$d16_state" | jq -r '.sleeping')" = "null" ] || continue
    d16_effects=$(printf '%s' "$d16_state" | jq -c '.player.effects')
    printf '%s' "$d16_effects" | jq -e 'any(.[]; (.id == "minecraft:speed") or (.id == "speed"))' >/dev/null && break
done
[ "$(sleeping_pos)" = "null" ] || fail "D16: still asleep after the night"
d16_after=$(day_time)
d16_speed=$(printf '%s' "$d16_effects" | jq -r '[.[] | select(.id == "minecraft:speed" or .id == "speed") | "\(.duration_ticks) \(.amplifier)"] | first // empty')
d16_sdur=$(printf '%s' "$d16_speed" | cut -d' ' -f1)
d16_samp=$(printf '%s' "$d16_speed" | cut -d' ' -f2)
echo "  D16 woke, day_time $d16_before -> $d16_after; sleepingBagEffects=[speed;0;0]: speed '$d16_speed'; all effects: $d16_effects" >&2
awk -v a="$d16_after" -v b="$d16_before" 'BEGIN { exit !(a > b && a < b + 12000) }' \
    || fail "D16: the night was not skipped (day_time $d16_before -> $d16_after)"
[ -n "$d16_speed" ] \
    || fail "D16: the list's speed entry applied no minecraft:speed"
if [ "$SELFTEST" = effects-lower-clamp ]; then
    # Inverted expectation: on a correct world the duration IS in (0, 20], so
    # this leg must fail and prove the lower-bound assertion can fail.
    { [ "$d16_sdur" -le 0 ] || [ "$d16_sdur" -gt 20 ]; } \
        || fail "D16: SELFTEST expected the speed duration NOT to be clamped to (0, 20], it was ($d16_speed) (selftest: must fail)"
else
    [ "$d16_samp" = 0 ] \
        || fail "D16: the speed amplifier is $d16_samp, expected 0 (power 0 clamped to 1, minus one)"
    [ "$d16_sdur" -gt 0 ] && [ "$d16_sdur" -le 20 ] \
        || fail "D16: the speed duration $d16_sdur is not in (0, 20] (0 s clamped to 1 s x 20)"
fi
SHOT_DIR=${SHOT_DIR:-$EVIDENCE/shots}
mkdir -p "$SHOT_DIR"
if ! ctl screenshot "$SHOT_DIR/effects_lower_clamp.png" >/dev/null 2>&1; then
    echo "  screenshot failed (no frame); continuing on parsed assertions only" >&2
else
    echo "  screenshot: $SHOT_DIR/effects_lower_clamp.png" >&2
fi
write_config
wait_ticks 200

echo "PASS: night sleep in the bag skipped the night with no spawn point set (world spawn on death, no 'Respawn point set', no NBT respawn); the vanilla bed control set one and respawned there; a daytime sleep was refused at NIGHT and granted at DAY, refused again at night; restrictSleeping refused a second sleep only while set; break chance 100 broke the bag with no drop while the chance-0 bag survived; breaking the bag returned one item; all 15 dyed bags give/place/read-back/drop, the red bag sleeps with no spawn, every dyed shaped+dye recipe crafts, and the white hammock refuses a plain-stone click, mounts its ropes on wall faces only (a vertical click places and consumes nothing), hangs between a partnered pair consuming one, sleeps at noon to the dusk and refuses at night, drops its head and re-hangs after release, with its recipes crafting; all 15 further hammock colours hang/read back/drop (red sleeping at noon to the dusk, refused at night) and all 16 shaped + 16 dye hammock recipes craft; a supporting rope break removed both hammock halves and dropped exactly the head's loot while a plain rope dropped only its rope; a supporting rope popped by its wall going away still took the hammock down and dropped its head's loot, and the other rope's pop dropped only a rope; the rope waterlogged from a bucket and flowed water into an open cell while the dry rope did not, and the hammock's waterlogged variant is a recorded refusal; a supporting rope popped by its FAR wall took both hammock halves down and dropped exactly the head's loot, while the same far wall break with no hammock dropped only its rope; a rope placed into water read waterlogged=true, and broken it put minecraft:water back and dropped exactly one rope, while a dry rope read waterlogged=false, broke to air and dropped exactly one rope; a hammock click with a missing partner rope or an obstructed foot/head cell was refused with the parsed reply (no block or stack change on client or server, upstream's actionbar text) while the same pair with clear cells hung it, one consumed and both ropes claimed; the hammock time window refused the noon click under NONE with vanilla's not-possible-now text while the same hammock at the same hour slept under DAY to the dusk, and DAY_OR_NIGHT slept at noon to the dusk and at night; the wake offsets moved the night wake from <400 to ~1000 and the noon day wake from ~11999 to ~12999, and the moved day span refused the 500 click that the default span slept; nightWakeTimeOffset moved the day span's end too (a time-12000 DAY click refused at the default end slept at the moved one and woke at ~12999); restMultiplier scaled the tired window (the same click 600 ticks after a night sleep was refused at the default 2.0 with upstream's not-sleepy text and slept at 20.0); wake effects applied minecraft:speed (duration up to 200 ticks, amplifier 0) on a bag wake while the default empty list applied none, and the luck multiplier cancelled a 100% break chance at luck 1 while luck 0 broke the bag; the sleep statistic (minecraft:sleep_in_bed) moved by exactly one for a bag night and for a vanilla bed night, and by nothing on a refused noon click; the phantom timer (minecraft:time_since_rest) dropped after a default bag night while sleepingBagsStopPhantoms=false put it back at the exact pre-sleep value (and for a hammock: its default kept the reset while hammocksStopPhantoms=false put it back)); an early wake before the deep sleep put the phantom timer back too, even after the bag's head was removed from the world (D11); the same bag early wake at the DEFAULT sleepingBagsStopPhantoms kept vanilla's reset (the counter dropped, the differential of that restore); a hammock early wake before the deep sleep put the phantom timer back too, after its head was removed from the world (D12); the same early wake at the DEFAULT hammocksStopPhantoms kept vanilla's reset (the counter dropped, the differential of that restore); the hammock got neither the configured wake effect nor a break at a 100% break chance while a bag at the same config broke and carried the effect (H15); a rope pair left with a stale supporting=true claim and both hammock cells air still hung a hammock (exactly one consumed on client and server, both ropes re-claimed) and breaking the head released both claims (H16); a bag woken by the Escape leave-bed key after a short sleep at a 100% break chance with a speed effect kept both its head standing and applied no speed, while the same config after a full night broke the bag and carried the effect (D13); the sleepingBagEffects list clamped to upstream's limits in game (5000 s / power 9 read back as speed amplifier 3 with a ~32000-tick duration, 2 s / power 2 as haste amplifier 1 with a sub-40-tick duration) and an unregistered effect id applied no entry (D14); the break-chance config clamp held in game (a full night at sleepingBagBreakChance=250 broke both halves while the same night at -5 left the head standing) (D15); the sleepingBagEffects lower clamps held in game (0 s / power 0 read back as speed amplifier 0 with a duration in (0, 20]) (D16)"
exit 0
