# Cloth Prototype — build report (2026-12-16)

Prototype stage for Johnathan's cloth-rigged model
(`cloth_walk_run_v4.glb`, blue underskirt version he called perfect):
3rd-person controller, 8-directional movement, Android APK.

## What was built
- Godot 4.7.2 project `~/workspace/cloth-prototype/` (fresh, standalone).
- Compass courtyard stage: checker stone plaza with 8 labelled compass
  markers (N/NE/E/SE/S/SW/W/NW) on a ring, north arch gate, corner towers,
  crates/barrels, east platform + ramp, benches, lanterns, trees, low
  perimeter walls. All props collide.
- Controller: camera-relative movement snapped to 8 directions (45° sectors);
  hero smoothly turns to face travel; walk 1.55 m/s, run 4.1 m/s (proposals).
- Android controls: dynamic left-thumb virtual joystick (push far = run),
  right-side drag orbits camera (spring arm, collision), RUN toggle button,
  CAM reset button. Landscape, immersive.
- Desktop/gamepad also work: WASD/arrows, Shift run, Q/E or right-drag orbit,
  wheel zoom; gamepad sticks.
- Animation: model's own `walk_cloth` / `run_cloth` clips, looped, horizontal
  hip travel stripped (in-place), speed-scaled to ground speed, 0.22–0.25 s
  blends. Idle authored in code from a sampled walk pose + breath bob
  (model ships no idle clip). Model scaled 1.8× (0.955 m → ~1.72 m).
- HUD: state (IDLE/WALK/RUN) + current compass direction, controls hint.

## Verification
- Scripted test (`-- --test`, xvfb, player camera): all 8 directions
  moved 1.32–1.37 m in 55 physics frames, direction dot = 1.0 and facing
  dot = 1.0 in every direction, walk animation current; run moved 3.53 m
  in 60 frames with run animation; stop returns to idle. **TEST PASS.**
- Frames eyeballed from the player camera: idle, walk N/NE/E/S, run N —
  cape to camera heading north, profile heading east, no T-pose, no
  sideways running. (`screenshots/hero_run.png` is the delivery plate.)
- Android export: `build/ClothPrototype_Android.apk` (31 MB),
  package `com.wrethlahain.clothprototype`, version 0.1.0, min SDK 24,
  arm64. `apksigner verify` PASS (v2+v3, 1 signer) on the exact shipped
  file. SHA-256 cf1c6c3085a8db1b8d87a5ffa654efb347ba800fd3b316c969623e570e28b818.

## Honest flags
- Debug-signed APK (installs fine; not a Play Store release build).
- Idle is a held pose with a breath bob, not a real idle clip.
- Walk/run speeds and animation speed-scales are first-touch proposals;
  foot-slide tuning is Johnathan's playtest call.
- Not tested on a physical Android device — verified by scripted run,
  player-camera captures, and APK signature/badging checks.
- One harmless audio `ERR_CANT_OPEN` in the xvfb test environment
  (no sound device); the game has no audio yet.

## v0.2.0 — cloak drape fix (2026-12-16)
Johnathan: cloak bunched up, move more realistically.
Root causes: (1) cape side edges kept ~70% original arm weights (v4 scaled
cloth weight by back-ness), so arms-down dragged the sides inward and the
cloak tapered to a point instead of draping wide like the rest pose;
(2) idle froze walk frame 0, cape mid-swing; (3) per-column flutter phase
wrung the cape; (4) baked clips can't react to starts/stops/turns.
Fixes: 5x5 cape bone grid (was 3x4), full cloth weights below the shoulder
yoke including edges, spatial weight smoothing, coherent sheet spring
(same stream every column, tiny travelling flutter, more damping, curve
grows toward hem), real idle_cloth clip (averaged walk body, breathing,
cape hangs straight with slow sway), and a runtime cloak-lag spring in
main.gd: acceleration/turn rate drive pitch/roll targets, damped spring
overshoots and settles. Axis signs verified by exaggerated probe captures
(positive pitch streams hem back, positive roll swings hem to hero's left).
Model: cloth_walk_run_v5_cloak.glb (build_cloth_v5_cloak.py).
Verified: --test PASS all 8 directions dot=1.0, run/idle OK, cape bones 25,
cloak peak pitch 0.418 rad on run start; idle/run plates eyeballed from
player camera (screenshots/cloak_idle_v2.png, cloak_run_v2.png).
APK v0.2.0 (code 2), 35 MB, apksigner verify PASS v2+v3,
SHA-256 35f100114540b519860971590ad5e721695559493035ba5b2cf772c8056063f8.
Flags: still spring-bone cloth, no self-collision; spring gains are
first-touch proposals for Johnathan's playtest.

## v0.3.0 — cloak shoulders fall naturally (2026-12-16)
Johnathan: cloak much better in game, shoulders still stiff.
Root cause: cape top yoke anchored to Spine2, no shoulder/arm follow, so
arms-down held the T-pose shelf. Fix (build_cloth_v6_shoulders.py): rest
geometry outer shoulder sloped down 0.040 / tucked in / settled back,
cape bone grid top rows sloped per column, yoke weights (z 0.60-0.86,
outer only) blend up to ~54% Shoulder/Arm fading to zero by mid-back
(full-cloth anti-bunch drape below untouched), top spring row share
0.08 -> 0.16 baked + runtime.
Verified: Blender idle/walk/run back sheets eyeballed (shoulders slope,
follow arm swing), Godot --test PASS 8 dirs dot=1.0, cape bones 25,
player-camera idle/run plates eyeballed. APK v0.3.0 code 3 fresh name
build/ClothPrototype_v0.3.0.apk, apksigner verify PASS v2+v3,
SHA-256 f2f562250d4b0664e72316a6153224c0a9eb2ce075925c038b01a1940e2edd1e.
Flag: still spring-bone, no self-collision; arm-follow strength is a
first-touch proposal for his playtest.

## v0.4.0 — sword animations, attack/block buttons, stick walk/run (2026-12-16)
Johnathan: add the sword animations to the prototype, round attack button
with a smaller block button just above it, stick walk/run by push depth.
Merge problem: the sword clips were baked on the old 3x4 cape model, the
prototype runs the v6 cloak-shoulders model (5x5 cape). Fix
(build_hero_sword_v7.py): grafted UploadedSword + Tome meshes and the six
sword actions onto the v6 model, stripped the old cape fcurves and re-baked
the cape spring on the 5x5 grid (coherent sheet, v6 shares), keyed the grip
fingers into walk/run. First graft floated the sword/tome: matrix_world
captured right after linking reads stale identity; identity local transform
under the armature is the correct graft. Model: assets/hero_sword_v7.glb.
Controls: round ATK button bottom-right taps chain combo segments 1-2-3
(queue a tap mid-swing for the next; forward step into each swing; stick
direction aims the swing), smaller round BLOCK above it holds the block
pose while held (release returns to sword idle; block can cancel late
attack recovery). RUN toggle removed: stick depth walks (speed grows with
push), full push past 0.72 runs, hysteresis to 0.62. Idle is now the sword
ready idle. Desktop: LMB/J attack, K block, Shift run. Gamepad X/B.
Verified: --test PASS — 8 directions at half push walk dot/facing 1.0,
full push run 3.53 m, combo segments 1/2/3 chained and stepped 1.72 m,
block hold froze at the hold pose and released to idle; idle/attack/block
plates eyeballed from the player camera (screenshots/00_idle.png,
attack_seg1.png, block_hold.png). APK v0.4.0 code 4 fresh name
build/ClothPrototype_v0.4.0.apk (38.6 MB, old model versions excluded from
the package), apksigner verify PASS v2+v3,
SHA-256 fee654e430045b60f16ac3e0c76cf161addf0048b00d10ea304d14d3344b9b30.
Flags: combo segment timing (1.0 s clip thirds at 1.45x), run threshold
0.72 and attack step are first-touch proposals for his playtest; heavy and
dash clips are in the model but not bound to a button yet; tome arm follows
the clips and dips low on deep lunges (known from the animation pass).

## v0.5.0 — heavy attacks, dash, attacks unbound from movement (2026-12-16)
Johnathan: attacks were bound to movement; walk/run was meant for the
movement stick. Add heavy attacks and dashes. (Earlier same session:
pressing attack slowly = regular combo one move per press; long-press =
heavy combo one after another.)
Fix/changes: attack step and stick-aim removed -- regular and heavy
swings are planted in the facing direction and ignore the stick (test
holds stick full-push east through the whole combo: drift 0.05 m).
Short ATK press (<0.30 s, fires on release) = one regular swing, fresh
press queues exactly one more (1-2-3, then wraps). Long-press ATK
(>=0.30 s) = heavy combo clip, repeats while held, release lets the
current combo finish. New round DASH button left of ATK (Space / A / RB):
burst in the stick direction or facing if centred, dash clip at 2.1x,
7.0 m/s decaying burst, 0.25 s cooldown, cancels attack/block.
Stick depth unchanged: push walks, full push (>0.72, hysteresis 0.62)
runs. HUD direction label now only shows for walk/run/dash.
Verified: headless --test --noshot PASS -- 8 directions half-push walk
dot/facing 1.0, full-push run 3.53 m, regular segs 1/2/3 planted drift
0.05 m, heavy repeated while held (loops=1) and stopped after release,
dash east, block hold/release. Player-camera plates eyeballed:
screenshots/attack_seg1.png, heavy_combo.png, dash_burst.png (ATK/BLOCK/
DASH buttons read clean, hero mid-swing/heavy/dash, cape streaming).
APK v0.5.0 code 5 fresh name build/ClothPrototype_v0.5.0.apk
(39,198,570 B), apksigner verify PASS v2+v3 on the shipped file,
SHA-256 232dad6db099a0b4f6b9aa9b678300e642f39ae1e89f6dce416a68a2751bf0cc.
Flags: long-press threshold 0.30 s (regular fires on release, so taps
carry that much latency by design), heavy speed, dash burst/cooldown are
first-touch proposals for his playtest.

## v0.6.0 — block becomes a parry (2026-12-16)
Johnathan: change block behavior to simulate a parry -- only hold block
until the animation is complete rather than freezing him on hold.
Change: BLOCK button/HUD renamed PARRY. One press plays the full
sword_block clip (1.208 s) through at 1.5x (~0.81 s), anim_scale never
hits 0, then returns to idle even if the button is still held; holding
never freezes or retriggers, another parry needs a fresh press. Press
mid-swing queues and fires at late recovery (>62% of the swing, the old
block-cancel point); press mid-dash queues to dash end; dash still
cancels a parry. Stick can still turn him during the parry.
Verified: --test PASS on the export snapshot -- 8 directions walk
dot/facing 1.0, run, regular segs 1/2/3 planted, heavy repeats while
held, dash, and PARRY held count=1 max_clip_pos=1.21 min_scale=1.5
state=idle (held the whole time: no freeze, no retrigger), repress
count=2. Plate screenshots/parry_v060.png eyeballed (PARRY HUD/button,
blade up in guard). APK v0.6.0 code 9 fresh name
build/ClothPrototype_v0.6.0.apk (38,600,333 B), apksigner verify PASS
v2+v3 on the shipped file, SHA-256
641d672932450ffddc97b74641cd67e99a15777e34314bc9ca237b85df0e5466.
Sequencing note: exported from a frozen snapshot of v0.5.0 + parry
(~/workspace/cloth-parry-snap) because sibling crews were mid-edit on
dummy/enemy systems in the shared tree; that later work is NOT in this
APK. The parry code itself is in the shared main.gd, so later builds
carry it. Parry duration/speed is a first-touch proposal.

## v0.6.3 — movement stick attacks again: root cause + hardening (2026-12-16)
Johnathan: movement stick causing attacks again (on v0.6.0).
Root cause: v0.6.0 parry APK was exported from a frozen v0.5.0+parry
snapshot that predated the v0.5.2 stick fix, so the left-click attack
binding (touch mouse-twin) shipped again. Shared main.gd already had
the fix; the APK did not.
Hardening so it cannot recur by snapshot or drag-over: project.godot
pointing/emulate_mouse_from_touch=false (touches have no mouse twin);
ATK/PARRY/DASH/CAM buttons are visual-only (mouse_filter IGNORE, no
focus) and routed in _input by press origin + finger id -- only a
press that STARTS on a button fires it, release is matched by finger,
so a stick/camera finger dragging across ATK never attacks, and a
second finger can still tap ATK while the stick is held. Desktop left
mouse uses the same press-origin routing (finger -1); J/gamepad X
unchanged.
Verified: --test --noshot PASS on the export snapshot, including
STICK_NO_ATTACK short+long stick touches with mouse twins dragged
across the ATK button (attack_seg=0, idle) and ATK_TOUCH_ATTACK
(press starting on ATK = regular seg 1). Exported from current shared
tree (dummy, enemies, hit sounds, tome inventory, mocap heavy, parry
all in), zero missing-resource errors. APK v0.6.3 code 12 fresh name
build/ClothPrototype_v0.6.3.apk (51,389,187 B), apksigner verify PASS
v2+v3 on the shipped file, SHA-256
e264019d5f0ed12de621b8fad19795fee3c7afd38a24cdfbf09a3dbc88b0a352.
Sequencing note: a sibling v0.6.2 (code 11) APK also exists in build/;
v0.6.3 installs over both it and v0.6.0. Flag: not yet run on a
physical phone -- Johnathan's install is the real test.

## Placeholder enemies — Quaternius dummies approach (2026-12-16)
Johnathan: use the dummy models from Quaternius's pack as placeholder
enemies, spawn 2 and have them approach (combat tuning before demon).
Asset: UAL1 Mannequin stripped in Blender to Idle_Loop/Walk_Loop/
Hit_Chest/Death01 -> assets/quaternius_dummy.glb (886 KB, CC0 pack
already on disk). Two tinted copies (rust/slate, red feet rings,
DUMMY 1/2 labels) spawn NW/NE (-6.5,-10)/(6.5,-10), walk to the hero
at 1.35 m/s x0.92/1.08 jitter (proposals), separation steering so they
never stack, stop at 1.65 m, face him, idle. No attacks yet; hero is
not shoved by them (enemy layer 2, hero mask 1). Runtime GLTF loader
fallback added (_load_glb): headless editor import does not generate
.scn for new GLBs here, so a missing import must never blank hero or
enemies; export does import and packs the .scn (verified in APK).
Verified: full scripted --test PASS in snapshot incl. ENEMIES segment
(start 14.4 m -> end 1.58/1.56 m, facing dot 1.00, idle on arrival,
pair separation 1.45 m, walk clip seen); approach/arrived plates
eyeballed from player camera (screenshots/enemies_approach.png,
enemies_arrived.png). Rode the sibling v0.6.4 export (code 13, main
unchanged since before that export): apksigner verify PASS v2+v3,
quaternius_dummy .scn present in APK, SHA-256
438cfbc6c8dc2da8cd8e2222b5dc4cbf9f3a886bedcea82f6910e4420f2856b5.
Flags: approach speed/stop distance are first-touch proposals; they
steer straight (no pathfinding around crates yet); Hit_Chest/Death01
clips are in the asset but not wired -- next pass is hits/death.

## Tome to inventory placeholder (2026-12-16)
Johnathan: remove the tome from his hand and set it as an inventory
placeholder. Fix in main.gd: the model's Tome mesh is hidden at build
time in every clip (mesh kept in the GLB so it can return when inventory
use is built), and the HUD gains an INVENTORY slot top-left with a drawn
book icon (cover/pages/red ribbon, no emoji-font dependence) labelled
"Tome x1"; slot controls ignore the mouse so stick/camera touches pass
through. Test asserts hand_hidden + inventory label.
Verified: snapshot of the 20:51 UTC tree (identical main.gd to the
v0.6.2 export) ran the full --test battery: TOME hand_hidden=true
inventory=Tome x1 OK, TEST PASS exit 0; plate eyeballed
(screenshots/tome_inventory.png -- slot legible, sword only in hand).
Delivered in the sibling-sequenced v0.6.4 APK (code 13, exported 21:06
UTC from main.gd unchanged since 21:01, tome code present):
build/ClothPrototype_v0.6.4.apk, 51,389,187 B, apksigner verify PASS
v2+v3, SHA-256 438cfbc6c8dc2da8cd8e2222b5dc4cbf9f3a886bedcea82f6910e4420f2856b5.
Flags: placeholder only -- tapping the slot does nothing yet, no
equip/use; left-hand finger pose still follows the clips (support curl
reads empty-handed at gameplay distance).

## Hit sounds (2026-12-16, in v0.6.3/v0.6.4 shared-tree builds)
Johnathan: add some hit sounds. Synthesised in code (no audio assets),
played through an 8-player pool so hits never cut each other off:
three rotating wood/straw thock variants on dummy hits, a deeper
crack for heavy cuts, blade whooshes on regular/heavy swings (dash
reuses a softer, lower whoosh), and a metallic ring as the parry
blade comes up. Pitch jitter per play; volumes are first-touch
proposals for his ears.
Verified: headless --test --noshot TEST PASS on the shared tree,
SFX counts={swing:7, heavy_swing:3, parry:2, hit2:1, heavy_hit:3} OK.
APK v0.6.4 apksigner verify PASS, SHA-256
438cfbc6c8dc2da8cd8e2222b5dc4cbf9f3a886bedcea82f6910e4420f2856b5.
Note: the placeholder enemies have no hit detection yet, so enemy
hit sounds wait on that; dummy hits carry the thocks today.

## Practice dummy at N (2026-12-16, in v0.6.4 shared-tree build)
Johnathan: tune combat before the demon; turn the N post into a wooden
dummy to practice attacks on. The north compass marker is now a wooden
practice dummy facing the plaza: crossed feet, post, straw torso with
rope bands and painted target rings, cross arms with straw mitts, straw
head with bowl helm and painted face, N label kept above. Solid capsule
so the hero cannot walk through him.
Hit registration: each regular segment connects once, heavy up to three
cuts, checked in the swing active window (regular 16-72% of segment,
heavy at 14/44/74%) with sword range 1.80 m from hero centre and facing
arc dot >= 0.45 (proposals). A connecting hit rocks the dummy on its
base (damped spring tilt + twist, settles upright), flashes the torso,
bursts splinters, thocks (synth; sibling hit-SFX pass later layered
rotating variants), pops HIT/HEAVY HIT text, and counts on the HUD
(DUMMY HITS n). Hint line points at the dummy.
Verified: headless --test --noshot TEST PASS on the shared tree --
DUMMY whiff hits=0 OK (3.6 m), DUMMY hit hits=1 hud="DUMMY HITS 1" OK
(1.65 m), DUMMY heavy hits=4 tilt=0.0 OK (settled upright); plate
screenshots/dummy_hit.png eyeballed from the player camera (dummy reads
clear, target/arms/head legible; HIT pop initially overlapped the N
label and range was 2.05 m -- pop offset and range tightened to 1.80 m
from that plate). Delivered in v0.6.4 APK (code 13, 51,389,187 B,
apksigner verify PASS v2+v3, SHA-256
438cfbc6c8dc2da8cd8e2222b5dc4cbf9f3a886bedcea82f6910e4420f2856b5),
exported after sequencing behind sibling crews (parry/tome/enemies/
hit-SFX) sharing the tree; imported v10/quaternius assets were copied
from a fresh-import snapshot because the tree .godot cache missed them.
Flags: range/arc/wobble strength are first-touch proposals for his
playtest; dummy is indestructible, no health/knockdown yet.

## v0.6.7 — capeless Hero swap (2026-12-16)
- Johnathan uploaded the Hero without the cape
  (`user/files/26ebe7a9-a760-4fae-905c-132b4517c1a9.glb`, 21 parts, 55-bone
  Mixamo rig, no animations) and ordered the player model swapped.
- Built `assets/hero_no_cape_v12.glb`
  (`cloth-rig-test/no_cape_uploaded/build_hero_no_cape_v12.py`): de-glossed
  matte, skirt + belt-strap cloth bones added (no cape/hood bones),
  layered skirt reweighted to follow thighs + cloth spring, white
  underskirt tucked in so it stops poking through the blue skirt,
  uploaded sword + hidden tome carried over and reseated on the new hands.
- All 12 v11 clips retargeted by world-motion delta (rest rolls differ,
  right arm ~37 degrees, so pose-basis copying would twist him); natural
  run wrist from v11 preserved. Lesson: an appended rig's matrix_world is
  stale until a depsgraph update — capturing rest matrices before that
  twisted every clip.
- Verified: Blender sheet (idle/back/walk/run/combo/heavy/block) eyeballed;
  Godot --test PASS on export snapshot (8 dirs dot/facing 1.0, run, light
  steps [1,2,3], heavy steps [1,2,3], parry, dash, dummy, enemies,
  tome hand_hidden=true, cape_bones=0 as expected).
- APK `build/ClothPrototype_v0.6.7.apk` versionCode 16, apksigner verify
  PASS (v2+v3) on the exact shipped file; capeless model confirmed inside.

## v0.6.5 — natural run wrist (2026-12-16)
Johnathan: for the new run, turn his wrist to look a bit more natural.
Cause: v9/v10 run hand was world-locked at a 38-45deg wrist kink
(natural clips measure 4-10deg). Fix in hero_sword_v11 (build_run_wrist_v11.py,
from v10 blend, all 12 actions carried): per frame RightHand rotated 65%
of the arc aligning hand Y to forearm Y, so wrist measures 12.5-17.8deg
through the loop and the hand sways with the arm instead of staying
world-locked. Arm/hand position untouched; blade now trails level back
(dir ~(-0.25,0.96,0.0)), guard clear of skirt/cloak in right/back sheets
(sword_anims/run_wrist_v11_*.png, closeup eyeballed).
Verified: headless --test --noshot TEST PASS on shared tree (dummy/heavy/
parry/tome/SFX intact), v11 .scn packed in APK (fresh-import snapshot
copied in; tree import cache missed the new GLB again).
APK v0.6.5 code 14 fresh name build/ClothPrototype_v0.6.5.apk
(51,389,187 B), apksigner verify PASS v2+v3, SHA-256
16cec02a21d554be68739dbc54613803a77452cf2091d81ec2bfcae7ca352a97.
Preset bumped to 0.6.6/code 15 for the next crew.
Flags: wrist angle/blade level are first-touch for his playtest; left
tome arm still pumps on run (tome hidden in inventory).

## v0.7.0 — tome mage: magical attacks (2026-12-16)
Johnathan new plan: sword out, tome in his RIGHT hand; heavy attacks
and the partial/step combo system removed; the light combo is the
default attack animation and each swing casts a spell instead of a
physical hit.
- Model v13 (`assets/hero_tome_v13.glb`, build_hero_tome_v13.py from
  v12 blend): UploadedSword removed, tome mirrored across the centre
  plane into the right hand (palm-up, reweighted 100% RightHand),
  heavy clips (mocap2h_combo, sword_heavy, kev2h_*) removed from the
  model. Capeless body, skirt cloth, walk/run/idle/combo/block/dash
  clips unchanged. Sheet: cloth-rig-test/no_cape_uploaded/v13_sheet.png
- Combat: ONE ATK press (tap or hold -- no long-press distinction,
  holding never repeats) plays the full 3-swing light combo planted
  facing-forward; a press mid-combo queues one more full combo.
  Casts at 45% of each swing from the tome/right hand:
  1 Arcane Bolt (violet, fast), 2 Ember Orb (orange, bigger, heavier
  knock), 3 Frost Lance (cyan, fastest, biggest knock). Homing
  projectiles with sparkle trails + point lights, target assist =
  nearest dummy/enemy in facing cone within 14 m (proposals), impact
  burst + expanding ring + cast/impact synth chimes.
- Practice dummy takes spell hits at range (MAGIC HITS HUD, rock/flash/
  pop per spell name). Placeholder enemies now take spell hits:
  knockback, Hit_Chest reaction, emission flash, brief stun.
- PARRY now shows an arcane ward disc in front of him; tome glows
  while casting/parrying. Inventory placeholder slot removed (tome is
  equipped). ATK button violet; hint/HUD updated (CAST n + spell name).
- Verified: headless --test PASS (8 dirs, run, stick-no-attack,
  FULL_COMBO one press = 3 casts planted, HOLD_NO_HEAVY hold = still
  3 casts then idle, repress = 6, dash, parry held/repress, enemies
  approach, MAGIC_DUMMY 3 hits from 6 m, MAGIC_ENEMY 3 hits +
  knockback, SFX cast1/2/3+magic_hit+parry). Player-camera plates
  screenshots/00_idle.png, magic_cast.png, magic_impact.png eyeballed
  (tome right hand, Ember Orb in flight, CAST HUD).
- APK build/ClothPrototype_v0.7.0.apk versionCode 17, 44 MB,
  apksigner verify PASS v2+v3, SHA-256
  00a668a432c222032e2a41c1b076b89c5f206c686f4864f9216e25be2e9192fa.
  Raw v13 GLB packed (runtime GLTF load, same as desktop test).
Flags: spell speed/range/knock/cast timing are first-touch proposals;
no mana/HP yet -- dummy and enemies are indestructible practice
targets; page text on the tome is mirrored from the hand swap (small).

## v0.7.1 — run fold fix (2026-12-16)
Johnathan screenshot (RUN SE, after casting): "Something happened to
the model" -- hero folded at the torso, tome trailing behind him.
Diagnosis: that is the run_cloth clip itself, frame for frame. Torso
pitch (head vs hips) measures ~35deg in run vs ~0deg walk -- a
sword-era hunch the green cape used to hide; capeless it reads broken.
Right arm still carried low/back for a trailing sword, so the tome
rode behind him.
Fix (model v14, build_hero_tome_v14.py from v13 blend, run clip only):
Spine counter-pitched -20deg world (legs untouched), Neck +6deg for
level gaze -> torso pitch 15-20deg natural run lean; RightHand -35deg
so the tome sits at his side cover-out. Also added missing animation
blend pairs combo/block -> walk/run in main.gd so cast/parry into
locomotion blends instead of snapping through the folded pose.
Verified: Blender side/front-right run sheet eyeballed
(cloth-rig-test/no_cape_uploaded/v14_run_sheet.png), headless --test
--noshot TEST PASS, in-game hero_run.png plate eyeballed (upright,
tome at right side), APK build/ClothPrototype_v0.7.1.apk code 18,
apksigner verify PASS v2+v3, hero_tome_v14.glb packed inside,
SHA-256 234c6e92b428c96964bdd932bd91ca4b9d9fc98867d2e3c2d9e8e38e1711f99e.
Flag: 15-20deg lean is a first-touch number for his playtest; dash and
combo still bend deep on purpose (burst/swings).

## v0.8.0 — fresh model, tome left, light combo 1 (2026-12-16)
Johnathan 16:32 CST: "model broke somewhere. lets start with a fresh
model. we'll equip the tome in his left hand and use light combo 1."
Rebuilt from the uploaded capeless GLB (build_hero_fresh_v15.py, no
v13/v14 patches): de-glossed, skirt/tie cloth bones, tome open in LEFT
hand (palm-up carry sampled from sword_idle, applied idle/walk/run/
dash; combo/block keep authored left arm), no sword mesh. Only clips
kept: idle/walk/run/light_combo1 (combo trimmed frames 0-24)/block/
dash -- heavy and combo segs 2-3 are out of the model. Run torso
counter-pitched in the fresh retarget (31deg -> 14-18deg lean).
Godot: one ATK press = light combo 1 swing + one Arcane Bolt from the
left-hand tome; hold does not repeat; press mid-swing queues one more.
Verified: Blender sheet v15_sheet.png eyeballed (tome open left, run
upright), headless --test TEST PASS (LIGHT_COMBO1 segs=[1] spells=1,
hold=1, repress=2, dummy/enemy bolt hits, stick-no-attack, parry,
dash, enemies), magic_cast/hero_run plates eyeballed, APK
build/ClothPrototype_v0.8.0.apk code 19, apksigner verify PASS v2+v3,
hero_fresh_v15.glb packed, SHA-256
9b2b4ee952b9ee4085dd89c0e75bfe27adfa8a01e6e8b56581b4a81cadcefe8c.
Flags: combo-1 lunge still bends deep mid-swing (authored clip);
tome reads edge-on from directly behind at some run frames; cast
timing/bolt numbers first-touch proposals.

## v0.8.1 — relaxed right hand, tome upright at chest (2026-12-16)
Johnathan screenshot (RUN SE): right hand still broken/stuck in the sword
grip -- relax it and build it back into the idle; adjust the tome hand so
it remains upright at chest height.
Diagnosis: right fingers were keyed at 56-72deg curl per joint in every
clip (the sword grip, carried through the fresh retarget); left tome hand
sat at waist height (z 0.54 vs chest/Spine2 0.68) and tilted with the
torso.
Fix (model v16, build_hero_hands_v16.py from hero_fresh_v15.blend):
right finger curl scaled to 22% (thumb 35%) in all six clips -- max curl
now 15.8deg, a natural relaxed hand in idle and everywhere else. Left arm
two-bone IK every frame (idle/walk/run/light_combo1/block/dash) pins the
tome hand to a chest-height target in torso space (left 0.205, fwd 0.140,
up -0.025 from Spine2; idle hand z 0.544 -> 0.655) with elbow pole
down/back/out, and hand orientation held world-upright (torso yaw only)
so the tome stays vertical instead of drooping/tilting with the run lean.
Verified: Blender sheet + hands closeup eyeballed (idle tome upright at
chest, right hand open/relaxed; run tome vertical, right hand open),
in-game final_idle/run_north plates eyeballed, headless --test --noshot
TEST PASS (8 dirs, run, light combo 1, hold-no-heavy, dash, parry,
enemies, MAGIC_DUMMY/MAGIC_ENEMY hits). Note: an xvfb screenshot run
flaked 2 magic-hit checks under slow rendering; headless rerun passed.
APK build/ClothPrototype_v0.8.1.apk code 20, apksigner verify PASS v2+v3,
hero_hands_v16.glb packed (v15 excluded), SHA-256
f795ade70b1c84a699841c930790ae7fa8bc0dcbdb9ade84e8a65dda00476091.
Flags: chest-height target and relaxed curl are first-touch numbers for
his playtest; during combo/block/dash the tome follows the chest through
the lunge/bend, so world height dips with the torso by design.

## v0.9.0 — basic restart: capeless model + walk/run only (2026-12-16)
Johnathan 16:50 CST: "ok that didn't fix it. so lets try this. start
with the basic capeless model and add the walk/run animations".
Model v17 (build_hero_basic_v17.py, from the uploaded capeless GLB,
no v15/v16 patches): de-gloss, underskirt tuck, skirt/tie cloth bones
+ leg-follow reweight, knee blend -- and exactly three clips: idle
(Quaternius UAL Idle_Loop), walk + run (original empty-hand Director
clips man-in-black walk_N_inplace/run_N_inplace, the clips the caped
v4 wore). No tome, no sword, no combo/block/dash, no hand IK, no
torso counter-pitch. Measured pitch: idle ~1deg, walk ~4deg, run
~30deg (the run clip's own sprint lean, left raw for his verdict).
Prototype: COMBAT_ENABLED=false -- ATK/PARRY/DASH buttons hidden and
attack/parry/dash/block inputs inert; HUD "BASIC — WALK / RUN", hint
stick-only. Courtyard, practice dummy, two approaching dummies kept.
Verified: Blender sheet v17_sheet.png + in-game plates
(screenshots/basic_v17_game_sheet.png) eyeballed -- empty relaxed
hands, upright idle/walk, no combat buttons. Scripted --test PASS:
BASIC anims=[idle,run,walk] tome=false sword=false, 8 directions
walk dot/facing 1.0, run 3.53 m, idle on stop, STICK_NO_ATTACK x2,
COMBAT_INERT (attack/dash/block calls leave him idle), enemies
approach/stop, dummy settle. APK build/ClothPrototype_v0.9.0.apk
code 21, 45,430,678 B, apksigner verify PASS v2+v3 on the exact
shipped file, hero_basic_v17.glb packed (v16 excluded), SHA-256
5c4e75bf634dd3cc7d8001bb27a49728b7a432c6077fc8508fdd54648cfa9b44.
Flags: run lean is the raw clip (~30deg) -- if it still reads folded
capeless, the next step is his call (different run clip vs lean
adjustment); walk/run speeds unchanged proposals.

## v0.9.1 — tome open in left hand just above the waist (2026-12-16)
Johnathan 16:58 CST, after judging basic v0.9.0 "perfect": "lets get
him holding the tome open with his left hand just above the waist."
One addition only (model v18, build_hero_tome_v18.py from
hero_basic_v17.blend): tome mesh appended (seated for capeless rig in
v15), left arm two-bone IK pins the hand just above the waist
(hips-relative left 0.175 / fwd 0.105 / up 0.095) every frame of
idle/walk/run, hand orientation = original v5 audit pose (book open,
pages up tilted toward him, palm under) held steady in world yaw with
2-3deg gait sway, left fingers = audit support curl. Right hand,
run lean, clips, combat-off all untouched from v17.
Verified: Blender sheet v18_sheet.png + tome closeup eyeballed (open
tome left, just above belt, pages up, in idle/walk/run; run book
stays level), in-game idle/run plates
(screenshots/tome_v18_game_sheet.png) eyeballed, scripted --test
PASS (BASIC tome=true sword=false anims=[idle,run,walk], 8 dirs
dot/facing 1.0, run 3.53 m, idle on stop, STICK_NO_ATTACK x2,
COMBAT_INERT, enemies approach). APK build/ClothPrototype_v0.9.1.apk
code 22, 45,754,261 B, apksigner verify PASS v2+v3 on the exact
shipped file, hero_tome_v18.glb packed (v17 excluded), SHA-256
0200486bfca576857297bb805211fdb8bb8a5ba7ad0ca2910fadd9590b63a53a.
Flags: hand height/sway are first-touch numbers for his playtest;
book is held steady rather than pumping with the arm, by design.

## Browser version live (2026-12-16 ~17:20 CST)
Johnathan: "lets get a browser version up. makes testing faster."
Web preset added (preset.1, thread_support false), exported
build/web/index.html, PCK 6,245,000 B, 5 base64 chunks; wasm
identical to shop/aim-lab engine, 27 chunks reused. Shim adapted
from shop: title "Magic Prototype", stamp 20261216magic, staged
build/web-pages-magic/. Pushed to Magic-Prototype repo root
(17 commits, head 32a173eb) alongside source; Pages was already
enabled. Live https://wrethlahain-collab.github.io/Magic-Prototype/
— index + all 36 payload files verified byte-identical live.
Refresh: export Web -> re-chunk PCK 2,000,000 -> bump stamp ->
push changed chunks + index.html -> verify live byte-identical.

## v0.9.2 — stride-matched walk/run + neon-green magic (2026-12-16)
Johnathan 17:19 CST: browser live; "adjust the walk/run so it doesn't
slide into place. try to make it look natural. then add a basic
magical attack. Use neon green for the effects."
Diagnosis (measured in Blender on hero_tome_v18): walk clip stance
feet move 0.58 m/s and run ~2.65 m/s at model scale/anim rate 1.0,
but body travelled 1.55/4.1 m/s at rates 1.85/1.45 (feet ~1.07/3.8)
-- feet lagged the body every stride; starts/stops snapped state
while velocity glided (accel 14/18), reading as slide-into-place.
Fix: playback rate = ACTUAL body speed / measured clip speed, state
follows actual speed with hysteresis (walks up into run, settles
run->walk->idle), eased vector velocity (launch 6.5, settle 8.5),
turn rate eases with speed, blends 0.28s, walk 1.30 / run 4.0 m/s.
Magic: round green ATK button (press-origin/finger-id, stick can
never cast) + J/gamepad X; one press = one Verdant Bolt, neon green
(0.18,1.0,0.38) orb/trail/light/tome glow/impact ring, gentle
target assist to dummy/enemies, dummy wobble + MAGIC HITS counter,
enemy knockback/hit reaction. Cast is planted with a procedural
right-arm raise (basic model has no cast clip); press mid-cast
queues one more; holding does not repeat. Parry/dash stay off.
Verified: headless --test TEST PASS (8 dirs walk, run, idle settle,
STICK_NO_ATTACK x2, MAGIC casts=1 dummy_hits=1 green, enemies),
magic_cast/magic_impact plates eyeballed (neon bolt, green ATK,
dummy hit pop). Web export PCK 6,245,848 B, stamp 20261216magic2,
pushed to Magic-Prototype Pages.
Flags: walk/run speeds, cast timing, bolt speed/knock are first-touch
proposals; cast arm raise is subtle from behind; no mana/HP yet.

## v1.0.0 — THE NINTH PAGE (lead game build, 2026-12-16)
Johnathan 18:19 CST: "start working on a game. you will be the lead
on this one. 3rd person. magic system but the rest is up to you.
use what you learn in your pursuit of mastery and show me through
application. I'll give feedback."
Design: dusk shrine-garden action slice. The tome's ninth page was
torn out; recover 3 torn pages from skeleton page-guards, return
them to Guanyin's shrine, face the devil Warden. Cast: uploaded
skeleton/devil/guanyin models de-glossed + texture-downscaled
(15MB -> 1.8MB), Hero idle/walk/run retargeted onto their Mixamo
rigs. Magic system: tap ATK = Verdant Bolt (marks, +Ink on hit),
hold ATK = Bloom Burst (detonates marks 3dmg + root, close AoE),
WARD parry inside the telegraph = perfect ward (+30 Ink, stagger,
brief slow-mo), DASH slips strikes. Ink is the one resource.
Enemies: approach -> telegraphed windup (lean back, red ring, !)
-> strike -> recover; boss adds charge + enrage under half HP.
HP/Ink bars, objective line, banners, death respawn at south.
Applied study: stride-matched locomotion kept, anticipation/
overlap cast + enemy windups, coverage states, set-piece shrine,
one-resource economy, telegraph->answer combat grammar.
Verified: scripted --test PASS (8 dirs, run, stick-no-attack,
bolt marks guard 4->3, bloom detonates to death, perfect ward
hp100/ink+30/stagger, guards walk+windup, pages 3/3, shrine ->
warden spawns, victory phase 3). Plates eyeballed (ninth_shrine/
ninth_bolt/ninth_guard). Web stamp 20261216magic3 pushed to
Magic-Prototype Pages, live title verified "The Ninth Page".
APK build/TheNinthPage_v1.0.0.apk debug-signed, apksigner PASS.
Flags: numbers first-touch proposals; cast arm subtle from behind;
guard idle pose from retarget; no save/levels beyond the slice;
boss charge/enrage untested by human hands yet.

## v1.1.0 — feedback fixes (2026-12-16 18:31)
Johnathan: mouse ATK needed; old animations sliding/clipping, want
the new study stuff; last page unreachable (ramp, no jump).
- Mouse ATK: LMB anywhere tap=Bolt hold=Bloom, faces camera aim;
  RMB drag camera. Touch stick still cannot attack (no mouse twin).
- Model v19 (build_hero_v19.py): study clips baked in — life idle,
  practice walk, AAA run (elbows fixed), cast overlap, jump,
  strafe/backpedal/turn180 carried. Tome hand pinned in block/dash
  (was swinging behind torso = clipping). Slide root cause: walk
  clip-speed constant 0.58 was unscaled (legs 2.2x too fast);
  v19 measured 1.20 walk / 3.74 run m/s in game.
- Ramp root cause: _box() left an invisible UNROTATED collision slab
  across the ramp. Rebuilt flush ground->platform top at 13.7 deg,
  slab solid, side rails. Jump added: Space/gamepad A/JUMP button,
  practice_jump clip, dash moved to Ctrl/RB/touch DASH.
Verified: --test PASS incl. MOUSE_ATK, RAMP walk-up pos y=1.20,
JUMP apex 1.38 landed, stick-no-attack, bolt/bloom/ward/pages/
warden/victory. Web stamp 20261216magic4 pushed Magic-Prototype
Pages, live index + last PCK chunk verified. PCK 8,071,584 B.
Flags: jump/cast timing first-touch; white underskirt still pokes
at skirt split in deep poses; strafe/backpedal/turn clips in model
not yet bound to a lock-on state.

## v1.2.0 — gait/cast re-author + Warden phase 2 (2026-12-16 18:48 feedback)
Johnathan beat the Warden, then: attack/run primitive, right foot
sticking out, gait jaunted, hands folding/clipping not a real arc;
boss surprise + charge liked, wants more.
Diagnosis (measured v19): right toe yaw -60deg every clip (foot
orientation never set, base pose inherited); knees locked 175deg
(ankle targets beyond leg reach); cast hand path cosine keys on a
chord, elbow 71-175deg.
- Model v20 (build_hero_v20.py): feet oriented every frame,
  symmetric +-7deg turnout; run 20f amp 0.220 stance 0.29 hips
  lower inside leg reach, walk 22f amp 0.17; cast 36f Catmull-Rom
  arc gather->draw->sweep->thrust (release f18)->follow-through,
  torso coil lag, fingers curl/open, tome pinned, hand-tome
  clearance 0.089. Toe yaw L +6..+11 / R -10..-6 run; elbows
  run 88-100, cast 90-140. Clip speeds walk 1.15 / run 3.28 m/s.
  Cast step-in added in code (weight travels with the arc).
- Warden phase 2 at half HP: tears the page, summons 2 Page
  Wraiths, breath window; Ink Nova (0.85s ground-ring telegraph
  radius 4.2, dash slips / timed ward staggers / 16 dmg standing);
  charges come in pairs with trail rings.
Verified: --test PASS incl. WARDEN_PHASE2 summoned=2,
WARDEN_NOVA hp=100 boss=stagger, pages/warden/victory; run plate
eyeballed (feet straight from behind); contact sheet eyeballed.
Web stamp 20261216magic5 pushed Magic-Prototype Pages, live
index + all 6 PCK chunks byte-identical. APK
build/TheNinthPage_v1.2.0.apk debug-signed, apksigner PASS v2+v3.
Flags: run crouchier (leg reach); strafe/backpedal/turn180 still
carry old right-toe yaw (unbound clips); cast cocked hand claw
pose weakest; nova/phase2 numbers first-touch proposals.

## v2.0.0 — THE NINTH PAGE, complete game (2026-12-16 18:49)
Johnathan: "Build a complete finished game. Apply all the knowledge
and skills you can muster. Make no mistakes." + real questions:
where are the other 6 pages, who am I, what am I fighting for.
Answer built in: you are the Reader, last keeper of Guanyin's
shrine-garden; nine verses hold it between worlds; the Warden tore
them out to unwrite it. Full arc: title screen (story/controls/
begin/continue) -> Verse I dusk (3 pages, skeleton guards) ->
Verse II night/fog (3 pages, faster guards + ink acolyte chargers)
-> Verse III storm-dawn (2 pages, hardened guards + acolyte) ->
return 8 to shrine -> Warden holds the ninth (charge pairs, Ink
Nova, phase-2 wraith summon, enrage) -> ending screen with stats
(time/perfect wards/falls), credits, read-again. Each page carries
a lore line; 3 pages deepen Ink vessel to 150, 6 pages teach Twin
Bolt. Shrine ring mends HP. Save at verse granularity (user://,
continue from title), pause (P/Esc) with restart-verse + mute (M),
synth pad music loop (Am-F-C-G, no assets).
Verified: scripted full playthrough --test PASS (all prior checks +
VERSE 1/2/3 pages 3/6/8, acolyte present, ink_max 150, twin bolt,
boss, phase2 summon, nova ward, VICTORY pages=9 ending visible).
Title plate eyeballed (ninth_title.png). Web stamp 20261216magic6,
PCK 8,120,752 B chunked x6 reassembly verified. APK
build/TheNinthPage_v2.0.0.apk debug-signed, apksigner PASS v2+v3
(release export unsigned -- no keystore in preset; debug used).
Flags: numbers first-touch proposals; save is verse-granular;
acolyte reuses devil rig at 0.72 scale.

## v2.0.1 — walk/run complete for exploration (2026-12-16 19:20 feedback)
Johnathan: basic walk too slow, running took a second before he
broke into sprint; tighten animation, natural, comfortable control.
Diagnosis: walk body 1.30 (keyboard/half-push ~1.05) with short
0.53 m stride already at 131 steps/min; sprint accel 6.5 linear
(0.62s to top) + run state gated at speed 2.25 + 0.28s blend.
- Model v21 (build_hero_v21.py): longer strides, other clips
  byte-identical to v20 (hash-verified). Walk A 0.17->0.230 step
  0.75 m clip 1.64 m/s; run A 0.220->0.245 step 1.60 m clip
  3.85 m/s, flight retained. Knees walk <=153deg run <=160deg
  (no lock), elbows bent, toe turnout symmetric, tome pinned.
- Controller: WALK 1.80 / RUN 4.65; half-push walk 1.58, keyboard
  walk ~1.63; accel 12 sprint / 10 walk / 11 stop / 15 reversal
  pivot; run pose breaks at intent+speed 1.55, run clip carries
  decel to 2.7; locomotion blends 0.16-0.20; turn 10/7.
Verified: --test PASS incl. LOCO sprint_frames=18 (0.30s to
3.6 m/s, was ~1s to read as sprint), walk_speed=1.58 half-push,
stop_frames=8; 8 dirs walk, full playthrough intact. Contact
sheet eyeballed (stride long, tome pinned, no skirt clip).
Web stamp 20261216magic7, PCK 8,121,280 B chunked x6 reassembly
verified. APK build/TheNinthPage_v2.0.1.apk debug-signed,
apksigner PASS v2+v3. v20 excluded from export (superseded).
Flags: longer stride bought with ~3.6 cm lower pelvis (crouchier
read is Johnathan's call); run knee margin thin (160deg peak);
speeds/accel first-touch proposals for his playtest.

## Loader fix — stale-index chunk mismatch (2026-12-16 19:35)
Johnathan screenshot: "index.pck.5.b64 got 827672 of 808364 bytes".
Not a compile error: his browser held the cached magic5 loader
(expected chunk5 808364) while no-store chunk fetches pulled the
live magic6 chunk (827672); Pages caches index.html ~600s.
v2.0.1/magic7 then pushed over it. Fix: loader self-heals — on
final chunk size mismatch it reloads once cache-busted
(sessionStorage-guarded), stamp 20261216magic8, index-only push
e622c8eb, chunks unchanged (reassembly byte-identical to export
PCK 8,121,280 B). Greenlight link carries ?fresh= to bypass his
cached loader. Lesson: push chunks first, index last (already
done) AND expect stale-index pairing for ~10 min after any push;
the self-heal covers it from magic8 on. Crews regenerating the
loader must keep the self-heal block.

## v2.0.2 — grips, boss charge lift, mouse-look (2026-12-16 19:18 feedback)
Johnathan: skeletons hold weapons like hands aren't rigged, attacks
awkward; boss charges crawling but clips through ground; snag the
mouse so camera turns without click-drag.
Diagnosis (measured): sword skinned diffusely/dominantly to finger
bones (RightHandRing2 ~230 verts), shield to LeftHandIndex1; enemy
idle/walk/run were hero clips (tome arm), so shield rode like a
tray; no enemy attack clip existed (pivot lean only). Charge
pitched pivot 0.30 around the feet with no lift, driving head/claws
underground. Camera orbit was RMB/MMB-drag only.
- tools/build_enemy_grip.py rebuilds both enemy GLBs: weapon/shield
  verts reweighted rigid to holding hand (233 R + 529 L), fingers
  curled on grips; weapon-ready carry baked into idle/walk/run
  (sword low forward-up, shield upright front-left; devil claws
  forward); new 25-frame attack clip (windup raise + torso coil,
  chop, recover), timed to telegraphs in main.gd (windup/charge/
  nova raise, strike chop). Rest grip axis preserved by minimal
  rotation — rebuilding hand basis flipped shield/blade.
- Pivot pitch now lerped with paired lift: charge pitch 0.16 lift
  0.26 (crawl read kept, clear of ground); windup/strike/nova
  smaller leans, arm does the talking.
- Mouse captured on start/click during play; plain motion orbits.
  Released on pause/end; browser Esc (pointer-lock exit, no key
  event) detected via capture loss -> pause. RMB drag fallback.
Verified: --test PASS incl. LOCO, GRIP_ATTACK windup_anim=attack,
MOUSE_LOOK yaw=-0.73 pitch=-0.45 (captured motion orbits,
uncaptured doesn't), BOSS_CHARGE lift=0.26 pitch=0.16, full
playthrough. Plates eyeballed: ninth_telegraph.png (raised sword,
shield up), ninth_charge.png (boss crawling clear), grip sheet.
Web stamp 20261216magic9 (self-heal loader kept), PCK 8,335,168 B
chunked x6 reassembly byte-identical, live index+chunks verified
byte-identical. APK build/TheNinthPage_v2.0.2.apk (code 28)
debug-signed, apksigner PASS v2+v3.
Flags: finger wrap exactness and mouse-capture feel in his browser
are playtest calls; scripted test proves orbit gate, not browser
pointer-lock permission.

## v2.0.3 — title screen click fix (2026-12-16 19:39 feedback)
Johnathan: unable to progress past title; clicking BEGIN THE
READING did nothing, almost every key tried. Root cause: _input()
runs before the GUI, and the mouse-ATK branch marked every LMB
press handled (attack), so the overlay Button never saw the click;
no key was bound to begin either. Same fault would have deadened
pause RESUME and ending READ IT AGAIN. Fix: _overlay_up() gate --
while title/pause/ending is up, combat input stands down and
clicks/touches fall through to the overlay Buttons; Enter/Space/
gamepad A confirms (title begin/continue, pause resume, ending
read again); BEGIN grabs focus. Tofu glyphs in his screenshot
(✦ ▶ ↻ ❚❚ ♪ ● ○, absent from web font) replaced with ASCII.
Verified: new --titletest regression (real parse_input_event
click on BEGIN -> started, click RESUME -> resumed, Enter on
title -> started) PASS; full --test --noshot PASS. Web stamp
20261216magic10 pushed Magic-Prototype Pages chunks-first
index-last (59a995c), live index read back magic10 + new chunk
lengths, PCK 8,337,936 B reassembly verified. APK
build/TheNinthPage_v2.0.3.apk debug-signed, apksigner PASS.
Lesson: any _input handler that marks handled must gate on game
state; overlay screens own pointer+keys. Headless click tests
must convert canvas->screen coords (stretch scale 0.05 at 0x0
window) or the synthetic click lands 20x off.

## v2.1.0 — game feel / first 30 seconds (2026-12-16 19:50 order)
Johnathan: "attempt to outperform them [successful coding-agent
games]. Go!" Study applied (mastery-study coding-agents-success):
fun in 30s, juice is gameplay + anti-slop care signal, shareable
moment, verification harness, ship small/complete.
- Hitstop: real-time Engine.time_scale dip on payoff beats — Bloom
  0.16/65ms, kill 0.14/95ms, Warden fall 0.08/170ms, hurt 0.30/55ms.
  One arbiter in _process owns time_scale (perfect-ward slow-mo
  0.32 outranks hitstop outranks 1.0); expiry always restores 1.0.
- Camera shake via h/v_offset (never fights rig/mouse-look):
  bloom 0.050, kill 0.055, boss 0.12, hurt 0.085, ward 0.035,
  exp decay 9/s.
- Floating popups (pooled Label3D, no depth test): -dmg, MARKED,
  +15 VIGOUR / +25 INK / +30 INK at the event, pop-scale + rise+fade.
- First payoff: every untaken page carries a pulsing green beacon
  pillar readable across the garden; objective shows nearest-page
  distance; one-line hint under objective until first page (cast
  verb first, then follow-the-light). ASCII only (tofu lesson).
- Sound gaps closed synth-only: dedicated kill + page-pickup chimes.
No systems redesigned; save/title/pause/mouse-look/stick-no-attack
untouched. No Tripo spent.
Verified: --test PASS incl. new FEEL check (hitstop dip + restore
to 1.0, shake decay, popup live, beacon visible, hint present) and
full playthrough; --titletest PASS. Plates eyeballed from player
camera: ninth_feel.png (beacon pillar, MARKED/-3 popups, hint,
nearest 10m), ninth_shrine.png (hint + nearest 13m). Web stamp
20261216magic11 (self-heal loader kept), PCK 8,344,464 B chunked x6
reassembly byte-identical, chunks-first/index-last push, live
index+chunks verified byte-identical. APK
build/TheNinthPage_v2.1.0.apk (code 30) debug-signed, apksigner
verify PASS v2+v3 (JAVA_HOME=~/tools/jdk17).
Flags: hitstop/shake/popup numbers first-touch proposals for his
playtest; beacon alpha is a taste call; hint only in Verse I
before page 1 by design.

## v2.2.0 — original controller, Ward remap (2026-12-16 19:58 feedback)
Johnathan: controls still stiff, maybe Godot's 3rd-person controller
rather than an original movement system; Ward on K unreachable
(hands off WASD/mouse), remap; anything prototype left hindering
game/storytelling, change it.
Diagnosis: it WAS our code on CharacterBody3D, but prototype
leftovers were the stiffness: (1) movement snapped to 8 directions
(cloth-prototype requirement) quantising stick angles to 45deg;
(2) linear velocity ramps + sideways slide while facing caught up;
(3) cast rooted him, ward full-stopped him; (4) Q/E camera-turn and
J/Ctrl/K legacy keys from before mouse-look; (5) touch buttons +
desktop hint cluttering both platforms.
- Free analog camera-relative direction (compass label only reports
  nearest sector). Velocity steering: exponential speed ease (fast
  first step, soft arrival), velocity direction carves toward wish
  at capped rate (13->7.5 rad/s by speed), reversals plant-pivot
  (brake+steer harder). Facing turn rate scales with angle diff;
  body banks into turns. Radial deadzone rescale stick/pad.
- Cast mobile: stick steers at walk drift, facing tracks camera aim
  until bolt leaves. Ward mobile: slow strafe, faces wish/aim.
- Coyote 0.10s + jump buffer 0.12s; air momentum preserved.
- Camera: over-shoulder offset 0.34, velocity lookahead, sprint
  FOV 58->62. Touch buttons hidden on desktop until first touch
  (hint hides then); CAM likewise.
- REMAP: Ward RMB or F (K removed; RMB drag-orbit retired, MMB
  fallback), Dash Q (Ctrl removed), J attack removed (LMB),
  Q/E camera-turn removed. Title/hint/README updated.
Verified: --test PASS incl. new CONTROL free_angle dot=1.0 (input
22.5deg off-sector lands on input, not sector), CONTROL rmb_ward,
LOCO sprint_frames=10 walk_speed=1.57 stop_frames=12, MOUSE_LOOK,
full playthrough. Plate ninth_controls.png eyeballed (hero
left-of-centre, no touch buttons on desktop, new hint). Web stamp
20261216magic12 (self-heal loader kept), PCK 8,347,728 B chunked
x6 reassembly byte-identical. APK build/TheNinthPage_v2.2.0.apk
(code 31) debug-signed, apksigner verify PASS v2+v3.
Flags: steering/bank/lookahead numbers first-touch proposals;
shoulder offset is a taste call; RMB ward + LMB cast same hand --
watch for accidental wards while clicking.
