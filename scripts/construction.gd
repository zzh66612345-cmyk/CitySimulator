extends Node3D
## Initial city-building gameplay. Data is independent of rendering and persisted in the save.
signal changed
const START_FUNDS:=250000
const ROAD_TYPES:={"road_small":{"width":12.0,"price":8},"road_wide":{"width":23.0,"price":15}}
const BUILD_TYPES:={
	"house":{"radius":11.0,"cost":900,"demand":10,"population":12},
	"shop":{"radius":15.0,"cost":1500,"demand":15,"population":0},
	"factory":{"radius":20.0,"cost":2700,"demand":25,"population":0},
	"pump":{"radius":13.0,"cost":3500,"demand":0,"population":0},
}
var terrain:Node3D
var funds:=START_FUNDS
var roads:Array=[]
var pipes:Array=[]
var buildings:Array=[]
var history:Array=[]
var visual:Node3D
var pipe_visual:Node3D
var info_visual:Node3D
var tool:="browse"
var anchor:Variant=null
var marker:MeshInstance3D
var status:="选择下方建设工具"
var show_water:=false
var watered:=0
var water_used:=0
var water_capacity:=0
var population:=0
var powered_pipes:Array[bool]=[]
var supplied:Array[bool]=[]

func _ready()->void:
	visual=Node3D.new();add_child(visual)
	pipe_visual=Node3D.new();add_child(pipe_visual)
	info_visual=Node3D.new();add_child(info_visual)

func _vec(a:Array)->Vector2:
	return Vector2(float(a[0]),float(a[1]))
func _ary(p:Vector2)->Array:
	return [p.x,p.y]
func _point(d:Dictionary)->Vector2:
	return Vector2(float(d.x),float(d.z))
func _inside(p:Vector2)->bool:
	return absf(p.x)<2975 and absf(p.y)<2975
func _land(p:Vector2)->bool:
	return _inside(p) and terrain.height_at(p.x,p.y)>terrain.WATER_LEVEL+1.0
func _dist(p:Vector2,a:Vector2,b:Vector2)->float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))

func _snap(p:Vector2,water:bool)->Vector2:
	var result:=p.snapped(Vector2(2,2))
	var best:=18.0 if water else 15.0
	for segment in (pipes if water else roads):
		var q:=Geometry2D.get_closest_point_to_segment(p,_vec(segment.a),_vec(segment.b))
		if q.distance_to(p)<best:
			result=q;best=q.distance_to(p)
	if water:
		for building in buildings:
			if building.kind=="pump" and _point(building).distance_to(p)<best:
				result=_point(building);best=result.distance_to(p)
	return result

func select_tool(id:String)->void:
	tool=id
	anchor=null
	_remove_marker()
	show_water=id in ["pipe","pump"]
	pipe_visual.visible=show_water
	info_visual.visible=show_water
	match id:
		"road_small","road_wide":status="点击道路起点，再点击终点"
		"pipe":status="点击管线起点，再点击终点"
		"pump":status="在河岸陆地点击放置取水站"
		"house","shop","factory":status="点击道路旁的空地放置建筑"
		_:status="单指拖动 · 双指缩放与旋转"
	changed.emit()

func cancel()->void:
	select_tool("browse")

func tap(p:Vector2)->void:
	if tool=="browse":
		for b in buildings:
			if _point(b).distance_to(p)<=float(b.radius)+8:
				var idx:=buildings.find(b)
				status=("%s · %s"%[_building_name(b.kind),"供水正常" if supplied[idx] else "未接通供水"]) if b.kind!="pump" else "取水站 · 供水容量 180"
				changed.emit()
				return
		return
	if tool in ["road_small","road_wide","pipe"]:
		var q:=_snap(p,tool=="pipe")
		if anchor==null:
			if not _inside(q) or (tool!="pipe" and not _land(q)):
				_set_status("请选择陆地上的有效起点")
				return
			anchor=q
			_mark(q)
			_set_status("已选起点，点击终点完成建设")
			return
		var a:Vector2=anchor
		var success:=place_pipe(a,q) if tool=="pipe" else place_road(a,q,tool)
		if success:
			anchor=q
			_mark(q)
			status+=" · 可继续建设"
			changed.emit()
		return
	place_building(p.snapped(Vector2(2,2)),tool)

func _set_status(s:String)->void:
	status=s;changed.emit()

func _remove_marker()->void:
	if is_instance_valid(marker):
		marker.queue_free()
		marker=null

func _mark(p:Vector2)->void:
	_remove_marker()
	var mesh:=CylinderMesh.new();mesh.top_radius=8;mesh.bottom_radius=8;mesh.height=0.7;mesh.radial_segments=24
	marker=MeshInstance3D.new()
	marker.mesh=mesh
	marker.material_override=_mat(Color("#d6e8a1"))
	marker.position=Vector3(p.x,maxf(terrain.height_at(p.x,p.y),terrain.WATER_LEVEL)+1.1,p.y)
	add_child(marker)

func _building_name(kind:String)->String:
	return {"house":"住宅","shop":"商业","factory":"工业","pump":"取水站"}.get(kind,"建筑")

func place_road(a:Vector2,b:Vector2,kind:String)->bool:
	if not ROAD_TYPES.has(kind) or not _land(a) or not _land(b):
		_set_status("道路两端必须位于陆地")
		return false
	var length:=a.distance_to(b)
	if length<14 or length>1800:
		_set_status("道路长度须在 14 至 1800 米之间")
		return false
	var width:float=ROAD_TYPES[kind].width
	for building in buildings:
		if _dist(_point(building),a,b)<float(building.radius)+width*0.5+2:
			_set_status("道路与现有建筑重叠");return false
	for road in roads:
		if (_vec(road.a).distance_to(a)<3 and _vec(road.b).distance_to(b)<3) or (_vec(road.a).distance_to(b)<3 and _vec(road.b).distance_to(a)<3):
			_set_status("此处已有道路");return false
	var bridge:=false
	var samples:=maxi(2,ceili(length/12))
	var last_y:float=terrain.height_at(a.x,a.y)
	for j in range(1,samples+1):
		var p:=a.lerp(b,float(j)/samples)
		var h:float=terrain.height_at(p.x,p.y)
		if h<terrain.WATER_LEVEL+0.5:
			bridge=true
		if absf(h-last_y)>length/float(samples)*0.38 and h>terrain.WATER_LEVEL+6 and last_y>terrain.WATER_LEVEL+6:
			_set_status("地形过陡，请调整道路路线")
			return false
		last_y=h
	var cost:=ceili(length*float(ROAD_TYPES[kind].price))+(500 if bridge else 0)
	if funds<cost:
		_set_status("资金不足");return false
	roads.append({"a":_ary(a),"b":_ary(b),"width":width,"kind":kind,"bridge":bridge,"cost":cost})
	funds-=cost
	history.append("road")
	_rebuild()
	_set_status("已建设 %d 米%s  −%d"%[roundi(length),"桥梁" if bridge else "道路",cost])
	return true

func place_pipe(a:Vector2,b:Vector2)->bool:
	if not _inside(a) or not _inside(b) or a.distance_to(b)<8 or a.distance_to(b)>1800:
		_set_status("管线长度须在 8 至 1800 米之间");return false
	for line in pipes:
		if (_vec(line.a).distance_to(a)<3 and _vec(line.b).distance_to(b)<3) or (_vec(line.a).distance_to(b)<3 and _vec(line.b).distance_to(a)<3):
			_set_status("此处已有管线");return false
	var cost:=ceili(a.distance_to(b)*4)
	if funds<cost:
		_set_status("资金不足");return false
	pipes.append({"a":_ary(a),"b":_ary(b),"cost":cost})
	funds-=cost;history.append("pipe")
	_rebuild()
	_set_status("已建设 %d 米供水管线  −%d"%[roundi(a.distance_to(b)),cost])
	return true

func place_building(p:Vector2,kind:String)->bool:
	if not BUILD_TYPES.has(kind) or not _land(p):
		_set_status("此处不能放置建筑");return false
	var radius:float=BUILD_TYPES[kind].radius
	var h:float=terrain.height_at(p.x,p.y)
	for offset in [Vector2(radius,0),Vector2(-radius,0),Vector2(0,radius),Vector2(0,-radius)]:
		var q:Vector2=p+offset
		if not _land(q) or absf(terrain.height_at(q.x,q.y)-h)>7:
			_set_status("地块不平坦或靠近水面");return false
	for building in buildings:
		if p.distance_to(_point(building))<radius+float(building.radius)+3:
			_set_status("与现有建筑重叠");return false
	var near_road:=false
	for road in roads:
		var distance:=_dist(p,_vec(road.a),_vec(road.b))
		if distance<radius+float(road.width)*0.5+2:
			_set_status("建筑不能覆盖道路");return false
		if distance<radius+float(road.width)*0.5+55:
			near_road=true
	if kind=="pump":
		var shore:float=absf(p.x-terrain.river_x(p.y))-terrain.river_width(p.y)
		if shore<15 or shore>115:
			_set_status("取水站必须放在河岸附近");return false
	elif not near_road:
		_set_status("请先建设附近道路");return false
	var cost:int=BUILD_TYPES[kind].cost
	if funds<cost:
		_set_status("资金不足");return false
	buildings.append({"x":p.x,"z":p.y,"kind":kind,"radius":radius,"cost":cost})
	funds-=cost;history.append("building")
	_rebuild()
	_set_status("已放置%s  −%d"%[_building_name(kind),cost])
	return true

func undo()->void:
	if history.is_empty():
		_set_status("没有可撤销的建设");return
	var kind:String=history.pop_back()
	var target:Array=roads if kind=="road" else (pipes if kind=="pipe" else buildings)
	if not target.is_empty():
		var data:Dictionary=target.pop_back()
		funds+=int(data.cost)
	anchor=null;_remove_marker()
	_rebuild()
	_set_status("已撤销上一步建设")

func snapshot()->Dictionary:
	return {"funds":funds,"roads":roads.duplicate(true),"pipes":pipes.duplicate(true),"buildings":buildings.duplicate(true),"history":history.duplicate()}

func restore(data:Dictionary)->void:
	funds=clampi(int(data.get("funds",START_FUNDS)),0,100000000)
	roads=data.get("roads",[]) if data.get("roads",[]) is Array else []
	pipes=data.get("pipes",[]) if data.get("pipes",[]) is Array else []
	buildings=data.get("buildings",[]) if data.get("buildings",[]) is Array else []
	history=data.get("history",[]) if data.get("history",[]) is Array else []
	_rebuild()

func _calculate_water()->void:
	powered_pipes.clear();powered_pipes.resize(pipes.size());powered_pipes.fill(false)
	supplied.clear();supplied.resize(buildings.size());supplied.fill(false)
	water_capacity=0;water_used=0;watered=0;population=0
	var sources:Array[Vector2]=[]
	for b in buildings:
		if b.kind=="pump":
			sources.append(_point(b));water_capacity+=180
		else:
			population+=int(BUILD_TYPES[b.kind].population)
	var queue:Array[int]=[]
	for k in range(pipes.size()):
		for source in sources:
			if _dist(source,_vec(pipes[k].a),_vec(pipes[k].b))<=22:
				powered_pipes[k]=true;queue.append(k);break
	var head:=0
	while head<queue.size():
		var a:Dictionary=pipes[queue[head]];head+=1
		for k in range(pipes.size()):
			if powered_pipes[k]:continue
			var b:Dictionary=pipes[k]
			if _dist(_vec(a.a),_vec(b.a),_vec(b.b))<=12 or _dist(_vec(a.b),_vec(b.a),_vec(b.b))<=12 or _dist(_vec(b.a),_vec(a.a),_vec(a.b))<=12 or _dist(_vec(b.b),_vec(a.a),_vec(a.b))<=12:
				powered_pipes[k]=true;queue.append(k)
	for k in range(buildings.size()):
		var b:Dictionary=buildings[k]
		if b.kind=="pump":
			supplied[k]=true;continue
		var need:int=BUILD_TYPES[b.kind].demand
		if water_used+need>water_capacity:continue
		for j in range(pipes.size()):
			if powered_pipes[j] and _dist(_point(b),_vec(pipes[j].a),_vec(pipes[j].b))<float(b.radius)+42:
				supplied[k]=true;water_used+=need;watered+=1;break

func _mat(color:Color,unshaded:bool=false)->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=color
	m.roughness=0.86
	if unshaded:m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

func _box(parent:Node3D,center:Vector3,size:Vector3,color:Color)->MeshInstance3D:
	var m:=BoxMesh.new();m.size=size
	var node:=MeshInstance3D.new();node.mesh=m;node.position=center;node.material_override=_mat(color)
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node);return node

func _road_y(p:Vector2,bridge:bool)->float:
	var h:float=terrain.height_at(p.x,p.y)+0.65
	if bridge:
		var shore:float=absf(p.x-terrain.river_x(p.y))-terrain.river_width(p.y)
		var blend:=1.0-smoothstep(20.0,95.0,shore)
		h=lerpf(h,maxf(h,terrain.WATER_LEVEL+8.0),blend)
	return h

func _ribbon(parent:Node3D,a:Vector2,b:Vector2,width:float,color:Color,offset:float,elevation:float,bridge:bool,water:bool=false,dashes:bool=false)->void:
	var length:=a.distance_to(b)
	var steps:=maxi(1,ceili(length/(8.0 if not dashes else 6.0)))
	var direction:Vector2=(b-a).normalized()
	var right:=Vector2(-direction.y,direction.x)
	var verts:=PackedVector3Array();var ns:=PackedVector3Array();var idx:=PackedInt32Array()
	for j in range(steps):
		if dashes and j%2==1:continue
		var p:=a.lerp(b,float(j)/steps)+right*offset
		var q:=a.lerp(b,float(j+1)/steps)+right*offset
		var p_y:float=maxf(terrain.height_at(p.x,p.y),terrain.WATER_LEVEL)+elevation if water else _road_y(p,bridge)+elevation
		var q_y:float=maxf(terrain.height_at(q.x,q.y),terrain.WATER_LEVEL)+elevation if water else _road_y(q,bridge)+elevation
		var base:=verts.size()
		for side in [-1.0,1.0]:
			var pt:Vector2=p+right*width*float(side)/2
			verts.append(Vector3(pt.x,p_y,pt.y));ns.append(Vector3.UP)
		for side in [-1.0,1.0]:
			var pt:Vector2=q+right*width*float(side)/2
			verts.append(Vector3(pt.x,q_y,pt.y));ns.append(Vector3.UP)
		idx.append_array(PackedInt32Array([base,base+2,base+1,base+1,base+2,base+3]))
	var arr:=[];arr.resize(Mesh.ARRAY_MAX);arr[Mesh.ARRAY_VERTEX]=verts;arr[Mesh.ARRAY_NORMAL]=ns;arr[Mesh.ARRAY_INDEX]=idx
	if idx.is_empty():return
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	var node:=MeshInstance3D.new();node.mesh=mesh
	var mat:=_mat(color,water);mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	node.material_override=mat;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;parent.add_child(node)

func _road_draw(d:Dictionary)->void:
	var a:=_vec(d.a);var b:=_vec(d.b);var width:float=d.width;var bridge:bool=d.bridge
	_ribbon(visual,a,b,width,Color("#b7b4a8"),0,0,bridge)
	_ribbon(visual,a,b,width-2.6,Color("#50565b"),0,0.08,bridge)
	_ribbon(visual,a,b,0.22,Color("#e7ddac"),0,0.16,bridge,false,true)
	if width>17:
		for side in [-1.0,1.0]:
			_ribbon(visual,a,b,0.16,Color("#d6d9d5"),side*5.0,0.16,bridge,false,true)
	if bridge:
		var steps:=maxi(1,ceili(a.distance_to(b)/45))
		for j in range(steps+1):
			var p:=a.lerp(b,float(j)/steps)
			if terrain.height_at(p.x,p.y)<terrain.WATER_LEVEL:
				_box(visual,Vector3(p.x,terrain.WATER_LEVEL+2,p.y),Vector3(3,12,3),Color("#aaa99a"))

func _building_draw(d:Dictionary,index:int)->void:
	var p:=_point(d);var y:float=terrain.height_at(p.x,p.y);var kind:String=d.kind
	var base:=Vector3(p.x,y,p.y)
	match kind:
		"house":
			_box(visual,base+Vector3(0,0.5,0),Vector3(20,1,20),Color("#9baf77"))
			_box(visual,base+Vector3(0,4,0),Vector3(13,8,10),Color("#d7c6aa"))
			for side in [-1.0,1.0]:
				var roof:=_box(visual,base+Vector3(side*3.2,8.8,0),Vector3(8.2,0.65,12),Color("#8b5345"))
				roof.rotation.z=-side*0.33
			for x in [-4.0,0.0,4.0]:
				_box(visual,base+Vector3(x,4,5.02),Vector3(2.4,2.2,0.15),Color("#476675"))
		"shop":
			_box(visual,base+Vector3(0,0.6,0),Vector3(28,1.2,25),Color("#b0ada4"))
			_box(visual,base+Vector3(0,5.5,0),Vector3(22,11,18),Color("#b6c5c8"))
			_box(visual,base+Vector3(0,11.3,0),Vector3(23,0.7,19),Color("#686c6d"))
			for x in [-7.0,0.0,7.0]:
				_box(visual,base+Vector3(x,4.5,9.03),Vector3(5,5.5,0.2),Color("#365c68"))
		"factory":
			_box(visual,base+Vector3(0,0.7,0),Vector3(39,1.4,34),Color("#979a93"))
			_box(visual,base+Vector3(0,6,0),Vector3(28,12,24),Color("#ad9e84"))
			_box(visual,base+Vector3(0,12.5,0),Vector3(30,1,26),Color("#63737a"))
			_box(visual,base+Vector3(11,12,-8),Vector3(3.2,24,3.2),Color("#a26a50"))
			for x in [-8.0,0.0,8.0]:
				_box(visual,base+Vector3(x,6,12.05),Vector3(4,3.0,0.2),Color("#48606b"))
		"pump":
			_box(visual,base+Vector3(0,0.6,0),Vector3(25,1.2,25),Color("#a1a9a6"))
			_box(visual,base+Vector3(0,5,0),Vector3(17,10,15),Color("#b6d1d0"))
			_box(visual,base+Vector3(0,10.5,0),Vector3(18,1,16),Color("#497d88"))
			var shore:=Vector2(terrain.river_x(p.y)+signf(p.x-terrain.river_x(p.y))*terrain.river_width(p.y)*0.82,p.y)
			_ribbon(visual,p,shore,3.5,Color("#4c969e"),0,1.5,false,true)
	if kind!="pump":
		var marker_color:=Color("#47b98b") if supplied[index] else Color("#e6b15a")
		_box(info_visual,base+Vector3(0,18 if kind!="factory" else 28,0),Vector3(4,3,4),marker_color)

func _rebuild()->void:
	for parent in [visual,pipe_visual,info_visual]:
		for node in parent.get_children():
			parent.remove_child(node);node.queue_free()
	_calculate_water()
	for road in roads:_road_draw(road)
	for j in range(pipes.size()):
		var d:Dictionary=pipes[j]
		_ribbon(pipe_visual,_vec(d.a),_vec(d.b),4.2,Color("#4adac9") if powered_pipes[j] else Color("#8daab3"),0,1.9,false,true)
	for j in range(buildings.size()):_building_draw(buildings[j],j)
	pipe_visual.visible=show_water;info_visual.visible=show_water
	terrain.clear_construction(roads,buildings)
	changed.emit()
