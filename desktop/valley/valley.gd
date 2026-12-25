extends Node3D
## Vijaykshetra, Jaladurga valley: an open piece of the world to walk, ride, fight and command in.
##
##   godot --path desktop res://valley/valley.tscn
##   godot --headless --path desktop res://valley/valley.tscn -- --self-test

const Land := preload("res://valley/land.gd")
const Soldier := preload("res://valley/soldier.gd")
const Mount := preload("res://valley/mount.gd")
const Hud := preload("res://valley/hud.gd")
const Works := preload("res://valley/works.gd")
const Sounds := preload("res://valley/noise.gd")

const RAIDERS := 1
const HOST := 22
const MOST_TROOPS := 40
const FIRST_RAID := 260.0
const RAID_EVERY := 190.0
const PRICE := {guard = 40, gunner = 60}
const SAVE := "user://valley.json"

var land: Node3D
var hud: Control
var noise: Node
var works: Node3D
var next_raid := FIRST_RAID
var building := ""          # what the pointer is about to put up
var build_turn := 0.0
var build_from := Vector3.INF
var hero: Node3D
var people: Array[Node3D] = []
var mounts: Array[Node3D] = []
var camera := Camera3D.new()
var sun := DirectionalLight3D.new()

var yaw := -PI / 2
var pitch := 0.16
var zoom := 1.0
var commanding := false
var eye := Vector3.ZERO
var eye_turn := 0.0
var eye_high := 46.0
var drag_from := Vector2.INF
var drag_to := Vector2.ZERO

var started := false
var over := ""
var gold := 100.0
var freed: Array[String] = []
var stage := "camps"       # camps, warning, host, won
var clock := 0.0
var keep_health := 100.0
var hero_rest := 0.0
var safe_until := 0.0      # nobody can touch a player who has just been carried home
var quality := 2
var slow_for := 0.0
var time := 0.0
var trampled := {}
var testing := false
var steady_from := 0       # taking hold of the pointer makes it jump; do not turn the view with that
var locked_once := false   # has the pointer ever been held? Some web pages never allow it
# what the player is asking for this tick; the tests fill it in by hand
var ask := {move = Vector2.ZERO, run = false, cut = false, aim = false, shoot = false, jump = false}

func _ready() -> void:
	randomize()
	_light()
	land = Land.new()
	add_child(land)
	land.build()
	works = Works.new()
	add_child(works)
	works.setup(self)
	noise = Sounds.new()
	add_child(noise)
	add_child(camera)
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.far = 1500.0
	camera.current = true
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	hud.game = self
	layer.add_child(hud)
	get_viewport().msaa_3d = Viewport.MSAA_2X
	begin(load_game())
	var args := OS.get_cmdline_user_args()
	if "--self-test" in args or "--shots" in args or "--measure" in args:
		testing = true
		var helper: Node = load("res://valley/try.gd").new()
		helper.game = self
		add_child(helper)

func _light() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var m := ShaderMaterial.new()
	m.shader = preload("res://valley/sky.gdshader")
	sun.rotation_degrees = Vector3(-30, -52, 0)
	m.set_shader_parameter("toward_sun", sun.basis.z)
	sky.sky_material = m
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#a69ad2")
	env.ambient_light_energy = 0.95
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color("#e8a487")
	env.fog_depth_begin = 90.0
	env.fog_depth_end = 900.0
	env.fog_depth_curve = 0.9
	env.fog_density = 0.78
	env.fog_sky_affect = 0.0
	world.environment = env
	add_child(world)
	sun.light_color = Color("#ffdcae")
	sun.light_energy = 0.62
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 95.0
	sun.directional_shadow_split_1 = 0.22
	sun.shadow_bias = 0.06
	add_child(sun)

# ---------------------------------------------------------------- a new game, a saved game

func begin(saved: Dictionary) -> void:
	for p in people + mounts:
		p.queue_free()
	people.clear()
	mounts.clear()
	freed.clear()
	freed.assign(saved.get("freed", []))
	works.clear_all()
	building = ""
	next_raid = FIRST_RAID
	for b in saved.get("works", []):
		if works.refuse(b[0], b[1], b[2], b[3]) == "":
			works.put_up(b[0], b[1], b[2], b[3], b[4])
	gold = saved.get("gold", 100.0)
	stage = "camps"
	over = ""
	keep_health = 100.0
	clock = 0.0
	commanding = false
	safe_until = 0.0
	Engine.time_scale = 1.0
	hero = enlist("hero", 0, Vector3(104, 0, 10))
	hero.is_player = true
	hero.facing = -PI / 2
	hero.hold("sword")
	yaw = -PI / 2
	for h in land.plan.herds:
		for i in int(h.n):
			var a := TAU * i / maxf(1.0, h.n)
			var m := Mount.new()
			add_child(m)
			m.setup(h.beast, land, Vector3(h.x + cos(a) * 4.0, 0, h.z + sin(a) * 4.0))
			m.position.y = land.floor_at(m.position.x, m.position.z)
			mounts.append(m)
	for i in int(saved.get("guards", 6)):
		join("guard", Vector3(109 + i % 3 * 1.8, 0, 6 + i / 3 * 1.8))
	for i in int(saved.get("gunners", 3)):
		join("gunner", Vector3(111 + i % 4 * 1.8, 0, 14 + i / 4 * 1.8))
	for band in land.plan.bands:
		var camp: Dictionary = land.place(band.camp)
		var flag: MeshInstance3D = land.banners[band.camp]
		flag.mesh = land.mesh_of("banner" if band.camp in freed else "banner_raider")
		if band.camp in freed:
			continue
		var crew: Array[String] = []
		for i in int(band.swords):
			crew.append("raider")
		for i in int(band.guns):
			crew.append("raider_gunner")
		if band.chief:
			crew.append("chief")
		for i in crew.size():
			var a := TAU * i / crew.size() + 0.3
			var r := 6.0 + 6.0 * (i % 3)
			var s := enlist(crew[i], RAIDERS, Vector3(camp.x + cos(a) * r, 0, camp.z + sin(a) * r))
			s.post = band.camp
	if freed.size() == 3:
		_warn()

func enlist(kind: String, team: int, at: Vector3) -> Node3D:
	var s := Soldier.new()
	add_child(s)
	s.team = team
	s.setup(kind, land)
	at = land.clear(at, at, 0.4)
	at.y = land.floor_at(at.x, at.z)
	s.position = at
	s.home = at
	s.goal = at
	s.facing = randf() * TAU
	var stats: Array = {hero = [130, 36, 5.4], guard = [95, 21, 5.6], gunner = [70, 27, 5.4], raider = [70, 13, 4.9], raider_gunner = [55, 15, 4.6], chief = [420, 26, 4.5]}[kind]
	s.health = stats[0]
	s.full = stats[0]
	s.strength = stats[1]
	s.pace = stats[2]
	s.think = randf() * 0.2
	s.reset_physics_interpolation()
	people.append(s)
	return s

func join(kind: String, at: Vector3) -> Node3D:
	var s := enlist(kind, 0, at)
	s.following = true
	return s

func troops() -> Array[Node3D]:
	return people.filter(func(p): return p.team == 0 and not p.is_player and not p.fallen)

func save_game() -> void:
	if testing:
		return
	var own := troops()
	var file := FileAccess.open(SAVE, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({works = works.all.map(func(b): return [b.kind, b.x, b.z, b.turn, b.health]), freed = freed, gold = gold, guards = own.filter(func(p): return p.kind == "guard").size(), gunners = own.filter(func(p): return p.kind == "gunner").size()}))

func load_game() -> Dictionary:
	if OS.get_cmdline_user_args().size() > 0 or not FileAccess.file_exists(SAVE):
		return {}
	var found: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if found is Dictionary and found.get("freed") is Array and found.freed.all(func(n): return n is String and not land.place(n).is_empty()):
		var built: Array = found.get("works", []) if found.get("works") is Array else []
		built = built.filter(func(b): return b is Array and b.size() == 5 and b[0] is String and works.kinds.has(b[0]) and b.slice(1).all(func(n): return n is float)).slice(0, Works.MOST)
		return {works = built, freed = found.freed, gold = clampf(float(found.get("gold", 100)), 0, 99999), guards = clampi(int(found.get("guards", 6)), 2, 30), gunners = clampi(int(found.get("gunners", 3)), 1, 20)}
	return {}

func start() -> void:
	started = true
	time = 0.0
	steady_from = Time.get_ticks_msec() + 400
	noise.play("horn", 0.5)
	if not testing:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# ---------------------------------------------------------------- the player's hands

func _unhandled_input(event: InputEvent) -> void:
	if testing:
		return
	if not started:
		if event is InputEventMouseButton and event.pressed or event is InputEventKey and event.pressed and event.keycode in [KEY_ENTER, KEY_SPACE]:
			start()
		return
	if event is InputEventMouseMotion:
		if commanding:
			if drag_from != Vector2.INF:
				drag_to = event.position
		elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or loose():
			if Time.get_ticks_msec() < steady_from or event.relative.length() > 260.0:
				return
			var slow := 0.55 if hero.aiming else 1.0
			yaw -= event.relative.x * 0.0032 * slow
			pitch = clampf(pitch + event.relative.y * 0.0026 * slow, -0.75, 1.1)
	elif event is InputEventMouseButton:
		_click(event)
	elif event is InputEventKey and event.pressed and not event.echo:
		_key(event.physical_keycode)

## Where a page will not hold the pointer, the mouse still turns the view, and its edges keep turning it.
func loose() -> bool:
	return OS.has_feature("web") and not locked_once and started

func _click(event: InputEventMouseButton) -> void:
	if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var by := 0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.88
		if commanding and building != "":
			build_turn += PI / 12 * (1 if by < 1.0 else -1)
		elif commanding:
			eye_high = clampf(eye_high * by, 18.0, 130.0)
		else:
			zoom = clampf(zoom * by, 0.6, 2.2)
	elif commanding and building != "":
		if event.button_index == MOUSE_BUTTON_LEFT:
			var at := ground_under(event.position)
			if event.pressed:
				build_from = at
			elif build_from != Vector3.INF:
				if at != Vector3.INF:
					construct(building, build_from, at, build_turn)
				build_from = Vector3.INF
				if not event.shift_pressed and building != "palisade":
					building = ""
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			building = ""
	elif commanding:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				drag_from = event.position
				drag_to = event.position
			elif drag_from != Vector2.INF:
				pick(Rect2(drag_from, Vector2.ZERO).expand(event.position), event.shift_pressed)
				drag_from = Vector2.INF
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			order(ground_under(event.position))
	elif event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not loose():
		steady_from = Time.get_ticks_msec() + 250
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if hero.aiming or hero.weapon == hero.gun:
			ask.shoot = true
		else:
			ask.cut = true

func _key(key: int) -> void:
	if commanding and key >= KEY_1 and key <= KEY_5:
		choose_building(works.kinds.keys()[key - KEY_1])
		return
	if commanding and key == KEY_X:
		pull_down(ground_under(get_viewport().get_mouse_position()))
		return
	match key:
		KEY_TAB: command(not commanding)
		KEY_ESCAPE:
			if hud.map_open: hud.map_open = false
			elif building != "": building = ""
			elif commanding: command(false)
			else: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		KEY_M: hud.map_open = not hud.map_open
		KEY_E: use()
		KEY_F: follow(not troops().any(func(p): return p.following))
		KEY_SPACE: ask.jump = true
		KEY_1: hero.hold("sword")
		KEY_2: hero.hold("gun")
		KEY_R: recruit("guard")
		KEY_T: recruit("gunner")
		KEY_G:
			if commanding:
				for p in troops(): p.choose(true)
		KEY_H: hud.help = not hud.help
		KEY_F3: hud.numbers = not hud.numbers
		KEY_O: set_quality((quality + 2) % 3)
		KEY_N:
			if over != "":
				begin({})
				save_game()

## Mount the nearest animal, or get down.
func use() -> void:
	if hero.fallen:
		return
	if hero.mount:
		var m: Node3D = hero.mount
		m.rider = null
		m.home = m.position
		m.goal = m.position
		m.speed = 0.0
		hero.mount = null
		var beside: Vector3 = m.position + Basis(Vector3.UP, m.facing) * Vector3(2.0 if m.kind == "elephant" else 1.3, 0, 0)
		hero.position = land.clear(m.position, beside, 0.4)
		hero.facing = m.facing
		hero.reset_physics_interpolation()
		return
	var best := near_mount()
	if best:
		hero.mount = best
		hero.aiming = false
		best.rider = hero

func near_mount() -> Node3D:
	var best: Node3D = null
	var least := 4.5
	for m in mounts:
		var d: float = m.position.distance_to(hero.position)
		if d < least and not m.rider:
			least = d
			best = m
	return best

func command(on: bool) -> void:
	commanding = on
	drag_from = Vector2.INF
	building = ""
	Engine.time_scale = 0.5 if on else 1.0
	if on:
		eye = hero.position
		eye_turn = yaw
		for p in troops():
			p.choose(true)
	else:
		for p in people:
			p.choose(false)
	steady_from = Time.get_ticks_msec() + 250
	if not testing:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED

func follow(on: bool) -> void:
	for p in troops():
		p.following = on
		p.goal = p.position
	hud.tell("Troops, with me!" if on else "Troops, hold here.")

func pick(box: Rect2, add: bool) -> void:
	var small := box.size.length() < 8.0
	var best: Node3D = null
	var least := 34.0
	for p in troops():
		if not add:
			p.choose(false)
		var at: Vector3 = p.position + Vector3.UP
		if camera.is_position_behind(at):
			continue
		var on := camera.unproject_position(at)
		if small and on.distance_to(box.position) < least:
			least = on.distance_to(box.position)
			best = p
		elif not small and box.has_point(on):
			p.choose(true)
	if best:
		best.choose(true)

func ground_under(at: Vector2) -> Vector3:
	var from := camera.project_ray_origin(at)
	var way := camera.project_ray_normal(at)
	var d := 0.0
	while d < 900.0:
		var p := from + way * d
		var gap: float = p.y - land.floor_at(p.x, p.z)
		if gap < 0.05:
			return p
		d += maxf(0.15, gap * 0.5)
	return Vector3.INF

## Send the chosen troops to a place, in ranks facing the way they march.
func order(to: Vector3) -> void:
	var chosen := troops().filter(func(p): return p.chosen)
	if to == Vector3.INF or chosen.is_empty():
		return
	var middle := Vector3.ZERO
	for p in chosen:
		middle += p.position / chosen.size()
	var way := Vector3(to.x - middle.x, 0, to.z - middle.z).normalized()
	var across := Vector3(-way.z, 0, way.x)
	chosen.sort_custom(func(a, b): return int(a.gunner) < int(b.gunner))
	for i in chosen.size():
		var file := i % 6
		var wide: int = mini(6, chosen.size() - i / 6 * 6)
		var p: Node3D = chosen[i]
		p.following = false
		p.foe = null
		p.goal = to + across * (file - (wide - 1) / 2.0) * 1.7 - way * (i / 6) * 1.9
		p.goal = land.clear(p.goal, p.goal, 0.8)
	puff(to + Vector3.UP * 0.3, Color("#ffd35a"), 0.9, 0.5)

func choose_building(kind: String) -> void:
	building = "" if building == kind else kind
	build_from = Vector3.INF
	drag_from = Vector2.INF

## Put up a building, or a line of wall. Returns how many went up.
func construct(kind: String, from: Vector3, to: Vector3, turn: float) -> int:
	var price: int = int(works.kinds[kind].price)
	var made := 0
	var why := ""
	for spot in works.line(kind, from, to, turn):
		why = works.refuse(kind, spot[0], spot[1], spot[2])
		if why == "" and gold < price:
			why = "Not enough gold: %d needed." % price
		if why == "" and people.any(func(p): return p.team == RAIDERS and not p.fallen and Vector2(p.position.x - spot[0], p.position.z - spot[1]).length() < 14.0):
			why = "Raiders are too near."
		if why != "":
			continue
		var b: Dictionary = works.put_up(kind, spot[0], spot[1], spot[2])
		gold -= price
		made += 1
		for p in people + mounts:
			p.position = land.clear(p.position, p.position, 0.45) if works.gap(b, p.position) < 0.5 and not b.boxes.is_empty() else p.position
		for i in 4:
			puff(b.node.position + Basis(Vector3.UP, b.turn) * Vector3(randf_range(-b.hx, b.hx), 0.4, randf_range(-b.hz, b.hz)), Color(0.85, 0.7, 0.55, 0.6), 0.9, 0.6)
	if made > 0:
		noise.play("thud", 0.6)
		next_raid = minf(next_raid, 150.0)
		save_game()
	elif why != "":
		hud.tell(why)
	return made

func pull_down(at: Vector3) -> void:
	if at == Vector3.INF:
		return
	var b: Dictionary = works.at_point(at)
	if not b.is_empty():
		var back: int = works.pull_down(b)
		gold += back
		hud.tell("Taken down. %d gold back." % back)
		save_game()

func recruit(kind: String) -> bool:
	var at := muster()
	if at == Vector3.INF:
		hud.tell("Raise troops at the fort, a village or a freed camp.")
	elif troops().size() + 2 > works.room():
		hud.tell("There is food for only %d. Build a farm to feed more." % works.room())
	elif gold < PRICE[kind]:
		hud.tell("Not enough gold: %d needed." % PRICE[kind])
	else:
		gold -= PRICE[kind]
		for i in 2:
			join(kind, land.clear(at, at + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3)), 0.5))
		noise.play("ready", 0.5)
		return true
	return false

## Where new troops gather: beside the hero, if somebody friendly lives there.
func muster() -> Vector3:
	var from := eye if commanding else hero.position
	for b in works.all:
		if b.kind == "barracks" and Vector2(b.x - from.x, b.z - from.z).length() < 45.0:
			return Vector3(b.x, 0, b.z) + Basis(Vector3.UP, b.turn) * Vector3(0, 0, 7.0)
	for p in land.plan.places:
		if p.kind in ["fort", "village"] or p.name in freed:
			if Vector2(p.x - hero.position.x, p.z - hero.position.z).length() < p.flat + 16:
				return hero.position
	return Vector3.INF

# ---------------------------------------------------------------- the world's turn

func _physics_process(delta: float) -> void:
	if testing or not started or hud.map_open:
		return
	if not commanding:
		var right := Input.get_axis("ui_left", "ui_right") + float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		var ahead := Input.get_axis("ui_down", "ui_up") + float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
		ask.move = Vector2(right, ahead).limit_length(1.0)
		ask.run = Input.is_physical_key_pressed(KEY_SHIFT)
		ask.aim = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and (loose() or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	else:
		ask.move = Vector2.ZERO
		ask.aim = false
	tick(delta)

func tick(delta: float) -> void:
	time += delta
	if over == "":
		gold += delta * (0.5 + 0.7 * freed.size() + works.earns())
	_hero(delta)
	for m in mounts:
		if not m.rider and m.position.distance_squared_to(hero.position) < 14400.0:
			m.graze(delta)
	var alive: Array[Node3D] = people.filter(func(p): return not p.fallen)
	for p in people:
		if p.fallen:
			_lie(p, delta)
		elif not p.is_player:
			_soldier(p, alive, delta)
	people = people.filter(func(p): return not p.is_queued_for_deletion())
	works.tick(delta)
	_story(delta)
	for q in ["cut", "shoot", "jump"]:
		ask[q] = false

func _lie(p: Node3D, delta: float) -> void:
	p.gone += delta
	if p.is_player:
		return
	if p.gone > 4.0:
		p.position.y -= delta * 0.25
	if p.gone > 8.0:
		p.queue_free()

func _hero(delta: float) -> void:
	var h := hero
	h.busy -= delta
	h.reload = maxf(0.0, h.reload - delta)
	if h.fallen:
		_lie(h, delta)
		h.show_motion(delta)
		if h.gone > 3.5 and over == "":
			_carry_home()
		return
	hero_rest += delta
	if hero_rest > 5.0:
		h.health = minf(h.full, h.health + 7.0 * delta)
	var ahead := Vector2(sin(yaw), cos(yaw))
	var way: Vector2 = ahead * ask.move.y + Vector2(-ahead.y, ahead.x) * ask.move.x
	h.aiming = ask.aim and h.busy <= 0.0 or (ask.aim and h.clip == "shoot")
	if h.aiming and h.weapon != h.gun:
		h.hold("gun")
	h.pitch = -pitch + 0.10
	if commanding:
		var close := _nearest(h, people, 2.4)
		if close:
			h.facing = atan2(close.position.x - h.position.x, close.position.z - h.position.z)
			ask.cut = true
	if h.mount:
		_riding(h, way, delta)
	else:
		_walking(h, way, delta)
	if ask.shoot and h.weapon == h.gun and h.reload <= 0.0 and h.busy <= 0.0:
		_hero_shoots()
	elif ask.cut and h.busy <= 0.0:
		h.last_fight = Time.get_ticks_msec()
		h.hold("sword")
		h.cut()
		noise.play("swing", 0.35)
	if not h.landed and h.busy < h.CUT_LASTS - h.CUT_LANDS:
		h.landed = true
		_sweep(h)
	h.show_motion(delta)

func _walking(h: Node3D, way: Vector2, delta: float) -> void:
	var top: float = h.pace * (1.0 if not ask.run else 1.42)
	if h.aiming:
		top = 2.0
	elif h.busy > 0.0:
		top *= 0.45
	var wade: float = land.floor_at(h.position.x, h.position.z)
	if wade < -0.3:
		top *= 0.55
	var want := Vector3(way.x, 0, way.y) * top
	h.velocity = h.velocity.move_toward(want, (30.0 if h.lift <= 0.0 else 8.0) * delta)
	if ask.jump and h.lift <= 0.0:
		h.air = 5.4
		h.lift = 0.01
	if h.lift > 0.0:
		h.lift = maxf(0.0, h.lift + h.air * delta)
		h.air -= 15.0 * delta
	var foot := Vector3(h.position.x, land.floor_at(h.position.x, h.position.z), h.position.z)
	var to: Vector3 = land.clear(foot, foot + h.velocity * delta, 0.38)
	h.position = to + Vector3.UP * h.lift
	if h.aiming:
		h.facing = lerp_angle(h.facing, yaw, 1.0 - exp(-18.0 * delta))
	elif way.length() > 0.1:
		h.facing = lerp_angle(h.facing, atan2(way.x, way.y), 1.0 - exp(-13.0 * delta))

func _riding(h: Node3D, way: Vector2, delta: float) -> void:
	var m: Node3D = h.mount
	if ask.jump:
		m.jump()
	m.ridden(way, 1.0 if ask.run else 0.62, delta)
	h.position = m.seat()
	h.velocity = Vector3(sin(m.facing), 0, cos(m.facing)) * m.speed
	if h.aiming or m.carries_standing():
		h.facing = lerp_angle(h.facing, yaw, 1.0 - exp(-14.0 * delta))
	else:
		h.facing = m.facing
	var weight: float = {elephant = 60.0, horse = 26.0, unicorn = 34.0}[m.kind]
	if m.speed > (3.0 if m.kind == "elephant" else 8.5) and m.lift < 0.8:
		for p in people:
			if p.team == RAIDERS and not p.fallen and time - trampled.get(p, -9.0) > 1.2:
				if (p.position - m.position - Vector3(sin(m.facing), 0, cos(m.facing)) * 1.2).length() < (2.1 if m.kind == "elephant" else 1.35):
					trampled[p] = time
					hurt(p, h, weight)
					noise.play("thud", 0.7)

func _hero_shoots() -> void:
	var h := hero
	h.shoot()
	h.last_fight = Time.get_ticks_msec()
	if not h.aiming:
		h.facing = yaw if not h.mount or h.mount.carries_standing() else h.facing
	var from := camera.global_position
	var way := -camera.global_basis.z
	var end := from + way * 120.0
	var best: Node3D = null
	var least := 120.0
	for p in people:
		if p.team != RAIDERS or p.fallen:
			continue
		var tall: float = p.scale.y
		var chest: Vector3 = p.position + Vector3.UP * 0.95 * tall
		var along := (chest - from).dot(way)
		if along < 1.0 or along > least:
			continue
		var off := from + way * along - chest
		if Vector2(off.x, off.z).length() < 0.42 * tall and absf(off.y) < 0.9 * tall and land.sees(from, chest):
			least = along
			best = p
	var gun_at: Vector3 = h.muzzle()
	if best:
		end = from + way * least
		var high: bool = end.y > best.position.y + 1.45 * best.scale.y
		hurt(best, h, 62.0 * (1.7 if high else 1.0))
	_shot_seen(gun_at, end, 1.0)

func _shot_seen(from: Vector3, to: Vector3, loud: float) -> void:
	noise.play("shot", loud, from.distance_to(camera.global_position))
	puff(from, Color(1.0, 0.86, 0.6), 0.28, 0.10)
	for i in 3:
		puff(from + (to - from).normalized() * (0.3 + i * 0.28) + Vector3(randf() - 0.5, randf() * 0.5, randf() - 0.5) * 0.16, Color(0.96, 0.92, 0.9, 0.6), 0.22 + i * 0.07, 0.5 + i * 0.15)
	streak(from, to)

## A cut reaches everyone in front of the blade.
func _sweep(h: Node3D) -> void:
	var reach := 2.7 if not h.mount else 3.6
	var ahead := Vector2(sin(h.facing), cos(h.facing))
	for p in people:
		if p.team == h.team or p.fallen:
			continue
		var d := Vector2(p.position.x - h.position.x, p.position.z - h.position.z)
		if d.length() < reach * maxf(1.0, p.scale.y * 0.95) and (h.mount or d.length() < 0.6 or d.normalized().dot(ahead) > 0.25):
			hurt(p, h, h.strength * (1.35 if h.mount else 1.0))
			noise.play("clash", 0.6)

func hurt(p: Node3D, by: Node3D, amount: float) -> void:
	if p.fallen or over != "" or (p.is_player and time < safe_until):
		return
	p.struck(amount)
	puff(p.position + Vector3.UP * 1.2 * p.scale.y, Color("#ffe6b0"), 0.35, 0.16)
	if not p.foe and by and not p.is_player:
		p.foe = by
	if p.is_player:
		hero_rest = 0.0
		hud.sting = 1.0
		if p.fallen:
			if p.mount:
				p.mount.rider = null
				p.mount = null
				p.position.y = land.floor_at(p.position.x, p.position.z)
			hud.tell("You have fallen. Your people carry you back to the fort.")
	elif p.fallen and p.team == RAIDERS:
		gold += 25 if p.kind == "chief" else 4

func _carry_home() -> void:
	hero.fallen = false
	safe_until = time + 5.0
	hero.gone = 0.0
	hero.health = hero.full
	hero.clip = ""
	hero.velocity = Vector3.ZERO
	hero.position = land.clear(Vector3(146, 0, 14), Vector3(146, 0, 14), 0.4)
	hero.reset_physics_interpolation()
	gold = maxf(0.0, gold - 20)

# ---------------------------------------------------------------- everyone else

func _nearest(s: Node3D, among: Array[Node3D], within: float) -> Node3D:
	var best: Node3D = null
	var least := within * within
	for p in among:
		if p.team != s.team and not p.fallen:
			var d: float = p.position.distance_squared_to(s.position)
			if d < least:
				least = d
				best = p
	return best

func _soldier(s: Node3D, alive: Array[Node3D], delta: float) -> void:
	s.busy -= delta
	s.reload = maxf(0.0, s.reload - delta)
	s.think -= delta
	if s.think <= 0.0:
		s.think = 0.2
		var far_off: bool = s.position.distance_squared_to(hero.position) > 28000.0
		s.awake = not far_off or s.team == 0 or s.post == "" or _nearest(s, alive, 60.0) != null
		if s.awake:
			if not s.foe or s.foe.fallen or randf() < 0.25:
				s.foe = _nearest(s, alive, 44.0 if s.gunner else 24.0)
			if s.foe and s.post != "" and Vector2(s.position.x - s.home.x, s.position.z - s.home.z).length() > 65.0:
				s.foe = null
			if s.foe and s.team == 0 and not s.following and s.position.distance_to(s.goal) > 26.0:
				s.foe = null
	if not s.awake:
		return
	s.step_age += delta
	if not works.all.is_empty():
		s.smash = {} if s.smash.is_empty() or s.smash.health <= 0.0 else s.smash
	var want := Vector3.ZERO
	s.aiming = false
	if s.foe and not s.foe.fallen:
		want = _fight(s)
	else:
		s.foe = null
		if s.raids:
			_choose_ruin(s)
		var to: Vector3 = s.goal
		var enough := 0.7
		if s.following:
			to = _beside_hero(s)
			enough = 1.4
		elif not s.route.is_empty():
			to = s.route[0]
			enough = 4.0
			if Vector2(to.x - s.position.x, to.z - s.position.z).length() < enough:
				s.route.pop_front()
		var d := Vector2(to.x - s.position.x, to.z - s.position.z).length()
		if not s.aim.is_empty() and works.gap(s.aim, s.position) < (12.0 if s.gunner else 1.5):
			_break(s, s.aim)
		elif d > enough:
			var next := _next(s, to)
			want = Vector3(next.x - s.position.x, 0, next.z - s.position.z).normalized() * s.pace * (1.0 if d > 4.0 or not s.following else 0.45)
			if s.following and d > 9.0:
				want *= 1.0 + minf(1.1, d * 0.02)
			if s.team == RAIDERS and s.post != "":
				want *= 0.45
	if not s.smash.is_empty() and works.gap(s.smash, s.position) < (10.0 if s.gunner else 1.3) and want != Vector3.ZERO:
		_break(s, s.smash)
		want = Vector3.ZERO
	_step(s, want, alive, delta)
	if not s.landed and s.busy < s.CUT_LASTS - s.CUT_LANDS:
		s.landed = true
		if s.foe and not s.foe.fallen and s.position.distance_to(s.foe.position) < 3.1 * s.scale.y + (1.6 if s.foe.mount else 0.0):
			hurt(s.foe, s, s.strength * randf_range(0.8, 1.2))
			noise.play("clash", 0.4, s.position.distance_to(camera.global_position))
		elif s.team == RAIDERS:
			var b: Dictionary = s.smash if not s.smash.is_empty() else s.aim
			if not b.is_empty() and works.gap(b, s.position) < 2.0:
				works.damage(b, s.strength)
				noise.play("thud", 0.5, s.position.distance_to(camera.global_position))
	s.show_motion(delta)

func _fight(s: Node3D) -> Vector3:
	var foe: Node3D = s.foe
	var gap := Vector3(foe.position.x - s.position.x, 0, foe.position.z - s.position.z)
	var d := gap.length()
	var way := gap.normalized()
	var reach := 34.0 if s.gunner else 2.0 * maxf(1.0, s.scale.y * 0.9) + (0.8 if foe.mount else 0.0)
	if d <= reach and (not s.gunner or land.sees(s.muzzle(), foe.position + Vector3.UP * 1.2)):
		s.facing = lerp_angle(s.facing, atan2(way.x, way.z), 0.3)
		if s.gunner:
			s.aiming = true
			s.pitch = atan2(foe.position.y - s.position.y, maxf(d, 1.0))
			if s.reload <= 0.0 and s.busy <= 0.0:
				s.shoot()
				s.reload = randf_range(2.6, 3.8)
				var hit := randf() < clampf(0.86 - d * 0.012, 0.3, 0.85) * (0.6 if foe.is_player and foe.velocity.length() > 5.0 else 1.0)
				var end: Vector3 = foe.position + Vector3.UP * 1.1
				if hit:
					hurt(foe, s, s.strength)
				else:
					end += Vector3(randf_range(-1.2, 1.2), randf_range(-0.4, 1.0), randf_range(-1.2, 1.2))
				_shot_seen(s.muzzle(), end, 0.7)
			if d < 7.0:
				return -way * s.pace * 0.4
		elif s.busy <= -0.35 - 0.5 * fposmod(s.get_instance_id() * 0.37, 1.0):
			s.cut()
		return Vector3.ZERO
	if s.busy > 0.0:
		return Vector3.ZERO
	var next := _next(s, foe.position)
	return Vector3(next.x - s.position.x, 0, next.z - s.position.z).normalized() * s.pace

## The next step toward a place. Asked again a few times a second, or when the place has moved.
func _next(s: Node3D, to: Vector3) -> Vector3:
	if works.all.is_empty():
		s.smash = {}
		return land.toward(s.position, to)
	if s.step_age > 0.4 or s.step_for.distance_squared_to(to) > 9.0 or Vector2(s.step_to.x - s.position.x, s.step_to.z - s.position.z).length_squared() < 0.8:
		var found: Dictionary = works.step(s.position, to, s.team)
		s.step_to = found.to
		s.smash = found.smash
		s.step_for = to
		s.step_age = randf() * 0.1
	return s.step_to

## Strike, or shoot, at something built.
func _break(s: Node3D, b: Dictionary) -> void:
	s.facing = lerp_angle(s.facing, atan2(b.x - s.position.x, b.z - s.position.z), 0.3)
	if s.gunner:
		s.aiming = true
		s.pitch = 0.0
		if s.reload <= 0.0 and s.busy <= 0.0:
			s.shoot()
			s.reload = 3.4
			_shot_seen(s.muzzle(), Vector3(b.x, b.y + 1.2, b.z), 0.7)
			works.damage(b, s.strength)
	elif s.busy <= -0.4:
		s.cut()

## A raider goes for the nearest thing the player has built, and for the fort when nothing is left.
func _choose_ruin(s: Node3D) -> void:
	if not s.aim.is_empty() and s.aim.health > 0.0:
		return
	s.aim = works.nearest(s.position, 2000.0)
	if s.aim.is_empty():
		s.goal = Vector3(176, 0, 18) + Vector3(s.get_instance_id() % 5, 0, s.get_instance_id() % 3) * 1.6
	else:
		s.goal = Vector3(s.aim.x, 0, s.aim.z)

## A follower's place: loose ranks behind the hero.
func _beside_hero(s: Node3D) -> Vector3:
	var i := 0
	for p in people:
		if p == s:
			break
		if p.team == 0 and p.following and not p.fallen:
			i += 1
	var back := Vector3(-sin(hero.facing), 0, -cos(hero.facing))
	var across := Vector3(back.z, 0, -back.x)
	return hero.position + back * (3.4 + (i / 5) * 2.0) + across * (i % 5 - 2) * 1.8

func _step(s: Node3D, want: Vector3, alive: Array[Node3D], delta: float) -> void:
	var push := Vector3.ZERO
	for p in alive:
		if p == s or absf(p.position.x - s.position.x) > 1.0 or absf(p.position.z - s.position.z) > 1.0:
			continue
		var d := Vector3(s.position.x - p.position.x, 0, s.position.z - p.position.z)
		push += d.normalized() * (1.0 - minf(1.0, d.length())) * 3.2 if d.length() > 0.01 else Vector3(randf() - 0.5, 0, randf() - 0.5)
	# held up by a wall: go round it for a while
	if s.get_meta("round", 0.0) > 0.0:
		s.set_meta("round", s.get_meta("round") - delta)
		want = want.rotated(Vector3.UP, s.get_meta("turn", 1.2))
	s.velocity = s.velocity.move_toward(want, 22.0 * delta)
	var on: Vector3 = s.velocity + push
	if on.length_squared() < 0.002:
		return
	var before: Vector3 = s.position
	s.position = land.clear(before, before + on * delta, 0.36, s.team == RAIDERS)
	if want.length() > 1.0:
		s.facing = lerp_angle(s.facing, atan2(want.x, want.z), 1.0 - exp(-9.0 * delta))
		var made := Vector2(s.position.x - before.x, s.position.z - before.z).length()
		var stuck: float = s.get_meta("stuck", 0.0) + delta if made < want.length() * delta * 0.3 else 0.0
		if stuck > 0.5:
			s.set_meta("round", randf_range(0.7, 1.6))
			s.set_meta("turn", 1.35 if randf() < 0.5 else -1.35)
			stuck = 0.0
		s.set_meta("stuck", stuck)

# ---------------------------------------------------------------- what the day is about

func _story(delta: float) -> void:
	match stage:
		"camps":
			for band in land.plan.bands:
				if band.camp in freed:
					continue
				if not people.any(func(p): return p.post == band.camp and not p.fallen):
					_free(band.camp)
			if stage == "camps":
				next_raid -= delta
				if next_raid <= 0.0:
					next_raid = RAID_EVERY
					raid()
				_keep(delta)
		"warning":
			clock -= delta
			if clock <= 0.0:
				_march()
		"host":
			var left := people.filter(func(p): return p.team == RAIDERS and not p.fallen)
			_keep(delta)
			if over == "" and left.is_empty():
				_end("won")

## Raiders left alone beside the keep pull it apart; left in peace it is mended.
func _keep(delta: float) -> void:
	var there := people.filter(func(p): return p.team == RAIDERS and not p.fallen and p.post == "" and (not p.foe or p.foe.position.distance_to(p.position) > 12.0) and Vector2(p.position.x - 184, p.position.z - 4).length() < 22.0).size()
	keep_health = clampf(keep_health + (0.25 if there == 0 and stage == "camps" else -there * 0.11) * delta, 0.0, 100.0)
	if keep_health <= 0.0:
		_end("lost")

## A band sets out from a camp that is still held.
func raid() -> void:
	var held: Array = land.plan.bands.filter(func(b): return not b.camp in freed)
	if held.is_empty() or people.filter(func(p): return p.raids and not p.fallen).size() > 8:
		return
	var from: Dictionary = held.pick_random()
	var ring: Dictionary = land.plan.rings.filter(func(r): return r.name == from.camp)[0]
	var out := Vector3(ring.gates[0][0] - ring.x, 0, ring.gates[0][1] - ring.z).normalized()
	for i in 4 + 2 * freed.size():
		var s := enlist("raider_gunner" if i % 4 == 3 else "raider", RAIDERS, Vector3(ring.gates[0][0], 0, ring.gates[0][1]) + out * (5.0 + i * 1.6) + Vector3(-out.z, 0, out.x) * (i % 2 * 2 - 1))
		s.raids = true
	noise.play("horn", 0.6)
	hud.tell("A raid has left %s!" % from.camp, 6.0)

func _free(camp: String) -> void:
	freed.append(camp)
	gold += 60
	land.banners[camp].mesh = land.mesh_of("banner")
	noise.play("horn", 0.7)
	var p: Dictionary = land.place(camp)
	for i in 3:
		if troops().size() < MOST_TROOPS:
			join("guard" if i < 2 else "gunner", Vector3(p.x + 3 + i, 0, p.z + 3))
	hud.tell("%s is free. Three of its captives join you, and 60 gold." % camp, 6.0)
	save_game()
	if freed.size() == 3:
		_warn()

func _warn() -> void:
	stage = "warning"
	clock = 75.0
	hud.tell("The raiders are gathering for one last march on Jaladurga. Get back and hold the fort!", 8.0)

func _march() -> void:
	stage = "host"
	noise.play("horn", 0.9)
	hud.tell("The last host is on the south road!", 6.0)
	for i in HOST:
		var kind := "chief" if i == 0 else "raider_gunner" if i % 4 == 3 else "raider"
		var s := enlist(kind, RAIDERS, Vector3(254 + (i % 5) * 2.2, 0, 168 + (i / 5) * 2.4))
		s.route.assign([Vector3(200, 0, 122), Vector3(171, 0, 92), Vector3(170, 0, 68), Vector3(170, 0, 50)])
		s.goal = Vector3(172 + (i % 6) * 2.0, 0, 14 + (i / 6) * 2.0)
		s.home = s.goal

func _end(how: String) -> void:
	building = ""
	over = how
	stage = how
	Engine.time_scale = 1.0
	noise.play("horn", 1.0)
	for p in troops():
		if how == "won":
			p.play("cheer")
	if how == "won":
		freed.clear()
		save_game()

# ---------------------------------------------------------------- what is seen

func puff(at: Vector3, colour: Color, size: float, seconds: float) -> void:
	var node := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radial_segments = 8
	ball.rings = 4
	ball.radius = 0.5
	ball.height = 1.0
	node.mesh = ball
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = colour
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(node)
	node.position = at
	node.scale = Vector3.ONE * size * 0.4
	var t := node.create_tween().set_parallel()
	t.tween_property(node, "scale", Vector3.ONE * size * 1.6, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	t.tween_property(m, "albedo_color:a", 0.0, seconds)
	t.chain().tween_callback(node.queue_free)

func streak(from: Vector3, to: Vector3) -> void:
	if from.distance_to(to) < 0.5:
		return
	var node := MeshInstance3D.new()
	var bar := BoxMesh.new()
	bar.size = Vector3(0.022, 0.022, from.distance_to(to))
	node.mesh = bar
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.92, 0.7, 0.8)
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(node)
	node.look_at_from_position((from + to) / 2, to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	var t := node.create_tween()
	t.tween_property(m, "albedo_color:a", 0.0, 0.14)
	t.tween_callback(node.queue_free)

func set_quality(q: int) -> void:
	quality = q
	get_viewport().scaling_3d_scale = [0.6, 0.8, 1.0][q]
	sun.shadow_enabled = q > 0
	get_viewport().msaa_3d = Viewport.MSAA_2X if q == 2 else Viewport.MSAA_DISABLED
	sun.directional_shadow_max_distance = 95.0 if q == 2 else 60.0
	hud.tell("Picture: %s" % ["light", "medium", "full"][q])

func _process(delta: float) -> void:
	for p in people:
		var d: float = p.position.distance_to(camera.global_position)
		p.look_close(d < 32.0, d < 215.0)
	for m in mounts:
		var d: float = m.position.distance_to(camera.global_position)
		m.look_close(d < 36.0, d < 300.0)
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		locked_once = true
	elif loose() and not commanding and not hud.map_open:
		var at := get_viewport().get_mouse_position() / get_viewport().get_visible_rect().size
		yaw -= (smoothstep(0.86, 1.0, at.x) - smoothstep(0.14, 0.0, at.x)) * delta * 2.4
	if commanding and not testing:
		var move := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S)))
		eye_turn += (float(Input.is_physical_key_pressed(KEY_Q)) - float(Input.is_physical_key_pressed(KEY_E))) * delta * 2.4
		eye += (Vector3(sin(eye_turn), 0, cos(eye_turn)) * move.y + Vector3(-cos(eye_turn), 0, sin(eye_turn)) * move.x) * eye_high * delta * 2.2
		eye = eye.clamp(Vector3(-560, -10, -560), Vector3(560, 100, 560))
	if building != "" and commanding:
		var at := ground_under(get_viewport().get_mouse_position())
		works.show_ghosts(building, [] if at == Vector3.INF else works.line(building, build_from if build_from != Vector3.INF else at, at, build_turn))
	elif not works.ghosts.is_empty() and works.ghosts[0].visible:
		works.show_ghosts("", [])
	look(delta)
	hud.queue_redraw()
	if started and not testing and quality > 0 and time > 4.0:
		# a laptop that cannot keep up gets a lighter picture by itself
		slow_for = slow_for + delta if Engine.get_frames_per_second() < 28 else 0.0
		if slow_for > 4.0:
			slow_for = 0.0
			set_quality(quality - 1)

func look(delta: float) -> void:
	if commanding:
		var way := Vector3(sin(eye_turn), 0, cos(eye_turn))
		eye.y = lerpf(eye.y, land.height(eye.x, eye.z), 1.0 - exp(-6.0 * delta))
		camera.fov = 48.0
		camera.look_at_from_position(eye + Vector3.UP * eye_high - way * eye_high * 0.72, eye, Vector3.UP)
		return
	var at: Vector3 = hero.get_global_transform_interpolated().origin if hero.is_inside_tree() else hero.position
	var back := 4.4
	var high := 1.62
	if hero.mount:
		back = {elephant = 9.5, horse = 6.6, unicorn = 6.8}[hero.mount.kind]
		high = 1.7
	back *= zoom
	var side := 0.35
	if hero.aiming:
		back = 2.3 if not hero.mount or not hero.mount.carries_standing() else 3.2
		side = 0.72
	var fast: float = hero.velocity.length()
	camera.fov = lerpf(camera.fov, 48.0 if hero.aiming else 62.0 + minf(fast, 20.0) * 0.55, 1.0 - exp(-8.0 * delta))
	var turn := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var pivot := at + Vector3.UP * high + turn * Vector3(-side, 0, 0)
	var way := turn * Vector3(0, 0, -1)
	var far := back
	for i in range(1, 13):
		var p := pivot + way * back * i / 12.0
		if land.walled(p) or p.y < land.height(p.x, p.z) + 0.25:
			far = maxf(0.7, back * (i - 1) / 12.0)
			break
	hero.visible = far > 1.1
	camera.look_at_from_position(pivot + way * far, pivot - way * 10.0, Vector3.UP)
