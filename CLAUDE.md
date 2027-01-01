# CLAUDE.md

This file provides guidance to Claude Code when working with code in this repository.

## Project Overview

**channeling** is a 3D action game in Godot 4 (Forward+), built on a
character-controller foundation. The current phase is **encounter prototyping**: a
CSG blockout level dressed with enemies, breakables and interactables, tuned by
playing, ahead of any mise-en-scène work (textures, lighting, Blender models).

Combat is **bump-based** — you damage things by running into them — not shooting.
A bump needs the player moving *toward* the target (`BumpCombat` ›
`max_bump_angle`) and not being thrown by a hit, so an enemy's lunge never damages
the enemy.
The player has no gun and no attack button. Only `interact` advances dialogue.

Main scene: `main.tscn` (project root), which loads one location scene from
`levels/` (see Locations). The project ships a Godot MCP server
(`mcp__godot__*`); prefer it (`run_project`, `game_eval`, `game_screenshot`) over
raw shell work for verification.

**For building new enemies, read [`docs/enemy-prototyping.md`](docs/enemy-prototyping.md).**
It covers the action system, the component map, testing practice and the traps.

## Project layout

- **`main.tscn`** — the harness: player, HUD, `WorldEnvironment`, music. It holds
  no level content; it instances a **location** scene at startup (see Locations).
- **`levels/`** — `main.gd` (loads the location, swaps it on portal travel,
  registers player + location with `GameManager`), `location.gd` (the optional
  `Location` root script: notes + overrides), `template_scene.tscn` (copy it to
  start a new location), and the locations:
  - `locations/` — the game's places, each a template copy worked on in
    parallel: `cliff-route`, `coppo-cavern`, `ruin-plaza`, `shaft-grove`,
    `sorrow-pool`, `thorn-thicket`. Main's `active_scene` picks which one runs.
- **`placeholder/`** — untextured blockout geometry and placeholder creature
  models.
- **`objects/`**
  - `player/` — third-person player (`player.gd` + `Player.tscn`).
  - `components/` — reusable behaviour components + the `Component` base.
  - `abilities/` — one self-contained scene per slottable player ability, with
    its scripts: `power_slam/` (cut from the player for now — aiming and
    sequence-breaking — but kept as an example), `spin_slash/` (slot 1: freezes
    the player via the body claim, spins the Model a full turn and hits enemy
    HitBoxes in its `HitSphere` once; `SpinSlashVFX` layers a shockwave, motes
    and a staggered ring of slash quads), `toss_explosive/` (slot 2: lobs an
    `ExplosiveOrb` that detonates on a fuse, damaging enemy HitBoxes in its
    radius once each — orb tuning on `ExplosiveOrb.tscn`, throw on
    `TossExplosive.tscn`; `TrailGlow` / `TrailCore` follow it, `Streaks` fly from
    the blast); see Player abilities.
  - `enemy/` — `Destructible` / `Enemy` bases, `actions/` (the AI action library),
    concrete enemies, the blast system, movement patterns.
  - `breakables/` — `Breakable` base + Mushroom 1.
  - `interactables/` — bounce mushrooms (no base class; see below).
  - `interaction/` — `Interaction` + its step nodes (talk to NPCs; see below),
    and `key-items/` (pickup scenes such as `SmolderingEmber`; see Key items).
  - `level/` — `TriggerRegion`, `Portal`, level-authoring pieces.
  - `cutscene/` — `ExampleCutscene` (an Interaction; see
    below), `RespawnCutscene` (see Player › Respawn), `ActorDriver`, `LookAtTarget`.
  - `pickups/`.
- **`autoloads/`** — `Events`, `GameManager`, `Cinematic`, `Inventory`.
  `mcp_interaction_server.gd` is injected per-run by the MCP tool, not a project
  autoload; **treat its warnings as noise** when triaging.
- **`ui/dialogue/`** — `DialogueUI` (DialogueBox + PromptBox), instanced in Main's HUD.
  The DialogueBox is a port of the prototype's `.interaction-card` (CSS px × 1.5):
  portrait left, 750 px card right, speaker name over its top edge, keycap on the
  corner, blinking ▼ above it, light vignette. The card grows upward for long text
  and centres when there is no portrait. Dark card = a person, light card =
  narration and choices.
  The PromptBox is a port of the Svelte prototype's `.interaction-prompt` (CSS px
  × 1.5): a prompt written `[O] Examine` shows "Examine" in the box and "O" on the
  keycap. Keys are left out for now (prompts are plain "Examine", and PromptBox's
  `default_key` and DialogueBox's `continue_key_text` are empty, which hides both
  keycaps) until the hints can follow the
  active input device. Its font is `assets/fonts/SourceSans3-Regular.ttf`.
- **`ui/portal_label/`** — `PortalLabel`, instanced in DialogueUI: the PromptBox's
  look without a keycap, showing the nearest portal's `label_text`.
- **`ui/styles/`** — pieces shared by both boxes: `keycap.tres`,
  `interaction_gradient.tres`, `rounded_mask.tres` (clips the gradient's corners).
- **`assets/fonts/`** — `InriaSerif-Italic` (speaker names, HUD labels, key-item
  text: white with a soft brown drop shadow), `InriaSerif-Regular` (dialogue body),
  `SourceSans3-Regular` (prompts and keycaps).
- **`ui/key_items/`** — `KeyItemsUI` (HUD thumbnails + inspect mode), its glow and
  vignette shaders; instanced in Main's HUD.
- **`resources/`** — data resources (`.tres` + their scripts), one folder per kind:
  `items/` (KeyItems), `flags/` (derived-flag rules), `spells/`, `creatures/` (CreatureProfiles). **New
  item/weapon/spell data goes here**, not next to the scene that uses it.
- **`vfx/`**, **`ui/`**, **`assets/`**, **`addons/`**, **`explores/`** — as named.

## Running & Tooling

- **Run**: `mcp__godot__run_project`. **Editor**: `mcp__godot__launch_editor`.
- **Godot 4.8, Forward+.** GDScript with **typed declarations throughout**;
  untyped is a warning.
- **Display:** stretch mode `canvas_items` (expand), so the 2D layers — including
  the screen posterize/dither in Main › ScreenEffect — draw at native screen
  pixels, while `rendering/scaling_3d/scale` keeps 3D cost down. Don't go
  back to `viewport` stretch: its non-integer upscale smears the 1-pixel dither.
  The dither's cell size follows screen height (`dither_reference_height`) and
  always rounds to whole pixels.
- `run_project` then `game_eval` in **separate turns** — the MCP server needs a
  moment to connect, so calls batched with `run_project` fail with "Not connected".
- Break-on-error is on; a parse error in eval-injected GDScript pauses the game.
  Keep eval snippets short and explicitly typed.

### Class-cache / `.uid` gotcha (read before adding a `class_name`)

A freshly written `.gd` with a new `class_name` will **not** register from a bare
`run_project` — `extends NewClass` fails with *"Could not find base class"*. Fix:

```bash
/Applications/Godot_4.8.app/Contents/MacOS/Godot --headless --editor --quit-after 400 --path .
```

This rebuilds `.godot/global_script_class_cache.cfg` and runs fine alongside an
open editor. It also **writes the script's `.uid` file** — read the token from
there when a hand-written scene needs to reference the script. **Don't invent
UIDs by hand**: Godot only accepts ones it generated (a 64-bit id in its own
base-35 spelling), so a made-up token is silently replaced in the editor's cache
while the `.uid` file keeps the stale text, and references drift apart. The same
goes for new `.tscn` headers — omit `uid=` and let the editor assign one, or run
the rebuild and copy what it wrote.

## Architecture

### Autoloads

- **`Events`** — signal bus: `player_killed`, the cutscene bracket,
  `interaction_prompt_shown` / `interaction_prompt_hidden` /
  `interaction_started` / `interaction_finished`, and
  `enemy_hp_changed` / `enemy_damaged` / `attack_hit`.
- **`GameManager`** — runtime refs + **level restart** (deferred
  `reload_current_scene()` behind a re-entrancy guard). Triggers: player death,
  falling below `fall_limit_y`, and the `restart` action. Also holds, for the
  whole session: the Play From Here overrides (spawn point + `location_override`),
  the last portal trip (`record_travel()` → `location_override` +
  `spawn_name_override`, so a restart returns to the door you came through), and
  story `flags` (`set_flag` / `has_flag`).
- **`Cinematic`** — the letterbox bars and a full-screen fade (`fade_out()` /
  `fade_in()` / `clear_fade()`, drawn over the bars). `show_bars()` / `hide_bars()` move only
  the bars (what interactions use); `hide_hud(self)` / `show_hud(self)` fade the
  HUD (every CanvasLayer in the `hud_layer` group: CombatUI, KeyItemsUI; dialogue,
  prompts and portal labels stay). Claims are per owner and end when the owner
  leaves the tree. On an Interaction, tick `hide_hud`. `begin()` / `end()` also emit the
  `cutscene_started` / `cutscene_finished` freeze, for code that wants both.
- **`Inventory`** — the player's key items for the session (`add` / `remove(id)` /
  `has(id)` / `get_items()`), announced on `Events.key_item_added` /
  `key_item_removed`. See Key items.

### Locations (`levels/`)

`main.tscn` is a harness; each playable place is its own `.tscn`. `Main`'s
`active_scene` (`PackedScene`) names the location to play — swap it in the
Inspector. At startup `main.gd` instances it as a child of Main, moves the player
to its `PlayerSpawn` marker if it has one, and registers it with `GameManager`.
Restart reloads `main.tscn`, which re-instances the same location.

A location owns everything that belongs to the place, so nothing leaks between
locations:

```
<Location> (Node3D root — required; Location script optional, see below)
├── PlayerSpawn (Marker3D)     optional default spawn; else the player's spot in main.tscn
├── NavigationRegion3D         required if it has enemies — see below
│   └── geometry (Enemies, Items may sit here too — see the bake note)
├── EnemyCoordinator           optional; enemies opt in via coordinator_path
└── lights, LightmapGI, Cutscenes, TriggerRegions
```

Shared things (player, HUD, environment, music) stay in `main.tscn`.

**The `Location` root script** (`levels/location.gd`, on the template's root)
holds `notes` — what the place is for and what to try next, for picking a level
back up after working on another — and **overrides** of what Main shares:
`environment` (replaces the WorldEnvironment's), `music`, `ambience` (a second
looping bed on Main's `AmbiencePlayer`, under the music; none by default) and
`fall_limit_y`
(with `override_fall_limit`). Empty or unticked means "keep Main's". Main applies
them on every load and restores its own defaults when a location sets none, so
nothing leaks into the next location; GameManager keeps its Inspector value in
`default_fall_limit_y` for that. A plain Node3D root still works and gets all
defaults. New override: export it on `Location` (empty = keep Main's), then apply
and restore it in `Main._apply_location_overrides()`.

**Starting a new location:** duplicate `levels/template_scene.tscn` into `levels/locations/` (the tree
above, plus a 32×32 floor and a sun) with **Duplicate… in the FileSystem dock**,
not Finder — Godot gives the copy a fresh scene UID, a Finder copy shares the
template's and the two get confused. Then rename the root, fill in its notes, bake the
NavigationRegion3D, and point `active_scene` at it. The template's navmesh ships
unbaked — every copy reshapes its geometry and must bake its own anyway. It is a
copy, not an inherited scene: changing the template later does not touch
locations already made from it.

**Portals** (`objects/level/Portal.tscn`) link locations. Each has a
`target_scene` (a file path — a `PackedScene` export would make two locations that
link to each other load each other forever) and a `target_spawn`, the **name** of
a node anywhere in the target location. So a location takes as many entry points
as it needs: a Marker3D per door, named for where it leads from (`FromCave`), and
the default `PlayerSpawn` for a fresh start. The spawn's -Z is the arrival facing;
aim it away from the return portal.
`label_text` ("To Lower Gatehouse") shows at the bottom of the screen while the
player is within `label_distance` and facing the portal; empty = none.

Walking in calls `Main.travel()`, which fades to black (`Cinematic`), swaps the
location while the screen is dark, holds briefly and fades back in (Main ›
Portal transition: `travel_fade_out` / `travel_hold` / `travel_fade_in`; the
player is held by a scripted move until the fade-in starts, and a restart
mid-trip clears the fade). The swap is in place — the player
node survives, so HP and energy carry over (`Player.place_at()` sets position and
facing). `GameManager.record_travel()` remembers the location and spawn, so dying
after a trip restarts at the door you came through, and clears any Play From Here
point (it belonged to the location you left). Guards: a portal ignores the player
until it has seen them outside it, so arriving inside a return portal can't
bounce; it won't fire during a scripted move, whose owner may be freed by the
swap; a spawn name that doesn't exist warns and falls back to `PlayerSpawn`.

**Where things sit vs. the navmesh.** A NavigationAgent3D uses the world's shared
navigation map, which every NavigationRegion3D publishes into — an enemy does
*not* need to be under a region to path on its navmesh (one can
live under a `Cutscenes` node). A region's children only matter as **bake
input**. Bake from **Static Colliders on layers 1 and 7** (`geometry_parsed_geometry_type
= 1`, `geometry_collision_mask = 65`; the template ships this way): the default,
"Mesh Instances", treats every visible mesh under the region as an obstacle, so an
enemy, prop or pickup placed there carves a permanent hole around its spawn
point. With static colliders the navmesh is exactly what the player can stand on.
The bake's `cell_size`/`cell_height` can be finer than the navigation map's
(`navigation/3d/default_cell_size`, 0.25): harmless with one region per location,
but match them if separately baked regions must connect.

**Enemies need a baked navmesh.** With no `NavigationRegion3D` the nav map is
still valid and synced but empty, so `map_get_closest_point` returns the world
origin: a knocked-back enemy is snapped to `(0,0,0)` by `MovementComponent`,
`NavWanderMovement` herds wanderers there, `is_navigable()` reports everything
off-mesh, and chase never moves. Breakables and interactables don't care.

**Play From Here** (`addons/play_from_here/`, hold J + left-click in the 3D view)
always launches `main.tscn`. It records the clicked point *and* the scene being
edited; Main loads that scene in place of `active_scene`. So J-click inside a
location file plays that location with the player and HUD — but J-clicking in a
non-location scene (e.g. `Player.tscn`) would try to load it as a location.

**LightmapGI bakes** write into the `LightmapGIData` already assigned. A location
saved from an existing branch inherits that file; clear `light_data` on a new location's LightmapGI before its
first bake or it will overwrite another location's lightmap.

### Player (`objects/player/`)

Third-person `CharacterBody3D`, mouse/keyboard and gamepad interchangeable. The
body never rotates: look lives on a `CameraPivot`, facing on a `Model` child.
Rig: `Player → CameraPivot → SpringArm3D → Camera3D`, plus `Model`, `BumpCombat`,
`LockOnComponent`, `PlayerAnimator`, the fixed abilities (`DashAbility`, `HealAbility`) and
`AbilitySlots` (holding `SpinSlash` in slot 1 and `TossExplosive` in slot 2).

**Player abilities** (`PlayerAbility`, `objects/components/player_ability.gd`)
come in two kinds. **Fixed** ones (Dash, Heal) sit directly on the player and
read their own `input_action`. **Slotted** ones are children of **`AbilitySlots`**
(`ability_slots.gd`), leave `input_action` empty (AbilitySlots clears and warns
if not), and are fired by the slot buttons in `slot_actions` (`ability_1`,
`ability_2`). Every child of AbilitySlots is *owned*; `starting_loadout` (paths
to those children, one per slot) says what's *equipped*. `equip(slot, ability)`
swaps if the ability is already in another slot, `unequip(slot)`,
`add_ability(ability, slot)` adopts a newly instanced one, and
`loadout_changed(slot, ability)` is for a HUD. Owned abilities are never freed —
one unequipped mid-cast finishes normally, and cooldowns keep running — because
freeing an ability that holds the body claim would freeze the player.
A slotted ability is its own scene under `objects/abilities/` carrying its tuning
and helper nodes (PowerSlam's arc is its `Trajectory` NurbsPath3D child; its
local transform is read as player-local space). Abilities resolve the player by
ancestry, not parent, and reach the rig with **player-relative** paths through
`player_node(path)` (`^"Model"`, `^"CameraPivot/SpringArm3D/Camera3D"`,
`^"BumpCombat"`) — never `../` paths, so moving one between fixed and slotted is
just moving its node. Phase 1 only: the loadout is the Inspector export; owned
abilities and the loadout will move to a session autoload (like `Inventory`) once
abilities can be picked up, since the player node is rebuilt on restart.

**Three distinct ways to move the player from outside** — pick deliberately:

| Method | Overrides velocity | Suppresses input | Use for |
|---|---|---|---|
| `apply_knockback(impulse, duration, bounce)` | yes | **yes** | being hit; the impact must read. `bounce` is `&"hurt"` (default) or `&"attack"` (coming off something you struck) and picks the pose |
| `launch(impulse)` | along the impulse axis only | no | bounce pads, traversal boosts |
| `apply_external_velocity(delta_v)` | adds only | no | sustained pull/push you can fight |

`launch()` cancels existing motion along its axis first, so height is what the pad
promises rather than a function of how hard you fell.
`begin_scripted_move()` / `end_scripted_move()` hand the transform over entirely
(Power Dive, being swallowed) — **anything that starts one is responsible for
ending it**, including on abort, or the player is frozen until a restart.

**Poses** (`objects/components/player_animator.gd`, the Player's
`PlayerAnimator`): each physics frame it takes the first match of Fallen
(`is_dead()`) > DashForward (dash busy) > HurtBounce / AttackBounce
(`get_bounce()`, while a knockback lasts) > RunCycle (grounded and faster than
`run_threshold`) > Idle, and crossfades to that clip on
the model's AnimationPlayer. Gameplay code never plays the player's clips; add a
state there instead. A clip the model lacks shows Idle and warns once. Clips are
Actions in `characters/eu/eu-rig1.blend` (Blender repo), exported with Auto-Rig
Pro into `eu-rig1.glb`. **One-frame poses need Loop on** in the import (else the
crossfade snaps) **and Remove Immutable Tracks off** (else a bone at rest in one
pose stays stuck in the last one). An AnimationTree is planned once there are
walk/run clips to blend. Both are set for the current clips; a new clip needs its
own Loop setting. The halberd hangs on Model › `HalberdSocket`, a
BoneAttachment3D on `RightHand`; adjust its `AuxScene` child to change the grip.
A second copy hangs on `HalberdBackSocket` (`UpperChest`); PlayerAnimator shows one
or the other. `draw_weapons_in` lists the poses with it in hand (dash, both
bounces), `draw_weapons_for` the abilities that also draw it (SpinSlash, which has
no pose), and `hide_weapons_in` the poses that hide it (Fallen); otherwise it is on
the back. It goes back `sheathe_delay` after the move. A cutscene can pin a pose
with `hold_state()` / `release_state()`. Append new states to the END of the
`State` enum: the weapon lists save them as numbers.

The run's playback speed follows the player's: actual speed / `run_clip_speed`
(4.5 m/s, how fast a planted foot travels in the clip). Re-measure it if the
stride changes, or the feet slide. In the air the player shows Idle after
`run_air_grace` (no jump clip yet), and locked-on strafing still plays the
forward run (no strafe clips yet).

**Death**: at 0 HP the player locks control for good, cuts its abilities short
(`set_active(false)`) and lies fallen for `death_hold` (3 s, the last
`death_fade` of it fading to black) while the camera can still be turned; the
restart button skips the wait. A fallen player can't bump, launch, lock on or use
portals, and enemies go back to idle once a swing they had started ends.

**Respawn**: dying anywhere brings the player back at Main › Respawn
(`respawn_scene` / `respawn_spawn`: sorrow-pool's `RespawnAfterDeath`), replacing
the last portal trip and any Play From Here point. An empty `respawn_scene` goes
back to restarting where you last came in. The restart button while alive and
falling off the map still do that. On arrival Main plays the location's
**`RespawnCutscene`** (`objects/cutscene/`; timings on its root): an overhead shot
of the player floating facedown, black, then standing in control. Its own height
is where the body floats; the player stands on the ground below it. Without one,
the screen just fades in.

**Camera feel** (`objects/components/camera_feel.gd`, the Player's `CameraFeel`
child): a trauma-based shake on taking damage (`add_trauma()`) and a dolly push-in
on a landed bump (`punch()`, fired by `Events.attack_hit` with the player as
attacker). The shake uses the camera's lens offsets (`h_offset` / `v_offset`),
since the SpringArm3D rewrites the camera's transform each physics frame; the
punch is subtracted from the spring length in `Player._process` via `get_dolly()`.
Nothing else should write the camera's `h_offset` / `v_offset` (the shoulder
offset moves the spring arm instead).

Also: `hp`, `energy` (regenerates every frame), `spend_energy()` (all-or-nothing),
`restore_energy()`, `take_damage()`.

**Energy** is a small pool (`max_energy`; every HUD row draws one pip per
point of the player's max),
regenerating 1 per second: bump 3, dash 2 (a dash-through
bump is free), jump 0. Keep costs whole: `energy` is a float that fills in
fractions, and the HUD's pips (CombatUI › Energy Pips) show a part-filled point
as charging, not spendable. Tune these in `Player.tscn`, not as overrides in `main.tscn`.

For cutscenes, portals and interactions: control is a **lock count**
(cutscene/interaction signals lock and unlock it; `is_control_enabled()` reports
it and gates `PlayerAbility` / `LockOnComponent`), `place_at(transform)` sets
position and facing in one call, `get_facing_node()` returns the `Model` (what an
`ActorDriver` turns), and `get_camera()` the player's own camera.

Useful constants when tuning forces against the player: `move_speed` 6.0,
`ground_acceleration` 60.0, `air_acceleration` 6.0.

### Destructible family

```
Destructible (CharacterBody3D)        group: destructible
├── Enemy      — activation + brain    group: enemy
└── Breakable  — HP, no brain          group: breakable
```

**`Destructible`** (`objects/enemy/base/fse_destructible.gd`) — lifecycle
`{INACTIVE, ACTIVE, DYING}`, HP, `take_damage(amount, is_blast)`, `destroy()`,
`blast_only`, `hit`/`died` signals, `debug_log`, and the duck-typed
`_dispatch_active(bool)` broadcast to any child exposing `set_active(bool)`.
Virtuals: `_report_damage()` (base is a no-op; `Enemy` emits the `Events` signals,
so a breakable prop doesn't drive the enemy HUD channel), `_label()`,
`_death_message()`.

**`Enemy`** (`base_enemy.gd`) — `profile`, `activation_mode`
(`DISTANCE` / `BUMP` / `MANUAL`), public `activate()`, and the `_on_activated()`
virtual for what waking up looks like. In `BUMP` mode the first hit wakes the
creature (and still deals its damage) — that is what lets something disguise itself.

**Idle movement** is set on the enemy's root: `idle_movement` (a
`MovementPattern`; empty = the creature's own, `stand_still.tres` = guard its
spot) and `patrol_path` (a Path3D in the level). Don't turn on Editable Children
for enemies in a level: it once reset the Manicoppos' collision shapes. See
`docs/enemy-prototyping.md` › Idle movement.

**`CreatureProfile`** (`resources/creatures/creature_profile.gd`, one `.tres` per
creature, e.g. `manicoppo.tres`) — what a kind of creature *is*, shareable across
scenes (the Manicoppo variants). Holds only `display_name` for now (log labels).
Add a field only once two creatures genuinely share it (a sound set, animation
names — see the AnimationLibrary idea below), and never one that silently
overrides a node's own export; HP, speeds and damage stay on their nodes.

**`EnemyHealthPips`** (`objects/components/enemy_health_pips.gd`, `HealthPips` on
`BaseEnemy.tscn`) — a billboarded row of the player's HP pip textures above the
enemy, one pip per HP (enemies are meant to stay at 10 HP or less), hidden until
the enemy is first hit and again on death. Move the node to set the height per
creature.

**`Breakable`** (`objects/breakables/breakable.gd`) — deliberately almost empty.
Its job is to exist as a *type* so a level can ask for breakables without also
getting enemies. Bump-destructible for free via its `hurtbox`-layer `HitBox`.

> **Naming note:** `fse_destructible.gd` still carries an old `Fse*` prefix; its
> class name doesn't.

### Enemy AI

`BaseEnemy.tscn` ships the whole stack — `PerceptionComponent`, `EnemyBrain`, an
empty `Actions` container, `NavigationAgent3D`, `AttackBox`, `DropComponent`,
plus `LocomotionAnimator` (idle/move clips; does nothing until you name them) and
a `BlobShadow` (set `shadow_size` per creature) — so a new enemy inherits a
working brain and only fills in its actions, model and clips.

**Alert:** when the brain leaves WANDER it plays `EnemyBrain`'s `alert_sound`
(empty on the base; the Manicoppo barks) and `alert_animation`, at most once per
`alert_sound_cooldown`. With `hold_during_alert` the creature stands and faces the
player until the clip ends, then chases or fights.

**Creature families** (the Manicoppo variants in
`objects/enemy/enemies/manicoppo-variants/`) each inherit `BaseEnemy` directly —
no BaseManicoppo, since mesh, weapon, actions, clips and sounds all differ and an
inherited scene can't swap out an inherited model. Share through resources and
small scenes instead: a `CreatureProfile`, weapon scenes in `objects/enemy/weapons/`
(which also holds the
Gevi-Dava's `BouncingBomb.tscn`; `Halberd.tscn` carries its mesh and twirl trails; `Spear.tscn` is the
cleaner pattern), and a shared AnimationLibrary of clips, which works across
models that keep the same armature.

**Attaching a weapon:** model it in Blender in its socket bone's space (the
Spear has an identity transform plus a Copy Transforms constraint to
`Socket.R`), export it alone at the origin, and in the creature scene add a
`BoneAttachment3D` as a direct child of the enemy with `use_external_skeleton`
on, `external_skeleton` pointing at the model's Skeleton3D and `bone_name` set
to the socket (SpearMani › `SpearSocket`). Leave Editable Children off on the
model. **The weapon scene's Mesh needs a +90° X rotation**
(`Transform3D(1, 0, 0, 0, -4.371139e-08, -1, 0, 1, -4.371139e-08, 0, 0, 0)`):
the glTF export converts the mesh to Y-up but keeps the bone's own axes, so
without it the weapon points along the bone's +Y turned 90° (the Spear pointed
at the floor). With it, it lands exactly where Blender shows it.

**Manicoppo models and clips** (`assets/models/character/mani/`) come from
Blender as two exports: a mesh glb per variant (`M_spear.glb`, no animations)
and one armature-only `manicoppo-anims.glb` holding every action, imported
**as an Animation Library** (Import Rest as RESET on; loop modes for
Idle1/LeanForward set in its import). All actions live in one Blender
file, `characters/manicoppo/manicoppo-anims.blend`, the only one that exports the
anims glb (its export settings are saved in it); the variant `.blend`s export
mesh and materials only — their old actions are just for testing weights. New
clip = new action there, re-export. The variant scene owns its **own `AnimationPlayer`** (a child of
the enemy, not the one inside a glb) with `root_node` on the model and that
library under the key **`mani`**, so clips are named `mani/Idle1`, `mani/Alert`…
everywhere: Inspector fields, action script defaults, cutscene tracks. Point
`EnemyBrain` and `LocomotionAnimator` at that player.
`SpearMani.tscn` is the worked example, and also sets `root_motion_track` for
root-motion attacks — see `docs/enemy-prototyping.md` › Root motion.
`AxeMani.tscn` uses the library too, on its older model
(`assets/models/test/manicoppo-for-export.glb`, same armature, its embedded clips
switched off in the import). An action that freezes a pose with `speed_scale` 0
must play it with a blend of 0 (ZigzagTwirl does), or the crossfade freezes too.
**Ranged fire is deliberately not on the base**: a creature that throws or shoots
does it from its own `EnemyAction` (`LaunchBombAction`; `ShootAction` for
straight bolts, see `CrossbowMani.tscn` and `weapons/CrossbowBolt.tscn`).

Three ideas hold it together:

1. **Single-writer movement.** `MovementComponent` is the only thing that writes
   velocity/rotation and calls `move_and_slide`. Everything else routes intent
   through one-frame latches — `drive()`, `face_toward()`, `set_facing()` — plus
   `apply_knockback()`. Call them every frame you want control; *stop* calling to
   hand the body back. Precedence: `knockback > drive > pattern`.
   Every move is horizontal and enemy bodies have no collision shape, so height
   comes from the **navmesh**: after each move the body eases to the navmesh
   surface under it, keeping the offset it was placed with
   (`follow_navmesh_height`, on by default — turn off for fliers). That's what
   lets creatures walk ramps and stairs; without it they keep their spawn height
   and burrow into slopes. Anything that moves a creature **vertically** must say
   so for that frame — a `drive()` with a vertical component does it
   automatically; otherwise call `hold_height()` (on the action or the component;
   `GroundPoundAction` does during its hang), or the follow pulls it back down. The offset is only measured once the nearest navmesh
   point is actually beneath the body — for the first frames after a load the map
   answers the world origin.
2. **Perception** — vision cone with sticky loss (grace + hysteresis).
3. **Brain as scheduler** — a small FSM (`WANDER` / `CHASE` / `COMBAT`) that owns
   no behaviour. Behaviours are `EnemyAction` nodes it gathers, weighted-picks and
   awaits. `can_chase = false` for stationary creatures. **An empty `Actions`
   container keeps the brain in WANDER**, so the AI rides on the base without
   changing anything that doesn't opt in.

See [`docs/enemy-prototyping.md`](docs/enemy-prototyping.md) for the action
contract, the cancellation rule and the full action library.

### Interactables

**There is no `Interactable` base class, on purpose.** Being interactable is a
*capability* you bolt onto any body — so `BouncePadComponent` can sit on a
mushroom today and a door or an enemy's head tomorrow, with no inheritance to
negotiate. Interactables have no HP and are not destructibles.

`BouncePadComponent` proves "the player arrived from above" with **geometry** (its
volume sits above a solid cap) rather than by testing downward velocity — Godot
reports area overlaps from the previous physics step, by which time
`move_and_slide` has already zeroed the lander's velocity.

### Interactions (`objects/interaction/`)

Talking to an NPC, reading a sign. Ported from Nightbloom v1's DialogueTrigger. An
`Interaction` (Area3D; its script defaults it to layer 0 / mask 2, since
Area3D's own mask 1 never sees the player, and it warns if the mask lacks layer
2) shows a prompt while the player is inside it;
pressing `interact` emits `Events.interaction_started`, which freezes the player
exactly like a cutscene, then runs its **`InteractionStep` children top to
bottom**, awaiting each, closes the dialogue box, returns the camera and emits
`interaction_finished`. `ExampleNPC.tscn` shows a full one. The dialogue box
closes whenever a run of SaySteps ends and the next step isn't one (Say →
Timeline → Say exits and re-enters); back-to-back SaySteps share one open box.

Steps (`steps/`): `SayStep` (speaker, portrait, `lines` array — the DialogueBox
types each out; press to reveal, press again to advance; tick `narration` for
the narrator: light card, no speaker name, the previous portrait kept but dimmed), `CameraStep` (blend to a
Camera3D in the level, optional `look_at_target`), `SoundStep`, `AnimationStep`,
`WaitStep`, `ReceiveKeyItemStep` (an NPC hands over a KeyItem), `EventStep` (sets a GameManager flag and emits `fired` — connect it in
the editor for any state change), `PickupStep` (takes a KeyItem; see Key items),
`UseKeyItemStep` (offers a held KeyItem with a Give/Keep choice; see Key items),
`TimelineStep` (plays an AnimationPlayer clip
and waits for it to end; to aim a camera at something, give the camera a
`LookAtTarget` child). New beat = extend `InteractionStep`, override
`run()`, await inside it to hold the sequence. A step that talks through the
DialogueBox overrides `uses_dialogue_box()` to return true, so a run of them
shares one open box. A step can call `interaction.end_early()` to skip the steps
after it; the normal wrap-up (box, camera, `finished`) still runs. That is the
only branching: steps don't jump.

**Choices:** `DialogueBox.ask(speaker, portrait, question, options) -> int` types
the question, then lists the options (first one highlighted). Up/down or
left/right (`ui_*`, `move_*`, d-pad) moves the highlight; only `interact` picks,
after a short `choice_input_delay`, so mashing through dialogue can't choose.

**Cutscenes are Interactions.** `start_on_enter` starts on walking in (no prompt;
re-arms only after the player leaves), `letterbox` slides the Cinematic bars in
for the duration, and a `TimelineStep` carries anything that needs exact timing —
camera cuts keyed on `current`, FOV pulls, audio tracks. The clip needs no
"finish" key: the sequence moves on when it ends, then blends back to the player
(any camera the timeline cut to is put back afterwards). Timed choreography goes
in the timeline; anything that waits on the player (dialogue) goes in steps
around it. See `objects/cutscene/ExampleCutscene.tscn`.

**Cutscenes started by story state:** `start_when_available` starts an Interaction
as soon as its flags allow, wherever the player is (no collision shape needed; the
editor's missing-shape warning is harmless), after any running conversation ends.
ruin-plaza's `WaterwayCutscene` is the example: `required_flag waterway_restored`,
`unless_flag waterway_flowing`, and an EventStep sets `waterway_flowing` mid-shot,
which the FlagSpawner watches. So an interrupted reveal plays on the next load, and
a finished one never repeats. One shot and one event = plain steps; use a
TimelineStep when cuts or zooms need exact timing.

Camera transitions (Interaction › Camera) come in both directions, each `BLEND`
(sweep around the player), `FADE` (to black, switch while dark, fade back in) or
`CUT`, with their own blend / fade / hold times:
- **`camera_enter`** shapes the *first* switch away from the player's camera,
  whichever step makes it — a `CameraStep`, or a `TimelineStep` whose clip keys
  a camera `current`. Later switches between level cameras use the CameraStep's
  own `blend_time`. Steps make that first switch through
  `begin_camera_switch()` (await; fades out) → switch → `end_camera_switch()`
  (blends in / fades back in); a TimelineStep doesn't await the end, so the clip
  plays on underneath, and leaves FOV to the clip.
- **`camera_return`** takes the view back to the player at the end. FADE also
  drops the letterbox while dark, and is skipped when no step moved the camera,
  so a plain conversation never flashes to black.

**Cutscenes with actors** — ruin-plaza's `TutorialPoolCutscene` is the worked
example; it is built in the level, so its timeline can reach the placed enemy and
be scrubbed against the real geometry. Any actor — enemy, NPC, **the player** — is puppeted the same way: a
`PathFollow3D` (`rotation_mode` Y; -Z faces along the path) carries an
**`ActorDriver`**, the timeline keys the follower's `progress_ratio`, and keys the
driver's `driving` **on at the start and off at the end**. The driver copies its
position and facing onto the actor (`actor` path, or `actor_group` such as
`player` when a cutscene file can't reach it by path); facing goes to the actor's
`get_facing_node()` if it has one (the player's `Model` — the body never rotates),
else the actor itself. It's off by default on purpose: a RemoteTransform3D pushes
for as long as it exists and pins its target forever.

The actor must not be moving itself: an enemy asleep in `MANUAL` activation (a
`FlagWakeEnemy` wakes it afterwards, see below), or the player held
by the Interaction's **`puppet_player`**, which claims `begin_scripted_move` for
the run and releases it on finish and when freed mid-run. Clips play on an
**animation playback track** aimed at the actor's AnimationPlayer (plus a method
key setting `playback_default_blend_time` so switches crossfade). Pace walks at
the actor's in-game speed (3 m/s for the Manicoppo) or feet slide, and end paths
on the navmesh. Note the player snaps to its path start at the clip's first frame
— put an enter FADE over that. The driver reports its speed to the player
(`set_driven_speed`), so a puppeted player runs or stands by itself; walk it at
4.5 m/s, and don't key its clips.

**`FlagWakeEnemy`** (`objects/level/flag_wake_enemy.gd`) is how a cutscene borrows
a normal enemy: it sleeps (`MANUAL`) until `flag` is set, then wakes by distance as
usual. An EventStep at the end of the cutscene sets the flag, and the Interaction's
`unless_flag` is the same one. Hitting the enemy or entering `wake_region` (the way
in that misses the cutscene) sets it too, and a flag set on load wakes it, so it is
never left asleep.

**`LookAtTarget`** (child of a Camera3D) keeps the camera aimed at a node (or a
group) every frame while it's active, optional `smoothing`; it stands aside while
an Interaction blend owns the camera, and a blend *into* a tracking camera lands on
the LookAtTarget's aim (read every step) rather than the camera's placed rotation,
so there's no snap when it takes over. Parent the camera to a PathFollow3D for a
tracking shot — TutorialPoolCutscene's CamB rides the player's follower behind the
shoulder and looks at the approaching Manicoppo.

**Hand-writing transforms in `.tscn`:** Godot writes a `Transform3D` basis **row
by row** (`x.x, y.x, z.x, x.y, …`), not axis by axis. Getting it backwards
inverts the rotation — a camera aims mirrored — and a 180° yaw test can't catch
it, because that rotation is its own inverse.

**Give every timeline a `RESET` animation** keying its cameras' `current` to
false and FOVs to their authored values. Previewing a clip in the editor really
sets the animated properties, and saving mid-preview stores them — a camera saved
`current = true` steals the view the moment the location loads. The editor
restores RESET values before saving, so check them: Godot fills a new RESET key
with the value at the moment you key the track, so a camera that was current then
gets RESET to *true*. `TimelineStep` also checks on load, warns, and hands the
view back to the player.

State: `GameManager.flags` (`set_flag` / `has_flag`) live for the session and
survive restarts. `once_flag` makes an interaction happen once and sets the flag;
`required_flag` gates one on it — pair two Interactions on one NPC for "first
meeting" then "follow-up". `unless_flag` hides one while a flag is set but, unlike
`once_flag`, never sets it on finishing: use it when something inside the
interaction decides (a given item), so declining leaves it repeatable.
`one_shot` only lasts until the location reloads. `GameManager.set_flag` emits
`Events.flag_changed` when a value changes.

**Derived flags** — a flag computed from others. Each is a `FlagRule` (`result`,
`requires`: true while all of them are) in the one list
`resources/flags/flag_rules.tres`, which GameManager re-checks on every flag
change. `waterway_restored` (both ruin-plaza waystones repaired) is the example.
Use one when several things care about the same combination; they all read the
result as an ordinary flag. Never set a `result` by hand, and don't make rules
circular.

**`FlagSpawner`** (`objects/level/flag_spawner.gd`, Node3D) instances its `scene`
as a child while every one of its `flags` is true: checked on load and on `flag_changed`, so
world changes driven by story state survive restarts. Prefer it over spawning
from an `EventStep`'s `fired`, which is forgotten on reload. A spawned scene whose
root has `play_appear()` gets it called when it appears during play, not on load
(`objects/spawn-ins/Waterway.tscn` flickers on by animating the water shader's
per-instance `reveal`). Its counterpart
**`FlagDisableCollision`** (`objects/level/flag_disable_collision.gd`) turns
collision off while a flag is set — its `targets` (shapes or bodies), else its
parent's shapes. Pair it with the Interaction's `unless_flag` to retire an NPC:
`objects/interaction/locations/thicket/DeceasedSoldier.tscn` does both on `fed_spore_to_soldier`.
**`FlagAnimation`** (`objects/level/flag_animation.gd`) plays a clip when a flag is
set, or jumps to its end if the flag was already set on load.
`objects/interaction/locations/fortress/UpperGate.tscn` uses both nodes: a
`UseKeyItemStep` takes the key and sets `opened_upper_gate`, the door sinks and its
collision goes.

Details that matter: only one interaction holds the prompt at a time (static
arbitration, first in range wins); the press that ends a conversation must be
released before it can restart; an Interaction freed mid-run (restart, travel)
still hands control back in `_exit_tree`. Player control is a **lock count**
(`_lock_control` / `_unlock_control`), so a cutscene and an interaction can't
release each other; `Player.is_control_enabled()` gates `PlayerAbility` and
`LockOnComponent`, which read input themselves. Enemies are NOT paused during a
conversation — place NPCs where nothing will attack.

### Key items

A **`KeyItem`** (`resources/items/key_item.gd`; one `.tres` per item in
`resources/items/`) has `id`, `display_name`, `description` and `icon` (a
cut-out with transparency — the selection glow follows its alpha). Items are
unique and compared by `id`.

The **`Inventory`** autoload holds them for the session, like `GameManager.flags`:
they survive death and restarts (the player node doesn't, which is why it isn't
on the player).

**Pickups** are ordinary Interaction scenes (`objects/interaction/key-items/`,
e.g. `SmolderingEmber.tscn`) whose steps end in, or include, a **`PickupStep`**.
It adds the item, sets `got_<id>` (or its `got_flag`), hides the item scene and
stops it blocking right away, but only **frees it on `Interaction.finished`**
(the Interaction is its child; freeing it mid-run would skip later steps and snap
the camera). On load, a PickupStep whose flag is set frees its scene, so a taken
item never respawns, even after it's been given away. `item_root` defaults to
the Interaction's parent. It plays `sound` on pickup (default
`assets/sounds/clothing-rustle.wav`, non-positional; clear it for silence).

**`KeyItemsUI`** (Main › HUD) shows a thumbnail per item in the lower left
(pop-in on pickup, rebuilt from the Inventory on load). `key_items_inspect`
(U / Square) toggles inspect mode: a vignette, `key_item_prev` / `key_item_next`
(arrows / d-pad) pick an item, which grows with a white glow
(`icon_glow.gdshader`) while its description shows as a serif italic subtitle;
"Nothing carried" when empty. A hint under the thumbnails reads "[U] Items" /
"[U] Close" (`open_hint_text` / `close_hint_text`) and hides while an
interaction or cutscene holds the player. The player keeps moving; it won't open while
control is locked and closes on `interaction_started` / `cutscene_started`.

**Receiving items from an NPC:** `ReceiveKeyItemStep` adds its `item`, sets
`got_<id>` and plays the sound, touching nothing in the world; it does nothing if
the flag is already set. `PickupStep` extends it to also remove the item's scene,
so never put a PickupStep on an NPC. Gate the first conversation with
`unless_flag got_<id>` and a follow-up with `required_flag got_<id>`:
`objects/interaction/locations/fortress/Wardress.tscn`.

**Giving items:** `UseKeyItemStep` offers its `item` if the player holds it
("Give the {item}?", Give / Keep, the item's icon as portrait). Give removes it,
sets `given_flag` and emits `given`, and the next steps run. Keep, or not holding
it, ends the interaction (`continue_if_declined` / `continue_if_missing` to go
on instead). `objects/interaction/locations/thicket/BabyBird.tscn` is the worked example:
- `Interaction` (`unless_flag gave_ember_to_bird`): describe → offer → thank.
- `InteractionWarm` (`required_flag gave_ember_to_bird`): the follow-up.
- `WhereEmberShouldGo` is a FlagSpawner showing `objects/ember.tscn` once given.

### Loot

`DropComponent` lives on the thing being broken, not on the player. Two separate
knobs because they're separate mechanics: **death loot** (`death_min`/`death_max`,
auto-connected to `died`) and **shake-loose** (`bump_chance`, called duck-typed by
`BumpCombatComponent` on a hit the target survived).

### Blast / explosions

One `Blast` class serves enemy deaths and hostile ordnance. `damages_player` is
**off by default** — the unification is in the code, but whether a given blast
hurts the player stays per-blast, so enabling it globally can't silently change
every existing encounter. Bombs and ground pounds set it true.

### Trigger regions

`TriggerRegion` is a level-authored volume, placed independently of any creature.
It gates actions (`EnemyAction.required_region`) **and feeds alertness** — the
latter is the part that's easy to miss: perception needs line of sight, so a
creature shelling a courtyard from behind a wall would otherwise never notice the
player. The brain collects regions from the actions that reference them.

### Input map (`project.godot`)

Keyboard + gamepad throughout. `move_*` (WASD **and** IJKL), `jump`, `look_*`,
`lock_on` (currently unbound, so lock-on is unreachable), `dash` (H / R1), `heal` (P / Triangle),
`ability_1` (`;` / L1), `ability_2` (`'` / L2), `interact` (O / E / X),
`restart` (R / Share), `key_items_inspect` (U / Square),
`key_item_prev` / `key_item_next` (← → / d-pad left, right). `jump` is Space /
Circle. Pad names are PlayStation's (X = the bottom button). The d-pad is for
menus only; R3 is free and R2 is reserved for consumables.

### Collision layers

| # | Name | Used by |
|---|---|---|
| 1 | `environment` | static world, **and solid enemies/interactables that block** |
| 2 | `player` | the player body |
| 3 | `hurtbox` | `HitBox` areas on enemies **and breakables** |
| 4 | `player_projectile` | player projectile areas |
| 5 | `enemy_projectile` | enemy projectile areas |
| 6 | `pickup` | PowerDrops |
| 7 | `set_dressing` | large props the **camera arm ignores** (`spine-pillar.glb`) |

Layer 7 behaves like `environment` for the player, navmesh bakes and enemy sight,
but the SpringArm3D's mask leaves it out, so props don't shove the camera in. Blob
shadows ignore it too. Set it on the .glb: Import dock › Use Name Suffixes **off**
(a `-convcol` name would add a second collider on layer 1), then Advanced Import
Settings › the mesh › Physics on, Simple Convex, Layer 7.

Layer 3 is `hurtbox`, not `enemy` — breakables and props need it too. Enemy
*bodies* are `collision_layer = 0` (the player runs through them, which is what
makes a bump land cleanly); set layer 1 only when something should physically
block, like the Essurou.

### Terrain material (`vfx/shaders/terrain.gdshader`)

Level ground and rock, on CSG or baked meshes, with no UVs: triplanar from world
position. `vfx/materials/terrain.tres` is the first set; duplicate it for another
area's look. Four layers (Rock everywhere, then Talus, Sand, Mud in patches of 3D
noise); `*_slope` thins a layer on faces steeper than Slope's angles, so walls and
ceilings go to rock. Put it in a CSGCombiner3D's **Material Override** and every
shape under it gets it. Turn on `object_space` for anything that moves, or the
texture slides across it. Ported from the Ucupaint material in the Blender repo's
`tools/tetro-reference.blend`; Blender's AgX view mutes colour, which Grade
(`saturation`, `brightness`) stands in for. Textures: `assets/textures/terrain/`.
**Corner** softens inside corners (wall meets floor or wall): `corner_soften` lights
them as if rounded, `corner_climb` lets the ground drift up the wall and
`corner_breakup` makes that line wavy. It only shows on baked CSG (see below);
live CSG keeps hard corners. Test scene: `explores/ideal_workflow.tscn` (ramps at 15/30/45/60 degrees for tuning Slope).

### Indoor material (`vfx/shaders/terrain-indoor.gdshader`)

The same workflow for built rooms; set is `vfx/materials/terrain-indoor.tres`,
textures in `assets/textures/indoor/`. A face's angle makes it floor, wall or
ceiling (`floor_angle`, `ceiling_angle`), each with its own texture, size and tint.
Floor Grunge shows only on floors, Wall Grunge on walls and ceilings, in patches of
3D noise. Floors and ceilings project straight down and walls from the side, never
blended, so tile and block lines stay clean. On baked CSG, `corner_soften` rounds
the lighting and `corner_grunge` gathers grunge in inside corners; `corner_climb`
(0 = off) lets Floor Grunge up the foot of a wall. Prototype:
`explores/explore-csg/indoor-terrain.tscn`. Where two smooth curved CSG shapes touch
(a round column into a vault), CSG averages their normals and shading smears: turn
Smooth Faces off on one.

### Baking CSG (`addons/csg_bake/`)

Block a level out in CSG in **its own scene**, then press **Bake CSG** in the 3D
toolbar: it writes `<scene>_baked.scn` beside it, and the level instances that.
Each top-level combiner becomes one piece (StaticBody3D with a mesh and concave
collision), keeping its place, Material Override, collision layers and groups.
Everything else in the CSG scene (lights, spawns, props) is left out, and so is
hidden CSG. Use one combiner per area, so off-screen ones are culled. Shift-click
adds lightmap UVs. Never edit a baked scene: change the CSG and bake again, then
re-bake the level's navmesh. If the material has a `corner_soften` uniform
(both terrain shaders), `csg_corners.gd` also cuts the visible mesh finer near inside corners
and stores each corner's distance and rounded facing in the vertex COLOR;
collision keeps the plain mesh. It only finds corners within one combiner, not
where two combiners touch. Bakes from before this need baking again to get it.
Instance it at the level's origin, or world-projected
materials (terrain) won't line up with the CSG scene. `csg_baker.gd` does the work
and runs in-game too, for testing; it refuses to overwrite a scene it didn't bake.

### Wind sway (`vfx/`)

Plants and other soft props sway via `vfx/shaders/wind_sway.gdshader`, a port of
the Blender `WindSway` geometry-nodes modifier (vertex displacement, whole mesh,
rooted at the bottom unless `anchor_at_top`).

- **The wind is global**: Project Settings › Shader Globals › `wind_direction`,
  `wind_strength`, `wind_turbulence`, `wind_loop_length`, `wind_gust_waves`,
  `wind_flutter_speed`. Change it at runtime with
  `RenderingServer.global_shader_parameter_set()` (never `_get` outside the
  editor — it errors).
- **Opt a model in per .glb**: Import dock › Import Script ›
  `vfx/wind_sway_import.gd`, Reimport. It writes one shared material per source
  material next to the model (`<model>_wind.tres`, or
  `<model>_<material>_wind.tres` when there are several) and points the model at
  it. Every placed copy shares it; copies sway out of step via
  `seed_from_position` (plus an optional per-node `seed` instance parameter).
- **Reimport refreshes** albedo texture/colour, roughness, emission and the mesh
  height bounds from the glb; **it keeps** the per-model tuning in the `.tres`
  (`anchor_at_top`, `falloff_power`, `flutter_scale`, `lean`, `strength_scale`,
  `turbulence_scale`, `size_response`, `seed_from_position`, `alpha_scissor`). Normal maps etc.
  are dropped — the shader doesn't have them.
- Wind direction and distances (strength, lean, turbulence) are world-space, so
  a rotated copy still bends downwind. How far a **scaled** copy bends is
  `size_response`: 0 = the same metres at any size, 1 = in proportion to its
  scale, 0.5 = a 10× copy sways ~3× as far. Tune `strength_scale` for scale-1
  copies first. Blender is Z-up: its `(x, y, z)` wind direction is
  `(x, z, -y)` here.
- **Check the link after an in-editor reimport.** Once (viney-mushroom), an
  editor reimport saved copies of the wind materials inside the `.glb`'s import
  instead of linking the `_wind.tres` files, so `.tres` tuning silently did
  nothing. In game, a surface's material `resource_path` should end in
  `_wind.tres`, not `.glb::ShaderMaterial_…`; a headless reimport (below)
  relinked it.
- Headless reimport: `Godot --headless --import --path .` (touch the .glb first
  if its import settings didn't change).

### Pale lines on UV seams (`vfx/uv_padding_import.gd`)

White hairlines along a painted model's edges, seen from a distance or at a
shallow angle, are the texture's blank background bleeding in through the
mipmaps: Ucupaint bakes only a 5 px margin around each UV island, on near-white.
Not SSAO, anti-aliasing or the dither.

- **Fix per .glb**: Import dock › Import Script › `vfx/uv_padding_import.gd`,
  Reimport. It fills everything outside the UV islands (albedo and emission) with
  the nearest painted colour and stores that texture inside the imported model;
  the extracted `.png` stays as exported. Survives re-exports.
- Skips textures whose UVs leave the 0-1 square (tiling).
- A .glb takes one import script, so a **wind-sway model can't also use this**:
  rebake it in Ucupaint with a 32-64 px margin instead (double for 2048).
- Compresses for desktop GPUs (S3TC) only.

### Trails (`Trail3D`, Godot 4.8+)

Use the built-in `Trail3D` for trails. The ribbon follows the node's movement;
gradient and width-curve x = 0 is the head. Billboard alignment (default) ignores
the owner's tumbling; Local is for blades: the ribbon's width runs along the
node's **local X** and stays in metres even under a scaled model (tested in 4.8).
The `TwirlTrail` / `TwirlTrailTip` in `objects/enemy/weapons/Halberd.tscn` (the
Manicoppo's halberd) are the example — ZigzagTwirl's `weapon_trails` switches them. Built-in materials clamp colours to SDR,
so layer two additive trails (wide colour + thin hot core) for glow. To end one,
set `emitting = false` and keep it alive for its `lifetime` — turning `emitting`
back on clears it.

**`StreakBurst`** (`vfx/particles/StreakBurst.tscn`) throws a ring of Trail3D
streaks on `play()`; visual only. Its owner must outlive `get_duration()`, or tick
`free_when_done`.

### Blob shadows (`objects/components/blob_shadow.gd`)

`BlobShadow` (a `Decal`) gives a body a soft oblong "you are here" shadow,
independent of any light. Add it as a child of the body; the Player has one
and every enemy gets one from `BaseEnemy` (set its `shadow_size` per creature). Each physics frame it raycasts straight down (layer 1) and
moves to the hit, so it wraps slopes and ledges and stays on the ground during a
jump, fading and shrinking with height (`max_height`, `min_scale`,
`fade_curve`). Shape: `shadow_size` (width × length, length along the facing),
`angle`, `offset` (metres along the oval's own axes — Y ≈ half the length puts
one end under the body), `follow_facing`, `softness`, `opacity`.

- Make it **wider than the body**: only what sticks out past the silhouette
  reads; below ~1.5 m the player hides their own.
- `exclude_owner` (on) keeps it off the owner: at runtime the owner's meshes
  move to visual layer 20 (`owner_layer`) and the decal's `cull_mask` drops it.
  Nothing else uses visual layers yet — if something starts to, keep layer 20
  free or change `owner_layer`. Other creatures walking through still darken.
- The box reaches `reach_above` / `reach_below` (1 m each) from the ground under
  the body; ground under the oval outside that range cuts the shadow off in a
  straight line. No `upper_fade`/`lower_fade`, which would erase it.
- Assumes the parent's origin is at its feet.

### Editor view shortcuts (`addons/view_overlay_toggle/`)

3D-editor hotkeys: `,` toggles grid and gizmos, `.` locks view rotation,
`/` is Blender's **Local View** (`local_view.gd`): only the selected nodes and
their children show, framed in the viewport under the mouse; `/` again restores
(the camera stays put), `Alt+/` takes the selection out. It hides
through the RenderingServer, never the `visible` property, so nothing is saved
into the scene. Lights stay on; it applies to every 3D viewport, ends when the
scene tab changes, and can't hide a GridMap. If something seems to have vanished
while its eye icon is on, press `/`.

### Curved-path authoring (`addons/nurbs_path/`)

`NurbsPath3D` (a `Path3D` subclass) authored as a control polygon rather than
Bézier tangents; rebuilds its `Curve3D` as a uniform cubic B-spline.
Shift+Left-click appends a point. Used for the Power Dive trajectory.

## Groups

Registered in code (`_ready`) and looked up with
`get_tree().get_first_node_in_group(...)` / `get_nodes_in_group(...)`:

`player`, `enemy`, `breakable`, `destructible`, `lockable`, `trigger_region`,
`enemy_coordinator`, `portal`, `hud_layer`, `respawn_cutscene`, `dialogue_box` (the HUD's DialogueBox, found by SayStep).

`project.godot` also declares `level` as a global group, but nothing joins it —
`GameManager` holds the level by direct reference instead. Don't write lookups
against it without registering it first.

## Conventions

- **Static typing throughout.** Untyped declarations warn.
- **Facing is Godot-standard `-Z` forward**, everywhere. Markers like `Muzzle` sit
  at negative Z. Rotate the *model* child if imported art faces wrong.
- Cross-system signals go through `Events`.
- Components attach by `script` on a child node, resolve siblings in `_setup()`,
  and are coordinated by the duck-typed `set_active(bool)` broadcast.
- Components that must *be* a spatial node (`HitBox`, `MeleeHitbox`,
  `ContactDamage`, `BouncePadComponent`, `BumpCombatComponent`, the emitters)
  can't extend the `Node`-based `Component`; they implement the same contract by
  hand.
- **Player-detecting areas set their own collision.** `Interaction`, `Portal` and
  `TriggerRegion` default to layer 0 / mask 2 (player) in `_init()` and warn in
  `_ready()` if the mask misses layer 2 — Area3D's own default (mask 1) never sees
  the player, so a bare Area3D with one of these scripts attached would silently
  never fire. Do the same in any new player-detecting Area3D script.
- **One-shot sounds from code**: `Sfx.play_at(context, stream, position, volume_db,
  pitch_variation)` (parented to the scene, so it outlives a freed caller) or
  `Sfx.play_on(node, …)` (follows a moving source). Export the stream with a
  `preload` default so it's swappable in the Inspector. Scenes that already own a
  player node (the mushroom's `WiggleSound` / `BounceSound`) play that instead.
- Avoid concurrent edits to the same file in one batch — the second one's "file has
  been modified" error can leave half-applied changes.

## Working style notes

- Tuning happens in the **Inspector**, not in code — keep `@export` knobs
  front-and-center. The user iterates by playing, tweaking, replaying.
- Prefer **small, reviewable changes**. Show a diff before committing when in doubt.
- **Never commit without explicit permission.**
- **Git remote:** `origin` is `https://github.com/nsmarino/channeling.git`.
  `main` tracks `origin/main`.
- **Blender source files** live in a separate repo,
  `/Users/nicholasmarino/Desktop/avern/fse-working/via-cowork` (kits, characters,
  level sketchpads — one per location in `levels/<area>/<area>.blend`; its
  `README.md` has the conventions). `origin` is
  `https://github.com/nsmarino/fse-blender.git`, `main` tracks `origin/main`.
  Same rule: never commit there without explicit permission.
- Deleting superseded prototype content is welcome — verify nothing references it
  first, keep the reusable *scripts*, delete the scenes and their tuning `.tres`.

## Current direction

Landed: the bump-combat + energy loop, Power Dive, the node-based `EnemyAction`
system, the AI stack on `BaseEnemy` (now following navmesh height up ramps), the
Enemy / Breakable / Interactable split, trigger regions, four prototype creatures
(Manicoppo, Gevi-Dava, Ugrehk, Essurou), **locations** loaded by Main from their
own scenes with a template and **portals** (faded) between them, and
**interactions**: NPC dialogue, cutscenes as Interactions with timelines, camera
enter/return transitions, actor puppeting (enemies and the player) and tracking
cameras.

Next: **tuning the creatures by playing**, wiring `TriggerRegion`s into real
encounters, filling the CSG blockout, and only then mise-en-scène in Blender.
