extends Node3D

const GATE := Vector3(15, 0, 0)
const DEPOT := Vector3(-17, 0, 0)
const ROUTE := [Vector3(-17, 0, 0), Vector3(-5, 0, 0), Vector3(5, 0, 0), Vector3(17, 0, 0)]

var rng := RandomNumberGenerator.new()
var materials: Dictionary
var water: ShaderMaterial
var cart := Node3D.new()
var wheels: Array[Node3D] = []
var ox_legs: Array[Node3D] = []
var moved := 0.0
var dispatched := false
var tactical := true
var orbit := 0.6
var walk_yaw := -PI / 2
var walk_position := Vector3(-13, 1.8, 3.8)
var camera := Camera3D.new()
var status := Label.new()
var camera_button := Button.new()
var dispatch_button := Button.new()
var held: Dictionary = {}

func _ready() -> void:
	rng.seed = 24662
	prepare_materials()
	make_light()
	make_land()
	make_fort()
	make_market()
	make_cart()
	add_child(camera)
	camera.current = true
	camera.far = 150.0
	make_interface()
	update_camera()
	if "--smoke-test" in OS.get_cmdline_user_args():
		run_smoke_test()

func prepare_materials() -> void:
	materials = {
		"sand": make_material(Color("#ad855c"), 0.98, 1.0),
		"road": make_material(Color("#c6a579"), 0.91, 1.4),
		"stone": make_material(Color("#b78158"), 0.92, 1.0),
		"trim": make_material(Color("#d1a878"), 0.89, 0.6),
		"wood": make_material(Color("#593629"), 0.95, 1.0),
		"clay": make_material(Color("#926347"), 0.95, 0.8),
		"linen": make_material(Color("#bc914e"), 0.98, 0.45),
		"indigo": make_material(Color("#343f52"), 0.95, 0.45),
		"red": make_material(Color("#a94436"), 0.93, 0.4),
		"leaves": make_material(Color("#475436"), 0.98, 1.2),
		"cream": make_material(Color("#bfa47b"), 0.94, 0.6),
		"iron": make_material(Color("#4b4641"), 0.45, 0.3),
	}

func make_material(color: Color, roughness: float, grain: float) -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.seed = 1234
	noise.frequency = 0.13
	var image := Image.create_empty(128, 128, false, Image.FORMAT_RGBA8)
	for y in range(128):
		for x in range(128):
			var factor := clampf(0.90 + noise.get_noise_2d(x,y) * 0.21 * grain, 0.45, 1.0)
			image.set_pixel(x,y, Color(color.r * factor,color.g * factor,color.b * factor))
	image.generate_mipmaps()
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.roughness = roughness
	return material

func piece(mesh: Mesh, position: Vector3, surface: String, parent: Node3D = self) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.material_override = materials[surface]
	item.position = position
	parent.add_child(item)
	return item

func block(position: Vector3, dimensions: Vector3, surface: String, parent: Node3D = self) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	return piece(mesh, position, surface, parent)

func column(position: Vector3, top: float, bottom: float, height: float, surface: String, parent: Node3D = self) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 15
	return piece(mesh, position, surface, parent)

func oval(position: Vector3, dimensions: Vector3, surface: String, parent: Node3D = self) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 12
	mesh.rings = 7
	var item := piece(mesh,position,surface,parent)
	item.scale = dimensions
	return item

func make_light() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#405e79")
	sky_material.sky_horizon_color = Color("#e3b78a")
	sky_material.ground_bottom_color = Color("#333831")
	sky_material.ground_horizon_color = Color("#d0a47b")
	sky.sky_material = sky_material
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#d8e0ef")
	environment.ambient_light_energy = 0.52
	environment.fog_enabled = true
	environment.fog_light_color = Color("#d9af88")
	environment.fog_density = 0.0025
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32,-42,0)
	sun.light_color = Color("#ffe4b9")
	sun.light_energy = 1.42
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 88.0
	add_child(sun)

func make_land() -> void:
	for side in [-1,1]:
		block(Vector3(side * 20,-1.15,0),Vector3(32,2.1,70),"sand")
		block(Vector3(side * 19, -0.07,0),Vector3(30,0.12,3.8),"road")
		for index in range(45):
			var x: float = side * rng.randf_range(5.1,31.0)
			var z := rng.randf_range(-32.0,32.0)
			if absf(z) < 3.1 or (x > 12 and absf(z) < 8):
				continue
			var stone := oval(Vector3(x,-0.05,z),Vector3(0.48,0.22,0.34)*rng.randf_range(0.6,2.4),"stone")
			stone.rotation.y = rng.randf_range(0.0,TAU)
		for index in range(12):
			var z := rng.randf_range(5.0,30.0) * (-1 if index % 2 == 0 else 1)
			tree(Vector3(side*rng.randf_range(6.6,30),0,z))
	block(Vector3(0,-1.45,0),Vector3(9,1,71),"clay")
	var surface := PlaneMesh.new()
	surface.size = Vector2(8.15,70)
	var river := MeshInstance3D.new()
	river.mesh = surface
	river.position.y = -0.35
	var shader := Shader.new()
	shader.code = """shader_type spatial;
		render_mode cull_disabled;
		void fragment() {
			float ripples = sin(UV.y*245.0-TIME*1.6+sin(UV.x*27.0)*2.0);
			float fine = cos(UV.y*430.0+UV.x*39.0-TIME*1.9);
			float foam = smoothstep(0.70,0.99,ripples) * (0.25+fine*0.15);
			ALBEDO = mix(vec3(0.10,0.29,0.25),vec3(0.57,0.67,0.47),foam);
			NORMAL_MAP = vec3(0.5+fine*0.06,0.5+ripples*0.08,1.0);
			ROUGHNESS = 0.36;
			SPECULAR = 0.68;
		}"""
	water = ShaderMaterial.new()
	water.shader = shader
	river.material_override = water
	add_child(river)
	for side in [-1,1]:
		block(Vector3(side*4.05,-0.11,0),Vector3(1.0,0.44,4),"trim")
		for z in [-1.6,1.6]:
			block(Vector3(0,0.24,z),Vector3(9.4,.15,.13),"wood")
			for x in [-4.3,-2.2,0,2.2,4.3]:
				block(Vector3(x,.08,z),Vector3(.17,1.05,.17),"wood")
	for index in range(27):
		block(Vector3(-4.5+index*.34,-0.04,0),Vector3(.329,.18,3.05),"wood")

func tree(position: Vector3) -> void:
	var trunk := column(position + Vector3(0,1.0,0),0.17,0.28,2.5,"wood")
	trunk.rotation.z = rng.randf_range(-.18,.18)
	for index in range(5):
		var angle := TAU*index/5.0
		oval(position+Vector3(cos(angle)*.76,2.45+rng.randf(),sin(angle)*.76),Vector3(1.55,1.05,1.35),"leaves")

func make_fort() -> void:
	for side in [-1,1]:
		var z: float = side*4.35
		column(Vector3(15,1.9,z),1.85,2.2,3.8,"stone")
		for height in [0.35,1.02,2.2,3.73]:
			column(Vector3(15,height,z),2.02,2.07,.15,"trim")
		for index in range(12):
			var a := TAU*index/12.0
			block(Vector3(15+1.66*cos(a),4.09,z+1.66*sin(a)),Vector3(.52,.46,.54),"stone").rotation.y = -a
		block(Vector3(15,1.5,side*9.15),Vector3(1.25,3,7.8),"stone")
		for index in range(10):
			block(Vector3(15,3.23,side*(5.7+index*.77)),Vector3(1.08,.46,.41),"trim")
		block(Vector3(14.98,1.05,side*1.62),Vector3(1.2,2.2,.72),"trim")
		block(Vector3(15,4.58,z),Vector3(.1,1.45,.1),"wood")
		block(Vector3(15,4.93,z+.28),Vector3(.055,.54,.56),"red")
	block(Vector3(15,2.7,0),Vector3(1.2,.72,3.8),"stone")
	block(Vector3(14.96,3.13,0),Vector3(1.35,.17,4.02),"trim")
	for index in range(5):
		block(Vector3(15,3.45,-1.56+index*.78),Vector3(.83,.45,.39),"trim")
	for side in [-1,1]:
		for row in range(5):
			for tile in range(9):
				var z: float = side*(5.77+tile*.82+float(row%2)*.14)
				block(Vector3(14.368,.30+row*.53,z),Vector3(.035,.48,.78),"trim" if (tile+row)%5==0 else "stone")
	block(Vector3(20,.14,0),Vector3(8,.36,9),"trim")
	column(Vector3(20,.54,3.5),1.1,1.25,.72,"stone")

func make_market() -> void:
	for z in [-4.5,4.6]:
		block(Vector3(-15,1.1,z),Vector3(3.9,2.2,3.4),"clay")
		for side in [-1,1]:
			var roof := block(Vector3(-15,2.51,z+side*.86),Vector3(4.2,.18,2.1),"wood")
			roof.rotation.x = side*0.28
		block(Vector3(-14.65,.88,z-signf(z)*1.71),Vector3(.65,1.76,.05),"wood")
	for index in range(4):
		var x := -12.0+index*2.15
		var z := 3.2 if index%2==0 else -3.2
		for px in [-.82,.82]:
			for pz in [-.66,.66]:
				block(Vector3(x+px,1,z+pz),Vector3(.1,2,.1),"wood")
		for stripe in range(5):
			var cloth := block(Vector3(x-.72+stripe*.36,2.04,z),Vector3(.36,.055,1.58),"linen" if stripe%2==0 else "indigo")
			cloth.rotation.x = .18
		block(Vector3(x,.61,z),Vector3(1.32,.2,.61),"wood")
		for jar in range(3):
			column(Vector3(x-.34+jar*.33,.78,z),.11,.15,.29,"clay")

func make_cart() -> void:
	add_child(cart)
	cart.position = DEPOT
	block(Vector3(-.25,.66,0),Vector3(2,.18,1.27),"wood",cart)
	block(Vector3(-.28,.97,0),Vector3(1.54,.48,1.18),"linen",cart)
	for z in [-.75,.75]:
		var pivot := Node3D.new()
		cart.add_child(pivot)
		pivot.position = Vector3(-.35,.48,z)
		var tire := column(Vector3.ZERO,.45,.45,.12,"iron",pivot)
		tire.rotation.x = PI/2
		for spoke in range(4):
			var bar := block(Vector3(0,0,.074),Vector3(.70,.045,.045),"trim",pivot)
			bar.rotation.z = PI*spoke/4.0
		wheels.append(pivot)
	for z in [-.38,.38]:
		oval(Vector3(1.26,.81,z),Vector3(1.23,.71,.55),"cream",cart)
		oval(Vector3(1.92,.94,z),Vector3(.57,.48,.43),"cream",cart)
		for side in [-1,1]:
			var horn := column(Vector3(1.91,1.23,z+side*.13),.017,.064,.30,"trim",cart)
			horn.rotation.x = side*.73
		for x in [1.01,1.54]:
			var leg := Node3D.new()
			cart.add_child(leg)
			leg.position = Vector3(x,.62,z)
			block(Vector3(0,-.24,0),Vector3(.088,.50,.092),"wood",leg)
			ox_legs.append(leg)
	block(Vector3(.76,.71,0),Vector3(1.36,.1,.12),"wood",cart)

func make_interface() -> void:
	var overlay := CanvasLayer.new()
	add_child(overlay)
	var panel := PanelContainer.new()
	panel.position = Vector2(16,16)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("#17241fe9")
	bg.border_color = Color("#b69a67")
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(7)
	bg.content_margin_left = 14
	bg.content_margin_right = 14
	bg.content_margin_top = 9
	bg.content_margin_bottom = 9
	panel.add_theme_stylebox_override("panel",bg)
	overlay.add_child(panel)
	var stack := VBoxContainer.new()
	panel.add_child(stack)
	var title := Label.new()
	title.text = "JALADURGA  /  THE RIVER LANDING"
	title.add_theme_color_override("font_color",Color("#eed29c"))
	stack.add_child(title)
	var buttons := HBoxContainer.new()
	stack.add_child(buttons)
	camera_button.text = "Ground view"
	camera_button.pressed.connect(toggle_camera)
	buttons.add_child(camera_button)
	dispatch_button.text = "Dispatch cart"
	dispatch_button.pressed.connect(dispatch)
	buttons.add_child(dispatch_button)
	var reset := Button.new()
	reset.text = "Restart"
	reset.pressed.connect(restart)
	buttons.add_child(reset)
	status.text = "Q / E: rotate map   ·   C: switch view"
	stack.add_child(status)
	if OS.has_feature("web") and DisplayServer.is_touchscreen_available():
		make_touch_controls(overlay)

func make_touch_controls(overlay: CanvasLayer) -> void:
	var pad := HBoxContainer.new()
	overlay.add_child(pad)
	pad.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	pad.position += Vector2(16,-65)
	for item in [[KEY_Q,"Turn left"],[KEY_W,"Forward"],[KEY_S,"Back"],[KEY_E,"Turn right"]]:
		var key: int = item[0]
		var button := Button.new()
		button.text = item[1]
		button.custom_minimum_size = Vector2(76,46)
		button.button_down.connect(func(): held[key] = true)
		button.button_up.connect(func(): held.erase(key))
		pad.add_child(button)

func moving(key: int) -> float:
	return float(Input.is_physical_key_pressed(key) or held.has(key))

func dispatch() -> void:
	dispatched = true
	dispatch_button.disabled = true
	status.text = "Cart en route to Jaladurga."

func restart() -> void:
	moved = 0.0
	dispatched = false
	dispatch_button.disabled = false
	cart.position = DEPOT
	for pivot in wheels:
		pivot.rotation.z = 0.0
	for limb in ox_legs:
		limb.rotation.z = 0.0
	status.text = "Cart back at the western granary."

func toggle_camera() -> void:
	tactical = not tactical
	camera_button.text = "Ground view" if tactical else "Tactical view"
	status.text = "Q / E: rotate map   ·   C: switch view" if tactical else "W A S D: walk   ·   Q / E: turn   ·   C: switch view"
	update_camera()

func update_camera() -> void:
	if tactical:
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 46.0
		camera.position = Vector3(sin(orbit)*43,37,cos(orbit)*43)
		camera.look_at(Vector3(0,0,0))
	else:
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		camera.fov = 69.0
		camera.position = walk_position
		var direction := Vector3(-sin(walk_yaw),-0.045,-cos(walk_yaw))
		camera.look_at(walk_position+direction)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_C:
		toggle_camera()

func _process(delta: float) -> void:
	var turn := moving(KEY_E) - moving(KEY_Q)
	if tactical:
		orbit += turn * delta * .80
	else:
		walk_yaw -= turn * delta
		var forward := Vector3(-sin(walk_yaw),0,-cos(walk_yaw))
		var right := forward.cross(Vector3.UP)
		var stride := forward * (moving(KEY_W)-moving(KEY_S))
		stride += right * (moving(KEY_D)-moving(KEY_A))
		var next := walk_position+stride.normalized()*delta*4.0
		if absf(next.x)>=4.05 or absf(next.z)<=1.4:
			walk_position = next.clamp(Vector3(-29,1.8,-22),Vector3(25,1.8,22))
	update_camera()
	move_cart(delta)

func move_cart(delta: float) -> void:
	if not dispatched:
		return
	var route_length: float = ROUTE[0].distance_to(ROUTE[-1])
	moved = minf(route_length,moved+delta*1.65)
	cart.position.x = DEPOT.x+moved
	for pivot in wheels:
		pivot.rotation.z = -moved/.44
	for index in range(ox_legs.size()):
		ox_legs[index].rotation.z = sin(moved*6.6+PI*index)*.23
	if moved >= route_length:
		dispatched = false
		for limb in ox_legs:
			limb.rotation.z = 0.0
		status.text = "Delivered. The cart has reached Jaladurga."

func run_smoke_test() -> void:
	assert(camera.projection == Camera3D.PROJECTION_ORTHOGONAL)
	toggle_camera()
	assert(camera.projection == Camera3D.PROJECTION_PERSPECTIVE)
	dispatch()
	move_cart(30.0)
	assert(is_equal_approx(cart.position.x,ROUTE[-1].x))
	assert(not dispatched)
	restart()
	assert(cart.position == DEPOT)
	print("Jaladurga scene, both cameras, cart delivery and restart passed.")
	get_tree().quit()
