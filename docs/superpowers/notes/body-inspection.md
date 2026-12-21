# Body inspection (phase 1, task 2)

Output of `web/tools/inspect-models.mjs` (node scale lists trimmed):

```

## Xbot.glb
bones (67): mixamorig:Hips, mixamorig:Spine, mixamorig:Spine1, mixamorig:Spine2, mixamorig:Neck, mixamorig:Head, mixamorig:HeadTop_End, mixamorig:LeftEye ...
clips: agree (1.83s), headShake (2.57s), idle (2.50s), run (0.70s), sad_pose (0.07s), sneak_pose (0.07s), walk (0.97s)
materials: Beta_Joints_MAT, asdf1:Beta_HighLimbsGeoSG2
mesh Mesh: 12473 verts, local height 1.597, material Beta_Joints_MAT, uv u[0.00,1.00] v[0.00,1.00], coverage 90.0%, overlap 100.0% of covered
mesh Mesh.001: 15901 verts, local height 1.809, material asdf1:Beta_HighLimbsGeoSG2, uv u[0.00,1.00] v[0.00,1.00], coverage 88.7%, overlap 95.2% of covered

## Michelle.glb
bones (65): mixamorig:Hips, mixamorig:Spine, mixamorig:Spine1, mixamorig:Spine2, mixamorig:Neck, mixamorig:Head, mixamorig:HeadTop_End, mixamorig:LeftShoulder ...
clips: SambaDance (18.23s), TPose (0.07s)
materials: Ch03_Body[tex]
mesh Mesh: 16340 verts, local height 1.664, material Ch03_Body, uv u[0.00,1.00] v[0.00,1.00], coverage 69.1%, overlap 3.2% of covered

## Soldier.glb
bones (49): mixamorig:Hips, mixamorig:Spine, mixamorig:Spine1, mixamorig:Spine2, mixamorig:Neck, mixamorig:Head, mixamorig:LeftShoulder, mixamorig:LeftArm ...
clips: Idle (1.97s), Run (0.70s), TPose (0.03s), Walk (1.03s)
materials: Vanguard_VisorMat[tex], VanguardBodyMat[tex]
mesh vanguard_Mesh: 7325 verts, local height 44.386, material VanguardBodyMat, uv u[0.00,0.99] v[0.00,1.00], coverage 67.3%, overlap 84.8% of covered
mesh vanguard_visor: 109 verts, local height 5.831, material Vanguard_VisorMat, uv u[0.03,0.16] v[0.16,0.27], coverage 1.1%, overlap 0.0% of covered
```

## Verdict

- **Xbot:** UVs overlap 95 to 100% (every limb shares the same UV space). **Not paintable.**
- **Soldier:** UVs overlap 85%, most likely mirrored halves. **Not paintable** for asymmetric costume details such as emblems.
- **Michelle:** clean UVs (3% overlap). Paintable, but its layout is specific to that model.

**Path taken: regenerated UVs for every body** (`web/src/actors/uvlayout.ts`).
- At load time each body gets a second UV set: an orthographic front view in the left half of a 1024×512 atlas, and a back view in the right half, taken in the bind T-pose.
- Each triangle goes wholly to the front or back by its face normal. Boundary vertices are duplicated so nothing stretches across the atlas.
- The costume painter works from bone landmarks projected into the same atlas, so one painter serves all three bodies.
- Each model's own texture (Michelle, Soldier) is kept as a multiply detail layer on its original UVs. Folds, seams and armour detail survive under the costume colours.

## Other findings

- **Only Xbot carries locomotion clips** (idle, walk, run). Michelle has SambaDance and TPose; Soldier has its own Idle, Walk and Run. Xbot's clips are applied to every body by retargeting through world space (`skeleton.ts`), with a facing correction.
- **Soldier faces −Z in its file.** The runtime turns it with a pivot (`facingYaw`).
- **The engine's render entity root is the armature node.** Its 0.01 scale must be multiplied, not overwritten. Bodies are normalised so the Head bone sits at 0.885 × height.
- **Blend indices need a non-integer stream** (`asInt=false`) for the engine's skinning shader.

## Risks for task 8 (the mannequin anti-goal)

- **Xbot is a jointed mannequin** (ring joints at elbows, knees and waist). Costume colour, coat shells and gear must hide that.
- **Michelle is a stylised cartoon girl** with two large hair buns and a crop top. Every female character would inherit the buns unless the hair triangles are removed. These are head-weighted triangles far from the skull centre.
- **Soldier is a sci-fi armoured trooper.** It suits `armored` (Spartan), not general male characters.

If dressing can't overcome these, the spec's fallback applies per build: a procedural skinned body on the same skeleton.

## Task 8 outcome

- **Female builds now use the Xbot body** with narrower shoulders (0.9), a smaller head (Neck 0.93) and 0.95 height. Michelle's oversized cartoon head and hair buns didn't dress acceptably: trimming the buns left holes, and the hood shell copied them back. Michelle stays in `public/models/bodies/` but no build uses it.
- Jackets, hoods, helmets and armour are **shells**: copies of the body's own triangles, pushed out along their normals and skinned to the same bones. They hide Xbot's ring joints on the torso and arms.
- Bows and pistols follow the hand but stay upright. The quiver, hair, glowing eyes and wings are parented to bones.
