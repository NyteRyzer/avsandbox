# Crisis City in PlayCanvas, Phase 1 (Playable Slice): Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A browser build of Crisis City's opening, published as a private Artifact:
- the title screen, with Story Mode and Sandbox;
- Star City with full graphics;
- five heroes on real rigged models, with movement, free-running and combat;
- the HUD, objective marker and minimap;
- the prologue, and Mission 01 including the Malcolm boss fight with its QTEs;
- the pause menu and saving.

**Architecture:**
- Game logic is plain TypeScript with no engine imports, unit-tested in Node:
  - layout, collision and the character controller;
  - combat, QTEs, boss phases and the mission runner.
- The rendering layer wraps the PlayCanvas engine: city meshes, characters, camera, effects and the DOM HUD. It reads logic state every frame and never owns rules.
- A fixed-step loop runs the logic at 60 Hz. A test hook can advance the simulation without rendering, so the headless playthrough isn't held back by software-rendered frame rates (the Godot lesson).

**Tech Stack:**
- `playcanvas` (npm, latest 2.x), TypeScript 5 and Vite 6.
- Vitest for unit tests.
- Playwright against the preinstalled Chromium (`/opt/pw-browsers`) for the playthrough.

**Spec:** `docs/superpowers/specs/2026-12-21-playcanvas-rebuild-design.md`. The Godot source in `scripts/` is the behavioural reference. Every task names the Godot file whose values it ports.

## Global Constraints

- All code lives under `web/`. The Godot project is frozen: don't edit `scripts/`, `scenes/` or `data/`.
- `data/roster.json` is imported directly from `../data/roster.json`. It is not copied or retyped.
- WebGL2 only. Budgets are under 400 draw calls and under 1.5M triangles on screen. A 60 fps target, never below 30.
- No Ammo.js. Collision is the custom kinematic controller.
- Assets come only from npm, GitHub raw, or code generation. Character bodies are `Xbot.glb`, `Michelle.glb` and `Soldier.glb` from `https://raw.githubusercontent.com/mrdoob/three.js/dev/examples/models/gltf/`.
- The build must fit an Artifact: each binary under 15 MB, each publish under 64 MB. Vite uses `base: './'` so every path is relative.
- The title screen shows exactly: "Fan-made and non-commercial. Not affiliated with or endorsed by DC, Warner Bros. or The CW."
- Time is fixed at hour 16.5 with storm weather for the whole slice.
- Controls, ported from `scripts/core/game.gd`:

  | Action | Key |
  |---|---|
  | Move | WASD or arrow keys |
  | Jump | Space |
  | Sprint | Shift |
  | Descend / slide | Ctrl or C |
  | Attack | LMB |
  | Secondary | RMB |
  | Special | Q |
  | Ability (utility) | E |
  | Dodge | V |
  | Interact | G |
  | Block | B |
  | Lock-on | Z or MMB |
  | Map | M |
  | Pause | Esc |
  | Toggle HUD | F1 |

  The QTE key labels are G, LMB, RMB, SPACE, V, E, Q, B.
- No model identifiers in code, commits or files. Commit messages end with the two attribution lines from the session.

## Review Focus

1. **A tab hidden and then shown again** (a huge frame delta): the game must not tunnel through walls, fall through the street, or skip a QTE. The loop clamps dt to 0.1 s and runs at most 6 fixed steps per frame. Test: Task 3.
2. **Focus or pointer lock lost mid-fight or mid-QTE** (alt-tab, Esc out of pointer lock): the game must pause, and the QTE timer must freeze. Test: Task 3 (the loop's pause stops logic time) and Task 11 (the QTE timer freezes while paused).
3. **A missing, blocked or corrupt save** (an Artifact iframe without storage, bad JSON in `localStorage`): the game starts fresh, shows a "Progress won't be saved" warning, and never throws. Test: Task 3.
4. **Death in the middle of a mission step** (killed by Malcolm, or knocked out next to a trapped civilian):
   - any active QTE is cancelled;
   - after 3.5 s of real time the player revives at the nearest road point with full HP;
   - the step keeps running, and the boss keeps its HP and phase.

   Test: Task 12.
5. **Leaving the playable area** (into the sea, off the island edge, or stuck inside a building box): the player respawns on the nearest road point without dying, and the mission continues. Test: Task 4 (`nearestRoadPoint`) and Task 6 (the controller's escape from being stuck inside a box).

---

## File structure (`web/`)

```
web/
  package.json, tsconfig.json, vite.config.ts, vitest.config.ts, index.html
  public/models/bodies/{Xbot,Michelle,Soldier}.glb     downloaded in Task 2
  public/models/characters/                            drop-in <id>.glb slot (empty)
  tools/fetch-models.mjs, tools/inspect-models.mjs
  src/main.ts                    boot: create the app, load assets, show the title
  src/core/
    loop.ts        fixed-step loop, pause, time scale, test advance
    input.ts       action map: keys and mouse to the action names above
    save.ts        localStorage store with a fallback
    rng.ts         seeded mulberry32
    roster.ts      typed access to ../data/roster.json
    events.ts      tiny typed event bus
  src/world/
    layout.ts      pure Star City generator: blocks, buildings, landmarks, roads, props
    collision.ts   AABB world: raycast, capsule sweep, overlap, ground height
    cityView.ts    builds PlayCanvas meshes and batches from the layout
    textures.ts    procedural texture generators (canvas)
    atmosphere.ts  sun, shadows, sky, fog, storm, rain, lightning, post-effects
    crowd.ts       ambient pedestrians in the start area
  src/actors/
    controller.ts  pure kinematic movement and free-running
    actor.ts       Actor state: hp, side, power, flags, boss, stagger, death
    ai.ts          enemy and pedestrian brains
    body.ts        loads a body glb, retargets clips, builds proportions
    costume.ts     paints a costume texture from roster look data
    gear.ts        bone-attached gear meshes
    animator.ts    locomotion blend plus code bone-overrides (poses)
    actorView.ts   ties one Actor to its body, costume, gear and animator
  src/combat/
    combat.ts      damage, hit tests, block, dodge invulnerability, stagger, lock-on
    projectiles.ts arrows, bolts, bullets, grenades
    kits.ts        the slice's abilities, keyed by roster `kind`
    fx.ts          hit sparks, trails, shockwaves, flashes (render only)
  src/story/
    qte.ts         pure QTE state machine
    bossFight.ts   pure boss phase logic
    missions.ts    the mission data (prologue, m01) ported from missions.gd
    runner.ts      the mission step runner
    cutscene.ts    shot builders plus the camera director
  src/ui/
    hud.ts, minimap.ts, marker.ts, notify.ts, bossBar.ts, qteView.ts,
    cutsceneView.ts, title.ts, select.ts, pause.ts, styles.css
  src/game.ts      the session: world, actors, systems, test hooks
  test/            Vitest unit tests (*.test.ts)
  e2e/playthrough.mjs, e2e/smoke.mjs
```

---

### Task 1: Scaffold, smoke test and Artifact probe

**Files:**
- Create: `web/package.json`, `web/tsconfig.json`, `web/vite.config.ts`, `web/vitest.config.ts`, `web/index.html`, `web/src/main.ts`, `web/e2e/smoke.mjs`, `web/test/sanity.test.ts`, `docs/superpowers/notes/artifact-probe.md`
- Modify: `.gitignore` (add `web/node_modules`, `web/dist`)

**Interfaces:**
- Produces:
  - `npm run dev`, `npm run build` (to `web/dist`), `npm test` (Vitest), `npm run e2e` (Playwright scripts).
  - `main.ts` exports `boot(canvas: HTMLCanvasElement): pc.Application`.

- [ ] **Step 1:** Create the package with scripts `dev`, `build` (`tsc --noEmit && vite build`), `test` (`vitest run`), `e2e` (`node e2e/smoke.mjs`). Dependencies: `playcanvas`, `typescript`, `vite`, `vitest`. Playwright is required from the global install; don't add it.
- [ ] **Step 2:** Configure Vite with `base: './'` and `server.fs.allow: ['..']`, so `../data/roster.json` can be imported. Use `tsconfig` strict mode with `resolveJsonModule`.
- [ ] **Step 3:** Write `boot()`:
  - create a WebGL2 `pc.Application` with a camera, a directional light and a spinning box;
  - add an on-screen probe panel (in-game only when `?probe=1`) that reports:
    - pointer lock granted or denied on click;
    - `document.hasFocus()` after click;
    - a `localStorage` round-trip;
    - a WebGL2 context.
- [ ] **Step 4:** Write `test/sanity.test.ts` asserting `1 + 1 === 2`, then run `npm test`. Expected: 1 passed.
- [ ] **Step 5:** Write `e2e/smoke.mjs`. It launches Chromium headless with `--use-angle=swiftshader --enable-unsafe-swiftshader`, serves `dist` with `vite preview`, waits for `window.__booted === true`, saves `e2e/out/smoke.png`, and fails on any console error.
- [ ] **Step 6:** Run `npm run build && npm run e2e`. Expected: exit code 0, and `smoke.png` shows the box.
- [ ] **Step 7:** Publish `web/dist/index.html` with the `dist/assets/*` files as an Artifact named "Crisis City". Open it with `?probe=1`. Record the probe results in `docs/superpowers/notes/artifact-probe.md`. Results are read from the probe panel after the owner clicks, or the owner reports them; if neither is possible, record "unverified".
  - If pointer lock is denied, Task 7 uses the click-drag camera as the default.
  - If storage fails, Task 3's warning path is the expected one.
- [ ] **Step 8:** Commit: `web: scaffold PlayCanvas project with smoke test and Artifact probe`.

### Task 2: Base bodies, inspection and clip retargeting

**Files:**
- Create: `web/tools/fetch-models.mjs`, `web/tools/inspect-models.mjs`, `web/src/actors/body.ts`, `web/test/models.test.ts`, `docs/superpowers/notes/body-inspection.md`
- Add: `web/public/models/bodies/{Xbot,Michelle,Soldier}.glb`

**Interfaces:**
- Produces:
  - `type BodyKind = 'male' | 'female' | 'soldier'`.
  - `buildFor(look: Look): { body: BodyKind; scales: BoneScales }`. It maps the roster `build` field:

    | `build` | Body | Bone scaling |
    |---|---|---|
    | missing or `male` | male | none |
    | `female` | female | none |
    | `bulky` | male | shoulders and spine ×1.15 |
    | `armored` | male | shoulders ×1.08, plus plate gear (Task 8) |
    | `gorilla` | male | shoulders and arms ×1.35, spine ×1.2, legs ×0.85 |

    Shadow demons are `bulky`. `look.scale` multiplies the whole body.
  - `loadBody(app, kind): Promise<BodyTemplate>`.
  - `instantiate(tpl, scales): BodyInstance` with `{ entity, bones: Map<string, pc.GraphNode>, meshInstances, height }`. The height is normalised to 1.85 m.
  - `clips: Map<'idle'|'walk'|'run', pc.AnimTrack>`, taken from Xbot and shared with every body by `mixamorig:` bone name.

- [ ] **Step 1:** `fetch-models.mjs` downloads the three glbs into `public/models/bodies/`. Run it; each file must be over 1 MB.
- [ ] **Step 2:** `inspect-models.mjs` parses each glb in Node (the JSON chunk plus accessors) and prints:
  - bone names, clip names and durations;
  - mesh and material count;
  - whether `TEXCOORD_0` exists, and the UV bounds;
  - the bounding-box height.

  Run it and write the output and a verdict into `body-inspection.md`. The verdict says whether the UVs cover [0,1] without large overlaps, checked by rasterising UV triangles into a 256² coverage grid and counting cells covered more than once. Over 15% overlap means the UVs are not paintable.
- [ ] **Step 3: Write the failing test** `models.test.ts`:
  - `test('all bodies share the mixamo skeleton')`: every bone in `['mixamorig:Hips','mixamorig:Spine','mixamorig:Head','mixamorig:LeftHand','mixamorig:RightHand','mixamorig:LeftArm','mixamorig:RightArm','mixamorig:LeftUpLeg','mixamorig:RightUpLeg']` is present in all three files. If a file prefixes names differently, the test documents the mapping and `body.ts` normalises it.
  - `test('xbot has idle, walk, run')`.
  - `test('buildFor maps builds')`: Spartan (`armored`) → male with shoulder scale 1.08; Black Canary → female; a missing build → male.
- [ ] **Step 4:** Run `npm test`. Expected: the `buildFor` test fails.
- [ ] **Step 5:** Implement `body.ts`.
  - **If the inspection found the UVs not paintable:** compute replacement UVs at load time with a box projection per bone region. Each vertex is assigned by its dominant skin weight to one of 8 regions (head, torso, each upper arm, each forearm, each leg), and each region has its own tile in a 4×2 atlas.
  - Tag `body-inspection.md` with the path taken.
- [ ] **Step 6:** Run `npm test`. Expected: all pass.
- [ ] **Step 7:** Commit: `web: base bodies, inspection report, shared clips`.

### Task 3: Core loop, input, save, roster

**Files:**
- Create: `web/src/core/{loop,input,save,rng,roster,events}.ts`, `web/test/{loop,save,input,roster}.test.ts`

**Interfaces:**
- Produces:
  - `class Loop { constructor(step: (dt: number) => void, render: (alpha: number) => void); frame(realDt: number): void; paused: boolean; timeScale: number; advance(seconds: number): void }`.
    - Fixed `DT = 1/60`. The real dt is clamped to `0.1`, and at most 6 steps run per frame.
    - `timeScale` scales logic time.
    - While `paused`, `step` is not called.
    - `advance()` runs steps with no render, for tests.
  - `Loop.realStep?: (realDt: number) => void` gets the unscaled dt even while the time scale is below 1 (used by QTEs and respawn timers), but not while paused.
  - `type Action = 'move_forward'|'move_back'|'move_left'|'move_right'|'jump'|'sprint'|'descend'|'attack'|'secondary'|'special'|'ability'|'dodge'|'interact'|'block'|'lock_on'|'map'|'pause'|'toggle_hud'`.
  - `class Input { down(a: Action): boolean; pressed(a: Action): boolean; endFrame(): void; inject(a: Action, down: boolean): void; mouseDelta(): {x: number; y: number} }`. It binds the keys in Global Constraints and resets all keys on `blur`.
  - `class Save { static open(storage?: Storage | null): Save; ok: boolean; data: SaveData; write(): void }`.
    - `SaveData = { version: 1; mode: 'story'|'sandbox'; unlocked: string[]; story: { mission: number; step: number; furthest: number } }`.
    - The default is `unlocked: ['green_arrow']`, with everything at 0.
    - The key is `crisis-city-save-v1`.
  - `roster.ts`:
    - `getCharacter(id): CharacterDef` (throws on an unknown id);
    - `all(): CharacterDef[]`;
    - the types `CharacterDef`, `Look`, `Attack` matching the roster JSON fields used in this plan;
    - `isUnlocked(save, id)`, which is `mode !== 'story' || unlocked.includes(id)`.
  - `rng.ts`: `mulberry32(seed): () => number`.
  - `events.ts`: `Bus<Events>` with `on`, `off`, `emit`.

- [ ] **Step 1: Write failing tests:**
  - `loop.test.ts`:
    - `frame(5)` calls `step` exactly 6 times (the Review Focus 1 test);
    - `frame(1/60)` calls it once;
    - with `paused = true`, `frame(1)` calls `step` 0 times and `realStep` 0 times;
    - with `timeScale = 0.25`, four `frame(1/60)` calls advance logic time by 1/60 while `realStep` gets 4/60 in total.
  - `save.test.ts`:
    - `open(null)` gives `ok === false` and the defaults;
    - a storage whose `getItem` throws gives `ok === false`;
    - stored `'{bad json'` gives the defaults with `ok === true`, and writing replaces it;
    - a round trip keeps `unlocked` and `story`.
  - `input.test.ts`: injecting `attack` down makes `pressed` true once, and false after `endFrame()`; a `blur` event clears `down`.
  - `roster.test.ts`: `getCharacter('green_arrow').primary.damage === 24`; there are 155 characters; `isUnlocked` with sandbox mode is true for `'flash'`.
- [ ] **Step 2:** Run `npm test`. Expected: the new tests fail with "Cannot find module".
- [ ] **Step 3:** Implement the six modules.
- [ ] **Step 4:** Run `npm test`. Expected: all pass.
- [ ] **Step 5:** Commit: `web: core loop, input, save, roster`.

### Task 4: Star City layout and collision world

**Files:**
- Create: `web/src/world/{layout,collision}.ts`, `web/test/{layout,collision}.test.ts`

Port the rules from `scripts/world/city.gd` (`_build_island`, `_build_block`, `_build_island_landmarks`, `_street_props`, `_park_car`, `snap_to_road`, `nearest_road_point`) for island 0 only.

**Interfaces:**
- Produces:
  - Constants: `CELL=80`, `ROAD=16`, `BLOCK=64`, `N=14`, `LM_OFF=3`, `HALF=560`, `SHORE=50`, `LAND=610`, `STAR_CENTER={x:-1440,z:-560}`, `SEED=1987`.
    - Style 0: facades `#363d45 #262d33 #454842`, glass `#2a3c48`, `min_h 14`, `max_h 200`, `towers 0.55`, `lights 0.75`.
    - Landmark blocks: `(3,3) queen`, `(5,6) verdant`, `(4,4) park`, `(1,2) scpd` (offset by `LM_OFF`).
  - `generateStarCity(seed = 1987): CityLayout`. A `CityLayout` has:
    - `buildings: {x0,z0,x1,z1,h, mat: 'facade0'|'facade1'|'facade2'|'glass'|'glades', kind: 'block'|'podium'|'tower'|'warehouse'|'landmark'}[]`;
    - `landmarks: {name, pos: Vec3, district}[]`, which must include `"Star City Downtown"`, `"Queen Consolidated"`, `"SCPD"` and `"Verdant"`;
    - `parks: Rect[]`, `props: {kind, x, z, rotY}[]`, `parkedCars: {x,z,rotY,color}[]`;
    - `roads: {grid: Rect; lanes: ...}`, `land: Rect`.

    Rules ported from Godot:
    - heights follow the downtown fall-off `lerp(min_h, max_h, pow(downtown, 1.5))`, capped at 18 on edge blocks, with lots per block chosen by height;
    - the Glades (`i>=5 && j>=5`) are capped at 22 with `'glades'` material;
    - the south docks (edge, `j==N-1`) are 1 to 2 warehouses 8 to 14 m high;
    - Queen Consolidated is a 210 m glass tower on the block shrunk by 14;
    - SCPD is a 26 m `facade2` building on the block shrunk by 8;
    - Verdant is a 10 m dark building on the block shrunk by 12;
    - a landmark front is `(bc.x, 0.5, rect.z0 - 4)`.
  - `snapToRoad(p: Vec3): Vec3` and `nearestRoadPoint(p: Vec3): Vec3`. Both land on the closest road centre line inside the grid.
  - `rooftopNear(layout, p, minH = 14, maxH = 70, maxD = 400): Vec3 | null` returns the building centre at height `h + 1`.
  - `class CollisionWorld`:
    - `constructor(boxes: AABB[])`, with a uniform-grid broadphase of 32 m cells;
    - `raycast(from, dir, maxDist): {point, normal, dist} | null`;
    - `sweepCapsule(pos, radius = 0.38, height = 1.85, move: Vec3): {pos, hitNormal: Vec3 | null, grounded: boolean}`, which slides along at most 3 contacts;
    - `groundHeight(x, z): number` (top of the highest box under the point, or 0 for land, or -3 for sea);
    - `isWater(x, z)`;
    - `insideBox(pos): AABB | null`.

- [ ] **Step 1: Write failing tests:**
  - `layout.test.ts`:
    - the same seed gives the same layout (deep equal);
    - the four landmarks exist;
    - Queen Consolidated's building has `h === 210`;
    - no two buildings overlap (pairwise AABB check with a 0.01 tolerance);
    - no building intersects a road strip;
    - between 300 and 900 buildings;
    - `nearestRoadPoint({x:-1440+3, y:0, z:-560+25})` is on a road line (the distance to the nearest multiple of `CELL` from the grid origin on x or z is under 0.01);
    - `rooftopNear` near downtown returns `y` between 15 and 71.
  - `collision.test.ts`:
    - a ray straight down onto a 10 m box hits at `y = 10`;
    - a capsule moving into a wall stops 0.38 m from it and slides along it;
    - a capsule standing on a box top is `grounded`;
    - `insideBox` finds a point inside a building (Review Focus 5);
    - `isWater` is true at `x = -1440 + 700`.
- [ ] **Step 2:** Run `npm test`. Expected: the new tests fail.
- [ ] **Step 3:** Implement `layout.ts` and `collision.ts`.
- [ ] **Step 4:** Run `npm test`. Expected: all pass.
- [ ] **Step 5:** Commit: `web: Star City layout and collision world`.

### Task 5: City rendering and storm atmosphere

**Files:**
- Create: `web/src/world/{cityView,textures,atmosphere}.ts`, `web/e2e/city.mjs`
- Modify: `web/src/main.ts` (a `?view=city` debug free-camera)

**Interfaces:**
- Consumes: `CityLayout` (Task 4).
- Produces:
  - `buildCity(app, layout): { root: pc.Entity; stats(): { drawCalls: number; tris: number } }`.
  - `setupAtmosphere(app, camera): Atmosphere` with `update(dt, cameraPos)` and `lightning(): void`. Time is fixed at 16.5, in storm.
  - `textures.ts`: `concrete()`, `brick()`, `asphalt()`, `sidewalk()`, `windowFacade(base, glass, lit)`, `glassCurtain()`. Each returns `{ albedo, normal, rough }`, generated once and cached.

Required look, from the spec:
- **Facades:** recessed windows, frames, ledges, cornices and rooftop clutter (AC units, water tanks, antennae). Facade depth comes from texture plus normal map, with geometry for cornices and ledges.
- **Streets:** asphalt with lane markings, sidewalks and kerbs, streetlights on the road grid, and the props and parked cars from the layout.
- **Lighting:**
  - a sun with soft cascaded shadows (2 cascades, distance 250);
  - an overcast storm sky dome;
  - height fog;
  - rain particles that follow the camera;
  - lightning flashes every 8 to 20 s;
  - bloom and ACES tone mapping;
  - night window emission at 0.75 × `lights`.
- **Sea:** around the island.
- **Labels:** the landmark labels "QUEEN CONSOLIDATED", "SCPD", "VERDANT" and "STAR CITY".
- **Performance:**
  - merge static geometry per 160 m chunk per material;
  - instance repeated props and cars;
  - distance-cull chunks beyond 900 m, props beyond 150 m and cars beyond 250 m.

- [ ] **Step 1:** Write `e2e/city.mjs`. It loads `?view=city&test=1` and places the camera at five fixed poses:
  - a street-level view of Queen Consolidated;
  - a rooftop view over downtown;
  - the Glades;
  - the docks;
  - an aerial view of the whole island.

  It saves `e2e/out/city-{n}.png`, and asserts `window.__cc.stats()` gives `drawCalls < 400` and `tris < 1.5e6` at every pose.
- [ ] **Step 2:** Run it. Expected: FAIL, because `__cc` is undefined.
- [ ] **Step 3:** Implement `textures.ts`, `cityView.ts`, `atmosphere.ts`, and the `__cc.stats` hook (available only with `?test=1`).
- [ ] **Step 4:** Run `npm run build && node e2e/city.mjs`. Expected: PASS on the budgets. Look at the five screenshots. Fix anything that reads as flat boxes: untextured walls, missing windows, missing lane markings, or a pitch-black storm. Also compare against the Godot storm at 16.5, which must not be too dark.
- [ ] **Step 5:** Commit: `web: Star City rendering, storm atmosphere, budgets check`.

### Task 6: Kinematic character controller and free-running

**Files:**
- Create: `web/src/actors/controller.ts`, `web/test/controller.test.ts`

Port the movement in `scripts/actors/actor.gd` (`_move_body`, `_try_mantle`, the parkour branches).

**Interfaces:**
- Consumes: `CollisionWorld` (Task 4).
- Produces:
  - `type Movement = 'run'|'speed'|'grapple'` (other kinds arrive in phase 3).
  - `type MoveInput = { move: Vec3 /* world, length ≤ 1 */; jump: boolean; jumpHeld: boolean; sprint: boolean; descend: boolean; dodge: boolean }`.
  - `class Controller`, with:
    - fields: `pos`, `vel`, `grounded`, `facing`;
    - timers: `dodgeT`, `invulnT`, `slideT`, `mantleT`, `wallRunT`, `airJumps`;
    - `state: 'ground'|'air'|'slide'|'mantle'|'wallrun'|'dodge'`;
    - `constructor(world, movement, speedMult, parkour = true)`;
    - `step(dt, input): ControllerEvents[]`, where `ControllerEvents` is `'jump'|'double_jump'|'wall_kick'|'wall_run'|'mantle'|'slide'|'dodge'|'land'` and drives animation and effects.

  Values:

  | Setting | Value |
  |---|---|
  | Gravity | 24 |
  | Base speed | 6.5 × speedMult |
  | Sprint | base × 1.75 |
  | Jump | 8.5 |
  | `grapple` movement | jump 9.5 |
  | `speed` movement | base 8, sprint 62 × speedMult, jump 10 |
  | Sprint momentum | ×(1 + clamp((t − 1.2)/2.5, 0, 1) × 0.35), on the ground, not for `speed` |
  | Ground acceleration | 14 |
  | Air acceleration | 4 |
  | Coyote time | 0.12 |
  | Jump buffer | 0.15 |
  | Double jump | 0.95 × jump, 1 per airtime |
  | Wall kick | normal × 10 + 0.4 × horizontal velocity + up × jump × 1.05, resets air jumps to 1 |
  | Wall run | sprinting in the air on a wall, horizontal speed > 6, up to 1.3 s; vy lerps 3.5 → −2 |
  | Mantle | ledge top 0.55 to 3.2 above the feet (2.4 in the air), 1.9 headroom, 0.35 s move to top + 0.05 up + 0.35 forward |
  | Slide | descend pressed while sprinting on the ground at flat speed > 8; 0.75 s at max(1.3 × speed, 16), ×0.97 decay, accel 1.5; jump ends it |
  | Dodge | 0.55 s, invulnerable 0.3 s, velocity 22 (45 for `speed`), +2 up when grounded, backward if there's no input |

  - **Unstuck:** if `world.insideBox(pos)` holds for two steps, move to `nearestRoadPoint`. Below y −3, or over water, also move to `nearestRoadPoint` (no swimming in the slice). This is Review Focus 5.

- [ ] **Step 1: Write failing tests**, one per row of the table, on a flat floor plus a 2 m wall and a 10 m wall:
  - `walks at 6.5 m/s` (after 2 s of input, within 0.1);
  - `sprints at 11.375`;
  - `momentum reaches 1.35× after 3.7 s`;
  - `jump apex ≈ 8.5²/(2·24)` (within 0.05);
  - `coyote jump 0.1 s after leaving a ledge`;
  - `buffered jump 0.1 s before landing`;
  - `double jump once only`;
  - `wall kick pushes away from the wall`;
  - `wall run holds height for ≤1.3 s`;
  - `mantles a 2 m wall, not a 10 m wall`;
  - `slide needs >8 m/s`;
  - `dodge gives 0.3 s invuln`;
  - `flash sprint 62`;
  - `unstuck from inside a box`;
  - `fall in sea → road`.
- [ ] **Step 2:** Run `npm test`. Expected: the new tests fail.
- [ ] **Step 3:** Implement `controller.ts`.
- [ ] **Step 4:** Run `npm test`. Expected: all pass.
- [ ] **Step 5:** Commit: `web: kinematic controller with free-running`.

### Task 7: Player, camera and the first walkable build

**Files:**
- Create: `web/src/game.ts`, `web/src/actors/actor.ts`, `web/src/actors/camera.ts`, `web/e2e/walk.mjs`
- Modify: `web/src/main.ts`

**Interfaces:**
- Consumes: `Loop`, `Input`, `Controller`, `CollisionWorld`, `buildCity`, `setupAtmosphere`.
- Produces:
  - `class Actor`:
    - `{ id: string; def: CharacterDef; side: 'hero'|'villain'|'civilian'; hp; maxHp; power: number; ctrl: Controller; dead: boolean; boss: boolean; stunT; flags: Set<string> }`;
    - `makeBoss(mult)` multiplies `maxHp` and sets `hp`;
    - `forward(): Vec3`; `chest(): Vec3` (pos + 1.3 up).
  - `class CameraRig`:
    - an orbit at 4.5 m behind and 1.6 m up;
    - pitch clamped to −60°/+70°;
    - pulls in on a collision raycast;
    - uses pointer lock, with a click-drag fallback based on the Task 1 probe result;
    - `yawBasis()` turns WASD into a world direction.
  - `class Game`:
    - `{ loop, input, save, layout, world, player: Actor, actors: Actor[], bus }`;
    - `start(mode, heroId)`; `spawnPlayer(id, pos)`; `teleport(pos)`.
  - Test hooks on `window.__cc` with `?test=1`:
    - `state()` returns `{ pos, hp, step?, mission?, qte?, boss? }`;
    - `press(action, ms)`, `hold(action, down)`, `aim(yaw, pitch)`;
    - `advance(seconds)`, `teleport(x,y,z)`, `stats()`, `screenshotMode(on)`.
  - Pause: Esc, or `blur`/`visibilitychange`, or losing pointer lock, sets `loop.paused = true`. Task 13 adds the menu. This is Review Focus 2.

- [ ] **Step 1:** Write `e2e/walk.mjs`. It starts Sandbox as Green Arrow (at this stage, a capsule placeholder is fine) at Star City Downtown, then:
  - holds `move_forward` for 2 s of `advance`, and asserts it moved more than 10 m;
  - presses `jump` and asserts `y` rose;
  - dispatches a `blur` and asserts `advance(1)` doesn't move the player.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Implement `actor.ts`, `camera.ts` and `game.ts`, and wire `main.ts` (with `?test=1&autostart=sandbox:green_arrow`).
- [ ] **Step 4:** Run `npm run build && node e2e/walk.mjs`. Expected: PASS.
- [ ] **Step 5:** Commit: `web: player, camera, walkable Star City`.

### Task 8: Dressed characters on real bodies

**Files:**
- Create: `web/src/actors/{costume,gear,animator,actorView}.ts`, `web/test/costume.test.ts`, `web/e2e/lineup.mjs`

Port from these Godot files:
- `scripts/actors/character_model.gd`: colours, extras, hair, facial hair, glove and boot lengths, anim styles;
- `emblems.gd`: emblem shapes;
- `gear.gd`: bow, quiver, pistol, rifle, staff and baton shapes;
- `motion.gd` and `costumes.gd`.

**Interfaces:**
- Consumes: `body.ts` (Task 2), `Actor` (Task 7).
- Produces:
  - `paintCostume(look: Look, layout: UvLayout): HTMLCanvasElement` (1024²).
    - Painted:
      - regions for suit, pants, boots up to `boot_height`, gloves up to `glove_length`, belt, accent and trim;
      - the chest `emblem` (kind, c1, c2, size);
      - skin, hair colour on the head region, and `mask_dark`, `cowl` and `goggles` on the face;
      - `leather` and `tactical` surface patterns into the normal and roughness maps.
    - `UvLayout` comes from Task 2 (native or regenerated).
  - `attachGear(view, look)` handles:
    - `gear.left` and `gear.right` on the hand bones (`bow`, `pistol`);
    - `back: 'quiver'` on Spine2;
    - extras `hood`, `helmet`, `cowl`, `jacket` (a coat shell skinned to the torso and upper legs, coloured `coat_color`), `armor` (plates on the chest, shoulders and shins), `wings` (shadow demon) and `bolt_wings` (Flash ear lightning);
    - `eye_glow` as emissive eyes.
  - `class Animator`:
    - `setLocomotion(speed: number, grounded: boolean)`, a blend over idle, walk and run, with run's playback rate scaled for sprint;
    - `play(pose: PoseName, dur: number)` and `tumble(deg)`;
    - `PoseName = 'punch'|'kick'|'staff'|'bow_draw'|'bow_release'|'aim_gun'|'throw'|'cast'|'scream'|'heavy'|'flurry'|'uppercut'|'dodge'|'slide'|'mantle'|'stagger'|'hit'|'ko'|'lie_down'|'bow_ready'|'fists'|'relaxed'|'regal'|'hunched'`.
    - Overrides are bone rotations applied after the anim update, blended in and out over 0.08 s. Idle styles come from `look.anim.idle`; `lean`, `arms`, `stride` and `cadence` tune the clips.
  - `class ActorView { constructor(app, actor); update(dt) }`, which syncs transform and animation from the `Actor`. A drop-in `public/models/characters/<id>.glb`, if one exists, replaces the body (checked with a HEAD request at load).

- [ ] **Step 1: Write the failing test** `costume.test.ts` (canvas from `@napi-rs/canvas`, added as a devDependency). It paints Green Arrow and samples:
  - the torso region centre ≈ `#1f3626` (within ΔE 10);
  - the face eye band is dark (`mask_dark`);
  - for the Flash, the chest centre pixel is yellow/cream from the bolt emblem.
- [ ] **Step 2:** Run `npm test`. Expected: FAIL.
- [ ] **Step 3:** Implement `costume.ts`, `gear.ts`, `animator.ts` and `actorView.ts`.
- [ ] **Step 4:** Run `npm test`. Expected: PASS.
- [ ] **Step 5:** Write and run `e2e/lineup.mjs`. It places the eight characters in a row on a SCPD-front street and saves `e2e/out/lineup-front.png` and `lineup-side.png`, plus one close-up per character mid-walk. The eight are:
  - Green Arrow, Spartan, Black Canary, Speedy and the Flash;
  - Malcolm Merlyn, a shadow demon and a civilian.
- [ ] **Step 6:** Check the screenshots against the mannequin anti-goal. Each character must show:
  - the right colours;
  - a visible emblem where defined;
  - a hood, cowl, helmet or mask;
  - gear in hand and a quiver;
  - a non-T-pose walk.

  Fix and repeat until they all pass. **If a body can't be dressed acceptably** (for example, a coat shell that clips badly), use the spec's fallback for that build: a procedural skinned body on the same skeleton. Note it in `body-inspection.md`.
- [ ] **Step 7:** Commit: `web: dressed characters with gear and layered animation`.

### Task 9: Combat core and AI

**Files:**
- Create: `web/src/combat/{combat,projectiles}.ts`, `web/src/actors/ai.ts`, `web/test/{combat,ai}.test.ts`

Port from these Godot files:
- `scripts/combat/abilities.gd`: the melee arc and range, damage application, block, stagger and knockback;
- `projectile.gd`;
- `ai_brain.gd`: chase, strafe, attack and the cooldown cadence.

**Interfaces:**
- Consumes: `Actor`, `CollisionWorld`.
- Produces:
  - `applyDamage(target, amount, source, knock: Vec3): DamageResult`, where `DamageResult` is `{ dealt; blocked; killed; staggered }`.
    - The damage dealt is `amount × source.power`. Story foes already carry the `RAMP`.
    - It is ignored while the target is invulnerable (`invulnT > 0` or `invuln` flag).
    - Blocking from the front (within 70°) cuts damage by 70%.
    - The target staggers once its accumulated damage passes 25% of `maxHp`.
    - At hp ≤ 0 it sets `dead` and emits `actor_died` on the bus.
  - `meleeHit(attacker, range, arcDeg, damage, actors)`: returns the actors hit.
  - `class Projectiles`:
    - `spawn({ owner, kind: 'arrow'|'bolt'|'bullet'|'grenade'|'sonic', pos, dir, speed, damage, gravity?, radius?, onHit? })`;
    - `step(dt, world, actors)`, which raycasts each segment against the world and the actors' capsules.
  - Lock-on: `nearestTarget(player, actors, maxDist = 30, coneDeg = 60)`.
  - `class EnemyBrain { constructor(actor, kit); step(dt, ctx): MoveInput & { attack?: boolean; secondary?: boolean; special?: boolean } }` approaches to range, attacks on cooldown and strafes. Grounded foes use `movement 'run'`.
  - `class PedestrianBrain`: wanders the sidewalks and flees from any `actor_died` or damage event within 25 m.

- [ ] **Step 1: Write failing tests:**
  - a 24-damage arrow from Green Arrow takes a 100-hp target to 76;
  - with `power` 0.55, 20 damage becomes 11;
  - a frontal block deals 30%, but a block from behind deals full damage;
  - dodge invulnerability deals 0;
  - a melee arc of 90° misses a target behind the attacker;
  - an arrow at 60 m/s stops at a wall and doesn't hit the actor behind it;
  - reaching 0 hp sets `dead` and emits `actor_died` exactly once;
  - an `EnemyBrain` 20 m away closes the distance and attacks within 4 s of `advance`.
- [ ] **Step 2:** Run `npm test`. Expected: FAIL.
- [ ] **Step 3:** Implement the modules.
- [ ] **Step 4:** Run `npm test`. Expected: PASS.
- [ ] **Step 5:** Commit: `web: combat core, projectiles, enemy and pedestrian AI`.

### Task 10: The slice kits

**Files:**
- Create: `web/src/combat/{kits,fx}.ts`, `web/test/kits.test.ts`

Each ability's cooldown, energy, area and effect is ported from `scripts/combat/abilities.gd` and `powers.gd`, with the roster overriding `damage` and `cooldown` where it lists them.

**Interfaces:**
- Consumes: Task 9.
- Produces:
  - `type Slot = 'primary'|'secondary'|'special'|'utility'`.
  - `class Kit { constructor(actor, def); use(slot, ctx): boolean; cooldown(slot): number; ready(slot): boolean; step(dt) }`.
  - Kinds required, by character:

    | Character | Abilities |
    |---|---|
    | Green Arrow | `arrow` (24), `arrow` trick-cycle (14, cooldown 0.8), `arrow_storm`, `grapple` (cooldown 0.3) |
    | Speedy | `arrow` with spread 3 (12, cooldown 0.6), `melee` kick, `smoke_bomb`, `grapple` |
    | Spartan | `gun` (9, cooldown 0.18), `melee` punch 14, `frag_grenade` |
    | Black Canary | `melee` staff 12, `sonic` 12, `sonic_scream` |
    | The Flash | `melee` flurry 7 (cooldown 0.12), `bolt` lightning (speed 95, 18), `time_slow`, `blitz` |
    | Malcolm (AI) | `arrow` 26, `explosive_arrow`, `invisibility` |
    | Shadow demon (AI) | `melee` claw 11, `bolt` 10, `rage` |

  - A kind missing from the table above throws in `Kit`'s constructor, so a missing port is loud.
  - `fx.ts`: `spark`, `trail`, `shockwave`, `flash`, `smoke`, `lightning` and `ring`. These are render-only, pooled, and free after their lifetime.

- [ ] **Step 1: Write failing tests:**
  - each slice character's `Kit` constructs without throwing;
  - Green Arrow's trick arrow can't be used again for 0.8 s;
  - the Flash's flurry cooldown is 0.12;
  - Speedy's primary spawns 3 projectiles;
  - `time_slow` sets the loop's `timeScale` below 1 for its duration and restores it afterwards;
  - `grapple` aimed at a building edge within range pulls the player to the ledge top;
  - `frag_grenade` damages the actors within its radius and not those outside it.
- [ ] **Step 2:** Run `npm test`. Expected: FAIL.
- [ ] **Step 3:** Implement `kits.ts` and `fx.ts`, and wire the player's input to the kit in `game.ts`:
  - LMB = primary;
  - RMB = secondary;
  - Q = special;
  - E = utility;
  - B = block;
  - Z = lock-on.
- [ ] **Step 4:** Run `npm test`. Expected: PASS.
- [ ] **Step 5:** Commit: `web: slice hero and enemy kits with effects`.

### Task 11: QTEs and the boss fight

**Files:**
- Create: `web/src/story/{qte,bossFight}.ts`, `web/src/ui/{qteView,bossBar}.ts`, `web/test/{qte,bossFight}.test.ts`

Port from `scripts/ui/qte.gd` and `scripts/world/boss_fight.gd`.

**Interfaces:**
- Consumes: `Loop` (`realStep`, `timeScale`), `applyDamage`, `Actor`.
- Produces:
  - `class QTE`:
    - `start(kind: 'press'|'mash'|'sequence', opts: { action?; actions?; time?; presses?; title?; slow? = 0.25 }, done: (ok) => void)`;
    - `press(action)`, `realStep(dt)`, `cancel()`;
    - `active`, `fill`, `step`, `t`, `window`.

    Rules:
    - the default window is 1.6 s, or 3.5 s for `mash`;
    - `mash` fills by 1/presses and drains 0.12 per second;
    - in `press` and `sequence`, a wrong key fails at once. The wrong keys are `interact`, `attack`, `jump`, `dodge`, `ability`, `special` and `block`;
    - while active, the time scale is `slow`; it is restored when the QTE ends;
    - a `qte_end` bus event triggers the SUCCESS!/MISSED! banner.
  - `class BossFight`:
    - `begin(boss, opts: { introLines; outroLines; escape })`;
    - `step(dt, player)`;
    - `phase: 1|2|3`; `active()`; `escaping`;
    - an `onDone(bossId, escaped)` callback.

    Rules:
    - **Clash:** at hp ratio < 0.66 and distance < 30. A `mash` of `attack`, 12 presses, 3.6 s, titled `CLASH!  Overpower <name>`. Success deals 10% of max HP to the boss and staggers it. Failure deals 18% of the player's max HP.
    - **Combo:** at ratio < 0.33 and distance < 30. A `sequence` of 4 keys drawn from `['dodge','jump','attack','block','dodge','ability']`, 1.3 s each, titled `<NAME> UNLEASHES A COMBO!  Counter it`. Success deals 10% and a 2 s stun. Failure deals 22% to the player.
    - **Escape:** with `escape`, at ratio < 0.06 the boss becomes invulnerable and stunned, the outro plays, and then the boss vanishes. The banner reads `<NAME> ESCAPED`, then `onDone(id, true)` is called. The escape wait clears after 6 s of real time, even if the cutscene never ends.
    - **Finisher:** the press-G finisher is ported in phase 4. Malcolm escapes, so it isn't reached in the slice.
    - The boss bar shows the name, the show subtitle in capitals, and ticks at 66%, 33% and 10%.

- [ ] **Step 1: Write failing tests:**
  - `qte.test.ts`:
    - a mash with 8 presses inside 3 s succeeds;
    - a mash with 7 presses and then a pause fails at the window's end;
    - the drain lowers `fill` by 0.12 per second;
    - a `press` with a wrong key fails;
    - a `sequence` of 4 keys in order succeeds;
    - `timeScale` is 0.25 while active and restored afterwards;
    - pausing the loop freezes `t` (Review Focus 2);
    - `cancel()` doesn't call `done`.
  - `bossFight.test.ts`, with Malcolm at mult 2.0 (250 HP):
    - dropping him to 64% starts the clash with `presses 12, time 3.6`;
    - a clash success takes 25 hp;
    - a clash failure takes 18% of the player's max HP;
    - at 32%, the combo has 4 actions, each in the pool;
    - at 5%, an escape boss becomes invulnerable and `onDone('malcolm_merlyn', true)` fires once;
    - an escape whose cutscene never ends clears after 6 s.
- [ ] **Step 2:** Run `npm test`. Expected: FAIL.
- [ ] **Step 3:** Implement `qte.ts`, `bossFight.ts`, `qteView.ts` (the key ring, the mash bar, the sequence chips `> G <` and `✓`) and `bossBar.ts`.
- [ ] **Step 4:** Run `npm test`. Expected: PASS.
- [ ] **Step 5:** Commit: `web: QTEs and boss fight phases`.

### Task 12: Cutscenes, HUD, story runner and Mission 01

**Files:**
- Create:
  - `web/src/story/{missions,runner,cutscene}.ts`;
  - `web/src/ui/{hud,minimap,marker,notify,cutsceneView}.ts`;
  - `web/src/world/crowd.ts`;
  - `web/test/{runner,notify}.test.ts`.

Port from these Godot files:
- `scripts/world/missions.gd`: `MISSIONS[0..1]`, `ACTS`, `RAMP`, `VOICES`, `_process` step handling, `_shot`, `_tick_rescue`, `_spawn_trapped`, `_tick_defeat`, `_spawn_foes`, `_next_step`, `_complete_mission`;
- `scripts/world/cutscene.gd`: shot types, letterbox, dolly, skip;
- `scripts/ui/hud.gd` and `minimap.gd`;
- `world.gd`: the respawn rule.

**Interfaces:**
- Consumes: everything above.
- Produces:
  - `missions.ts`:
    - `MISSIONS: Mission[]` holding `prologue` and `m01`, with every line and field copied verbatim from `missions.gd` lines 51 to 92;
    - `RAMP = {0:0.5, 1:0.55, 2:0.8, 3:1, 4:1, 5:1}`;
    - `ACTS`, `VOICES`.
  - `class StoryRunner`:
    - `constructor(game)`; `step(dt)`; `tracker(): string`; `targetPos(): Vec3 | null`;
    - `chapter`, `stepIndex`, persisted to `save.data.story` on every step change.

    Step kinds: `scene`, `radio`, `rooftop`, `goto` (radius 30), `rescue`, `defeat`.
    - **`rescue`:**
      - spawn the `count` trapped civilians within 90 m, 12 m around the point and snapped to the road, lying down (`lie_down` pose) under a 2.4×0.5×1.6 slab;
      - within 3.5 m, start a `mash` of `interact` with 8 presses, 3.0 s, titled `LIFT THE DEBRIS!`;
      - on a failure, wait 1.5 s before retrying;
      - each rescue notifies `Saved! N to go.`;
      - the step is done when all are saved.
    - **`defeat`:**
      - spawn the foes within 120 m, ±6 m around the point;
      - multiply `power` by `RAMP[act]`;
      - `grounded` forces `movement 'run'`;
      - `boss` calls `makeBoss(mult)`, appends ` (BOSS)` to the name, and calls `bossFight.begin`;
      - the step moves on when nobody is standing and the boss is done, or after 8 s with nobody standing.
    - **Mission complete:**
      - add `300 + chapter*120` to the score;
      - unlock the `unlock` ids into the save;
      - show `unlock_note` and then the `next` objective;
      - then show the end card: "End of the playable slice. More of Crisis City is on the way."
  - `cutscene.ts`:
    - shot builders `black`, `title`, `closeUp(actor)`, `aerial(pos)`, `sky(player)`, `twoShot(a,b)` and `overShoulder(a,b)`;
    - the duration rule is `clamp(1.8 + len*0.045, 2.4, 7)` for mission shots and `clamp(1.6 + len*0.045, 2.0, 6.0)` for boss lines;
    - `Director.play(shots, done(skipped))` uses letterbox bars, interpolates the camera between `from` and `to`, freezes the actors, and hides the HUD;
    - Space, Esc and G skip the rest.
  - `notify.ts`: `Notifier.push(text, color)`. It queues and shows messages one at a time for 4 s, holds them while a cutscene is active, and shows tips only the first time (`flags` in the save).
  - The HUD shows:
    - a health bar;
    - the ability bar with cooldown sweeps and key labels;
    - the tracker at the top left, with the act and title from `ACTS` and the step label;
    - banners;
    - the KO overlay.
  - `marker.ts`: a world beacon at `targetPos()`, plus a screen-edge arrow and the distance in metres when it's off-screen.
  - `minimap.ts`: a 200 px canvas, north-up and rotated by the camera, at 1 px = 2 m. It shows buildings, roads, the player arrow, the objective dot and red foe dots.
  - Death (Review Focus 4): on `actor_died` for the player:
    - cancel the QTE and reset the boss fight's busy state;
    - restore the time scale;
    - show `KNOCKED OUT by <name>`;
    - after 3.5 s of real time, revive with full HP at `nearestRoadPoint`.

    The mission step keeps its state.
  - `crowd.ts`: up to 24 pedestrians within 150 m of the player, in civilian looks from random roster entries' `civilian.look`, with `PedestrianBrain`. They are recycled, never despawned in view, and cleared during `defeat` steps within 60 m of the fight.

- [ ] **Step 1: Write failing tests:**
  - `runner.test.ts`, with a fake game whose player position is set directly:
    - the prologue `scene` step completes when the fake director's `done` is called;
    - `rooftop` teleports to a roof 15 to 71 m high near Star City Downtown;
    - `goto SCPD` completes within 30 m and not at 31 m;
    - `rescue` spawns 3 civilians only within 90 m, and completes after 3 rescues;
    - `radio` pushes 3 notifications in Diggle's and Oliver's colours;
    - the first `defeat` spawns 3 grounded shadow demons with `power === 0.9 * 0.55`;
    - the boss step makes Malcolm a boss at 2.0× health (125 → 250);
    - the defeat step moves on 8 s after the last foe falls, even if the boss outro never finishes;
    - finishing m01 adds `spartan`, `overwatch`, `black_canary`, `speedy` and `arsenal` to `save.data.unlocked`, and sets the story to `{mission: 2, step: 0}`;
    - a player death mid-rescue cancels the active QTE, and after 3.5 s of real time the player is alive at a road point with the same `stepIndex`;
    - loading a save at `{mission: 1, step: 3}` resumes at the radio step.
  - `notify.test.ts`: messages show one at a time, are held while `cinematic` is true, and a tip id shows only once across two `Notifier` instances sharing a save.
- [ ] **Step 2:** Run `npm test`. Expected: FAIL.
- [ ] **Step 3:** Implement the modules.
- [ ] **Step 4:** Run `npm test`. Expected: PASS.
- [ ] **Step 5:** Commit: `web: cutscenes, HUD, minimap, story runner with prologue and Mission 01`.

### Task 13: Title, character select and pause

**Files:**
- Create: `web/src/ui/{title,select,pause}.ts`, `web/src/ui/styles.css`, `web/test/select.test.ts`

Port from `scripts/ui/title_screen.gd`, `character_select.gd` and `pause_menu.gd`.

**Interfaces:**
- Consumes: `Save`, `roster`, `Game`.
- Produces:
  - **Title:**
    - "CRISIS CITY", with **Story Mode** (Continue when `story.mission > 0 || story.step > 0`, plus New Story, which resets the story but keeps unlocks), **Sandbox** and **Controls**;
    - the disclaimer line from Global Constraints;
    - a "Progress won't be saved in this browser" warning when `!save.ok`;
    - a backdrop of a slow aerial camera over the storm city.
  - **`selectable(save, mode): string[]`:** the slice roster is `['green_arrow','spartan','black_canary','speedy','flash']`.
    - Story mode returns those that are unlocked, and shows the rest with a "\nLOCKED" label.
    - Story always starts as the mission's `hero` (Green Arrow) while that mission has one.
    - Sandbox returns all five.
  - The select screen shows portrait cards (rendered once from the Task 8 views to small textures), each with name, alias, show and bio.
  - **Pause:**
    - Resume, Restart Mission (back to step 0 of the current chapter), Controls (the full key table), and Quit to Title;
    - opened by Esc or by the automatic pause from Task 7;
    - resume re-requests pointer lock.

- [ ] **Step 1: Write the failing test** `select.test.ts`:
  - a new story save gives `['green_arrow']`;
  - after the m01 unlocks it gives `['green_arrow','spartan','black_canary','speedy']`;
  - Sandbox gives all five.
- [ ] **Step 2:** Run `npm test`. Expected: FAIL.
- [ ] **Step 3:** Implement `title.ts`, `select.ts`, `pause.ts` and `styles.css`.
- [ ] **Step 4:** Run `npm test`. Expected: PASS.
- [ ] **Step 5:** Commit: `web: title, character select, pause menu`.

### Task 14: Playthrough, budgets and publishing

**Files:**
- Create: `web/e2e/playthrough.mjs`, `docs/superpowers/notes/phase1-playthrough.md`

**Interfaces:**
- Consumes: the `__cc` hooks (Task 7), extended with `state().step`, `.mission`, `.qte`, `.boss` (`{ name, hp, maxHp, phase }`), `.cinematic`, `.notifications`, and `skipCutscene()`.

- [ ] **Step 1:** Write `playthrough.mjs`. It plays as a new player: Story Mode, New Story, then the prologue (skipping the cutscene after its first shot). Then it drives Mission 01 with `aim`, `hold`, `press` and `advance`:
  - walk to SCPD along the marker direction (no teleport, so the marker and route get tested);
  - rescue all 3 civilians with mashed `interact`;
  - beat the 3 shadow demons;
  - walk to Queen Consolidated;
  - fight Malcolm, winning the clash by mashing `attack` and the combo by pressing `state().qte.actions` in order;
  - see `MALCOLM MERLYN ESCAPED`;
  - see the end card.

  At each step it saves `e2e/out/play-<step>.png` and prints the elapsed simulated time. If a step takes more than 240 simulated seconds, the bot prints the STUCK diagnostics (position, target, distance, nearby foes) and exits 1.
- [ ] **Step 2:** Run `npm run build && node e2e/playthrough.mjs`. Expected: exit 0, and `notes/phase1-playthrough.md` lists each step's time and the screenshots. Also run `node e2e/city.mjs` again: the budgets must hold with the actors present (5 heroes, Malcolm, the demons and 24 pedestrians in view).
- [ ] **Step 3:** Fix any failures at their root cause (no bot-only skips), then repeat Step 2 until it is clean. Run `npm test` and `tsc --noEmit`: both must pass.
- [ ] **Step 4:** Publish `web/dist/index.html`, with all of `dist/assets/*` and `dist/models/**` as files, to the same Artifact URL as Task 1. Check that the total is under 64 MB and every binary under 15 MB.
- [ ] **Step 5:** Commit: `web: phase 1 playthrough, budgets, publish`. Push the branch.
