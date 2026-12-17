extends Node3D
## THE NINTH PAGE — original 3rd-person controller (v2.2.0).
## Free analog camera-relative movement (no 8-direction snap: that was
## a cloth-prototype leftover and read as stiffness), velocity steering
## that carves turns, bank into turns, coyote/buffered jump, mobile
## cast/ward. Desktop: LMB cast, RMB/F ward, Q dash, Shift run.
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

const MODEL_PATH := "res://assets/hero_tome_v21.glb"  # v21: longer-stride walk/run for exploration; other clips = v20
const COMBAT_ENABLED := true   # THE NINTH PAGE: ward + dash live
const MAGIC_ENABLED := true    # one basic magical attack (ATK / J)
const ENEMY_PATH := "res://assets/ninth/skeleton_warrior_anim.glb"
const DEVIL_PATH := "res://assets/ninth/devil_character_anim.glb"
const STATUE_PATH := "res://assets/ninth/guanyin_buddha.glb"
const MODEL_SCALE := 1.8            # 0.955 m model -> ~1.72 m hero
const MODEL_YAW_OFFSET := 0.0       # verified from player-camera captures
const WALK_SPEED := 1.80   # brisk exploration walk (was 1.30, too slow)
const RUN_SPEED := 4.65    # sprint top speed (was 4.0)
const TURN_SPEED := 10.0
# Measured stance-foot ground speeds of the v21 clips (Blender):
# walk 0.912, run 2.138 model units/s; x MODEL_SCALE 1.8
# = 1.64 / 3.85 m/s in game. Playback rate follows actual speed,
# so feet plant through starts/stops/turns (no slide). Longer
# stride (step 0.75/1.60 m) keeps cadence human at brisk speeds.
const WALK_CLIP_SPEED := 1.64
const RUN_CLIP_SPEED := 3.85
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
	{"name": "BLOOM BURST", "color": Color(0.30, 1.0, 0.45),
		"speed": 10.5, "radius": 0.19, "knock": 3.4},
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
var ward_mouse_held := false   # RMB ward (K was unreachable, 2026-12-16)
var touch_seen := false        # touch buttons appear only for touch play
var hint_label: Label
var lean_roll := 0.0           # bank into turns (visual, model pivot)
var coyote_t := 0.0
var jump_buffer_t := 0.0
var prev_block_held := false
var parry_t := 0.0
var parry_queued := false           # pressed mid-swing/dash: fires at recovery
var parry_count := 0                # test evidence: one parry per press
var prev_atk_key := false
var prev_dash_key := false
var prev_jump_key := false
var prev_pause_key := false
var prev_mute_key := false
# Mouse look (Johnathan 2026-12-16): pointer captured during play so
# the camera turns without click-drag. Released for title/pause/end.
var mouse_capture_wanted := false
var mouse_capture_seen := false
var test_mouse_captured := false  # scripted-test stand-in for pointer lock
var jumping := false
var jump_queued := false
const JUMP_VEL := 7.6  # ~1.3 m apex at GRAVITY 22 (proposal)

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
# --- THE NINTH PAGE game state (lead build, 2026-12-16) ---
var hp := 100.0
var ink := 70.0
var pages_got := 0
var phase := 0  # 0 recover verse pages, 1 return to shrine, 2 warden, 3 victory
# --- complete game (v2.0.0): 9 pages, 3 verses, title/save/ending ---
var verse := 1
var verse_pages := 0
var ink_max := 100.0
var twin_bolt := false
var game_started := false
var game_over := false
var paused_game := false
var muted := false
var deaths := 0
var perfect_wards := 0
var play_time := 0.0
var world_env: Environment
var sun_light: DirectionalLight3D
var sky_mat_ref: ProceduralSkyMaterial
var hud_lore: Label
var lore_t := 0.0
var title_overlay: Control
var title_continue_verse := 0  # >1 when a save offers Continue
var end_overlay: Control
var pause_overlay: Control
var music_player: AudioStreamPlayer
const VERSE_PAGES := {
	1: [Vector3(-12.5, 0, -8.0), Vector3(13.5, 1.22, -3.5), Vector3(-8.0, 0, 12.0)],
	2: [Vector3(12.0, 0, 12.0), Vector3(-14.0, 0, 2.0), Vector3(6.0, 0, -14.0)],
	3: [Vector3(-13.0, 0, -13.0), Vector3(14.0, 0, 6.0)]}
const PAGE_LORE := [
	"Page I — You are the Reader, last keeper of this garden.",
	"Page II — Nine verses hold the shrine between worlds.",
	"Page III — The Warden tore them out to unwrite it. Ink vessel deepens.",
	"Page IV — Night falls on the garden. The guards remember you.",
	"Page V — Acolytes of ink now hunt beside the bones.",
	"Page VI — The tome answers twice. Twin Bolt learned.",
	"Page VII — Storm-dawn. Two pages remain in the garden…",
	"Page VIII — …and the ninth is in the Warden's own hand.",
	"Page IX — The ending, restored. The garden breathes again."]
var pages: Array = []
var boss: Dictionary = {}
var charging := false
var charge_t := 0.0
var queued_seg := 0
var banner_t := 0.0
var hurt_flash_t := 0.0
var slowmo_until := 0
# --- v2.1.0 game feel: hitstop, camera shake, floating popups ---
# Hitstop is a brief real-time dip of Engine.time_scale on the payoff
# beats (bloom, kill, hurt). One arbiter in _process owns time_scale:
# perfect-ward slow-mo outranks hitstop, hitstop outranks 1.0, and
# expiry always restores 1.0 -- it can never stick or fight the ward.
var hitstop_until := 0
var hitstop_scale := 1.0
var shake_amp := 0.0
var popups: Array = []  # {node: Label3D, t, life}
var hud_hint: Label
var hud_objective: Label
var hud_banner: Label
var hud_hp: ProgressBar
var hud_ink: ProgressBar
var hud_flash: ColorRect
const PAGE_SPOTS := [Vector3(-12.5, 0, -8.0), Vector3(13.5, 1.22, -3.5), Vector3(-8.0, 0, 12.0)]
const SHRINE_POS := Vector3(0, 0, -13.2)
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
const ENEMY_SPAWNS := [Vector3(-10.5, 0.05, -6.0), Vector3(10.5, 0.05, -6.5), Vector3(-5.5, 0.05, 10.0)]
const ENEMY_SPEED := 1.55           # proposal: slower than hero walk
const ENEMY_STOP_DIST := 1.95       # arm's length, proposal
const ENEMY_SEPARATION := 1.15
var enemies: Array = []             # {body, anim, jitter, arrived}
var enemies_active := true          # test parks them until its segment

var joy_base: Panel
var joy_knob: Panel
var atk_btn: Button
var block_btn: Button
var dash_btn: Button
var jump_btn: Button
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
	_build_ninth_set()
	_build_camera()
	_build_hud()
	_build_music()
	if test_mode or "--ninthshot" in OS.get_cmdline_user_args() \
			or "--magicshot" in OS.get_cmdline_user_args() \
			or "--shot" in OS.get_cmdline_user_args():
		_start_game(1)
	else:
		_build_title()
		if "--titleshot" in OS.get_cmdline_user_args():
			_title_shot()
		elif "--titletest" in OS.get_cmdline_user_args():
			_title_test()
	if test_mode:
		_run_test()
	elif "--ninthshot" in OS.get_cmdline_user_args():
		_ninth_shot()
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
	sky_mat_ref = sky_mat
	sky_mat.sky_top_color = Color(0.05, 0.10, 0.24)
	sky_mat.sky_horizon_color = Color(0.36, 0.30, 0.42)
	sky_mat.ground_bottom_color = Color(0.08, 0.10, 0.10)
	sky_mat.ground_horizon_color = Color(0.30, 0.32, 0.30)
	sky.sky_material = sky_mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.42
	env.tonemap_exposure = 0.82
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.18
	env.adjustment_contrast = 1.06
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.24, 0.26, 0.36)
	env.fog_density = 0.006
	we.environment = env
	world_env = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun_light = sun
	sun.rotation_degrees = Vector3(-34.0, -52.0, 0.0)
	sun.light_energy = 0.72
	sun.light_color = Color(1.0, 0.72, 0.52)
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
	vec3 base = mix(vec3(0.30, 0.32, 0.30), vec3(0.24, 0.27, 0.25), checker);
	float r = length(wp.xz);
	float ring = smoothstep(0.14, 0.05, abs(r - 7.0)) + smoothstep(0.10, 0.04, abs(r - 2.2));
	vec3 col = mix(base, vec3(0.38, 0.36, 0.32), line * 0.7);
	col = mix(col, vec3(0.10, 0.85, 0.32), clamp(ring, 0.0, 1.0) * 0.55);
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
			_cyl(stage, p + Vector3(0, 0.55, 0), 0.16, 1.1, wood_dark)
			_box(stage, p + Vector3(0, 1.22, 0), Vector3(0.52, 0.34, 0.10), teal, false, -a)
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
		label.visible = false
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

	# east platform + ramp (walk up, look over the plaza).
	# Ramp top surface runs flush from ground (x=5.75,y=0) to the
	# platform top (x=10.75,y=1.22): 13.7 deg, no lip. Visual and
	# collision share ONE transform -- the old build's _box() left an
	# invisible UNROTATED slab at y=0.42 across the ramp, which is
	# why the page up there was unreachable (2026-12-16 feedback).
	_box(stage, Vector3(13.5, 0.55, -3.5), Vector3(5.5, 1.1, 6), stone)
	_box(stage, Vector3(13.5, 1.16, -3.5), Vector3(5.5, 0.12, 6.0), cream)  # solid: feet rest ON the slab, not in it
	var ramp_ang := atan2(1.22, 5.0)
	var ramp_len := sqrt(5.0 * 5.0 + 1.22 * 1.22)
	var ramp_center := Vector3(8.25, 0.61, -3.5) \
		+ Vector3(sin(ramp_ang), -cos(ramp_ang), 0) * 0.09
	var ramp := _box(stage, ramp_center, Vector3(ramp_len, 0.18, 2.4),
		wood, false)
	ramp.rotation.z = ramp_ang
	var ramp_body := StaticBody3D.new()
	ramp_body.position = ramp_center
	ramp_body.rotation.z = ramp_ang
	var rshape := CollisionShape3D.new()
	var rbox := BoxShape3D.new()
	rbox.size = Vector3(ramp_len, 0.18, 2.4)
	rshape.shape = rbox
	ramp_body.add_child(rshape)
	stage.add_child(ramp_body)
	# ramp side rails so the way up reads at a glance
	for rz in [-4.62, -2.38]:
		var rail := _box(stage, ramp_center + Vector3(0, 0.32, rz + 3.5),
			Vector3(ramp_len, 0.09, 0.09), wood_dark, false)
		rail.rotation.z = ramp_ang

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
	sfx_streams["kill"] = _synth_magic(392.0, 0.55, 555, true)
	sfx_streams["page"] = _synth_magic(1174.0, 0.65, 777)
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
	var candidates: Array = []
	for e in enemies:
		if not e.get("alive", true):
			continue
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

func _cast_spell(seg: int, side: float = 0.0) -> void:
	var def: Dictionary = SPELLS[seg - 1]
	var color: Color = def["color"]
	var origin := _tome_hand_pos() + _facing_dir() * 0.30 + Vector3(0, 0.08, 0) \
		+ Vector3(_facing_dir().z, 0, -_facing_dir().x) * side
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
		for e in enemies:
			if e.get("alive", true) and node.global_position.distance_to(
					e["body"].global_position + Vector3(0, 1.1, 0)) < 0.90:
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
		pass
	elif kind == "enemy" and not enemy.is_empty():
		enemy_hits += 1
		ink = minf(ink_max, ink + 4.0)
		_damage_enemy(enemy, 1, dir, float(sp["knock"]), true)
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
	wm.albedo_color = Color(0.30, 1.0, 0.50, 0.90)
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
	dm.albedo_color = Color(0.20, 0.95, 0.42, 0.22)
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
		"block": ["block", false],
		"dash": ["dash", false],
		"cast": ["cast", false],
		"jump": ["jump", false],
		"strafe_left": ["strafe_left", true],
		"strafe_right": ["strafe_right", true],
		"backpedal": ["backpedal", true],
		"turn180": ["turn180", false],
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
			["run", "walk"], ["idle", "run"], ["run", "idle"],
			["idle", "block"], ["block", "idle"], ["idle", "dash"],
			["dash", "idle"], ["run", "dash"], ["walk", "dash"],
			["idle", "cast"], ["cast", "idle"], ["walk", "cast"],
			["run", "cast"], ["idle", "jump"], ["walk", "jump"],
			["run", "jump"], ["jump", "idle"], ["jump", "walk"],
			["jump", "run"]]:
		anim.set_blend_time(pair[0], pair[1], 0.28)
	# locomotion blends tighter than combat: sprint must READ fast
	anim.set_blend_time("idle", "walk", 0.16)
	anim.set_blend_time("walk", "idle", 0.18)
	anim.set_blend_time("walk", "run", 0.18)
	anim.set_blend_time("run", "walk", 0.20)
	anim.set_blend_time("idle", "run", 0.18)
	anim.set_blend_time("run", "idle", 0.18)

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
# THE NINTH PAGE cast: skeleton page-guards + the devil Warden.
# Uploaded models, de-glossed, Hero walk/idle/run retargeted onto
# their Mixamo rigs (Director-style: real clips, chosen by state).
# Combat grammar: approach -> telegraphed windup (lean back, red
# ring, "!") -> strike -> recover. The windup is the player's
# read: dash out, or WARD inside it for a perfect parry.
func _build_enemies() -> void:
	_spawn_verse_guards(verse)

func _spawn_verse_guards(v: int) -> void:
	# Guards wake near the pages they keep. Verse II adds an ink
	# acolyte (devil rig, smaller, charges); Verse III hardens all.
	var spots: Array = VERSE_PAGES[v]
	var guard_hp := 3 + v  # 4 / 5 / 6
	var guard_speed := 0.95 + 0.18 * v
	for i in spots.size():
		var sp: Vector3 = spots[i]
		var gp := sp + Vector3(2.2 if sp.x < 0 else -2.2, 0.05, 1.6)
		gp.x = clampf(gp.x, -16.0, 16.0)
		gp.z = clampf(gp.z, -16.0, 16.0)
		gp.y = 0.05
		_spawn_enemy(gp, "skeleton", "PAGE GUARD",
			{"hp": guard_hp, "speed": guard_speed})
	if v >= 2:
		_spawn_enemy(Vector3(0, 0.05, -6.0) if v == 2 else Vector3(-6, 0.05, 6),
			"devil", "INK ACOLYTE",
			{"hp": 8 + v, "speed": 1.05, "scale": 0.72})
	print("ENEMIES verse=", v, " spawned=", enemies.size())

func _spawn_enemy(pos: Vector3, kind: String, label_text: String, opts: Dictionary = {}) -> Dictionary:
	var body := CharacterBody3D.new()
	body.name = "Enemy_" + kind
	body.position = pos
	body.floor_snap_length = 0.35
	body.collision_layer = 2
	body.collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34 if kind == "skeleton" else 0.46
	capsule.height = 1.70 if kind == "skeleton" else 2.15
	shape.shape = capsule
	shape.position.y = capsule.height * 0.5
	body.add_child(shape)
	add_child(body)
	var pivot := Node3D.new()
	body.add_child(pivot)
	var model: Node3D = _load_glb(ENEMY_PATH if kind == "skeleton" else DEVIL_PATH)
	var mscale := (2.05 if kind == "skeleton" else 2.75) * float(opts.get("scale", 1.0))
	model.scale = Vector3.ONE * mscale
	pivot.add_child(model)
	var enemy_mats: Array = []
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := mi as MeshInstance3D
		if mesh_inst.mesh == null:
			continue
		for surf in mesh_inst.mesh.get_surface_count():
			var base: Material = mesh_inst.get_surface_override_material(surf)
			if base == null:
				base = mesh_inst.mesh.surface_get_material(surf)
			var m: StandardMaterial3D = base.duplicate() if base is StandardMaterial3D else StandardMaterial3D.new()
			m.metallic = 0.0
			m.roughness = 0.92
			m.emission_enabled = true
			m.emission = Color(0.25, 1.0, 0.45)
			m.emission_energy_multiplier = 0.0
			mesh_inst.set_surface_override_material(surf, m)
			enemy_mats.append(m)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.46
	torus.outer_radius = 0.56
	torus.rings = 28
	torus.ring_segments = 6
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(0.85, 0.20, 0.14)
	torus.material = ring_mat
	ring.mesh = torus
	ring.position.y = 0.05
	body.add_child(ring)
	var mark_ring := MeshInstance3D.new()
	var mt := TorusMesh.new()
	mt.inner_radius = 0.60
	mt.outer_radius = 0.68
	mt.rings = 28
	mt.ring_segments = 6
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.albedo_color = Color(0.20, 1.0, 0.40)
	mt.material = mm
	mark_ring.mesh = mt
	mark_ring.position.y = 0.09
	mark_ring.visible = false
	body.add_child(mark_ring)
	var nova_ring: MeshInstance3D = null
	if kind == "devil":
		# ground telegraph for Ink Nova: the ring IS the danger radius
		nova_ring = MeshInstance3D.new()
		var nt := TorusMesh.new()
		nt.inner_radius = 4.05
		nt.outer_radius = 4.20
		nt.rings = 48
		nt.ring_segments = 6
		var nm := StandardMaterial3D.new()
		nm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		nm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		nm.albedo_color = Color(0.85, 0.20, 0.14, 0.0)
		nt.material = nm
		nova_ring.mesh = nt
		nova_ring.position.y = 0.06
		nova_ring.visible = false
		body.add_child(nova_ring)
	var label := Label3D.new()
	label.text = label_text
	label.font_size = 56
	label.pixel_size = 0.0032
	label.modulate = Color(1.0, 0.78, 0.62)
	label.outline_size = 10
	label.outline_modulate = Color(0.08, 0.04, 0.03)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 2.35 if kind == "skeleton" else 2.95
	body.add_child(label)
	var bang := Label3D.new()
	bang.text = "!"
	bang.font_size = 160
	bang.pixel_size = 0.004
	bang.modulate = Color(1.0, 0.25, 0.18)
	bang.outline_size = 16
	bang.outline_modulate = Color(0.1, 0.02, 0.02)
	bang.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bang.position.y = 2.80 if kind == "skeleton" else 3.40
	bang.visible = false
	body.add_child(bang)
	var eanim := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if eanim != null:
		for clip_name in ["walk", "idle", "run"]:
			if eanim.has_animation(clip_name):
				var a: Animation = eanim.get_animation(clip_name)
				a.loop_mode = Animation.LOOP_LINEAR
				for t in a.get_track_count():
					if a.track_get_type(t) == Animation.TYPE_POSITION_3D \
							and String(a.track_get_path(t)).contains("Hips"):
						var first: Vector3 = a.track_get_key_value(t, 0)
						for k in a.track_get_key_count(t):
							var v: Vector3 = a.track_get_key_value(t, k)
							a.track_set_key_value(t, k, Vector3(first.x, v.y, first.z))
		eanim.set_blend_time("walk", "idle", 0.25)
		eanim.set_blend_time("idle", "walk", 0.25)
		if eanim.has_animation("attack"):
			for other in ["idle", "walk", "run"]:
				if eanim.has_animation(other):
					eanim.set_blend_time(other, "attack", 0.10)
					eanim.set_blend_time("attack", other, 0.18)
		eanim.play("idle")
	var e := {"body": body, "pivot": pivot, "anim": eanim, "kind": kind,
		"hp": int(opts.get("hp", 4 if kind == "skeleton" else 16)),
		"max_hp": int(opts.get("hp", 4 if kind == "skeleton" else 16)),
		"boss": bool(opts.get("boss", false)),
		"speed_mult": float(opts.get("speed", 1.0)),
		"alive": true, "state": "approach", "t": 0.0,
		"jitter": randf_range(0.92, 1.10), "arrived": false,
		"hit_t": 0.0, "flash_t": 0.0, "mark_t": 0.0, "root_t": 0.0,
		"death_t": 0.0, "mats": enemy_mats, "ring_mat": ring_mat,
		"mark_ring": mark_ring, "nova_ring": nova_ring, "label": label, "bang": bang,
		"label_text": label_text, "home": pos, "charge_cd": 3.0,
		"phase": randf() * TAU, "nova_cd": 5.0, "charges_left": 1,
		"phase2": false, "trail_t": 0.0}
	enemies.append(e)
	_refresh_enemy_label(e)
	return e

func _refresh_enemy_label(e: Dictionary) -> void:
	var pips := ""
	for i in int(e["max_hp"]):
		pips += "#" if i < int(e["hp"]) else "-"
	e["label"].text = e["label_text"] + "\n" + pips

func _damage_enemy(e: Dictionary, dmg: int, dir: Vector3, knock: float,
		mark: bool) -> void:
	if not e.get("alive", false):
		return
	var was_marked := float(e.get("mark_t", 0.0)) > 0.0
	e["hp"] = int(e["hp"]) - dmg
	e["flash_t"] = 0.22
	if mark:
		e["mark_t"] = 6.0
		e["mark_ring"].visible = true
	var body: CharacterBody3D = e["body"]
	body.velocity.x += dir.x * knock * 1.6
	body.velocity.z += dir.z * knock * 1.6
	if int(e["hp"]) <= 0:
		e["alive"] = false
		e["state"] = "dead"
		e["death_t"] = 0.0
		e["bang"].visible = false
		e["mark_ring"].visible = false
		e["label"].visible = false
		body.collision_layer = 0
		body.collision_mask = 0
		_play_sfx("kill", -5.0, 0.8 if e.get("boss", false) else 1.0)
		_hitstop(0.08, 170) if e.get("boss", false) else _hitstop(0.14, 95)
		_shake(0.12 if e.get("boss", false) else 0.055)
		_pop_text(body.global_position + Vector3(0, 2.3, 0),
			"-%d" % dmg, Color(0.55, 1.0, 0.62), 1.25)
		if e.get("boss", false):
			_on_warden_falls()
		elif e["kind"] == "devil":
			_pop_text(body.global_position + Vector3(0, 2.85, 0),
				"+25 INK", Color(0.65, 1.0, 0.72), 1.0)
			_banner("ACOLYTE UNWRITTEN  ·  +25 INK")
			ink = minf(ink_max, ink + 25.0)
			hp = minf(100.0, hp + 15.0)
		else:
			_pop_text(body.global_position + Vector3(0, 2.85, 0),
				"+15 VIGOUR", Color(0.65, 1.0, 0.72), 1.0)
			_banner("GUARD DOWN  ·  +15 VIGOUR")
			hp = minf(100.0, hp + 15.0)
	else:
		e["hit_t"] = 0.38
		_pop_text(body.global_position + Vector3(0, 2.3, 0),
			"-%d" % dmg,
			Color(0.55, 1.0, 0.62) if dmg >= 3 else Color(0.92, 0.97, 0.88),
			1.15 if dmg >= 3 else 0.9)
		if mark and not was_marked:
			_pop_text(body.global_position + Vector3(0, 2.85, 0),
				"MARKED", Color(0.45, 1.0, 0.58), 0.95)
		if e.get("boss", false) and not e.get("phase2", false) \
				and int(e["hp"]) * 2 <= int(e["max_hp"]):
			_warden_phase2(e)
		if e["state"] == "windup" and dmg >= 3:
			e["state"] = "recover"
			e["t"] = 0.0
			e["bang"].visible = false
	_refresh_enemy_label(e)

func _enemy_strike(e: Dictionary) -> void:
	var body: CharacterBody3D = e["body"]
	var to_hero := player.global_position - body.global_position
	to_hero.y = 0.0
	var dist := to_hero.length()
	var facing := Vector3(sin(body.rotation.y), 0, cos(body.rotation.y))
	if dist > 2.75 or facing.dot(to_hero.normalized()) < 0.35:
		return  # whiffed: the read paid off
	var dmg := 12.0 if e["kind"] == "skeleton" else 20.0
	if state == "dash":
		_banner("SLIPPED IT")
		return
	if state == "parry" and parry_t < 0.40:
		# perfect ward: the tome drinks the blow
		ink = minf(ink_max, ink + 30.0)
		e["state"] = "stagger"
		e["t"] = 0.0
		e["bang"].visible = false
		slowmo_until = Time.get_ticks_msec() + 260
		Engine.time_scale = 0.32
		perfect_wards += 1
		_banner("PERFECT WARD  ·  +30 INK")
		_play_sfx("parry", -6.0, 1.3)
		_shake(0.035)
		_pop_text(player.global_position + Vector3(0, 2.3, 0),
			"+30 INK", Color(0.65, 1.0, 0.72), 1.05)
		return
	if state == "parry":
		dmg *= 0.25
	_hurt_player(dmg, body.global_position)

func _warden_phase2(e: Dictionary) -> void:
	# Half health: he tears the page. Two wraiths answer, he takes a
	# breath (player's window), then charges come in pairs and the
	# Ink Nova joins the rotation. Surprise, but every new verb is
	# still telegraphed before it can hurt.
	e["phase2"] = true
	e["state"] = "recover"
	e["t"] = -0.8  # longer breath: read the new board
	e["bang"].visible = false
	if e.get("nova_ring") != null:
		e["nova_ring"].visible = false
	_banner("THE WARDEN TEARS THE PAGE")
	_play_sfx("cast2", -8.0, 0.5)
	var bp: Vector3 = e["body"].global_position
	for side in [-1.0, 1.0]:
		var w := _spawn_enemy(bp + Vector3(side * 3.2, 0.05, 1.5),
			"skeleton", "PAGE WRAITH")
		w["home"] = w["body"].global_position

func _warden_nova(e: Dictionary) -> void:
	# Expanding ink ring to the telegraphed radius. Dash slips it,
	# a timed WARD drinks it and staggers him, standing in it hurts.
	var body: CharacterBody3D = e["body"]
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 6
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = Color(0.85, 0.25, 0.18, 0.9)
	torus.material = rm
	ring.mesh = torus
	add_child(ring)
	ring.global_position = body.global_position + Vector3(0, 0.35, 0)
	spell_effects.append({"node": ring, "ring": ring, "mat": rm,
		"t": 0.0, "life": 0.55, "max_scale": 4.2})
	_play_sfx("magic_hit", -6.0, 0.6)
	var to_hero := player.global_position - body.global_position
	to_hero.y = 0.0
	if to_hero.length() > 4.2:
		_banner("OUT OF THE INK")
		return
	if state == "dash":
		_banner("SLIPPED IT")
		return
	if state == "parry" and parry_t < 0.40:
		ink = minf(ink_max, ink + 30.0)
		e["state"] = "stagger"
		e["t"] = 0.0
		slowmo_until = Time.get_ticks_msec() + 260
		Engine.time_scale = 0.32
		perfect_wards += 1
		_banner("PERFECT WARD  ·  +30 INK")
		_play_sfx("parry", -6.0, 1.3)
		_shake(0.035)
		_pop_text(player.global_position + Vector3(0, 2.3, 0),
			"+30 INK", Color(0.65, 1.0, 0.72), 1.05)
		return
	_hurt_player(8.0 if state == "parry" else 16.0, body.global_position)

func _hurt_player(dmg: float, from_pos: Vector3) -> void:
	hp -= dmg
	hurt_flash_t = 0.35
	_hitstop(0.30, 55)
	_shake(0.085)
	_pop_text(player.global_position + Vector3(0, 2.3, 0),
		"-%d" % int(dmg), Color(1.0, 0.45, 0.38), 1.05)
	var away := player.global_position - from_pos
	away.y = 0.0
	player.velocity += away.normalized() * 3.2
	_play_sfx("hit1", -7.0, 0.7)
	if hp <= 0.0:
		deaths += 1
		hp = 100.0
		ink = maxf(ink, 50.0)
		player.global_position = Vector3(0, 0.05, 6.0)
		player.velocity = Vector3.ZERO
		_banner("THE TOME PULLS YOU BACK…")
		for e in enemies:
			if e["alive"]:
				e["body"].global_position = e["home"]
				e["state"] = "approach"

func _update_enemies(delta: float) -> void:
	if not enemies_active or player == null:
		return
	for e in enemies:
		var body: CharacterBody3D = e["body"]
		var pivot: Node3D = e["pivot"]
		if float(e.get("flash_t", 0.0)) > 0.0:
			e["flash_t"] = float(e["flash_t"]) - delta
			var fe := clampf(float(e["flash_t"]) / 0.22, 0.0, 1.0) * 1.5
			for m in e.get("mats", []):
				m.emission_energy_multiplier = fe
		if not e["alive"]:
			# death: topple, settle, sink — corpses stay a beat
			e["death_t"] = float(e["death_t"]) + delta
			var dt: float = e["death_t"]
			pivot.rotation.x = -minf(dt / 0.55, 1.0) * PI * 0.48
			pivot.position.y = move_toward(pivot.position.y, 0.0, delta * 0.8)
			if dt > 2.2:
				body.position.y -= delta * 0.35
			if dt > 4.0:
				body.visible = false
			continue
		if float(e["mark_t"]) > 0.0:
			e["mark_t"] = float(e["mark_t"]) - delta
			e["mark_ring"].rotation.y += delta * 2.4
			if float(e["mark_t"]) <= 0.0:
				e["mark_ring"].visible = false
		e["charge_cd"] = maxf(0.0, float(e["charge_cd"]) - delta)
		e["nova_cd"] = maxf(0.0, float(e.get("nova_cd", 5.0)) - delta)
		var to_hero := player.global_position - body.global_position
		to_hero.y = 0.0
		var dist := to_hero.length()
		var dir := to_hero / dist if dist > 0.01 else Vector3.ZERO
		e["t"] = float(e["t"]) + delta
		var vel := body.velocity
		var want_anim := "idle"
		var want_speed := 1.0
		var want_pitch := 0.0
		var want_lift := 0.0
		var speed := ENEMY_SPEED * float(e["jitter"]) * float(e.get("speed_mult", 1.0))
		if e.get("boss", false) and int(e["hp"]) <= 8:
			speed *= 1.35  # enrage: the warden stops being patient
		match e["state"]:
			"approach":
				want_pitch = 0.06
				if dist > ENEMY_STOP_DIST:
					var wish := dir
					for other in enemies:
						if other == e or not other["alive"]:
							continue
						var away: Vector3 = body.global_position - other["body"].global_position
						away.y = 0.0
						var d := away.length()
						if d > 0.01 and d < ENEMY_SEPARATION:
							wish += (away / d) * (1.0 - d / ENEMY_SEPARATION) * 0.9
					vel.x = move_toward(vel.x, wish.normalized().x * speed, 6.0 * delta)
					vel.z = move_toward(vel.z, wish.normalized().z * speed, 6.0 * delta)
					want_anim = "walk"
					if e["kind"] == "devil" and dist > 5.0 and dist < 10.0 \
							and float(e["charge_cd"]) <= 0.0:
						e["state"] = "charge_windup"
						e["anim_dirty"] = true
						e["t"] = 0.0
						e["charges_left"] = 2 if e.get("phase2", false) else 1
						e["bang"].visible = true
						_play_sfx("cast2", -14.0, 0.45)
					elif e.get("boss", false) and e.get("phase2", false) \
							and dist > 2.6 and dist < 6.5 \
							and float(e.get("nova_cd", 0.0)) <= 0.0:
						e["state"] = "nova_windup"
						e["anim_dirty"] = true
						e["t"] = 0.0
						e["bang"].visible = true
						if e.get("nova_ring") != null:
							e["nova_ring"].visible = true
						_play_sfx("cast3", -14.0, 0.5)
				else:
					vel.x = move_toward(vel.x, 0.0, 10.0 * delta)
					vel.z = move_toward(vel.z, 0.0, 10.0 * delta)
					e["state"] = "windup"
					e["anim_dirty"] = true
					e["t"] = 0.0
					e["bang"].visible = true
					_play_sfx("cast2", -16.0, 0.55)
			"windup":
				# anticipation: weapon/claw raises (attack clip), ring
				# flares — the read. Pivot lean is small now; the arm
				# does the talking.
				var wt := 0.62 if e["kind"] == "skeleton" else 0.50
				want_anim = "attack"
				want_speed = 0.45 / wt
				want_pitch = -0.16
				want_lift = 0.05
				e["ring_mat"].albedo_color = Color(1.0, 0.25, 0.15) \
					.lerp(Color(1.0, 0.75, 0.2), clampf(float(e["t"]) / wt, 0.0, 1.0))
				vel.x = move_toward(vel.x, 0.0, 12.0 * delta)
				vel.z = move_toward(vel.z, 0.0, 12.0 * delta)
				if float(e["t"]) >= wt:
					e["state"] = "strike"
					e["t"] = 0.0
					e["bang"].visible = false
					want_pitch = 0.30
					want_lift = 0.13
					vel.x = dir.x * 3.4
					vel.z = dir.z * 3.4
					_enemy_strike(e)
					_play_sfx("swing", -13.0, 0.8)
			"strike":
				want_anim = "attack"
				want_speed = 2.0
				want_pitch = 0.28
				want_lift = 0.12
				vel.x = move_toward(vel.x, 0.0, 9.0 * delta)
				vel.z = move_toward(vel.z, 0.0, 9.0 * delta)
				if float(e["t"]) > 0.34:
					e["state"] = "recover"
					e["t"] = 0.0
					e["ring_mat"].albedo_color = Color(0.85, 0.20, 0.14)
			"recover", "stagger":
				var ea: AnimationPlayer = e["anim"]
				want_anim = "attack" if e["state"] == "recover" and ea != null \
					and ea.current_animation == "attack" and ea.is_playing() else "idle"
				want_speed = 0.9
				vel.x = move_toward(vel.x, 0.0, 10.0 * delta)
				vel.z = move_toward(vel.z, 0.0, 10.0 * delta)
				var rt := 0.85 if e["state"] == "recover" else 1.35
				if float(e["t"]) > rt:
					e["state"] = "approach"
					e["t"] = 0.0
			"charge_windup":
				want_anim = "attack"
				want_speed = 0.45 / 0.70
				want_pitch = -0.24
				want_lift = 0.12
				vel.x = move_toward(vel.x, 0.0, 12.0 * delta)
				vel.z = move_toward(vel.z, 0.0, 12.0 * delta)
				if float(e["t"]) > 0.70:
					e["state"] = "charging"
					e["t"] = 0.0
					e["bang"].visible = false
					e["charge_dir"] = dir
			"nova_windup":
				# ink gathers: ring fades in at full radius, he rears up
				want_anim = "attack"
				want_speed = 0.45 / 0.85
				want_pitch = -0.30
				want_lift = 0.14
				vel.x = move_toward(vel.x, 0.0, 12.0 * delta)
				vel.z = move_toward(vel.z, 0.0, 12.0 * delta)
				if e.get("nova_ring") != null:
					var nm: StandardMaterial3D = e["nova_ring"].mesh.material
					nm.albedo_color.a = clampf(float(e["t"]) / 0.85, 0.0, 1.0) * 0.85
				if float(e["t"]) > 0.85:
					e["bang"].visible = false
					if e.get("nova_ring") != null:
						e["nova_ring"].visible = false
					e["nova_cd"] = 7.0
					e["state"] = "recover"
					e["t"] = 0.0
					_warden_nova(e)
			"charging":
				var cd: Vector3 = e.get("charge_dir", dir)
				vel.x = cd.x * 6.4
				vel.z = cd.z * 6.4
				want_anim = "run"
				# crawling charge, but lifted clear: pitching the
				# pivot around the feet used to drive his head/claws
				# through the ground (Johnathan 2026-12-16)
				want_pitch = 0.16
				want_lift = 0.26
				e["trail_t"] = float(e.get("trail_t", 0.0)) - delta
				if float(e["trail_t"]) <= 0.0:
					e["trail_t"] = 0.09
					var tr := MeshInstance3D.new()
					var tt := TorusMesh.new()
					tt.inner_radius = 0.42
					tt.outer_radius = 0.52
					tt.rings = 24
					tt.ring_segments = 6
					var tm := StandardMaterial3D.new()
					tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					tm.albedo_color = Color(0.85, 0.25, 0.18, 0.55)
					tt.material = tm
					tr.mesh = tt
					add_child(tr)
					tr.global_position = body.global_position + Vector3(0, 0.10, 0)
					spell_effects.append({"node": tr, "ring": tr, "mat": tm,
						"t": 0.0, "life": 0.40, "max_scale": 1.6})
				var charge_done := false
				if dist < 2.1:
					_enemy_strike(e)
					charge_done = true
				elif float(e["t"]) > 1.15:
					charge_done = true
				if charge_done:
					e["charges_left"] = int(e.get("charges_left", 1)) - 1
					if int(e["charges_left"]) > 0 and e["alive"]:
						# phase 2: the second charge comes on a shorter
						# tell, aimed fresh -- dash sideways, not back
						e["state"] = "charge_windup"
						e["anim_dirty"] = true
						e["t"] = 0.30
						e["bang"].visible = true
						_play_sfx("cast2", -14.0, 0.5)
					else:
						e["state"] = "recover"
						e["t"] = 0.0
						e["charge_cd"] = 4.5
		if float(e["root_t"]) > 0.0:
			e["root_t"] = float(e["root_t"]) - delta
			vel.x = 0.0
			vel.z = 0.0
			want_anim = "idle"
		if float(e["hit_t"]) > 0.0:
			e["hit_t"] = float(e["hit_t"]) - delta
			vel.x = move_toward(vel.x, 0.0, 7.0 * delta)
			vel.z = move_toward(vel.z, 0.0, 7.0 * delta)
		pivot.rotation.x = lerpf(pivot.rotation.x, want_pitch,
			1.0 - exp(-7.0 * delta))
		pivot.position.y = lerpf(pivot.position.y, want_lift,
			1.0 - exp(-7.0 * delta))
		vel.y = -0.5 if body.is_on_floor() else vel.y - GRAVITY * delta
		body.velocity = vel
		body.move_and_slide()
		e["arrived"] = dist <= ENEMY_STOP_DIST + 0.3
		if dist > 0.01 and e["state"] in ["approach", "windup", "charge_windup", "nova_windup"]:
			var target_yaw := atan2(dir.x, dir.z)
			body.rotation.y = lerp_angle(body.rotation.y, target_yaw,
				1.0 - exp(-6.0 * delta))
		var eanim: AnimationPlayer = e["anim"]
		if eanim != null and eanim.has_animation(want_anim):
			var restart: bool = want_anim == "attack" and e.get("anim_dirty", false)
			if eanim.current_animation != want_anim or restart \
					or (want_anim == "attack" and not eanim.is_playing()
						and e["state"] in ["windup", "charge_windup", "nova_windup"]):
				eanim.play(want_anim)
				if restart:
					eanim.seek(0.0, true)
				e["anim_dirty"] = false
			eanim.speed_scale = (0.95 * float(e["jitter"])
				if want_anim == "walk" else want_speed)

# ---------------------------------------------------------------- camera
func _build_camera() -> void:
	cam_rig = Node3D.new()
	cam_rig.name = "CamRig"
	add_child(cam_rig)
	cam_arm = SpringArm3D.new()
	cam_arm.spring_length = cam_dist
	cam_arm.margin = 0.25
	cam_arm.position.x = 0.34  # over-shoulder: hero left of centre, aim clear
	cam_rig.add_child(cam_arm)
	camera = Camera3D.new()
	camera.fov = 58.0
	camera.near = 0.08
	cam_arm.add_child(camera)
	camera.current = true
	_update_camera(1.0)

func _update_camera(delta: float) -> void:
	# lookahead: the rig leans where he is going, so turns open up
	# instead of the camera dragging behind his heels (stiffness).
	var hv := Vector3(player.velocity.x, 0, player.velocity.z)
	var lead := hv * 0.10
	if lead.length() > 0.45:
		lead = lead.normalized() * 0.45
	var target := player.global_position + Vector3(0, 1.55, 0) + lead
	var k := 1.0 - exp(-16.0 * delta) if delta < 1.0 else 1.0
	cam_rig.global_position = cam_rig.global_position.lerp(target, k)
	cam_rig.rotation = Vector3(cam_pitch, cam_yaw, 0)
	cam_arm.spring_length = lerpf(cam_arm.spring_length, cam_dist, k)
	if camera != null and delta < 1.0:
		var fov_t := 62.0 if state == "run" and hv.length() > 3.4 else 58.0
		camera.fov = lerpf(camera.fov, fov_t, 1.0 - exp(-4.0 * delta))
	if camera != null:
		if shake_amp > 0.001:
			shake_amp *= exp(-9.0 * delta) if delta < 1.0 else 0.0
			var st := Time.get_ticks_msec() * 0.001
			camera.h_offset = shake_amp * sin(st * 47.0)
			camera.v_offset = shake_amp * 0.7 * sin(st * 39.0 + 1.7)
		else:
			shake_amp = 0.0
			camera.h_offset = 0.0
			camera.v_offset = 0.0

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
	title.text = "THE NINTH PAGE"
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
	hud_dummy.text = "PAGES  - - - - - - - - -"
	hud_dummy.position = Vector2(18, 114)
	hud_dummy.add_theme_font_size_override("font_size", 18)
	hud_dummy.add_theme_color_override("font_color", Color(1.0, 0.82, 0.52))
	hud_dummy.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	hud_dummy.add_theme_constant_override("shadow_offset_x", 2)
	hud_dummy.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(hud_dummy)

	hud_objective = Label.new()
	hud_objective.text = "Recover the nine torn pages"
	hud_objective.set_anchors_preset(Control.PRESET_CENTER_TOP)
	hud_objective.position = Vector2(-300, 14)
	hud_objective.size = Vector2(600, 34)
	hud_objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_objective.add_theme_font_size_override("font_size", 23)
	hud_objective.add_theme_color_override("font_color", Color(0.75, 1.0, 0.82))
	hud_objective.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	hud_objective.add_theme_constant_override("shadow_offset_x", 2)
	hud_objective.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(hud_objective)
	hud_hint = Label.new()
	hud_hint.text = ""
	hud_hint.set_anchors_preset(Control.PRESET_CENTER_TOP)
	hud_hint.position = Vector2(-400, 50)
	hud_hint.size = Vector2(800, 30)
	hud_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_hint.add_theme_font_size_override("font_size", 19)
	hud_hint.add_theme_color_override("font_color", Color(1.0, 0.93, 0.78))
	hud_hint.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	hud_hint.add_theme_constant_override("shadow_offset_x", 2)
	hud_hint.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(hud_hint)
	hud_banner = Label.new()
	hud_banner.text = ""
	hud_banner.set_anchors_preset(Control.PRESET_CENTER)
	hud_banner.position = Vector2(-400, -150)
	hud_banner.size = Vector2(800, 60)
	hud_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_banner.add_theme_font_size_override("font_size", 38)
	hud_banner.add_theme_color_override("font_color", Color(0.55, 1.0, 0.68))
	hud_banner.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	hud_banner.add_theme_constant_override("shadow_offset_x", 3)
	hud_banner.add_theme_constant_override("shadow_offset_y", 3)
	layer.add_child(hud_banner)
	hud_lore = Label.new()
	hud_lore.text = ""
	hud_lore.set_anchors_preset(Control.PRESET_CENTER)
	hud_lore.position = Vector2(-450, -92)
	hud_lore.size = Vector2(900, 34)
	hud_lore.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_lore.add_theme_font_size_override("font_size", 21)
	hud_lore.add_theme_color_override("font_color", Color(1.0, 0.93, 0.78))
	hud_lore.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	hud_lore.add_theme_constant_override("shadow_offset_x", 2)
	hud_lore.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(hud_lore)
	hud_hp = ProgressBar.new()
	hud_hp.min_value = 0
	hud_hp.max_value = 100
	hud_hp.value = 100
	hud_hp.show_percentage = false
	hud_hp.position = Vector2(18, 80)
	hud_hp.size = Vector2(230, 14)
	hud_hp.add_theme_stylebox_override("background", _panel_style(Color(0.05, 0.08, 0.07, 0.75), 7))
	hud_hp.add_theme_stylebox_override("fill", _panel_style(Color(0.72, 0.20, 0.16, 0.95), 7))
	layer.add_child(hud_hp)
	hud_ink = ProgressBar.new()
	hud_ink.min_value = 0
	hud_ink.max_value = 100
	hud_ink.value = 70
	hud_ink.show_percentage = false
	hud_ink.position = Vector2(18, 98)
	hud_ink.size = Vector2(230, 10)
	hud_ink.add_theme_stylebox_override("background", _panel_style(Color(0.05, 0.08, 0.07, 0.75), 5))
	hud_ink.add_theme_stylebox_override("fill", _panel_style(Color(0.16, 0.95, 0.38, 0.95), 5))
	layer.add_child(hud_ink)
	hud_flash = ColorRect.new()
	hud_flash.color = Color(0.85, 0.12, 0.08, 0.0)
	hud_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hud_flash)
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
	hint_label = hint
	hint.text = "Mouse look · LMB tap Bolt / hold Bloom · RMB Ward · Q Dash · Shift Run · Space Jump · Esc/P Pause · M Mute"
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.position = Vector2(-430, -40)
	hint.size = Vector2(860, 30)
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
	atk_btn.visible = MAGIC_ENABLED and OS.has_feature("mobile")
	layer.add_child(atk_btn)

	block_btn = Button.new()
	block_btn.text = "WARD"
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
	block_btn.visible = COMBAT_ENABLED and OS.has_feature("mobile")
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
	dash_btn.visible = COMBAT_ENABLED and OS.has_feature("mobile")
	layer.add_child(dash_btn)

	jump_btn = Button.new()
	jump_btn.text = "JUMP"
	jump_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	jump_btn.position = Vector2(-252, -242)
	jump_btn.size = Vector2(80, 80)
	jump_btn.add_theme_font_size_override("font_size", 17)
	jump_btn.add_theme_stylebox_override("normal",
		_panel_style(Color(0.42, 0.34, 0.16, 0.78), 40))
	jump_btn.add_theme_stylebox_override("pressed",
		_panel_style(Color(0.72, 0.58, 0.25, 0.95), 40))
	jump_btn.add_theme_stylebox_override("hover",
		_panel_style(Color(0.42, 0.34, 0.16, 0.78), 40))
	jump_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	jump_btn.focus_mode = Control.FOCUS_NONE
	jump_btn.visible = COMBAT_ENABLED and OS.has_feature("mobile")
	layer.add_child(jump_btn)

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
	cam_btn.visible = OS.has_feature("mobile")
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
	if _btn_hit(jump_btn, pos):
		jump_queued = true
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

func _overlay_up() -> bool:
	# Title / pause / ending screens own the pointer and keys.
	return not game_started or paused_game or game_over

func _input(event: InputEvent) -> void:
	# Overlay screens first (Johnathan 2026-12-16: BEGIN THE READING
	# would not click). _input runs BEFORE the GUI, and the mouse-ATK
	# branch below marked every LMB handled, so the title button never
	# saw the press; no key was bound either. While an overlay is up,
	# combat input stands down entirely and clicks/touches fall
	# through to the overlay Buttons; Enter/Space/gamepad A begins.
	if _overlay_up():
		if event is InputEventKey:
			var k := event as InputEventKey
			if k.pressed and not k.echo and (k.keycode == KEY_ENTER \
					or k.keycode == KEY_KP_ENTER or k.keycode == KEY_SPACE):
				_overlay_confirm()
				get_viewport().set_input_as_handled()
		elif event is InputEventJoypadButton:
			var j := event as InputEventJoypadButton
			if j.pressed and j.button_index == JOY_BUTTON_A:
				_overlay_confirm()
				get_viewport().set_input_as_handled()
		return
	# Buttons first, by press origin + finger id. Everything else falls
	# through to _unhandled_input (stick / camera). Touch has no mouse
	# twin (emulate_mouse_from_touch=false in project.godot), so the
	# movement stick cannot arrive here disguised as a click.
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed and not touch_seen:
			touch_seen = true
			atk_btn.visible = MAGIC_ENABLED
			block_btn.visible = COMBAT_ENABLED
			dash_btn.visible = COMBAT_ENABLED
			jump_btn.visible = COMBAT_ENABLED
			cam_btn.visible = true
			if hint_label != null:
				hint_label.visible = false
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
				elif atk_touch_id == -2:
					# Mouse ATK (Johnathan 2026-12-16): LMB anywhere
					# casts, tap = Bolt, hold = Bloom, facing the
					# camera aim. Touch has no mouse twin
					# (emulate_mouse_from_touch=false), so the
					# movement stick still cannot attack.
					atk_touch_id = -1
					if game_started and not paused_game and not game_over:
						_set_mouse_capture(true)
					_face_camera()
					_attack_down()
					get_viewport().set_input_as_handled()
			elif _button_release(-1):
				get_viewport().set_input_as_handled()
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			# Ward on the mouse hand (Johnathan 2026-12-16: K meant
			# leaving WASD/mouse). RMB no longer drag-orbits; captured
			# mouse-look owns the camera, MMB drag remains fallback.
			ward_mouse_held = e.pressed
			if e.pressed and game_started and not paused_game and not game_over:
				_set_mouse_capture(true)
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
		# captured pointer: plain mouse movement turns the camera.
		# RMB/MMB drag still works as a fallback if capture is refused.
		if _mouse_look_active() \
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

func _mouse_look_active() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or test_mouse_captured

func _set_mouse_capture(on: bool) -> void:
	mouse_capture_wanted = on
	if on:
		mouse_capture_seen = false
	if test_mode or OS.has_feature("mobile"):
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE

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
		# radial rescale: full analog range past the deadzone, so
		# gentle pushes creep instead of jumping to walk speed
		var mag := clampf((push - 0.12) / 0.88, 0.0, 1.0)
		return {"vec": joy_vec.normalized() * mag, "run": run, "analog": true}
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
		var mag := clampf((pad.length() - 0.18) / 0.82, 0.0, 1.0)
		return {"vec": pad.normalized() * mag, "run": run, "analog": true}
	return {"vec": Vector2.ZERO, "run": false, "analog": false}

func _block_held() -> bool:
	if not COMBAT_ENABLED:
		return false
	if test_mode:
		return test_block
	return block_btn_held or ward_mouse_held \
		or Input.is_physical_key_pressed(KEY_F) \
		or Input.is_joy_button_pressed(0, JOY_BUTTON_B) \
		or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT) > 0.4

func _facing_dir() -> Vector3:
	return Vector3(sin(player.rotation.y), 0, cos(player.rotation.y))

func _face_camera() -> void:
	if camera == null:
		return
	var fwd := -camera.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() > 0.01:
		fwd = fwd.normalized()
		player.rotation.y = atan2(fwd.x, fwd.z) - MODEL_YAW_OFFSET

func _attack_down() -> void:
	if not game_started or paused_game or game_over:
		return
	if not MAGIC_ENABLED or atk_held:
		return
	atk_held = true
	# Charge grammar: press gathers ink in the tome (anticipation),
	# release decides -- tap = Verdant Bolt, hold = Bloom Burst.
	if attack_seg > 0 or state in ["parry", "dash"]:
		queued_seg = 1
		return
	charging = true
	charge_t = 0.0

func _attack_up() -> void:
	atk_held = false
	if not charging:
		return
	charging = false
	var seg := 2 if charge_t >= 0.45 else 1
	_request_attack(seg)

func _request_attack(seg: int = 1) -> void:
	var cost := 30.0 if seg == 2 else 8.0
	if ink < cost:
		_banner("NOT ENOUGH INK")
		_play_sfx("cast2", -12.0, 0.6)
		return
	ink -= cost
	if attack_seg > 0:
		queued_seg = seg
		return
	_start_cast(seg)

func _start_cast(seg: int = 1) -> void:
	attack_seg = seg
	attack_t = 0.0
	cast_done = [false, false, false]
	attack_dir = _facing_dir()
	state = "cast"
	# v19 study cast clip (overlap wave), sped to CAST_LEN
	anim.play("cast" if anim.has_animation("cast") else "idle", 0.10)
	anim.seek(0.0, true)
	anim_scale = 2.35

func _cast_bloom() -> void:
	# Bloom Burst: detonates Verdant Marks at range, roots the rest
	# up close. The payoff half of the magic system.
	spells_cast += 1
	_play_sfx("cast2", -6.0, 0.85)
	var origin := player.global_position
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 1.0
	torus.rings = 40
	torus.ring_segments = 6
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = Color(0.25, 1.0, 0.45, 0.85)
	torus.material = rm
	ring.mesh = torus
	add_child(ring)
	ring.global_position = origin + Vector3(0, 0.35, 0)
	spell_effects.append({"node": ring, "ring": ring, "mat": rm,
		"t": 0.0, "life": 0.55, "max_scale": 4.2})
	var hit_any := false
	for e in enemies.duplicate():
		if not e["alive"]:
			continue
		var to: Vector3 = e["body"].global_position - origin
		to.y = 0.0
		var d := to.length()
		var marked: bool = float(e["mark_t"]) > 0.0
		if marked and d < 9.0:
			e["mark_t"] = 0.0
			e["mark_ring"].visible = false
			e["root_t"] = 2.0
			_damage_enemy(e, 3, to.normalized(), 2.6, false)
			hit_any = true
		elif d < 3.6:
			e["root_t"] = 1.4
			_damage_enemy(e, 1, to.normalized(), 3.2, false)
			hit_any = true
	if hit_any:
		_banner("BLOOM BURST")
		_play_sfx("magic_hit", -6.0, 0.8)
		_hitstop(0.16, 65)
		_shake(0.05)

# ---------------------------------------------------------------- feel
func _hitstop(scale: float, ms: int) -> void:
	# Brief freeze-frame on payoff beats. Stronger/longer wins; the
	# _process arbiter applies it unless ward slow-mo owns the clock.
	var now := Time.get_ticks_msec()
	var until := now + ms
	if hitstop_until <= now:
		hitstop_scale = scale
		hitstop_until = until
	else:
		hitstop_until = maxi(hitstop_until, until)
		hitstop_scale = minf(hitstop_scale, scale)
	Engine.time_scale = 0.32 if slowmo_until > Time.get_ticks_msec() \
		else hitstop_scale

func _shake(amp: float) -> void:
	shake_amp = maxf(shake_amp, amp)

func _pop_text(pos: Vector3, text: String, color: Color,
		scale_mul: float = 1.0) -> void:
	# Floating payoff read at the event, pooled Label3Ds, no depth test
	var slot: Dictionary = {}
	for p in popups:
		if float(p["t"]) >= float(p["life"]):
			slot = p
			break
	if slot.is_empty():
		if popups.size() >= 16:
			slot = popups[0]
		else:
			var lab := Label3D.new()
			lab.font_size = 72
			lab.pixel_size = 0.0042
			lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lab.no_depth_test = true
			lab.outline_size = 12
			lab.outline_modulate = Color(0.02, 0.08, 0.04, 0.9)
			add_child(lab)
			slot = {"node": lab, "t": 99.0, "life": 0.85}
			popups.append(slot)
	var node: Label3D = slot["node"]
	node.text = text
	node.modulate = Color(color.r, color.g, color.b, 1.0)
	node.global_position = pos
	node.scale = Vector3.ONE * scale_mul * 1.3
	node.visible = true
	slot["t"] = 0.0
	slot["life"] = 0.85
	slot["scale_mul"] = scale_mul

func _update_popups(delta: float) -> void:
	for p in popups:
		if float(p["t"]) >= float(p["life"]):
			continue
		p["t"] = float(p["t"]) + delta
		var node: Label3D = p["node"]
		var f := clampf(float(p["t"]) / float(p["life"]), 0.0, 1.0)
		node.global_position.y += 1.15 * delta
		var pop := lerpf(1.3, 1.0, clampf(float(p["t"]) / 0.12, 0.0, 1.0))
		node.scale = Vector3.ONE * float(p.get("scale_mul", 1.0)) * pop
		node.modulate.a = 1.0 if f < 0.55 else 1.0 - (f - 0.55) / 0.45
		if f >= 1.0:
			node.visible = false

func _end_attack() -> void:
	attack_seg = 0
	attack_queued = false
	queued_seg = 0
	state = "idle"
	anim.play("idle", 0.18)
	anim_scale = 1.0

func _press_parry() -> void:
	if not game_started or paused_game or game_over:
		return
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
	anim.play("block" if anim.has_animation("block") else "idle", 0.08)
	anim.seek(0.0, true)
	anim_scale = PARRY_SPEED
	get_tree().create_timer(0.16).timeout.connect(
		func() -> void: _play_sfx("parry", -9.0, 1.15))

func _press_dash() -> void:
	if not game_started or paused_game or game_over:
		return
	if not COMBAT_ENABLED:
		return
	jumping = false
	player.floor_snap_length = 0.35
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
	anim.play("dash" if anim.has_animation("dash") else "run", 0.06)
	anim.seek(0.0, true)
	anim_scale = DASH_SPEED
	_play_sfx("swing", -16.0, 0.72)

func _wish_dir(vec: Vector2) -> Vector3:
	# FREE analog direction relative to the camera. The old
	# 8-direction snap was a cloth-prototype requirement; in a game
	# it quantised every stick angle to 45-degree steps and was the
	# single stiffest thing in the controller. The compass label
	# still reports the nearest sector for the HUD/test only.
	var sv := vec.normalized()
	var sector := int(roundf(atan2(vec.x, vec.y) / (PI / 4.0)))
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
	if model_pivot != null and state not in ["walk", "run"]:
		lean_roll = lerpf(lean_roll, 0.0, 1.0 - exp(-8.0 * delta))
		model_pivot.rotation.z = lean_roll
	if anim != null:
		anim.advance(delta * anim_scale)
	_update_cast_pose()
	_update_cloak(delta)
	for pg in pages:
		if not pg["taken"]:
			pg["t"] = float(pg["t"]) + delta
			pg["node"].position.y = pg["base_y"] + 0.12 * sin(float(pg["t"]) * 2.2)
			pg["node"].rotation.y += delta * 1.6
			if pg.get("beacon_mat") != null:
				pg["beacon_mat"].albedo_color.a = \
					0.20 + 0.07 * sin(float(pg["t"]) * 2.6)
	# one owner for time_scale: ward slow-mo > hitstop > normal.
	# Real-time deadlines, so expiry restores 1.0 reliably.
	var now_ms := Time.get_ticks_msec()
	if slowmo_until > now_ms:
		Engine.time_scale = 0.32
	elif hitstop_until > now_ms:
		Engine.time_scale = hitstop_scale
	elif Engine.time_scale != 1.0:
		slowmo_until = 0
		hitstop_until = 0
		hitstop_scale = 1.0
		Engine.time_scale = 1.0
	_update_popups(delta)
	if banner_t > 0.0:
		banner_t -= delta
		if banner_t <= 0.0 and hud_banner != null:
			hud_banner.text = ""
	if lore_t > 0.0:
		lore_t -= delta
		if lore_t <= 0.0 and hud_lore != null:
			hud_lore.text = ""
	if hurt_flash_t > 0.0:
		hurt_flash_t -= delta
	if hud_flash != null:
		hud_flash.color.a = clampf(hurt_flash_t / 0.35, 0.0, 1.0) * 0.32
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
		var casting := attack_seg > 0 or state == "parry" or charging
		tome_glow.visible = casting
		if casting:
			tome_glow.global_position = _tome_hand_pos() + Vector3(0, 0.10, 0)
			var gp := 1.0 + 0.35 * sin(Time.get_ticks_msec() * 0.018) \
				+ (minf(charge_t, 1.0) * 1.6 if charging else 0.0)
			tome_glow.scale = Vector3(gp, gp, gp)
			tome_light.global_position = tome_glow.global_position
			tome_light.light_energy = 1.5
		else:
			tome_light.light_energy = 0.0

func _update_cast_pose() -> void:
	# v19: real cast clip carries the gesture; procedural raise retired
	# (it double-posed the arm through the tome). Kept as a no-op hook.
	return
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
	if mouse_capture_wanted and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		mouse_capture_seen = true
	if not test_mode and mouse_capture_wanted and mouse_capture_seen \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED \
			and game_started and not paused_game and not game_over:
		_toggle_pause()
	if not test_mode and game_started and not game_over:
		if Input.is_physical_key_pressed(KEY_P) or Input.is_physical_key_pressed(KEY_ESCAPE):
			if not prev_pause_key:
				_toggle_pause()
			prev_pause_key = true
		else:
			prev_pause_key = false
		if Input.is_physical_key_pressed(KEY_M):
			if not prev_mute_key:
				_toggle_mute()
			prev_mute_key = true
		else:
			prev_mute_key = false
	if paused_game or game_over or not game_started:
		_update_camera(delta)
		return
	_update_game(delta)
	_update_enemies(delta)
	if charging:
		charge_t += delta
		if charge_t > 1.25:
			charging = false
			atk_held = false
			_request_attack(2)
	if not test_mode:
		# Q/E camera-turn retired: captured mouse-look owns the
		# camera, Q is dash (under the movement hand).
		var rx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
		var ry := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
		if absf(rx) > 0.15 or absf(ry) > 0.15:
			_orbit(Vector2(rx, ry) * 620.0 * delta)
		var atk_key := Input.is_joy_button_pressed(0, JOY_BUTTON_X)
		if atk_key and not prev_atk_key:
			_face_camera()
			_attack_down()
		elif not atk_key and prev_atk_key:
			_attack_up()
		prev_atk_key = atk_key
		var jump_key := Input.is_physical_key_pressed(KEY_SPACE) \
			or Input.is_joy_button_pressed(0, JOY_BUTTON_A)
		if jump_key and not prev_jump_key:
			jump_queued = true
		prev_jump_key = jump_key
		var dash_key := Input.is_physical_key_pressed(KEY_Q) \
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
			elif queued_seg > 0:
				var qs2 := queued_seg
				queued_seg = 0
				_start_cast(qs2)
			else:
				anim.play("idle")
		_update_camera(delta)
		_update_hud()
		return

	# --- combat states own movement while active ---
	if attack_seg > 0:
		attack_t += delta
		if not cast_done[0] and attack_t >= CAST_AT:
			cast_done[0] = true
			if attack_seg == 2:
				_cast_bloom()
			else:
				_cast_spell(1)
				if twin_bolt:
					_cast_spell(1, 0.55)
		# step-in weight travels with the cast arc, AND the stick
		# still steers at walk drift -- casting no longer roots him
		# (planted casts were prototype combat, read as stiffness).
		# Facing tracks the camera aim until the bolt leaves.
		if camera != null:
			var cf := -camera.global_transform.basis.z
			cf.y = 0.0
			if cf.length() > 0.01:
				var tyaw := atan2(cf.x, cf.z) - MODEL_YAW_OFFSET
				player.rotation.y = lerp_angle(player.rotation.y, tyaw,
					1.0 - exp(-7.0 * delta))
		if attack_t < CAST_AT:
			attack_dir = _facing_dir()
		var vel := player.velocity
		var step := attack_dir * 1.35 * sin(PI * clampf(attack_t / CAST_LEN, 0.0, 1.0)) \
			+ wish * 0.95
		var hv := Vector2(vel.x, vel.z).move_toward(Vector2(step.x, step.z), 11.0 * delta)
		vel.x = hv.x
		vel.z = hv.y
		vel.y = -0.5 if player.is_on_floor() else vel.y - GRAVITY * delta
		player.velocity = vel
		player.move_and_slide()
		if attack_t >= CAST_LEN:
			if queued_seg > 0:
				var qs := queued_seg
				queued_seg = 0
				_start_cast(qs)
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
		# ward is mobile: slow strafe under the disc instead of a
		# full stop, facing the wish or the camera aim (RMB ward
		# protects where you are looking).
		var vel := player.velocity
		var drift := wish * 0.85
		vel.x = move_toward(vel.x, drift.x, 12.0 * delta)
		vel.z = move_toward(vel.z, drift.z, 12.0 * delta)
		vel.y = -0.5 if player.is_on_floor() else vel.y - GRAVITY * delta
		player.velocity = vel
		player.move_and_slide()
		var face := wish
		if face == Vector3.ZERO and camera != null:
			face = -camera.global_transform.basis.z
			face.y = 0.0
		if face.length() > 0.01:
			var target_yaw := atan2(face.x, face.z) - MODEL_YAW_OFFSET
			player.rotation.y = lerp_angle(player.rotation.y, target_yaw,
				1.0 - exp(-10.0 * delta))
		if parry_t >= PARRY_CLIP_LEN / PARRY_SPEED:
			state = "idle"
			anim.play("idle")
			anim_scale = 1.0
		_update_camera(delta)
		_update_hud()
		return

	# --- locomotion: stick depth walks, full push runs ---
	var target_speed := 0.0
	if charging:
		want_run = false
	var new_state := "idle"
	if wish != Vector3.ZERO:
		if want_run:
			target_speed = RUN_SPEED
			new_state = "run"
		else:
			# walk speed grows with push depth up to the run boundary
			target_speed = WALK_SPEED * clampf(0.55 + 0.65 * mag, 0.62, 1.0) * (0.45 if charging else 1.0)
			new_state = "walk"

	# Original velocity steering (v2.2.0): speed eases exponentially
	# (fast first step, soft arrival -- no linear ramp, no glide),
	# and the velocity DIRECTION carves toward the wish at a capped
	# rate, so turns arc with momentum instead of the body sliding
	# sideways while the facing catches up. Reversals plant-pivot:
	# brake harder, steer faster.
	var vel := player.velocity
	var hv := Vector2(vel.x, vel.z)
	var cur_speed := hv.length()
	var wish2 := Vector2(wish.x, wish.z)
	if jumping:
		# air: preserve momentum, gentle steer only
		if wish != Vector3.ZERO:
			var air_target := wish2 * maxf(target_speed, cur_speed * 0.92)
			hv = hv.lerp(air_target, 1.0 - exp(-2.4 * delta))
	elif wish == Vector3.ZERO or cur_speed < 0.05:
		var rate := 11.0 if wish == Vector3.ZERO else 9.5
		hv = hv.lerp(wish2 * target_speed, 1.0 - exp(-rate * delta))
	else:
		var ang := hv.normalized().angle_to(wish2)
		var reversal := absf(ang) > PI * 0.55
		var steer := 11.0 if reversal else lerpf(13.0, 7.5,
			clampf(cur_speed / RUN_SPEED, 0.0, 1.0))
		var new_dir := hv.normalized().rotated(
			clampf(ang, -steer * delta, steer * delta))
		var rate := 13.0 if reversal else (9.5 if target_speed > cur_speed else 10.0)
		var new_speed := lerpf(cur_speed, target_speed,
			1.0 - exp(-rate * delta))
		hv = new_dir * new_speed
	vel.x = hv.x
	vel.z = hv.y
	# --- jump (Space / gamepad A / JUMP button), coyote + buffer ---
	if jump_queued:
		jump_buffer_t = 0.12
	jump_buffer_t = maxf(0.0, jump_buffer_t - delta)
	if player.is_on_floor():
		coyote_t = 0.10
	else:
		coyote_t = maxf(0.0, coyote_t - delta)
	if jump_buffer_t > 0.0 and coyote_t > 0.0 and not jumping:
		jump_buffer_t = 0.0
		coyote_t = 0.0
		jumping = true
		vel.y = JUMP_VEL
		player.floor_snap_length = 0.0
		state = "jump"
		anim.play("jump" if anim.has_animation("jump") else "run", 0.08)
		anim.seek(8.0 / 24.0, true)  # skip most anticipation crouch
		anim_scale = 1.5
		_play_sfx("swing", -18.0, 1.25)
	elif player.is_on_floor() and not jumping:
		vel.y = -0.5
	else:
		vel.y -= GRAVITY * delta
	jump_queued = false
	player.velocity = vel
	player.move_and_slide()
	if jumping and player.is_on_floor() and player.velocity.y <= 0.0:
		jumping = false
		player.floor_snap_length = 0.35
		state = "idle"

	if wish != Vector3.ZERO:
		var target_yaw := atan2(wish.x, wish.z) - MODEL_YAW_OFFSET
		var diff := wrapf(target_yaw - player.rotation.y, -PI, PI)
		# big turns snap round, small corrections settle -- one fixed
		# rate either lagged reversals or jittered straight lines
		var turn_rate := lerpf(14.0, 9.0, clampf(absf(diff) / PI, 0.0, 1.0)) \
			if cur_speed < 2.0 else lerpf(11.0, 7.5,
				clampf(absf(diff) / PI, 0.0, 1.0))
		var applied := diff * (1.0 - exp(-turn_rate * delta))
		player.rotation.y += applied
		# bank into the turn, scaled by speed (visual only)
		var yaw_rate := applied / maxf(delta, 0.001)
		var roll_t := clampf(-yaw_rate * 0.030
			* clampf(cur_speed / 3.0, 0.0, 1.0), -0.16, 0.16)
		lean_roll = lerpf(lean_roll, roll_t, 1.0 - exp(-8.0 * delta))
		if model_pivot != null:
			model_pivot.rotation.z = lean_roll

	# Animation state follows ACTUAL speed (with hysteresis), so he
	# walks up into the run and settles back through walk to idle.
	var speed_now := Vector2(player.velocity.x,
		player.velocity.z).length()
	if jumping:
		anim_scale = 1.5
		_update_camera(delta)
		_update_hud()
		return
	if wish == Vector3.ZERO and speed_now < 0.18:
		new_state = "idle"
	elif speed_now > 2.7 or (want_run and speed_now > 1.55):
		# sprint pose breaks early on intent+speed; on release the run
		# clip carries the decel down to walk band (no foot slide)
		new_state = "run"
	else:
		new_state = "walk"
	_set_state(new_state, speed_now)
	_update_camera(delta)
	_update_hud()

func _update_hud() -> void:
	var label := state.to_upper()
	if state == "parry":
		label = "WARD"
	if state == "cast" and attack_seg > 0:
		label = "CAST · %s" % SPELLS[attack_seg - 1]["name"]
	var show_dir := cur_dir_name if state in ["walk", "run", "dash"] else "-"
	if charging:
		label = "GATHERING…" if charge_t < 0.45 else "BLOOM READY"
	hud_state.text = label + ("  ·  " + show_dir if show_dir != "-" else "")
	hud_dir.text = show_dir
	if hud_hp != null:
		hud_hp.value = hp
		hud_ink.max_value = ink_max
		hud_ink.value = ink
	var pips := ""
	for i in 9:
		pips += ("# " if i < pages_got else "- ")
	hud_dummy.text = "PAGES  " + pips
	if hud_objective != null:
		var verse_names := ["", "VERSE I · DUSK", "VERSE II · NIGHT", "VERSE III · STORM-DAWN"]
		if phase == 0:
			var nearest := -1.0
			for pg in pages:
				if not pg["taken"] and player != null:
					var pp: Vector3 = pg["pos"]
					var dd := Vector2(player.global_position.x - pp.x,
						player.global_position.z - pp.z).length()
					if nearest < 0.0 or dd < nearest:
						nearest = dd
			hud_objective.text = "%s — recover the torn pages (%d/%d)%s" % \
				[verse_names[verse], verse_pages, VERSE_PAGES[verse].size(),
				"  ·  nearest %dm" % int(round(nearest)) if nearest >= 0.0 else ""]
		elif phase == 1:
			hud_objective.text = "Return the pages to Guanyin's shrine"
		elif phase == 2:
			hud_objective.text = "Face the Warden — take back the ninth page"
		else:
			hud_objective.text = "* The tome is whole *"
	if hud_hint != null:
		# first-30-seconds guidance: one line, gone after the first page
		if game_started and not game_over and verse == 1 and pages_got == 0:
			hud_hint.text = "Tap ATK / click: cast a Verdant Bolt at a guard. Hold: Bloom Burst." \
				if spells_cast == 0 else \
				"Follow the green light to a torn page. Hold ATK to Bloom marked guards."
		else:
			hud_hint.text = ""

func _set_state(new_state: String, speed: float) -> void:
	if anim == null:
		return
	if new_state != state:
		state = new_state
		anim.play(state)
	match state:
		"walk":
			anim_scale = clampf(speed / WALK_CLIP_SPEED, 0.40, 1.60)
		"run":
			anim_scale = clampf(speed / RUN_CLIP_SPEED, 0.55, 1.50)
		_:
			anim_scale = 1.0


# ---------------------------------------------------------------- THE NINTH PAGE
# Lead design (Iggy, 2026-12-16): a dusk shrine-garden action slice.
# Story: the tome's ninth page was torn out and scattered; its
# guards woke. Recover 3 pages, return them to Guanyin's shrine,
# face the devil Warden who stole the ending.
# Magic system: Bolt marks, Bloom detonates marks + roots, Ward
# parries feed Ink, Ink is the one resource. Every enemy attack
# is telegraphed; every player verb answers a telegraph.
func _banner(text: String) -> void:
	banner_t = 2.4
	if hud_banner != null:
		hud_banner.text = text
	print("BANNER ", text)

func _build_ninth_set() -> void:
	var stage := get_node("Stage") as Node3D
	var stone_dark := mat("stone_dark", Color(0.30, 0.31, 0.34))
	var cream := mat("cream", Color(0.86, 0.80, 0.66))
	# Guanyin shrine at the north arch: pedestal, statue, green braziers
	_box(stage, Vector3(0, 0.35, -15.6), Vector3(3.4, 0.7, 2.2), stone_dark)
	_box(stage, Vector3(0, 0.82, -15.6), Vector3(2.6, 0.25, 1.7), cream, false)
	var statue: Node3D = _load_glb(STATUE_PATH)
	if statue != null:
		statue.scale = Vector3.ONE * 3.1
		statue.position = Vector3(0, 0.95, -15.6)
		stage.add_child(statue)
	# shrine ring: return the pages here
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.55
	torus.outer_radius = 1.72
	torus.rings = 44
	torus.ring_segments = 6
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = Color(0.25, 1.0, 0.45, 0.55)
	torus.material = rm
	ring.mesh = torus
	ring.position = SHRINE_POS + Vector3(0, 0.06, 0)
	stage.add_child(ring)
	for bx in [-2.6, 2.6]:
		_cyl(stage, Vector3(bx, 0.55, -13.8), 0.30, 1.1, stone_dark)
		var flame := MeshInstance3D.new()
		var fs := SphereMesh.new()
		fs.radius = 0.30
		fs.height = 0.72
		var fm := StandardMaterial3D.new()
		fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fm.albedo_color = Color(0.30, 1.0, 0.48)
		fm.emission_enabled = true
		fm.emission = Color(0.25, 1.0, 0.45)
		fm.emission_energy_multiplier = 2.4
		fs.material = fm
		flame.mesh = fs
		flame.position = Vector3(bx, 1.45, -13.8)
		stage.add_child(flame)
		var bl := OmniLight3D.new()
		bl.light_color = Color(0.35, 1.0, 0.55)
		bl.light_energy = 1.6
		bl.omni_range = 7.0
		bl.position = Vector3(bx, 1.7, -13.8)
		stage.add_child(bl)
	# pages spawn per verse from _start_game / verse transition

func _spawn_pages(v: int) -> void:
	var stage := get_node("Stage") as Node3D
	var stone_dark := mat("stone_dark", Color(0.30, 0.31, 0.34))
	pages.clear()
	var spots: Array = VERSE_PAGES[v]
	for i in spots.size():
		var spot: Vector3 = spots[i]
		_cyl(stage, Vector3(spot.x, spot.y + 0.45, spot.z), 0.34, 0.9, stone_dark)
		var page := Node3D.new()
		page.position = Vector3(spot.x, spot.y + 1.35, spot.z)
		stage.add_child(page)
		var sheet := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.52, 0.68, 0.03)
		var pm := StandardMaterial3D.new()
		pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pm.albedo_color = Color(0.96, 0.92, 0.76)
		pm.emission_enabled = true
		pm.emission = Color(0.55, 1.0, 0.62)
		pm.emission_energy_multiplier = 0.85
		bm.material = pm
		sheet.mesh = bm
		sheet.rotation.x = -0.35
		page.add_child(sheet)
		var pl := OmniLight3D.new()
		pl.light_color = Color(0.45, 1.0, 0.60)
		pl.light_energy = 1.1
		pl.omni_range = 4.5
		page.add_child(pl)
		var lab := Label3D.new()
		lab.text = "* TORN PAGE *"
		lab.font_size = 64
		lab.pixel_size = 0.0035
		lab.modulate = Color(0.65, 1.0, 0.72)
		lab.outline_size = 10
		lab.outline_modulate = Color(0.03, 0.10, 0.05)
		lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lab.position.y = 1.05
		page.add_child(lab)
		# beacon pillar: the page reads across the whole garden, so
		# the first objective is visible within seconds of BEGIN
		var beacon := MeshInstance3D.new()
		var bcyl := CylinderMesh.new()
		bcyl.top_radius = 0.24
		bcyl.bottom_radius = 0.44
		bcyl.height = 15.0
		bcyl.radial_segments = 10
		var bmat := StandardMaterial3D.new()
		bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		bmat.albedo_color = Color(0.35, 1.0, 0.52, 0.24)
		bcyl.material = bmat
		beacon.mesh = bcyl
		beacon.position.y = 5.6
		beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		page.add_child(beacon)
		pages.append({"node": page, "pos": spot, "taken": false,
			"t": randf() * TAU, "base_y": spot.y + 1.35,
			"beacon": beacon, "beacon_mat": bmat})

func _update_game(delta: float) -> void:
	if player == null or not game_started or game_over or paused_game:
		return
	play_time += delta
	ink = minf(ink_max, ink + 5.0 * delta)
	if phase == 0:
		for pg in pages:
			if pg["taken"]:
				continue
			var pp: Vector3 = pg["pos"]
			var d := Vector2(player.global_position.x - pp.x,
				player.global_position.z - pp.z).length()
			if d < 1.55 and absf(player.global_position.y - pp.y) < 1.6:
				pg["taken"] = true
				pg["node"].visible = false
				pages_got += 1
				verse_pages += 1
				ink = minf(ink_max, ink + 25.0)
				_play_sfx("page", -6.0, 1.0)
				_pop_text(player.global_position + Vector3(0, 2.3, 0),
					"+25 INK", Color(0.65, 1.0, 0.72), 1.1)
				_show_lore(PAGE_LORE[pages_got - 1])
				_banner("PAGE RECOVERED  %d / 9" % pages_got)
				if pages_got == 3:
					ink_max = 150.0
					ink = ink_max
				elif pages_got == 6:
					twin_bolt = true
				_save_game()
				if verse_pages >= VERSE_PAGES[verse].size():
					phase = 1
					_banner("RETURN THE PAGES TO THE SHRINE")
	elif phase == 1:
		var d := Vector2(player.global_position.x - SHRINE_POS.x,
			player.global_position.z - SHRINE_POS.z).length()
		if d < 1.9:
			if verse < 3:
				_start_verse(verse + 1)
			else:
				phase = 2
				hp = 100.0
				ink = ink_max
				boss = _spawn_enemy(Vector3(0, 0.05, -11.5), "devil",
					"THE WARDEN", {"boss": true, "hp": 18})
				_banner("THE WARDEN HOLDS THE NINTH PAGE")
				_show_lore("Eight verses restored. He kept the ending for himself.")
				_play_sfx("cast2", -5.0, 0.5)
	# shrine mercy: standing in the ring slowly mends the Reader
	if phase != 2:
		var sd := Vector2(player.global_position.x - SHRINE_POS.x,
			player.global_position.z - SHRINE_POS.z).length()
		if sd < 2.2 and hp < 100.0:
			hp = minf(100.0, hp + 9.0 * delta)

# ---------------------------------------------------------------- game flow
# Complete game (v2.0.0): title -> Verse I dusk -> Verse II night ->
# Verse III storm-dawn -> Warden -> ending. Save at verse granularity.
func _show_lore(text: String) -> void:
	lore_t = 4.2
	if hud_lore != null:
		hud_lore.text = text
	print("LORE ", text)

func _start_game(from_verse: int) -> void:
	verse = clampi(from_verse, 1, 3)
	pages_got = (verse - 1) * 3
	verse_pages = 0
	phase = 0
	hp = 100.0
	ink_max = 150.0 if verse >= 2 else 100.0
	twin_bolt = verse >= 3
	ink = ink_max
	game_started = true
	game_over = false
	paused_game = false
	if title_overlay != null:
		title_overlay.visible = false
	if end_overlay != null:
		end_overlay.visible = false
	_apply_verse_env(verse)
	_spawn_pages(verse)
	_spawn_verse_guards(verse)
	_banner("* THE NINTH PAGE *" if verse == 1 else "VERSE %s" % ["", "I", "II", "III"][verse])
	_show_lore("You are the Reader. Recover the nine torn pages." if verse == 1
		else "The garden darkens. The verses continue.")
	_save_game()
	if music_player != null and not muted:
		music_player.play()
	_set_mouse_capture(true)

func _start_verse(v: int) -> void:
	# Pages returned: the shrine drinks them, the garden turns.
	verse = v
	verse_pages = 0
	phase = 0
	hp = 100.0
	ink = ink_max
	for e in enemies:
		if is_instance_valid(e["body"]):
			e["body"].queue_free()
	enemies.clear()
	boss = {}
	_apply_verse_env(v)
	_spawn_pages(v)
	_spawn_verse_guards(v)
	_banner("VERSE %s" % ["", "I · DUSK", "II · NIGHT", "III · STORM-DAWN"][v])
	_show_lore("Night falls. Acolytes of ink hunt beside the bones." if v == 2
		else "Storm-dawn. The Warden is close now.")
	_play_sfx("cast3", -6.0, 0.8)
	_save_game()

func _apply_verse_env(v: int) -> void:
	if world_env == null or sky_mat_ref == null or sun_light == null:
		return
	match v:
		1:  # dusk
			sky_mat_ref.sky_top_color = Color(0.05, 0.10, 0.24)
			sky_mat_ref.sky_horizon_color = Color(0.36, 0.30, 0.42)
			world_env.ambient_light_energy = 0.42
			world_env.fog_density = 0.006
			world_env.fog_light_color = Color(0.24, 0.26, 0.36)
			sun_light.light_energy = 0.72
			sun_light.light_color = Color(1.0, 0.72, 0.52)
		2:  # night
			sky_mat_ref.sky_top_color = Color(0.01, 0.02, 0.08)
			sky_mat_ref.sky_horizon_color = Color(0.08, 0.10, 0.20)
			world_env.ambient_light_energy = 0.30
			world_env.fog_density = 0.011
			world_env.fog_light_color = Color(0.10, 0.13, 0.22)
			sun_light.light_energy = 0.34
			sun_light.light_color = Color(0.62, 0.72, 1.0)
		3:  # storm-dawn
			sky_mat_ref.sky_top_color = Color(0.10, 0.16, 0.18)
			sky_mat_ref.sky_horizon_color = Color(0.42, 0.46, 0.38)
			world_env.ambient_light_energy = 0.38
			world_env.fog_density = 0.009
			world_env.fog_light_color = Color(0.30, 0.36, 0.32)
			sun_light.light_energy = 0.55
			sun_light.light_color = Color(0.85, 0.95, 0.80)

func _on_warden_falls() -> void:
	_set_mouse_capture(false)
	phase = 3
	pages_got = 9
	game_over = true
	_banner("* THE NINTH PAGE IS YOURS *")
	_show_lore(PAGE_LORE[8])
	_play_sfx("cast3", -5.0, 0.9)
	# clear the save: the story is finished, next run is a new reading
	if FileAccess.file_exists("user://ninth_page_save.cfg"):
		DirAccess.remove_absolute("user://ninth_page_save.cfg")
	_build_end()

func _save_game() -> void:
	if test_mode:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("game", "verse", verse)
	cfg.set_value("game", "deaths", deaths)
	cfg.set_value("game", "perfect_wards", perfect_wards)
	cfg.save("user://ninth_page_save.cfg")

func _load_save() -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load("user://ninth_page_save.cfg") != OK:
		return {}
	return {"verse": int(cfg.get_value("game", "verse", 1)),
		"deaths": int(cfg.get_value("game", "deaths", 0)),
		"perfect_wards": int(cfg.get_value("game", "perfect_wards", 0))}

func _overlay_panel() -> VBoxContainer:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	var root := PanelContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_stylebox_override("panel",
		_panel_style(Color(0.03, 0.05, 0.06, 0.82), 0))
	layer.add_child(root)
	var center := CenterContainer.new()
	root.add_child(center)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	center.add_child(vbox)
	root.set_meta("layer", layer)
	return vbox

func _overlay_label(parent: Control, text: String, size_px: int,
		color: Color) -> Label:
	var lab := Label.new()
	lab.text = text
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lab.custom_minimum_size = Vector2(760, 0)
	lab.add_theme_font_size_override("font_size", size_px)
	lab.add_theme_color_override("font_color", color)
	parent.add_child(lab)
	return lab

func _overlay_button(parent: Control, text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(340, 58)
	btn.add_theme_font_size_override("font_size", 24)
	btn.add_theme_stylebox_override("normal",
		_panel_style(Color(0.05, 0.42, 0.20, 0.95), 16))
	btn.add_theme_stylebox_override("hover",
		_panel_style(Color(0.10, 0.62, 0.30, 0.98), 16))
	btn.add_theme_stylebox_override("pressed",
		_panel_style(Color(0.20, 0.90, 0.42, 0.98), 16))
	var holder := CenterContainer.new()
	holder.add_child(btn)
	parent.add_child(holder)
	return btn

func _overlay_confirm() -> void:
	# Enter/Space/gamepad A on an overlay screen: title begins (or
	# continues a saved reading), pause resumes, ending reads again.
	prev_jump_key = true  # the confirming Space/A must not hop on start
	prev_atk_key = true
	if not game_started:
		if title_continue_verse > 1:
			var save := _load_save()
			deaths = int(save.get("deaths", 0))
			perfect_wards = int(save.get("perfect_wards", 0))
			_start_game(title_continue_verse)
		else:
			deaths = 0
			perfect_wards = 0
			play_time = 0.0
			_start_game(1)
	elif paused_game:
		_toggle_pause()
	elif game_over:
		get_tree().reload_current_scene()

func _build_title() -> void:
	var vbox := _overlay_panel()
	title_overlay = vbox.get_parent().get_parent() as Control
	_overlay_label(vbox, "* THE NINTH PAGE *", 54, Color(0.65, 1.0, 0.72))
	_overlay_label(vbox,
		"You are the Reader, last keeper of Guanyin's shrine-garden.\n"
		+ "The tome's nine verses hold the garden between worlds —\n"
		+ "and the Warden tore them out to unwrite it.\n"
		+ "Recover all nine pages. Restore the ending.",
		21, Color(1.0, 0.95, 0.85))
	_overlay_label(vbox,
		"LMB tap: Verdant Bolt (marks) · hold: Bloom Burst (detonates)\n"
		+ "RMB / F: WARD inside a telegraph (!) -- perfect ward feeds Ink\n"
		+ "Q dash slips strikes · WASD move · Shift run · Space jump\n"
		+ "Mouse turns the camera (click captures it) · Esc pauses\n"
		+ "Touch: stick + ATK/WARD/DASH/JUMP buttons\n"
		+ "Click BEGIN, or press Enter",
		18, Color(0.80, 0.92, 0.85))
	var begin := _overlay_button(vbox, "BEGIN THE READING")
	begin.pressed.connect(func() -> void:
		if game_started:
			return
		deaths = 0
		perfect_wards = 0
		play_time = 0.0
		_start_game(1))
	var save := _load_save()
	if not save.is_empty() and int(save["verse"]) > 1:
		title_continue_verse = int(save["verse"])
		var cont := _overlay_button(vbox,
			"CONTINUE — VERSE %s" % ["", "I", "II", "III"][int(save["verse"])])
		cont.pressed.connect(func() -> void:
			if game_started:
				return
			deaths = int(save["deaths"])
			perfect_wards = int(save["perfect_wards"])
			_start_game(int(save["verse"])))
	begin.grab_focus.call_deferred()

func _build_end() -> void:
	var vbox := _overlay_panel()
	end_overlay = vbox.get_parent().get_parent() as Control
	var mins := int(play_time) / 60
	var secs := int(play_time) % 60
	_overlay_label(vbox, "* THE TOME IS WHOLE *", 48, Color(0.65, 1.0, 0.72))
	_overlay_label(vbox,
		"Nine verses restored. The Warden unwritten.\n"
		+ "Guanyin's garden breathes between worlds again —\n"
		+ "and the Reader may finally close the book.",
		21, Color(1.0, 0.95, 0.85))
	_overlay_label(vbox,
		"Time %d:%02d · Perfect wards %d · Falls %d" % [mins, secs, perfect_wards, deaths],
		20, Color(1.0, 0.88, 0.62))
	_overlay_label(vbox,
		"THE NINTH PAGE — designed, built and finished by Iggy\n"
		+ "for Johnathan. Models: Hero, skeleton, devil, Guanyin (uploaded).\n"
		+ "Every sound synthesised. Thank you for reading.",
		17, Color(0.80, 0.92, 0.85))
	var again := _overlay_button(vbox, "READ IT AGAIN")
	again.pressed.connect(func() -> void:
		get_tree().reload_current_scene())

func _toggle_pause() -> void:
	paused_game = not paused_game
	_set_mouse_capture(not paused_game)
	if paused_game:
		var vbox := _overlay_panel()
		pause_overlay = vbox.get_parent().get_parent() as Control
		_overlay_label(vbox, "|| PAUSED", 40, Color(0.65, 1.0, 0.72))
		_overlay_label(vbox,
			"Verse %s · Pages %d/9 · Perfect wards %d" % [
				["", "I", "II", "III"][verse], pages_got, perfect_wards],
			20, Color(1.0, 0.95, 0.85))
		var resume := _overlay_button(vbox, "RESUME")
		resume.pressed.connect(_toggle_pause)
		var restart := _overlay_button(vbox, "RESTART VERSE")
		restart.pressed.connect(func() -> void:
			paused_game = false
			if pause_overlay != null:
				pause_overlay.visible = false
			for e in enemies:
				if is_instance_valid(e["body"]):
					e["body"].queue_free()
			enemies.clear()
			boss = {}
			_start_game(verse))
		var mute := _overlay_button(vbox, "SOUND ON/OFF")
		mute.pressed.connect(_toggle_mute)
	elif pause_overlay != null:
		pause_overlay.visible = false

func _toggle_mute() -> void:
	muted = not muted
	AudioServer.set_bus_mute(0, muted)
	_banner("SOUND OFF" if muted else "SOUND ON")

func _build_music() -> void:
	# Slow synth pad: Am – F – C – G, sine partials, seamless loop.
	var rate := 11025
	var chord_len := 3.0
	var chords := [[110.0, 164.81, 261.63], [87.31, 130.81, 220.0],
		[98.0, 146.83, 246.94], [98.0, 196.0, 293.66]]
	var total := int(rate * chord_len * chords.size())
	var samples := PackedFloat32Array()
	samples.resize(total)
	for ci in chords.size():
		for i in int(rate * chord_len):
			var t := float(i) / rate
			var env := sin(PI * clampf(t / chord_len, 0.0, 1.0))
			env = 0.25 + 0.75 * env
			var v := 0.0
			for f in chords[ci]:
				v += sin(TAU * f * t) * 0.16
				v += sin(TAU * f * 2.0 * t) * 0.05
				v += sin(TAU * f * 3.01 * t) * 0.02
			samples[ci * int(rate * chord_len) + i] = v * env * 0.5
	var wav := _wav_from(samples, rate)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = total
	music_player = AudioStreamPlayer.new()
	music_player.stream = wav
	music_player.volume_db = -16.0
	add_child(music_player)


func _find_button(root_node: Node, text: String) -> Button:
	if root_node is Button and (root_node as Button).text == text:
		return root_node as Button
	for c in root_node.get_children():
		var found := _find_button(c, text)
		if found != null:
			return found
	return null

func _click_at(canvas_pos: Vector2) -> void:
	# Real input path: _input -> GUI -> _unhandled_input.
	# parse_input_event takes screen coords; headless stretch scale
	# is 0.05, so convert canvas -> screen or the click lands 20x off.
	var pos := get_viewport().get_screen_transform() * canvas_pos
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	Input.parse_input_event(motion)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = pos
	Input.parse_input_event(press)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = pos
	Input.parse_input_event(release)

func _title_test() -> void:
	# Regression (2026-12-16): BEGIN THE READING would not click --
	# mouse-ATK in _input swallowed the press before the GUI.
	for f in 10:
		await get_tree().process_frame
	var begin := _find_button(title_overlay, "BEGIN THE READING")
	var ok := begin != null and not game_started
	if ok:
		_click_at(begin.get_global_rect().get_center())
		for f in 10:
			await get_tree().process_frame
		ok = game_started and not title_overlay.visible
	print("TITLE_CLICK started=", game_started, " ", "OK" if ok else "FAIL")
	# Pause overlay buttons must click too.
	_toggle_pause()
	for f in 10:
		await get_tree().process_frame
	var resume := _find_button(pause_overlay, "RESUME")
	var ok2 := resume != null and paused_game
	if ok2:
		_click_at(resume.get_global_rect().get_center())
		for f in 10:
			await get_tree().process_frame
		ok2 = not paused_game
	print("PAUSE_CLICK resumed=", not paused_game, " ", "OK" if ok2 else "FAIL")
	# Enter on a fresh title begins as well.
	game_started = false
	title_overlay.visible = true
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	Input.parse_input_event(key)
	for f in 10:
		await get_tree().process_frame
	var ok3 := game_started
	print("TITLE_ENTER started=", game_started, " ", "OK" if ok3 else "FAIL")
	print("TITLE_TEST ", "PASS" if ok and ok2 and ok3 else "FAIL")
	get_tree().quit(0 if ok and ok2 and ok3 else 1)

func _title_shot() -> void:
	for f in 40:
		await get_tree().process_frame
	await _shot("ninth_title")
	get_tree().quit(0)

func _ninth_shot() -> void:
	enemies_active = false
	player.global_position = Vector3(0, 0.05, -4.5)
	player.rotation.y = PI
	cam_yaw = 0.0
	cam_pitch = -0.30
	_update_camera(1.0)
	for f in 30:
		await get_tree().physics_frame
	await _shot("ninth_shrine")
	_attack_down()
	for f in 8:
		await get_tree().physics_frame
	_attack_up()
	for f in 20:
		await get_tree().physics_frame
	await _shot("ninth_bolt")
	player.global_position = Vector3(-8.5, 0.05, -3.5)
	player.rotation.y = atan2(-0.7, -0.7)
	cam_yaw = 0.6
	_update_camera(1.0)
	for f in 30:
		await get_tree().physics_frame
	await _shot("ninth_guard")
	# v2.1.0 feel plate: spawn view toward the nearest page --
	# beacon pillar, hint line, floating popups from player camera
	player.global_position = Vector3(0, 0.05, 6.0)
	player.velocity = Vector3.ZERO
	player.rotation.y = atan2(-0.8, 0.6)
	cam_yaw = atan2(0.8, -0.6)
	cam_pitch = -0.26
	_update_camera(1.0)
	_pop_text(player.global_position + Vector3(-2.2, 2.3, 1.6),
		"-3", Color(0.55, 1.0, 0.62), 1.15)
	_pop_text(player.global_position + Vector3(-2.2, 2.85, 1.6),
		"MARKED", Color(0.45, 1.0, 0.58), 0.95)
	for f in 6:
		await get_tree().physics_frame
	await _shot("ninth_feel")
	get_tree().quit(0)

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
		and "idle" in anim_names and "walk" in anim_names \
		and "run" in anim_names and "cast" in anim_names \
		and "jump" in anim_names and atk_btn != null \
		and block_btn != null and dash_btn != null and jump_btn != null \
		and pages.size() == 3 and enemies.size() == 3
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
	# --- locomotion feel: sprint break + brisk walk + firm stop
	player.global_position = Vector3(0, 0.05, 6.0)
	player.velocity = Vector3.ZERO
	test_input = Vector2(0, 1)
	var sprint_frames := 0
	while sprint_frames < 60 and Vector2(player.velocity.x,
			player.velocity.z).length() < 3.5:
		await get_tree().physics_frame
		sprint_frames += 1
	var sprint_ok: bool = sprint_frames <= 24 and state == "run"
	print("LOCO sprint_frames=", sprint_frames, " speed=",
		snappedf(Vector2(player.velocity.x, player.velocity.z).length(), 0.01),
		" ", "OK" if sprint_ok else "FAIL")
	if not sprint_ok:
		fails += 1
	player.global_position = Vector3(0, 0.05, 6.0)
	player.velocity = Vector3.ZERO
	test_input = Vector2(0, 0.5)
	for f in 60:
		await get_tree().physics_frame
	var walk_speed := Vector2(player.velocity.x, player.velocity.z).length()
	var walk_ok: bool = state == "walk" and walk_speed > 1.35 \
		and walk_speed < 2.05
	print("LOCO walk_speed=", snappedf(walk_speed, 0.01),
		" state=", state, " ", "OK" if walk_ok else "FAIL")
	if not walk_ok:
		fails += 1
	test_input = Vector2.ZERO
	var stop_frames := 0
	while stop_frames < 60 and state != "idle":
		await get_tree().physics_frame
		stop_frames += 1
	var stop_ok: bool = stop_frames <= 40 and state == "idle"
	print("LOCO stop_frames=", stop_frames, " ",
		"OK" if stop_ok else "FAIL")
	if not stop_ok:
		fails += 1
	# --- v2.2.0 controls: free angle (no 8-dir snap), RMB ward
	player.global_position = Vector3(0, 0.05, 3.2)
	player.velocity = Vector3.ZERO
	player.rotation.y = 0.0
	cam_yaw = 0.0
	_update_camera(1.0)
	var free_start := player.global_position
	test_input = Vector2(0.38, 0.92).normalized() * 0.5
	for f in 75:
		await get_tree().physics_frame
	var free_moved := player.global_position - free_start
	free_moved.y = 0.0
	var free_expect := Vector3(0.38, 0, -0.92).normalized()
	var free_dot := free_moved.normalized().dot(free_expect)
	# nearest 45-degree sector is 22.5deg away from this input; a
	# snapped controller would land on the sector, not the input
	var free_ok: bool = free_dot > 0.985 and free_moved.length() > 0.8
	print("CONTROL free_angle dot=", snappedf(free_dot, 0.001), " ",
		"OK" if free_ok else "FAIL")
	if not free_ok:
		fails += 1
	test_input = Vector2.ZERO
	for f in 30:
		await get_tree().physics_frame
	var rmb := InputEventMouseButton.new()
	rmb.button_index = MOUSE_BUTTON_RIGHT
	rmb.position = Vector2(640, 360)
	rmb.pressed = true
	_input(rmb)
	var rmb_ok: bool = ward_mouse_held
	rmb.pressed = false
	_input(rmb)
	rmb_ok = rmb_ok and not ward_mouse_held
	print("CONTROL rmb_ward ", "OK" if rmb_ok else "FAIL")
	if not rmb_ok:
		fails += 1
	# --- regression: movement stick must never attack. v0.6.0 shipped
	# from a frozen pre-fix snapshot and brought the bug back (touch
	# mouse-twin = left-click attack). Now emulate_mouse_from_touch is
	# off and buttons are press-origin/finger-id routed in _input.
	# Simulate short + long stick TOUCHES dragged across ATK. No mouse
	# twin: emulate_mouse_from_touch=false and LMB is now real ATK,
	# so a synthetic mouse press would be a genuine attack input.
	for hold_frames in [5, 30]:
		var tp := Vector2(200, 500)
		var touch := InputEventScreenTouch.new()
		touch.index = 0
		touch.position = tp
		touch.pressed = true
		_input(touch)
		_unhandled_input(touch)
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
		for f in 10:
			await get_tree().physics_frame
		var sok: bool = attack_seg == 0 and not atk_held and state == "idle"
		print("STICK_NO_ATTACK hold_frames=", hold_frames, " state=", state,
			" attack_seg=", attack_seg, " ", "OK" if sok else "FAIL")
		if not sok:
			fails += 1
	# --- THE NINTH PAGE: tap = bolt marks, hold = bloom detonates
	enemies_active = false
	var guard: Dictionary = enemies[0]
	guard["body"].global_position = Vector3(0, 0.05, -6.0)
	guard["body"].velocity = Vector3.ZERO
	player.global_position = Vector3(0, 0.05, -1.0)
	player.velocity = Vector3.ZERO
	player.rotation.y = PI
	cam_yaw = 0.0
	_update_camera(1.0)
	ink = 100.0
	for f in 10:
		await get_tree().physics_frame
	var atk_tp := atk_btn.get_global_rect().get_center()
	var atk_touch := InputEventScreenTouch.new()
	atk_touch.index = 1
	atk_touch.position = atk_tp
	atk_touch.pressed = true
	_input(atk_touch)
	for f in 5:
		await get_tree().physics_frame
	atk_touch.pressed = false
	_input(atk_touch)
	for f in 80:
		await get_tree().physics_frame
	var bolt_ok: bool = spells_cast == 1 and int(guard["hp"]) == 3 \
		and float(guard["mark_t"]) > 0.0 and state == "idle"
	print("BOLT casts=", spells_cast, " guard_hp=", guard["hp"],
		" marked=", float(guard["mark_t"]) > 0.0, " ",
		"OK" if bolt_ok else "FAIL")
	if not bolt_ok:
		fails += 1
	await _shot("ninth_bolt_hit")
	# hold ATK past the charge threshold -> Bloom detonates the mark
	atk_touch.pressed = true
	_input(atk_touch)
	for f in 40:
		await get_tree().physics_frame
	atk_touch.pressed = false
	_input(atk_touch)
	for f in 70:
		await get_tree().physics_frame
	var bloom_ok: bool = int(guard["hp"]) <= 0 and not guard["alive"]
	print("BLOOM guard_hp=", guard["hp"], " alive=", guard["alive"],
		" ", "OK" if bloom_ok else "FAIL")
	if not bloom_ok:
		fails += 1
	# --- v2.1.0 feel: hitstop dips and restores, shake decays,
	# popups live, page beacons + first-payoff hint exist
	Engine.time_scale = 1.0
	slowmo_until = 0
	hitstop_until = 0
	hitstop_scale = 1.0
	_hitstop(0.14, 140)
	await get_tree().process_frame
	await get_tree().process_frame
	var dip_ok: bool = Engine.time_scale < 0.2
	await get_tree().create_timer(0.35, true, false, true).timeout
	await get_tree().process_frame
	await get_tree().process_frame
	var restore_ok: bool = Engine.time_scale == 1.0
	_shake(0.06)
	var shake_ok: bool = shake_amp > 0.05
	_update_camera(0.5)
	shake_ok = shake_ok and shake_amp < 0.01
	_update_camera(1.0)
	_pop_text(player.global_position + Vector3(0, 2.3, 0),
		"FEEL", Color(0.65, 1.0, 0.72), 1.0)
	var pop_ok := false
	for p in popups:
		if p["node"].visible and p["node"].text == "FEEL":
			pop_ok = true
	var beacon_ok: bool = pages.size() == 3 \
		and pages[0].get("beacon") != null and pages[0]["beacon"].visible
	_update_hud()
	var hint_ok: bool = hud_hint != null
	var feel_ok: bool = dip_ok and restore_ok and shake_ok and pop_ok \
		and beacon_ok and hint_ok
	print("FEEL hitstop_dip=", dip_ok, " restored=", restore_ok,
		" shake=", shake_ok, " popup=", pop_ok, " beacon=", beacon_ok,
		" hint=", hint_ok, " ", "OK" if feel_ok else "FAIL")
	if not feel_ok:
		fails += 1
	# --- ward: perfect parry inside the telegraph
	var guard2: Dictionary = enemies[1]
	guard2["body"].global_position = player.global_position + Vector3(0, 0, -1.9)
	guard2["body"].rotation.y = 0.0  # face hero (+Z)
	hp = 100.0
	ink = 10.0
	_press_parry()
	_enemy_strike(guard2)
	var ward_ok: bool = hp == 100.0 and ink >= 40.0 \
		and guard2["state"] == "stagger"
	print("WARD hp=", hp, " ink=", ink, " enemy=", guard2["state"],
		" ", "OK" if ward_ok else "FAIL")
	if not ward_ok:
		fails += 1
	Engine.time_scale = 1.0
	for f in 70:
		await get_tree().physics_frame
	# --- enemies approach + telegraph
	player.global_position = Vector3(0, 0.05, 2.8)
	player.velocity = Vector3.ZERO
	player.rotation.y = PI
	cam_yaw = 0.0
	cam_pitch = -0.32
	test_input = Vector2.ZERO
	for i in enemies.size():
		if enemies[i]["alive"]:
			enemies[i]["body"].global_position = ENEMY_SPAWNS[i]
			enemies[i]["body"].velocity = Vector3.ZERO
			enemies[i]["state"] = "approach"
	enemies_active = true
	var walk_seen := false
	var windup_seen := false
	var grip_seen := false
	for f in 60 * 16:
		await get_tree().physics_frame
		if f == 200:
			await _shot("ninth_guards_approach")
		for e in enemies:
			if e["alive"] and e["anim"] != null \
					and e["anim"].current_animation == "walk":
				walk_seen = true
			if e["alive"] and e["state"] == "windup":
				windup_seen = true
				if e["anim"] != null and e["anim"].has_animation("attack") \
						and e["anim"].current_animation == "attack":
					grip_seen = true
		if windup_seen and f > 300:
			break
	await _shot("ninth_telegraph")
	print("GRIP_ATTACK windup_anim=attack ", "OK" if grip_seen else "FAIL")
	if not grip_seen:
		fails += 1
	var enemy_ok: bool = walk_seen and windup_seen
	print("ENEMIES walk=", walk_seen, " windup=", windup_seen, " ",
		"OK" if enemy_ok else "FAIL")
	if not enemy_ok:
		fails += 1
	enemies_active = false
	# --- mouse look: captured pointer turns camera, no click-drag
	cam_yaw = 0.0
	cam_pitch = -0.32
	test_mouse_captured = true
	var mm := InputEventMouseMotion.new()
	mm.relative = Vector2(140, 30)
	_unhandled_input(mm)
	var look_ok: bool = absf(cam_yaw) > 0.5 and cam_pitch < -0.40
	test_mouse_captured = false
	var yaw_before := cam_yaw
	_unhandled_input(mm)
	look_ok = look_ok and absf(cam_yaw - yaw_before) < 0.001
	print("MOUSE_LOOK yaw=", snappedf(cam_yaw, 0.01),
		" pitch=", snappedf(cam_pitch, 0.01), " ",
		"OK" if look_ok else "FAIL")
	if not look_ok:
		fails += 1
	# --- mouse ATK: LMB anywhere casts (tap = bolt)
	player.global_position = Vector3(0, 0.05, 2.8)
	player.velocity = Vector3.ZERO
	player.rotation.y = 0.0
	cam_yaw = 0.0
	_update_camera(1.0)
	ink = 100.0
	var casts_before := spells_cast
	var mb2 := InputEventMouseButton.new()
	mb2.button_index = MOUSE_BUTTON_LEFT
	mb2.position = Vector2(640, 360)
	mb2.pressed = true
	_input(mb2)
	for f in 5:
		await get_tree().physics_frame
	mb2.pressed = false
	_input(mb2)
	for f in 70:
		await get_tree().physics_frame
	var mouse_ok: bool = spells_cast == casts_before + 1 and state == "idle"
	print("MOUSE_ATK casts=", spells_cast, " state=", state, " ",
		"OK" if mouse_ok else "FAIL")
	if not mouse_ok:
		fails += 1
	# --- ramp: walk from plaza up to the east platform page
	player.global_position = Vector3(4.6, 0.05, -3.5)
	player.velocity = Vector3.ZERO
	cam_yaw = -PI / 2.0  # camera looks +X (east, up the ramp)
	_update_camera(1.0)
	test_input = Vector2(0, 1)
	for f in 60 * 6:
		await get_tree().physics_frame
		if player.global_position.x > 12.6:
			break
	test_input = Vector2.ZERO
	for f in 30:
		await get_tree().physics_frame
	var ramp_ok: bool = player.global_position.y > 1.05 \
		and player.global_position.x > 11.0
	print("RAMP pos=", player.global_position, " ",
		"OK" if ramp_ok else "FAIL")
	if not ramp_ok:
		fails += 1
	await _shot("ramp_top")
	# --- jump: rises, lands back on the platform
	var y0 := player.global_position.y
	jump_queued = true
	var apex := y0
	for f in 90:
		await get_tree().physics_frame
		apex = maxf(apex, player.global_position.y)
	var jump_ok: bool = apex > y0 + 0.85 and not jumping \
		and absf(player.global_position.y - y0) < 0.25
	print("JUMP apex=", snappedf(apex - y0, 0.01), " landed_y=",
		snappedf(player.global_position.y, 0.01), " ",
		"OK" if jump_ok else "FAIL")
	if not jump_ok:
		fails += 1
	# --- complete game: 3 verses, 8 pages, shrine, warden, ending
	for v in [1, 2, 3]:
		for pg in pages.duplicate():
			var pp: Vector3 = pg["pos"]
			player.global_position = Vector3(pp.x, pp.y + 0.05, pp.z + 0.8)
			player.velocity = Vector3.ZERO
			for f in 12:
				await get_tree().physics_frame
		var verse_ok: bool = verse == v and phase == 1
		print("VERSE ", v, " pages=", pages_got, " phase=", phase,
			" ink_max=", ink_max, " twin=", twin_bolt, " ",
			"OK" if verse_ok else "FAIL")
		if not verse_ok:
			fails += 1
		player.global_position = SHRINE_POS + Vector3(0, 0.05, 0)
		player.velocity = Vector3.ZERO
		for f in 14:
			await get_tree().physics_frame
		if v == 1:
			var acolyte := false
			for e in enemies:
				if e["label_text"] == "INK ACOLYTE":
					acolyte = true
			var v2_ok: bool = verse == 2 and ink_max == 150.0 and acolyte
			print("VERSE2_START verse=", verse, " acolyte=", acolyte,
				" ", "OK" if v2_ok else "FAIL")
			if not v2_ok:
				fails += 1
		elif v == 2:
			var v3_ok: bool = verse == 3 and twin_bolt
			print("VERSE3_START verse=", verse, " twin=", twin_bolt,
				" ", "OK" if v3_ok else "FAIL")
			if not v3_ok:
				fails += 1
	var pages_ok: bool = pages_got == 8
	print("PAGES got=", pages_got, " ", "OK" if pages_ok else "FAIL")
	if not pages_ok:
		fails += 1
	var boss_ok: bool = phase == 2 and not boss.is_empty() \
		and boss["alive"] and boss.get("boss", false)
	print("BOSS phase=", phase, " spawned=", not boss.is_empty(),
		" ", "OK" if boss_ok else "FAIL")
	if not boss_ok:
		fails += 1
	await _shot("ninth_warden")
	if boss_ok:
		# phase 2: crossing half health summons two wraiths
		var enemies_before := enemies.size()
		_damage_enemy(boss, 9, Vector3(0, 0, 1), 0.0, false)
		var p2_ok: bool = boss.get("phase2", false) \
			and enemies.size() == enemies_before + 2
		print("WARDEN_PHASE2 summoned=", enemies.size() - enemies_before,
			" ", "OK" if p2_ok else "FAIL")
		if not p2_ok:
			fails += 1
		# nova: telegraph, then a ward inside it staggers him
		enemies_active = true
		player.global_position = boss["body"].global_position + Vector3(0, 0.05, 3.4)
		player.velocity = Vector3.ZERO
		boss["state"] = "nova_windup"
		boss["t"] = 0.0
		boss["bang"].visible = true
		if boss.get("nova_ring") != null:
			boss["nova_ring"].visible = true
		hp = 100.0
		for f in 42:
			await get_tree().physics_frame
		_press_parry()
		for f in 30:
			await get_tree().physics_frame
		var nova_ok: bool = hp == 100.0 and boss["state"] == "stagger"
		print("WARDEN_NOVA hp=", hp, " boss=", boss["state"],
			" ", "OK" if nova_ok else "FAIL")
		if not nova_ok:
			fails += 1
		Engine.time_scale = 1.0
		# boss charge: crawling, but lifted clear of the ground
		enemies_active = true
		boss["state"] = "charging"
		boss["t"] = 0.0
		boss["charges_left"] = 1
		boss["charge_dir"] = Vector3(0, 0, 1)
		boss["body"].global_position = Vector3(-8, 0.05, -8)
		player.global_position = Vector3(-3.6, 0.05, -3.4)
		player.rotation.y = PI
		cam_yaw = 0.55
		cam_pitch = -0.30
		_update_camera(1.0)
		for f in 36:
			await get_tree().physics_frame
		var bpivot: Node3D = boss["pivot"]
		var charge_ok: bool = bpivot.position.y > 0.16 \
			and bpivot.rotation.x < 0.24 and bpivot.rotation.x > 0.05
		print("BOSS_CHARGE lift=", snappedf(bpivot.position.y, 0.01),
			" pitch=", snappedf(bpivot.rotation.x, 0.01), " ",
			"OK" if charge_ok else "FAIL")
		if not charge_ok:
			fails += 1
		await _shot("ninth_charge")
		enemies_active = false
		_damage_enemy(boss, 99, Vector3(0, 0, 1), 1.0, false)
	var win_ok: bool = phase == 3 and pages_got == 9 and game_over \
		and end_overlay != null and end_overlay.visible
	print("VICTORY phase=", phase, " pages=", pages_got,
		" ending=", end_overlay != null and end_overlay.visible,
		" ", "OK" if win_ok else "FAIL")
	if not win_ok:
		fails += 1
	# let the dummy wobble settle upright
	for f in 60:
		await get_tree().physics_frame
	await _shot("ninth_final")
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
