extends Node3D
## Fixed world-space light footprints, batched by neighbourhood.
const GEO=preload("res://scripts/road_geometry.gd")
const NIGHT=preload("res://scripts/night_lights.gdshader")
const MAX_REAL_LIGHTS:=0
var lens_material:=ShaderMaterial.new()
var lamps:Array=[]
var lenses:Array=[]
var actual_lights:Array[OmniLight3D]=[]
var batches:Dictionary={}
var last_power:Array=[]
var enabled_lamps:=0
var pools:Node3D
var pool_material:=ShaderMaterial.new()

func _ready()->void:
	pool_material.shader=preload("res://scripts/street_pool.gdshader")
	lens_material.shader=NIGHT
	lens_material.set_shader_parameter("off_color",Color("#8796a0"))
	lens_material.set_shader_parameter("on_color",Color("#ffdfa0"))
	for i in range(MAX_REAL_LIGHTS):
		var light:=OmniLight3D.new()
		light.light_color=Color("#ffdfae");light.light_energy=1.7;light.omni_range=24.0
		light.omni_attenuation=0.8;light.shadow_enabled=false;light.hide()
		add_child(light);actual_lights.append(light)

func _part(chunk:Vector3,kind:String,pos:Vector3,basis:Basis,size:Vector3,road:int=-1)->void:
	var key:="%d:%d:%s"%[int(chunk.x),int(chunk.z),kind]
	if not batches.has(key):batches[key]={"kind":kind,"chunk":chunk,"transforms":[],"roads":[]}
	batches[key].transforms.append(Transform3D(basis.scaled_local(size),pos-chunk))
	batches[key].roads.append(road)

func rebuild(city)->void:
	for node in get_children():
		if not node is OmniLight3D:remove_child(node);node.queue_free()
	lamps.clear();lenses.clear();batches.clear();last_power.clear()
	var occupied:Dictionary={}
	for r in range(city.roads.size()):
		var road:Dictionary=city.roads[r];var path:Array[Vector2]=GEO.points(road)
		if str(road.get("structure","surface"))=="tunnel":continue
		var highway:=str(road.kind).begins_with("highway")
		var wide:=float(road.width)>=20.0
		var spacing:=65.0 if highway else (44.0 if wide else 32.0)
		var distance:=0.0;var next:=spacing*0.5;var station:=0
		for i in range(path.size()-1):
			var a:=path[i];var b:=path[i+1];var length:=a.distance_to(b)
			if length<0.01:continue
			var dir:=(b-a).normalized();var normal:=Vector2(-dir.y,dir.x)
			while next<distance+length:
				var p:=a.lerp(b,(next-distance)/length)
				if not city._near_junction(p):
					var sides:Array=[-1.0,1.0] if wide else [1.0 if station%2==0 else -1.0]
					for side in sides:
						var pole:=p+normal*float(side)*(float(road.width)*0.5-0.55)
						var key:=Vector2i(roundi(pole.x/7),roundi(pole.y/7))
						if occupied.has(key):continue
						occupied[key]=true
						var inward:=-normal*float(side)
						var ground:float=city._road_y(pole,bool(road.bridge),road)
						var height:=10.0 if highway else 7.6
						var pos:=Vector3(pole.x,ground,pole.y)
						var chunk:=Vector3(floorf(pole.x/500)*500+250,0,floorf(pole.y/500)*500+250)
						var arm_length:=2.5 if highway else 2.0
						var yaw:=atan2(inward.x,inward.y);var basis:=Basis(Vector3.UP,yaw)
						_part(chunk,"pole",pos+Vector3(0,height*0.5,0),Basis.IDENTITY,Vector3(0.26,height,0.26))
						_part(chunk,"body",pos+Vector3(0,0.22,0),Basis.IDENTITY,Vector3(0.43,0.44,0.43))
						var end:=pos+Vector3(0,height,0)+Vector3(inward.x,0,inward.y)*arm_length
						_part(chunk,"body",pos+Vector3(0,height,0)+Vector3(inward.x,0,inward.y)*arm_length*0.5,basis,Vector3(0.16,0.18,arm_length))
						_part(chunk,"body",end,basis,Vector3(0.67,0.24,1.15))
						_part(chunk,"lens",end-Vector3(0,0.10,0),basis,Vector3(0.71,0.12,1.09),r)
						lamps.append({"road":r,"position":end-Vector3(0,0.30,0),"road_center":p,"center":p+normal*float(side)*float(road.width)*0.23,"direction":dir,"width":float(road.width),"bridge":bool(road.bridge)})
				station+=1;next+=spacing
			distance+=length
	for key in batches:
		var b:Dictionary=batches[key];var mesh:Mesh
		if b.kind=="pole":
			var cylinder:=CylinderMesh.new();cylinder.top_radius=0.40;cylinder.bottom_radius=0.50;cylinder.height=1.0;cylinder.radial_segments=6;cylinder.rings=1;mesh=cylinder
		else:
			var box:=BoxMesh.new();box.size=Vector3.ONE;mesh=box
		if b.kind=="lens":mesh.surface_set_material(0,lens_material)
		else:
			var mat:=StandardMaterial3D.new();mat.albedo_color=Color("#697781");mat.roughness=0.74;mesh.surface_set_material(0,mat)
		var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_custom_data=b.kind=="lens";mm.mesh=mesh;mm.instance_count=b.transforms.size()
		for i in range(b.transforms.size()):mm.set_instance_transform(i,b.transforms[i])
		var inst:=MultiMeshInstance3D.new();inst.multimesh=mm;inst.position=b.chunk;inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)
		if b.kind=="lens":lenses.append({"mm":mm,"roads":b.roads})
	batches.clear()
	pools=Node3D.new();add_child(pools)
	update(city,0.0)

func _rebuild_pools(city,power:Array)->void:
	if not is_instance_valid(pools):return
	for child in pools.get_children():pools.remove_child(child);child.queue_free()
	var chunks:Dictionary={}
	for lamp in lamps:
		if int(lamp.road)>=power.size() or not power[lamp.road]:continue
		var p:Vector2=lamp.center;var dir:Vector2=lamp.direction;var side:=Vector2(-dir.y,dir.x)
		var key:=Vector2i(floori(p.x/500),floori(p.y/500))
		if not chunks.has(key):
			var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);chunks[key]=st
		var st:SurfaceTool=chunks[key]
		for iz in range(5):
			for ix in range(5):
				for v in [Vector2(0,0),Vector2(0,1),Vector2(1,0),Vector2(1,0),Vector2(0,1),Vector2(1,1)]:
					var uv:Vector2=(Vector2(ix,iz)+v)/5.0
					var q:Vector2=p+dir*(uv.y-0.5)*31.0+side*(uv.x-0.5)*(float(lamp.width)*0.83+12.0)
					# Road and terrain are both illuminated by a fixed conforming footprint.
					var y:float=city._road_y(q,bool(lamp.bridge),city.roads[int(lamp.road)])+0.41
					if not bool(lamp.bridge):
						var road:Dictionary=city.roads[int(lamp.road)]
						var dist:float=absf((q-Vector2(lamp.road_center)).dot(side))
						y=lerpf(y,city.terrain.surface_height_at(q.x,q.y)+0.09,smoothstep(float(road.width)*0.5,float(road.width)*0.5+3.0,dist))
					st.set_uv(uv);st.add_vertex(Vector3(q.x,y,q.y))
	for st in chunks.values():
		var mesh:=MeshInstance3D.new();mesh.mesh=st.commit();mesh.material_override=pool_material;mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pools.add_child(mesh)

func update(city,night:float,refresh_power:bool=true)->void:
	lens_material.set_shader_parameter("night",night)
	pool_material.set_shader_parameter("night",night)
	if is_instance_valid(pools):pools.visible=night>0.035
	if not refresh_power:return
	var power:Array=[]
	for s in city.utilities.road_service:power.append(bool(s[2]))
	if power!=last_power:
		last_power=power.duplicate();enabled_lamps=0
		_rebuild_pools(city,power)
		for b in lenses:
			for i in range(b.roads.size()):
				var r:int=b.roads[i];var on:bool=r<power.size() and power[r]
				b.mm.set_instance_custom_data(i,Color(1,0,0,1) if on else Color(0,0,0,1))
				if on:enabled_lamps+=1
	# No camera-following real lights: every powered lamp has the same persistent night footprint.
