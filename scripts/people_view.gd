extends Node3D
## Bounded, original Asian-inspired civilian meshes. Persistent residents are simulated separately.
const GEO=preload("res://scripts/road_geometry.gd")
const PERSON_LIMIT:=18
const SKIN:=[Color("#e1b898"),Color("#c99877"),Color("#d2ab8b"),Color("#b88768")]
const CLOTH:=[Color("#506980"),Color("#d2c9b1"),Color("#9a6658"),Color("#476e68"),Color("#8c8a98"),Color("#ad9666")]
var box_batch:MultiMeshInstance3D
var round_batch:MultiMeshInstance3D
var arrival_batch:MultiMeshInstance3D
var agents:Dictionary={}
var clock:=0.0
var refresh:=1.0
var frame_clock:=0.0
var box_cursor:=0
var round_cursor:=0

func _batch(mesh:Mesh,n:int)->MultiMeshInstance3D:
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true;mat.roughness=0.92
	mesh.surface_set_material(0,mat)
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=true;mm.mesh=mesh;mm.instance_count=n;mm.visible_instance_count=0
	var node:=MultiMeshInstance3D.new();node.multimesh=mm;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node);return node

func _ready()->void:
	var cube:=BoxMesh.new();cube.size=Vector3.ONE
	box_batch=_batch(cube,PERSON_LIMIT*16)
	var sphere:=SphereMesh.new();sphere.radius=0.5;sphere.height=1.0;sphere.radial_segments=9;sphere.rings=5
	round_batch=_batch(sphere,PERSON_LIMIT*5)
	var car:=BoxMesh.new();car.size=Vector3.ONE
	arrival_batch=_batch(car,24)

func _put(batch:MultiMeshInstance3D,i:int,basis:Basis,p:Vector3,size:Vector3,color:Color)->void:
	if i>=batch.multimesh.instance_count:return
	batch.multimesh.set_instance_transform(i,Transform3D(basis.scaled_local(size),p))
	batch.multimesh.set_instance_color(i,color)

func _part(center:Vector3,body:Basis,offset:Vector3,size:Vector3,color:Color,round_part:bool=false,angle:float=0.0)->void:
	var basis:=body*Basis(Vector3.RIGHT,angle)
	if round_part:
		_put(round_batch,round_cursor,basis,center+body*offset,size,color);round_cursor+=1
	else:
		_put(box_batch,box_cursor,basis,center+body*offset,size,color);box_cursor+=1

func _route(home:Dictionary,network)->Dictionary:
	var road:=int(home.road)
	if road<0 or road>=network.road_paths.size() or str(network.roads[road].kind).begins_with("highway"):return {}
	var p:=Vector2(home.x,home.z);var path:Array=network.road_paths[road]
	var nearest:=Vector2.ZERO;var a:=Vector2.ZERO;var b:=Vector2.ZERO;var best:=INF
	for j in range(path.size()-1):
		var q:=Geometry2D.get_closest_point_to_segment(p,path[j],path[j+1])
		if p.distance_squared_to(q)<best:best=p.distance_squared_to(q);nearest=q;a=path[j];b=path[j+1]
	var dir:=(b-a).normalized()
	if dir.length_squared()<0.5:return {}
	var normal:=Vector2(-dir.y,dir.x)
	var facing:=1.0 if (p-nearest).dot(normal)>0 else -1.0
	var shoulder:=(float(network.roads[road].width)*0.5-0.8)*facing
	var total:=a.distance_to(b);var t:=(nearest-a).dot(dir)
	var from:=a+dir*clampf(t-28.0,0,total)+normal*shoulder
	var to:=a+dir*clampf(t+32.0,0,total)+normal*shoulder
	if from.distance_to(to)<3:return {}
	return {"a":from,"b":to,"length":from.distance_to(to)}

func _select(camera,city,network)->void:
	var keep:Dictionary={}
	var focus:=Vector2(camera.focus.x,camera.focus.z)
	for family in city.households.values():
		if keep.size()>=PERSON_LIMIT:break
		var home:Dictionary=city.homes.get(family.home,{})
		if home.is_empty() or focus.distance_to(Vector2(home.x,home.z))>190.0:continue
		var route:=_route(home,network)
		if route.is_empty():continue
		for member in family.members:
			if keep.size()>=PERSON_LIMIT:break
			var id:=str(member.id)
			var old:Dictionary=agents.get(id,{})
			keep[id]={"person":member,"route":route,"phase":float(old.get("phase",float(posmod(hash(id),1000))/1000.0))}
			# At most two visible residents from any family.
			if family.members.find(member)>=1:break
	agents=keep

func _character(p:Dictionary,location:Vector2,direction:Vector2,terrain,phase:float)->void:
	var age:float=p.age
	var h:=clampf(0.80+age*0.049,0.85,1.72) if age<18 else (1.66 if int(p.sex)==1 else 1.76)
	if age>=65:h*=0.96
	var scale:=h/1.72
	var ang:=atan2(direction.x,direction.y)
	var basis:=Basis(Vector3.UP,ang)
	var center:=Vector3(location.x,terrain.surface_height_at(location.x,location.y)+0.70,location.y)
	var skin:Color=SKIN[posmod(int(p.skin),SKIN.size())]
	var top:Color=CLOTH[posmod(int(p.style),CLOTH.size())]
	var hair:=Color("#292728") if age<65 else Color("#777575")
	var pants:=Color("#414b55") if int(p.style)%2==0 else Color("#645e55")
	var walk:=sin(phase)*0.43
	center.y+=absf(sin(phase))*0.022
	_part(center,basis,Vector3(0,1.10,0)*scale,Vector3(0.37,0.51,0.24)*scale,top)
	_part(center,basis,Vector3(0,0.80,0)*scale,Vector3(0.30,0.17,0.23)*scale,pants)
	_part(center,basis,Vector3(0,1.49,0.01)*scale,Vector3(0.235,0.30,0.225)*scale,skin,true)
	_part(center,basis,Vector3(0,1.595,-0.015)*scale,Vector3(0.244,0.145,0.245)*scale,hair,true)
	if int(p.sex)==1:
		_part(center,basis,Vector3(0,1.41,-0.095)*scale,Vector3(0.225,0.29,0.09)*scale,hair)
	for side in [-1.0,1.0]:
		# Eyes, alternating limbs and shoes. Real metre scale, subtle face details.
		_part(center,basis,Vector3(side*0.047,1.51,0.111)*scale,Vector3(0.024,0.013,0.013)*scale,Color("#463c37"))
		var leg:float=walk*float(side)
		_part(center,basis,Vector3(side*0.092,0.49,sin(leg)*0.16)*scale,Vector3(0.135,0.56,0.15)*scale,pants,false,-leg)
		_part(center,basis,Vector3(side*0.092,0.095,sin(leg)*0.28+0.04)*scale,Vector3(0.15,0.15,0.26)*scale,Color("#353d42"))
		_part(center,basis,Vector3(side*0.235,1.05,-sin(leg)*0.11)*scale,Vector3(0.105,0.29,0.12)*scale,top,false,leg)
		_part(center,basis,Vector3(side*0.24,0.82,-sin(leg)*0.23)*scale,Vector3(0.087,0.25,0.09)*scale,skin,false,leg)

func _vehicle_location(route:Array,progress:float)->Dictionary:
	var length:=0.0
	for j in range(route.size()-1):length+=Vector2(route[j]).distance_to(Vector2(route[j+1]))
	var left:=clampf(progress,0,1)*length
	for j in range(route.size()-1):
		var a:Vector2=route[j];var b:Vector2=route[j+1];var segment:=a.distance_to(b)
		if segment>0.01 and (left<=segment or j==route.size()-2):
			return {"point":a.lerp(b,clampf(left/segment,0,1)),"dir":(b-a).normalized()}
		left-=segment
	return {}

func draw_frame(delta:float,camera,city,network,terrain,elapsed:float)->void:
	clock+=delta;refresh+=delta;frame_clock+=delta
	if frame_clock<0.05:return
	var dt:=frame_clock;frame_clock=0
	# Immigration cars visibly travel the same route as the saved household's journey.
	var cursor:=0
	for trip in city.pending:
		var route:Array=trip.get("route",[])
		if route.size()<2:continue
		var loc:=_vehicle_location(route,float(trip.progress)+elapsed/maxf(12.0,float(trip.duration)))
		if loc.is_empty():continue
		var direction:Vector2=loc.dir;var p:Vector2=Vector2(loc.point)+Vector2(-direction.y,direction.x)*2.5
		var ground:float=terrain.surface_height_at(p.x,p.y)
		if ground<terrain.WATER_LEVEL:ground=terrain.WATER_LEVEL+8.0
		var basis:=Basis(Vector3.UP,atan2(direction.x,direction.y))
		var c:=Vector3(p.x,ground+1.22,p.y)
		_put(arrival_batch,cursor,basis,c,Vector3(1.82,0.85,4.15),Color("#c5aa70"));cursor+=1
		_put(arrival_batch,cursor,basis,c+Vector3(0,0.65,0),Vector3(1.48,0.57,2.10),Color("#647e8a"));cursor+=1
	arrival_batch.multimesh.visible_instance_count=cursor
	if not is_instance_valid(camera) or camera.distance>260.0:
		box_batch.multimesh.visible_instance_count=0;round_batch.multimesh.visible_instance_count=0;agents.clear();return
	if refresh>=1.0:refresh=0.0;_select(camera,city,network)
	box_cursor=0;round_cursor=0
	for agent in agents.values():
		var r:Dictionary=agent.route;var p:Dictionary=agent.person
		var speed:=0.95 if float(p.age)>65 or float(p.age)<12 else 1.4
		agent.phase=fposmod(float(agent.phase)+dt*speed/maxf(3.0,float(r.length))*0.5,1.0)
		var t:=float(agent.phase)*2.0
		var forward:=t<=1.0
		var pos:Vector2=Vector2(r.a).lerp(r.b,t if forward else 2.0-t)
		var dir:Vector2=(Vector2(r.b)-Vector2(r.a)).normalized()*(1.0 if forward else -1.0)
		_character(p,pos,dir,terrain,clock*7.0+float(p.id)*0.7)
	box_batch.multimesh.visible_instance_count=box_cursor;round_batch.multimesh.visible_instance_count=round_cursor
