extends Node
## Plays the valley without a person: checks its rules, takes pictures, and measures its weight.
##
##   godot --headless --path desktop res://valley/valley.tscn -- --self-test
##   godot --path desktop res://valley/valley.tscn -- --shots /tmp/shots

const STEP := 1.0 / 30.0

var game: Node3D
var passed := 0
var failed := 0

func _ready() -> void:
	go.call_deferred()

func go() -> void:
	var args := OS.get_cmdline_user_args()
	game.started = true
	if "--shots" in args:
		await shots(args[args.find("--shots") + 1])
	else:
		# the long marches can be run beside the rest: --self-test rules, marches or battles
		var which: String = "" if args[-1] == "--self-test" else args[-1]
		for part in ["rules", "marches", "battles", "works"]:
			if which in ["", part]:
				call(part)
		print("%d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed else 0)

func check(what: String, good: bool, seen: Variant = "") -> void:
	if good:
		passed += 1
	else:
		failed += 1
	print("%s  %s%s" % ["PASS" if good else "FAIL", what, "" if good else "   saw %s" % [seen]])

func run(seconds: float, until := Callable()) -> float:
	var t := 0.0
	while t < seconds:
		game.tick(STEP)
		t += STEP
		if until.is_valid() and until.call():
			break
	return t

func fresh() -> void:
	game.begin({})
	game.next_raid = INF
	game.ask = {move = Vector2.ZERO, run = false, cut = false, aim = false, shoot = false, jump = false}

func put(who: Node3D, x: float, z: float) -> void:
	who.position = Vector3(x, game.land.floor_at(x, z), z)
	who.home = who.position
	who.goal = who.position

func only(keep: Array) -> void:
	for p in game.people.duplicate():
		if p != game.hero and p not in keep:
			game.people.erase(p)
			p.queue_free()

func land_next(p: Node3D) -> Vector3:
	return game.land.toward(p.position, p.goal)

func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func rules() -> void:
	var h: Node3D
	fresh()
	h = game.hero
	check("the company starts with nine", game.troops().size() == 9, game.troops().size())
	check("three camps are held", game.people.filter(func(p): return p.team == 1).size() > 20)

	var from: Vector3 = h.position
	game.ask.move = Vector2(0, 1)
	run(2.0)
	check("walking goes where the camera looks (west)", h.position.x < from.x - 7.0 and absf(h.position.z - from.z) < 3.0, h.position - from)
	game.ask.move = Vector2(1, 0)
	from = h.position
	run(1.0)
	check("right is right (north, when facing west)", h.position.z < from.z - 3.0, h.position - from)

	fresh()
	h = game.hero
	put(h, 212, 4)
	game.yaw = PI / 2 * -1
	game.ask.move = Vector2(0, 1)
	game.ask.run = true
	put(h, 236, 24)
	run(6.0)
	check("a fort wall stops you", h.position.x > 219.0, h.position)

	fresh()
	h = game.hero
	put(h, 0, 90)
	h.position.x = game.land.river_x(90)
	h.position.y = game.land.floor_at(h.position.x, 90)
	check("the river is lower than its banks", game.land.floor_at(h.position.x, 90) < -0.3, h.position.y)

	fresh()
	h = game.hero
	var horse: Node3D = game.mounts.filter(func(m): return m.kind == "horse")[0]
	put(h, horse.position.x + 1.5, horse.position.z)
	game.use()
	check("E mounts the horse", h.mount == horse)
	put(horse, 100, 60)
	from = horse.position
	game.yaw = 0.0
	horse.facing = 0.0
	game.ask.move = Vector2(0, 1)
	game.ask.run = true
	run(3.0)
	check("a horse is faster than running", flat(h.position, from) > 21.0, flat(h.position, from))
	game.use()
	check("E gets down again", h.mount == null and horse.rider == null)

	for kind in ["raider", "raider_gunner"]:
		fresh()
		h = game.hero
		only([])
		put(h, 300, 40)
		h.facing = PI / 2
		game.yaw = PI / 2
		var foe: Node3D = game.enlist(kind, 1, Vector3(302, 0, 40))
		game.ask.cut = true
		run(0.6)
		check("a cut hurts a %s in front" % kind, foe.health < foe.full, foe.health)

	fresh()
	h = game.hero
	only([])
	put(h, 300, 40)
	h.facing = -PI / 2
	var behind: Node3D = game.enlist("raider", 1, Vector3(302, 0, 40))
	game.ask.cut = true
	run(0.3)
	check("a cut misses a man behind", behind.health == behind.full, behind.health)

	fresh()
	h = game.hero
	only([])
	put(h, 300, 40)
	var far: Node3D = game.enlist("raider", 1, Vector3(325, 0, 40))
	game.yaw = PI / 2
	game.pitch = 0.0
	game.ask.aim = true
	run(0.4)
	# aim the camera at the chest, as a player would
	for i in 4:
		game.look(1.0)
		var to: Vector3 = (far.position + Vector3.UP * 0.95 - game.camera.global_position).normalized()
		game.yaw = atan2(to.x, to.z)
		game.pitch = asin(-to.y)
	game.look(1.0)
	game.ask.shoot = true
	run(STEP)
	check("the gun hits what the cross is on", far.health < far.full, far.health)
	check("the gun has to be loaded again", h.reload > 1.0, h.reload)

	fresh()
	h = game.hero
	put(h, 146, 14)
	game.gold = 100.0
	check("40 gold raises two swords at the fort", game.recruit("guard") and game.troops().size() == 11 and is_equal_approx(game.gold, 60.0))
	put(h, 60, -150)
	check("nobody can be raised in the wild", not game.recruit("guard"))

	fresh()
	for p in game.people:
		if p.post == "Naga camp":
			p.struck(9999)
	run(0.1)
	check("a camp whose band is beaten is free", game.freed == ["Naga camp"], game.freed)
	check("its captives join", game.troops().size() == 12, game.troops().size())

	fresh()
	var began := Time.get_ticks_usec()
	run(10.0)
	print("rules take %.2f ms a tick with %d people" % [(Time.get_ticks_usec() - began) / 1000.0 / (10.0 / STEP), game.people.size()])

func marches() -> void:
	# whoever is told to go somewhere gets there: from the fort over the bridge to each camp's middle
	for band in game.land.plan.bands:
		fresh()
		var mine: Array = game.troops()
		only(mine)
		game.stage = "quiet"   # or the last host sets out, with the camps empty, and meets them on the road
		var camp: Dictionary = game.land.place(band.camp)
		for p in mine:
			p.choose(true)
		game.order(Vector3(camp.x, 0, camp.z))
		var took := run(260.0, func(): return mine.all(func(p): return flat(p.position, Vector3(camp.x, 0, camp.z)) < 14.0))
		var there := mine.filter(func(p): return flat(p.position, Vector3(camp.x, 0, camp.z)) < 14.0).size()
		check("troops sent to %s arrive (%d s)" % [band.camp, took], there == mine.size(), mine.filter(func(p): return flat(p.position, Vector3(camp.x, 0, camp.z)) >= 14.0).map(func(p): return [p.position, p.goal, land_next(p)]))

func works() -> void:
	var w: Node3D = game.works
	fresh()
	only([])
	game.gold = 1000.0
	check("a farm costs what Kosika says", game.construct("farm", Vector3(60, 0, 60), Vector3(60, 0, 60), 0.0) == 1 and is_equal_approx(game.gold, 955.0), game.gold)
	check("a farm feeds five more", w.room() == 19, w.room())
	var before: float = game.gold
	run(10.0)
	check("a farm earns", game.gold - before > 8.0, game.gold - before)
	for bad in [["in the river", 14, 90], ["on another building", 62, 62], ["in the wild", 60, -200], ["on a hut", 200, -24], ["in a fort gate", 113, 10]]:
		check("nothing can be built %s" % bad[0], w.refuse("lookout", bad[1], bad[2], 0.0) != "")
	check("a drag makes a line of wall", game.construct("palisade", Vector3(60, 0, 80), Vector3(107, 0, 80), 0.0) == 5, w.count("palisade"))

	# a square of wall with one gate: ours go in by the gate, raiders have to break in
	for who in ["guard", "raider"]:
		fresh()
		only([])
		game.gold = 1000.0
		put(game.hero, 184, -200)
		_square(80, 80)
		var s: Node3D = game.enlist(who, 0 if who == "guard" else 1, Vector3(80, 0, 112))
		s.goal = Vector3(80, 0, 80)
		var full: int = w.all.size()
		var t := run(90.0, func(): return flat(s.position, s.goal) < 2.0)
		if who == "guard":
			check("a guard walks round to the gate (%d s)" % t, t < 40.0 and w.all.size() == full, s.position)
		else:
			check("a raider breaks the wall and gets in (%d s)" % t, t < 89.0 and w.all.size() == full - 1, [s.position, w.all.size(), full])

	fresh()
	only([])
	game.gold = 1000.0
	put(game.hero, 184, -200)
	game.construct("lookout", Vector3(80, 0, 80), Vector3(80, 0, 80), 0.0)
	var raider: Node3D = game.enlist("raider", 1, Vector3(80, 0, 105))
	run(20.0, func(): return raider.fallen)
	check("a watchtower shoots a raider down", raider.fallen, raider.health)

	for band in game.land.plan.bands:
		fresh()
		only([])
		game.gold = 1000.0
		put(game.hero, 184, -200)
		game.freed.assign(game.land.plan.bands.filter(func(b): return b.camp != band.camp).map(func(b): return b.camp))
		game.construct("farm", Vector3(60, 0, 60), Vector3(60, 0, 60), 0.0)
		game.stage = "raid only"
		game.raid()
		var t := run(200.0, func(): return w.all.is_empty())
		check("a raid from %s finds the farm and ruins it (%d s)" % [band.camp, t], w.all.is_empty(), game.people.filter(func(p): return p.raids).map(func(p): return p.position))

	fresh()
	game.gold = 1000.0
	game.construct("barracks", Vector3(80, 0, 80), Vector3(80, 0, 80), 0.4)
	var kept: Array = w.all.map(func(b): return [b.kind, b.x, b.z, b.turn, 200.0])
	game.begin({works = kept, freed = []})
	check("buildings come back with a saved game", w.count("barracks") == 1 and w.all[0].health == 200.0, w.all.size())
	put(game.hero, 80, 95)
	check("the barracks raises troops", game.muster() != Vector3.INF)
	fresh()
	only([])
	game.gold = 1000.0
	put(game.hero, 184, -200)
	game.command(true)
	game.eye = Vector3(80, 0, 84)
	game.eye_high = 60.0
	run(2.0)
	game.look(5.0)
	game._key(KEY_1)
	for step in [[true, Vector2(-160, -40)], [false, Vector2(160, -40)]]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = step[0]
		e.position = game.get_viewport().get_visible_rect().size / 2 + step[1]
		game._click(e)
	check("dragging the mouse over the ground builds a wall", w.count("palisade") >= 3, w.count("palisade"))
	game.command(false)

	# the dearest moment: a whole ring of walls, a big raid, and everybody asking the way
	fresh()
	game.gold = 9000.0
	w.ways.clear()
	var began := Time.get_ticks_usec()
	_square(80, 80)
	print("the first walls take %.0f ms" % ((Time.get_ticks_usec() - began) / 1000.0))
	game.construct("farm", Vector3(80, 0, 80), Vector3(80, 0, 80), 0.0)
	game.freed.assign(["Vyaghra camp", "Naga camp"])
	game.raid()
	game.raid()
	began = Time.get_ticks_usec()
	run(20.0)
	print("a raid on a walled farm takes %.2f ms a tick with %d people" % [(Time.get_ticks_usec() - began) / 1000.0 / (20.0 / STEP), game.people.size()])
	fresh()
	check("a new game starts with none", w.all.is_empty() and w.room() == 14)

func _square(x: float, z: float) -> void:
	for q in [[-14, -14, 14, -14], [14, -14, 14, 14], [-14, 14, 14, 14]]:
		game.construct("palisade", Vector3(x + q[0], 0, z + q[1]), Vector3(x + q[2], 0, z + q[3]), 0.0)
	game.construct("palisade", Vector3(x - 14, 0, z - 14), Vector3(x - 14, 0, z - 4.7), 0.0)
	game.construct("stake_gate", Vector3(x - 14, 0, z), Vector3(x - 14, 0, z), PI / 2)
	game.construct("palisade", Vector3(x - 14, 0, z + 4.7), Vector3(x - 14, 0, z + 14), 0.0)

func battles() -> void:
	# the first company can win every camp when it is led there, and none is a walk-over
	for band in game.land.plan.bands:
		fresh()
		var h: Node3D = game.hero
		var camp: Dictionary = game.land.place(band.camp)
		put(h, camp.x, camp.z + 24)
		for p in game.troops():
			put(p, camp.x + randf_range(-6, 6), camp.z + 27)
		game.commanding = true
		var t := run(150.0, func(): return band.camp in game.freed or h.fallen)
		var lost: int = 9 - game.troops().size() + (3 if band.camp in game.freed else 0)
		print("      %s: %s in %d s, %d of 9 lost, hero at %d" % [band.camp, "won" if band.camp in game.freed else "not won", t, lost, h.health])
		if not band.chief:
			check("%s can be won with the first company" % band.camp, band.camp in game.freed)
	game.begin({freed = ["Vyaghra camp", "Naga camp", "Gridhra camp"], guards = 18, gunners = 8})
	check("with three camps free the last march begins", game.stage == "warning", game.stage)
	put(game.hero, 170, 34)
	game.commanding = true
	game.clock = 0.0
	game.follow(false)
	for p in game.troops():
		put(p, randf_range(158, 182), randf_range(24, 38))
	var host_near := run(150.0, func(): return game.over != "" or game.people.any(func(p): return p.team == 1 and not p.fallen and flat(p.position, Vector3(170, 0, 40)) < 16.0))
	check("the host reaches the fort (%d s)" % host_near, host_near < 149.0, game.stage)
	run(240.0, func(): return game.over != "")
	check("a full company wins the battle", game.over == "won", [game.over, game.keep_health, game.people.filter(func(p): return p.team == 1 and not p.fallen).map(func(p): return [p.kind, p.position, p.goal, p.route, p.foe.position if p.foe else null, land_next(p)])])

	game.begin({freed = ["Vyaghra camp", "Naga camp", "Gridhra camp"], guards = 2, gunners = 1})
	put(game.hero, -400, -400)
	game.clock = 0.0
	run(330.0, func(): return game.over != "")
	check("an empty fort falls", game.over == "lost", [game.over, game.keep_health])

func shot(to: String, name_: String) -> void:
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [to, name_], 0.92)
	print("%s: %d draws, %dk triangles" % [name_, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000])

func view(x: float, z: float, yaw: float, pitch := 0.12, zoom := 1.0) -> void:
	put(game.hero, x, z)
	game.yaw = yaw
	game.pitch = pitch
	game.zoom = zoom
	game.hero.facing = yaw
	game.hero.velocity = Vector3.ZERO

func shots(to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to)
	fresh()
	game.started = false
	await shot(to, "00-title")
	game.started = true
	run(1.0)
	await shot(to, "01-start")
	game.hero.facing = game.yaw + PI * 0.85
	game.pitch = 0.0
	game.zoom = 0.6
	game.yaw = PI / 2 + 0.5
	game.hero.show_motion(0.01)
	await shot(to, "02-face")
	view(70, 10, -PI / 2)
	run(1.5)
	await shot(to, "03-bridge")
	for kind in ["horse", "elephant", "unicorn"]:
		fresh()
		var m: Node3D = game.mounts.filter(func(b): return b.kind == kind)[0]
		put(game.hero, m.position.x + 1.5, m.position.z)
		game.use()
		put(m, 90, 70)
		game.yaw = 0.3
		m.facing = 0.3
		game.ask.move = Vector2(0, 1)
		game.ask.run = true
		run(1.2)
		game.yaw += 0.9 if kind != "elephant" else 2.4
		await shot(to, "04-" + kind)
	fresh()
	game.gold = 2000.0
	_square(80, 80)
	game.construct("farm", Vector3(80, 0, 86), Vector3(80, 0, 86), 0.0)
	game.construct("lookout", Vector3(88, 0, 72), Vector3(88, 0, 72), 0.0)
	game.construct("barracks", Vector3(76, 0, 73), Vector3(76, 0, 73), 0.0)
	view(47, 90, atan2(33, -12), 0.16, 1.5)
	run(0.6)
	await shot(to, "10-works")
	for i in 6:
		var r: Node3D = game.enlist("raider", 1, Vector3(78 + i * 2.4, 0, 100 + i % 2 * 2))
		r.raids = true
	view(60, 116, atan2(24, -21), 0.12, 0.8)
	run(5.0)
	await shot(to, "12-raid")
	game.command(true)
	game.eye = Vector3(80, 0, 84)
	game.eye_high = 34.0
	game.building = "palisade"
	await shot(to, "11-build")
	game.command(false)
	view(-381, -262, PI - 0.4)
	for p in game.troops():
		put(p, -381 + randf_range(-5, 5), -266 + randf_range(-3, 3))
	run(2.4)
	await shot(to, "05-fight")
	game.hero.hold("gun")
	game.ask.aim = true
	run(0.4)
	game.ask.shoot = true
	run(STEP)
	await shot(to, "05-shoot")
	game.ask.aim = false
	game.command(true)
	game.eye = Vector3(-370, 0, -276)
	game.eye_high = 30.0
	await shot(to, "06-command")
	game.command(false)
	game.hud.map_open = true
	await shot(to, "07-map")
	game.hud.map_open = false
	view(-150, 60, PI)
	run(0.5)
	await shot(to, "08-village")
	view(110, -395, PI)
	run(0.5)
	await shot(to, "09-temple")
