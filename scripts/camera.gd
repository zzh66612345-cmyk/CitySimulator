extends Camera3D
signal map_tapped(position: Vector2)
signal road_pointer(phase:String,position:Vector2)
var road_edit:=false
var view_mode:="auto"
var multi_gesture:=false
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
	near = 3.0
	far = 18000.0
	update_pose()

func update_pose() -> void:
	focus.x = clampf(focus.x,-2900.0,2900.0)
	focus.z = clampf(focus.z,-2900.0,2900.0)
	if is_instance_valid(terrain_ref):
		focus.y = terrain_ref.surface_height_at(focus.x,focus.z) + 6.0
	distance = clampf(distance,55.0,8500.0)
	if is_instance_valid(terrain_ref):
		terrain_ref.update_tree_lod(focus,distance)
	match view_mode:
		"auto":
			var angle:=lerpf(39.0,65.0,smoothstep(220.0,3200.0,distance))
			pitch=deg_to_rad(maxf(angle,69.0) if road_edit else angle)
		"plan":pitch=deg_to_rad(81.0)
		"street":pitch=deg_to_rad(35.0)
	pitch = clampf(pitch,deg_to_rad(30.0),deg_to_rad(83.0))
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

func pan(delta: Vector2) -> void:
	var scale := distance * 0.00165 * 720.0 / maxf(get_viewport().get_visible_rect().size.y,1.0)
	var right := Vector3(cos(yaw),0,-sin(yaw))
	var forward := Vector3(sin(yaw),0,cos(yaw))
	focus += (-right*delta.x-forward*delta.y)*scale
	update_pose()

# Continue captured drags/releases even when the finger crosses the toolbar.
func _input(event:InputEvent)->void:
	if not active:return
	var captured:=false
	if event is InputEventScreenDrag or (event is InputEventScreenTouch and not event.pressed):
		captured=touches.has(event.index)
	elif not OS.has_feature("mobile") and drag_button!=0:
		captured=event is InputEventMouseMotion or (event is InputEventMouseButton and not event.pressed and event.button_index==drag_button)
	if captured:
		_unhandled_input(event)
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if touches.is_empty():
				touch_start=event.position
				tap_allowed=true
				multi_gesture=false
				if road_edit:road_pointer.emit("down",event.position)
			else:
				tap_allowed=false
				multi_gesture=true
				if road_edit:road_pointer.emit("abort",event.position)
			touches[event.index] = event.position
		else:
			var tap:=tap_allowed and touches.size()==1 and touches.has(event.index) and touch_start.distance_to(event.position)<12
			var route_end:=road_edit and not multi_gesture and touches.has(event.index) and touches.size()==1
			touches.erase(event.index)
			if route_end:
				road_pointer.emit("up",event.position)
			elif tap and not multi_gesture and not road_edit:
				map_tapped.emit(event.position)
			tap_allowed=false
		return
	if event is InputEventScreenDrag:
		if not touches.has(event.index):
			return
		if touch_start.distance_to(event.position)>12.0:
			tap_allowed=false
		var old: Vector2 = touches[event.index]
		touches[event.index] = event.position
		if touches.size()==1:
			if road_edit and not multi_gesture:
				road_pointer.emit("move",event.position)
			else:
				pan(event.position-old)
		elif touches.size()==2:
			var keys := touches.keys()
			var other: Vector2 = touches[keys[1] if keys[0]==event.index else keys[0]]
			var old_vector: Vector2 = old-other
			var new_vector: Vector2 = event.position-other
			var old_length := old_vector.length()
			var new_length := new_vector.length()
			if old_length>10.0 and new_length>10.0:
				distance *= old_length/new_length
				yaw -= old_vector.angle_to(new_vector)
				pan((event.position-old)*0.5)
				update_pose()
		return
	if OS.has_feature("mobile"):
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			distance *= 0.86
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			distance *= 1.16
		elif event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
			if event.button_index==MOUSE_BUTTON_LEFT:
				if event.pressed:
					mouse_start=event.position
					mouse_tap=true
					if road_edit:road_pointer.emit("down",event.position)
				elif road_edit:
					road_pointer.emit("up",event.position)
				elif mouse_tap and mouse_start.distance_to(event.position)<8:
					map_tapped.emit(event.position)
			drag_button = event.button_index if event.pressed else 0
		update_pose()
	elif event is InputEventMouseMotion:
		if drag_button == MOUSE_BUTTON_LEFT:
			if mouse_start.distance_to(event.position)>8:
				mouse_tap=false
			if road_edit:road_pointer.emit("move",event.position)
			else:pan(event.relative)
		elif drag_button == MOUSE_BUTTON_RIGHT:
			yaw -= event.relative.x*0.006
			view_mode="manual"
			pitch += event.relative.y*0.004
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
