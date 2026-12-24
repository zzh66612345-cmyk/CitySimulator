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
