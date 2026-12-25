extends Node3D
## The valley itself: ground, river, trees and buildings, from the files kosika/build.mjs makes.

const ART := "res://valley/art/"
const TOON := preload("res://valley/toon.gdshader")
const CELL := 150.0

var plan: Dictionary
var half := 600.0
var step := 4.0
var side := 301
var heights := PackedFloat32Array()
var solids := {}
var tree_solids := {}
var banners := {}
var fires: Array[Vector3] = []
var materials := {}
var ground_picture: Texture2D
var triangles := 0

func build() -> void:
	plan = JSON.parse_string(FileAccess.get_file_as_string(ART + "world.json"))
	half = plan.size / 2.0
	step = plan.step
	side = int(plan.side)
	var raw := FileAccess.get_file_as_bytes(ART + "land.bin")
	heights.resize(side * side)
	for i in heights.size():
		heights[i] = raw.decode_u16(i * 2) / 400.0 - 10.0
	for s in plan.solids:
		var box := {at = Vector2(s[0], s[1]), half = Vector2(s[2], s[3]), turn = deg_to_rad(s[4]), top = s[5]}
		add_solid(box)
	_ground()
	_water()
	_trees()
	_buildings()
	_grass()

func _cells(box: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var reach: float = box.half.length() + 1.5
	for cx in range(floori((box.at.x - reach) / 8.0), floori((box.at.x + reach) / 8.0) + 1):
		for cz in range(floori((box.at.y - reach) / 8.0), floori((box.at.y + reach) / 8.0) + 1):
			out.append(Vector2i(cx, cz))
	return out

func add_solid(box: Dictionary) -> void:
	for c in _cells(box):
		solids.get_or_add(c, []).append(box)

func remove_solid(box: Dictionary) -> void:
	for c in _cells(box):
		solids[c].erase(box)

# ---------------------------------------------------------------- asking about the land

func height(x: float, z: float) -> float:
	var u := clampf((x + half) / step, 0.0, side - 1.001)
	var v := clampf((z + half) / step, 0.0, side - 1.001)
	var i := int(u)
	var j := int(v)
	var a := u - i
	var b := v - j
	var at := j * side + i
	return lerpf(lerpf(heights[at], heights[at + 1], a), lerpf(heights[at + side], heights[at + side + 1], a), b)

## Where feet stand: the ground, or the bridge's deck when on it.
func floor_at(x: float, z: float) -> float:
	if absf(x) < 17.0 and absf(z - 10.0) < 2.7:
		return plan.deck
	return height(x, z)

func slope(x: float, z: float) -> float:
	return Vector2(height(x + 1.5, z) - height(x - 1.5, z), height(x, z + 1.5) - height(x, z - 1.5)).length() / 3.0

## A walker of this radius, moved out of walls, trunks, deep water and off the edge of the map.
func clear(from: Vector3, to: Vector3, radius: float, raider := false) -> Vector3:
	var p := Vector2(clampf(to.x, -half + 60, half - 60), clampf(to.z, -half + 60, half - 60))
	for box in solids.get(Vector2i(floori(p.x / 8.0), floori(p.y / 8.0)), []):
		if box.has("door") and not raider:
			continue
		var d: Vector2 = p - box.at
		var c := cos(box.turn)
		var s := sin(box.turn)
		var q := Vector2(d.x * c - d.y * s, d.x * s + d.y * c)
		var near := q.clamp(-box.half, box.half)
		var gap := q - near
		if gap.length_squared() >= radius * radius:
			continue
		if gap.length_squared() > 0.0001:
			q = near + gap.normalized() * radius
		else:
			var out: Vector2 = box.half - q.abs()
			if out.x < out.y:
				q.x = (box.half.x + radius) * (1.0 if q.x >= 0 else -1.0)
			else:
				q.y = (box.half.y + radius) * (1.0 if q.y >= 0 else -1.0)
		p = box.at + Vector2(q.x * c + q.y * s, -q.x * s + q.y * c)
	for t in tree_solids.get(Vector2i(floori(p.x / 8.0), floori(p.y / 8.0)), []):
		var d := p - Vector2(t.x, t.y)
		if d.length() < t.z + radius:
			p = Vector2(t.x, t.y) + d.normalized() * (t.z + radius)
	var y := floor_at(p.x, p.y)
	# too deep to wade, or too steep to climb: slide along instead
	if y < -1.0 or _too_steep(p.x, p.y, y, from.y):
		for q in [Vector2(p.x, from.z), Vector2(from.x, p.y)]:
			var h := floor_at(q.x, q.y)
			if h >= -1.0 and not _too_steep(q.x, q.y, h, from.y):
				return Vector3(q.x, h, q.y)
		return from
	return Vector3(p.x, y, p.y)

## Cliffs turn people back; the river's own banks can always be climbed, so nobody is trapped in it.
func _too_steep(x: float, z: float, y: float, was: float) -> bool:
	return y > was + 0.02 and y > 7.0 and slope(x, z) > 0.95

func place(name_: String) -> Dictionary:
	for p in plan.places:
		if p.name == name_:
			return p
	return {}

## Is this point inside a wall or a building? (What the camera asks before it backs into one.)
func walled(p: Vector3) -> bool:
	for box in solids.get(Vector2i(floori(p.x / 8.0), floori(p.z / 8.0)), []):
		var d: Vector2 = Vector2(p.x, p.z) - box.at
		var c := cos(box.turn)
		var s := sin(box.turn)
		if p.y < box.top and absf(d.x * c - d.y * s) < box.half.x + 0.75 and absf(d.x * s + d.y * c) < box.half.y + 0.75:
			return true
	return false

func river_x(z: float) -> float:
	var path: Array = plan.river
	for i in range(1, path.size()):
		if path[i][1] >= z:
			return lerpf(path[i - 1][0], path[i][0], clampf(inverse_lerp(path[i - 1][1], path[i][1], z), 0.0, 1.0))
	return path[-1][0]

func inside(ring: Dictionary, p: Vector3) -> bool:
	if ring.round:
		return Vector2(p.x - ring.x, p.z - ring.z).length() < ring.reach
	return maxf(absf(p.x - ring.x), absf(p.z - ring.z)) < ring.reach

## The next point to walk to on the way from a to b: out by a gate, over the bridge or the ford, in by a gate.
func toward(a: Vector3, b: Vector3) -> Vector3:
	for ring in plan.rings:
		if inside(ring, a) and not inside(ring, b):
			return _gate(ring, a, b, true)
	var over := (a.x > river_x(a.z)) != (b.x > river_x(b.z))
	if over:
		var best := Vector3.ZERO
		var least := INF
		for way in [[Vector3(0, 0, 10), 24.0], [Vector3(-20, 0, 200), 22.0]]:
			var long: float = Vector2(a.x - way[0].x, a.z - way[0].z).length() + Vector2(b.x - way[0].x, b.z - way[0].z).length()
			if long < least:
				least = long
				var s := 1.0 if a.x > river_x(a.z) else -1.0
				var near: Vector3 = way[0] + Vector3(s * way[1], 0, 0)
				var there: Vector3 = way[0] - Vector3(s * way[1], 0, 0)
				best = near if absf(a.z - way[0].z) > 2.0 else there
		return best
	for ring in plan.rings:
		if inside(ring, b) and not inside(ring, a):
			return _gate(ring, a, b, false)
	return b

func _gate(ring: Dictionary, a: Vector3, b: Vector3, leaving: bool) -> Vector3:
	var best := Vector3.ZERO
	var least := INF
	for g in ring.gates:
		var at := Vector3(g[0], 0, g[1])
		var long := Vector2(a.x - at.x, a.z - at.z).length() + Vector2(b.x - at.x, b.z - at.z).length()
		if long < least:
			least = long
			var out := Vector3(g[0] - ring.x, 0, g[1] - ring.z).normalized()
			var near := at + out * (-5.0 if leaving else 5.0)
			var line := Vector2(a.x - at.x, a.z - at.z).dot(Vector2(-out.z, out.x))
			best = at + out * (6.0 if leaving else -6.0) if absf(line) < 1.6 else near
	return best

## Does the ground hide one point from another?
func sees(a: Vector3, b: Vector3) -> bool:
	for i in range(1, 8):
		var p := a.lerp(b, i / 8.0)
		if height(p.x, p.z) > p.y:
			return false
	return true

# ---------------------------------------------------------------- making it

func toon(kind := "") -> ShaderMaterial:
	if not materials.has(kind):
		var m := ShaderMaterial.new()
		m.shader = TOON
		if kind == "tree":
			m.set_shader_parameter("sway", 1.0)
			m.set_shader_parameter("edge", 0.8)
			m.set_shader_parameter("cut", 0.46)
		elif kind == "fire":
			m.set_shader_parameter("glow", Color(1, 1, 1, 2.2))
		elif kind == "stone":
			m.set_shader_parameter("edge", 0.0)
			m.set_shader_parameter("cut", 0.53)
		materials[kind] = m
	return materials[kind]

static func mesh_of(name_: String) -> Mesh:
	var scene: Node = load(ART + name_ + ".glb").instantiate()
	var found: MeshInstance3D = scene if scene is MeshInstance3D else scene.find_children("*", "MeshInstance3D", true, false)[0]
	var mesh := found.mesh
	scene.free()
	return mesh

func _ground() -> void:
	var m := ShaderMaterial.new()
	m.shader = preload("res://valley/ground.gdshader")
	ground_picture = load(ART + "land.png")
	m.set_shader_parameter("paint", ground_picture)
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.03
	var picture := noise.get_seamless_image(128, 128)
	picture.generate_mipmaps()
	m.set_shader_parameter("grain", ImageTexture.create_from_image(picture))
	var quads := 30
	for cz in range(0, side - 1, quads):
		for cx in range(0, side - 1, quads):
			var points := PackedVector3Array()
			var normals := PackedVector3Array()
			var uvs := PackedVector2Array()
			var index := PackedInt32Array()
			for j in quads + 1:
				for i in quads + 1:
					var x := (cx + i) * step - half
					var z := (cz + j) * step - half
					points.append(Vector3(x, height(x, z), z))
					normals.append(Vector3(height(x - step, z) - height(x + step, z), 2 * step, height(x, z - step) - height(x, z + step)).normalized())
					uvs.append(Vector2(x + half, z + half) / (2 * half))
					if i < quads and j < quads:
						var a := j * (quads + 1) + i
						index.append_array([a, a + 1, a + quads + 1, a + 1, a + quads + 2, a + quads + 1])
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = points
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_TEX_UV] = uvs
			arrays[Mesh.ARRAY_INDEX] = index
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var tile := MeshInstance3D.new()
			tile.mesh = mesh
			tile.material_override = m
			tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(tile)
			triangles += index.size() / 3

func _water() -> void:
	var path: Array = plan.river
	var wide: float = plan.river_width / 2.0 + 6.0
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	var along := 0.0
	for i in path.size():
		var here := Vector2(path[i][0], path[i][1])
		var before := Vector2(path[maxi(0, i - 1)][0], path[maxi(0, i - 1)][1])
		var after := Vector2(path[mini(path.size() - 1, i + 1)][0], path[mini(path.size() - 1, i + 1)][1])
		var across := (after - before).normalized().orthogonal() * wide
		along += here.distance_to(before)
		points.append(Vector3(here.x - across.x, 0, here.y - across.y))
		points.append(Vector3(here.x + across.x, 0, here.y + across.y))
		normals.append_array([Vector3.UP, Vector3.UP])
		uvs.append_array([Vector2(0, along * 0.5), Vector2(1, along * 0.5)])
		if i > 0:
			var a := i * 2 - 2
			index.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var river := MeshInstance3D.new()
	river.mesh = mesh
	var m := ShaderMaterial.new()
	m.shader = preload("res://valley/water.gdshader")
	river.material_override = m
	river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(river)

func many(mesh: Mesh, places: Array[Transform3D], material: Material, far := 0.0) -> MultiMeshInstance3D:
	var all := MultiMesh.new()
	all.transform_format = MultiMesh.TRANSFORM_3D
	all.mesh = mesh
	all.instance_count = places.size()
	var middle := Vector3.ZERO
	for p in places:
		middle += p.origin / places.size()
	for i in places.size():
		all.set_instance_transform(i, Transform3D(places[i].basis, places[i].origin - middle))
	var node := MultiMeshInstance3D.new()
	node.multimesh = all
	node.position = middle
	node.material_override = material
	node.visibility_range_end = far
	add_child(node)
	return node

func _trees() -> void:
	var trunk := {banyan = 0.7, neem = 0.35, palm = 0.3, rock = 0.8}
	for kind in plan.trees:
		var cells := {}
		for t in plan.trees[kind]:
			var turn := Basis(Vector3.UP, deg_to_rad(t[4])).scaled(Vector3.ONE * t[3])
			cells.get_or_add(Vector2i(floori(t[0] / CELL), floori(t[2] / CELL)), [] as Array[Transform3D]).append(Transform3D(turn, Vector3(t[0], t[1], t[2])))
			tree_solids.get_or_add(Vector2i(floori(t[0] / 8.0), floori(t[2] / 8.0)), []).append(Vector3(t[0], t[2], trunk[kind] * t[3]))
		var mesh := mesh_of(kind)
		for c in cells:
			many(mesh, cells[c], toon("stone" if kind == "rock" else "tree"), 330.0 if kind == "rock" else 460.0)

func _buildings() -> void:
	var groups := {}
	for i in plan.items:
		var at := Transform3D(Basis(Vector3.UP, deg_to_rad(i.turn)), Vector3(i.x, i.y, i.z))
		if i.thing == "fire":
			fires.append(at.origin)
		if i.thing == "banner_raider":
			var flag := MeshInstance3D.new()
			flag.mesh = mesh_of("banner_raider")
			flag.material_override = toon()
			flag.transform = at
			add_child(flag)
			for p in plan.places:
				if Vector2(p.x - i.x, p.z - i.z).length() < 2.0:
					banners[p.name] = flag
			continue
		groups.get_or_add([i.thing, roundi(i.x / 200.0), roundi(i.z / 200.0)], [] as Array[Transform3D]).append(at)
	for g in groups:
		many(mesh_of(g[0]), groups[g], toon("fire" if g[0] == "fire" else "stone"), 0.0 if g[0] in ["wall", "tower", "gate", "keep", "temple", "bridge"] else 420.0)

## Tufts of dry grass, thick near the roads and rivers a player walks.
func _grass() -> void:
	var blade := SurfaceTool.new()
	blade.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		var a := TAU * i / 5.0
		var out := Vector3(cos(a), 0, sin(a))
		var flat := out.cross(Vector3.UP) * 0.05
		var foot := out * 0.10
		for v in [[foot - flat, Color("#7f8538")], [foot + flat, Color("#7f8538")], [foot + out * 0.18 + Vector3.UP * (0.45 + 0.1 * (i % 3)), Color("#e3bd68")]]:
			blade.set_color(v[1])
			blade.set_normal(Vector3.UP)
			blade.add_vertex(v[0])
	var mesh := blade.commit()
	var m := ShaderMaterial.new()
	var code := TOON.code.replace("shader_type spatial;", "shader_type spatial;\nrender_mode cull_disabled;")
	m.shader = Shader.new()
	m.shader.code = code
	m.set_shader_parameter("edge", 0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var cells := {}
	for n in 15000:
		var x := rng.randf_range(-half + 70, half - 70)
		var z := rng.randf_range(-half + 70, half - 70)
		var h := height(x, z)
		if h < 1.0 or h > 40.0 or slope(x, z) > 0.45:
			continue
		var c := _picture_at(x, z)
		if c.r - c.g > 0.12:
			continue
		cells.get_or_add(Vector2i(floori(x / 50.0), floori(z / 50.0)), [] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.6)), Vector3(x, h - 0.02, z)))
	for c in cells:
		many(mesh, cells[c], m, 85.0).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	picture = null

var picture: Image
func _picture_at(x: float, z: float) -> Color:
	if not picture:
		picture = ground_picture.get_image()
		if picture.is_compressed():
			picture.decompress()
	return picture.get_pixel(clampi(int((x + half) / (2 * half) * picture.get_width()), 0, picture.get_width() - 1), clampi(int((z + half) / (2 * half) * picture.get_height()), 0, picture.get_height() - 1))
