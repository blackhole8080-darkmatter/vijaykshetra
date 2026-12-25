extends Node3D
## What the player puts up: walls, gates, watchtowers, farms and barracks. Knows where they may stand,
## what they give, how they fall, and the way round them.

const CELL := 2.0
const SIDE := 600
const FARMS := 6
const MOST := 200
const ROOM := 14          # soldiers the fort feeds by itself

var game: Node3D
var land: Node3D
var kinds := {}
var all: Array[Dictionary] = []
var ways := {}            # who is walking (0 us, 1 raiders) -> the grid of open ground
var ghosts: Array[MeshInstance3D] = []
var meshes := {}

func setup(game_: Node3D) -> void:
	game = game_
	land = game.land
	for b in land.plan.builds:
		kinds[b.thing] = b
	for name_ in kinds.keys() + ["stake_door"]:
		meshes[name_] = land.mesh_of(name_)

func clear_all() -> void:
	for b in all.duplicate():
		_take_away(b)

# ---------------------------------------------------------------- where things may stand

static func into(b: Dictionary, x: float, z: float) -> Vector2:
	var d := Vector2(x - b.x, z - b.z)
	var c := cos(b.turn)
	var s := sin(b.turn)
	return Vector2(d.x * c - d.y * s, d.x * s + d.y * c)

## How far a point is from the edge of a building; nothing when it is on it.
static func gap(b: Dictionary, p: Vector3) -> float:
	var q := into(b, p.x, p.z).abs() - Vector2(b.hx, b.hz)
	return Vector2(maxf(q.x, 0), maxf(q.y, 0)).length()

static func corners(x: float, z: float, hx: float, hz: float, turn: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]:
		out.append(Vector2(x + q.x * cos(turn) + q.y * sin(turn), z - q.x * sin(turn) + q.y * cos(turn)))
	return out

## Why this cannot be built here, in words, or nothing if it can.
func refuse(kind: String, x: float, z: float, turn: float) -> String:
	var k: Dictionary = kinds[kind]
	if all.size() >= MOST:
		return "No more can be built. Take something down first."
	if kind == "farm" and count("farm") >= FARMS:
		return "There are hands for only %d farms." % FARMS
	var home := false
	for p in land.plan.places:
		if (p.kind in ["fort", "village"] or p.name in game.freed) and Vector2(p.x - x, p.z - z).length() < p.flat + 65.0:
			home = true
	if not home:
		return "Too far from the fort, a village or a freed camp."
	var low := INF
	var high := -INF
	var foot := corners(x, z, k.hx, k.hz, turn)
	for i in 5:
		for j in 3:
			var q := foot[0].lerp(foot[1], i / 4.0).lerp(foot[3].lerp(foot[2], i / 4.0), j / 2.0)
			var h: float = land.height(q.x, q.y)
			low = minf(low, h)
			high = maxf(high, h)
	if low < 0.4:
		return "Not in the river."
	if high - low > (3.6 if k.hz < 1.0 else 1.8):
		return "The ground is too steep."
	# a little is let go at the ends, so that walls may meet at a corner
	var mine := corners(x, z, k.hx - (0.6 if k.hz < 1.0 else 0.0), k.hz * (0.5 if k.hz < 1.0 else 1.0), turn)
	for b in all:
		var ease_ := 0.6 if b.hz < 1.0 else 0.0
		if k.hz < 1.0 and b.hz < 1.0:
			# corners are drawn by hand, so one wall may run a little way over the end of another
			if not Geometry2D.intersect_polygons(corners(x, z, k.hx - 1.6, k.hz * 0.5, turn), corners(b.x, b.z, b.hx - 1.6, b.hz * 0.5, b.turn)).is_empty():
				return "Something stands there."
			continue
		if not Geometry2D.intersect_polygons(mine, corners(b.x, b.z, b.hx - ease_, b.hz * (0.5 if b.hz < 1.0 else 1.0), b.turn)).is_empty():
			return "Something stands there."
	var seen := {}
	for cx in range(floori((x - 9) / 8.0), floori((x + 9) / 8.0) + 1):
		for cz in range(floori((z - 9) / 8.0), floori((z + 9) / 8.0) + 1):
			for s in land.solids.get(Vector2i(cx, cz), []):
				if not s.has("built") and not seen.has(s):
					seen[s] = true
					if not Geometry2D.intersect_polygons(mine, corners(s.at.x, s.at.y, s.half.x, s.half.y, s.turn)).is_empty():
						return "Something stands there."
			for t in land.tree_solids.get(Vector2i(cx, cz), []):
				if gap({x = x, z = z, hx = k.hx, hz = k.hz, turn = turn}, Vector3(t.x, 0, t.y)) < t.z:
					return "A tree or a rock is in the way."
	for ring in land.plan.rings:
		for g in ring.gates:
			if gap({x = x, z = z, hx = k.hx, hz = k.hz, turn = turn}, Vector3(g[0], 0, g[1])) < 5.0:
				return "That would shut a gate."
	return ""

func count(kind: String) -> int:
	return all.filter(func(b): return b.kind == kind).size()

func room() -> int:
	var n := ROOM
	for b in all:
		n += int(kinds[b.kind].feeds)
	return mini(n, 40)

func earns() -> float:
	var n := 0.0
	for b in all:
		n += kinds[b.kind].earns
	return n

# ---------------------------------------------------------------- putting up and falling down

func put_up(kind: String, x: float, z: float, turn: float, health := 0.0) -> Dictionary:
	var k: Dictionary = kinds[kind]
	var y := INF
	for q in corners(x, z, k.hx, k.hz, turn):
		y = minf(y, land.height(q.x, q.y))
	if k.hz < 1.0:
		y = land.height(x, z)
	var b := {kind = kind, x = x, z = z, turn = turn, hx = k.hx, hz = k.hz, health = minf(health, k.health) if health > 0.0 else float(k.health), full = float(k.health), rest = 99.0, reload = 0.0, boxes = [], node = MeshInstance3D.new()}
	b.node.mesh = meshes[kind]
	b.node.material_override = land.toon("stone")
	b.node.basis = Basis(Vector3.UP, turn)
	if k.hz < 1.0:
		# a wall leans with the ground, so neither end hangs in the air
		var along := Vector3(cos(turn), 0, -sin(turn)) * 4.9
		var rise: float = land.height(x + along.x, z + along.z) - land.height(x - along.x, z - along.z)
		b.node.basis = b.node.basis * Basis(Vector3.BACK, atan2(rise, 9.8))
	b.node.position = Vector3(x, y, z)
	b.y = y
	add_child(b.node)
	for q in k.solids:
		b.boxes.append({at = Vector2(x + q.x * cos(turn) + q.z * sin(turn), z - q.x * sin(turn) + q.z * cos(turn)), half = Vector2(q.hx, q.hz), turn = turn, top = y + k.top, built = kind})
	if kind == "stake_gate":
		b.boxes.append({at = Vector2(x, z), half = Vector2(2.4, 0.45), turn = turn, top = y + 3.0, built = kind, door = true})
		b.door = MeshInstance3D.new()
		b.door.mesh = meshes.stake_door
		b.door.material_override = land.toon("stone")
		b.node.add_child(b.door)
	for box in b.boxes:
		land.add_solid(box)
	all.append(b)
	_mark(b, true)
	return b

func _take_away(b: Dictionary) -> void:
	all.erase(b)
	for box in b.boxes:
		land.remove_solid(box)
	b.node.queue_free()
	_mark(b, false)

func damage(b: Dictionary, amount: float) -> void:
	if b.health <= 0.0:
		return
	b.health -= amount
	b.rest = 0.0
	game.puff(b.node.position + Vector3(randf_range(-1, 1), randf_range(0.8, 2.0), randf_range(-1, 1)), Color(0.72, 0.55, 0.4, 0.8), 0.5, 0.4)
	if b.health <= 0.0:
		for i in 7:
			game.puff(b.node.position + Basis(Vector3.UP, b.turn) * Vector3(randf_range(-b.hx, b.hx), randf_range(0.3, 2.0), randf_range(-b.hz, b.hz)), Color(0.78, 0.62, 0.48, 0.8), 1.3, 0.9)
		game.noise.play("thud", 1.0, b.node.position.distance_to(game.camera.global_position))
		game.hud.tell("A %s has fallen." % kinds[b.kind].label.to_lower())
		_take_away(b)

## Give back half of what it cost and take it down.
func pull_down(b: Dictionary) -> int:
	var back := int(kinds[b.kind].price * 0.5 * b.health / b.full)
	_take_away(b)
	return back

func at_point(p: Vector3) -> Dictionary:
	for b in all:
		if gap(b, p) < 0.5:
			return b
	return {}

func nearest(p: Vector3, within: float) -> Dictionary:
	var best := {}
	var least := within
	for b in all:
		var d := gap(b, p)
		if d < least:
			least = d
			best = b
	return best

func tick(delta: float) -> void:
	for b in all:
		b.rest += delta
		if b.rest > 15.0:
			b.health = minf(b.full, b.health + 2.0 * delta)
		if b.kind == "lookout":
			b.reload -= delta
			if b.reload <= 0.0:
				b.reload = 0.4
				_watch(b)
		elif b.kind == "stake_gate":
			var near: bool = game.people.any(func(p): return p.team == 0 and not p.fallen and absf(p.position.x - b.x) < 6.0 and absf(p.position.z - b.z) < 6.0)
			b.door.position.y = move_toward(b.door.position.y, 2.9 if near else 0.0, delta * 6.0)
		elif b.kind == "barracks":
			for p in game.people:
				if p.team == 0 and not p.fallen and p.health < p.full and gap(b, p.position) < 9.0:
					p.health = minf(p.full, p.health + 5.0 * delta)

func _watch(b: Dictionary) -> void:
	var from := Vector3(b.x, b.y + 6.4, b.z)
	var best: Node3D = null
	var least := 34.0
	for p in game.people:
		if p.team == 1 and not p.fallen and from.distance_to(p.position) < least:
			least = from.distance_to(p.position)
			best = p
	if best:
		b.reload = 2.2
		var to: Vector3 = best.position + Vector3.UP * 1.1
		if randf() < 0.75:
			game.hurt(best, null, 20.0)
		else:
			to += Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
		game._shot_seen(from + (to - from).normalized() * 1.6, to, 0.6)

# ---------------------------------------------------------------- the way round

func _ground() -> void:
	for team in 2:
		var g := AStarGrid2D.new()
		g.region = Rect2i(0, 0, SIDE, SIDE)
		g.cell_size = Vector2(CELL, CELL)
		g.offset = Vector2(CELL / 2 - land.half, CELL / 2 - land.half)
		g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		g.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		g.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		g.update()
		ways[team] = g
	for j in SIDE:
		var z: float = (j + 0.5) * CELL - land.half
		var mid := cell(Vector3(land.river_x(z), 0, z)).x
		for i in range(maxi(0, mid - 10), mini(SIDE, mid + 11)):
			if land.floor_at((i + 0.5) * CELL - land.half, z) < -0.9:
				ways[0].set_point_solid(Vector2i(i, j))
				ways[1].set_point_solid(Vector2i(i, j))
	var seen := {}
	for c in land.solids:
		for box in land.solids[c]:
			if not seen.has(box):
				seen[box] = true
				_mark_box(box, true)

func cell(p: Vector3) -> Vector2i:
	return Vector2i(clampi(int((p.x + land.half) / CELL), 0, SIDE - 1), clampi(int((p.z + land.half) / CELL), 0, SIDE - 1))

func _mark_box(box: Dictionary, shut: bool) -> void:
	var far: float = box.half.length() + 2.0
	var b := {x = box.at.x, z = box.at.y, hx = box.half.x, hz = box.half.y, turn = box.turn}
	var from := cell(Vector3(b.x - far, 0, b.z - far))
	var to := cell(Vector3(b.x + far, 0, b.z + far))
	# beside a doorway the posts are drawn thinner, or nobody would fit between them
	var margin := 0.45 if box.has("built") and box.built == "stake_gate" and not box.has("door") else 1.0
	for i in range(from.x, to.x + 1):
		for j in range(from.y, to.y + 1):
			if gap(b, Vector3((i + 0.5) * CELL - land.half, 0, (j + 0.5) * CELL - land.half)) < margin:
				if not box.has("door"):
					ways[0].set_point_solid(Vector2i(i, j), shut)
				ways[1].set_point_solid(Vector2i(i, j), shut)

func _mark(b: Dictionary, up: bool) -> void:
	if ways.is_empty():
		if up:
			_ground()
		return
	for box in b.boxes:
		_mark_box(box, up)
	if not up:
		# opening a cell may have opened a neighbour's as well: draw those again
		for o in all:
			if Vector2(o.x - b.x, o.z - b.z).length() < 16.0:
				for box in o.boxes:
					_mark_box(box, true)
		var seen := {}
		for c in land._cells({at = Vector2(b.x, b.z), half = Vector2(b.hx, b.hz)}):
			for box in land.solids.get(c, []):
				if not box.has("built") and not seen.has(box):
					seen[box] = true
					_mark_box(box, true)

func _open(g: AStarGrid2D, at: Vector2i) -> Vector2i:
	if not g.is_point_solid(at):
		return at
	for r in range(1, 5):
		for i in range(-r, r + 1):
			for j in range(-r, r + 1):
				var q := at + Vector2i(i, j)
				if maxi(absi(i), absi(j)) == r and g.region.has_point(q) and not g.is_point_solid(q):
					return q
	return at

## The first building of ours that the straight way from a to b runs into.
func across(a: Vector3, b: Vector3, team: int) -> Dictionary:
	var long := Vector2(b.x - a.x, b.z - a.z).length()
	var best := {}
	var least := INF
	for w in all:
		if w.boxes.is_empty() or Vector2(w.x - a.x, w.z - a.z).length() > long + 12.0:
			continue
		for box in w.boxes:
			if box.has("door") and team == 0:
				continue
			var o := {x = box.at.x, z = box.at.y, hx = box.half.x + 0.5, hz = box.half.y + 0.5, turn = box.turn}
			var p := into(o, a.x, a.z)
			var q := into(o, b.x, b.z) - p
			var t0 := 0.0
			var t1 := 1.0
			for axis in 2:
				var h: float = o.hx if axis == 0 else o.hz
				if absf(q[axis]) < 0.0001:
					if absf(p[axis]) > h:
						t1 = -1.0
				else:
					var u: float = (-h - p[axis]) / q[axis]
					var v: float = (h - p[axis]) / q[axis]
					t0 = maxf(t0, minf(u, v))
					t1 = minf(t1, maxf(u, v))
			if t0 <= t1 and t0 < least:
				least = t0
				best = w
	return best

## Where to step next, going from a to b, and what has to be broken first, if anything.
func step(a: Vector3, b: Vector3, team: int) -> Dictionary:
	var to: Vector3 = land.toward(a, b)
	if all.is_empty():
		return {to = to, smash = {}}
	var flat := Vector3(to.x - a.x, 0, to.z - a.z)
	var goal := a + flat.limit_length(70.0)
	var wall := across(a, goal, team)
	if wall.is_empty():
		return {to = to, smash = {}}
	var g: AStarGrid2D = ways[team]
	var path := g.get_point_path(_open(g, cell(a)), _open(g, cell(goal)))
	var long := 0.0
	for i in range(1, path.size()):
		long += path[i].distance_to(path[i - 1])
	if team == 1 and (path.is_empty() or long > flat.length() + 55.0):
		return {to = Vector3(wall.x, 0, wall.z), smash = wall}
	if path.is_empty():
		return {to = to, smash = {}}
	# walk to the farthest corner of the path that can be reached in a straight line
	var on := path[mini(1, path.size() - 1)]
	for i in range(2, mini(path.size(), 22)):
		if across(a, Vector3(path[i].x, 0, path[i].y), team).is_empty():
			on = path[i]
	return {to = Vector3(on.x, 0, on.y), smash = {}}

# ---------------------------------------------------------------- the ghost under the pointer

## Where walls would stand along a line drawn on the ground.
func line(kind: String, from: Vector3, to: Vector3, turn: float) -> Array:
	var d := Vector2(to.x - from.x, to.z - from.z)
	if kind != "palisade" or d.length() < 5.0:
		return [[to.x, to.z, turn]]
	var out := []
	var n := clampi(roundi(d.length() / 9.4), 1, 12)
	for i in n:
		var p := Vector2(from.x, from.z) + d.normalized() * 9.4 * (i + 0.5)
		out.append([p.x, p.y, atan2(-d.y, d.x)])
	return out

func show_ghosts(kind: String, spots: Array) -> void:
	while ghosts.size() < spots.size():
		var g := MeshInstance3D.new()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		g.material_override = m
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(g)
		ghosts.append(g)
	for i in ghosts.size():
		ghosts[i].visible = i < spots.size()
		if i < spots.size():
			var s: Array = spots[i]
			ghosts[i].mesh = meshes[kind]
			ghosts[i].transform = Transform3D(Basis(Vector3.UP, s[2]), Vector3(s[0], land.height(s[0], s[1]) + 0.05, s[1]))
			var good: bool = refuse(kind, s[0], s[1], s[2]) == "" and game.gold >= kinds[kind].price * (i + 1)
			ghosts[i].material_override.albedo_color = Color(0.55, 1.0, 0.5, 0.5) if good else Color(1.0, 0.3, 0.2, 0.5)
