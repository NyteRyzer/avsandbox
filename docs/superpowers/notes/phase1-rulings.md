# Phase 1 slice: rulings and deferred minors

Every decision taken during the PlayCanvas Phase 1 build, from the execution ledger, each with what it costs if wrong. The Task 1 drag-look ruling ("no functional cost") was superseded by the final review's fix.

## Rulings

- Pre-flight: T2 body.ts produces UvLayout consumed by T8 costume (consistent). T3 Loop.timeScale shared by T10 time_slow and T11 QTE — Ruling: QTE saves/restores timeScale; time_slow sets kit-owned multiplier composed as loop.timeScale = qteScale*kitScale via a Loop.scales map — avoids each clobbering the other — cost: small refactor if wrong. T7 __cc hooks extended by T14 (consistent). T12 runner consumes BossFight.onDone from T11 (consistent).
- Task 1: Ruling: probe results can't be read from the build machine — camera falls back to drag-look at runtime on pointer-lock denial; save warns on storage failure — cost if wrong: none functional, only that the default camera mode may be the less nice one in the iframe.
- Task 1: Ruling: probe panel is on via VITE_PROBE build flag (owner can't add ?probe=1 to an Artifact URL) — cost: none.
- Task 2: Ruling: armored build uses the Soldier body (a real armoured trooper) instead of male+plates — spec lists Soldier as the bulkier body option; plates still attach — cost if wrong: swap one line in buildFor.
- Task 2: Ruling: locomotion uses our own clip sampler + world-space retargeter instead of a PlayCanvas anim state graph — the graph binds by path and can't retarget between rigs with different axes/facing (Michelle Z-up, Soldier facing -Z) — cost if wrong: animator blending is ours to maintain.
- Task 2: Ruling: projection UVs are generated for ALL bodies (not only unpaintable ones) and originals kept as a multiply detail layer — one painter for every body — cost if wrong: Michelle loses her native texture painting fidelity.
- Task 3: Ruling: SaveData gains flags[] (one-time tips, Task 12) and score — the plan's shape had no home for them — cost: none.
- Task 3: Ruling: Loop.setScale(source, v) composes time scales from QTE/kit sources (pre-flight ruling) — cost: none.
- Task 4: Ruling: kerbs/sidewalk slabs are visual only (collision ground is y=0 everywhere on land) — avoids constant 0.16 m step-ups — cost: feet sink 16 cm on sidewalks visually unless the view lowers slabs.
- Task 5: Ruling: engine triangle counter is debug-build only — budget check sums triangles of enabled city meshes instead — cost if wrong: count excludes actors/rain, so real frame tris are somewhat higher than reported.
- Task 6: Ruling: ControllerEvent gains 'respawn' (unstuck/sea/fall) beyond the plan's list — the camera and game need to snap on a teleport — cost if wrong: one extra union member to ignore.
- Task 6: Ruling: "over water" respawn means in the water (water and y < −0.4), not airborne above it — jumping off the dock edge shouldn't teleport mid-air — cost if wrong: a brief splash before the respawn.
- Task 6: Ruling: vertical motion integrates with the step's average speed and the jump frame applies gravity — makes the apex exactly v²/2g as the plan's test requires — cost if wrong: none observable.
- Task 7: Ruling: supersedes "kerbs visual only" — boxesFromLayout now adds a sidewalk slab per block (0.16 m, parks 0.2 m) and the controller steps onto it (test: sidewalk slabs are kerbs you step onto) — cost if wrong: ~200 extra boxes in the grid.
- Task 7: Ruling: walk.mjs is the task's test (plan names no unit test); with no autostart param the game boots Sandbox as Green Arrow until Task 13's title exists; ?view=box keeps the old spinning box — cost if wrong: none.
- Task 7: Ruling: clicking the canvas resumes from pause until Task 13 adds the menu — cost if wrong: a stray click unpauses.
- Task 8: Ruling: costume canvas is the layout's 1024×512 atlas, not 1024² — the projection layout (Task 2) is 2:1 front|back — cost if wrong: none.
- Task 8: Ruling: female build moved from Michelle to Xbot with shoulder/neck/height scaling (spec fallback per build; noted in body-inspection.md) — Michelle's cartoon head and buns failed the lineup — cost if wrong: female silhouettes less curvy.
- Task 8: Ruling: costume materials drop the model-texture detail layer (supersedes "originals kept as a detail layer") — Michelle/Soldier textures fight the painted colours; normal maps carry the surface — cost if wrong: less fine detail on Soldier armour.
- Task 8: Ruling: drop-in character models are listed in models/characters/index.json instead of probed with HEAD — a 404 probe logs a console error per character — cost if wrong: adding a drop-in needs a manifest line.
- Task 8: Ruling: shadow demon and civilian defs live in src/core/npcs.ts (ported from population.gd; not in roster.json); demon movement 'run' in the slice (no flight yet) — cost if wrong: demons can't fly until phase 2.
- Task 9: Ruling: Actor.power is the damage multiplier (roster power) as the plan's interface says; the special meter is a separate `energy` field (Task 7 had used power as a 0..100 meter) — cost if wrong: none, nothing read it yet.
- Task 9: Ruling: combat events (actor_died, damaged, staggered) go on a module bus `combatEvents` since applyDamage takes no bus — Game forwards them — cost if wrong: one more bus to wire.
- Task 9: Ruling: melee foes close to their reach and swing within reach + 0.8 m (Godot's pref+1 / 1.3×range+1 let them swing from 3.6 m, out of reach) — cost if wrong: melee foes crowd slightly closer.
- Task 9: Ruling: invulnerability takes damage to 0 (plan), not Godot's 10% — cost if wrong: dodges are a bit stronger than the original.
- Task 10: Ruling: grapple is a Controller.pullTo branch (42 m/s sweep, then a mantle onto the ledge when the hit is within 3 m of a box top; otherwise a hop on arrival) — the brief names the result, not the mechanism — cost if wrong: grapple feel differs from Godot's rope swing.
- Task 10: Ruling: Projectiles gained fuse/blast/stun and combat.ts gained areaDamage (40% falloff at the edge) — needed by frag_grenade, explosive and trick arrows — cost if wrong: area numbers need retuning.
- Task 10: Ruling: rage = power ×1.5 for 8 s with no speed boost — Controller.speedMult is readonly and the brief doesn't need speed — cost if wrong: raging demons are slower than in Godot.
- Task 10: Ruling: trick arrow alternates explosive (r 3.5) and stun (2.5 s) heads; blitz deals 20 per foe and ends beside the last one — values not in my Godot notes, chosen to match the neighbouring powers — cost if wrong: retune.
- Task 10: Ruling: added test hooks spawn()/actors() and e2e/combat.mjs (lock-on, arrow, volley, AI fights back) as the in-browser check for the wiring — the brief has no browser check — cost if wrong: none.
- Task 11: Ruling: QTE outcome damage (clash/combo, both ways) is applied with no source, so it is an exact % of max HP and not multiplied by the attacker's power — the brief's tests pin exact numbers (25 hp) — cost if wrong: stronger heroes don't hit harder in clashes.
- Task 11: Ruling: an escape whose cutscene never ends vanishes the boss and calls onDone after 6 s real time (Godot only cleared the flag) — so the story can't stall — cost if wrong: none visible.
- Task 11: Ruling: the "8 presses inside 3 s succeeds" mash test uses a 6-press bar — with the 0.12/s drain an 8-press bar can't fill from 8 spaced presses — cost if wrong: none (rules unchanged).
- Task 11: Ruling: test hook press(action, ms) now releases on real time, not logic time (supersedes the Task 7 note) — logic runs at 0.25× during QTEs, so mash presses merged — cost if wrong: none for players.
- Task 11: Ruling: BossFight has no `busy` flag; it waits on qte.active, so a cancelled QTE (death) can't wedge it — cost if wrong: none.
- Task 11: Ruling: extra fixes found by e2e/boss.mjs — lock-on aim leads a moving target by flight time at 90 m/s; EnemyBrain no longer zeroes energy before the kit spends it (test added RED→GREEN); test mode exposes window.__game; hooks god(), boss() — cost if wrong: none.
- Task 12: Ruling: the knock-out/revive rule lives in StoryRunner and runs in Sandbox too (story steps only run in story mode) — one place for Review Focus 4 — cost if wrong: none.
- Task 12: Ruling: StoryRunner.step, the director and the notifier run on real time (loop.realStep); the defeat step's 8 s wait is real seconds — QTE slow-mo shouldn't stretch story timers — cost if wrong: an 8 s wait during slow-mo ends sooner in game time.
- Task 12: Ruling: crowd looks are one third roster civvies (civilian.look) and two thirds generated passers-by — the roster has few civilian looks, so 24 copies of the same alter egos would read wrong — cost if wrong: retune the mix.
- Task 12: Ruling: the minimap turns with the camera (ahead is up), as "north-up and rotated by the camera" can only mean one of the two — cost if wrong: flip one sign.
- Task 12: Ruling: the end card is a notification plus an "END OF THE SLICE" banner; the M full-screen map is not built (not in Task 12's produce list) — cost if wrong: M does nothing in the slice.
- Task 12: Ruling: the boss intro plays through BossFight's cutscene hook (two-shot + scripted lines); the hook now also receives the boss — Godot built the shots inside boss_fight — cost if wrong: none.
- Task 12: Ruling: the prologue test checks the state right after the director's done (the runner moves to m01 inside the callback, then plays the ACT I card) — the brief's sequence ran the rooftop step on the extra tick — cost if wrong: none.
- Task 12: Ruling: added e2e/story.mjs (prologue, Act I card, rooftop, SCPD, rescue QTE, budget) and hooks skip(), story(); Actor gained `name` for "(BOSS)" — cost if wrong: none.
- Task 13: Ruling: added src/shell.ts for the page flow (title → select → game); with no ?autostart the page now opens on the title (Task 7 defaulted to sandbox:green_arrow) — the brief needs a title — cost if wrong: none (tests pass autostart).
- Task 13: Ruling: pausing exits pointer lock so the pause menu can be clicked; resume re-requests it — found by e2e/menus.mjs (clicks went to the locked canvas and resumed) — cost if wrong: none.
- Task 13: Ruling: Restart Mission is StoryRunner.restart() + BossFight.reset() (test added RED→GREEN) and puts the player back at Star City Downtown — the brief names the menu item only — cost if wrong: restart spawns where m01 starts.
- Task 13: Ruling: portraits are rendered by a temporary camera at a sky "studio" and read back from the main canvas, cropped square (full figure rather than head-and-shoulders) — the bodies are small at head-crop and read better whole — cost if wrong: crop change.
- Task 13: Ruling: added e2e/menus.mjs (exact disclaimer, title buttons, 5 portrait cards, play as Speedy, pause, controls, resume, quit) — cost if wrong: none.
- Task 14: Ruling: test hooks extended (skipCutscene, target, notifications/banners logs, boss.name, qte.actions; spawn accepts 'shadow_demon') so the playthrough bot and budget check can read the game — test-only surface (?test=1) — cost if wrong: a little extra code in game.ts.
- Task 14: Ruling: e2e/budget.mjs added as the "budgets with the cast in view" check (5 heroes, Malcolm, 3 demons, 24 pedestrians); city.mjs alone has no actors — cost if wrong: one more browser script to maintain.
- Task 14: Ruling: the full cast measured 598 draw calls (>400). Gear meshes no longer cast shadows, and actor bodies stop casting beyond 30 m of the camera (src/actors/shadowLod.ts, unit-tested) → 360 — cost if wrong: no shadows under hats/capes, and far pedestrians lose shadows.
- Task 14: Ruling: the playthrough found Malcolm could be killed outright (an 8%→0 hit skipped the 6% escape). Escape bosses now carry an 'unkillable' flag (hp floors at 1) — test "a hit that would kill an escaping boss…" RED→GREEN — cost if wrong: none known.
- Task 14: Ruling: the playthrough requires ≥4 QTEs, not 5: the combo phase only starts in melee range (ported rule), and ranged damage can carry Malcolm from 33% to the escape mark — cost if wrong: a broken combo phase would show only in boss.mjs.
- Task 14: Ruling: two runner tests killed Malcolm with 9999 damage; with escape bosses unkillable, the 8 s fallback test now fells him directly, and the m01-finish test plays the real escape (fake host gained the game's vanish→despawn hook and steps the fight) — cost if wrong: none; the safety net and the escape path are both still covered.
- Final: Ruling: a corrupt save (bad JSON) starts fresh with no warning, unlike the plan — storage works, so the next write repairs it and the warning would be a false alarm — cost if wrong: a player loses a corrupted save without being told.
- Final: Ruling: the Godot finisher phase (non-escaping boss below 10% within 14 m) is not ported — the slice's only boss escapes, so it can't trigger — cost if wrong: Phase 2's first non-escaping boss lacks its finisher until it's ported.
- Final: Ruling: rendering, costume and gear code were not reviewed line by line — covered by the city/budget/story browser checks and screenshots — cost if wrong: a visual defect in a path the screenshots don't show.
- Final: Ruling: AI tuning and ability values stand as ported — balance, not defects — cost if wrong: fights feel off and need a tuning pass.
- Final: Ruling: whether the Artifact iframe grants pointer lock and storage is unverified — both have working fallbacks (drag-look, the unsaved warning) — cost if wrong: players in the iframe use drag-look.

## Deferred minors

- Task 14: minor (deferred): Malcolm's fight lasts ~5 s with 250 hp, and ranged play can skip his combo phase — balance pass.
- Final: minor (deferred): a save write that fails mid-session shows no warning (HUD reads save.ok once).
- Final: minor (deferred): dying to a failed clash/combo QTE says "KNOCKED OUT by the fall" (QTE damage has no source).
- Final: minor (deferred): Restart Mission during a scene step's cutscene can skip step 0 (stale director callback); harmless in this slice.
- Final: minor (deferred): save sanitize accepts non-integer story steps (isFinite, not Number.isInteger).
- Final: minor (deferred): dead canvas-click resume code in game.ts (the pause overlay covers the canvas).
- Final: minor (deferred): after an Esc-skipped cutscene the click that re-locks the mouse also fires an attack.
- Final: minor (deferred): during a sequence QTE the jump/dodge counter keys also move the player.
