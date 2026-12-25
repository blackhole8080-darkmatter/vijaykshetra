extends Node3D
## One person: the player, a guard, or a raider. The game moves them; this draws them and keeps count
## of their health, their weapon and what they are doing.

const ART := "res://valley/art/"
const INK := preload("res://valley/ink.gdshader")
const CUT_LANDS := 0.30
const CUT_LASTS := 0.68

static var painted := {}

var land: Node3D
var kind := "guard"
var team := 0
var gunner := false
var is_player := false
var health := 100.0
var full := 100.0
var strength := 26.0
var pace := 5.0
var home := Vector3.ZERO
var goal := Vector3.ZERO
var post := ""
var following := false
var awake := true
var chosen := false
var foe: Node3D
var think := 0.0
var velocity := Vector3.ZERO
var facing := 0.0
var fallen := false
var gone := 0.0
var busy := 0.0
var landed := true
var reload := 0.0
var aiming := false
var mount: Node3D
var air := 0.0
var lift := 0.0
var flash := 0.0
var route: Array[Vector3] = []
# the next step on the way, kept for a moment because it is dear to work out
var step_to := Vector3.INF
var step_for := Vector3.INF
var step_age := 0.0
var smash := {}            # a building in the way that has to come down
var raids := false         # came to ruin what the player has built
var aim := {}

var body: Node3D
var player: AnimationPlayer
var mesh: MeshInstance3D
var weapon: MeshInstance3D
var sword: MeshInstance3D
var gun: MeshInstance3D
var clip := ""
var near := false
var ring: MeshInstance3D

func setup(kind_: String, land_: Node3D) -> void:
	kind = kind_
	land = land_
	body = load(ART + kind + ".glb").instantiate()
	add_child(body)
	player = body.find_children("*", "AnimationPlayer", true, false)[0]
	mesh = body.find_children("*", "MeshInstance3D", true, false)[0]
	for c in player.get_animation_list():
		player.get_animation(c).loop_mode = Animation.LOOP_LINEAR if c in ["idle", "walk", "run", "guard", "leap", "ride", "aim", "cheer"] else Animation.LOOP_NONE
	player.playback_default_blend_time = 0.14
	mesh.material_override = paint_of(false)
	mesh.visibility_range_end = 210.0
	gunner = kind in ["gunner", "raider_gunner"]
	var skeleton: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	var right := BoneAttachment3D.new()
	right.bone_name = "fore_r"
	skeleton.add_child(right)
	if kind == "hero" or not gunner:
		sword = held("talwar", right, Vector3(0, -0.285, 0.005), Vector3(82, 0, 0), 1.25 if kind == "chief" else 1.0)
	if kind == "hero" or gunner:
		gun = held("matchlock", right, Vector3(0, -0.285, 0.02), Vector3(-62, 0, 0), 1.0)
		gun.visible = gunner
	weapon = gun if gunner else sword
	if not gunner and kind != "hero":
		var left := BoneAttachment3D.new()
		left.bone_name = "fore_l"
		skeleton.add_child(left)
		held("shield_raider" if team == 1 else "shield", left, Vector3(0.055, -0.2, 0), Vector3(0, 0, -90), 1.0)
	if kind == "chief":
		scale = Vector3.ONE * 1.24
	play("idle")

func held(thing: String, on: Node3D, at: Vector3, turn: Vector3, size: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = land.mesh_of(thing)
	node.material_override = land.toon()
	node.position = at
	node.rotation_degrees = turn
	node.scale = Vector3.ONE * size
	node.visibility_range_end = 90.0
	on.add_child(node)
	return node

static func paint_of(inked: bool, line := 0.0021) -> ShaderMaterial:
	if not painted.has(inked):
		var m := ShaderMaterial.new()
		m.shader = preload("res://valley/toon.gdshader")
		m.set_shader_parameter("edge", 0.95)
		if inked:
			var ink := ShaderMaterial.new()
			ink.shader = INK
			ink.set_shader_parameter("line", line)
			m.next_pass = ink
		painted[inked] = m
	return painted[inked]

func play(name_: String, speed := 1.0, again := false) -> void:
	if name_ == clip and not again:
		player.speed_scale = speed
		return
	clip = name_
	player.speed_scale = speed
	if again:
		player.stop(true)
	player.play(name_)

func ready_to_act() -> bool:
	return busy <= 0.0 and not fallen

func cut() -> void:
	if not ready_to_act():
		return
	busy = CUT_LASTS
	landed = false
	aiming = false
	if mount and not mount.carries_standing():
		play("ride_cut", 1.05, true)
	else:
		play("cut", 1.42, true)

func shoot() -> void:
	busy = 0.42
	reload = 2.6 if not is_player else 1.7
	play("shoot", 1.1, true)

func hold(which: String) -> void:
	if kind != "hero":
		return
	sword.visible = which == "sword"
	gun.visible = which == "gun"
	weapon = gun if which == "gun" else sword

func struck(amount: float) -> void:
	health -= amount
	flash = 0.12
	if health <= 0.0:
		fallen = true
		aiming = false
		busy = 0.0
		if ring:
			ring.visible = false
		play("fall", 1.0, true)
	elif busy <= 0.0 and not mount and kind != "chief" and not is_player:
		busy = 0.26
		play("hurt", 1.3, true)

func muzzle() -> Vector3:
	return position + Vector3(0, 1.45 * scale.y, 0) + Vector3(sin(facing), 0, cos(facing)) * 1.05

## Choose the clip that fits what the body is doing.
func show_motion(delta: float) -> void:
	rotation.y = facing
	if fallen:
		return
	if busy <= 0.0:
		var speed := Vector2(velocity.x, velocity.z).length()
		if mount and not mount.carries_standing():
			play("aim" if aiming else "ride", 1.0 if speed < 8 else 1.25)
		elif lift > 0.15 and not mount:
			play("leap")
		elif aiming:
			play("aim")
		elif speed > 2.6 and not mount:
			play("run", speed / (5.0 * scale.y))
		elif speed > 0.25 and not mount:
			play("walk", speed / (1.55 * scale.y))
		elif foe or (is_player and weapon == sword and Time.get_ticks_msec() - last_fight < 4000):
			play("guard")
		else:
			play("idle")
	if flash > 0.0:
		flash -= delta

var last_fight := -99999

## A gun at the shoulder points where its owner looks, however the arm is bent.
func _process(_delta: float) -> void:
	if gun and gun.visible and near:
		if aiming or clip == "shoot":
			gun.global_basis = Basis(Vector3.UP, global_rotation.y).rotated(Basis(Vector3.UP, global_rotation.y).x, -pitch) * scale.y
		else:
			gun.rotation_degrees = Vector3(-62, 0, 0)
var pitch := 0.0

func look_close(is_near: bool, seen: bool) -> void:
	if is_near != near:
		near = is_near
		mesh.material_override = paint_of(near)
	if visible != seen:
		visible = seen
		if seen:
			player.play()
		else:
			player.pause()

func choose(on: bool) -> void:
	chosen = on
	if on and not ring:
		ring = MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.55
		torus.outer_radius = 0.68
		torus.rings = 24
		torus.ring_segments = 4
		ring.mesh = torus
		ring.position.y = 0.06
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color("#ffd35a")
		ring.material_override = m
		add_child(ring)
	if ring:
		ring.visible = on
