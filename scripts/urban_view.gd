extends Node3D
## Original transit geometry, district and information overlays. Drawing is independent
## of simulation state. Each rail vehicle follows a continuous bidirectional track.
var city
var stops_node:Node3D
var layer_node:Node3D
var trains:Dictionary={}
var line_signature:=-1
var layer_signature:=-1
var layer_clock:=0.0
const COLORS:=[Color("#4bb9da"),Color("#ac8bdc"),Color("#ecae60"),Color("#65ba8c"),Color("#da8791")]
func _ready()->void:
	stops_node=Node3D.new();add_child(stops_node)
	layer_node=Node3D.new();add_child(layer_node)
func _clear(n:Node3D)->void:
	for child in n.get_children():n.remove_child(child);child.queue_free()
func _box(parent:Node3D,p:Vector3,size:Vector3,c:Color)->MeshInstance3D:
	var n:=MeshInstance3D.new();var mesh:=BoxMesh.new();mesh.size=size;n.mesh=mesh
	var mat:=StandardMaterial3D.new();mat.albedo_color=c;mat.roughness=0.82;n.material_override=mat
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;parent.add_child(n);n.position=p;return n
func _segment(parent:Node3D,a:Vector3,b:Vector3,width:float,depth:float,c:Color)->void:
	var d:=b-a
	if d.length()<0.01:return
	var n:=_box(parent,(a+b)*0.5,Vector3(width,depth,d.length()+0.15),c)
	n.look_at(n.position+d,Vector3.UP)
func _point(s:Dictionary)->Vector2:return Vector2(float(s.point[0]),float(s.point[1]))
func _ground(p:Vector2)->float:return city.terrain.surface_height_at(p.x,p.y)
func _train(parent:Node3D,color:Color)->Node3D:
	var root:=Node3D.new();parent.add_child(root)
	for offset in [-11.0,0.0,11.0]:
		var car:=Node3D.new();root.add_child(car);car.position.z=offset
		_box(car,Vector3(0,1.65,0),Vector3(2.75,3.0,10.2),color)
		_box(car,Vector3(0,3.16,0),Vector3(2.45,0.22,9.7),Color("#d1dbdc"))
		for side in [-1.0,1.0]:
			for k in range(4):_box(car,Vector3(side*1.38,2.23,-3.5+k*2.30),Vector3(0.08,0.93,1.58),Color("#314e5e"))
			_box(car,Vector3(side*1.40,0.75,0),Vector3(0.10,0.25,9.6),Color("#e9e5d6"))
		for end in [-1.0,1.0]:_box(car,Vector3(0,2.3,end*5.13),Vector3(2.05,1.08,0.12),Color("#36535d"))
	return root
func rebuild()->void:
	if not is_instance_valid(city):return
	_clear(stops_node);trains.clear()
	var index:=0
	for id in city.urban.lines:
		var line:Dictionary=city.urban.lines[id]
		var color:Color=COLORS[index%COLORS.size()];index+=1
		var p3:Array[Vector3]=[]
		for s in line.stops:
			var p:=_point(s);var y:=_ground(p)
			var station:=Node3D.new();stops_node.add_child(station);station.position=Vector3(p.x,y+0.05,p.y)
			if line.kind=="bus":
				_box(station,Vector3(0,0.10,0),Vector3(5.4,0.20,2.7),Color("#bdbeb1"))
				_box(station,Vector3(0,2.7,0),Vector3(5.1,0.24,2.6),color)
				for side in [-1.0,1.0]:_box(station,Vector3(side*2.25,1.4,-0.95),Vector3(0.14,2.7,0.14),Color("#65767b"))
				_box(station,Vector3(0,1.45,-1.0),Vector3(4.2,1.85,0.11),Color("#7c959e"))
				_box(station,Vector3(0,0.55,-0.55),Vector3(3.7,0.18,0.5),Color("#5c6467"))
			else:
				_box(station,Vector3(0,0.15,0),Vector3(17,0.3,12),Color("#a6aeaa"))
				_box(station,Vector3(0,1.7,0),Vector3(14,3.3,8),Color("#d0d6d1"))
				_box(station,Vector3(0,3.55,0),Vector3(15,0.45,9),color)
				_box(station,Vector3(0,1.3,4.12),Vector3(8,2.5,0.16),Color("#42606c"))
				for side in [-1.0,1.0]:_box(station,Vector3(side*5.5,1.7,-4.1),Vector3(2.1,1.5,0.15),Color("#4f7382"))
			if line.kind=="bus":p3.append(Vector3(p.x,y+1,p.y))
			elif line.kind=="metro":p3.append(Vector3(p.x,y-8.0,p.y))
			else:p3.append(Vector3(p.x,y+12.5,p.y))
		if not line.active or line.kind=="bus":continue
		if line.kind=="rail":
			for i in range(p3.size()-1):
				var a:Vector3=p3[i];var b:Vector3=p3[i+1]
				# Elevated railway accommodates slopes, waterways and roads without
				# crossing at grade; subdivide to follow high terrain.
				var segment_count:=maxi(1,ceili(a.distance_to(b)/60.0))
				var previous:=a
				for j in range(1,segment_count+1):
					var q:=a.lerp(b,float(j)/segment_count)
					q.y=maxf(q.y,_ground(Vector2(q.x,q.z))+12.5)
					var h:=q.y-_ground(Vector2(q.x,q.z))
					_segment(stops_node,previous,q,6.7,0.85,Color("#8b9290"))
					var normal:=Vector3(-(q-previous).z,0,(q-previous).x).normalized()
					for offset in [-1.1,1.1]:_segment(stops_node,previous+normal*offset+Vector3.UP*0.5,q+normal*offset+Vector3.UP*0.5,0.12,0.13,Color("#535b61"))
					_box(stops_node,Vector3(q.x,q.y-h*0.5,q.z),Vector3(1.6,h,1.6),Color("#a1a6a5"))
					previous=q
			var route:Array[Vector3]=[]
			for i in range(p3.size()-1):
				var a:Vector3=p3[i];var b:Vector3=p3[i+1];var n:=maxi(1,ceili(a.distance_to(b)/60.0))
				if i==0:route.append(a)
				for j in range(1,n+1):
					var q:=a.lerp(b,float(j)/n);q.y=maxf(q.y,_ground(Vector2(q.x,q.z))+12.5);route.append(q)
			p3=route
			var body:=_train(stops_node,color);body.position=p3[0]+Vector3.UP*0.55;trains[id]={"body":body,"points":p3,"segment":0,"distance":0.0,"dir":1,"dwell":2.0}
		else:
			var body:=_train(stops_node,color);body.position=p3[0]+Vector3.UP*0.55;body.visible=false
			trains[id]={"body":body,"points":p3,"segment":0,"distance":0.0,"dir":1,"dwell":2.0}
	line_signature=city.urban.line_revision
	layer_signature=-1

func _quad(st:SurfaceTool,p:Vector2,r:float,color:Color)->void:
	for q in [Vector2(-r,-r),Vector2(r,-r),Vector2(-r,r),Vector2(r,-r),Vector2(r,r),Vector2(-r,r)]:
		var v:Vector2=p+q
		st.set_color(color);st.set_normal(Vector3.UP);st.add_vertex(Vector3(v.x,_ground(v)+1.3,v.y))
func _draw_info()->void:
	_clear(layer_node)
	var layer:String=city.urban.selected_layer
	if layer=="none":return
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count:=0
	if layer=="district":
		for k in city.urban.district_cells:
			var id:String=city.urban.district_cells[k];var col:Color=COLORS[posmod(int(id)-1,COLORS.size())];col.a=0.26
			_quad(st,city.urban.center(k),city.urban.CELL*0.5-2.0,col);count+=1
	elif layer in ["power","water","sewage"]:
		var k:int=["water","sewage","power"].find(layer)
		for i in range(city.roads.size()):
			var path:Array=city.network.road_paths[i]
			var pressure:Array=city.utilities.road_pressure[i] if i<city.utilities.road_pressure.size() else [0,0,0]
			var f:=clampf(float(pressure[k])/2.0,0,1)
			var c:=Color("#ed735b").lerp(Color("#56cce1") if k==0 else Color("#bc9ee7") if k==1 else Color("#f1d568"),f)
			c.a=0.82
			for j in range(path.size()-1):
				var a:Vector2=path[j];var b:Vector2=path[j+1]
				_segment(layer_node,Vector3(a.x,_ground(a)+1.8,a.y),Vector3(b.x,_ground(b)+1.8,b.y),float(city.roads[i].width)*0.7,0.12,c)
		for id in city.development.completed_plots():
			var z:Dictionary=city.development.plots[id]
			var serviced:bool=city.utilities.zone_service.get(id,[false,false,false])[k]
			var c:=Color("#5bd0a5") if serviced else Color("#f27361");c.a=0.45
			_quad(st,Vector2(z.x,z.z),maxf(7,float(z.width)*0.64),c);count+=1
	elif layer=="wind":
		var center:=Vector2(city.city_camera.focus.x,city.city_camera.focus.z)
		var cell:Vector2=city.urban.center(city.urban.key(center))
		var direction:Vector2=city.utilities.wind_direction
		for i in range(-4,5):
			for j in range(-4,5):
				var p:Vector2=cell+Vector2(i,j)*float(city.urban.CELL)
				var b:Vector2=p+direction*45.0*float(city.utilities.wind_factor)
				_segment(layer_node,Vector3(p.x,_ground(p)+3.0,p.y),Vector3(b.x,_ground(b)+3.0,b.y),2.5,0.3,Color("#97edee"))
				for side in [-1.0,1.0]:
					var a:Vector2=b-direction*12+Vector2(-direction.y,direction.x)*side*7
					_segment(layer_node,Vector3(a.x,_ground(a)+3.0,a.y),Vector3(b.x,_ground(b)+3.0,b.y),2.5,0.3,Color("#97edee"))
	elif layer in ["land","pollution","services","education","garbage","happiness"]:
		for id in city.development.completed_plots():
			var z:Dictionary=city.development.plots[id];var p:=Vector2(z.x,z.z)
			var f:float=float(city.urban.property.get(id,{}).get("value",40))/100.0 if layer=="land" else city.utilities.air_pollution_at(p)
			if layer in ["services","education"]:
				var cover:Dictionary=city.civic.home_service.get(id,{})
				f=(float(cover.get("primary",0))+float(cover.get("secondary",0))+float(cover.get("higher",0)))/3.0 if layer=="education" else (float(cover.get("health",0))+float(cover.get("security",0)))*0.5
			if layer=="garbage":f=1.0-clampf(float(city.civic.waiting_at(str(id),"garbage"))/maxf(1.0,float(city.demography.resident_count.get(id,0))*2.0),0,1)
			elif layer=="happiness":f=float(city.demography.home_happiness.get(id,city.demography.satisfaction))/100.0
			var col:=Color("#63bd90").lerp(Color("#cc7054"),f) if layer=="pollution" else Color("#d47763").lerp(Color("#52cf8c"),f);col.a=0.43
			_quad(st,p,maxf(5.0,minf(float(z.width),float(z.depth))*0.5),col);count+=1
	elif layer in ["ore","fertile","forest"]:
		var center:=Vector2(city.city_camera.focus.x,city.city_camera.focus.z)
		var cell:Vector2=city.urban.center(city.urban.key(center))
		for i in range(-5,6):
			for j in range(-5,6):
				var p:Vector2=cell+Vector2(i,j)*city.urban.CELL
				if absf(p.x)>3000 or absf(p.y)>3000:continue
				var r:Vector3i=city.urban.resource_at(p)
				var f:float=float(city.urban.resource_remaining(p))/8000.0 if layer=="ore" else float(r.x if layer=="fertile" else r.z)/100.0
				var c:=Color("#455a71").lerp(Color("#e1ae55") if layer=="ore" else Color("#78d66f"),clampf(f,0,1));c.a=0.41
				_quad(st,p,city.urban.CELL*0.5-2,c);count+=1
	elif layer=="traffic":
		for i in range(city.roads.size()):
			var path:Array=city.network.road_paths[i]
			var ratio:float=float(city.urban.traffic.get(i,{}).get("ratio",0.0))
			var c:=Color("#61d28a").lerp(Color("#f05c4e"),ratio);c.a=0.85
			for j in range(path.size()-1):
				var a:Vector2=path[j];var b:Vector2=path[j+1]
				_segment(layer_node,Vector3(a.x,_ground(a)+1.5,a.y),Vector3(b.x,_ground(b)+1.5,b.y),float(city.roads[i].width)*0.65,0.13,c)
	elif layer=="transit":
		for line in city.urban.lines.values():
			var c:=Color("#61cce0") if line.kind=="bus" else Color("#c297ea") if line.kind=="metro" else Color("#edb96a")
			# Bus uses its actual directed roads. The other modes have independent tracks.
			if line.kind=="bus":
				for leg in line.legs:
					for edge in leg.route:
						var e:Dictionary=city.network.edges[edge];var a:Vector2=city.network.nodes[e.a];var b:Vector2=city.network.nodes[e.b]
						_segment(layer_node,Vector3(a.x,_ground(a)+1.8,a.y),Vector3(b.x,_ground(b)+1.8,b.y),2.0,0.1,c)
			else:
				for i in range(line.stops.size()-1):
					var a:Vector2=_point(line.stops[i]);var b:Vector2=_point(line.stops[i+1])
					_segment(layer_node,Vector3(a.x,_ground(a)+2.0,a.y),Vector3(b.x,_ground(b)+2.0,b.y),3.2,0.16,c)
		for stop in city.urban.line_draft:
			var p:=_point(stop);_box(layer_node,Vector3(p.x,_ground(p)+2,p.y),Vector3(4,4,4),Color("#b9efea"))
	if count>0:
		var n:=MeshInstance3D.new();n.mesh=st.commit()
		var mat:=StandardMaterial3D.new();mat.vertex_color_use_as_albedo=true;mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		n.material_override=mat;n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;layer_node.add_child(n)
func frame(delta:float,sim_delta:float)->void:
	if not is_instance_valid(city):return
	if line_signature!=city.urban.line_revision:rebuild()
	layer_clock+=delta
	if layer_clock>=0.65:
		layer_clock=0
		var sig:=hash([city.urban.selected_layer,city.urban.line_revision,city.urban.line_draft,city.urban.district_cells,city.urban.property,city.urban.traffic,city.civic.home_service,city.city_alert_revision,city.utilities.road_pressure,city.utilities.wind_direction,city.demography.home_happiness,city.urban.key(Vector2(city.city_camera.focus.x,city.city_camera.focus.z))])
		if layer_signature!=sig:layer_signature=sig;_draw_info()
	for id in trains:
		var t:Dictionary=trains[id];var l:Dictionary=city.urban.lines.get(id,{})
		if l.is_empty() or not l.active:continue
		var subway:bool=l.kind=="metro"
		t.body.visible=not subway or city.urban.selected_layer=="transit"
		if t.dwell>0:t.dwell=maxf(0.0,float(t.dwell)-sim_delta);continue
		var points:Array=t.points;var seg:=int(t.segment);var direction:=int(t.dir)
		var next:=seg+direction
		if next<0 or next>=points.size():t.dir=-direction;t.dwell=2.5;continue
		var a:Vector3=points[seg];var b:Vector3=points[next];var length:=a.distance_to(b)
		t.distance=minf(length,float(t.distance)+sim_delta*float(city.urban.TRANSIT[l.kind].speed))
		var p:=a.lerp(b,float(t.distance)/maxf(length,0.001))
		if subway:p.y=_ground(Vector2(p.x,p.z))+2.6
		t.body.position=p+Vector3.UP*0.55;t.body.rotation.y=atan2(b.x-a.x,b.z-a.z)
		if float(t.distance)>=length-0.01:
			t.segment=next;t.distance=0.0
			if next==0 or next==points.size()-1:t.dwell=2.5;t.dir=-direction
