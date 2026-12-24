extends Node3D
## Original skyline diorama used only by the main menu.
var rng := RandomNumberGenerator.new()

func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.84
	return m

func _box(center: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = center
	instance.material_override = material
	add_child(instance)
	return instance

func _ready() -> void:
	rng.seed = 9431
	var asphalt := _mat(Color("#51575a"))
	var turf := _mat(Color("#647f47"))
	var stone := _mat(Color("#acaaa0"))
	var river := _mat(Color("#346879"))
	river.roughness = 0.25
	var roof := _mat(Color("#7d8588"))
	var facade := ShaderMaterial.new()
	facade.shader = preload("res://scripts/facade.gdshader")
	_box(Vector3(0,-2,0),Vector3(3250,4,2530),turf)
	_box(Vector3(-690,1,0),Vector3(265,3,2530),river)
	_box(Vector3(-842,2,0),Vector3(32,4,2530),stone)
	_box(Vector3(-538,2,0),Vector3(32,4,2530),stone)
	for z in [-680.0,380.0]:
		_box(Vector3(-690,10,z),Vector3(345,16,36),asphalt)
	var positions: Array[Transform3D] = []
	var colors: Array[Color] = []
	var tree_transforms: Array[Transform3D] = []
	var tree_colors: Array[Color] = []
	for ix in range(12):
		for iz in range(10):
			var x := -1350.0+ix*245.0
			var z := -1070.0+iz*225.0
			if absf(x+690)<204:
				continue
			_box(Vector3(x,1,z),Vector3(235,2,215),asphalt)
			_box(Vector3(x,2,z),Vector3(205,3,185),stone)
			if rng.randf()<0.14:
				_box(Vector3(x,4,z),Vector3(190,4,171),turf)
				for n in range(18):
					var pos := Vector3(x+rng.randf_range(-82,82),13,z+rng.randf_range(-70,70))
					tree_transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(12,19,12)),pos))
					tree_colors.append(Color("#315b37").lerp(Color("#7a9a4e"),rng.randf()))
				continue
			for bx in [-1.0,1.0]:
				for bz in [-1.0,1.0]:
					var central := exp(-Vector2(x-140,z+160).length_squared()/900000.0)
					var height := rng.randf_range(18.0,75.0) + central*rng.randf_range(55.0,240.0)
					var width := rng.randf_range(47.0,77.0)
					var depth := rng.randf_range(45.0,67.0)
					var pos := Vector3(x+bx*50.0,4.0+height/2.0,z+bz*44.0)
					positions.append(Transform3D(Basis.IDENTITY.scaled(Vector3(width,height,depth)),pos))
					colors.append(Color("#989f9e").lerp(Color("#d6cdb9"),rng.randf()).lerp(Color("#7e9da9"),rng.randf()*0.55))
					if height>165.0:
						_box(Vector3(pos.x,height+10.0,pos.z),Vector3(width*0.56,12,depth*0.56),roof)
			for n in range(4):
				var pos := Vector3(x-90.0+n*60.0,9.0,z-95.0)
				tree_transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(8,13,8)),pos))
				tree_colors.append(Color("#456d37"))
	var unit_box := BoxMesh.new()
	unit_box.size = Vector3.ONE
	_batch(unit_box,positions,colors,facade)
	var tree_mesh := SphereMesh.new()
	tree_mesh.radius = 0.5
	tree_mesh.height = 1
	tree_mesh.radial_segments = 8
	tree_mesh.rings = 4
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	_batch(tree_mesh,tree_transforms,tree_colors,m)
	var camera := Camera3D.new()
	camera.position = Vector3(1480,1230,2020)
	camera.fov = 54
	camera.far = 9000
	add_child(camera)
	camera.look_at(Vector3(0,60,-160))
	camera.make_current()

func _batch(mesh: Mesh,t: Array[Transform3D],colors: Array[Color],material: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = t.size()
	for i in range(t.size()):
		mm.set_instance_transform(i,t[i])
		mm.set_instance_color(i,colors[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = mm
	instance.material_override = material
	add_child(instance)
