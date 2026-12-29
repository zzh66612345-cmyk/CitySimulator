extends Control
## Screen-space warning markers are driven by the solved network, never by the camera.
## Close zoom marks each building; district zoom groups the same records by world cells.
const COLORS:=[Color("#49b7ee"),Color("#d1a0ee"),Color("#ffcd5c")]
const CLOSE_DISTANCE:=440.0
var city
var camera:Camera3D
var face:Font
var enabled:=true
var clock:=0.0
var last_signature:=-1
var records:Array=[]
var display_count:=0
var clustered:=false
var panel:=StyleBoxFlat.new()

func _ready()->void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.bg_color=Color(0.035,0.07,0.10,0.93);panel.set_corner_radius_all(7)
	panel.set_border_width_all(1);panel.border_color=Color("#81949b")

func _process(delta:float)->void:
	if not is_instance_valid(city) or not is_instance_valid(camera):return
	clock+=delta
	if clock<0.08:return
	clock=0.0
	var signature:=hash([city.alert_revision,city.city_alert_revision,camera.transform,camera.distance,size,enabled,city.is_zone_tool()])
	if signature==last_signature:return
	last_signature=signature
	clustered=float(camera.distance)>CLOSE_DISTANCE
	records=clusters(city.utility_alert_records,float(camera.distance))
	queue_redraw()

static func clusters(source:Array,distance:float)->Array:
	if distance<=CLOSE_DISTANCE:return source
	var span:=120.0 if distance<1000 else (300.0 if distance<2400 else (600.0 if distance<4700 else 1000.0))
	var groups:Dictionary={}
	for r in source:
		var point:Vector3=r.point
		var cell:=Vector2i(floori(point.x/span),floori(point.z/span))
		if not groups.has(cell):groups[cell]={"point":Vector3.ZERO,"count":0,"mask":0,"counts":Vector3i.ZERO,"min":Vector2.INF,"max":-Vector2.INF}
		var g:Dictionary=groups[cell]
		g.point+=point;g.count+=1;g.mask=int(g.mask)|int(r.mask)
		for k in range(3):
			if int(r.mask)&(1<<k):g.counts[k]+=1
		var p:=Vector2(point.x,point.z);g.min=Vector2(g.min).min(p);g.max=Vector2(g.max).max(p)
	for g in groups.values():g.point/=float(g.count)
	return groups.values()

func _glyph(k:int,p:Vector2)->void:
	var col:Color=COLORS[k]
	if k==0:
		draw_colored_polygon(PackedVector2Array([p+Vector2(0,-7),p+Vector2(-5,1),p+Vector2(-4,5),p+Vector2(0,7),p+Vector2(4,5),p+Vector2(5,1)]),col)
	elif k==1:
		draw_line(p+Vector2(-6,-5),p+Vector2(5,-5),col,3,true)
		draw_line(p+Vector2(5,-5),p+Vector2(5,0),col,3,true)
		draw_line(p+Vector2(5,0),p+Vector2(-2,0),col,3,true)
		draw_line(p+Vector2(-2,0),p+Vector2(-2,7),col,3,true)
	else:
		draw_colored_polygon(PackedVector2Array([p+Vector2(2,-8),p+Vector2(-6,1),p+Vector2(-1,1),p+Vector2(-3,8),p+Vector2(6,-2),p+Vector2(1,-2)]),col)

func _district_outline(r:Dictionary)->void:
	var lo:Vector2=Vector2(r.min)-Vector2(17,17);var hi:Vector2=Vector2(r.max)+Vector2(17,17)
	var points:=PackedVector2Array()
	for q in [lo,Vector2(hi.x,lo.y),hi,Vector2(lo.x,hi.y)]:
		var at:=Vector3(q.x,city.terrain.surface_height_at(q.x,q.y)+0.4,q.y)
		if camera.is_position_behind(at):return
		points.append(camera.unproject_position(at))
	draw_colored_polygon(points,Color(0.89,0.43,0.28,0.22))
	points.append(points[0]);draw_polyline(points,Color(1.0,0.65,0.42,0.65),1.3,true)

func _draw()->void:
	display_count=0
	if not enabled or not is_instance_valid(city) or not is_instance_valid(camera) or face==null:return
	var seen:Array[Rect2]=[]

	# Service icons are placed first so a utility badge cannot hide an active incident.
	var groups:Dictionary={}
	for r in city.city_alerts:
		var point:Vector3=r.point
		var cell:=Vector2i(floori(point.x/200.0),floori(point.z/200.0))
		var key:String=str(r.kind)+":"+str(cell) if clustered else str(r.kind)+":"+str(r.id)
		if not groups.has(key):groups[key]={"point":point,"kind":r.kind,"count":0}
		groups[key].count+=1
	var civic_visible:Array=[]
	for r in groups.values():
		var point:Vector3=r.point
		if not camera.is_position_behind(point):civic_visible.append({"r":r,"distance":camera.global_position.distance_squared_to(point)})
	civic_visible.sort_custom(func(a,b):return float(a.distance)<float(b.distance))
	for v in civic_visible:
		var r:Dictionary=v.r
		if display_count>=96:break
		var point:Vector3=r.point
		if camera.is_position_behind(point):continue
		var p:=camera.unproject_position(point)
		if not Rect2(Vector2(4,76),size-Vector2(8,180)).has_point(p):continue
		var width:=54.0 if clustered else 28.0
		var badge:=Rect2(p+Vector2(-width/2,-58),Vector2(width,27))
		var ok:=false
		for offset in [Vector2.ZERO,Vector2(0,-30),Vector2(32,0),Vector2(-32,0),Vector2(0,30),Vector2(32,-30),Vector2(-32,-30),Vector2(0,-60),Vector2(64,0),Vector2(-64,0)]:
			var candidate:=Rect2(badge.position+offset,badge.size);var overlap:=false
			if not Rect2(Vector2(4,70),size-Vector2(8,140)).encloses(candidate):continue
			for other in seen:
				if other.grow(2).intersects(candidate):overlap=true;break
			if not overlap:badge=candidate;ok=true;break
		if not ok:continue
		seen.append(badge);display_count+=1
		var col:Color={"garbage":Color("#e6bd69"),"death":Color("#c6b6e2"),"fire":Color("#ff7958"),"health":Color("#80d3e0"),"security":Color("#8db0f0"),"abandoned":Color("#e1a076")}.get(r.kind,Color.WHITE)
		draw_line(p,Vector2(badge.get_center().x,badge.end.y),col,1.2,true);draw_style_box(panel,badge)
		var center:=badge.position+Vector2(14,13)
		if r.kind=="garbage":
			draw_rect(Rect2(center+Vector2(-5,-3),Vector2(10,10)),col)
			draw_line(center+Vector2(-7,-5),center+Vector2(7,-5),col,2,true)
			draw_line(center+Vector2(-2,-7),center+Vector2(2,-7),col,2,true)
		elif r.kind=="fire":
			# Original pictogram: outer flame with a warm inner flame.
			draw_colored_polygon(PackedVector2Array([center+Vector2(0,-10),center+Vector2(2,-3),center+Vector2(6,-6),center+Vector2(9,2),center+Vector2(6,8),center+Vector2(0,10),center+Vector2(-7,7),center+Vector2(-9,1),center+Vector2(-4,-7),center+Vector2(-3,-1)]),col)
			draw_colored_polygon(PackedVector2Array([center+Vector2(0,-2),center+Vector2(4,4),center+Vector2(3,8),center+Vector2(-3,8),center+Vector2(-4,4)]),Color("#ffd36d"))
		elif r.kind=="security":
			draw_circle(center+Vector2(0,-1),9,col)
			draw_circle(center+Vector2(0,0),6,Color("#d3dbe0"))
			draw_rect(Rect2(center+Vector2(-8,-4),Vector2(16,7)),Color("#263543"))
			for x in [-3.5,3.5]:draw_circle(center+Vector2(x,-0.7),1.8,Color("#eaf0ed"))
			draw_line(center+Vector2(-3,5),center+Vector2(3,5),Color("#263543"),1.5)
		elif r.kind=="health":
			draw_rect(Rect2(center+Vector2(-2.5,-9),Vector2(5,18)),col)
			draw_rect(Rect2(center+Vector2(-9,-2.5),Vector2(18,5)),col)
		else:
			draw_string(face,center+Vector2(-8,5),{"death":"殡","abandoned":"弃"}.get(r.kind,"!"),HORIZONTAL_ALIGNMENT_LEFT,-1,15,col)
		if clustered:draw_string(face,center+Vector2(10,5),str(r.count),HORIZONTAL_ALIGNMENT_LEFT,-1,14,col)

	# Screen-space culling and overlap avoidance bound work and prevent stacks of
	# unreadable labels on mobile. Closest camera-visible buildings win.
	var visible_records:Array=[]
	for r in records:
		var point:Vector3=r.point
		if clustered:point.y=city.terrain.surface_height_at(point.x,point.z)+5
		if camera.is_position_behind(point):continue
		var p:=camera.unproject_position(point)
		if not Rect2(Vector2(4,76),size-Vector2(8,146)).has_point(p):continue
		visible_records.append({"r":r,"p":p,"d":camera.global_position.distance_squared_to(point)})
	visible_records.sort_custom(func(a,b):return float(a.d)<float(b.d))
	for v in visible_records:
		if display_count>=96:break
		var r:Dictionary=v.r;var p:Vector2=v.p
		var bits:=0
		for k in range(3):
			if int(r.mask)&(1<<k):bits+=1
		var width:float=12.0+bits*(53.0 if clustered else 20.0)
		var badge:=Rect2(p+Vector2(-width*0.5,-28),Vector2(width,26))
		if clustered:_district_outline(r)
		var found:=false
		for offset in [Vector2.ZERO,Vector2(0,-30),Vector2(-width-5,0),Vector2(width+5,0),Vector2(0,-60),Vector2(0,30)]:
			var candidate:=Rect2(badge.position+Vector2(offset),badge.size)
			if not Rect2(Vector2(0,70),size-Vector2(0,140)).encloses(candidate):continue
			var overlap:=false
			for old in seen:
				if old.grow(3).intersects(candidate):overlap=true;break
			if not overlap:badge=candidate;found=true;break
		if not found:continue
		seen.append(badge);display_count+=1
		draw_line(p,Vector2(badge.get_center().x,badge.end.y),Color("#d7e1e4"),1.3,true)
		draw_style_box(panel,badge)
		var x:=badge.position.x+15.0
		for k in range(3):
			if not (int(r.mask)&(1<<k)):continue
			_glyph(k,Vector2(x,badge.position.y+13))
			if clustered:
				draw_string(face,Vector2(x+9,badge.position.y+18),str(int(r.counts[k])),HORIZONTAL_ALIGNMENT_LEFT,-1,14,COLORS[k])
				x+=53
			else:x+=20
