extends Node3D

const PLATE := preload("res://art/alpine_lake.png")
const HEIGHT := 14.0
const VFOV := 49.0
const FRAME := 16.0/9.0
const SHORE := .684
const EDGE := .846
const LAND_COLUMNS := 160
const LAND_LEFT := -.34
const LAND_RIGHT := 1.34
# Waterline traced on the source panorama, including the inlet left of the pier.
const FAR_WATERLINE := [
	Vector2(0.,.688), Vector2(.09,.686), Vector2(.207,.685),
	Vector2(.234,.683), Vector2(.26,.679), Vector2(.293,.681),
	Vector2(.35,.682), Vector2(.50,.683), Vector2(.60,.684),
	Vector2(.71,.686), Vector2(.82,.682), Vector2(.94,.686), Vector2(1.,.687)
]
# Centres and radii in panorama UVs, following the wooded banks.
const WOODLAND := [
	Vector4(.071,.647,.094,.015), Vector4(.165,.659,.035,.009),
	Vector4(.383,.629,.052,.015), Vector4(.488,.650,.05,.012),
	Vector4(.567,.630,.016,.012), Vector4(.693,.619,.043,.023),
	Vector4(.753,.648,.019,.012), Vector4(.950,.606,.055,.024),
]
var hillside_vertices := PackedVector3Array()
var bank_vertices := PackedVector3Array()
const RIDGE := [.49,.48,.495,.47,.487,.447,.428,.46,.468,.461,.448,.387,.38,.372,.385,.361,.329,.326,.34,.355,.374,.393,.385,.362,.345,.324,.34,.315]
var camera := Camera3D.new()
var reflection := SubViewport.new()
var mirrored := Camera3D.new()
var water := ShaderMaterial.new()
var waterfall := ShaderMaterial.new()
var rng := RandomNumberGenerator.new()
var clock_time := 0.0

func _ready() -> void:
	rng.seed = 17011983
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#8eaccc")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#c4d4dc")
	env.ambient_light_energy = .9
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-29,-54,0)
	sun.light_color = Color("#ffdda4")
	sun.shadow_enabled = true
	add_child(sun)
	var photo := StandardMaterial3D.new()
	photo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	photo.albedo_texture = PLATE
	photo.cull_mode = BaseMaterial3D.CULL_DISABLED
	for layer in [0,1,2]:
		_make_land(layer,photo)
	_plant_forest()
	_make_cabin()
	_make_waterfall()
	reflection.size = Vector2i(640,360)
	reflection.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(reflection)
	reflection.world_3d = get_world_3d()
	reflection.add_child(mirrored)
	mirrored.cull_mask = 1
	mirrored.current = true
	add_child(camera)
	camera.current = true
	for cam in [camera,mirrored]:
		cam.fov = VFOV
		cam.far = 1700
	water.shader = preload("res://scripts/valley/water.gdshader")
	water.set_shader_parameter("mirror",reflection.get_texture())
	water.set_shader_parameter("panorama", PLATE)
	water.set_shader_parameter("reference_height", HEIGHT)
	var vertical_scale := 0.5 / tan(deg_to_rad(VFOV * 0.5))
	water.set_shader_parameter("projection_scale", Vector2(vertical_scale / FRAME, vertical_scale))
	_make_lake()
	_update_camera()

func _project(u: float,v: float,depth: float) -> Vector3:
	var half_height := depth*tan(deg_to_rad(VFOV*.5))
	return Vector3((u-.5)*2*half_height*FRAME,HEIGHT-(v-.5)*2*half_height,-depth)

func _ground_depth(v: float) -> float:
	return HEIGHT/(2*(v-.5)*tan(deg_to_rad(VFOV*.5)))

func _shore_v(u: float) -> float:
	for i in range(1, FAR_WATERLINE.size()):
		var a: Vector2 = FAR_WATERLINE[i-1]
		var b: Vector2 = FAR_WATERLINE[i]
		if u <= b.x:
			return remap(u, a.x, b.x, a.y, b.y)
	return FAR_WATERLINE.back().y

func _make_lake() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(LAND_COLUMNS + 1):
		var u := lerpf(LAND_LEFT, LAND_RIGHT, float(i) / LAND_COLUMNS)
		# Copy the actual terrain edge so the two meshes meet at every column.
		var edge := hillside_vertices[hillside_vertices.size() - LAND_COLUMNS - 1 + i]
		surface.set_uv(Vector2(u, 0.))
		surface.add_vertex(edge)
		surface.set_uv(Vector2(u, 1.))
		surface.add_vertex(_project(u, EDGE + .04, _ground_depth(EDGE + .04)))
		if i > 0:
			var n := 2*i
			for index in [n-2,n-1,n,n,n-1,n+1]:
				surface.add_index(index)
	_mesh(surface.commit(),water,Vector3.ZERO).layers = 2

func _ridge(u: float) -> float:
	var k := clampf(u,0,1)*(RIDGE.size()-1)
	return lerpf(RIDGE[int(k)],RIDGE[mini(int(k)+1,RIDGE.size()-1)],fmod(k,1.))

func _terrain_depth(u: float,t: float) -> float:
	var crest := 255.+105.*pow(sin(u*8.+.8),2)
	var rough := sin(PI*t)*(6.*sin(u*44.+t*5.)+3.*sin(u*93.-t*9.))
	return lerpf(crest,_ground_depth(SHORE),smoothstep(0.,1.,t))+rough

func _make_land(layer: int,mat: Material) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := LAND_COLUMNS
	var ny := 48 if layer == 1 else 12
	for j in range(ny+1):
		var t := float(j)/ny
		for i in range(nx+1):
			var u := lerpf(LAND_LEFT,LAND_RIGHT,float(i)/nx)
			var tex_u := 1.-absf(fposmod(u,2.)-1.)
			var v: float
			var d: float
			var tex_v: float
			if layer == 0:
				v = lerpf(-.4,.94,t)
				tex_v = clampf(v,0.,1.)
				d = 880.
			elif layer == 1:
				v = lerpf(_ridge(tex_u)-.047,SHORE+.003,t)
				d = _terrain_depth(tex_u,t)
				var blend := smoothstep(.96, 1., t)
				var shore := _shore_v(tex_u)
				v += blend * (shore - (SHORE+.003))
				d += blend * (_ground_depth(shore) - _ground_depth(SHORE))
				tex_v = v
			else:
				v = lerpf(EDGE,1.68,t)
				d = _ground_depth(v) + sin(PI*t)*.7*sin(u*37.)
				tex_v = 1.-absf(fposmod(v-EDGE,(1.-EDGE)*2.)-(1.-EDGE))
			surface.set_uv(Vector2(tex_u,tex_v))
			var vertex := _project(u,v,d)
			if layer == 2:
				vertex.y += .05+minf(t*12.,1.)*(.48+.12*sin(u*37.))
				bank_vertices.append(vertex)
			elif layer == 1:
				hillside_vertices.append(vertex)
			surface.add_vertex(vertex)
			if j and i:
				var n := j*(nx+1)+i
				for index in [n-nx-2,n-1,n,n-nx-2,n,n-nx-1]:
					surface.add_index(index)
	_mesh(surface.commit(),mat,Vector3.ZERO)

func _mesh(mesh: Mesh,mat: Material,at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = mat
	instance.position = at
	add_child(instance)
	return instance

func _wood(col: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col)
	m.roughness = .94
	return m

func _box(at: Vector3,size: Vector3,mat: Material) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	return _mesh(shape,mat,at)

func _make_cabin() -> void:
	var base := _project(.617,SHORE,_ground_depth(SHORE))
	var logs := _wood("#7a5239")
	var roof := _wood("#57483d")
	var photo_mat := ShaderMaterial.new()
	photo_mat.shader = preload("res://scripts/valley/cabin.gdshader")
	photo_mat.set_shader_parameter("plate",PLATE)
	_box(base+Vector3(0,1.45,0),Vector3(6.1,2.9,3.5),photo_mat)
	for side in [-1,1]:
		var panel := _box(base+Vector3(side*1.67,3.45,0),Vector3(3.85,.2,4.2),photo_mat)
		panel.rotation.z = -side*.42
	_box(base+Vector3(-2,.25,3.),Vector3(8,.22,1.4),logs)
	for x in [-5.,-2.,1.]:
		_box(base+Vector3(x,.34,3.55),Vector3(.17,1.4,.17),roof)

func _land_point(vertices: PackedVector3Array, u: float, t: float) -> Vector3:
	# Use the same diagonal and corner positions as the visible terrain.
	var stride := LAND_COLUMNS + 1
	var rows := floori(float(vertices.size()) / stride) - 1
	var x := clampf(inverse_lerp(LAND_LEFT, LAND_RIGHT, u), 0., 1.) * LAND_COLUMNS
	var y := clampf(t, 0., 1.) * rows
	var col := mini(floori(x), LAND_COLUMNS - 1)
	var row := mini(floori(y), rows - 1)
	var index := row * stride + col
	var dx := x - col
	var dy := y - row
	var a := vertices[index]
	var diagonal := vertices[index + stride + 1]
	if dy > dx:
		return a*(1.-dy) + vertices[index+stride]*(dy-dx) + diagonal*dx
	return a*(1.-dx) + vertices[index+1]*(dx-dy) + diagonal*dy

func _pine_core(tree: SurfaceTool, levels: Array[Vector2], color: Color) -> void:
	# Closed trunk and central foliage connect the branch whorls up to a single tip.
	for j in range(1, levels.size()):
		var lower := levels[j-1]
		var upper := levels[j]
		for i in 9:
			var a := Vector3(cos(i*TAU/9.),0,sin(i*TAU/9.))
			var b := Vector3(cos((i+1)*TAU/9.),0,sin((i+1)*TAU/9.))
			var lo_a := Vector3.UP*lower.y + a*lower.x
			var lo_b := Vector3.UP*lower.y + b*lower.x
			var hi_a := Vector3.UP*upper.y + a*upper.x
			var hi_b := Vector3.UP*upper.y + b*upper.x
			for point in [lo_a, lo_b, hi_a]:
				tree.set_color(color)
				tree.add_vertex(point)
			if upper.x > 0.:
				for point in [lo_b, hi_b, hi_a]:
					tree.set_color(color)
					tree.add_vertex(point)

func _plant_forest() -> void:
	var tree := SurfaceTool.new()
	tree.begin(Mesh.PRIMITIVE_TRIANGLES)
	_pine_core(tree,[Vector2(.023,-.04),Vector2(.018,.28),Vector2(.002,.94)],Color("#695645"))
	_pine_core(tree,[Vector2(.11,.16),Vector2(.13,.23),Vector2(.07,.59),Vector2(.031,.81),Vector2(.016,.92),Vector2(0,1.)],Color("#3c5944"))
	for tier in range(12):
		var y := .10+tier*.07
		for b in range(13):
			var a := b*TAU/13.+tier*.61+rng.randf_range(-.1,.1)
			var r := (1.-y)*rng.randf_range(.21,.32)
			var axis := Vector3(cos(a),0,sin(a))
			var cross_axis := Vector3(-axis.z,0,axis.x)
			var tip := Vector3.UP*y+axis*r
			var stem := Vector3.UP*(y+.15*(1.-y)+.025)
			var mid := stem.lerp(tip,.55)+Vector3.UP*.015
			var wing := cross_axis*r*.47
			for tri in [[stem,mid+wing,tip],[stem,tip,mid-wing]]:
				var c := Color("#284d42").lerp(Color("#66805b"),rng.randf()*.56+tier*.021)
				for pt: Vector3 in tri:
					tree.set_color(c)
					tree.add_vertex(pt)
	tree.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color("#637265")
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tree.commit()
	mm.instance_count = 248
	for i in range(mm.instance_count):
		var pos: Vector3
		var h: float
		if i < 18:
			var u := rng.randf_range(-.12,.12) if i%2 else rng.randf_range(.90,1.16)
			pos = _land_point(bank_vertices,u,rng.randf_range(.06,.28))
			h = rng.randf_range(3.,6.)
		else:
			var patch: Vector4 = WOODLAND[rng.randi_range(0,WOODLAND.size()-1)]
			var offset := Vector2.from_angle(rng.randf()*TAU)*sqrt(rng.randf())
			var u := patch.x + offset.x*patch.z
			var v := patch.y + offset.y*patch.w
			var t := inverse_lerp(_ridge(absf(u))-.047,SHORE+.003,v)
			pos = _land_point(hillside_vertices,u,t)
			h = rng.randf_range(1.3,3.)
		mm.set_instance_transform(i,Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*h),pos))
	var grove := MultiMeshInstance3D.new()
	grove.multimesh = mm
	grove.material_override = mat
	add_child(grove)

func _make_waterfall() -> void:
	var ribbon := SurfaceTool.new()
	ribbon.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(25):
		var t := j/24.
		var u := lerpf(.842,.832,t)
		var v := lerpf(.437,.608,t)
		var land_t := inverse_lerp(_ridge(u)-.047,SHORE+.003,v)
		for edge in [0.,1.]:
			ribbon.set_uv(Vector2(edge,t))
			ribbon.add_vertex(_project(u+(edge-.5)*.011,v,_terrain_depth(u,land_t)-.9))
		if j:
			for k in [j*2-2,j*2,j*2+1,j*2-2,j*2+1,j*2-1]:
				ribbon.add_index(k)
	waterfall.shader = preload("res://scripts/valley/falls.gdshader")
	_mesh(ribbon.commit(),waterfall,Vector3.ZERO)

func _update_camera() -> void:
	# A slow lateral drift reveals the shoreline depth while aiming stays steady.
	camera.position = Vector3(1.25*sin(clock_time*TAU/34.),HEIGHT,0.)
	camera.look_at(Vector3(0,HEIGHT,-130))
	mirrored.position = camera.position*Vector3(1,-1,1)
	var direction := -camera.basis.z*Vector3(1,-1,1)
	mirrored.look_at(mirrored.position+direction)

func advance(delta: float) -> void:
	clock_time += delta
	_update_camera()
	water.set_shader_parameter("seconds",clock_time)
	waterfall.set_shader_parameter("seconds",clock_time)

