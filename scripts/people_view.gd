extends Node3D
## Bounded, original Asian-inspired civilian meshes. Persistent residents are simulated separately.
const GEO=preload("res://scripts/road_geometry.gd")
const PERSON_LIMIT:=18
const SKIN:=[Color("#e1b898"),Color("#c99877"),Color("#d2ab8b"),Color("#b88768")]
const CLOTH:=[Color("#506980"),Color("#d2c9b1"),Color("#9a6658"),Color("#476e68"),Color("#8c8a98"),Color("#ad9666")]
var box_batch:MultiMeshInstance3D
var round_batch:MultiMeshInstance3D
var arrival_batch:MultiMeshInstance3D
var limb_batch:MultiMeshInstance3D
var limb_cursor:=0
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
	var sphere:=SphereMesh.new();sphere.radius=0.5;sphere.height=1.0;sphere.radial_segments=14;sphere.rings=8
	round_batch=_batch(sphere,PERSON_LIMIT*12)
	var capsule:=CapsuleMesh.new();capsule.radius=0.5;capsule.height=1.0;capsule.radial_segments=12;capsule.rings=6
	limb_batch=_batch(capsule,PERSON_LIMIT*14)
	var car:=BoxMesh.new();arrival_batch=_batch(car,1)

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
	var p:=Vector2(home.x,home.z)
	var front:Array=network.frontage(road,p)
	if front.is_empty():return {}
	var e:Dictionary=network.edges[front[0].edge]
	var a:Vector2=network.nodes[e.a];var b:Vector2=network.nodes[e.b];var dir:=(b-a).normalized();var n:=Vector2(-dir.y,dir.x)
	var nearest:=a+dir*float(front[0].distance)
	var side:=1.0 if (p-nearest).dot(n)>0 else -1.0
	var shoulder:=(float(network.roads[road].width)*0.5-0.8)*side
	var low:=minf(float(e.length)*0.44,network.stop_distance(e.a)+1.0)
	var high:=float(e.length)-minf(float(e.length)*0.44,network.stop_distance(e.b)+1.0)
	var from:=a+dir*clampf(float(front[0].distance)-24.0,low,high)+n*shoulder
	var to:=a+dir*clampf(float(front[0].distance)+28.0,low,high)+n*shoulder
	if from.distance_to(to)<2.0:return {}
	return {"a":from,"b":to,"length":from.distance_to(to),"points":[from,to],"cross":-1,"node":-1,"side":side,"dir":dir,"near":nearest+n*shoulder,"road":road,"edge":front[0].edge}

func _walk_route(home:Dictionary,work:Dictionary,network)->Dictionary:
	var base:=_route(home,network)
	if base.is_empty() or work.is_empty() or int(work.road)!=int(home.road):return base
	var dest:=_route(work,network)
	if dest.is_empty() or int(dest.edge)!=int(base.edge) or Vector2(base.near).distance_to(dest.near)>120.0:return base
	if float(base.side)==float(dest.side):
		if Vector2(base.near).distance_to(dest.near)>2.0:
			base.points=[base.near,dest.near];base.length=Vector2(base.near).distance_to(dest.near);base.to_work=true
		return base
	var closest:Dictionary={};var score:=INF
	var edge:Dictionary=network.edges[base.edge]
	for x in network.crosswalks:
		if int(x.road)!=int(home.road) or int(x.node) not in [int(edge.a),int(edge.b)]:continue
		var d:float=Vector2(x.center).distance_to(base.near)+Vector2(x.center).distance_to(dest.near)
		if d<score:score=d;closest=x
	if closest.is_empty() or score>190.0:return base
	var start:Vector2=closest.a if Vector2(closest.a).distance_to(base.near)<Vector2(closest.b).distance_to(base.near) else closest.b
	var finish:Vector2=closest.b if start==closest.a else closest.a
	base.points=[base.near,start,finish,dest.near];base.cross=1;base.node=closest.node;base.to_work=true
	return base

func _select(camera,city,network)->void:
	var keep:Dictionary={}
	var focus:=Vector2(camera.focus.x,camera.focus.z)
	for family in city.households.values():
		if keep.size()>=PERSON_LIMIT:break
		var home:Dictionary=city.homes.get(family.home,{})
		if home.is_empty() or focus.distance_to(Vector2(home.x,home.z))>190.0:continue
		for member in family.members:
			if keep.size()>=PERSON_LIMIT:break
			var id:=str(member.id);var old:Dictionary=agents.get(id,{})
			if not old.is_empty():
				old.person=member;keep[id]=old
			else:
				var target_id:=str(member.get("destination",""))
				var work:Dictionary=city.workplaces.get(target_id,{})
				var route:=_walk_route(home,work,network)
				if route.is_empty():continue
				var points:Array=route.points
				var distance:=0.0 if int(route.cross)>=0 else Vector2(points[0]).distance_to(points[1])*float(posmod(hash(id),1000))/1000.0
				keep[id]={"person":member,"home":str(family.home),"target":target_id if route.get("to_work",false) else "","route":route,"segment":0,"distance":distance,"forward":true,"walking":true,"crossing":false,"stride":0.0}
			if family.members.find(member)>=1:break
	# Keep active crossings until completed even if the camera moves.
	for id in agents:
		if agents[id].crossing and not keep.has(id):keep[id]=agents[id]
	agents=keep

func crossing_busy(node:int)->bool:
	for a in agents.values():
		if bool(a.get("crossing",false)) and int(a.route.node)==node:return true
	return false

func _limb(center:Vector3,body:Basis,a:Vector3,b:Vector3,width:float,color:Color,depth:float)->void:
	var axis:Vector3=b-a
	if axis.length()<0.001:return
	var q:=Quaternion(Vector3.UP,axis.normalized())
	_put(limb_batch,limb_cursor,body*Basis(q),center+body*(a+b)*0.5,Vector3(width,axis.length()+width*0.45,depth),color);limb_cursor+=1

func _character(p:Dictionary,location:Vector2,direction:Vector2,terrain,phase:float,walking:bool=true)->void:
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
	var walk:=sin(phase)*0.48 if walking else 0.0
	center.y+=absf(walk)*0.035
	_part(center,basis,Vector3(0,1.10,0)*scale,Vector3(0.37,0.52,0.26)*scale,top,true)
	_part(center,basis,Vector3(0,0.80,0)*scale,Vector3(0.30,0.20,0.23)*scale,pants,true)
	_part(center,basis,Vector3(0,1.49,0.01)*scale,Vector3(0.235,0.30,0.225)*scale,skin,true)
	_part(center,basis,Vector3(0,1.595,-0.015)*scale,Vector3(0.244,0.145,0.245)*scale,hair,true)
	if int(p.sex)==1:
		_part(center,basis,Vector3(0,1.41,-0.095)*scale,Vector3(0.225,0.29,0.09)*scale,hair)
	for side in [-1.0,1.0]:
		# Eyes, alternating limbs and shoes. Real metre scale, subtle face details.
		_part(center,basis,Vector3(side*0.047,1.51,0.111)*scale,Vector3(0.024,0.013,0.013)*scale,Color("#463c37"))
		var leg:float=walk*float(side)
		var hip:=Vector3(float(side)*0.092,0.81,0)*scale
		var knee:=Vector3(float(side)*0.092,0.43,sin(leg)*0.20)*scale
		var foot:=Vector3(float(side)*0.092,0.10+maxf(0.0,-sin(leg))*0.07,sin(leg)*0.30+0.04)*scale
		_limb(center,basis,hip,knee,0.15*scale,pants,0.15*scale)
		_limb(center,basis,knee,foot,0.115*scale,pants,0.13*scale)
		_part(center,basis,foot,Vector3(0.15,0.14,0.26)*scale,Color("#353d42"),true)
		var shoulder:=Vector3(float(side)*0.20,1.28,0)*scale
		var elbow:=Vector3(float(side)*0.24,1.02,-sin(leg)*0.12)*scale
		var hand:=Vector3(float(side)*0.25,0.80,-sin(leg)*0.28+0.035)*scale
		_limb(center,basis,shoulder,elbow,0.12*scale,top,0.12*scale)
		_limb(center,basis,elbow,hand,0.089*scale,skin,0.092*scale)

func draw_frame(delta:float,camera,city,network,terrain,_elapsed:float,traffic_clock:float=0.0,junction_owner:Dictionary={})->void:
	clock+=delta;refresh+=delta;frame_clock+=delta
	if frame_clock<0.033:return
	var dt:=frame_clock;frame_clock=0
	var visible_now:bool=is_instance_valid(camera) and camera.distance<=260.0
	if refresh>=1.0 and visible_now:refresh=0.0;_select(camera,city,network)
	box_cursor=0;round_cursor=0;limb_cursor=0
	var displayed:=0
	for agent in agents.values():
		var r:Dictionary=agent.route;var p:Dictionary=agent.person;var points:Array=r.points
		var speed:=0.95 if float(p.age)>65 or float(p.age)<12 else 1.4
		var seg:=int(agent.segment);var forward:=bool(agent.forward)
		var a:Vector2=points[seg] if forward else points[seg+1]
		var b:Vector2=points[seg+1] if forward else points[seg]
		var length:=a.distance_to(b);var walking:=true
		if seg==int(r.cross) and not agent.crossing:
			if not network.pedestrian_green(int(r.node),traffic_clock) or junction_owner.has(int(r.node)):walking=false
			else:agent.crossing=true
		if walking:
			agent.distance=minf(length,float(agent.distance)+dt*speed);agent.stride=float(agent.stride)+dt*7.0
		var pos:=a.lerp(b,clampf(float(agent.distance)/maxf(length,0.001),0,1))
		agent.position=pos;agent.walking=walking;agent.displayed=visible_now and displayed<PERSON_LIMIT
		var dir:=(b-a).normalized()
		if walking and float(agent.distance)>=length-0.001:
			agent.crossing=false;agent.distance=0.0
			if forward and seg<points.size()-2:agent.segment=seg+1
			elif not forward and seg>0:agent.segment=seg-1
			else:agent.forward=not forward
		if visible_now and displayed<PERSON_LIMIT:
			_character(p,pos,dir,terrain,float(agent.stride),walking);displayed+=1
	box_batch.multimesh.visible_instance_count=box_cursor;round_batch.multimesh.visible_instance_count=round_cursor;limb_batch.multimesh.visible_instance_count=limb_cursor
	arrival_batch.multimesh.visible_instance_count=0
