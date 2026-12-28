extends Node
## Cached actual 3D models rendered once per tool, not live 3D every frame.
const CIVIC=preload("res://scripts/civic_models.gd")
const DATA=preload("res://scripts/civic_catalog.gd")
const FACILITIES=preload("res://scripts/facility_models.gd")
const ROAD_SPECS:={"road_one":[8.0,1,false],"road_small":[12.0,2,false],"road_wide":[23.0,4,false],"highway_2":[17.0,2,true],"highway_4":[27.0,4,true],"utility_view":[12.0,2,false]}
var textures:Dictionary={}
var viewports:Dictionary={}

func _box(parent:Node3D,p:Vector3,size:Vector3,color:Color,angle:float=0.0)->void:
	var mesh:=BoxMesh.new();mesh.size=size
	var mat:=StandardMaterial3D.new();mat.albedo_color=color;mat.roughness=0.9;mesh.surface_set_material(0,mat)
	var node:=MeshInstance3D.new();node.mesh=mesh;node.position=p;node.rotation.y=angle;parent.add_child(node)

func _road_model(kind:String)->Node3D:
	var m:=Node3D.new()
	var road:Array=ROAD_SPECS[kind]
	var w:float=road[0];var lanes:int=road[1];var highway:bool=road[2];var shoulder:=1.2 if highway else 1.65
	_box(m,Vector3(0,-0.35,0),Vector3(w+1.8,0.38,33.5),Color("#87976d"))
	_box(m,Vector3(0,0,0),Vector3(w,0.36,32),Color("#a8aba1"))
	_box(m,Vector3(0,0.18,0),Vector3(w-2.0*shoulder,0.14,32),Color("#3c4449"))
	for side in [-1.0,1.0]:
		_box(m,Vector3(side*(w*0.5-shoulder-0.25),0.27,0),Vector3(0.38,0.045,32),Color("#f1eee2"))
	if lanes==1:
		for z in [-9,5]:
			_box(m,Vector3(0,0.29,z),Vector3(0.45,0.04,4),Color("#fff2cd"))
			for side in [-1.0,1.0]:_box(m,Vector3(side*0.63,0.29,z+1.4),Vector3(0.40,0.04,2.1),Color("#fff2cd"),-side*0.67)
	elif lanes==2:
		for z in range(-12,14,6):_box(m,Vector3(0,0.29,z),Vector3(0.46,0.04,3.5),Color("#ffe29a"))
	else:
		for side in [-1.0,1.0]:
			_box(m,Vector3(side*0.44,0.29,0),Vector3(0.32,0.04,32),Color("#ffe29a"))
			for z in range(-12,14,6):_box(m,Vector3(side*(w*0.5-shoulder)*0.52,0.29,z),Vector3(0.40,0.04,3.5),Color("#f1eee2"))
	if highway:
		for side in [-1.0,1.0]:
			_box(m,Vector3(side*(w/2-0.4),0.70,0),Vector3(0.20,0.22,32),Color("#919da5"))
			for z in [-12,-4,4,12]:_box(m,Vector3(side*(w/2-0.4),0.42,z),Vector3(0.20,0.65,0.20),Color("#919da5"))
	if kind=="utility_view":
		for k in range(3):
			var pipe:=CylinderMesh.new();pipe.top_radius=0.59;pipe.bottom_radius=0.59;pipe.height=32;pipe.radial_segments=12
			var material:=StandardMaterial3D.new();material.albedo_color=[Color("#58cfff"),Color("#c099e5"),Color("#ffdc65")][k];pipe.surface_set_material(0,material)
			var n:=MeshInstance3D.new();n.mesh=pipe;n.rotation.x=PI/2;n.position=Vector3(float(k-1)*3.0,0.86,0);m.add_child(n)
	return m

func _zone_model(kind:String)->Node3D:
	var m:=Node3D.new()
	var color:Color={"res_low":Color("#66bb78"),"res_high":Color("#63a6d8"),"com_low":Color("#94bb68"),"com_high":Color("#438faa"),"ind_low":Color("#ceac60"),"office":Color("#9c86bf"),"zone_erase":Color("#81898e")}.get(kind,Color.WHITE)
	_box(m,Vector3(0,-0.3,0),Vector3(26,0.6,26),color.darkened(0.35))
	for z in range(-9,10,6):
		for x in range(-9,10,6):_box(m,Vector3(x,0.04,z),Vector3(5.65,0.12,5.65),color)
	if kind=="zone_erase":
		_box(m,Vector3(0,1,0),Vector3(18,1.5,3),Color("#ebede8"),PI/4);_box(m,Vector3(0,1,0),Vector3(18,1.5,3),Color("#ebede8"),-PI/4);return m
	var floors:int={"res_low":2,"res_high":7,"com_low":2,"com_high":6,"ind_low":1,"office":9}[kind]
	var h:float=floors*2.3
	var w:=18.0 if floors<3 else 12.5
	var d:=13.5
	_box(m,Vector3(0,h/2,-1),Vector3(w,h,d),Color("#d3d5cb").lerp(color,0.22))
	_box(m,Vector3(0,h+0.35,-1),Vector3(w+0.8,0.7,d+0.8),Color("#4a5a65"))
	for floor_no in range(floors):
		for x in range(4):
			_box(m,Vector3(-w*0.38+w*x*0.25,1.3+floor_no*2.3,d/2-0.92),Vector3(w*0.17,1.22,0.12),Color("#365c71"))
		for z in range(4):
			_box(m,Vector3(w/2+0.05,1.3+floor_no*2.3,-6.0+z*3.0),Vector3(0.12,1.22,1.6),Color("#365c71"))
	if kind=="res_low":
		var mesh:=PrismMesh.new();mesh.size=Vector3(w+1.3,3.5,d+0.9)
		var mat:=StandardMaterial3D.new();mat.albedo_color=Color("#934e3d")
		var roof:=MeshInstance3D.new();roof.mesh=mesh;roof.material_override=mat;roof.position=Vector3(0,h+1.7,-1);m.add_child(roof)
	elif kind=="ind_low":
		for x in [-5.0,5.0]:_box(m,Vector3(x,h+3,-4),Vector3(1.8,6,1.8),Color("#786961"))
	elif kind.begins_with("com"):
		_box(m,Vector3(0,1.3,6.2),Vector3(w*0.9,2.3,0.25),Color("#3d6476"))
		_box(m,Vector3(0,2.65,6.8),Vector3(w,0.35,1.2),color)
	else:
		_box(m,Vector3(0,h+1.3,-1),Vector3(w*0.54,2.0,d*0.42),Color("#8a9a9e"))
	return m

func _power_model()->Node3D:
	var m:=Node3D.new()
	for z in [-10.0,10.0]:
		_box(m,Vector3(0,7,z),Vector3(0.9,14,0.9),Color("#55626b"))
		_box(m,Vector3(0,11,z),Vector3(9,0.55,0.55),Color("#78858a"))
		for x in [-4.0,0.0,4.0]:_box(m,Vector3(x,11.7,z),Vector3(0.5,1.0,0.5),Color("#bbc4cb"))
	for x in [-4.0,0.0,4.0]:_box(m,Vector3(x,12,0),Vector3(0.25,0.25,20),Color("#4d5964"))
	return m

func texture_for(kind:String)->Texture2D:
	if textures.has(kind):return textures[kind]
	var model:=_road_model(kind) if ROAD_SPECS.has(kind) else (CIVIC.instance_for(kind) if DATA.has(kind) else FACILITIES.instance_for(kind))
	if model==null and kind in ["res_low","res_high","com_low","com_high","ind_low","office","zone_erase"]:model=_zone_model(kind)
	if model==null and kind=="power_line":model=_power_model()
	if model==null:return null
	var vp:=SubViewport.new();vp.size=Vector2i(160,88);vp.transparent_bg=true;vp.own_world_3d=true
	vp.render_target_update_mode=SubViewport.UPDATE_DISABLED;vp.msaa_3d=Viewport.MSAA_DISABLED
	add_child(vp);vp.add_child(model)
	var e:=WorldEnvironment.new();var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR;env.background_color=Color(0,0,0,0)
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color("#cbdce6");env.ambient_light_energy=0.75
	e.environment=env;vp.add_child(e)
	var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-58,-36,0);sun.light_energy=1.15;vp.add_child(sun)
	var bounds:=AABB();var first:=true
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		var box:AABB=mesh.global_transform*mesh.get_aabb()
		bounds=box if first else bounds.merge(box);first=false
	var center:=bounds.get_center();var extent:=maxf(bounds.size.x,maxf(bounds.size.y,bounds.size.z))
	var camera:=Camera3D.new();vp.add_child(camera);camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	# Fit actual whole geometry; shore structures face the viewer, wind tower stays upright.
	camera.size=maxf(5.0,extent*1.15);camera.near=0.1;camera.far=extent*8+100.0
	camera.position=center+Vector3(0.9,0.72,1.2).normalized()*maxf(40.0,extent*2.4)
	camera.look_at(center,Vector3.UP);camera.make_current()
	vp.render_target_update_mode=SubViewport.UPDATE_ONCE
	viewports[kind]=vp;textures[kind]=vp.get_texture()
	return textures[kind]
