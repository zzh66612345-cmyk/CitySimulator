extends Node3D
## Deterministic 6 km × 6 km terrain; world units are metres.
const SIZE := 6000.0
const HALF := 3000.0
const TILE := 1000.0
const RES := 48
const TREE_MODEL = preload("res://scripts/trees.gd")
const WATER_LEVEL := 9.5

var noise := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var terrain_material := ShaderMaterial.new()
var tree_count: int = 0
var terrain_tiles: int = 0
var tree_groups: Array[Dictionary] = []
var ground_groups:Array[Dictionary]=[]
var tree_material := StandardMaterial3D.new()
var had_clearance:=false
const GRID_COUNT:=6*RES+1
var surface_x:=PackedFloat32Array()
var surface_y:=PackedFloat32Array()
var edits:Array=[]
var edit_buckets:Dictionary={}

func _ready() -> void:
	noise.seed = 10327
	noise.frequency = 0.00055
	noise.fractal_octaves = 4
	detail.seed = 501
	detail.frequency = 0.007
	detail.fractal_octaves = 3
	terrain_material.shader = preload("res://scripts/planning_grid.gdshader")
	_build_terrain()
	_build_river()
	_build_vegetation()
	_build_ground_details()

func river_x(z: float) -> float:
	return 510.0 * sin(z / 1020.0) + 215.0 * sin(z / 530.0 + 0.7) - 440.0

func river_width(z: float) -> float:
	return 105.0 + 30.0 * sin(z / 720.0 + 0.3) + 15.0 * sin(z / 290.0) + 5.0*sin(z/130.0)

func height_at(x: float, z: float) -> float:
	var river_distance: float = abs(x - river_x(z))
	var width: float = river_width(z)
	var plains: float = maxf(16.0, 22.0 + noise.get_noise_2d(x, z) * 15.0 + detail.get_noise_2d(x, z) * 2.0)
	var hills: float = 520.0 * exp(-pow((x + 2800.0) / 1150.0, 2.0)) * (0.6 + 0.4 * (sin(z / 760.0) + 1.0) * 0.5)
	hills += 330.0 * exp(-pow((z + 2800.0) / 980.0, 2.0)) * (0.7 + 0.3 * sin(x / 820.0 + 0.7))
	hills += 190.0 * exp(-pow((x - 2700.0) / 680.0, 2.0)) * (0.6 + 0.4 * sin(z / 850.0))
	hills *= 0.85 + 0.35 * noise.get_noise_2d(x * 2.0, z * 2.0)
	# Wide floodplain and an exact shared shoreline at WATER_LEVEL.
	if river_distance<=width:
		return lerpf(1.4,WATER_LEVEL,smoothstep(0.0,width,river_distance))
	var floodplain:=smoothstep(width+95.0,width+530.0,river_distance)
	var bank:=smoothstep(width,width+125.0,river_distance)
	var base:=lerpf(WATER_LEVEL,plains+hills*floodplain,bank)
	for brush in edit_buckets.get(Vector2i(floori(x/100.0),floori(z/100.0)),[]):
		var p:=Vector2(float(brush.x),float(brush.z))
		var dist:=p.distance_to(Vector2(x,z))
		var radius:=float(brush.radius)
		if dist>=radius:continue
		var weight:float=(1.0-smoothstep(0.0,radius,dist))*smoothstep(width+50.0,width+100.0,river_distance)
		if brush.mode=="level":base=lerpf(base,float(brush.height),weight)
		else:base+=float(brush.delta)*weight
	return maxf(WATER_LEVEL+0.3,base)

func _normal_at(x: float, z: float, step: float) -> Vector3:
	return Vector3(height_at(x-step,z)-height_at(x+step,z), 2.0*step, height_at(x,z-step)-height_at(x,z+step)).normalized()

func _terrain_color(x: float, z: float, h: float, normal: Vector3) -> Color:
	var shore: float = abs(x-river_x(z))-river_width(z)
	var n: float = noise.get_noise_2d(x*3.7,z*3.7) * 0.5 + 0.5
	var f: float = detail.get_noise_2d(x,z) * 0.5 + 0.5
	var color: Color = Color("#3d6031").lerp(Color("#8aa45d"), n)
	color = color.lerp(Color("#587a40"), f * 0.24)
	if h > 220.0:
		color = color.lerp(Color("#696b58"), smoothstep(220.0,510.0,h)*0.55)
	if normal.y < 0.88:
		color = color.lerp(Color("#777666"), smoothstep(0.88,0.55,normal.y)*0.85)
	if shore<55.0:
		var wet:=Color("#6a6a47").lerp(Color("#a09268"),smoothstep(-12.0,15.0,shore))
		color=wet.lerp(color,smoothstep(5.0,55.0,shore))
	return color

func _mesh_x(index:int,z:float) -> float:
	# The bank is a shared grid row, not a water-versus-square-grid intersection.
	var half_count:=3*RES
	var left:=index<=half_count
	var k:=index if left else 6*RES-index
	var side:float=-1.0 if left else 1.0
	var center:=river_x(z)
	var shore:=center+side*river_width(z)
	var outer:=center+side*(river_width(z)+150.0)
	if k<=half_count-20:
		return lerpf(side*HALF,outer,float(k)/float(half_count-20))
	if k<=half_count-8:
		return lerpf(outer,shore,float(k-(half_count-20))/12.0)
	return lerpf(shore,center,float(k-(half_count-8))/8.0)

# Exact interpolation of the rendered triangles, rather than the continuous noise
# formula: buildings, vegetation and road surfaces use the same mesh ground.
func surface_height_at(x:float,z:float)->float:
	if surface_y.is_empty():return height_at(x,z)
	var rz:=clampf((z+HALF)/SIZE*(GRID_COUNT-1),0.0,float(GRID_COUNT-1))
	var row:=mini(int(rz),GRID_COUNT-2)
	var t:=rz-row
	var arow:=row*GRID_COUNT;var brow:=(row+1)*GRID_COUNT
	var lo:=0;var hi:=GRID_COUNT-1
	while hi-lo>1:
		var mid:=(lo+hi)/2
		var sx:=lerpf(surface_x[arow+mid],surface_x[brow+mid],t)
		if x<sx:hi=mid
		else:lo=mid
	var xl:=lerpf(surface_x[arow+lo],surface_x[brow+lo],t)
	var xr:=lerpf(surface_x[arow+hi],surface_x[brow+hi],t)
	var xd:=lerpf(surface_x[arow+hi],surface_x[brow+lo],t)
	var yl:=lerpf(surface_y[arow+lo],surface_y[brow+lo],t)
	var yr:=lerpf(surface_y[arow+hi],surface_y[brow+hi],t)
	var yd:=lerpf(surface_y[arow+hi],surface_y[brow+lo],t)
	if x<=xd:return lerpf(yl,yd,clampf((x-xl)/maxf(xd-xl,0.00001),0,1))
	return lerpf(yd,yr,clampf((x-xd)/maxf(xr-xd,0.00001),0,1))

func restore_edits(data:Array)->void:
	if edits==data:return
	edits=data.duplicate(true)
	refresh_edit_mesh()
func refresh_edit_mesh()->void:
	edit_buckets.clear()
	for brush in edits:
		var r:float=brush.radius
		for i in range(floori((float(brush.x)-r)/100),floori((float(brush.x)+r)/100)+1):
			for j in range(floori((float(brush.z)-r)/100),floori((float(brush.z)+r)/100)+1):
				var k:=Vector2i(i,j)
				if not edit_buckets.has(k):edit_buckets[k]=[]
				edit_buckets[k].append(brush)
	for child in get_children():
		if str(child.name).begins_with("Terrain_"):remove_child(child);child.queue_free()
	terrain_tiles=0
	_build_terrain()
	for g in tree_groups:
		g.erase("cleared")
		for i in range(g.transforms.size()):
			var tr:Transform3D=g.transforms[i]
			tr.origin.y=surface_height_at(tr.origin.x,tr.origin.z);g.transforms[i]=tr
		# Existing groups are refreshed by clear_construction, including exact LOD.
	for g in ground_groups:
		g.erase("cleared")
		for i in range(g.transforms.size()):
			var tr:Transform3D=g.transforms[i]
			tr.origin.y=surface_height_at(tr.origin.x,tr.origin.z);g.transforms[i]=tr
	had_clearance=true
func edit_ground(p:Vector2,mode:String,radius:float=65.0)->bool:
	if edits.size()>=128 or absf(p.x)>HALF-radius or absf(p.y)>HALF-radius:return false
	if absf(p.x-river_x(p.y))<river_width(p.y)+radius+65.0:return false
	if mode not in ["raise","lower","level"]:return false
	edits.append({"x":p.x,"z":p.y,"radius":radius,"mode":mode,"height":surface_height_at(p.x,p.y),"delta":4.0 if mode=="raise" else -4.0})
	refresh_edit_mesh()
	return true

func _build_terrain() -> void:
	surface_x.resize(GRID_COUNT*GRID_COUNT);surface_y.resize(GRID_COUNT*GRID_COUNT)
	for row in range(GRID_COUNT):
		var z:float=-HALF+float(row)*SIZE/(GRID_COUNT-1)
		for col in range(GRID_COUNT):
			var x:=_mesh_x(col,z)
			surface_x[row*GRID_COUNT+col]=x
			surface_y[row*GRID_COUNT+col]=height_at(x,z)
	for tz in range(6):
		for tx in range(6):
			var vertices := PackedVector3Array()
			var normals := PackedVector3Array()
			var colors := PackedColorArray()
			var indices := PackedInt32Array()
			var origin := Vector2(-HALF+tx*TILE,-HALF+tz*TILE)
			for iz in range(RES+1):
				for ix in range(RES+1):
					var z := origin.y+float(iz)*TILE/RES
					var index:=(tz*RES+iz)*GRID_COUNT+tx*RES+ix
					var x := surface_x[index]
					var h := surface_y[index]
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
	for i in range(6*RES+1):
		var z := -HALF + float(i)*SIZE/(6*RES)
		for side in [-1.0,1.0]:
			v.append(Vector3(river_x(z)+side*river_width(z)*1.001,WATER_LEVEL+0.015,z))
			ns.append(Vector3.UP)
			uv.append(Vector2((side+1.0)*0.5,z/400.0))
		if i < 6*RES:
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

func _mesh_batch(mesh: Mesh, transforms: Array, colors: Array) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for j in range(transforms.size()):
		multimesh.set_instance_transform(j,transforms[j])
		multimesh.set_instance_color(j,colors[j])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.material_override = tree_material
	add_child(instance)
	return instance

func _build_vegetation() -> void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=40823
	tree_material.vertex_color_use_as_albedo=true
	tree_material.roughness=0.96
	var groups:Dictionary={}
	for j in range(15000):
		var x:=rng.randf_range(-HALF+20,HALF-20)
		var z:=rng.randf_range(-HALF+20,HALF-20)
		var h:=height_at(x,z)
		var cluster:=noise.get_noise_2d(x*2.3+1000,z*2.3-800)
		var d:=absf(x-river_x(z))-river_width(z)
		if d<50 or h>470 or _normal_at(x,z,8).y<0.75:
			continue
		if cluster<0.02 and rng.randf()>0.035:
			continue
		if absf(x-850)<720 and absf(z)<1000 and rng.randf()>0.09:
			continue
		var species:=1 if rng.randf()<0.34 else 0
		var height:=rng.randf_range(15.0,29.0) if species==0 else rng.randf_range(18.0,32.0)
		var rotation:=Basis(Vector3.UP,rng.randf_range(0,TAU))
		var xf:=Transform3D(rotation.scaled(Vector3(height,height,height)),Vector3(x,surface_height_at(x,z)-0.20,z))
		var gx:=clampi(int((x+HALF)/500.0),0,11)
		var gz:=clampi(int((z+HALF)/500.0),0,11)
		var key:=Vector3i(gx,gz,species)
		if not groups.has(key):
			groups[key]={"transforms":[],"colors":[],"center":Vector2(-HALF+gx*500+250,-HALF+gz*500+250)}
		groups[key].transforms.append(xf)
		var shade:=rng.randf_range(0.78,1.0)
		groups[key].colors.append(Color(shade,shade,shade,1))
		tree_count+=1
	var builder:=TREE_MODEL.new()
	var far_meshes:=[builder.make_tree(0,false),builder.make_tree(1,false)]
	var near_meshes:=[builder.make_tree(0,true),builder.make_tree(1,true)]
	for key in groups:
		var group:Dictionary=groups[key]
		group["far"]=_mesh_batch(far_meshes[key.z],group.transforms,group.colors)
		group["near"]=_mesh_batch(near_meshes[key.z],group.transforms,group.colors)
		group.near.visible=false
		group.near.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		group["detail"]=false
		tree_groups.append(group)

func _build_ground_details()->void:
	# Low-poly shoreline reeds and sparse small rocks, batched into only two draws.
	var rng:=RandomNumberGenerator.new();rng.seed=84132
	var rocks:=SphereMesh.new();rocks.radius=0.5;rocks.height=0.65;rocks.radial_segments=6;rocks.rings=2
	var reed_v:=PackedVector3Array();var reed_i:=PackedInt32Array();var reed_n:=PackedVector3Array()
	var reed_c:=PackedColorArray()
	for k in range(7):
		var angle:=TAU*float(k)/7.0
		var a:=Vector3(cos(angle),0,sin(angle))*0.23
		var side:=Vector3(-sin(angle),0,cos(angle))*0.07
		var tip:=a*2+Vector3(0,0.6+0.32*sin(k*2.1),0)
		var i:=reed_v.size()
		reed_v.append_array(PackedVector3Array([a-side,a+side,tip]))
		for j in range(3):
			reed_n.append(Vector3.UP);reed_c.append(Color("#819951") if j==2 else Color("#4b6136"))
		reed_i.append_array(PackedInt32Array([i,i+1,i+2,i+2,i+1,i]))
	var arr:=[];arr.resize(Mesh.ARRAY_MAX);arr[Mesh.ARRAY_VERTEX]=reed_v;arr[Mesh.ARRAY_NORMAL]=reed_n;arr[Mesh.ARRAY_COLOR]=reed_c;arr[Mesh.ARRAY_INDEX]=reed_i
	var reeds:=ArrayMesh.new();reeds.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	for type in range(2):
		var transforms:Array=[];var colors:Array=[]
		for j in range(960 if type==0 else 1150):
			var z:=rng.randf_range(-HALF+10,HALF-10)
			var x:=rng.randf_range(-HALF+10,HALF-10)
			if type==1:x=river_x(z)+(river_width(z)+rng.randf_range(13,50))*(1.0 if rng.randf()>0.5 else -1.0)
			var h:=surface_height_at(x,z)
			if h<WATER_LEVEL+0.5 or h>425:continue
			var scale:=rng.randf_range(0.8,2.9) if type==0 else rng.randf_range(1.5,3.4)
			var xf:=Transform3D(Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3(scale,scale,scale)),Vector3(x,h+0.06,z))
			transforms.append(xf)
			colors.append(Color("#868778").lerp(Color("#b6b09a"),rng.randf()) if type==0 else Color.WHITE)
		var instance:=_mesh_batch(rocks if type==0 else reeds,transforms,colors)
		instance.visible=false
		ground_groups.append({"instance":instance,"transforms":transforms})

func update_tree_lod(focus:Vector3,distance:float) -> void:
	for ground in ground_groups:ground.instance.visible=distance<1100.0
	for group in tree_groups:
		var threshold:=800.0 if bool(group.detail) else 700.0
		var close:bool=distance<(1050.0 if bool(group.detail) else 900.0) and Vector2(focus.x,focus.z).distance_to(group.center)<threshold
		if close!=bool(group.detail):
			group.detail=close
			group.far.visible=not close
			group.near.visible=close

func _clear_key(p:Vector2)->Vector2i:
	return Vector2i(floori(p.x/90.0),floori(p.y/90.0))

func _insert_clear(buckets:Dictionary,entry:Dictionary,bounds:Rect2)->void:
	var lo:=_clear_key(bounds.position);var hi:=_clear_key(bounds.end)
	for x in range(lo.x,hi.x+1):
		for y in range(lo.y,hi.y+1):
			var key:=Vector2i(x,y)
			if not buckets.has(key):buckets[key]=[]
			buckets[key].append(entry)

func _is_cleared(p:Vector2,buckets:Dictionary)->bool:
	for e in buckets.get(_clear_key(p),[]):
		if not e.bounds.has_point(p):continue
		if e.has("b"):
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p,e.a,e.b))<float(e.r):return true
		elif p.distance_to(e.a)<float(e.r):return true
	return false

func clear_construction(roads:Array,buildings:Array,dirty:Rect2=Rect2()) -> void:
	if roads.is_empty() and buildings.is_empty() and not had_clearance:return
	had_clearance=not roads.is_empty() or not buildings.is_empty()
	var buckets:Dictionary={}
	for road in roads:
		var points:Array=road.get("path",[road.a,road.b])
		if str(road.get("structure","surface"))=="tunnel":continue
		for k in range(points.size()-1):
			var a:=Vector2(float(points[k][0]),float(points[k][1]))
			var b:=Vector2(float(points[k+1][0]),float(points[k+1][1]))
			var r:float=float(road.width)*0.5+5
			var bounds:=Rect2(a,Vector2.ZERO).expand(b).grow(r)
			_insert_clear(buckets,{"a":a,"b":b,"r":r,"bounds":bounds},bounds)
	for building in buildings:
		var p:=Vector2(float(building.x),float(building.z))
		var r:float=float(building.radius)+4
		var bounds:=Rect2(p,Vector2.ZERO).grow(r)
		_insert_clear(buckets,{"a":p,"r":r,"bounds":bounds},bounds)
	for group in tree_groups:
		# Only touch GPU instance transforms whose clearance state actually changed.
		var reset:bool=not group.has("cleared")
		if reset:
			var state:=PackedByteArray();state.resize(group.transforms.size());state.fill(0);group.cleared=state
		if not reset and dirty.has_area() and not dirty.intersects(Rect2(Vector2(group.center)-Vector2(250,250),Vector2(500,500)),true):continue
		var state:PackedByteArray=group.cleared
		for j in range(group.transforms.size()):
			var tr:Transform3D=group.transforms[j];var pt:=Vector2(tr.origin.x,tr.origin.z)
			if not reset and dirty.has_area() and not dirty.has_point(pt):continue
			var cleared:=int(_is_cleared(pt,buckets))
			if not reset and int(state[j])==cleared:continue
			state[j]=cleared
			if cleared!=0:tr.origin.y=-500
			group.far.multimesh.set_instance_transform(j,tr)
			group.near.multimesh.set_instance_transform(j,tr)
		group.cleared=state
	for group in ground_groups:
		var reset:bool=not group.has("cleared")
		if reset:
			var state:=PackedByteArray();state.resize(group.transforms.size());state.fill(0);group.cleared=state
		var state:PackedByteArray=group.cleared
		for j in range(group.transforms.size()):
			var tr:Transform3D=group.transforms[j];var pt:=Vector2(tr.origin.x,tr.origin.z)
			if not reset and dirty.has_area() and not dirty.has_point(pt):continue
			var cleared:=int(_is_cleared(pt,buckets))
			if not reset and int(state[j])==cleared:continue
			state[j]=cleared
			if cleared!=0:tr.origin.y=-500
			group.instance.multimesh.set_instance_transform(j,tr)
		group.cleared=state
