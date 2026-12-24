extends Node3D
## Deterministic 6 km × 6 km terrain; world units are metres.
const SIZE := 6000.0
const HALF := 3000.0
const TILE := 1000.0
const RES := 32
const WATER_LEVEL := 9.5

var noise := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var terrain_material := StandardMaterial3D.new()
var tree_count: int = 0
var terrain_tiles: int = 0

func _ready() -> void:
	noise.seed = 10327
	noise.frequency = 0.00055
	noise.fractal_octaves = 4
	detail.seed = 501
	detail.frequency = 0.007
	detail.fractal_octaves = 3
	terrain_material.vertex_color_use_as_albedo = true
	terrain_material.roughness = 0.95
	_build_terrain()
	_build_river()
	_build_vegetation()

func river_x(z: float) -> float:
	return 510.0 * sin(z / 1020.0) + 215.0 * sin(z / 530.0 + 0.7) - 440.0

func river_width(z: float) -> float:
	return 105.0 + 30.0 * sin(z / 720.0 + 0.3) + 15.0 * sin(z / 290.0)

func height_at(x: float, z: float) -> float:
	var river_distance: float = abs(x - river_x(z))
	var width: float = river_width(z)
	var plains: float = 21.0 + noise.get_noise_2d(x, z) * 17.0 + detail.get_noise_2d(x, z) * 2.0
	var hills: float = 520.0 * exp(-pow((x + 2800.0) / 1150.0, 2.0)) * (0.6 + 0.4 * (sin(z / 760.0) + 1.0) * 0.5)
	hills += 330.0 * exp(-pow((z + 2800.0) / 980.0, 2.0)) * (0.7 + 0.3 * sin(x / 820.0 + 0.7))
	hills += 190.0 * exp(-pow((x - 2700.0) / 680.0, 2.0)) * (0.6 + 0.4 * sin(z / 850.0))
	hills *= 0.85 + 0.35 * noise.get_noise_2d(x * 2.0, z * 2.0)
	var bank: float = smoothstep(width * 0.74, width * 1.35, river_distance)
	var bed: float = 1.0 + 3.8 * pow(clampf(river_distance / width, 0.0, 1.0), 2.0)
	return lerpf(bed, plains + hills, bank)

func _normal_at(x: float, z: float, step: float) -> Vector3:
	return Vector3(height_at(x-step,z)-height_at(x+step,z), 2.0*step, height_at(x,z-step)-height_at(x,z+step)).normalized()

func _terrain_color(x: float, z: float, h: float, normal: Vector3) -> Color:
	var d: float = abs(x-river_x(z))/river_width(z)
	var n: float = noise.get_noise_2d(x*3.7,z*3.7) * 0.5 + 0.5
	var f: float = detail.get_noise_2d(x,z) * 0.5 + 0.5
	var color: Color = Color("#375628").lerp(Color("#77964a"), n)
	color = color.lerp(Color("#54763c"), f * 0.28)
	if h > 220.0:
		color = color.lerp(Color("#696b58"), smoothstep(220.0,510.0,h)*0.55)
	if normal.y < 0.88:
		color = color.lerp(Color("#777666"), smoothstep(0.88,0.55,normal.y)*0.85)
	if d < 1.45:
		color = Color("#766748").lerp(color, smoothstep(0.98,1.45,d))
	return color

func _build_terrain() -> void:
	for tz in range(6):
		for tx in range(6):
			var vertices := PackedVector3Array()
			var normals := PackedVector3Array()
			var colors := PackedColorArray()
			var indices := PackedInt32Array()
			var origin := Vector2(-HALF+tx*TILE,-HALF+tz*TILE)
			for iz in range(RES+1):
				for ix in range(RES+1):
					var x := origin.x+float(ix)*TILE/RES
					var z := origin.y+float(iz)*TILE/RES
					var h := height_at(x,z)
					var n := _normal_at(x,z,5.0)
					vertices.append(Vector3(x,h,z))
					normals.append(n)
					colors.append(_terrain_color(x,z,h,n))
			for iz in range(RES):
				for ix in range(RES):
					var a := iz*(RES+1)+ix
					var b := a+1
					var c := a+(RES+1)
					var d := c+1
					indices.append_array(PackedInt32Array([a,b,c,b,d,c]))
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = vertices
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_COLOR] = colors
			arrays[Mesh.ARRAY_INDEX] = indices
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			var patch := MeshInstance3D.new()
			patch.name = "Terrain_%d_%d" % [tx,tz]
			patch.mesh = mesh
			patch.material_override = terrain_material
			patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(patch)
			terrain_tiles += 1

func _build_river() -> void:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var ns := PackedVector3Array()
	var idx := PackedInt32Array()
	for i in range(241):
		var z := -HALF + float(i)*SIZE/240.0
		for side in [-1.0,1.0]:
			v.append(Vector3(river_x(z)+side*river_width(z)*1.16,WATER_LEVEL,z))
			ns.append(Vector3.UP)
			uv.append(Vector2((side+1.0)*0.5,z/400.0))
		if i < 240:
			var a := i*2
			idx.append_array(PackedInt32Array([a,a+1,a+2,a+1,a+3,a+2]))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = ns
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	var water := MeshInstance3D.new()
	water.name = "River"
	water.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/water.gdshader")
	water.material_override = mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)

func _mesh_batch(mesh: Mesh, transforms: Array[Transform3D], colors: Array[Color]) -> void:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i in range(transforms.size()):
		multimesh.set_instance_transform(i,transforms[i])
		multimesh.set_instance_color(i,colors[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	instance.material_override = material
	add_child(instance)

func _build_vegetation() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 40823
	var trunks: Array[Transform3D] = []
	var leaves: Array[Transform3D] = []
	var trunk_colors: Array[Color] = []
	var leaf_colors: Array[Color] = []
	# Clustered woodland, keep the central building plain largely open.
	for i in range(12600):
		var x := rng.randf_range(-HALF+20,HALF-20)
		var z := rng.randf_range(-HALF+20,HALF-20)
		var h := height_at(x,z)
		var cluster := noise.get_noise_2d(x*2.3+1000,z*2.3-800)
		if abs(x-river_x(z)) < river_width(z)*1.65 or h>470.0 or _normal_at(x,z,8).y<0.78:
			continue
		if cluster < 0.03 and rng.randf()>0.04:
			continue
		if abs(x-850)<720 and abs(z)<1000 and rng.randf()>0.10:
			continue
		var height := rng.randf_range(15.0,27.0)
		var angle := rng.randf_range(0,TAU)
		var rotation := Basis(Vector3.UP,angle)
		trunks.append(Transform3D(rotation.scaled(Vector3(height*0.065,height*0.55,height*0.065)),Vector3(x,h+height*0.275,z)))
		trunk_colors.append(Color("#63503a").lerp(Color("#887459"),rng.randf()*0.6))
		var green := Color("#244b27").lerp(Color("#557d37"),rng.randf())
		leaves.append(Transform3D(rotation.scaled(Vector3(height*0.63,height*0.70,height*0.63)),Vector3(x,h+height*0.62,z)))
		leaf_colors.append(green)
		leaves.append(Transform3D(rotation.scaled(Vector3(height*0.44,height*0.53,height*0.44)),Vector3(x+height*0.10,h+height*0.84,z-height*0.09)))
		leaf_colors.append(green.lightened(0.07))
		tree_count += 1
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.28
	trunk.bottom_radius = 0.5
	trunk.height = 1.0
	trunk.radial_segments = 5
	trunk.rings = 1
	var crown := SphereMesh.new()
	crown.radius = 0.5
	crown.height = 1.0
	crown.radial_segments = 7
	crown.rings = 4
	_mesh_batch(trunk,trunks,trunk_colors)
	_mesh_batch(crown,leaves,leaf_colors)
