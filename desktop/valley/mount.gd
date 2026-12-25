extends Node3D
## A horse, an elephant or a unicorn: grazing, or carrying somebody.

const ART := "res://valley/art/"
const PACE := {horse = 13.5, unicorn = 19.0, elephant = 7.6}
const TURN := {horse = 2.6, unicorn = 3.0, elephant = 1.35}
# where the rider's feet would be: astride for a horse, standing in the howdah of an elephant
const SEAT := {horse = Vector3(0, 0.56, -0.05), unicorn = Vector3(0, 0.56, -0.05), elephant = Vector3(0, 2.74, -0.1)}

var land: Node3D
var kind := "horse"
var rider: Node3D
var home := Vector3.ZERO
var goal := Vector3.ZERO
var wait := 0.0
var speed := 0.0
var facing := 0.0
var lift := 0.0
var air := 0.0
var player: AnimationPlayer
var mesh: MeshInstance3D
var clip := ""
var near := false
var trampled := {}

func setup(kind_: String, land_: Node3D, at: Vector3) -> void:
	kind = kind_
	land = land_
	home = at
	goal = at
	position = at
	facing = fmod(at.x * 0.7 + at.z, TAU)
	var body: Node3D = load(ART + kind + ".glb").instantiate()
	add_child(body)
	player = body.find_children("*", "AnimationPlayer", true, false)[0]
	mesh = body.find_children("*", "MeshInstance3D", true, false)[0]
	for c in player.get_animation_list():
		player.get_animation(c).loop_mode = Animation.LOOP_LINEAR
	player.playback_default_blend_time = 0.25
	mesh.material_override = preload("res://valley/soldier.gd").paint_of(false)
	mesh.visibility_range_end = 300.0
	play("idle")

func carries_standing() -> bool:
	return kind == "elephant"

func play(name_: String, rate := 1.0) -> void:
	player.speed_scale = rate
	if name_ != clip:
		clip = name_
		player.play(name_)

func seat() -> Vector3:
	return position + Basis(Vector3.UP, facing) * SEAT[kind] + Vector3(0, 0.07 * sin(Time.get_ticks_msec() * 0.0125) * clampf(speed / 9.0, 0.0, 1.0), 0)

## Ridden: `ask` is where to go and how hard, from -1 to 1 for the turn and 0 to 1 for the pace.
func ridden(way: Vector2, haste: float, delta: float) -> void:
	var top: float = PACE[kind] * haste
	if way.length() > 0.1:
		var want := atan2(way.x, way.y)
		var off := wrapf(want - facing, -PI, PI)
		facing += clampf(off, -TURN[kind] * delta, TURN[kind] * delta)
		top *= clampf(1.15 - absf(off) * 0.45, 0.25, 1.0)
	else:
		top = 0.0
	speed = move_toward(speed, top, (9.0 if top > speed else 14.0) * delta)
	advance(delta)

func advance(delta: float) -> void:
	var before := position
	var on := position + Vector3(sin(facing), 0, cos(facing)) * speed * delta
	var to: Vector3 = land.clear(Vector3(before.x, land.floor_at(before.x, before.z), before.z), on, 1.0 if kind == "elephant" else 0.6)
	if lift > 0.0 or air > 0.0:
		lift = maxf(0.0, lift + air * delta)
		air = air - 16.0 * delta if lift > 0.0 else 0.0
	position = Vector3(to.x, to.y + lift, to.z)
	var made := Vector2(to.x - before.x, to.z - before.z).length() / maxf(delta, 0.0001)
	if made < speed * 0.5:
		speed = maxf(made, speed - 20.0 * delta)
	rotation = Vector3(0, facing, 0)
	var ahead := Vector3(sin(facing), 0, cos(facing)) * 1.1
	var rise: float = land.floor_at(position.x + ahead.x, position.z + ahead.z) - land.floor_at(position.x - ahead.x, position.z - ahead.z)
	rotate_object_local(Vector3.RIGHT, -clampf(atan2(rise, 2.2), -0.4, 0.4) * (0.4 if lift > 0.1 else 1.0))
	if speed < 0.3:
		play("idle")
	elif speed < (3.2 if kind != "elephant" else 2.6):
		play("walk", speed / (1.7 if kind != "elephant" else 2.3))
	else:
		play("gallop", speed / (13.0 if kind != "elephant" else 5.6) * (1.0 if kind != "unicorn" else 0.85))

func jump() -> void:
	if lift <= 0.0 and kind != "elephant":
		air = 6.6 if kind == "horse" else 9.6
		lift = 0.01

func graze(delta: float) -> void:
	wait -= delta
	if wait <= 0.0:
		wait = randf_range(4.0, 11.0)
		goal = home + Vector3(randf_range(-7, 7), 0, randf_range(-7, 7))
	var way := Vector2(goal.x - position.x, goal.z - position.z)
	if way.length() > 1.2:
		facing += clampf(wrapf(atan2(way.x, way.y) - facing, -PI, PI), -delta, delta)
		speed = move_toward(speed, 1.2, delta * 2)
	else:
		speed = move_toward(speed, 0.0, delta * 3)
	advance(delta)

func look_close(is_near: bool, seen: bool) -> void:
	if is_near != near:
		near = is_near
		mesh.material_override = preload("res://valley/soldier.gd").paint_of(near)
	if visible != seen:
		visible = seen
		if seen:
			player.play()
		else:
			player.pause()
