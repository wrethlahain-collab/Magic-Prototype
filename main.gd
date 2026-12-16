extends Node3D
## Cloth Prototype — 3rd-person controller, 8-directional movement, Android-first.
## Left thumb / WASD moves (snapped to 8 directions, camera-relative);
## stick push depth walks, full push runs. Right thumb drag orbits camera.
## BASIC RESTART (Johnathan 2026-12-16 16:50): basic capeless model
## + walk/run animations only, judged "perfect". v0.9.1 (16:58): ONE
## addition -- tome open in his left hand just above the waist, baked
## into idle/walk/run. v0.9.2 (17:19): walk/run stride-matched so feet
## plant instead of sliding (measured stance speeds: walk clip
## 0.58 m/s, run clip 2.65 m/s at model scale; anim rate now follows
## ACTUAL body speed through eased starts/stops/turns), plus ONE basic
## magical attack: ATK / J casts a neon-green Verdant Bolt from the
## tome. No sword/parry/dash.
## The north post is a wooden practice dummy; two Quaternius mannequin
## dummies approach and stop at arm's length (stage dressing for now).

const MODEL_PATH := "res://assets/hero_tome_v18.glb"  # BASIC capeless Hero + tome left hand above waist (v18)
const COMBAT_ENABLED := false  # no sword/parry/dash in this build
const MAGIC_ENABLED := true    # one basic magical attack (ATK / J)
const ENEMY_PATH := "res://assets/quaternius_dummy.glb"  # UAL mannequin, stripped to idle/walk/hit/death
const MODEL_SCALE := 1.8            # 0.955 m model -> ~1.72 m hero
const MODEL_YAW_OFFSET := 0.0       # verified from player-camera captures
const WALK_SPEED := 1.30
const RUN_SPEED := 4.0
const TURN_SPEED := 8.0
# Measured stance-foot ground speeds of the baked clips at MODEL_SCALE
# (Blender, hero_tome_v18): walk 0.58 m/s, run ~2.65 m/s at anim rate
# 1.0. Playback rate = actual body speed / clip speed, so planted
# feet stay planted through starts, stops and turns -- no sliding.
const WALK_CLIP_SPEED := 0.58
const RUN_CLIP_SPEED := 2.65
const GRAVITY := 22.0
const DIR_NAMES := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]

var player: CharacterBody3D
var model_pivot: Node3D
var anim: AnimationPlayer
var cam_rig: Node3D
var cam_arm: SpringArm3D
var camera: Camera3D
var cam_yaw := 0.0
var cam_pitch := -0.32
var cam_dist := 4.4

var state := "idle"                 # idle / walk / run / attack / parry / dash
var cur_dir_name := "-"
var test_input := Vector2.ZERO      # scripted-test override (x right, y forward)
var test_mode := false
var test_block := false

# Tome magic combat (fresh plan): ONE press plays LIGHT COMBO 1 only
# (single 1.0s swing) and casts one Arcane Bolt. No heavy, no combo
# chain, no long-press distinction -- holding ATK does nothing extra.
# A press mid-swing queues exactly one more. Planted facing-forward.
const CAST_LEN := 0.62              # basic cast: raise, loose, recover
const CAST_AT := 0.30               # bolt leaves the tome here
const SPELL_RANGE := 14.0           # target-assist range (proposal)
const SPELL_ARC_DOT := 0.20         # facing cone for target assist
const SPELLS := [
	{"name": "VERDANT BOLT", "color": Color(0.18, 1.0, 0.38),
		"speed": 13.0, "radius": 0.14, "knock": 1.6},
	{"name": "EMBER ORB", "color": Color(1.0, 0.45, 0.12),
		"speed": 10.5, "radius": 0.19, "knock": 2.4},
	{"name": "FROST LANCE", "color": Color(0.35, 0.85, 1.0),
		"speed": 15.0, "radius": 0.16, "knock": 3.2},
]
var attack_seg := 0                 # 0 = not attacking, else cast step 1..3
var attack_t := 0.0
var attack_queued := false          # one queued swing per press
var attack_dir := Vector3.FORWARD
var cast_done := [false, false, false]
var spells_cast := 0                # test evidence: casts this combo run
var spells: Array = []              # live projectiles
var spell_effects: Array = []       # impact bursts / rings
var enemy_hits := 0                 # test evidence
var atk_held := false
var ward_node: Node3D               # arcane ward disc shown while parrying
var tome_glow: MeshInstance3D       # glow orb at the tome while casting
var tome_light: OmniLight3D
const PARRY_SPEED := 1.5            # block clip 1.208s -> ~0.81s parry
const PARRY_CLIP_LEN := 1.208       # sword_block, played through in full
const DASH_SPEED := 2.1             # dash clip 1.54s -> ~0.73s burst
const DASH_CLIP_LEN := 1.542
const DASH_BURST := 7.0
var dash_t := 0.0
var dash_dir := Vector3.FORWARD
var dash_cd := 0.0
var block_btn_held := false
var prev_block_held := false
var parry_t := 0.0
var parry_queued := false           # pressed mid-swing/dash: fires at recovery
var parry_count := 0                # test evidence: one parry per press
var prev_atk_key := false
var prev_dash_key := false

# touch
var joy_id := -1
var joy_origin := Vector2.ZERO
var joy_vec := Vector2.ZERO
var cam_touch_id := -1
var cam_touch_last := Vector2.ZERO

# runtime cloak lag: baked clips carry steady drape/stream; this spring adds
# the transient swing on starts, stops and turns so the cloak has weight.
var skeleton: Skeleton3D
var cape_bones: Array = []          # {idx, share, edge}
var anim_scale := 1.0
var cloak_pitch := 0.0
var cloak_pitch_vel := 0.0
var cloak_roll := 0.0
var cloak_roll_vel := 0.0
var cloak_peak := 0.0               # test evidence
var prev_vel := Vector3.ZERO
var prev_yaw := 0.0
var cloak_probe := false

var hud_state: Label
var hud_dir: Label
var hud_dummy: Label
var tome_node: Node3D               # open tome, left hand (v16 model)
var cast_arm_bones: Array = []      # right arm chain, procedural cast raise
var sword_node: Node3D              # must stay null: sword removed

# practice dummy at the north marker
const DUMMY_POS := Vector3(0, 0, -7.0)
# (spell range/arc live with SPELLS above; dummy is a spell target)
var dummy_pivot: Node3D
var dummy_tilt := Vector2.ZERO      # pivot rotation x/z spring state
var dummy_tilt_vel := Vector2.ZERO
var dummy_twist := 0.0
var dummy_twist_vel := 0.0
var dummy_hits := 0
var dummy_flash_t := 0.0
var dummy_torso_mat: StandardMaterial3D
var dummy_pop: Label3D
var dummy_pop_t := 99.0
var dummy_particles: CPUParticles3D
var dummy_thock: AudioStreamPlayer
# synthesised hit-sound bank + polyphonic pool
var sfx_streams := {}
var sfx_pool: Array = []
var sfx_next := 0
var sfx_hit_variant := 0
var sfx_counts := {}                # test evidence: plays per sound
# placeholder enemies: Quaternius mannequins that approach and hold
const ENEMY_SPAWNS := [Vector3(-6.5, 0.05, -10.0), Vector3(6.5, 0.05, -10.0)]
const ENEMY_SPEED := 1.35           # proposal: slower than hero walk
const ENEMY_STOP_DIST := 1.65       # arm's length, proposal
const ENEMY_SEPARATION := 1.15
var enemies: Array = []             # {body, anim, jitter, arrived}
var enemies_active := true          # test parks them until its segment

var joy_base: Panel
var joy_knob: Panel
var atk_btn: Button
var block_btn: Button
var dash_btn: Button
var cam_btn: Button
# Which finger (touch index, or -1 for desktop mouse) owns each hold
# button. -2 = nobody. Buttons are press-origin hit-tested in _input:
# a stick/camera finger that drags across ATK can never press it, and
# emulate_mouse_from_touch is OFF so touches have no mouse twin.
var atk_touch_id := -2
var parry_touch_id := -2

var mats := {}

func _load_glb(path: String) -> Node3D:
	# Imported scene if the editor import exists; otherwise parse the
	# raw GLB at runtime (headless editor import is unreliable here,
	# and a missing import must never blank the hero/enemies).
	var packed: PackedScene = load(path)
	if packed != null:
		return packed.instantiate() as Node3D
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(path, state)
	if err != OK:
		push_error("GLB load failed %s err=%d" % [path, err])
		return null
	print("GLB runtime-loaded ", path)
	return doc.generate_scene(state) as Node3D

func mat(name: String, color: Color, rough: float = 0.92) -> StandardMaterial3D:
	if mats.has(name):
		return mats[name]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = 0.0
	mats[name] = m
	return m

func _ready() -> void:
	test_mode = "--test" in OS.get_cmdline_user_args()
	_build_environment()
	_build_stage()
	_build_player()
	_build_enemies()
	_build_camera()
	_build_hud()
	if test_mode:
		_run_test()
	elif "--magicshot" in OS.get_cmdline_user_args():
		_magic_shot()
	elif "--shot" in OS.get_cmdline_user_args():
		_shot_only()

# ---------------------------------------------------------------- environment
func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.16, 0.38, 0.68)
	sky_mat.sky_horizon_color = Color(0.62, 0.74, 0.82)
	sky_mat.ground_bottom_color = Color(0.32, 0.36, 0.30)
	sky_mat.ground_horizon_color = Color(0.72, 0.76, 0.74)
	sky.sky_material = sky_mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.34
	env.tonemap_exposure = 0.82
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.18
	env.adjustment_contrast = 1.06
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.78, 0.84, 0.88)
	env.fog_density = 0.003
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -38.0, 0.0)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)

# ---------------------------------------------------------------- stage
func _box(parent: Node, pos: Vector3, size: Vector3, material: Material,
		collide: bool = true, rot_y: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	mi.mesh = mesh
	mi.position = pos
	mi.rotation.y = rot_y
	parent.add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		body.position = pos
		body.rotation.y = rot_y
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.add_child(shape)
		parent.add_child(body)
	return mi

func _cyl(parent: Node, pos: Vector3, radius: float, height: float,
		material: Material, collide: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 14
	mesh.material = material
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		body.position = pos
		var shape := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = radius
		cyl.height = height
		shape.shape = cyl
		body.add_child(shape)
		parent.add_child(body)
	return mi

func _build_stage() -> void:
	var stage := Node3D.new()
	stage.name = "Stage"
	add_child(stage)

	# ground: stone plaza with a shader grid so movement reads clearly
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(44, 44)
	ground.mesh = plane
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 g = abs(fract(wp.xz) - 0.5);
	float line = smoothstep(0.46, 0.5, max(g.x, g.y));
	float checker = mod(floor(wp.x) + floor(wp.z), 2.0);
	vec3 base = mix(vec3(0.46, 0.44, 0.39), vec3(0.39, 0.38, 0.34), checker);
	float r = length(wp.xz);
	float ring = smoothstep(0.14, 0.05, abs(r - 7.0)) + smoothstep(0.10, 0.04, abs(r - 2.2));
	vec3 col = mix(base, vec3(0.38, 0.36, 0.32), line * 0.7);
	col = mix(col, vec3(0.16, 0.42, 0.52), clamp(ring, 0.0, 1.0) * 0.85);
	ALBEDO = col;
	ROUGHNESS = 0.95;
}
"""
	var ground_mat := ShaderMaterial.new()
	ground_mat.shader = sh
	ground.material_override = ground_mat
	stage.add_child(ground)
	var ground_body := StaticBody3D.new()
	var gshape := CollisionShape3D.new()
	var gbox := BoxShape3D.new()
	gbox.size = Vector3(44, 0.2, 44)
	gshape.shape = gbox
	gshape.position.y = -0.1
	ground_body.add_child(gshape)
	stage.add_child(ground_body)

	# grass apron beyond the plaza
	_box(stage, Vector3(0, -0.06, 0), Vector3(120, 0.1, 120),
		mat("grass", Color(0.20, 0.34, 0.18)), false)

	var stone := mat("stone", Color(0.46, 0.44, 0.39))
	var stone_dark := mat("stone_dark", Color(0.44, 0.43, 0.40))
	var wood := mat("wood", Color(0.40, 0.26, 0.14))
	var wood_dark := mat("wood_dark", Color(0.36, 0.25, 0.15))
	var teal := mat("teal", Color(0.14, 0.42, 0.50))
	var rust := mat("rust", Color(0.62, 0.30, 0.18))
	var leaf := mat("leaf", Color(0.13, 0.34, 0.15))
	var leaf2 := mat("leaf2", Color(0.18, 0.42, 0.17))
	var cream := mat("cream", Color(0.86, 0.80, 0.66))

	# perimeter low walls (arena 36 x 36), gap at north arch
	var wall_h := 1.1
	_box(stage, Vector3(0, wall_h / 2, 18), Vector3(36.6, wall_h, 0.6), stone)
	_box(stage, Vector3(-18, wall_h / 2, 0), Vector3(0.6, wall_h, 36.6), stone)
	_box(stage, Vector3(18, wall_h / 2, 0), Vector3(0.6, wall_h, 36.6), stone)
	_box(stage, Vector3(-10.5, wall_h / 2, -18), Vector3(15, wall_h, 0.6), stone)
	_box(stage, Vector3(10.5, wall_h / 2, -18), Vector3(15, wall_h, 0.6), stone)
	# wall caps
	for z in [18.0, -18.0]:
		_box(stage, Vector3(0, wall_h + 0.07, z), Vector3(36.8, 0.14, 0.85), stone_dark, false)
	for x in [-18.0, 18.0]:
		_box(stage, Vector3(x, wall_h + 0.07, 0), Vector3(0.85, 0.14, 36.8), stone_dark, false)

	# north arch gate
	_box(stage, Vector3(-2.6, 2.1, -18), Vector3(0.9, 4.2, 0.9), stone_dark)
	_box(stage, Vector3(2.6, 2.1, -18), Vector3(0.9, 4.2, 0.9), stone_dark)
	_box(stage, Vector3(0, 4.45, -18), Vector3(6.4, 0.7, 1.1), teal, false)
	_box(stage, Vector3(0, 3.95, -18), Vector3(6.4, 0.3, 0.8), cream, false)
	# invisible blocker in the arch so the hero stays in the arena
	_box(stage, Vector3(0, 1.5, -18), Vector3(4.4, 3.0, 0.4),
		mat("invisible", Color(0, 0, 0, 0)), true).visible = false

	# corner towers
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var p := Vector3(16.8 * sx, 0, 16.8 * sz)
			_cyl(stage, p + Vector3(0, 2.4, 0), 1.15, 4.8, stone)
			_cyl(stage, p + Vector3(0, 5.0, 0), 1.45, 0.4, stone_dark, false)
			var cone := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.05
			cm.bottom_radius = 1.55
			cm.height = 1.5
			cm.radial_segments = 14
			cm.material = rust
			cone.mesh = cm
			cone.position = p + Vector3(0, 5.95, 0)
			stage.add_child(cone)

	# 8 compass markers — the whole point of the stage. North (i=0) is
	# the wooden practice dummy instead of a post (Johnathan 2026-12-16).
	for i in 8:
		var a := deg_to_rad(45.0 * i)
		var dir := Vector3(sin(a), 0, -cos(a))   # i=0 -> north (-Z)
		var p := dir * 7.0
		if i == 0:
			_build_dummy(stage)
		else:
			_cyl(stage, p + Vector3(0, 0.55, 0), 0.16, 1.1, wood_dark)
			_box(stage, p + Vector3(0, 1.22, 0), Vector3(0.52, 0.34, 0.10),
				teal if i % 2 == 0 else rust, false, -a)
		var label := Label3D.new()
		label.text = DIR_NAMES[i]
		label.font_size = 128
		label.pixel_size = 0.004
		label.modulate = Color(1, 1, 1)
		label.outline_size = 12
		label.outline_modulate = Color(0.08, 0.10, 0.12)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position = p + Vector3(0, 2.45 if i == 0 else 1.75, 0)
		stage.add_child(label)

	# centre medallion post (low, walk-around)
	_cyl(stage, Vector3(0, 0.09, 0), 0.55, 0.18, stone_dark, false)
	_cyl(stage, Vector3(0, 0.24, 0), 0.34, 0.12, teal, false)

	# crates + barrels to weave between
	var crate_spots := [Vector3(-5, 0, -11), Vector3(-4.1, 0, -11), Vector3(-4.55, 0.9, -11),
		Vector3(9, 0, -6), Vector3(10, 0, -6.4), Vector3(-11, 0, 4),
		Vector3(6, 0, 11), Vector3(-8, 0, 12), Vector3(12.5, 0, 5)]
	for p in crate_spots:
		_box(stage, p + Vector3(0, 0.45, 0), Vector3(0.9, 0.9, 0.9), wood, true, 0.3)
	for p in [Vector3(4.5, 0, -12), Vector3(5.3, 0, -11.6), Vector3(-12, 0, -5),
			Vector3(11, 0, 10), Vector3(-6, 0, 8.5)]:
		_cyl(stage, p + Vector3(0, 0.5, 0), 0.36, 1.0, wood_dark)
		_cyl(stage, p + Vector3(0, 0.78, 0), 0.38, 0.09, stone_dark, false)

	# east platform + ramp (walk up, look over the plaza)
	_box(stage, Vector3(13.5, 0.55, -3.5), Vector3(5.5, 1.1, 6), stone)
	_box(stage, Vector3(13.5, 1.16, -3.5), Vector3(5.7, 0.12, 6.2), cream, false)
	var ramp := _box(stage, Vector3(9.2, 0.42, -3.5), Vector3(3.6, 0.18, 2.4), wood)
	ramp.rotation.z = deg_to_rad(17.0)
	var ramp_body := StaticBody3D.new()
	ramp_body.position = Vector3(9.2, 0.42, -3.5)
	ramp_body.rotation.z = deg_to_rad(17.0)
	var rshape := CollisionShape3D.new()
	var rbox := BoxShape3D.new()
	rbox.size = Vector3(3.6, 0.18, 2.4)
	rshape.shape = rbox
	ramp_body.add_child(rshape)
	stage.add_child(ramp_body)

	# west benches + lanterns
	for p in [Vector3(-13, 0, -8), Vector3(-13, 0, 8)]:
		_box(stage, p + Vector3(0, 0.45, 0), Vector3(0.6, 0.12, 2.6), wood)
		_box(stage, p + Vector3(0, 0.22, -1.0), Vector3(0.5, 0.44, 0.18), wood_dark)
		_box(stage, p + Vector3(0, 0.22, 1.0), Vector3(0.5, 0.44, 0.18), wood_dark)
	for p in [Vector3(-14, 0, 0), Vector3(14, 0, -13), Vector3(-3, 0, 14), Vector3(8, 0, 14)]:
		_cyl(stage, p + Vector3(0, 1.3, 0), 0.07, 2.6, stone_dark)
		var lamp_mat := StandardMaterial3D.new()
		lamp_mat.albedo_color = Color(1.0, 0.78, 0.42)
		lamp_mat.emission_enabled = true
		lamp_mat.emission = Color(1.0, 0.66, 0.30)
		lamp_mat.emission_energy_multiplier = 1.6
		_box(stage, p + Vector3(0, 2.75, 0), Vector3(0.34, 0.42, 0.34), lamp_mat, false)
		_box(stage, p + Vector3(0, 3.02, 0), Vector3(0.48, 0.10, 0.48), stone_dark, false)

	# trees outside + a few inside corners
	var tree_spots := [Vector3(-15, 0, -14), Vector3(15, 0, 14), Vector3(-15, 0, 14),
		Vector3(-24, 0, -10), Vector3(24, 0, -16), Vector3(-22, 0, 14),
		Vector3(23, 0, 12), Vector3(6, 0, -27), Vector3(-12, 0, -25), Vector3(13, 0, -25)]
	for i in tree_spots.size():
		var p: Vector3 = tree_spots[i]
		var inside: bool = absf(p.x) < 18.0 and absf(p.z) < 18.0
		_cyl(stage, p + Vector3(0, 1.1, 0), 0.22, 2.2, wood_dark, inside)
		for j in 3:
			var s := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 1.25 - 0.28 * j
			sm.height = sm.radius * 2.0
			sm.radial_segments = 12
			sm.rings = 8
			sm.material = leaf if (i + j) % 2 == 0 else leaf2
			s.mesh = sm
			s.position = p + Vector3(0.25 * sin(i * 2.1 + j), 2.9 + 0.85 * j, 0.25 * cos(i * 1.7 + j))
			stage.add_child(s)

# ---------------------------------------------------------------- dummy
func _build_dummy(stage: Node3D) -> void:
	# Wooden practice dummy on the north marker, facing the plaza (+Z).
	# Everything hangs off dummy_pivot at ground level so a connecting
	# swing rocks the whole figure on its base and it settles back.
	dummy_pivot = Node3D.new()
	dummy_pivot.name = "PracticeDummy"
	dummy_pivot.position = DUMMY_POS
	stage.add_child(dummy_pivot)

	var wood := mat("dummy_wood", Color(0.48, 0.32, 0.17))
	var wood_dark := mat("dummy_wood_dark", Color(0.34, 0.21, 0.11))
	var straw := Color(0.76, 0.62, 0.34)
	dummy_torso_mat = StandardMaterial3D.new()
	dummy_torso_mat.albedo_color = straw
	dummy_torso_mat.roughness = 0.95
	var rope := mat("dummy_rope", Color(0.55, 0.42, 0.26))
	var red := mat("dummy_red", Color(0.68, 0.18, 0.12))
	var cream := mat("dummy_cream", Color(0.90, 0.84, 0.68))

	# crossed feet + central post
	_box(dummy_pivot, Vector3(0, 0.07, 0), Vector3(1.25, 0.14, 0.30), wood_dark, false)
	_box(dummy_pivot, Vector3(0, 0.07, 0), Vector3(0.30, 0.14, 1.25), wood_dark, false)
	_cyl(dummy_pivot, Vector3(0, 0.85, 0), 0.11, 1.7, wood, false)
	# straw torso, wider at the shoulders, rope bands top and bottom
	var torso := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.36
	tm.bottom_radius = 0.27
	tm.height = 0.92
	tm.radial_segments = 14
	tm.material = dummy_torso_mat
	torso.mesh = tm
	torso.position = Vector3(0, 1.18, 0)
	dummy_pivot.add_child(torso)
	for y in [0.78, 1.58]:
		_cyl(dummy_pivot, Vector3(0, y, 0), 0.335 if y < 1.0 else 0.375,
			0.09, rope, false)
	# painted target rings on the chest, facing the plaza
	for ring in [[0.24, red, 0.315], [0.16, cream, 0.33], [0.08, red, 0.345]]:
		var disc := MeshInstance3D.new()
		var dm := CylinderMesh.new()
		dm.top_radius = ring[0]
		dm.bottom_radius = ring[0]
		dm.height = 0.03
		dm.radial_segments = 20
		dm.material = ring[1]
		disc.mesh = dm
		disc.rotation.x = PI / 2.0
		disc.position = Vector3(0, 1.24, ring[2])
		dummy_pivot.add_child(disc)
	# cross arms through the shoulders, straw mitts on the ends
	var arms := MeshInstance3D.new()
	var am := CylinderMesh.new()
	am.top_radius = 0.065
	am.bottom_radius = 0.065
	am.height = 1.65
	am.radial_segments = 10
	am.material = wood
	arms.mesh = am
	arms.rotation.z = PI / 2.0
	arms.position = Vector3(0, 1.52, 0)
	dummy_pivot.add_child(arms)
	for sx in [-0.86, 0.86]:
		var mitt := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.13
		sm.height = 0.26
		sm.radial_segments = 10
		sm.rings = 6
		sm.material = dummy_torso_mat
		mitt.mesh = sm
		mitt.position = Vector3(sx, 1.52, 0)
		dummy_pivot.add_child(mitt)
	# head: straw ball, wooden bowl helm, painted eyes facing +Z
	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.21
	hm.height = 0.42
	hm.radial_segments = 14
	hm.rings = 8
	hm.material = dummy_torso_mat
	head.mesh = hm
	head.position = Vector3(0, 1.88, 0)
	dummy_pivot.add_child(head)
	var helm := MeshInstance3D.new()
	var hlm := CylinderMesh.new()
	hlm.top_radius = 0.10
	hlm.bottom_radius = 0.26
	hlm.height = 0.17
	hlm.radial_segments = 14
	hlm.material = wood_dark
	helm.mesh = hlm
	helm.position = Vector3(0, 2.06, 0)
	dummy_pivot.add_child(helm)
	for sx in [-0.075, 0.075]:
		_box(dummy_pivot, Vector3(sx, 1.92, 0.195), Vector3(0.045, 0.045, 0.02),
			mat("dummy_eye", Color(0.10, 0.08, 0.06)), false)
	_box(dummy_pivot, Vector3(0, 1.80, 0.20), Vector3(0.13, 0.025, 0.02),
		mat("dummy_eye", Color(0.10, 0.08, 0.06)), false)

	# solid: the hero cannot walk through him
	var body := StaticBody3D.new()
	body.position = DUMMY_POS
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.9
	shape.shape = capsule
	shape.position.y = 0.98
	body.add_child(shape)
	stage.add_child(body)

	# splinters on a connecting hit
	dummy_particles = CPUParticles3D.new()
	dummy_particles.amount = 22
	dummy_particles.one_shot = true
	dummy_particles.explosiveness = 0.92
	dummy_particles.lifetime = 0.55
	dummy_particles.direction = Vector3(0, 0.55, 1)
	dummy_particles.spread = 42.0
	dummy_particles.initial_velocity_min = 1.6
	dummy_particles.initial_velocity_max = 3.4
	dummy_particles.gravity = Vector3(0, -7.5, 0)
	dummy_particles.scale_amount_min = 0.5
	dummy_particles.scale_amount_max = 1.0
	var chip := BoxMesh.new()
	chip.size = Vector3(0.035, 0.035, 0.11)
	chip.material = mat("dummy_chip", Color(0.72, 0.52, 0.28))
	dummy_particles.mesh = chip
	dummy_particles.position = DUMMY_POS + Vector3(0, 1.25, 0.30)
	dummy_particles.emitting = false
	stage.add_child(dummy_particles)

	# floating hit readout
	dummy_pop = Label3D.new()
	dummy_pop.text = ""
	dummy_pop.font_size = 96
	dummy_pop.pixel_size = 0.0038
	dummy_pop.modulate = Color(1.0, 0.88, 0.55)
	dummy_pop.outline_size = 14
	dummy_pop.outline_modulate = Color(0.10, 0.07, 0.03)
	dummy_pop.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	dummy_pop.position = DUMMY_POS + Vector3(0.62, 2.20, 0)
	stage.add_child(dummy_pop)

	_build_sfx()

func _build_sfx() -> void:
	# All sounds synthesised (no audio assets in the prototype):
	# three wood thocks for dummy impacts, a cast chime per spell,
	# a magic impact sparkle, dash whoosh, metallic ward ring.
	sfx_streams["hit1"] = _synth_thock(118.0, 12345, 0.16, 42.0)
	sfx_streams["hit2"] = _synth_thock(96.0, 777, 0.19, 34.0)
	sfx_streams["hit3"] = _synth_thock(142.0, 31337, 0.14, 50.0)
	sfx_streams["cast1"] = _synth_magic(660.0, 0.34, 111)
	sfx_streams["cast2"] = _synth_magic(440.0, 0.42, 222)
	sfx_streams["cast3"] = _synth_magic(880.0, 0.38, 333)
	sfx_streams["magic_hit"] = _synth_magic(990.0, 0.30, 444, true)
	sfx_streams["swing"] = _synth_whoosh(0.22, 900.0, 2600.0, 999)
	sfx_streams["parry"] = _synth_clang()
	for i in 8:
		var pl := AudioStreamPlayer.new()
		pl.bus = "Master"
		add_child(pl)
		sfx_pool.append(pl)
	dummy_thock = sfx_pool[0]

func _play_sfx(sname: String, volume_db: float = -6.0,
		pitch: float = 1.0) -> void:
	if not sfx_streams.has(sname) or sfx_pool.is_empty():
		return
	var pl: AudioStreamPlayer = sfx_pool[sfx_next]
	sfx_next = (sfx_next + 1) % sfx_pool.size()
	pl.stream = sfx_streams[sname]
	pl.volume_db = volume_db
	pl.pitch_scale = pitch * randf_range(0.94, 1.06)
	pl.play()
	sfx_counts[sname] = int(sfx_counts.get(sname, 0)) + 1

func _wav_from(samples: PackedFloat32Array, rate: int) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2,
			int(clampf(samples[i], -1.0, 1.0) * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav

func _synth_thock(base_hz: float, seed_value: int, dur: float,
		decay: float, crack: bool = false) -> AudioStreamWAV:
	# Wood/straw impact: low body thump + filtered noise knock; the
	# heavy version adds a short bright crack on the front.
	var rate := 22050
	var frames := int(rate * dur)
	var samples := PackedFloat32Array()
	samples.resize(frames)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var lp := 0.0
	var hp := 0.0
	for i in frames:
		var t := float(i) / rate
		var env := exp(-t * decay)
		var noise := rng.randf_range(-1.0, 1.0)
		lp = lp * 0.72 + noise * 0.28
		hp = noise - lp
		var s := (sin(TAU * base_hz * t) * 0.78
			+ sin(TAU * base_hz * 2.76 * t) * 0.22
			+ lp * 0.85) * env
		if crack:
			s += hp * 0.55 * exp(-t * 160.0)
			s += sin(TAU * base_hz * 0.5 * t) * 0.40 * exp(-t * 14.0)
		samples[i] = s * 0.82
	return _wav_from(samples, rate)

func _synth_whoosh(dur: float, from_hz: float, to_hz: float,
		seed_value: int) -> AudioStreamWAV:
	# Blade through air: band-swept noise with a swell-and-fall envelope,
	# peaking mid-swing rather than on the button press.
	var rate := 22050
	var frames := int(rate * dur)
	var samples := PackedFloat32Array()
	samples.resize(frames)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var lp := 0.0
	var lp2 := 0.0
	for i in frames:
		var t := float(i) / rate
		var frac := float(i) / float(frames)
		var env := sin(PI * pow(frac, 0.8))
		env *= env
		# one-pole lowpass whose cutoff sweeps with the blade speed
		var hz := lerpf(from_hz, to_hz, sin(PI * frac))
		var a := clampf(TAU * hz / rate, 0.02, 0.9)
		var noise := rng.randf_range(-1.0, 1.0)
		lp += a * (noise - lp)
		lp2 += a * (lp - lp2)
		samples[i] = (lp - lp2) * 2.4 * env
	return _wav_from(samples, rate)

func _synth_magic(base_hz: float, dur: float, seed_value: int,
		impact: bool = false) -> AudioStreamWAV:
	# Cast chime: pitch sweeps up with inharmonic sparkle partials;
	# impact version sweeps down with a noise burst on the front.
	var rate := 22050
	var frames := int(rate * dur)
	var samples := PackedFloat32Array()
	samples.resize(frames)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var phase := 0.0
	for i in frames:
		var t := float(i) / rate
		var frac := float(i) / float(frames)
		var hz := base_hz * (lerpf(1.5, 0.6, frac) if impact
			else lerpf(0.7, 1.6, frac))
		phase += TAU * hz / rate
		var env := sin(PI * pow(frac, 0.65))
		env *= env
		var s := sin(phase) * 0.55 + sin(phase * 2.02) * 0.22 \
			+ sin(phase * 3.01) * 0.12
		s += rng.randf_range(-1.0, 1.0) * 0.10 * (1.0 - frac)
		if impact:
			s += rng.randf_range(-1.0, 1.0) * 0.45 * exp(-t * 90.0)
		samples[i] = s * env * 0.85
	return _wav_from(samples, rate)

func _synth_clang() -> AudioStreamWAV:
	# Parry ring: inharmonic metallic partials over a short noise tick.
	var rate := 22050
	var frames := int(rate * 0.45)
	var samples := PackedFloat32Array()
	samples.resize(frames)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var partials := [1244.0, 1866.0, 2637.0, 3520.0]
	var gains := [0.50, 0.34, 0.22, 0.12]
	for i in frames:
		var t := float(i) / rate
		var s := rng.randf_range(-1.0, 1.0) * 0.35 * exp(-t * 220.0)
		for j in partials.size():
			s += sin(TAU * partials[j] * t) * gains[j] \
				* exp(-t * (16.0 + j * 9.0))
		samples[i] = s * 0.8
	return _wav_from(samples, rate)

# ---------------------------------------------------------------- spells
func _tome_hand_pos() -> Vector3:
	# World position of the left hand (tome) for cast origin + glow.
	if skeleton != null:
		for i in skeleton.get_bone_count():
			var bname := skeleton.get_bone_name(i)
			if bname.ends_with("LeftHand"):
				var pose := skeleton.get_bone_global_pose(i)
				return skeleton.global_transform * pose.origin
	return player.global_position + Vector3(0, 1.3, 0) + _facing_dir() * 0.4

func _spell_target() -> Dictionary:
	# Nearest target in the facing cone: practice dummy or an enemy.
	# Score favours close + centred. Empty dict = cast straight ahead.
	var best := {}
	var best_score := 1e9
	var origin := player.global_position + Vector3(0, 1.25, 0)
	var facing := _facing_dir()
	var candidates: Array = [{"kind": "dummy", "body": null,
		"point": DUMMY_POS + Vector3(0, 1.25, 0)}]
	for e in enemies:
		candidates.append({"kind": "enemy", "body": e["body"],
			"point": e["body"].global_position + Vector3(0, 1.1, 0),
			"enemy": e})
	for c in candidates:
		var to: Vector3 = c["point"] - origin
		to.y = 0.0
		var dist := to.length()
		if dist < 0.3 or dist > SPELL_RANGE:
			continue
		var dot := facing.dot(to / dist)
		if dot < SPELL_ARC_DOT:
			continue
		var score := dist - dot * 4.0
		if score < best_score:
			best_score = score
			best = c
	return best

func _cast_spell(seg: int) -> void:
	var def: Dictionary = SPELLS[seg - 1]
	var color: Color = def["color"]
	var origin := _tome_hand_pos() + _facing_dir() * 0.30 + Vector3(0, 0.08, 0)
	var target := _spell_target()
	var aim := _facing_dir()
	aim.y = 0.02
	if not target.is_empty():
		aim = (target["point"] - origin).normalized()
	var node := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = def["radius"]
	sphere.height = def["radius"] * 2.0
	sphere.radial_segments = 16
	sphere.rings = 12
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 2.2
	sphere.material = m
	node.mesh = sphere
	add_child(node)
	node.global_position = origin
	# sparkle trail (world-space so it streams behind the orb)
	var trail := CPUParticles3D.new()
	trail.amount = 28
	trail.lifetime = 0.38
	trail.local_coords = false
	trail.direction = Vector3(0, 1, 0)
	trail.spread = 180.0
	trail.initial_velocity_min = 0.15
	trail.initial_velocity_max = 0.55
	trail.gravity = Vector3(0, 0.6, 0)
	trail.scale_amount_min = 0.35
	trail.scale_amount_max = 0.8
	var chip := SphereMesh.new()
	chip.radius = 0.035
	chip.height = 0.07
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.albedo_color = color.lightened(0.35)
	chip.material = cm
	trail.mesh = chip
	node.add_child(trail)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.4
	light.omni_range = 3.2
	node.add_child(light)
	spells.append({"node": node, "vel": aim * float(def["speed"]),
		"seg": seg, "name": def["name"], "color": color,
		"speed": float(def["speed"]), "knock": float(def["knock"]),
		"target": target, "life": 0.0})
	spells_cast += 1
	_play_sfx("cast%d" % seg, -8.0, 1.0)
	print("CAST ", def["name"], " target=",
		target.get("kind", "none"))

func _update_spells(delta: float) -> void:
	if delta <= 0.0:
		return
	for sp in spells.duplicate():
		sp["life"] = float(sp["life"]) + delta
		var node: MeshInstance3D = sp["node"]
		var target: Dictionary = sp["target"]
		if not target.is_empty():
			var point: Vector3 = target["point"]
			if target["kind"] == "enemy" and is_instance_valid(target["body"]):
				point = target["body"].global_position + Vector3(0, 1.1, 0)
			var desired: Vector3 = (point - node.global_position).normalized() \
				* float(sp["speed"])
			var vel: Vector3 = sp["vel"].lerp(desired,
				1.0 - exp(-3.6 * delta))
			sp["vel"] = vel.normalized() * float(sp["speed"])
		node.global_position += sp["vel"] * delta
		node.scale = Vector3.ONE * (1.0 + 0.18 * sin(sp["life"] * 26.0))
		var hit_kind := ""
		var hit_enemy := {}
		if node.global_position.distance_to(DUMMY_POS + Vector3(0, 1.25, 0)) < 0.85:
			hit_kind = "dummy"
		else:
			for e in enemies:
				if node.global_position.distance_to(
						e["body"].global_position + Vector3(0, 1.1, 0)) < 0.85:
					hit_kind = "enemy"
					hit_enemy = e
					break
		if hit_kind != "" or sp["life"] > 2.4 \
				or node.global_position.y < 0.06:
			_spell_impact(sp, node.global_position, hit_kind, hit_enemy)
			spells.erase(sp)
			node.queue_free()
	# impact bursts + expanding rings
	for fx in spell_effects.duplicate():
		fx["t"] = float(fx["t"]) + delta
		if fx.has("ring"):
			var f := clampf(fx["t"] / 0.45, 0.0, 1.0)
			var sc := lerpf(0.25, float(fx["max_scale"]), f)
			fx["ring"].scale = Vector3(sc, sc, sc)
			fx["mat"].albedo_color.a = 0.75 * (1.0 - f)
		if fx["t"] > float(fx["life"]):
			spell_effects.erase(fx)
			fx["node"].queue_free()

func _spell_impact(sp: Dictionary, point: Vector3, kind: String,
		enemy: Dictionary) -> void:
	var color: Color = sp["color"]
	# burst of sparks
	var burst := CPUParticles3D.new()
	burst.amount = 30
	burst.one_shot = true
	burst.explosiveness = 0.95
	burst.lifetime = 0.55
	burst.direction = Vector3(0, 1, 0)
	burst.spread = 180.0
	burst.initial_velocity_min = 1.2
	burst.initial_velocity_max = 3.2
	burst.gravity = Vector3(0, -2.5, 0)
	burst.scale_amount_min = 0.4
	burst.scale_amount_max = 1.0
	var chip := SphereMesh.new()
	chip.radius = 0.04
	chip.height = 0.08
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.albedo_color = color.lightened(0.3)
	chip.material = cm
	burst.mesh = chip
	add_child(burst)
	burst.global_position = point
	burst.emitting = true
	spell_effects.append({"node": burst, "t": 0.0, "life": 0.7})
	# expanding ring facing the hero
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.42
	torus.outer_radius = 0.5
	torus.rings = 28
	torus.ring_segments = 6
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = Color(color.r, color.g, color.b, 0.75)
	torus.material = rm
	ring.mesh = torus
	add_child(ring)
	ring.global_position = point
	ring.rotation = Vector3(PI / 2.0, player.rotation.y, 0)
	spell_effects.append({"node": ring, "ring": ring, "mat": rm,
		"t": 0.0, "life": 0.45, "max_scale": 1.6 + 0.5 * int(sp["seg"])})
	if kind == "":
		return
	_play_sfx("magic_hit", -7.0, 1.0)
	var dir: Vector3 = sp["vel"]
	dir.y = 0.0
	dir = dir.normalized()
	if kind == "dummy":
		dummy_hits += 1
		dummy_tilt_vel += Vector2(dir.z, -dir.x) * float(sp["knock"])
		dummy_twist_vel += (1.4 if int(sp["seg"]) % 2 == 1 else -1.4)
		dummy_flash_t = 0.16
		dummy_particles.direction = Vector3(dir.x, 0.55, dir.z)
		dummy_particles.restart()
		dummy_pop.text = "%s %d" % [sp["name"], dummy_hits]
		dummy_pop.modulate = color.lightened(0.25)
		dummy_pop_t = 0.0
		dummy_pop.modulate.a = 1.0
		sfx_hit_variant = (sfx_hit_variant + 1) % 3
		_play_sfx("hit%d" % (sfx_hit_variant + 1), -9.0, 1.0)
		if hud_dummy != null:
			hud_dummy.text = "MAGIC HITS %d" % dummy_hits
	elif kind == "enemy" and not enemy.is_empty():
		enemy_hits += 1
		enemy["hit_t"] = 0.55
		enemy["flash_t"] = 0.22
		var body: CharacterBody3D = enemy["body"]
		body.velocity.x += dir.x * float(sp["knock"]) * 2.2
		body.velocity.z += dir.z * float(sp["knock"]) * 2.2
		var eanim: AnimationPlayer = enemy["anim"]
		if eanim != null and eanim.has_animation("Hit_Chest"):
			eanim.play("Hit_Chest")
	print("SPELL HIT ", sp["name"], " -> ", kind)

func _update_dummy(delta: float) -> void:
	if dummy_pivot == null or delta <= 0.0:
		return
	# damped spring back to upright, with a little overshoot wobble
	var k := 52.0
	var c := 3.6
	dummy_tilt_vel += (-k * dummy_tilt - c * dummy_tilt_vel) * delta
	dummy_tilt += dummy_tilt_vel * delta
	dummy_twist_vel += (-k * dummy_twist - c * dummy_twist_vel) * delta
	dummy_twist += dummy_twist_vel * delta
	dummy_pivot.rotation = Vector3(dummy_tilt.x, dummy_twist, dummy_tilt.y)
	if dummy_flash_t > 0.0:
		dummy_flash_t -= delta
		var f := clampf(dummy_flash_t / 0.14, 0.0, 1.0)
		dummy_torso_mat.albedo_color = Color(0.76, 0.62, 0.34) \
			.lerp(Color(1.0, 0.92, 0.72), f)
	if dummy_pop_t < 0.9:
		dummy_pop_t += delta
		dummy_pop.position = DUMMY_POS + Vector3(0.62,
			2.20 + dummy_pop_t * 0.55, 0)
		dummy_pop.modulate.a = clampf(1.0 - dummy_pop_t / 0.9, 0.0, 1.0)

# ---------------------------------------------------------------- player
func _build_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player"
	player.position = Vector3(0, 0.05, 2.8)
	player.rotation.y = PI  # face north, toward the arch
	player.floor_snap_length = 0.35
	player.floor_max_angle = deg_to_rad(50.0)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.70
	shape.shape = capsule
	shape.position.y = 0.87
	player.add_child(shape)
	add_child(player)

	model_pivot = Node3D.new()
	model_pivot.name = "ModelPivot"
	model_pivot.rotation.y = MODEL_YAW_OFFSET
	player.add_child(model_pivot)

	var model: Node3D = _load_glb(MODEL_PATH)
	model.scale = Vector3.ONE * MODEL_SCALE
	model_pivot.add_child(model)
	# Basic model (v18): tome open in left hand, no sword in the model.
	tome_node = model.find_child("Tome", true, false) as Node3D
	sword_node = model.find_child("UploadedSword", true, false) as Node3D
	print("BASIC tome_left_hand tome_present=", tome_node != null,
		" sword_present=", sword_node != null)
	# arcane ward disc (shown while parrying) + tome glow orb/light
	ward_node = Node3D.new()
	ward_node.name = "ArcaneWard"
	var ward_ring := MeshInstance3D.new()
	var wt := TorusMesh.new()
	wt.inner_radius = 0.62
	wt.outer_radius = 0.72
	wt.rings = 36
	wt.ring_segments = 8
	var wm := StandardMaterial3D.new()
	wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.albedo_color = Color(0.45, 0.75, 1.0, 0.85)
	wt.material = wm
	ward_ring.mesh = wt
	ward_ring.rotation.x = PI / 2.0
	ward_node.add_child(ward_ring)
	var ward_disc := MeshInstance3D.new()
	var wd := CylinderMesh.new()
	wd.top_radius = 0.62
	wd.bottom_radius = 0.62
	wd.height = 0.02
	wd.radial_segments = 36
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.albedo_color = Color(0.35, 0.65, 1.0, 0.22)
	wd.material = dm
	ward_disc.mesh = wd
	ward_disc.rotation.x = PI / 2.0
	ward_node.add_child(ward_disc)
	ward_node.visible = false
	add_child(ward_node)
	tome_glow = MeshInstance3D.new()
	var gs := SphereMesh.new()
	gs.radius = 0.09
	gs.height = 0.18
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.albedo_color = Color(0.25, 1.0, 0.45, 0.85)
	gs.material = gm
	tome_glow.mesh = gs
	tome_glow.visible = false
	add_child(tome_glow)
	tome_light = OmniLight3D.new()
	tome_light.light_color = Color(0.25, 1.0, 0.45)
	tome_light.light_energy = 0.0
	tome_light.omni_range = 3.0
	add_child(tome_light)

	anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim == null:
		push_error("No AnimationPlayer in cloth model")
		return
	skeleton = model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton != null:
		var row_share := [0.16, 0.18, 0.20, 0.22, 0.24]
		for i in skeleton.get_bone_count():
			var bname := skeleton.get_bone_name(i)
			if bname.begins_with("cloth_cape_"):
				var row := int(bname.right(1))
				var col := bname.substr(11, bname.length() - 12)
				var edge := 1.0 if col in ["LL", "RR"] else (0.5 if col in ["L", "R"] else 0.0)
				cape_bones.append({"idx": i, "share": row_share[row], "edge": edge})
		print("CAPE BONES ", cape_bones.size())
		for i in skeleton.get_bone_count():
			var bn := skeleton.get_bone_name(i)
			if bn.ends_with("RightArm"):
				cast_arm_bones.append({"idx": i, "amt": 1.0})
			elif bn.ends_with("RightForeArm"):
				cast_arm_bones.append({"idx": i, "amt": 0.45})
	cloak_probe = "--cloakprobe" in OS.get_cmdline_user_args()
	_prepare_animations()
	# manual advance so the cloak spring can override cape bones after the
	# animation has posed the skeleton each frame
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	anim.play("idle")
	state = "idle"

func _prepare_animations() -> void:
	# Work on duplicates: strip horizontal hip travel (in-place clips),
	# loop locomotion/idle, keep combo/block/dash one-shot for the state machine.
	var lib := AnimationLibrary.new()
	var clips := {
		"walk": ["walk", true],
		"run": ["run", true],
		"idle": ["idle", true],
	}
	for out_name in clips:
		var src_name: String = clips[out_name][0]
		if not anim.has_animation(src_name):
			push_error("Missing animation " + src_name)
			continue
		var a: Animation = anim.get_animation(src_name).duplicate()
		a.loop_mode = Animation.LOOP_LINEAR if clips[out_name][1] \
			else Animation.LOOP_NONE
		for t in a.get_track_count():
			if a.track_get_type(t) == Animation.TYPE_POSITION_3D \
					and String(a.track_get_path(t)).contains("Hips"):
				var first: Vector3 = a.track_get_key_value(t, 0)
				for k in a.track_get_key_count(t):
					var v: Vector3 = a.track_get_key_value(t, k)
					a.track_set_key_value(t, k, Vector3(first.x, v.y, first.z))
		lib.add_animation(out_name, a)
	for lib_name in anim.get_animation_library_list():
		anim.remove_animation_library(lib_name)
	anim.add_animation_library("", lib)
	for pair in [["idle", "walk"], ["walk", "idle"], ["walk", "run"],
			["run", "walk"], ["idle", "run"], ["run", "idle"]]:
		anim.set_blend_time(pair[0], pair[1], 0.28)

func _make_idle(walk: Animation) -> Animation:
	var idle := Animation.new()
	idle.length = 2.4
	idle.loop_mode = Animation.LOOP_LINEAR
	var sample_t := 0.0
	for t in walk.get_track_count():
		var type := walk.track_get_type(t)
		var path := walk.track_get_path(t)
		var nt := idle.add_track(type)
		idle.track_set_path(nt, path)
		match type:
			Animation.TYPE_POSITION_3D:
				var v: Vector3 = walk.position_track_interpolate(t, sample_t)
				var bob := 0.006 if String(path).contains("Hips") else 0.0
				idle.position_track_insert_key(nt, 0.0, v)
				idle.position_track_insert_key(nt, 1.2, v + Vector3(0, bob, 0))
				idle.position_track_insert_key(nt, 2.4, v)
			Animation.TYPE_ROTATION_3D:
				var q: Quaternion = walk.rotation_track_interpolate(t, sample_t)
				idle.rotation_track_insert_key(nt, 0.0, q)
				idle.rotation_track_insert_key(nt, 2.4, q)
			Animation.TYPE_SCALE_3D:
				var s: Vector3 = walk.scale_track_interpolate(t, sample_t)
				idle.scale_track_insert_key(nt, 0.0, s)
				idle.scale_track_insert_key(nt, 2.4, s)
			_:
				idle.track_insert_key(nt, 0.0, walk.value_track_interpolate(t, sample_t))
	return idle

# ---------------------------------------------------------------- enemies
func _build_enemies() -> void:
	# Two Quaternius UAL mannequins as placeholder enemies. Tinted rust
	# and slate so they read as hostiles against the hero; red ring at
	# their feet. They approach, stop at arm's length, and face him.
	var probe: Node3D = _load_glb(ENEMY_PATH)
	if probe == null:
		push_error("Enemy model failed to load: " + ENEMY_PATH)
		return
	probe.free()
	var tints := [Color(0.72, 0.30, 0.20), Color(0.30, 0.36, 0.48)]
	for i in ENEMY_SPAWNS.size():
		var body := CharacterBody3D.new()
		body.name = "DummyEnemy%d" % (i + 1)
		body.position = ENEMY_SPAWNS[i]
		body.floor_snap_length = 0.35
		body.collision_layer = 2        # hero (mask 1) is not shoved by them
		body.collision_mask = 1         # they collide with world + hero
		var shape := CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.32
		capsule.height = 1.70
		shape.shape = capsule
		shape.position.y = 0.87
		body.add_child(shape)
		add_child(body)
		var model: Node3D = _load_glb(ENEMY_PATH)
		body.add_child(model)
		var enemy_mats: Array = []
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			var mesh_inst := mi as MeshInstance3D
			for surf in mesh_inst.mesh.get_surface_count():
				var m := StandardMaterial3D.new()
				m.albedo_color = tints[i] if surf == 0 else tints[i].darkened(0.45)
				m.roughness = 0.85
				m.metallic = 0.0
				m.emission_enabled = true
				m.emission = Color(0.7, 0.5, 1.0)
				m.emission_energy_multiplier = 0.0
				mesh_inst.set_surface_override_material(surf, m)
				enemy_mats.append(m)
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.42
		torus.outer_radius = 0.52
		torus.rings = 24
		torus.ring_segments = 6
		torus.material = mat("enemy_ring", Color(0.78, 0.16, 0.12))
		ring.mesh = torus
		ring.position.y = 0.04
		body.add_child(ring)
		var label := Label3D.new()
		label.text = "DUMMY %d" % (i + 1)
		label.font_size = 64
		label.pixel_size = 0.0035
		label.modulate = Color(1.0, 0.62, 0.50)
		label.outline_size = 10
		label.outline_modulate = Color(0.10, 0.05, 0.04)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position.y = 2.15
		body.add_child(label)
		var eanim := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if eanim != null:
			for clip_name in ["Walk", "Idle"]:
				if eanim.has_animation(clip_name):
					var a: Animation = eanim.get_animation(clip_name)
					a.loop_mode = Animation.LOOP_LINEAR
					for t in a.get_track_count():
						if a.track_get_type(t) == Animation.TYPE_POSITION_3D \
								and String(a.track_get_path(t)).contains("root"):
							var first: Vector3 = a.track_get_key_value(t, 0)
							for k in a.track_get_key_count(t):
								var v: Vector3 = a.track_get_key_value(t, k)
								a.track_set_key_value(t, k, Vector3(first.x, v.y, first.z))
			eanim.set_blend_time("Walk", "Idle", 0.25)
			eanim.set_blend_time("Idle", "Walk", 0.25)
			eanim.play("Walk")
			eanim.seek(0.37 * i, true)  # de-sync the pair
		enemies.append({"body": body, "anim": eanim,
			"jitter": [0.92, 1.08][i], "arrived": false,
			"hit_t": 0.0, "flash_t": 0.0, "mats": enemy_mats})
	print("ENEMIES spawned=", enemies.size())

func _update_enemies(delta: float) -> void:
	if not enemies_active or player == null:
		return
	for e in enemies:
		var body: CharacterBody3D = e["body"]
		if float(e.get("flash_t", 0.0)) > 0.0:
			e["flash_t"] = float(e["flash_t"]) - delta
			var fe := clampf(float(e["flash_t"]) / 0.22, 0.0, 1.0) * 1.6
			for m in e.get("mats", []):
				m.emission_energy_multiplier = fe
		if float(e.get("hit_t", 0.0)) > 0.0:
			# spell-struck: knockback slide + hit reaction, no approach
			e["hit_t"] = float(e["hit_t"]) - delta
			var hv := body.velocity
			hv.x = move_toward(hv.x, 0.0, 7.0 * delta)
			hv.z = move_toward(hv.z, 0.0, 7.0 * delta)
			hv.y = -0.5 if body.is_on_floor() else hv.y - GRAVITY * delta
			body.velocity = hv
			body.move_and_slide()
			continue
		var to_hero := player.global_position - body.global_position
		to_hero.y = 0.0
		var dist := to_hero.length()
		var dir := to_hero / dist if dist > 0.01 else Vector3.ZERO
		for other in enemies:
			if other == e:
				continue
			var away: Vector3 = body.global_position - other["body"].global_position
			away.y = 0.0
			var d := away.length()
			if d > 0.01 and d < ENEMY_SEPARATION:
				dir += (away / d) * (1.0 - d / ENEMY_SEPARATION) * 0.9
		var arrived: bool = dist <= ENEMY_STOP_DIST
		e["arrived"] = arrived
		var vel := body.velocity
		if arrived:
			vel.x = move_toward(vel.x, 0.0, 10.0 * delta)
			vel.z = move_toward(vel.z, 0.0, 10.0 * delta)
		else:
			var wish: Vector3 = dir.normalized() * ENEMY_SPEED * float(e["jitter"])
			vel.x = move_toward(vel.x, wish.x, 6.0 * delta)
			vel.z = move_toward(vel.z, wish.z, 6.0 * delta)
		vel.y = -0.5 if body.is_on_floor() else vel.y - GRAVITY * delta
		body.velocity = vel
		body.move_and_slide()
		if dist > 0.01:
			var target_yaw := atan2(dir.x, dir.z)
			body.rotation.y = lerp_angle(body.rotation.y, target_yaw,
				1.0 - exp(-6.0 * delta))
		var eanim: AnimationPlayer = e["anim"]
		if eanim != null:
			var want := "Idle" if arrived else "Walk"
			if eanim.current_animation != want:
				eanim.play(want)
			eanim.speed_scale = 1.0 if arrived else 0.95 * e["jitter"]

# ---------------------------------------------------------------- camera
func _build_camera() -> void:
	cam_rig = Node3D.new()
	cam_rig.name = "CamRig"
	add_child(cam_rig)
	cam_arm = SpringArm3D.new()
	cam_arm.spring_length = cam_dist
	cam_arm.margin = 0.25
	cam_rig.add_child(cam_arm)
	camera = Camera3D.new()
	camera.fov = 58.0
	camera.near = 0.08
	cam_arm.add_child(camera)
	camera.current = true
	_update_camera(1.0)

func _update_camera(delta: float) -> void:
	var target := player.global_position + Vector3(0, 1.55, 0)
	var k := 1.0 - exp(-14.0 * delta) if delta < 1.0 else 1.0
	cam_rig.global_position = cam_rig.global_position.lerp(target, k)
	cam_rig.rotation = Vector3(cam_pitch, cam_yaw, 0)
	cam_arm.spring_length = lerpf(cam_arm.spring_length, cam_dist, k)

# ---------------------------------------------------------------- HUD
func _panel_style(color: Color, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.corner_radius_top_left = radius
	s.corner_radius_top_right = radius
	s.corner_radius_bottom_left = radius
	s.corner_radius_bottom_right = radius
	s.border_color = Color(0.85, 0.72, 0.45)
	s.set_border_width_all(2)
	return s

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var title := Label.new()
	title.text = "CLOTH PROTOTYPE"
	title.position = Vector2(18, 12)
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(1, 0.96, 0.88))
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(title)

	hud_state = Label.new()
	hud_state.text = "IDLE"
	hud_state.position = Vector2(18, 46)
	hud_state.add_theme_font_size_override("font_size", 20)
	hud_state.add_theme_color_override("font_color", Color(0.55, 0.85, 1.0))
	hud_state.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	hud_state.add_theme_constant_override("shadow_offset_x", 2)
	hud_state.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(hud_state)

	hud_dummy = Label.new()
	hud_dummy.text = "MAGIC HITS 0"
	hud_dummy.position = Vector2(18, 74)
	hud_dummy.add_theme_font_size_override("font_size", 18)
	hud_dummy.add_theme_color_override("font_color", Color(1.0, 0.82, 0.52))
	hud_dummy.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	hud_dummy.add_theme_constant_override("shadow_offset_x", 2)
	hud_dummy.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(hud_dummy)

	hud_dir = Label.new()
	hud_dir.text = "-"
	hud_dir.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	hud_dir.position = Vector2(-90, 12)
	hud_dir.size = Vector2(72, 44)
	hud_dir.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_dir.add_theme_font_size_override("font_size", 34)
	hud_dir.add_theme_color_override("font_color", Color(1, 0.90, 0.62))
	layer.add_child(hud_dir)

	var hint := Label.new()
	hint.text = "Stick: push = walk, full push = run  ·  ATK / J = Verdant Bolt"
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.position = Vector2(-330, -40)
	hint.size = Vector2(660, 30)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 17)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))
	hint.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	hint.add_theme_constant_override("shadow_offset_x", 2)
	hint.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(hint)

	joy_base = Panel.new()
	joy_base.size = Vector2(150, 150)
	joy_base.add_theme_stylebox_override("panel",
		_panel_style(Color(0.08, 0.10, 0.12, 0.35), 75))
	joy_base.visible = false
	joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(joy_base)
	joy_knob = Panel.new()
	joy_knob.size = Vector2(64, 64)
	joy_knob.add_theme_stylebox_override("panel",
		_panel_style(Color(0.92, 0.88, 0.78, 0.75), 32))
	joy_knob.visible = false
	joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(joy_knob)

	# round attack button, smaller parry button just above it
	atk_btn = Button.new()
	atk_btn.text = "ATK"
	atk_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	atk_btn.position = Vector2(-156, -156)
	atk_btn.size = Vector2(132, 132)
	atk_btn.add_theme_font_size_override("font_size", 30)
	atk_btn.add_theme_stylebox_override("normal",
		_panel_style(Color(0.05, 0.55, 0.22, 0.85), 66))
	atk_btn.add_theme_stylebox_override("pressed",
		_panel_style(Color(0.20, 0.95, 0.40, 0.95), 66))
	atk_btn.add_theme_stylebox_override("hover",
		_panel_style(Color(0.05, 0.55, 0.22, 0.85), 66))
	atk_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	atk_btn.focus_mode = Control.FOCUS_NONE
	atk_btn.visible = MAGIC_ENABLED
	layer.add_child(atk_btn)

	block_btn = Button.new()
	block_btn.text = "PARRY"
	block_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	block_btn.position = Vector2(-136, -258)
	block_btn.size = Vector2(92, 92)
	block_btn.add_theme_font_size_override("font_size", 19)
	block_btn.add_theme_stylebox_override("normal",
		_panel_style(Color(0.14, 0.30, 0.42, 0.78), 46))
	block_btn.add_theme_stylebox_override("pressed",
		_panel_style(Color(0.25, 0.52, 0.72, 0.95), 46))
	block_btn.add_theme_stylebox_override("hover",
		_panel_style(Color(0.14, 0.30, 0.42, 0.78), 46))
	block_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block_btn.focus_mode = Control.FOCUS_NONE
	block_btn.visible = COMBAT_ENABLED
	layer.add_child(block_btn)

	dash_btn = Button.new()
	dash_btn.text = "DASH"
	dash_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	dash_btn.position = Vector2(-262, -140)
	dash_btn.size = Vector2(92, 92)
	dash_btn.add_theme_font_size_override("font_size", 19)
	dash_btn.add_theme_stylebox_override("normal",
		_panel_style(Color(0.16, 0.38, 0.30, 0.78), 46))
	dash_btn.add_theme_stylebox_override("pressed",
		_panel_style(Color(0.28, 0.66, 0.50, 0.95), 46))
	dash_btn.add_theme_stylebox_override("hover",
		_panel_style(Color(0.16, 0.38, 0.30, 0.78), 46))
	dash_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dash_btn.focus_mode = Control.FOCUS_NONE
	dash_btn.visible = COMBAT_ENABLED
	layer.add_child(dash_btn)

	cam_btn = Button.new()
	cam_btn.text = "CAM"
	cam_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	cam_btn.position = Vector2(-124, 64)
	cam_btn.size = Vector2(100, 48)
	cam_btn.add_theme_font_size_override("font_size", 20)
	cam_btn.add_theme_stylebox_override("normal",
		_panel_style(Color(0.10, 0.16, 0.20, 0.72), 14))
	cam_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cam_btn.focus_mode = Control.FOCUS_NONE
	layer.add_child(cam_btn)

func _reset_camera() -> void:
	cam_yaw = player.rotation.y + PI
	cam_pitch = -0.32

# ---------------------------------------------------------------- input
func _btn_hit(btn: Button, pos: Vector2) -> bool:
	return btn != null and btn.get_global_rect().has_point(pos)

func _button_press(pos: Vector2, finger: int) -> bool:
	# Only a press that STARTS on a button counts. Stick/camera fingers
	# start elsewhere, so dragging across ATK/PARRY/DASH never fires it.
	if _btn_hit(atk_btn, pos) and atk_touch_id == -2:
		atk_touch_id = finger
		atk_btn.modulate = Color(1.35, 1.35, 1.35)
		_attack_down()
		return true
	if _btn_hit(block_btn, pos) and parry_touch_id == -2:
		parry_touch_id = finger
		block_btn.modulate = Color(1.35, 1.35, 1.35)
		block_btn_held = true
		return true
	if _btn_hit(dash_btn, pos):
		_press_dash()
		return true
	if _btn_hit(cam_btn, pos):
		_reset_camera()
		return true
	return false

func _button_release(finger: int) -> bool:
	var handled := false
	if finger == atk_touch_id:
		atk_touch_id = -2
		atk_btn.modulate = Color.WHITE
		_attack_up()
		handled = true
	if finger == parry_touch_id:
		parry_touch_id = -2
		block_btn.modulate = Color.WHITE
		block_btn_held = false
		handled = true
	return handled

func _input(event: InputEvent) -> void:
	# Buttons first, by press origin + finger id. Everything else falls
	# through to _unhandled_input (stick / camera). Touch has no mouse
	# twin (emulate_mouse_from_touch=false in project.godot), so the
	# movement stick cannot arrive here disguised as a click.
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed:
			if _button_press(e.position, e.index):
				get_viewport().set_input_as_handled()
		elif _button_release(e.index):
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var e := event as InputEventMouseButton
		if e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				if _button_press(e.position, -1):
					get_viewport().set_input_as_handled()
			elif _button_release(-1):
				get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	var vp := get_viewport().get_visible_rect().size
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed:
			if e.position.x < vp.x * 0.45 and joy_id == -1:
				joy_id = e.index
				joy_origin = e.position
				joy_vec = Vector2.ZERO
				joy_base.position = joy_origin - joy_base.size / 2
				joy_knob.position = joy_origin - joy_knob.size / 2
				joy_base.visible = true
				joy_knob.visible = true
			elif cam_touch_id == -1:
				cam_touch_id = e.index
				cam_touch_last = e.position
		else:
			if e.index == joy_id:
				joy_id = -1
				joy_vec = Vector2.ZERO
				joy_base.visible = false
				joy_knob.visible = false
			if e.index == cam_touch_id:
				cam_touch_id = -1
	elif event is InputEventScreenDrag:
		var e := event as InputEventScreenDrag
		if e.index == joy_id:
			var d := e.position - joy_origin
			var max_r := 62.0
			if d.length() > max_r:
				d = d.normalized() * max_r
			joy_vec = Vector2(d.x / max_r, -d.y / max_r)
			joy_knob.position = joy_origin + d - joy_knob.size / 2
		elif e.index == cam_touch_id:
			var rel := e.position - cam_touch_last
			cam_touch_last = e.position
			_orbit(rel)
	elif event is InputEventMouseMotion:
		var e := event as InputEventMouseMotion
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) \
				or Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
			_orbit(e.relative)
	elif event is InputEventMouseButton:
		var e := event as InputEventMouseButton
		# NO left-click attack, and no mouse twin for touches
		# (emulate_mouse_from_touch=false): buttons are press-origin
		# hit-tested in _input by finger id. Attack is ATK button / J /
		# gamepad X only -- the movement stick can never swing.
		if e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam_dist = clampf(cam_dist - 0.4, 2.6, 7.0)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_dist = clampf(cam_dist + 0.4, 2.6, 7.0)

func _orbit(rel: Vector2) -> void:
	cam_yaw -= rel.x * 0.0052
	cam_pitch = clampf(cam_pitch - rel.y * 0.0042, -1.05, 0.28)

func _read_input() -> Dictionary:
	# returns {vec: Vector2 (x right, y forward), run: bool, analog: bool}
	# Stick depth: past the deadzone walks, pushed past RUN_PUSH runs
	# (hysteresis so it does not flicker at the boundary).
	if test_mode:
		return {"vec": test_input, "run": test_input.length() > 0.72,
			"analog": true}
	if joy_id != -1 and joy_vec.length() > 0.12:
		var push := joy_vec.length()
		var run := push > (0.62 if state == "run" else 0.72)
		return {"vec": joy_vec, "run": run, "analog": true}
	var v := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		v.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		v.x += 1.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		v.y += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		v.y -= 1.0
	if v.length() > 0.01:
		var run := Input.is_physical_key_pressed(KEY_SHIFT)
		return {"vec": v.normalized() * (1.0 if run else 0.55),
			"run": run, "analog": true}
	# gamepad left stick, same depth rule
	var pad := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X),
		-Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if pad.length() > 0.18:
		var run := pad.length() > (0.62 if state == "run" else 0.72)
		return {"vec": pad, "run": run, "analog": true}
	return {"vec": Vector2.ZERO, "run": false, "analog": false}

func _block_held() -> bool:
	if not COMBAT_ENABLED:
		return false
	if test_mode:
		return test_block
	return block_btn_held or Input.is_physical_key_pressed(KEY_K) \
		or Input.is_joy_button_pressed(0, JOY_BUTTON_B) \
		or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT) > 0.4

func _facing_dir() -> Vector3:
	return Vector3(sin(player.rotation.y), 0, cos(player.rotation.y))

func _attack_down() -> void:
	if not MAGIC_ENABLED:
		return
	if atk_held:
		return
	atk_held = true
	# No heavy / no long-press: the press itself casts. Holding the
	# button afterwards does nothing -- a fresh press is the next combo.
	_request_attack()

func _attack_up() -> void:
	atk_held = false

func _request_attack() -> void:
	# One basic magical attack, planted facing-forward. The stick is
	# never read here: walk/run belongs to the movement stick alone.
	if attack_seg > 0:
		attack_queued = true  # exactly one more cast
		return
	_start_cast()

func _start_cast() -> void:
	attack_seg = 1
	attack_t = 0.0
	cast_done = [false, false, false]
	attack_dir = _facing_dir()
	state = "cast"
	anim.play("idle", 0.18)
	anim_scale = 1.0

func _end_attack() -> void:
	attack_seg = 0
	attack_queued = false
	state = "idle"
	anim.play("idle", 0.18)
	anim_scale = 1.0

func _press_parry() -> void:
	if not COMBAT_ENABLED:
		return
	# One press = one parry behind the arcane ward. Holding never
	# freezes the pose and never retriggers: clip plays through in
	# full, then idle; another parry needs a fresh press.
	if state == "parry":
		return
	if attack_seg > 0:
		if attack_t > CAST_LEN * 0.62:
			_start_parry()  # cancel late recovery
		else:
			parry_queued = true
		return
	if state == "dash":
		parry_queued = true
		return
	_start_parry()

func _start_parry() -> void:
	attack_seg = 0
	attack_queued = false
	parry_queued = false
	parry_t = 0.0
	parry_count += 1
	state = "parry"
	anim.play("block", 0.08)
	anim.seek(0.0, true)
	anim_scale = PARRY_SPEED
	get_tree().create_timer(0.16).timeout.connect(
		func() -> void: _play_sfx("parry", -9.0, 1.15))

func _press_dash() -> void:
	if not COMBAT_ENABLED:
		return
	if dash_cd > 0.0 or state == "dash":
		return
	var inp := _read_input()
	var vec: Vector2 = inp["vec"]
	dash_dir = _wish_dir(vec) if vec.length() > 0.12 else _facing_dir()
	parry_queued = false
	attack_seg = 0
	attack_queued = false
	state = "dash"
	dash_t = 0.0
	player.rotation.y = atan2(dash_dir.x, dash_dir.z) - MODEL_YAW_OFFSET
	anim.play("dash", 0.06)
	anim.seek(0.0, true)
	anim_scale = DASH_SPEED
	_play_sfx("swing", -16.0, 0.72)

func _wish_dir(vec: Vector2) -> Vector3:
	# snap input to 8 directions relative to the camera
	var ang := atan2(vec.x, vec.y)
	var snapped := roundf(ang / (PI / 4.0)) * (PI / 4.0)
	var sv := Vector2(sin(snapped), cos(snapped))
	var sector := int(roundf(snapped / (PI / 4.0)))
	cur_dir_name = DIR_NAMES[((sector % 8) + 8) % 8]
	var fwd := -camera.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := camera.global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	return (right * sv.x + fwd * sv.y).normalized()

# ---------------------------------------------------------------- cloak lag
func _process(delta: float) -> void:
	if anim != null:
		anim.advance(delta * anim_scale)
	_update_cast_pose()
	_update_cloak(delta)
	_update_dummy(delta)
	_update_spells(delta)
	if ward_node != null:
		ward_node.visible = state == "parry"
		if ward_node.visible:
			ward_node.global_position = player.global_position \
				+ _facing_dir() * 0.85 + Vector3(0, 1.25, 0)
			ward_node.rotation.y = player.rotation.y
			var ws := 1.0 + 0.06 * sin(Time.get_ticks_msec() * 0.02)
			ward_node.scale = Vector3(ws, ws, ws)
	if tome_glow != null:
		var casting := attack_seg > 0 or state == "parry"
		tome_glow.visible = casting
		if casting:
			tome_glow.global_position = _tome_hand_pos() + Vector3(0, 0.10, 0)
			var gp := 1.0 + 0.35 * sin(Time.get_ticks_msec() * 0.018)
			tome_glow.scale = Vector3(gp, gp, gp)
			tome_light.global_position = tome_glow.global_position
			tome_light.light_energy = 1.5
		else:
			tome_light.light_energy = 0.0

func _update_cast_pose() -> void:
	# Right arm raises toward the target while casting (the basic
	# model has no cast clip; idle carries the body, this carries
	# the gesture). Envelope peaks as the bolt looses.
	if skeleton == null or attack_seg == 0:
		return
	var f := clampf(attack_t / CAST_LEN, 0.0, 1.0)
	var env := sin(PI * pow(f, 0.8))
	for b in cast_arm_bones:
		var q := Quaternion(Vector3.RIGHT, -1.05 * env * float(b["amt"]))
		var idx: int = b["idx"]
		skeleton.set_bone_pose_rotation(idx,
			q * skeleton.get_bone_pose_rotation(idx))

func _update_cloak(delta: float) -> void:
	if skeleton == null or cape_bones.is_empty() or delta <= 0.0:
		return
	var vel := player.velocity
	vel.y = 0.0
	var accel := (vel - prev_vel) / delta
	prev_vel = vel
	var yaw_rate := wrapf(player.rotation.y - prev_yaw, -PI, PI) / delta
	prev_yaw = player.rotation.y
	# acceleration in hero-local space (forward = facing)
	var basis_yaw := Basis(Vector3.UP, player.rotation.y)
	var local_accel := basis_yaw.inverse() * accel
	var target_pitch := clampf(local_accel.z * 0.028, -0.38, 0.38)
	var target_roll := clampf(-local_accel.x * 0.026 - yaw_rate * 0.055, -0.34, 0.34)
	if cloak_probe:
		target_pitch = 0.55
		target_roll = 0.0
	# damped spring, slight overshoot so the hem settles like cloth
	var omega := 6.8
	var zeta := 0.34
	cloak_pitch_vel += (omega * omega * (target_pitch - cloak_pitch)
		- 2.0 * zeta * omega * cloak_pitch_vel) * delta
	cloak_pitch += cloak_pitch_vel * delta
	cloak_roll_vel += (omega * omega * (target_roll - cloak_roll)
		- 2.0 * zeta * omega * cloak_roll_vel) * delta
	cloak_roll += cloak_roll_vel * delta
	cloak_peak = maxf(cloak_peak, absf(cloak_pitch))
	for b in cape_bones:
		var share: float = b["share"] * (1.0 + 0.12 * b["edge"])
		var q := Quaternion(Vector3.FORWARD, cloak_pitch * share) \
			* Quaternion(Vector3.RIGHT, cloak_roll * share)
		var idx: int = b["idx"]
		skeleton.set_bone_pose_rotation(idx,
			q * skeleton.get_bone_pose_rotation(idx))

# ---------------------------------------------------------------- movement
func _physics_process(delta: float) -> void:
	_update_enemies(delta)
	if not test_mode:
		if Input.is_physical_key_pressed(KEY_Q):
			cam_yaw += 1.9 * delta
		if Input.is_physical_key_pressed(KEY_E):
			cam_yaw -= 1.9 * delta
		var rx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
		var ry := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
		if absf(rx) > 0.15 or absf(ry) > 0.15:
			_orbit(Vector2(rx, ry) * 620.0 * delta)
		var atk_key := Input.is_physical_key_pressed(KEY_J) \
			or Input.is_joy_button_pressed(0, JOY_BUTTON_X)
		if atk_key and not prev_atk_key:
			_attack_down()
		elif not atk_key and prev_atk_key:
			_attack_up()
		prev_atk_key = atk_key
		var dash_key := Input.is_physical_key_pressed(KEY_SPACE) \
			or Input.is_joy_button_pressed(0, JOY_BUTTON_A) \
			or Input.is_joy_button_pressed(0, JOY_BUTTON_RIGHT_SHOULDER)
		if dash_key and not prev_dash_key:
			_press_dash()
		prev_dash_key = dash_key

	var inp := _read_input()
	var vec: Vector2 = inp["vec"]
	var want_run: bool = inp["run"]
	var mag := clampf(vec.length(), 0.0, 1.0)
	var wish := Vector3.ZERO
	if mag > 0.12:
		wish = _wish_dir(vec)
	else:
		cur_dir_name = "-"

	dash_cd = maxf(0.0, dash_cd - delta)
	var block_held := _block_held()
	if block_held and not prev_block_held:
		_press_parry()
	prev_block_held = block_held

	# --- dash: burst in stick/facing direction, then back to locomotion ---
	if state == "dash":
		dash_t += delta
		var dash_len := DASH_CLIP_LEN / DASH_SPEED
		var burst := DASH_BURST * pow(clampf(1.0 - dash_t / dash_len, 0.0, 1.0), 0.7)
		var dvel := player.velocity
		dvel.x = dash_dir.x * burst
		dvel.z = dash_dir.z * burst
		dvel.y = -0.5 if player.is_on_floor() else dvel.y - GRAVITY * delta
		player.velocity = dvel
		player.move_and_slide()
		if dash_t >= dash_len:
			state = "idle"
			dash_cd = 0.25
			anim_scale = 1.0
			if parry_queued:
				_start_parry()
			elif attack_queued:
				attack_queued = false
				_start_cast()
			else:
				anim.play("idle")
		_update_camera(delta)
		_update_hud()
		return

	# --- combat states own movement while active ---
	if attack_seg > 0:
		attack_t += delta
		attack_seg = 1  # one basic spell
		if not cast_done[0] and attack_t >= CAST_AT:
			cast_done[0] = true
			_cast_spell(1)
		# planted: eases to a stop, no stick steering while casting
		var vel := player.velocity
		var hv := Vector2(vel.x, vel.z).move_toward(Vector2.ZERO, 10.0 * delta)
		vel.x = hv.x
		vel.z = hv.y
		vel.y = -0.5 if player.is_on_floor() else vel.y - GRAVITY * delta
		player.velocity = vel
		player.move_and_slide()
		if attack_t >= CAST_LEN:
			if attack_queued:
				attack_queued = false
				_start_cast()
			else:
				_end_attack()
		_update_camera(delta)
		_update_hud()
		return

	if state == "parry":
		# Plays through in full at PARRY_SPEED -- anim_scale never hits 0,
		# so holding the button cannot freeze him in the pose. When the
		# clip completes he returns to idle even if still held; another
		# parry needs a fresh press.
		parry_t += delta
		anim_scale = PARRY_SPEED
		var vel := player.velocity
		vel.x = move_toward(vel.x, 0.0, 18.0 * delta)
		vel.z = move_toward(vel.z, 0.0, 18.0 * delta)
		vel.y = -0.5 if player.is_on_floor() else vel.y - GRAVITY * delta
		player.velocity = vel
		player.move_and_slide()
		if wish != Vector3.ZERO:
			var target_yaw := atan2(wish.x, wish.z) - MODEL_YAW_OFFSET
			player.rotation.y = lerp_angle(player.rotation.y, target_yaw,
				1.0 - exp(-6.0 * delta))
		if parry_t >= PARRY_CLIP_LEN / PARRY_SPEED:
			state = "idle"
			anim.play("idle")
			anim_scale = 1.0
		_update_camera(delta)
		_update_hud()
		return

	# --- locomotion: stick depth walks, full push runs ---
	var target_speed := 0.0
	var new_state := "idle"
	if wish != Vector3.ZERO:
		if want_run:
			target_speed = RUN_SPEED
			new_state = "run"
		else:
			# walk speed grows with push depth up to the run boundary
			target_speed = WALK_SPEED * clampf(0.45 + 0.75 * mag, 0.55, 1.0)
			new_state = "walk"

	# Eased velocity: gentle launch, firmer settle, curved turns --
	# the body never snaps to full speed or glides to a stop while
	# the feet have already quit (the old "slide into place").
	var vel := player.velocity
	var hv := Vector2(vel.x, vel.z)
	var cur_speed := hv.length()
	var accel := 6.5
	if wish == Vector3.ZERO:
		accel = 8.5
	elif target_speed < cur_speed:
		accel = 7.5
	hv = hv.move_toward(Vector2(wish.x, wish.z) * target_speed,
		accel * delta)
	vel.x = hv.x
	vel.z = hv.y
	if player.is_on_floor():
		vel.y = -0.5
	else:
		vel.y -= GRAVITY * delta
	player.velocity = vel
	player.move_and_slide()

	if wish != Vector3.ZERO:
		var target_yaw := atan2(wish.x, wish.z) - MODEL_YAW_OFFSET
		var turn_rate := TURN_SPEED if cur_speed < 2.0 else 5.5
		player.rotation.y = lerp_angle(player.rotation.y, target_yaw,
			1.0 - exp(-turn_rate * delta))

	# Animation state follows ACTUAL speed (with hysteresis), so he
	# walks up into the run and settles back through walk to idle.
	var speed_now := Vector2(player.velocity.x,
		player.velocity.z).length()
	if wish == Vector3.ZERO and speed_now < 0.18:
		new_state = "idle"
	elif speed_now > 2.25 or (state == "run" and speed_now > 1.95
			and want_run):
		new_state = "run"
	else:
		new_state = "walk"
	_set_state(new_state, speed_now)
	_update_camera(delta)
	_update_hud()

func _update_hud() -> void:
	var label := state.to_upper()
	if state == "parry":
		label = "PARRY"
	if state == "cast" and attack_seg > 0:
		label = "CAST · %s" % SPELLS[attack_seg - 1]["name"]
	var show_dir := cur_dir_name if state in ["walk", "run", "dash"] else "-"
	hud_state.text = label + ("  ·  " + show_dir if show_dir != "-" else "")
	hud_dir.text = show_dir

func _set_state(new_state: String, speed: float) -> void:
	if anim == null:
		return
	if new_state != state:
		state = new_state
		anim.play(state)
	match state:
		"walk":
			anim_scale = clampf(speed / WALK_CLIP_SPEED, 0.35, 2.45)
		"run":
			anim_scale = clampf(speed / RUN_CLIP_SPEED, 0.60, 1.65)
		_:
			anim_scale = 1.0

# ---------------------------------------------------------------- scripted test
func _run_test() -> void:
	enemies_active = false  # parked until the enemy segment
	await get_tree().physics_frame
	await get_tree().process_frame
	print("ANIMS: ", anim.get_animation_list())
	await _shot("00_idle")
	var fails := 0
	# basic model + tome: tome present, no sword, idle/walk/run only
	var anim_names := anim.get_animation_list()
	var basic_ok: bool = tome_node != null and sword_node == null \
		and anim_names.size() == 3 and "idle" in anim_names \
		and "walk" in anim_names and "run" in anim_names \
		and atk_btn.visible and not block_btn.visible \
		and not dash_btn.visible
	print("BASIC anims=", anim_names, " tome=", tome_node != null,
		" sword=", sword_node != null,
		" ", "OK" if basic_ok else "FAIL")
	if not basic_ok:
		fails += 1
	var dirs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(1, -1),
		Vector2(0, -1), Vector2(-1, -1), Vector2(-1, 0), Vector2(-1, 1)]
	for i in dirs.size():
		player.global_position = Vector3(0, 0.05, 3.2)
		player.velocity = Vector3.ZERO
		player.rotation.y = 0.0
		cam_yaw = 0.0
		cam_pitch = -0.32
		_update_camera(1.0)
		var start := player.global_position
		test_input = dirs[i].normalized() * 0.5  # half push = walk
		for f in 75:
			await get_tree().physics_frame
		var moved := player.global_position - start
		moved.y = 0.0
		# camera yaw 0 looks toward -Z, so input (x, y) -> world (x, -y)
		var expect := Vector3(dirs[i].x, 0, -dirs[i].y).normalized()
		var dot := moved.normalized().dot(expect) if moved.length() > 0.05 else 0.0
		var facing := Vector3(sin(player.rotation.y), 0, cos(player.rotation.y))
		var fdot := facing.dot(expect)
		var ok: bool = dot > 0.97 and fdot > 0.95 and state == "walk" \
			and anim.current_animation == "walk" and moved.length() > 0.8
		print("DIR ", DIR_NAMES[i], " moved=", snappedf(moved.length(), 0.01),
			" dot=", snappedf(dot, 0.001), " facing=", snappedf(fdot, 0.001),
			" state=", state, " ", "OK" if ok else "FAIL")
		if not ok:
			fails += 1
		if i in [0, 1, 2, 4]:
			await _shot("dir_%d_%s" % [i, DIR_NAMES[i]])
	# run check
	player.global_position = Vector3(0, 0.05, 6.0)
	player.velocity = Vector3.ZERO
	cam_yaw = 0.0
	_update_camera(1.0)
	var rstart := player.global_position
	test_input = Vector2(0, 1)  # full push = run
	for f in 60:
		await get_tree().physics_frame
	var rmoved := player.global_position - rstart
	await _shot("run_north")
	var rok: bool = state == "run" and anim.current_animation == "run" \
		and Vector3(rmoved.x, 0, rmoved.z).length() > 2.6
	print("CLOAK peak pitch during run start=", snappedf(cloak_peak, 0.001),
		" cape_bones=", cape_bones.size())
	print("RUN moved=", snappedf(Vector3(rmoved.x, 0, rmoved.z).length(), 0.01),
		" state=", state, " ", "OK" if rok else "FAIL")
	if not rok:
		fails += 1
	# stop -> idle
	test_input = Vector2.ZERO
	for f in 40:
		await get_tree().physics_frame
	var iok: bool = state == "idle" and anim.current_animation == "idle"
	print("IDLE state=", state, " ", "OK" if iok else "FAIL")
	if not iok:
		fails += 1
	await _shot("final_idle")
	# --- regression: movement stick must never attack. v0.6.0 shipped
	# from a frozen pre-fix snapshot and brought the bug back (touch
	# mouse-twin = left-click attack). Now emulate_mouse_from_touch is
	# off and buttons are press-origin/finger-id routed in _input.
	# Simulate short + long stick touches (with mouse twins, in case
	# emulation ever returns) dragged right across the ATK button.
	for hold_frames in [5, 30]:
		var tp := Vector2(200, 500)
		var touch := InputEventScreenTouch.new()
		touch.index = 0
		touch.position = tp
		touch.pressed = true
		_input(touch)
		_unhandled_input(touch)
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.position = tp
		mb.pressed = true
		_input(mb)
		_unhandled_input(mb)
		var drag := InputEventScreenDrag.new()
		drag.index = 0
		drag.position = atk_btn.get_global_rect().get_center()
		_input(drag)
		_unhandled_input(drag)
		for f in hold_frames:
			await get_tree().physics_frame
		touch.pressed = false
		touch.position = atk_btn.get_global_rect().get_center()
		_input(touch)
		_unhandled_input(touch)
		mb.pressed = false
		mb.position = atk_btn.get_global_rect().get_center()
		_input(mb)
		_unhandled_input(mb)
		for f in 10:
			await get_tree().physics_frame
		var sok: bool = attack_seg == 0 and not atk_held and state == "idle"
		print("STICK_NO_ATTACK hold_frames=", hold_frames, " state=", state,
			" attack_seg=", attack_seg, " ", "OK" if sok else "FAIL")
		if not sok:
			fails += 1
	# --- basic magic: ATK press casts ONE neon-green Verdant Bolt
	# that hits the practice dummy; parry/dash stay inert.
	player.global_position = Vector3(0, 0.05, -1.0)
	player.velocity = Vector3.ZERO
	player.rotation.y = PI  # face north, dummy at z=-7
	cam_yaw = 0.0
	_update_camera(1.0)
	for f in 10:
		await get_tree().physics_frame
	var atk_tp := atk_btn.get_global_rect().get_center()
	var atk_touch := InputEventScreenTouch.new()
	atk_touch.index = 1
	atk_touch.position = atk_tp
	atk_touch.pressed = true
	_input(atk_touch)
	for f in 6:
		await get_tree().physics_frame
	atk_touch.pressed = false
	_input(atk_touch)
	_press_dash()
	test_block = true
	for f in 90:
		await get_tree().physics_frame
	test_block = false
	var green: Color = SPELLS[0]["color"]
	var magic_ok: bool = spells_cast == 1 and dummy_hits >= 1 \
		and green.g > 0.9 and green.r < 0.4 and parry_count == 0 \
		and state == "idle"
	print("MAGIC casts=", spells_cast, " dummy_hits=", dummy_hits,
		" color=", green, " state=", state,
		" ", "OK" if magic_ok else "FAIL")
	if not magic_ok:
		fails += 1
	# --- placeholder enemies: spawn NW/NE, approach, stop at arm's
	# length facing the hero, walk clip while closing, idle on arrival
	player.global_position = Vector3(0, 0.05, 2.8)
	player.velocity = Vector3.ZERO
	player.rotation.y = PI
	cam_yaw = 0.0
	cam_pitch = -0.32
	test_input = Vector2.ZERO
	for i in enemies.size():
		enemies[i]["body"].global_position = ENEMY_SPAWNS[i]
		enemies[i]["body"].velocity = Vector3.ZERO
	enemies_active = true
	var start_dists: Array = []
	for e in enemies:
		start_dists.append(e["body"].global_position.distance_to(player.global_position))
	var walk_seen := false
	for f in 60 * 14:
		await get_tree().physics_frame
		if f == 150:
			await _shot("enemies_approach")
		for e in enemies:
			if e["anim"] != null and e["anim"].current_animation == "Walk":
				walk_seen = true
		if enemies.all(func(e): return e["arrived"]):
			break
	for f in 40:
		await get_tree().physics_frame
	await _shot("enemies_arrived")
	var enemy_ok: bool = enemies.size() == 2 and walk_seen
	var enemy_report := ""
	for i in enemies.size():
		var e = enemies[i]
		var body: CharacterBody3D = e["body"]
		var d := body.global_position.distance_to(player.global_position)
		var facing := Vector3(sin(body.rotation.y), 0, cos(body.rotation.y))
		var to_hero := (player.global_position - body.global_position)
		to_hero.y = 0.0
		var fdot := facing.dot(to_hero.normalized())
		var idle_ok: bool = e["anim"] != null \
			and e["anim"].current_animation == "Idle"
		enemy_report += " [%d start=%.1f end=%.2f facing=%.2f idle=%s]" % \
			[i, start_dists[i], d, fdot, idle_ok]
		enemy_ok = enemy_ok and d < start_dists[i] - 5.0 \
			and d >= ENEMY_STOP_DIST - 0.35 and d <= ENEMY_STOP_DIST + 0.45 \
			and fdot > 0.9 and idle_ok
	var pair_sep: float = enemies[0]["body"].global_position.distance_to(
		enemies[1]["body"].global_position)
	enemy_ok = enemy_ok and pair_sep > 0.8
	print("ENEMIES", enemy_report, " pair_sep=", snappedf(pair_sep, 0.01),
		" walk_seen=", walk_seen, " ", "OK" if enemy_ok else "FAIL")
	if not enemy_ok:
		fails += 1
	enemies_active = false
	for i in enemies.size():
		enemies[i]["body"].global_position = ENEMY_SPAWNS[i]
	# let the dummy wobble settle upright
	for f in 60:
		await get_tree().physics_frame
	var settle_ok: bool = dummy_tilt.length() < 0.05
	print("DUMMY settle tilt=", snappedf(dummy_tilt.length(), 0.001),
		" ", "OK" if settle_ok else "FAIL")
	if not settle_ok:
		fails += 1
	await _shot("dummy_idle")
	await _shot("final_idle")
	print("TEST ", "PASS" if fails == 0 else "FAIL fails=%d" % fails)
	get_tree().quit(0 if fails == 0 else 1)

func _magic_shot() -> void:
	enemies_active = false
	player.global_position = Vector3(0, 0.05, -1.0)
	player.rotation.y = PI
	cam_yaw = 0.0
	cam_pitch = -0.32
	_update_camera(1.0)
	for f in 20:
		await get_tree().physics_frame
	_attack_down()
	_attack_up()
	for f in 24:
		await get_tree().physics_frame
	await _shot("magic_cast")
	for f in 45:
		await get_tree().physics_frame
	await _shot("magic_impact")
	get_tree().quit(0)

func _shot_only() -> void:
	for f in 50:
		await get_tree().physics_frame
	test_input = Vector2(0, 1)
	test_mode = true
	for f in 45:
		await get_tree().physics_frame
	await _shot("hero_run")
	get_tree().quit(0)

func _shot(name: String) -> void:
	if "--noshot" in OS.get_cmdline_user_args():
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://screenshots/%s.png" % name)
	print("SHOT ", name)
