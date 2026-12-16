# Magic Prototype

Third-person magic prototype in Godot 4.7.2, Android-first. Our Hero
(capeless model) holds an open tome in his left hand just above the
waist and moves with 8-directional, camera-relative movement in a
compass courtyard. A wooden practice dummy stands at the north post;
two Quaternius mannequin dummies approach and stop at arm's length.

Current snapshot: **v0.9.1** (2026-12-16) — basic capeless Hero +
walk/run (judged "perfect"), plus the tome in his left hand. Combat
buttons are off in this snapshot while the base is tuned; magic
attacks return on top of this clean base.

## Controls
- **Android:** left thumb joystick (push = walk, full push = run),
  right thumb drag = camera, CAM = reset camera.
- **Desktop:** WASD/arrows move, Shift run, Q/E or right-drag camera,
  mouse wheel zoom.
- **Gamepad:** left stick move (depth = walk/run), right stick camera.

## Running it
The models are stored as base64 text chunks in `assets-b64/` (the
push route here is text-only). Restore them once after cloning:

```sh
python3 restore_assets.py
```

That rebuilds `assets/hero_tome_v18.glb`,
`assets/quaternius_dummy.glb` and `icon.png`, and verifies each
file's SHA-256 against `assets-b64/manifest.json`. Then open the
project in Godot 4.7.2 and run, or export the Android preset
(set your own keystore passwords in `export_presets.cfg` first —
they are redacted in this public repo).

Scripted movement test: run the project with `-- --test`.
See `REPORT.md` for the build/verification history.

## Repo workflow
Updates are pushed here as we test each build, so this repo tracks
the prototype's current state: source snapshot + the active models
(as base64 chunks). APKs and old model versions stay out of the repo
(see `.gitignore`).
