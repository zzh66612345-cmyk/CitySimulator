extends RefCounted
## Road network: directed vehicle edges, undirected utilities, intersection approaches.
const GEO=preload("res://scripts/road_geometry.gd")
var nodes:Array[Vector2]=[]
var node_keys:Dictionary={}
var edges:Array=[]
var outgoing:Dictionary={}
var approaches:Dictionary={}
var road_components:Array[int]=[]
var parents:Array[int]=[]
var road_paths:Array=[]
var roads:Array=[]
var signals:Dictionary={}

func _node(p:Vector2)->int:
	var k:=Vector2i(roundi(p.x*4),roundi(p.y*4))
	if node_keys.has(k):return node_keys[k]
	var id:=nodes.size();nodes.append(p);node_keys[k]=id;outgoing[id]=[];approaches[id]=[]
	return id

func _root(i:int)->int:
	while parents[i]!=i:
		parents[i]=parents[parents[i]]
		i=parents[i]
	return i
func _merge(a:int,b:int)->void:
	var x:=_root(a);var y:=_root(b)
	if x!=y:parents[y]=x

func _arm(node:int,road:int,other:int)->void:
	var dir:Vector2=(nodes[other]-nodes[node]).normalized()
	for a in approaches[node]:
		if a.dir.dot(dir)>0.995:return
	approaches[node].append({"road":road,"dir":dir,"width":float(roads[road].width),"highway":str(roads[road].kind).begins_with("highway")})

func _edge(a:int,b:int,road:int)->void:
	if a==b:return
	var id:=edges.size()
	edges.append({"a":a,"b":b,"road":road,"length":nodes[a].distance_to(nodes[b]),"speed":22.0 if str(roads[road].kind).begins_with("highway") else 10.0})
	outgoing[a].append(id)

func rebuild(input:Array,junctions:Array)->void:
	nodes.clear();node_keys.clear();edges.clear();outgoing.clear();approaches.clear();signals.clear();road_paths.clear();parents.clear();road_components.clear()
	roads=input
	var junction_nodes:Dictionary={}
	for j in junctions:
		var id:=_node(j.p);junction_nodes[id]=j
	for i in range(roads.size()):
		parents.append(i);road_paths.append(GEO.points(roads[i]))
	var used:Dictionary={}
	for i in range(roads.size()):
		var path:Array[Vector2]=road_paths[i]
		for k in range(path.size()-1):
			var a:=path[k];var b:=path[k+1];var delta:=b-a
			if delta.length()<0.02:continue
			var stations:Array=[{"id":_node(a),"t":0.0},{"id":_node(b),"t":1.0}]
			for id in junction_nodes:
				var p:Vector2=nodes[id]
				var q:=Geometry2D.get_closest_point_to_segment(p,a,b)
				if q.distance_to(p)<=1.55:
					stations.append({"id":id,"t":clampf((q-a).dot(delta)/delta.length_squared(),0,1)})
			stations.sort_custom(func(x,y):return x.t<y.t)
			var ids:Array[int]=[]
			for st in stations:
				var id:int=st.id
				if used.has(id):_merge(i,int(used[id]))
				else:used[id]=i
				if ids.is_empty() or ids[-1]!=id:ids.append(id)
			for j in range(ids.size()-1):
				var from:=ids[j];var to:=ids[j+1]
				if nodes[from].distance_to(nodes[to])<0.15:continue
				_arm(from,i,to);_arm(to,i,from)
				_edge(from,to,i)
				if roads[i].kind!="road_one":_edge(to,from,i)
	for i in range(roads.size()):road_components.append(_root(i))
	for id in junction_nodes:
		var arms:Array=approaches[id]
		var urban:=0
		for arm in arms:
			if not arm.highway:urban+=1
		if urban>=3 and urban==arms.size():
			signals[id]={"axis":arms[0].dir,"arms":arms}
	_external_routes()

func nearest(p:Vector2,max_distance:float,urban_only:bool=false)->int:
	var dist:=max_distance
	var result:=-1
	for i in range(roads.size()):
		if urban_only and str(roads[i].kind).begins_with("highway"):continue
		var d:=GEO.distance(p,road_paths[i])-float(roads[i].width)*0.5
		if d<dist:dist=d;result=i
	return result

func component(road:int)->int:
	return road_components[road] if road>=0 and road<road_components.size() else -1

func green(node:int,direction:Vector2,clock:float)->bool:
	if not signals.has(node):return true
	var axis:Vector2=signals[node].axis
	var primary:=absf(axis.dot(direction))>0.707
	var phase:=fposmod(clock,16.0)
	return (phase<7.0 and primary) or (phase>=8.0 and phase<15.0 and not primary)

func next_edge(edge:int,rng:RandomNumberGenerator)->int:
	var used:Dictionary=edges[edge]
	var options:Array=outgoing.get(used.b,[])
	var choices:Array=[]
	for id in options:
		if edges[id].b!=used.a:choices.append(id)
	if choices.is_empty():choices=options
	return -1 if choices.is_empty() else int(choices[rng.randi_range(0,choices.size()-1)])

## Multi-source directed reachability from the outside world.
var gateways:Array[int]=[]
var entry_parent:Dictionary={}
var entry_distance:Dictionary={}
var exit_reachable:Dictionary={}
func _external_routes()->void:
	gateways.clear();entry_parent.clear();entry_distance.clear();exit_reachable.clear()
	var reverse:Dictionary={}
	for i in range(edges.size()):
		var e:Dictionary=edges[i]
		if not reverse.has(e.b):reverse[e.b]=[]
		reverse[e.b].append(i)
	for i in range(nodes.size()):
		var p:=nodes[i]
		if maxf(absf(p.x),absf(p.y))<2960.0:continue
		for arm in approaches[i]:
			if arm.highway:
				gateways.append(i);break
	var queue:Array[int]=gateways.duplicate()
	for id in gateways:entry_parent[id]=-1;entry_distance[id]=0.0;exit_reachable[id]=true
	var head:=0
	while head<queue.size():
		var node:=queue[head];head+=1
		for e_id in outgoing.get(node,[]):
			var e:Dictionary=edges[e_id]
			if entry_parent.has(e.b):continue
			entry_parent[e.b]=e_id;entry_distance[e.b]=float(entry_distance[node])+float(e.length)
			queue.append(e.b)
	queue=gateways.duplicate();head=0
	while head<queue.size():
		var node:=queue[head];head+=1
		for e_id in reverse.get(node,[]):
			var e:Dictionary=edges[e_id]
			if exit_reachable.has(e.a):continue
			exit_reachable[e.a]=true;queue.append(e.a)

func arrival_route(road:int,p:Vector2)->Array[Vector2]:
	var result:Array[Vector2]=[]
	if road<0 or road>=roads.size() or gateways.is_empty():return result
	var chosen:=-1;var target:=Vector2.ZERO;var cost:=INF
	for i in range(edges.size()):
		var e:Dictionary=edges[i]
		if e.road!=road or not entry_parent.has(e.a) or not exit_reachable.has(e.b):continue
		var q:=Geometry2D.get_closest_point_to_segment(p,nodes[e.a],nodes[e.b])
		var score:=q.distance_to(p)*20.0+float(entry_distance[e.a])+nodes[e.a].distance_to(q)
		if score<cost:chosen=i;target=q;cost=score
	if chosen<0:return result
	var node:int=edges[chosen].a
	result.append(target)
	if target.distance_to(nodes[node])>0.05:result.append(nodes[node])
	var guard:=nodes.size()+1
	while int(entry_parent.get(node,-1))>=0 and guard>0:
		var e:Dictionary=edges[entry_parent[node]]
		node=e.a;result.append(nodes[node]);guard-=1
	result.reverse()
	return result

func route_length(points:Array)->float:
	var length:=0.0
	for i in range(points.size()-1):length+=Vector2(points[i]).distance_to(Vector2(points[i+1]))
	return length

## Background through-traffic is strictly highway-only, never on a local ramp/dead end.
func through_routes()->Array:
	var result:Array=[]
	for start in gateways:
		var queue:Array[int]=[start];var visited:Dictionary={start:-1};var head:=0
		var end:=-1
		while head<queue.size():
			var node:int=queue[head];head+=1
			if node!=start and gateways.has(node):
				end=node;break
			for e_id in outgoing.get(node,[]):
				var e:Dictionary=edges[e_id]
				if not str(roads[e.road].kind).begins_with("highway") or visited.has(e.b):continue
				visited[e.b]=e_id;queue.append(e.b)
		if end<0:continue
		var route:Array[int]=[]
		var cursor:=end
		while cursor!=start:
			var edge_id:int=visited[cursor]
			route.push_front(edge_id);cursor=edges[edge_id].a
		if not route.is_empty():result.append(route)
	return result
