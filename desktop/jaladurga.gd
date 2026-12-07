extends Node3D

const GATE := Vector3(17, 0, 0)
const DEPOT := Vector3(-17, 0, 0)
const FORD := 9.0
const BANK := 5.2
const WATER_RESERVE := 55.0
const REPAIR_TIME := 4.5
const UNLOAD_TIME := 3.0
const CREW_HOME := Vector3(-12,0,-1.2)
const BRIDGE_WORKSITE := Vector3(-6,0,-1.2)
const FORD_POST := Vector3(7,0,9.0)

var engineer := Node3D.new()
var squads: Array[Node3D] = []
var squad_targets: Array[Vector3] = []
var squad_homes: Array[Vector3] = [Vector3(12,0,-3.6),Vector3(12,0,3.6)]
var unit_picker := OptionButton.new()
var post_button := Button.new()
var unit_status := Label.new()
var repair_ordered := false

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
var camera_zoom := 1.0
var drag_view := false
var walk_yaw := -PI / 2
var walk_position := Vector3(-13, 1.8, 3.8)
var camera := Camera3D.new()
var status := Label.new()
var camera_button := Button.new()
var hints := Label.new()
var dispatch_button := Button.new()
var held: Dictionary = {}
var bridge_deck := Node3D.new()
var bridge_debris := Node3D.new()
var bridge_open := true
var using_ford := false
var finished := false
var elapsed := 0.0
var repair_left := 0.0
var unloading := 0.0
var timber := 2
var course: Array[Vector3] = []
var bridge_button := Button.new()
var ford_button := Button.new()
var repair_button := Button.new()
var supplies := Label.new()
var performance_label := Label.new()
var perf_timer := 0.0
var hud_state: Array = []
var prop_batches := 0
var prop_instances := 0
var horse_heads: Array[Node3D] = []
var stable_time := 0.0

func _ready() -> void:
	rng.seed = 24662
	prepare_materials()
	make_light()
	make_land()
	make_fort()
	make_market()
	make_cart()
	make_garrison()
	add_child(engineer)
	engineer.position = CREW_HOME
	for z in [-.42,.42]:
		block(Vector3(0,.39,z),Vector3(.32,.82,.32),"wood",engineer)
		block(Vector3(0,.94,z),Vector3(.38,.57,.42),"linen",engineer)
		oval(Vector3(0,1.34,z),Vector3(.28,.33,.29),"skin",engineer)
		oval(Vector3(0,1.49,z),Vector3(.34,.18,.34),"cream",engineer)
	make_horse(Vector3(-10,0,4.35),0.18)
	make_horse(Vector3(-7.3,0,-4.1),-0.34)
	add_child(camera)
	camera.current = true
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.far = 150.0
	make_interface()
	update_camera()
	if "--smoke-test" in OS.get_cmdline_user_args():
		run_smoke_test()
	elif "--cadence-test" in OS.get_cmdline_user_args():
		run_cadence_test.call_deferred()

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
		"skin": make_material(Color("#965e40"), 0.94, 0.0),
		"horse": make_material(Color("#754631"), 0.94, 0.35),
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
	var sphere := SphereMesh.new()
	sphere.radial_segments = 12
	sphere.rings = 7
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = .17
	trunk_mesh.bottom_radius = .28
	trunk_mesh.height = 2.5
	trunk_mesh.radial_segments = 15
	for side in [-1,1]:
		var stones: Array[Transform3D] = []
		var trunks: Array[Transform3D] = []
		var canopies: Array[Transform3D] = []
		block(Vector3(side * 20,-1.15,0),Vector3(32,2.1,70),"sand")
		block(Vector3(side * 19, -0.07,0),Vector3(30,0.12,3.8),"road")
		for index in range(45):
			var x: float = side * rng.randf_range(5.1,31.0)
			var z := rng.randf_range(-32.0,32.0)
			if absf(z) < 3.1 or (x > 12 and absf(z) < 8):
				continue
			var scale := Vector3(.48,.22,.34)*rng.randf_range(.6,2.4)
			var basis := Basis(Vector3.UP,rng.randf_range(0.0,TAU)).scaled_local(scale)
			stones.append(Transform3D(basis,Vector3(x,-.05,z)))
		for index in range(12):
			var z := rng.randf_range(5.0,30.0) * (-1 if index % 2 == 0 else 1)
			var position := Vector3(side*rng.randf_range(6.6,30),0,z)
			trunks.append(Transform3D(Basis(Vector3.BACK,rng.randf_range(-.18,.18)),position+Vector3(0,1.0,0)))
			for branch in range(5):
				var angle := TAU*branch/5.0
				var crown := position+Vector3(cos(angle)*.76,2.45+rng.randf(),sin(angle)*.76)
				canopies.append(Transform3D(Basis.from_scale(Vector3(1.55,1.05,1.35)),crown))
		add_prop_batch(sphere, "stone", stones)
		add_prop_batch(trunk_mesh, "wood", trunks)
		add_prop_batch(sphere, "leaves", canopies)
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
	add_child(bridge_deck)
	add_child(bridge_debris)
	bridge_debris.visible = false
	for side in [-1,1]:
		block(Vector3(side*4.05,-0.11,0),Vector3(1.0,0.44,4),"trim")
		block(Vector3(side*BANK,-0.08,FORD/2),Vector3(1.8,.14,FORD+2),"road")
		for index in range(3):
			var plank := block(Vector3(side*(4.1-index*.25),-.16,index*.17-.2),Vector3(.34,.17,2.1),"wood",bridge_debris)
			plank.rotation.z = side*index*.10
		for z in [-1.6,1.6]:
			block(Vector3(0,0.24,z),Vector3(9.4,.15,.13),"wood",bridge_deck)
			for x in [-4.3,-2.2,0,2.2,4.3]:
				block(Vector3(x,.08,z),Vector3(.17,1.05,.17),"wood",bridge_deck)
	for index in range(27):
		block(Vector3(-4.5+index*.34,-0.04,0),Vector3(.329,.18,3.05),"wood",bridge_deck)
	block(Vector3(0,-.32,FORD),Vector3(9.5,.19,2.8),"trim")
	for index in range(12):
		oval(Vector3(-4.4+index*.8,-.25,FORD+1.23),Vector3(.47,.25,.43),"stone")
		oval(Vector3(-4.4+index*.8,-.25,FORD-1.23),Vector3(.47,.25,.43),"stone")

func add_prop_batch(mesh: Mesh, surface: String, transforms: Array[Transform3D], scenery := true, parent: Node3D = self) -> void:
	if transforms.is_empty():
		return
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = mesh
	instances.instance_count = transforms.size()
	var bounds := mesh.get_aabb()
	var combined := transforms[0] * bounds
	for index in range(transforms.size()):
		instances.set_instance_transform(index,transforms[index])
		combined = combined.merge(transforms[index] * bounds)
	instances.custom_aabb = combined
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = instances
	batch.material_override = materials[surface]
	parent.add_child(batch)
	if scenery:
		prop_batches += 1
		prop_instances += transforms.size()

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

func make_garrison() -> void:
	var box := BoxMesh.new()
	var sphere := SphereMesh.new()
	sphere.radial_segments = 12
	sphere.rings = 7
	var shield := CylinderMesh.new()
	shield.radial_segments = 12
	for home in squad_homes:
		var squad := Node3D.new()
		add_child(squad)
		squad.position = home
		squads.append(squad)
		squad_targets.append(home)
		var ranks: Array[Vector3] = []
		for row in range(2):
			for file in range(3):
				ranks.append(Vector3(row * .88, 0, (file - 1) * .92))
		guard_part(box, "indigo", squad, ranks, Vector3(0,1.10,0), Vector3(.3,.72,.48))
		guard_part(box, "linen", squad, ranks, Vector3(-.02,.92,0), Vector3(.34,.17,.50))
		guard_part(sphere, "skin", squad, ranks, Vector3(0,1.57,0), Vector3(.28,.34,.30))
		guard_part(sphere, "cream", squad, ranks, Vector3(0,1.72,0), Vector3(.34,.19,.35))
		for side in [-1,1]:
			guard_part(box, "wood", squad, ranks, Vector3(0,.37,side*.13), Vector3(.15,.83,.14))
			guard_part(box, "skin", squad, ranks, Vector3(-.03,1.13,side*.29), Vector3(.15,.47,.13))
		guard_part(shield, "red", squad, ranks, Vector3(-.23,1.02,-.26), Vector3(.56,.08,.56), PI/2)
		guard_part(box, "wood", squad, ranks, Vector3(-.14,1.10,.33), Vector3(.045,2.13,.045))
		guard_part(sphere, "iron", squad, ranks, Vector3(-.14,2.22,.33), Vector3(.08,.23,.09))

func guard_part(mesh: Mesh, surface: String, squad: Node3D, ranks: Array[Vector3], offset: Vector3,
		dimensions: Vector3, tilt := 0.0) -> void:
	var basis := Basis(Vector3.BACK, tilt).scaled_local(dimensions)
	var transforms: Array[Transform3D] = []
	for position in ranks:
		transforms.append(Transform3D(basis,position+offset))
	add_prop_batch(mesh,surface,transforms,false,squad)

func make_horse(position: Vector3, heading: float) -> void:
	var horse := Node3D.new()
	add_child(horse)
	horse.position = position
	horse.rotation.y = heading
	oval(Vector3(0,1.05,0),Vector3(1.63,.66,.54),"horse",horse)
	for x in [-.54,.48]:
		for z in [-.19,.19]:
			block(Vector3(x,.46,z),Vector3(.12,.95,.12),"horse",horse)
			block(Vector3(x,.07,z),Vector3(.19,.13,.15),"iron",horse)
	var tail := oval(Vector3(-.84,.77,0),Vector3(.19,.75,.19),"wood",horse)
	tail.rotation.z = -.37
	block(Vector3(-.06,1.37,0),Vector3(.55,.13,.57),"red",horse)
	var head := Node3D.new()
	horse.add_child(head)
	head.position = Vector3(.53,1.10,0)
	horse_heads.append(head)
	var neck := oval(Vector3(.18,.29,0),Vector3(.37,.84,.34),"horse",head)
	neck.rotation.z = -.47
	var mane := oval(Vector3(.05,.46,0),Vector3(.16,.61,.23),"wood",head)
	mane.rotation.z = -.47
	oval(Vector3(.49,.59,0),Vector3(.54,.32,.29),"horse",head)
	oval(Vector3(.69,.53,0),Vector3(.24,.23,.25),"wood",head)
	for side in [-1,1]:
		oval(Vector3(.34,.77,side*.085),Vector3(.09,.24,.075),"horse",head)
		oval(Vector3(.47,.64,side*.14),Vector3(.064,.062,.047),"iron",head)

func make_interface() -> void:
	var overlay := CanvasLayer.new()
	add_child(overlay)
	var panel := PanelContainer.new()
	panel.position = Vector2(16,16)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("#1b3025bc")
	bg.border_color = Color("#dbc29392")
	bg.shadow_color = Color("#06130d83")
	bg.shadow_size = 9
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
	var orders := HBoxContainer.new()
	stack.add_child(orders)
	bridge_button.text = "Bridge"
	bridge_button.pressed.connect(func(): choose_route(false))
	orders.add_child(bridge_button)
	ford_button.text = "Ford"
	ford_button.pressed.connect(func(): choose_route(true))
	orders.add_child(ford_button)
	repair_button.text = "Repair · 2 timber"
	repair_button.pressed.connect(repair_bridge)
	var unit_orders := HBoxContainer.new()
	stack.add_child(unit_orders)
	for name in ["Engineers", "North squad", "South squad"]:
		unit_picker.add_item(name)
	unit_picker.item_selected.connect(func(_index): update_orders())
	unit_orders.add_child(unit_picker)
	unit_orders.add_child(repair_button)
	post_button.pressed.connect(order_squad)
	unit_orders.add_child(post_button)
	stack.add_child(unit_status)
	stack.add_child(supplies)
	status.text = "Deliver water to Jaladurga."
	stack.add_child(status)
	hints.text = "Right-drag: rotate  ·  Scroll: zoom  ·  C: camera"
	hints.add_theme_color_override("font_color",Color("#c1bba8"))
	hints.add_theme_font_size_override("font_size",12)
	stack.add_child(hints)
	performance_label.hide()
	stack.add_child(performance_label)
	var performance_button := Button.new()
	performance_button.text = "Performance"
	performance_button.pressed.connect(func(): performance_label.visible = not performance_label.visible)
	buttons.add_child(performance_button)
	update_orders()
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

func update_orders() -> void:
	var can_route := not finished and cart.position.x < -BANK + .01
	var repair_blocked := not dispatched or bridge_open or repair_ordered or timber < 2
	var selection := unit_picker.selected
	var squad := maxi(0,selection - 1)
	var deployed := squad_targets[squad] != squad_homes[squad]
	var ford_ready := ford_secured()
	var water_left := maxi(0,ceili(WATER_RESERVE-elapsed))
	var next_hud: Array = [can_route,using_ford,repair_blocked,water_left,timber,selection,deployed,ford_ready,repair_ordered,repair_left > 0.0,finished]
	if next_hud == hud_state:
		return
	hud_state = next_hud
	bridge_button.disabled = not can_route or not using_ford
	ford_button.disabled = not can_route or using_ford
	repair_button.visible = selection == 0
	repair_button.disabled = repair_blocked
	post_button.visible = selection > 0
	post_button.disabled = finished
	post_button.text = "Return to gate" if deployed else "Secure ford"
	unit_status.text = "Ford secured · faster crossing" if ford_ready else "Ford unguarded"
	if repair_ordered:
		unit_status.text += " · " + ("Repair underway" if repair_left > 0.0 else "Crew en route")
	supplies.text = "Water reserve %ss   ·   Timber %s   ·   Route: %s" % [water_left,timber,"Ford" if using_ford else "Bridge"]
	supplies.modulate = Color("#ffc88b") if water_left <= 12 else Color.WHITE

func choose_route(ford: bool) -> void:
	using_ford = ford
	if dispatched:
		set_course()
	status.text = "Cart routed via the ford." if ford else "Cart routed via the bridge."
	update_orders()

func repair_bridge() -> void:
	if not dispatched or bridge_open or repair_ordered or timber < 2:
		return
	timber -= 2
	repair_ordered = true
	status.text = "Engineers heading to the bridge."
	update_orders()

func order_squad() -> void:
	var index := unit_picker.selected - 1
	if index < 0 or finished:
		return
	var home := squad_homes[index]
	squad_targets[index] = FORD_POST + Vector3(index * 2.4,0,0) if squad_targets[index] == home else home
	update_orders()

func ford_secured() -> bool:
	for index in range(squads.size()):
		if squad_targets[index] != squad_homes[index] and squads[index].position == squad_targets[index]:
			return true
	return false

func move_units(delta: float) -> void:
	if finished:
		return
	for index in range(squads.size()):
		squads[index].position = squads[index].position.move_toward(squad_targets[index],2.65 * delta)
	if repair_ordered and repair_left == 0.0:
		engineer.position = engineer.position.move_toward(BRIDGE_WORKSITE,2.4 * delta)
		if engineer.position == BRIDGE_WORKSITE:
			repair_left = REPAIR_TIME
			status.text = "Engineers are repairing the bridge."

func set_bridge(open: bool) -> void:
	bridge_open = open
	bridge_deck.visible = open
	bridge_debris.visible = not open

func set_course() -> void:
	var crossing := FORD if using_ford else 0.0
	course = [Vector3(-BANK,0,cart.position.z), Vector3(-BANK,0,crossing),
		Vector3(BANK,0,crossing), Vector3(BANK,0,0), GATE]

func dispatch() -> void:
	dispatched = true
	dispatch_button.disabled = true
	set_course()
	status.text = "Cart en route to Jaladurga."
	update_orders()

func restart() -> void:
	moved = 0.0
	elapsed = 0.0
	unloading = 0.0
	repair_left = 0.0
	repair_ordered = false
	engineer.position = CREW_HOME
	engineer.reset_physics_interpolation()
	unit_picker.select(0)
	for index in range(squads.size()):
		squad_targets[index] = squad_homes[index]
		squads[index].position = squad_homes[index]
		squads[index].reset_physics_interpolation()
	timber = 2
	dispatched = false
	finished = false
	using_ford = false
	course.clear()
	set_bridge(true)
	dispatch_button.disabled = false
	cart.position = DEPOT
	cart.rotation.y = 0
	cart.reset_physics_interpolation()
	stop_legs()
	for pivot in wheels:
		pivot.rotation.z = 0.0
	status.text = "Cart back at the western granary."
	update_orders()

func toggle_camera() -> void:
	tactical = not tactical
	camera_button.text = "Ground view" if tactical else "Tactical view"
	hints.text = "Right-drag: rotate  ·  Scroll: zoom  ·  C: camera" if tactical else "WASD: walk  ·  Right-drag: look  ·  C: camera"
	update_camera()

func update_camera() -> void:
	if tactical:
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 46.0 / camera_zoom
		camera.position = Vector3(sin(orbit)*43,37,cos(orbit)*43)
		camera.look_at(Vector3(0,0,0))
	else:
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		camera.fov = clampf(69.0 / camera_zoom, 35.0, 88.0)
		camera.position = walk_position
		var direction := Vector3(-sin(walk_yaw),-0.045,-cos(walk_yaw))
		camera.look_at(walk_position+direction)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if not event.pressed:
			drag_view = false

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_RIGHT:
				drag_view = true
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				var factor := 1.12 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0/1.12
				camera_zoom = clampf(camera_zoom*factor, .75, 2.0)
				update_camera()
	elif event is InputEventMouseMotion and drag_view:
		if tactical:
			orbit -= event.relative.x*.008
		else:
			walk_yaw -= event.relative.x*.008
		update_camera()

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
		if absf(next.x)>=4.05 or (bridge_open and absf(next.z)<=1.4) or absf(next.z-FORD)<=1.2:
			walk_position = next.clamp(Vector3(-29,1.8,-22),Vector3(25,1.8,22))
	update_camera()
	update_orders()
	if performance_label.visible:
		perf_timer += delta
		if perf_timer >= .35:
			perf_timer = 0.0
			performance_label.text = "%s FPS · %.1f ms CPU · %s draws
%s Hz simulation · %s props / %s batches" % [
				Engine.get_frames_per_second(), Performance.get_monitor(Performance.TIME_PROCESS)*1000.0,
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
				Engine.physics_ticks_per_second, prop_instances, prop_batches,
			]

func _physics_process(delta: float) -> void:
	move_cart(delta)
	stable_time += delta
	for index in range(horse_heads.size()):
		horse_heads[index].rotation.z = sin(stable_time * 2.2 + index * 1.8) * .075

func stop_legs() -> void:
	for limb in ox_legs:
		limb.rotation.z = 0.0

func move_cart(delta: float) -> void:
	move_units(delta)
	if not dispatched:
		return
	var before := elapsed
	elapsed += delta
	if before < 3.5 and elapsed >= 3.5:
		set_bridge(false)
		status.text = "The bridge is out. Repair it or use the ford."
	if repair_left > 0.0:
		repair_left = maxf(0.0,repair_left-delta)
		if is_zero_approx(repair_left):
			repair_ordered = false
			set_bridge(true)
			status.text = "The bridge is open again."
	if elapsed >= WATER_RESERVE:
		dispatched = false
		finished = true
		stop_legs()
		status.text = "The fort ran out of water. Restart to try again."
		return
	if course.is_empty():
		unloading += delta
		if unloading >= UNLOAD_TIME:
			dispatched = false
			finished = true
			status.text = "Delivered. Jaladurga’s cistern is replenished."
		else:
			status.text = "Porters are unloading the water."
		return
	var target: Vector3 = course.front()
	if not using_ford and not bridge_open and cart.position.x <= -BANK+.01 and target.x > 0:
		stop_legs()
		return
	var offset := target - cart.position
	var speed := 2.45
	if using_ford and absf(cart.position.x) < BANK:
		speed = 2.10 if ford_secured() else 1.65
	if offset.length() <= speed*delta:
		moved += offset.length()
		cart.position = target
		course.pop_front()
	else:
		var step := offset.normalized()*speed*delta
		moved += step.length()
		cart.position += step
	if offset.length_squared() > .001:
		cart.rotation.y = atan2(-offset.z,offset.x)
	for pivot in wheels:
		pivot.rotation.z = -moved/.44
	for index in range(ox_legs.size()):
		ox_legs[index].rotation.z = sin(moved*6.6+PI*index)*.23
	if course.is_empty():
		stop_legs()

func run_smoke_test() -> void:
	assert(Engine.physics_ticks_per_second == 30)
	assert(prop_batches == 6 and prop_instances > 150)
	assert(horse_heads.size() == 2 and ox_legs.size() == 4)
	assert(camera.projection == Camera3D.PROJECTION_ORTHOGONAL)
	toggle_camera()
	assert(camera.projection == Camera3D.PROJECTION_PERSPECTIVE)
	dispatch()
	for step in range(165):
		move_cart(1.0/30.0)
	assert(not bridge_open and cart.position.x < 0)
	update_orders()
	repair_bridge()
	assert(repair_ordered and repair_left == 0.0)
	for step in range(900):
		move_cart(1.0/30.0)
	assert(finished and cart.position == GATE and timber == 0)
	restart()
	dispatch()
	for step in range(165):
		move_cart(1.0/30.0)
	choose_route(true)
	unit_picker.select(2)
	order_squad()
	for step in range(1200):
		move_cart(1.0/30.0)
	assert(finished and cart.position == GATE and not bridge_open and timber == 2 and ford_secured())
	restart()
	dispatch()
	for step in range(1680):
		move_cart(1.0/30.0)
	assert(finished and cart.position != GATE and elapsed >= WATER_RESERVE)
	restart()
	assert(cart.position == DEPOT and bridge_open)
	print("30 Hz simulation; %s scenery instances in %s batches. Both routes, failure and restart passed." % [prop_instances,prop_batches])
	get_tree().quit()


func run_cadence_test() -> void:
	dispatch()
	for step in range(180):
		await get_tree().physics_frame
	await get_tree().process_frame
	assert(not bridge_open and cart.position.x < 0 and not finished)
	print("cadence %.4f seconds x=%.4f" % [elapsed,cart.position.x])
	get_tree().quit()
