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
var crosswalks:Array=[]
var road_edges:Dictionary={}
var directed_component:Dictionary={}
var road_load:Dictionary={}

func _node(p:Vector2,layer:int=0)->int:
	var k:=Vector3i(roundi(p.x*4),roundi(p.y*4),layer)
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
	approaches[node].append({"road":road,"dir":dir,"width":float(roads[road].width),"highway":str(roads[road].kind).begins_with("highway") or str(roads[road].get("structure","surface"))!="surface"})

func _edge(a:int,b:int,road:int)->void:
	if a==b:return
	var id:=edges.size()
	edges.append({"a":a,"b":b,"road":road,"length":nodes[a].distance_to(nodes[b]),"speed":30.0 if str(roads[road].kind).begins_with("highway") else 11.0})
	outgoing[a].append(id)
	if not road_edges.has(road):road_edges[road]=[]
	road_edges[road].append(id)

func rebuild(input:Array,junctions:Array)->void:
	nodes.clear();node_keys.clear();edges.clear();outgoing.clear();approaches.clear();signals.clear();crosswalks.clear();road_paths.clear();parents.clear();road_components.clear();road_edges.clear();directed_component.clear()
	roads=input
	road_load.clear()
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
			var layer:int=i+1 if str(roads[i].get("structure","surface"))!="surface" else 0
			var stations:Array=[{"id":_node(a,0 if k==0 else layer),"t":0.0},{"id":_node(b,0 if k==path.size()-2 else layer),"t":1.0}]
			for id in junction_nodes:
				if junction_nodes[id].has("roads") and not junction_nodes[id].roads.has(i):continue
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
			var widest:=0.0
			for arm in arms:widest=maxf(widest,float(arm.width))
			signals[id]={"axis":arms[0].dir,"arms":arms,"setback":widest*0.53+3.0}
			for arm in arms:
				var dir:Vector2=arm.dir;var normal:=Vector2(-dir.y,dir.x)
				var center:Vector2=nodes[id]+dir*float(signals[id].setback)
				var shoulder:=float(arm.width)*0.5-0.8
				crosswalks.append({"node":id,"road":arm.road,"dir":dir,"center":center,"a":center-normal*shoulder,"b":center+normal*shoulder,"width":arm.width})
	_external_routes()
	_directed_components()

func nearest(p:Vector2,max_distance:float,urban_only:bool=false)->int:
	var dist:=max_distance
	var result:=-1
	for i in range(roads.size()):
		if str(roads[i].get("structure","surface"))!="surface" or (urban_only and str(roads[i].kind).begins_with("highway")):continue
		var d:=GEO.distance(p,road_paths[i])-float(roads[i].width)*0.5
		if d<dist:dist=d;result=i
	return result

func component(road:int)->int:
	return road_components[road] if road>=0 and road<road_components.size() else -1

# All-red clearance plus a protected pedestrian phase.
func signal_state(node:int,direction:Vector2,clock:float)->int:
	if not signals.has(node):return 2
	var axis:Vector2=signals[node].axis
	var primary:=absf(axis.dot(direction))>0.707
	var phase:=fposmod(clock,38.0)
	if primary:
		if phase<9.0:return 2
		if phase<11.0:return 1
	else:
		if phase>=13.0 and phase<22.0:return 2
		if phase>=22.0 and phase<24.0:return 1
	return 0

func green(node:int,direction:Vector2,clock:float)->bool:
	return signal_state(node,direction,clock)==2

func pedestrian_green(node:int,clock:float)->bool:
	return signals.has(node) and fposmod(clock,38.0)>=26.0 and fposmod(clock,38.0)<32.0

func stop_distance(node:int)->float:
	return float(signals.get(node,{}).get("setback",0.0))+4.2 if signals.has(node) else 0.0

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

func arrival_plan(road:int,p:Vector2)->Dictionary:
	if road<0 or road>=roads.size() or gateways.is_empty():return {}
	var chosen:=-1;var target:=Vector2.ZERO;var cost:=INF
	for i in road_edges.get(road,[]):
		var e:Dictionary=edges[i]
		if not entry_parent.has(e.a) or not exit_reachable.has(e.b):continue
		var q:=Geometry2D.get_closest_point_to_segment(p,nodes[e.a],nodes[e.b])
		var score:=q.distance_to(p)*20.0+float(entry_distance[e.a])+nodes[e.a].distance_to(q)
		if score<cost:chosen=i;target=q;cost=score
	if chosen<0:return {}
	var route:Array=[chosen]
	var node:int=edges[chosen].a
	var guard:=nodes.size()+1
	while int(entry_parent.get(node,-1))>=0 and guard>0:
		var id:int=entry_parent[node]
		route.push_front(id);node=edges[id].a;guard-=1
	var end:=nodes[edges[chosen].a].distance_to(target)
	var length:=end
	for i in range(route.size()-1):length+=float(edges[route[i]].length)
	return {"route":route,"start":0.0,"end":end,"length":length}

func arrival_route(road:int,p:Vector2)->Array[Vector2]:
	var result:Array[Vector2]=[]
	var plan:=arrival_plan(road,p)
	if plan.is_empty():return result
	for id in plan.route:result.append(nodes[edges[id].a])
	var last:Dictionary=edges[plan.route[-1]]
	var point:=nodes[last.a].lerp(nodes[last.b],clampf(float(plan.end)/maxf(0.01,float(last.length)),0,1))
	if result.is_empty() or result[-1].distance_to(point)>0.05:result.append(point)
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

## Strong connectivity: households must be able to commute in BOTH directions.
func _directed_components()->void:
	var reverse:Dictionary={}
	for edge in edges:
		if not reverse.has(edge.b):reverse[edge.b]=[]
		reverse[edge.b].append(edge.a)
	var visited:Dictionary={};var order:Array[int]=[]
	for start in range(nodes.size()):
		if visited.has(start):continue
		var stack:Array=[Vector2i(start,0)];visited[start]=true
		while not stack.is_empty():
			var frame:Vector2i=stack[-1];var links:Array=outgoing[frame.x]
			if frame.y>=links.size():order.append(frame.x);stack.pop_back();continue
			stack[-1]=Vector2i(frame.x,frame.y+1)
			var next:int=edges[links[frame.y]].b
			if not visited.has(next):visited[next]=true;stack.append(Vector2i(next,0))
	order.reverse()
	for start in order:
		if directed_component.has(start):continue
		var stack:Array[int]=[start];directed_component[start]=start
		while not stack.is_empty():
			var node:int=stack.pop_back()
			for prev in reverse.get(node,[]):
				if not directed_component.has(prev):directed_component[prev]=start;stack.append(prev)

func frontage(road:int,p:Vector2)->Array:
	var result:Array=[];var best:=INF
	for id in road_edges.get(road,[]):
		var e:Dictionary=edges[id]
		var q:=Geometry2D.get_closest_point_to_segment(p,nodes[e.a],nodes[e.b])
		var d:=q.distance_to(p)
		if d<best-0.05:best=d;result.clear()
		if d<=best+0.05:result.append({"edge":id,"distance":nodes[e.a].distance_to(q)})
	return result

func commute_component(road:int,p:Vector2)->int:
	for st in frontage(road,p):
		var e:Dictionary=edges[st.edge]
		var comp:=int(directed_component.get(e.a,-1))
		if comp>=0 and comp==int(directed_component.get(e.b,-2)):return comp
	return -1

## Actual directed edge sequence with start and end positions on roadside frontage.
func commute_route(road_a:int,point_a:Vector2,road_b:int,point_b:Vector2)->Dictionary:
	var starts:=frontage(road_a,point_a);var ends:=frontage(road_b,point_b)
	var best:=INF;var result:Dictionary={}
	for st in starts:
		var first:Dictionary=edges[st.edge]
		var queue:Array[int]=[first.b];var parent:Dictionary={first.b:-1};var head:=0
		while head<queue.size():
			var node:int=queue[head];head+=1
			for id in outgoing[node]:
				var next:int=edges[id].b
				if not parent.has(next):parent[next]=id;queue.append(next)
		for en in ends:
			var last:Dictionary=edges[en.edge]
			var route:Array=[st.edge]
			var distance:=0.0
			if st.edge==en.edge and float(en.distance)>=float(st.distance):
				distance=float(en.distance)-float(st.distance)
			elif parent.has(last.a):
				var middle:Array=[];var cursor:int=last.a
				while int(parent[cursor])>=0:
					var id:int=parent[cursor];middle.push_front(id);cursor=edges[id].a
				route.append_array(middle);route.append(en.edge)
				distance=float(first.length)-float(st.distance)+float(en.distance)
				for id in middle:distance+=float(edges[id].length)
			else:continue
			if distance<best:
				best=distance;result={"route":route,"start":st.distance,"end":en.distance,"length":distance}
	return result

## A parking trip is directed to the actual roadside bay. Never enter the
## opposite side of a two-way street or make a U-turn at a signal/interchange.
func parking_frontage(road:int,p:Vector2,departure:bool)->Array:
	var result:Array=[];var best:=INF
	if road<0 or road>=roads.size() or str(roads[road].kind).begins_with("highway"):return result
	for id in road_edges.get(road,[]):
		var e:Dictionary=edges[id];var a:Vector2=nodes[e.a];var b:Vector2=nodes[e.b];var dir:Vector2=(b-a).normalized()
		var q:=Geometry2D.get_closest_point_to_segment(p,a,b)
		if str(roads[road].kind)!="road_one" and (p-q).dot(Vector2(-dir.y,dir.x))<=0.1:continue
		var raw:=a.distance_to(q)
		var station:=raw+(4.5 if departure else -4.5)
		var low:=maxf(2.2,stop_distance(int(e.a))+1.5) if approaches.get(e.a,[]).size()>=3 else 0.3
		var high:=float(e.length)-(maxf(2.2,stop_distance(int(e.b))+1.5) if approaches.get(e.b,[]).size()>=3 else 0.3)
		if high<=low or station<low-1.0 or station>high+1.0:continue
		var dist:=p.distance_to(q)
		if dist<best-0.1:best=dist;result.clear()
		if dist<=best+0.1:result.append({"edge":id,"distance":clampf(station,low,high)})
	return result

func legal_transition(from:int,to:int)->bool:
	var a:Dictionary=edges[from];var b:Dictionary=edges[to]
	if int(a.b)!=int(b.a):return false
	if int(a.a)!=int(b.b):return true
	return approaches.get(a.b,[]).size()<=1 and not str(roads[a.road].kind).begins_with("highway")

func _edge_cost(id:int)->float:
	var e:Dictionary=edges[id]
	return float(e.length)/float(e.speed)*(1.0+float(road_load.get(e.road,0.0))*1.45)

func _heap_push(heap:Array,item:Vector2)->void:
	heap.append(item);var i:=heap.size()-1
	while i>0:
		var parent:=(i-1)/2
		if Vector2(heap[parent]).x<=item.x:break
		heap[i]=heap[parent];i=parent
	heap[i]=item
func _heap_pop(heap:Array)->Vector2:
	var out:Vector2=heap[0];var item:Vector2=heap.pop_back()
	if heap.is_empty():return out
	var i:=0
	while i*2+1<heap.size():
		var child:=i*2+1
		if child+1<heap.size() and Vector2(heap[child+1]).x<Vector2(heap[child]).x:child+=1
		if Vector2(heap[child]).x>=item.x:break
		heap[i]=heap[child];i=child
	heap[i]=item
	return out
func _path_from_edges(starts:Array,ends:Dictionary)->Array:
	var heap:Array=[];var previous:Dictionary={};var costs:Dictionary={}
	for id in starts:
		if costs.has(id):continue
		var cost:=_edge_cost(int(id));costs[id]=cost;previous[id]=-1;_heap_push(heap,Vector2(cost,id))
	var found:=-1
	while not heap.is_empty():
		var item:=_heap_pop(heap);var id:=int(item.y)
		if item.x>float(costs[id])+0.01:continue
		if ends.has(id):found=id;break
		for next in outgoing.get(edges[id].b,[]):
			if not legal_transition(id,next):continue
			var cost:=float(costs[id])+_edge_cost(next)
			if cost>=float(costs.get(next,INF)):continue
			costs[next]=cost;previous[next]=id;_heap_push(heap,Vector2(cost,next))
	if found<0:return []
	var result:Array=[]
	while found>=0:result.push_front(found);found=int(previous[found])
	return result

func station_route(st:Dictionary,en:Dictionary)->Dictionary:
	var route:Array=[]
	if int(st.edge)==int(en.edge) and float(en.distance)>float(st.distance):route=[st.edge]
	else:
		var nexts:Array=[]
		for next in outgoing.get(edges[st.edge].b,[]):
			if legal_transition(st.edge,next):nexts.append(next)
		route=_path_from_edges(nexts,{int(en.edge):true})
		if not route.is_empty():route.push_front(st.edge)
	return _parking_result(route,float(st.distance),float(en.distance))

func _parking_result(route:Array,start:float,end:float)->Dictionary:
	if route.is_empty():return {}
	var length:=end-start
	for i in range(route.size()-1):length+=float(edges[route[i]].length)
	return {"route":route,"start":start,"end":end,"length":maxf(0.0,length)}

func parking_arrival(road:int,p:Vector2)->Dictionary:
	var starts:Array=[]
	for gateway in gateways:starts.append_array(outgoing.get(gateway,[]))
	var ends:Dictionary={}
	for s in parking_frontage(road,p,false):ends[s.edge]=s.distance
	var route:=_path_from_edges(starts,ends)
	if route.is_empty():return {}
	return _parking_result(route,0.0,float(ends[route[-1]]))

# A delayed arrival may abandon its trip, but must drive out through a legal
# outside gateway from its CURRENT edge, rather than disappear on the road.
func exit_from_edge(edge:int)->Array:
	if edge<0 or edge>=edges.size():return []
	var ends:Dictionary={}
	for i in range(edges.size()):
		if gateways.has(int(edges[i].b)):ends[i]=true
	return _path_from_edges([edge],ends)

func parking_exit(road:int,p:Vector2)->Dictionary:
	var ends:Dictionary={}
	for i in range(edges.size()):
		if gateways.has(int(edges[i].b)):ends[i]=true
	for st in parking_frontage(road,p,true):
		var route:=_path_from_edges([st.edge],ends)
		if not route.is_empty():return _parking_result(route,float(st.distance),float(edges[route[-1]].length))
	return {}

func parking_commute(road_a:int,p:Vector2,road_b:int,q:Vector2)->Dictionary:
	var best:Dictionary={};var best_len:=INF
	for st in parking_frontage(road_a,p,true):
		for en in parking_frontage(road_b,q,false):
			var route:Array=[]
			if int(st.edge)==int(en.edge) and float(en.distance)>=float(st.distance):route=[st.edge]
			else:
				var nexts:Array=[]
				for next in outgoing.get(edges[st.edge].b,[]):
					if legal_transition(int(st.edge),int(next)):nexts.append(next)
				route=_path_from_edges(nexts,{int(en.edge):true})
				if not route.is_empty():route.push_front(st.edge)
			if route.is_empty():continue
			var result:=_parking_result(route,float(st.distance),float(en.distance))
			if float(result.length)<best_len:best_len=float(result.length);best=result
	return best
