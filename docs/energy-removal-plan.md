# Plan: removing the energy resource

Status: **not started** — a plan to pick up if playtesting says energy isn't
earning its place. Written 2026-11-28 against commit `b9aff11` + the HUD/heal work
after it.

## What energy does today

Energy is a regenerating pool on the player (`max_energy` 100). It gates four
things, and they are not equally important:

| Gate | Where | Live values | What it does |
|---|---|---|---|
| **Ground bumps** | `BumpCombat.energy_cost` | 30 per landed bump | Out of energy, a bump **whiffs**: you bounce off, no damage, no drop. With regen at 10/s that's ~one damaging bump per 3 s — this is the real combat pacing knob. |
| Jump | `Player.jump_energy_cost` | 20 (main.tscn override; 12 in Player.tscn) | A jump with too little energy is silently swallowed. |
| Dash | `DashAbility.energy_cost` | 15 | Refused without enough. Also has a 0.4 s cooldown. |
| Power Slam | `PowerSlam.tscn` `energy_cost` | 40 | Refused without enough. Also costs 4 power; no cooldown. |

Regen: `energy_regen` 10/s (main.tscn override; 15 in Player.tscn).
Shown by the white bar between the power and health pips (CombatUI › `Resources/Energy`).

Nothing else reads it: no enemy, pickup or interaction calls `spend_energy` /
`restore_energy`, and TossExplosive / Heal cost power only.

## Step 0 — find out before deleting anything (reversible)

Play a while with energy effectively off, changing data only:

- On the Player instance in `main.tscn`: `energy_regen` → 1000 (refills instantly).
- Optionally hide the bar: CombatUI › Resources › Energy › Visible off.

Questions to answer while playing:

1. **Do bumps get spammy?** Without the 30-cost whiff, the only limits are the
   per-enemy `hit_cooldown` (0.45 s) and `min_bump_speed`. If circling an enemy and
   re-bumping it every half second trivialises fights, bumps need a replacement
   limit (see below) — that's the one decision this whole plan hinges on.
2. Does unlimited jumping break any traversal (skipping bounce pads, cheesing ledges)?
3. Does Dash at its 0.4 s cooldown feel too spammable? Power Slam with no cooldown?

If the answers are "no / fine", energy is unnecessary and the rest of this is
mechanical.

## Step 1 — decide the replacements

| Was gated by energy | Proposed replacement |
|---|---|
| Ground bump | **Option A:** nothing — keep per-enemy `hit_cooldown`, maybe raise it. **Option B:** a global bump cooldown on BumpCombat (`global_cooldown`, any enemy). Either way the whiff branch goes. |
| Jump | Nothing (ground check only). |
| Dash | Its existing `cooldown`, probably raised (~0.8–1.0 s) to stand in for the cost. |
| Power Slam | Its 4-power cost already gates it; add a `cooldown` (~1 s) so it can't be chained the instant power allows. |

Design loss to note: the whiff branch is marked as a placeholder for a planned
"out of energy → player gets knocked down" state (`bump_combat_component.gd`,
`docs/enemy-prototyping.md:403`). Removing energy drops that idea; if it's still
wanted it needs a new trigger.

## Step 2 — the removal (one commit)

### Code

- **`objects/player/player.gd`**
  - Delete the `Energy` export category: `max_energy`, `energy_regen`,
    `jump_energy_cost`, and `var energy`.
  - `_ready`: drop `energy = max_energy`.
  - `_physics_process`: drop the regen line (`energy = minf(...)`) and its comment.
  - `_process_movement`: `elif Input.is_action_just_pressed(&"jump") and spend_energy(...)`
    → `elif Input.is_action_just_pressed(&"jump")`.
  - Delete `restore_energy()`, `spend_energy()`, `can_afford_energy()`.
  - Rewrite the power doc comment (it's written as "the counterpart to energy"),
    and `spend_power()`'s "same contract as spend_energy()".
- **`objects/components/player_ability.gd`**
  - Delete the `energy_cost` export.
  - `try_spend()` / `can_afford()`: drop the energy branches — power becomes the
    only cost, so the "check all before spending any" logic collapses to one
    check. Keep the function names; Heal/HUD callers don't change.
  - `try_activate()` debug print: report power, not energy.
  - Comments: the COST bullet in the class doc, `needs_body_claim()`'s
    "spends the energy", `try_spend()`'s two-resources essay.
  - `insufficient_power` / `is_short_on_power()` stay as they are.
- **`objects/components/bump_combat_component.gd`**
  - Delete the `Energy` export group and the whiff branch (`spend_energy` check →
    bounce, return). Ground bumps then always land.
  - Add the bump replacement from Step 1, if any.
  - `airborne_mode` doc: it now waives only the **bounce**.
- **Comments only:** `dash_ability.gd` (lines ~21, ~52), `power_slam_component.gd`
  (~21), `toss_explosive_ability.gd` (~11), `power_drop.gd` (~13–17; the
  `restore_energy` mention is already stale).

### HUD

- **`ui/CombatUI.tscn`**: delete the `Energy` TextureProgressBar under
  `Resources` and its two ext_resources (`energy_bar_empty.png`,
  `energy_bar_full.png`). The health row moves up into its place; check the
  `Resources` box offsets and the heal hint still read well.
- **`ui/combat_ui.gd`**: delete `energy_bar`, `_update_energy()` and its call,
  and fix the header comment ("three resource rows").
- Delete `ui/hud/energy_bar_empty.png` / `energy_bar_full.png` (+ `.import`) once
  nothing references them.

### Scenes (stale property lines)

Godot ignores properties a script no longer has, but strip them so nothing
silently comes back if an export is re-added with the same name:

- `objects/player/Player.tscn`: Player `energy_regen`, `jump_energy_cost`;
  BumpCombat `energy_cost = 30.0`; DashAbility `energy_cost = 15.0`.
- `objects/abilities/power_slam/PowerSlam.tscn`: `energy_cost = 40.0`.
- `main.tscn`: the Player override's `energy_regen`, `jump_energy_cost`.

Apply the Step 1 cooldown values in the same scenes.

### Docs

- `CLAUDE.md`: Portals ("HP and energy carry over" → HP and power), the Player
  section's "Also: `hp`, `energy` …, `spend_energy()`, `restore_energy()`" line,
  and "Current direction" ("the bump-combat + energy loop").
- `docs/enemy-prototyping.md:403`: the out-of-energy knockdown note.

## Step 3 — verify

- `grep -rni energy --include=*.gd --include=*.tscn .` should only hit lighting /
  emission properties (`light_energy`, `emission_energy_multiplier`, …).
- Rebuild the class cache, run, and check: jump repeatedly; bump an enemy
  several times (damage every time, subject to the cooldowns); dash; slam;
  toss; heal; the insufficient-power click/shake still fires for slam, toss and
  heal at 0 power.
- Screenshot the HUD: power pips, health pips and heal hint without the bar.

Size: one sitting. The only real decision is the bump replacement in Step 1.
