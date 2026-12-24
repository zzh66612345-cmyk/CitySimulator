extends RefCounted
const GEO=preload("res://scripts/road_geometry.gd")
const SOURCE_CAP:={"pump":Vector3i(180,0,0),"sewage":Vector3i(0,260,0),"power":Vector3i(0,0,320)}
var capacity:=Vector3i.ZERO
var used:=Vector3i.ZERO
var road_service:Array=[]
var manual_service:Array=[]
var zone_service:Dictionary={}
var pipe_power:Array[bool]=[]
var components:Dictionary={}
var remaining:Dictionary={}
var road_water_group:Array[int]=[]
var pipe_groups:Array[int]=[]
var parents:Array[int]=[]

func _root(i:int)->int:
	while parents[i]!=i:
		parents[i]=parents[parents[i]];i=parents[i]
	return i
func _merge(a:int,b:int)->void:
	var x:=_root(a);var y:=_root(b)
	if x!=y:parents[y]=x
func _near_paths(a:Array[Vector2],b:Array[Vector2],d:float)->bool:
	for p in a:
		if GEO.distance(p,b)<=d:return true
	for p in b:
		if GEO.distance(p,a)<=d:return true
	for i in range(a.size()-1):
		for j in range(b.size()-1):
			if Geometry2D.segment_intersects_segment(a[i],a[i+1],b[j],b[j+1]) is Vector2:return true
	return false

func _consume(group:String,need:int)->bool:
	if int(remaining.get(group,0))<need:return false
	remaining[group]=int(remaining[group])-need
	return true

func rebuild(network,roads:Array,pipes:Array,buildings:Array,zones:Dictionary,types:Dictionary)->void:
	capacity=Vector3i.ZERO;used=Vector3i.ZERO;components.clear();remaining.clear();road_service.clear();manual_service.clear();zone_service.clear();pipe_power.clear();parents.clear();road_water_group.clear();pipe_groups.clear()
	var count:=roads.size()
	var pipe_paths:Array=[]
	for p in pipes:pipe_paths.append(GEO.points(p))
	for i in range(count+pipes.size()):parents.append(i)
	for i in range(count):
		_merge(i,network.component(i))
	for i in range(pipes.size()):
		var pp:Array[Vector2]=pipe_paths[i]
		for r in range(count):
			if _near_paths(pp,network.road_paths[r],10.0):_merge(count+i,r)
		for j in range(i):
			if _near_paths(pp,pipe_paths[j],12):_merge(count+i,count+j)
	for i in range(count):road_water_group.append(_root(i))
	for i in range(pipes.size()):pipe_groups.append(_root(count+i))
	# Source capacity joins exactly one connected network, never teleports to isolated roads.
	for b in buildings:
		if not SOURCE_CAP.has(b.kind):continue
		var cap:Vector3i=SOURCE_CAP[b.kind]
		capacity+=cap
		var point:=Vector2(float(b.x),float(b.z))
		var road:int=network.nearest(point,float(b.radius)+55)
		if b.kind=="pump":
			var group:=road_water_group[road] if road>=0 else -1
			var best:=22.0
			for i in range(pipes.size()):
				var dist:=GEO.distance(point,pipe_paths[i])
				if dist<best:best=dist;group=pipe_groups[i]
			if group>=0:
				var key:="w%d"%group
				components[key]=int(components.get(key,0))+cap.x
		elif road>=0:
			var key:=("s" if b.kind=="sewage" else "e")+str(network.component(road))
			components[key]=int(components.get(key,0))+(cap.y if b.kind=="sewage" else cap.z)
	remaining=components.duplicate()
	for i in range(count):
		var c:int=network.component(i)
		road_service.append([int(components.get("w%d"%road_water_group[i],0))>0,int(components.get("s%d"%c,0))>0,int(components.get("e%d"%c,0))>0])
	for i in range(pipes.size()):pipe_power.append(int(components.get("w%d"%pipe_groups[i],0))>0)
	for b in buildings:
		if SOURCE_CAP.has(b.kind):manual_service.append([true,true,true]);continue
		var p:=Vector2(float(b.x),float(b.z))
		var road:int=network.nearest(p,float(b.radius)+55)
		var water_group:=road_water_group[road] if road>=0 else -1
		var best:=float(b.radius)+42
		for i in range(pipes.size()):
			if not pipe_power[i]:continue
			var dist:=GEO.distance(p,pipe_paths[i])
			if dist<best:best=dist;water_group=pipe_groups[i]
		var demand:int=types.get(b.kind,{"demand":0}).demand
		manual_service.append(_allocate(water_group,network.component(road),Vector3i(demand,demand,maxi(2,demand/2))))
	for id in zones:
		var z:Dictionary=zones[id]
		var road:int=int(z.road)
		if road<0 or road>=count:
			zone_service[id]=[false,false,false];continue
		var cell_count:int=z.get("cells",[id]).size()
		var demand:=maxi(2,roundi(float(cell_count)*(2.5 if z.kind=="res_low" else (7.0 if z.kind=="res_high" else (3.5 if z.kind=="com_low" else (5.0 if z.kind=="ind_low" else 8.0))))))
		zone_service[id]=_allocate(road_water_group[road],network.component(road),Vector3i(demand,demand,maxi(3,demand/2)))

func _allocate(water:int,component:int,demand:Vector3i)->Array:
	var w:=water>=0 and _consume("w%d"%water,demand.x)
	var s:=component>=0 and _consume("s%d"%component,demand.y)
	var e:=component>=0 and _consume("e%d"%component,demand.z)
	if w:used.x+=demand.x
	if s:used.y+=demand.y
	if e:used.z+=demand.z
	return [w,s,e]
