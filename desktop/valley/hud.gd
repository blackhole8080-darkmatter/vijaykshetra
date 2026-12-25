extends Control
## Everything drawn over the valley: health, gold, the way to each camp, the map and the help.

var game: Node3D
var map_open := false
var help := false
var numbers := false
var sting := 0.0
var said := ""
var said_until := 0
var raise_guard := Rect2()
var raise_gunner := Rect2()
var build_boxes := {}

const INK := Color("#1d1020")
const PALE := Color("#fbeed6")
const GOLD := Color("#ffcf66")
const RED := Color("#d8432f")
const VIOLET := Color("#b48be8")
const KEYS := [["W A S D", "walk"], ["Shift", "run"], ["Mouse", "look"], ["Left click", "sword, or fire"], ["Right hold", "aim the gun"], ["1  2", "sword, gun"], ["E", "mount, get down"], ["Space", "jump"], ["F", "troops: follow, hold"], ["Tab", "command and build"], ["R  T", "raise swords, guns"], ["M", "map"], ["O", "lighter picture"], ["H", "this list"]]

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS

func tell(what: String, seconds := 4.0) -> void:
	said = what
	said_until = Time.get_ticks_msec() + int(seconds * 1000)

func _gui_input(event: InputEvent) -> void:
	if game.commanding and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for kind in build_boxes:
			if build_boxes[kind].has_point(event.position):
				game.choose_building(kind)
				accept_event()
				return
		for b in [[raise_guard, "guard"], [raise_gunner, "gunner"]]:
			if b[0].has_point(event.position):
				game.recruit(b[1])
				accept_event()

func words(at: Vector2, text: String, size_: int, colour := PALE, middle := false) -> float:
	var font := ThemeDB.fallback_font
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x
	if middle:
		at.x -= wide / 2
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, maxi(6, size_ / 5), Color(INK, 0.95))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, colour)
	return wide

func bar(at: Rect2, part: float, colour: Color) -> void:
	draw_rect(at.grow(3), Color(INK, 0.75))
	draw_rect(Rect2(at.position, Vector2(at.size.x * clampf(part, 0, 1), at.size.y)), colour)
	draw_rect(Rect2(at.position, Vector2(at.size.x * clampf(part, 0, 1), at.size.y * 0.35)), colour.lightened(0.25))

func _draw() -> void:
	if not game or not game.hero:
		return
	if not game.started:
		_title()
		return
	if sting > 0.0:
		sting = maxf(0.0, sting - get_process_delta_time() * 2.2)
		for i in 5:
			draw_rect(Rect2(Vector2.ONE * i * 9, size - Vector2.ONE * i * 18), Color(RED, sting * 0.24), false, 10.0)
	_nameplates()
	_compass()
	_state()
	_small_map()
	if game.commanding:
		_command()
	elif not map_open:
		if game.hero.weapon == game.hero.gun:
			var ready_: bool = game.hero.reload <= 0.0
			var c := size / 2
			for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
				draw_line(c + d * 7, c + d * 15, Color(INK, 0.8), 5)
				draw_line(c + d * 7, c + d * 15, PALE if ready_ else Color(GOLD, 0.6), 2)
			if not ready_:
				draw_arc(c, 22, -PI / 2, -PI / 2 + TAU * (1.0 - game.hero.reload / 1.7), 32, GOLD, 3)
		var beast: Node3D = null if game.hero.mount else game.near_mount()
		if beast:
			words(Vector2(size.x / 2, size.y * 0.66), "E   ride the " + beast.kind, 22, GOLD, true)
	if Time.get_ticks_msec() < said_until:
		words(Vector2(size.x / 2, size.y * 0.80), said, 22, PALE, true)
	if help:
		_help(Vector2(28, size.y * 0.24))
	if map_open:
		_map()
	if game.over != "":
		draw_rect(Rect2(Vector2.ZERO, size), Color(INK, 0.55))
		words(Vector2(size.x / 2, size.y * 0.44), "The valley is free" if game.over == "won" else "Jaladurga has fallen", 58, GOLD if game.over == "won" else RED, true)
		words(Vector2(size.x / 2, size.y * 0.53), "N   begin again", 24, PALE, true)
	if numbers:
		words(Vector2(size.x - 330, 96), "%d frames a second, picture %d of 3" % [Engine.get_frames_per_second(), game.quality + 1], 15)
		words(Vector2(size.x - 330, 116), "%d draws, %dk triangles, %d people" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000), game.people.size()], 15)

func _title() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(INK, 0.38))
	draw_rect(Rect2(0, size.y * 0.16, size.x, 150), Color(INK, 0.55))
	words(Vector2(size.x / 2, size.y * 0.16 + 78), "VIJAYKSHETRA", 72, GOLD, true)
	words(Vector2(size.x / 2, size.y * 0.16 + 120), "Jaladurga valley", 26, PALE, true)
	_help(Vector2(size.x / 2 - 300, size.y * 0.46), 2)
	words(Vector2(size.x / 2, size.y * 0.88), "Click to begin" if game.freed.is_empty() else "Click to go on: %d of 3 camps free" % game.freed.size(), 30, GOLD, true)

func _help(at: Vector2, columns := 1) -> void:
	var rows := ceili(KEYS.size() / float(columns))
	draw_rect(Rect2(at - Vector2(18, 30), Vector2(310 * columns + 10, rows * 27 + 24)), Color(INK, 0.6))
	for i in KEYS.size():
		var p := at + Vector2(i / rows * 310, i % rows * 27)
		words(p, KEYS[i][0], 17, GOLD)
		words(p + Vector2(112, 0), KEYS[i][1], 17)

func _state() -> void:
	var h: Node3D = game.hero
	bar(Rect2(28, size.y - 44, 260, 16), h.health / h.full, RED if h.health < h.full * 0.35 else Color("#7fb04a"))
	words(Vector2(28, size.y - 56), "Gold %d      Troops %d, food for %d" % [int(game.gold), game.troops().size(), game.works.room()], 19, GOLD)
	if h.mount:
		words(Vector2(300, size.y - 30), h.mount.kind.capitalize(), 18)
	var y := 78.0
	var aim := "Free the three camps   %d of 3" % game.freed.size()
	if game.stage == "warning":
		aim = "Back to the fort! The host marches in %d" % ceili(game.clock)
	elif game.stage == "camps":
		var out: int = game.people.filter(func(p): return p.raids and not p.fallen).size()
		if out > 0:
			aim += "      Raiders on the march: %d" % out
		if game.keep_health < 99.0:
			bar(Rect2(size.x / 2 - 130, 92, 260, 9), game.keep_health / 100.0, GOLD)
	elif game.stage == "host":
		var left: int = game.people.filter(func(p): return p.team == 1 and not p.fallen).size()
		aim = "Hold Jaladurga   %d raiders left" % left
		bar(Rect2(size.x / 2 - 130, 92, 260, 9), game.keep_health / 100.0, GOLD)
	words(Vector2(size.x / 2, y), aim, 20, PALE, true)

func _marks() -> Array:
	var out := [[game.land.place("Jaladurga"), GOLD]]
	for b in game.land.plan.bands:
		out.append([game.land.place(b.camp), GOLD if b.camp in game.freed else VIOLET])
	for p in game.land.plan.places:
		if p.kind in ["village", "temple"]:
			out.append([p, PALE])
	return out

func _compass() -> void:
	var wide := minf(620.0, size.x * 0.5)
	var c := Vector2(size.x / 2, 34)
	draw_rect(Rect2(c.x - wide / 2, 16, wide, 34), Color(INK, 0.45))
	var turn: float = game.eye_turn if game.commanding else game.yaw
	var from: Vector3 = game.eye if game.commanding else game.hero.position
	for q in [["N", PI], ["E", PI / 2], ["S", 0.0], ["W", -PI / 2]]:
		var off := wrapf(turn - q[1], -PI, PI) / 1.6
		if absf(off) < 1.0:
			words(Vector2(c.x + off * wide / 2, 41), q[0], 18, Color(PALE, 0.7), true)
	for m in _marks():
		var d := Vector2(m[0].x - from.x, m[0].z - from.z)
		var off := wrapf(turn - atan2(d.x, d.y), -PI, PI) / 1.6
		if absf(off) < 0.97 and (m[1] != PALE or d.length() < 260.0):
			var p := Vector2(c.x + off * wide / 2, 33)
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -9), p + Vector2(7, 0), p + Vector2(0, 9), p + Vector2(-7, 0)]), INK)
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -6), p + Vector2(5, 0), p + Vector2(0, 6), p + Vector2(-5, 0)]), m[1])
			if absf(off) < 0.12:
				words(p + Vector2(0, 116 if game.stage == "host" else 72), "%s, %d m" % [m[0].name, int(d.length())], 15, m[1], true)

func _nameplates() -> void:
	for b in game.works.all:
		if b.health < b.full:
			var top: Vector3 = b.node.position + Vector3.UP * 3.6
			if top.distance_to(game.camera.global_position) < 90.0 and not game.camera.is_position_behind(top):
				bar(Rect2(game.camera.unproject_position(top) - Vector2(34, 0), Vector2(68, 5)), b.health / b.full, GOLD)
	for p in game.people:
		if p.fallen or p.is_player or p.health >= p.full:
			continue
		var at: Vector3 = p.position + Vector3.UP * 2.05 * p.scale.y
		if at.distance_to(game.camera.global_position) < 40.0 and not game.camera.is_position_behind(at):
			var s: Vector2 = game.camera.unproject_position(at)
			bar(Rect2(s - Vector2(22, 0), Vector2(44, 4)), p.health / p.full, VIOLET if p.team == 1 else Color("#7fb04a"))

func _command() -> void:
	for p in game.people:
		if p.fallen or p.team != 1 or p.position.distance_to(game.eye) > 150.0:
			continue
		var at: Vector3 = p.position + Vector3.UP * 2.2
		if not game.camera.is_position_behind(at):
			var s: Vector2 = game.camera.unproject_position(at)
			draw_circle(s, 5.5, INK)
			draw_circle(s, 4, VIOLET.lightened(0.2))
	if game.drag_from != Vector2.INF:
		var r := Rect2(game.drag_from, Vector2.ZERO).expand(game.drag_to)
		draw_rect(r, Color(GOLD, 0.14))
		draw_rect(r, GOLD, false, 2)
	raise_guard = Rect2(28, size.y - 150, 170, 46)
	raise_gunner = Rect2(204, size.y - 150, 170, 46)
	var x := 400.0
	for kind in game.works.kinds:
		var k: Dictionary = game.works.kinds[kind]
		var box := Rect2(x, size.y - 150, 126, 46)
		build_boxes[kind] = box
		x += 132.0
		var on: bool = game.building == kind
		draw_rect(box, Color(GOLD.darkened(0.55), 0.95) if on else Color(INK, 0.8))
		draw_rect(box, GOLD if game.gold >= k.price else Color(PALE, 0.35), false, 3 if on else 1.5)
		words(box.position + Vector2(63, 19), "%d  %s" % [game.works.kinds.keys().find(kind) + 1, k.label], 15, PALE, true)
		words(box.position + Vector2(63, 38), "%d gold" % k.price, 14, GOLD if game.gold >= k.price else RED.lightened(0.3), true)
	for b in [[raise_guard, "2 swords   40 gold"], [raise_gunner, "2 guns   60 gold"]]:
		draw_rect(b[0], Color(INK, 0.8))
		draw_rect(b[0], GOLD, false, 2)
		words(b[0].get_center() + Vector2(0, 7), b[1], 18, PALE, true)
	words(Vector2(size.x / 2, 134), "Click to build, drag for a line of wall.  Wheel turns it.  Right click stops.  X takes a building down." if game.building != "" else "Drag to choose troops.  Right click sends them.  1 to 5 build.  WASD moves, Q E turns, wheel zooms.  Tab goes back.", 17, PALE, true)

func _dots(at: Callable, big: float) -> void:
	for b in game.works.all:
		draw_circle(at.call(Vector3(b.x, 0, b.z)), 2.0 * big, GOLD.darkened(0.2))
	for m in game.mounts:
		draw_circle(at.call(m.position), 2.2 * big, Color("#ffffff") if m.kind == "unicorn" else Color("#8a5a34"))
	for p in game.people:
		if not p.fallen and not p.is_player and (p.team == 0 or p.post == ""):
			draw_circle(at.call(p.position), 2.2 * big, Color("#58b0ff") if p.team == 0 else VIOLET)
	for m in _marks():
		var s: Vector2 = at.call(Vector3(m[0].x, 0, m[0].z))
		draw_circle(s, 5.0 * big, INK)
		draw_circle(s, 3.6 * big, m[1])
	var h: Vector2 = at.call(game.hero.position)
	var f := Vector2(sin(game.hero.facing), cos(game.hero.facing))
	var a := f.orthogonal()
	draw_colored_polygon(PackedVector2Array([h + f * 10 * big, h - f * 6 * big + a * 7 * big, h - f * 6 * big - a * 7 * big]), INK)
	draw_colored_polygon(PackedVector2Array([h + f * 7 * big, h - f * 4 * big + a * 5 * big, h - f * 4 * big - a * 5 * big]), RED.lightened(0.15))

func _small_map() -> void:
	var box := Rect2(size - Vector2(204, 204), Vector2(180, 180))
	var half: float = game.land.half
	var see := 170.0
	var from: Vector3 = game.eye if game.commanding else game.hero.position
	var c := Vector2(clampf(from.x, -half + see, half - see), clampf(from.z, -half + see, half - see))
	var pic: Texture2D = game.land.ground_picture
	var k := pic.get_width() / (2 * half)
	draw_rect(box.grow(4), Color(INK, 0.85))
	draw_texture_rect_region(pic, box, Rect2((c.x - see + half) * k, (c.y - see + half) * k, 2 * see * k, 2 * see * k))
	_river(func(p): return box.get_center() + (Vector2(p.x, p.z) - c) * box.size.x / (2 * see), box, 7.0)
	_dots(func(p): return ((Vector2(p.x, p.z) - c) * box.size.x / (2 * see)).clamp(-box.size / 2, box.size / 2) + box.get_center(), 0.8)

func _river(at: Callable, box: Rect2, wide: float) -> void:
	var path: Array = game.land.plan.river
	for i in range(1, path.size()):
		var a: Vector2 = at.call(Vector3(path[i - 1][0], 0, path[i - 1][1]))
		var b: Vector2 = at.call(Vector3(path[i][0], 0, path[i][1]))
		if box.has_point(a) and box.has_point(b):
			draw_line(a, b, Color("#2f7d86"), wide)

func _map() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(INK, 0.72))
	var tall := size.y * 0.84
	var box := Rect2((size - Vector2.ONE * tall) / 2 + Vector2(0, 12), Vector2.ONE * tall)
	draw_rect(box.grow(7), GOLD.darkened(0.35))
	draw_texture_rect(game.land.ground_picture, box, false)
	var half: float = game.land.half
	var at := func(p): return box.position + (Vector2(p.x, p.z) + Vector2.ONE * half) / (2 * half) * box.size
	_river(at, box, 11.0)
	_dots(at, 1.4)
	for m in _marks():
		words(at.call(Vector3(m[0].x, 0, m[0].z)) + Vector2(0, -14), m[0].name, 18, m[1], true)
