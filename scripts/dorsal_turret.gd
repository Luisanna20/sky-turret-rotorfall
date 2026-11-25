extends SubViewport

const FRAME_SIZE := Vector2(256, 240)
const MUZZLE_Z := 99.0
const HALF_SPACING := 25.0
const FLASH_TIME := 0.055

var camera := Camera3D.new()
var carriage := Node3D.new()
var cradle := Node3D.new()
var guns: Array[Node3D] = []
var jacket := ShaderMaterial.new()

func _ready() -> void:
	size = Vector2i(FRAME_SIZE)
	transparent_bg = true
	own_world_3d = true
	msaa_3d = Viewport.MSAA_2X
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = FRAME_SIZE.y
	camera.far = 650.0
	camera.rotation.x = -0.18
	camera.position = camera.basis.z * 300.0
	camera.current = true
	var environment := Environment.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#dedbce")
	environment.ambient_light_energy = 0.85
	camera.environment = environment
	var light := DirectionalLight3D.new()
	add_child(light)
	light.rotation_degrees = Vector3(-47, 33, 0)
	light.light_color = Color("#ffdfb3")
	light.light_energy = 1.1
	add_child(carriage)
	carriage.add_child(cradle)
	var frame := _finish("#747f6b")
	var shadow := _finish("#2b3536")
	var glass := _finish("#557c87")
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color.a = 0.49
	glass.roughness = 0.17
	# Two open meridian channels run from the front sill to the crown.
	# The glass and frame are actual surfaces and occlude the internal gun gear.
	var cuts := [-1.0, -0.79, -0.54, -0.32, 0.32, 0.54, 0.79, 1.0]
	for i in range(cuts.size()-1):
		var lower: float = cuts[i]
		var upper: float = cuts[i+1]
		var start := 1.72 if i == 2 or i == 4 else 0.0
		_panel(lower, upper, start, PI, glass)
		if start > 0.0:
			_panel(lower, upper, start, start+0.05, frame, 1.006)
		_panel(lower, upper, 2.47, 2.51, frame, 1.007)
	for edge: float in cuts.slice(1,-1):
		_panel(edge-0.024, edge+0.024, 0.0, PI, frame, 1.01)
	var sill := _cylinder(carriage, 58, 7, Vector3(0,-2,0), frame)
	sill.scale.z = 0.92
	_cylinder(carriage, 56.3, 0.6, Vector3(0,1.7,0), shadow).scale.z = 0.92
	_cylinder(carriage, 58.5, 3, Vector3(0,-6.4,0), shadow).scale.z = 0.92
	_box(carriage, Vector3(33,22,24), Vector3(0,8,-6), shadow)
	var brass := _finish("#b7a070")
	var steel := _finish("#465053")
	jacket.shader = preload("res://scripts/barrel_jacket.gdshader")
	for side in [-1,1]:
		var gun := Node3D.new()
		cradle.add_child(gun)
		guns.append(gun)
		gun.position.x = side * HALF_SPACING
		_box(gun, Vector3(9,12,41), Vector3(0,0,19), steel)
		var sleeve := _cylinder(gun, 3.2, 59, Vector3(0,0,68), jacket)
		sleeve.rotation.x = PI/2
		_cylinder(gun, 3.6, 3, Vector3(0,0,MUZZLE_Z-1.5), shadow).rotation.x = PI/2
		_cylinder(gun, 1.85, 0.4, Vector3(0,0,MUZZLE_Z), _finish("#141a19")).rotation.x = PI/2
		for i in range(9):
			var t := i/8.0
			_box(carriage, Vector3(5.5,2.2,3.1), Vector3(side*(HALF_SPACING-5-8*t),17-15*t,-1-17*t), brass)

func _finish(hex: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(hex)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.57
	return m

func _mesh(parent: Node3D, shape: Mesh, pos: Vector3, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.material_override = material
	parent.add_child(part)
	part.position = pos
	return part

func _box(parent: Node3D, dimensions: Vector3, pos: Vector3, material: Material) -> void:
	var shape := BoxMesh.new()
	shape.size = dimensions
	_mesh(parent,shape,pos,material)

func _cylinder(parent: Node3D, radius: float, length: float, pos: Vector3, material: Material) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = length
	shape.radial_segments = 48 if radius > 10 else 12
	shape.rings = 0
	return _mesh(parent,shape,pos,material)

func _panel(left: float, right: float, start: float, end: float, material: Material, offset := 1.0) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := maxi(1, ceili((right-left)*12))
	var ny := maxi(1, ceili((end-start)*9))
	for i in range(nx):
		for j in range(ny):
			for corner: Vector2i in [Vector2i(0,0),Vector2i(0,1),Vector2i(1,1),Vector2i(0,0),Vector2i(1,1),Vector2i(1,0)]:
				var x := lerpf(left,right,float(i+corner.x)/nx)
				var a := lerpf(start,end,float(j+corner.y)/ny)
				var r := sqrt(maxf(0,1-x*x))
				var unit := Vector3(x, r*sin(a), r*cos(a))
				var radii := Vector3(58,57,52)
				surface.set_normal((unit/radii).normalized())
				surface.add_vertex(unit*radii*offset)
	_mesh(carriage,surface.commit(),Vector3.ZERO,material)

func pose(direction: Vector2, side: float, flash: float, heat: float) -> void:
	var axis := camera.basis * Vector3(direction.x,-direction.y,0.50).normalized()
	carriage.rotation.y = atan2(axis.x,axis.z)
	cradle.rotation.x = -asin(clampf(axis.y,-1,1))
	for i in range(2):
		guns[i].position.z = -3.5*flash/FLASH_TIME if i*2-1 == side else 0.0
	jacket.set_shader_parameter("heat",heat)

func tip(side: float) -> Vector2:
	var gun := guns[0 if side < 0.0 else 1]
	return camera.unproject_position(gun.to_global(Vector3(0,0,MUZZLE_Z))) - FRAME_SIZE*0.5
