extends Camera3D
signal map_tapped(position: Vector2)
signal road_pointer(phase:String,position:Vector2)
signal view_changed
var road_edit:=false
var placement_edit:=false
var zone_edit:=false
var navigation:=false
var browse_mode:=true
var single_dragging:=false
var last_touch:=Vector2.ZERO
var view_mode:="auto"
var multi_gesture:=false
var multi_mode:=""
var multi_start:={}
var multi_last_center:=Vector2.ZERO
var multi_last_vector:=Vector2.ZERO
var last_tap_ms:=-10000
var last_tap_position:=Vector2.ZERO
var touch_start := Vector2.ZERO
var tap_allowed := false
var mouse_start := Vector2.ZERO
var mouse_tap := false
var focus := Vector3(350.0,20.0,150.0)
var distance := 4700.0
var yaw := deg_to_rad(22.0)
var pitch := deg_to_rad(57.0)
var touches := {}
var drag_button: int = 0
var active: bool = true
var terrain_ref: Node3D

func _ready() -> void:
	fov = 48.0
	near = 0.65
	far = 18000.0
	update_pose()

func update_pose() -> void:
	focus.x = clampf(focus.x,-2900.0,2900.0)
	focus.z = clampf(focus.z,-2900.0,2900.0)
	if is_instance_valid(terrain_ref):
		focus.y = terrain_ref.surface_height_at(focus.x,focus.z) + 6.0
	distance = clampf(distance,10.0 if view_mode=="street" else 15.0,8500.0)
	if is_instance_valid(terrain_ref):
		terrain_ref.update_tree_lod(focus,distance)
	match view_mode:
		"auto":
			var angle:=lerpf(39.0,65.0,smoothstep(220.0,3200.0,distance))
			pitch=deg_to_rad(maxf(angle,69.0) if road_edit else angle)
		"plan":pitch=deg_to_rad(81.0)
		"street":pitch=deg_to_rad(19.0)
	pitch = clampf(pitch,deg_to_rad(8.0 if view_mode in ["street","manual"] else 30.0),deg_to_rad(83.0))
	position = focus + Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance
	look_at(focus,Vector3.UP)

func set_road_edit(enabled:bool)->void:
	if road_edit==enabled:return
	road_edit=enabled
	update_pose()

func cycle_view()->String:
	view_mode="plan" if view_mode in ["auto","manual"] else ("street" if view_mode=="plan" else "auto")
	update_pose()
	return view_mode

func reset_view()->void:
	view_mode="auto";yaw=deg_to_rad(22.0);update_pose();view_changed.emit()

func _map_tap(screen:Vector2)->void:
	# Double tap focuses/zooms only in browse mode, not when placing a building.
	var now:=Time.get_ticks_msec()
	if browse_mode and not road_edit and not zone_edit and not navigation and now-last_tap_ms<330 and last_tap_position.distance_to(screen)<38:
		var point=map_point(screen)
		if point is Vector2:
			focus.x=point.x;focus.z=point.y;distance=maxf(15.0,distance*0.62);update_pose()
		last_tap_ms=-10000
		return
	last_tap_ms=now;last_tap_position=screen
	map_tapped.emit(screen)

func _begin_multi()->void:
	multi_mode="";multi_start=touches.duplicate()
	var keys:=touches.keys()
	var a:Vector2=touches[keys[0]];var b:Vector2=touches[keys[1]]
	multi_last_center=(a+b)*0.5;multi_last_vector=b-a

func _move_multi()->void:
	var keys:=touches.keys()
	var a:Vector2=touches[keys[0]];var b:Vector2=touches[keys[1]]
	var center:Vector2=(a+b)*0.5;var vector:Vector2=b-a
	if multi_mode.is_empty():
		var d1:Vector2=a-multi_start[keys[0]];var d2:Vector2=b-multi_start[keys[1]]
		var parallel:Vector2=(d1+d2)*0.5
		if d1.length()>8 and d2.length()>8 and d1.normalized().dot(d2.normalized())>0.8 and absf(parallel.y)>absf(parallel.x)*1.6:
			multi_mode="tilt";view_mode="manual";view_changed.emit()
		elif (d1.length()>8 and d2.length()>8 and d1.normalized().dot(d2.normalized())<0.8 and (absf(vector.length()-multi_last_vector.length())>10.0 or absf(multi_last_vector.angle_to(vector))>0.08)) or absf(vector.length()-multi_last_vector.length())>45.0 or absf(multi_last_vector.angle_to(vector))>0.32:
			multi_mode="zoom"
		elif d1.length()>8 and d2.length()>8 and d1.normalized().dot(d2.normalized())>0.8:
			multi_mode="pan"
		else:return
	if multi_mode=="tilt":
		pitch+=deg_to_rad((center.y-multi_last_center.y)*0.22);update_pose()
	elif multi_mode=="pan":pan_between(multi_last_center,center)
	elif vector.length()>18 and multi_last_vector.length()>18:
		_zoom_rotate(multi_last_center,center,multi_last_vector.length()/vector.length(),multi_last_vector.angle_to(vector))
	multi_last_center=center;multi_last_vector=vector

func _plane(screen:Vector2,height:float):
	var origin:=project_ray_origin(screen)
	var ray:=project_ray_normal(screen)
	if ray.y>=-0.025:return null
	var t:=(height-origin.y)/ray.y
	if t<0:return null
	return origin+ray*t

func pan(delta:Vector2)->void:
	var center:=get_viewport().get_visible_rect().size*0.5
	pan_between(center,center+delta)

func pan_between(from:Vector2,to:Vector2)->void:
	var previous=_plane(from,focus.y)
	var next=_plane(to,focus.y)
	if previous is Vector3 and next is Vector3:
		var shift:Vector3=previous-next
		# At the horizon cap a single event to avoid teleporting across the map.
		var limit:=maxf(8.0,distance*0.38)
		if shift.length()>limit:shift=shift.normalized()*limit
		focus+=Vector3(shift.x,0,shift.z)
	else:
		var right:=Vector3(cos(yaw),0,-sin(yaw))
		var forward:=Vector3(sin(yaw),0,cos(yaw))
		var delta:=to-from
		focus+=(-right*delta.x-forward*delta.y)*distance*0.0014
	update_pose()

func _zoom_rotate(old_center:Vector2,new_center:Vector2,ratio:float,angle:float)->void:
	var height:=focus.y
	var anchor=_plane(old_center,height)
	distance=clampf(distance*clampf(ratio,0.65,1.55),10.0 if view_mode=="street" else 15.0,8500)
	yaw=wrapf(yaw-angle,-PI,PI)
	update_pose()
	var moved=_plane(new_center,height)
	if anchor is Vector3 and moved is Vector3:
		var shift:Vector3=anchor-moved
		focus+=Vector3(shift.x,0,shift.z)
		update_pose()

func set_navigation(enabled:bool)->void:
	if navigation==enabled:return
	cancel_gesture()
	navigation=enabled

func cancel_gesture()->void:
	if (road_edit or placement_edit) and (not touches.is_empty() or drag_button!=0):road_pointer.emit("abort",last_touch)
	touches.clear();drag_button=0;tap_allowed=false;multi_gesture=false;single_dragging=false;mouse_tap=false;multi_mode="";multi_start.clear();last_tap_ms=-10000

func _editing()->bool:
	return (road_edit or placement_edit) and not navigation

# Capture the entire gesture after a map touch, including a second finger
# over the HUD, drag across UI and releases outside the map.
func _input(event:InputEvent)->void:
	if not active:return
	var captured:=false
	if event is InputEventScreenTouch:
		captured=touches.has(event.index) or (event.pressed and not touches.is_empty())
	elif event is InputEventScreenDrag:
		captured=touches.has(event.index)
	elif not OS.has_feature("mobile") and drag_button!=0:
		captured=event is InputEventMouseMotion or (event is InputEventMouseButton and not event.pressed and event.button_index==drag_button)
	if captured:
		_unhandled_input(event)
		get_viewport().set_input_as_handled()

func _unhandled_input(event:InputEvent)->void:
	if not active:return
	if event is InputEventScreenTouch:
		last_touch=event.position
		if event.pressed:
			if touches.is_empty():
				touch_start=event.position;tap_allowed=true;multi_gesture=false;single_dragging=false
				if _editing():road_pointer.emit("down",event.position)
			else:
				tap_allowed=false;multi_gesture=true;single_dragging=true
				if _editing():road_pointer.emit("abort",event.position)
			touches[event.index]=event.position
			if touches.size()==2:_begin_multi()
			elif touches.size()==3:reset_view()
		elif touches.has(event.index):
			var tap:=tap_allowed and touches.size()==1 and touch_start.distance_to(event.position)<10.0
			var route_end:=_editing() and not multi_gesture and touches.size()==1
			touches.erase(event.index)
			if event.canceled:
				if _editing():road_pointer.emit("abort",event.position)
			elif route_end:road_pointer.emit("up",event.position)
			elif tap and not multi_gesture and (not road_edit or zone_edit):_map_tap(event.position)
			tap_allowed=false
			if touches.is_empty():multi_gesture=false;single_dragging=false;multi_mode="";multi_start.clear()
			elif touches.size()==2:_begin_multi()
		return
	if event is InputEventScreenDrag:
		if not touches.has(event.index):return
		last_touch=event.position
		var old:Vector2=touches[event.index]
		touches[event.index]=event.position
		if touch_start.distance_to(event.position)>10.0:tap_allowed=false
		if touches.size()==1:
			if _editing() and not multi_gesture:
				if old.distance_to(event.position)>=0.6:road_pointer.emit("move",event.position)
			else:
				if not single_dragging and touch_start.distance_to(event.position)>9.0:
					single_dragging=true
					pan_between(touch_start,event.position)
				elif single_dragging:pan_between(old,event.position)
		elif touches.size()==2:_move_multi()
		return
	if OS.has_feature("mobile"):return
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom_rotate(event.position,event.position,0.86,0)
		elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom_rotate(event.position,event.position,1.16,0)
		elif event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
			if event.button_index==MOUSE_BUTTON_LEFT:
				if event.pressed:
					mouse_start=event.position;mouse_tap=true
					if _editing():road_pointer.emit("down",event.position)
				elif _editing():road_pointer.emit("up",event.position)
				elif mouse_tap and mouse_start.distance_to(event.position)<8 and (not road_edit or zone_edit):map_tapped.emit(event.position)
			drag_button=event.button_index if event.pressed else 0
	elif event is InputEventMouseMotion:
		if drag_button==MOUSE_BUTTON_LEFT:
			if mouse_start.distance_to(event.position)>8:mouse_tap=false
			if _editing():road_pointer.emit("move",event.position)
			elif not mouse_tap:pan_between(event.position-event.relative,event.position)
		elif drag_button==MOUSE_BUTTON_RIGHT:
			yaw-=event.relative.x*0.006
			view_mode="manual";pitch+=event.relative.y*0.004
			update_pose()

func snapshot() -> Dictionary:
	return {"x":focus.x,"z":focus.z,"distance":distance,"yaw":yaw,"pitch":pitch,"view_mode":view_mode}

func restore(data: Dictionary) -> void:
	focus.x = float(data.get("x",350))
	focus.z = float(data.get("z",150))
	distance = float(data.get("distance",4700))
	yaw = float(data.get("yaw",deg_to_rad(22.0)))
	pitch = float(data.get("pitch",deg_to_rad(57.0)))
	view_mode=str(data.get("view_mode","auto"))
	update_pose()

func map_point(screen:Vector2):
	var origin:=project_ray_origin(screen)
	var ray:=project_ray_normal(screen)
	if ray.y>=-0.02 or not is_instance_valid(terrain_ref):
		return null
	var last:=0.0
	var t:=maxf(0,(origin.y-600.0)/-ray.y)
	for j in range(900):
		var p:=origin+ray*t
		if absf(p.x)<=3000.0 and absf(p.z)<=3000.0:
			var h:float=maxf(terrain_ref.surface_height_at(p.x,p.z),terrain_ref.WATER_LEVEL)
			if p.y<=h:
				var lo:=last
				var hi:=t
				for k in range(14):
					var mid:=(lo+hi)*0.5
					var q:=origin+ray*mid
					if q.y>maxf(terrain_ref.surface_height_at(q.x,q.z),terrain_ref.WATER_LEVEL):
						lo=mid
					else:
						hi=mid
				var hit:=origin+ray*hi
				if absf(hit.x)<=2985.0 and absf(hit.z)<=2985.0:
					return Vector2(hit.x,hit.z)
				return null
		if p.y<-20:
			return null
		last=t
		t+=maxf(2.5,distance/500.0)
	return null
