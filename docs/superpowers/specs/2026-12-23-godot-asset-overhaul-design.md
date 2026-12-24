# Godot graphics and model overhaul: design

**Intent:** make the Godot game look like a modern 3D game using four Quaternius
CC0 packs. Gameplay, missions, landmarks and collision stay as they are.
The owner approved the direction and handed over the remaining decisions.

## Approaches

1. **Kit pieces over the existing systems (picked).** New visuals plug into the
   current character, city and pickup code. Lowest risk to gameplay.
2. Rebuild the scenes by hand from the kits. Best-looking, but it breaks the
   generated city and every mission position.
3. Only swap textures. Cheap, but the shapes still look hand-built.

## Order of work

1. **Body and animations.** A shared rigged body (male, female) driven by the
   Universal Animation Library: both use the same 65-joint skeleton. Clips cover
   walk, jog, sprint, jump, punch, roll, cast, shoot, hit, death, sit, drive and
   swim. Flight has no clip, so it stays a pose applied to the skeleton.
2. **City.** Brick and stone facades, windows, cornices, roofs, streets and street
   props fitted to the current building footprints. Pieces are drawn as
   MultiMeshes, with the current simple buildings kept for distance.
3. **Sci-fi props.** Lab and ship interiors, health pickups, an eye-drone enemy.

## Who gets the new bodies

- Pedestrians: base bodies with varied skin, hair and plain clothes.
- An original cast of heroes and villains, with their own names, costumes,
  colours and emblems. Not lookalikes of existing characters.
- The named roster keeps its existing models; pedestrians, police, gangs and robed enemies wear modelled clothing on the rigged bodies or repainted; it keeps its current look.

## Constraints

- Godot 4.3, GL Compatibility renderer.
- Commit only the pieces in use (the packs total about 600 MB), with their CC0
  licence files.
- The existing test suite must give the same result as the baseline run.

## Builder's calls

Original cast names and designs, facade recipes, draw distances, prop placement.
