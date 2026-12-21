# Crisis City in PlayCanvas: design

*Status: draft for approval. Written 2026-12-21.*

## Intent

Rebuild Crisis City, the Arrowverse open-world game made so far in Godot 4.3
(this repository), in **PlayCanvas** as a **code project**, so that it runs in a
browser tab and looks substantially better. The owner was explicit: **keep the
same game** (story, characters, map, systems) and make it a **graphics and 3D
model overhaul**. PlayCanvas is their chosen vehicle for that overhaul.

The main visible problem with the Godot version is that every character is built
from code-generated shapes with code-driven poses: they read as stiff mannequins,
far from the realistic character cards the owner has shown as the target. The
rebuild's job is to make characters and the city look like a real game.

## Goals

1. The same game: the Crisis City story (prologue, five acts, The Architect,
   final-strike endings), the 155-character roster with Story Mode unlocks, the
   nine-city map, combat, free-running, boss fights with QTEs, cutscenes, Crisis
   Events, the Waverider, and the sandbox tools, ported in phases.
2. **Real rigged 3D characters with skeletal animation and blending**, dressed per
   character, replacing the code-generated bodies.
3. A **better-looking city**: detailed facades, textured streets, props, lighting,
   sky, fog and distance handling, all at a playable frame rate in a browser.
4. Playable in a browser tab, published as a private Artifact link the owner can
   open (and share if they choose).

## Non-goals

- New gameplay or story content beyond what the Godot game has. The rebuild
  reproduces the game; improvements are visual, plus fixes for the problems the
  recent playthrough found (difficulty ramp, story focus, objective marker and
  so on), which are already part of the current design.
- The PlayCanvas Editor. The project is code only; it could be imported into the
  Editor later, but nothing depends on it.
- Gamepad-first or mobile-first support. Keyboard and mouse first; gamepad where
  the browser Gamepad API makes it cheap.
- Retiring the Godot version. It stays in the repository as the reference while
  the port happens.

## Anti-goals

- **A slideshow.** If the browser build can't hold a playable frame rate on an
  ordinary laptop, the graphics goal has failed, however good the screenshots look.
- **Characters that still look like mannequins.** Real models dressed badly
  (wrong colours, no emblems, no capes or gear) would lose what the Godot version
  already has.
- **A port that silently drops features.** Every system in the Godot game is
  listed below with the phase it arrives in; nothing disappears without being
  named.
- **Asset licence trouble.** Only assets the project can legally ship (see
  Constraints).

## Constraints

- **Network from the build machine:** npm and GitHub (raw files) are reachable;
  playcanvas.com, Poly Haven, Kenney, Quaternius, OpenGameArt and ambientCG are
  not. Assets must come from npm packages or GitHub, or be generated in code.
- **Character models available:** the rigged, animated human models in the
  three.js example assets on GitHub: `Xbot.glb` (male, idle/walk/run plus extra
  clips), `Michelle.glb` (female) and `Soldier.glb` (idle/walk/run). All three
  use the Mixamo skeleton, so clips can be shared between them. They are Mixamo
  characters: free to use inside a game, not to be redistributed as standalone
  assets. That fits a non-commercial fan game; the files ship only as part of
  the game build.
- **Animations available:** idle, walk and run per body (more in Xbot). Attacks,
  flight, landing and the like are not available as clips and must be layered on
  top in code (bone rotations applied after the animation update, the same
  approach the Godot version uses for its poses).
- **Publishing:** an Artifact can hold a page plus supporting files (up to 15 MB
  per binary file, 64 MB per publish, 256 MB per version). The built game (engine,
  game code, models, textures) has to fit, which rules out large texture packs.
- **Fan project disclaimer:** the title screen keeps "Fan-made and non-commercial.
  Not affiliated with or endorsed by DC, Warner Bros. or The CW."

## Approaches considered

For *where* the PlayCanvas project lives:

1. **Code project in this repository** (chosen by the owner). The game is plain
   code built with the PlayCanvas engine from npm, tested here, run in a browser
   tab. No visual scene editor, but full control, version history in git, and
   nothing outside this machine needed.
2. **The owner's PlayCanvas Editor account.** Visual scene editing, but it needs
   playcanvas.com allowed and an API key, and building and testing through their
   API is slower. Not chosen.

For *the characters* (from the earlier discussion, carried into the PlayCanvas
build):

1. **Real rigged base bodies, dressed per character** (chosen). A few real
   rigged bodies with real animation, dressed per character with generated
   costume textures and attached gear.
2. Rebuild the code-generated bodies properly with skinning. Lower ceiling; no
   licence risk. Not chosen, but it is the fallback if a body type is missing.
3. Per-character hand-authored models. Out of reach for 155 characters; the
   drop-in slot for a real `.glb` per character (as the Godot version has) is
   kept so individual characters can be upgraded later.

## The design

### Project and stack (builder's calls where noted)

- Lives in this repository in a new top-level folder, `web/`, on the same branch
  as the Godot work. *(My call: one repository keeps the reference and the port
  side by side.)*
- PlayCanvas engine from npm, **TypeScript**, bundled with **Vite**. *(My call.)*
- No Ammo.js physics at first: the city is boxes, so movement and collision use a
  custom kinematic character controller with raycasts and box overlap tests,
  which is lighter in a browser. Ammo can be added later for car physics if the
  simple version isn't enough. *(My call.)*
- Game data is shared, not retyped: `data/roster.json` is imported directly; the
  story missions, boss lines, teams and other tables from the GDScript files are
  converted once into JSON or TypeScript data modules.

### Characters

- Three base bodies: male (Xbot), female (Michelle) and a bulkier body (Soldier,
  or Xbot scaled). The roster's `build` field picks one; scale and proportion
  tweaks (height, shoulder width, bulk) come from bone scaling.
- **Costumes:** each character gets a generated texture painted in code (canvas)
  from the roster's look data: suit and accent colours, trims, belt, boots,
  gloves, the chest emblem (the emblem shapes already defined in the Godot
  version), and masks and goggles painted on the face where they belong. The
  base bodies' materials are replaced with a shared physically based material
  using that texture.
- **Gear** (bows, staffs, swords, guns, quivers, helmets, hoods, cowls, wings) is
  rebuilt as small meshes and attached to hand, back and head bones. Capes get
  simple cloth-like motion from a few chained bones or a vertex-shader sway.
- **Animation:** the body's idle, walk and run clips blend by speed in a
  PlayCanvas anim state graph. Everything else (punches, kicks, staff swings,
  aiming a bow, casting, flying poses, hero landing, hit reactions, stagger,
  taunts) is layered in code as bone-rotation overrides on top, ported from the
  Godot motion and pose code.
- A **drop-in folder**, `web/public/models/characters/<id>.glb`, replaces any
  character's body with a proper model if one ever exists, as in Godot.

### City and graphics

- The same map layout (nine islands, bridges, landmarks, interiors) generated
  from the same rules, with better geometry: facades with recessed windows,
  frames, ledges and cornices; rooftop clutter; textured asphalt with lane
  markings; sidewalks, kerbs, streetlights and props.
- Materials are physically based with textures **generated in code** (noise and
  pattern textures for concrete, brick, glass and asphalt, made at load time),
  because outside texture packs aren't reachable and would blow the size budget.
- Lighting: a sun with soft cascaded shadows, sky and fog that follow time of
  day and weather (the same day/night and weather states as now), bloom and tone
  mapping, and night window lights.
- Performance: batching and instancing for repeated geometry, level-of-detail and
  distance culling for buildings, parked cars and characters. The target is a
  steady 60 fps on a mid-range laptop for the slice, and never below 30.

### What gets ported, by phase

1. **Playable slice:** the title screen with Story Mode and Sandbox, Star City
   with full graphics, Green Arrow plus four heroes (Spartan, Black Canary,
   Speedy, the Flash) on real models, movement and free-running, melee and
   ranged combat, HUD, objective marker, minimap, the prologue cutscene,
   Mission 01 including the Malcolm boss fight with clash and counter QTEs,
   the pause menu and saving. Published as an Artifact.
2. **The whole map:** all nine cities, bridges, landmarks, walk-in interiors,
   the day/night cycle and weather, traffic, driving and civilians.
3. **The roster:** all 155 characters dressed, every power and ultimate,
   flight, super speed and the other movement types, character select with
   Story Mode locks.
4. **The story and systems:** all five acts, Crisis Events and occupied
   districts, the Waverider, Jump Ship and navigation, breaches and other Earths,
   personal missions, events, races, Boss Rush, Survival and achievements.
5. **Polish:** sound, music, photo mode, the sandbox menu and settings
   (including graphics quality).

Each phase ends with a playable build published to the same Artifact link, and
with automated checks: unit tests for the game logic and a scripted browser
playthrough (headless Chromium is installed on this machine) that plays the
current content and takes screenshots, like the Godot playthrough tool.

## Left to the builder

- Code structure, module boundaries and naming inside `web/`.
- How the GDScript data is converted (scripts or by hand) and the exact data
  formats.
- The specific shader and texture-generation techniques, within the performance
  target.
- How far each phase's automated checks go, provided each phase ships a playable,
  checked build.

## Decisions made after review (builder's calls)

A reviewer read this doc before the owner. These are the questions it raised and how they are settled:

1. **Sign-off on the slice.** The owner plays the published Artifact and approves it. Before that I check screenshots of each slice character against the "mannequin" anti-goal.
2. **Builds the roster uses but this doc didn't map.**
   - `armored` (including Spartan) uses the male body with plate meshes attached to the bones.
   - `bulky` uses the male body with wider bone scales.
   - `gorilla` (Grodd, King Shark, Grundy, Doomsday) uses the male body with heavy bone scaling and extra meshes, and moves to procedural skinning if that looks wrong.
3. **UVs for painted costumes.** Checking the body UVs is the first task of phase 1. If they don't take a painted costume, I regenerate them in code at load time, or fall back to procedural skinning (see Approaches).
4. **Inside an Artifact.** Phase 1 starts with a test publish to check pointer lock, keyboard focus and `localStorage`. If pointer lock fails, the fallback is a click-drag camera. If storage fails, the game warns that progress won't be saved.
5. **Performance target.** WebGL2 only. Headless Chromium can't measure fps, so I hold to budgets instead: under 400 draw calls and under 1.5M triangles on screen. The owner confirms smoothness on their own machine.
6. **Playthrough fixes.** They are already in the Godot code being ported. There is no separate list.
7. **Godot freeze.** The Godot game is frozen at the current commit while the port runs, so data conversion is a script that runs once.
8. **Living city in the slice.** Mission 01's scripted actors, plus a light crowd of pedestrians in the starting area. Time is fixed at the storm hour (16.5). Traffic and the day/night cycle come in phase 2.
