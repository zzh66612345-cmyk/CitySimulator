extends Camera3D
var focus := Vector3(350.0,20.0,150.0)
var distance := 5800.0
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
		focus.y = terrain_ref.height_at(focus.x,focus.z) + 8.0
	distance = clampf(distance,180.0,8500.0)
	pitch = clampf(pitch,deg_to_rad(30.0),deg_to_rad(82.0))
	position = focus + Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance
	look_at(focus,Vector3.UP)

func pan(delta: Vector2) -> void:
	var scale := distance * 0.00165 * 720.0 / maxf(get_viewport().get_visible_rect().size.y,1.0)
	var right := Vector3(cos(yaw),0,-sin(yaw))
	var forward := Vector3(sin(yaw),0,cos(yaw))
	focus += (-right*delta.x-forward*delta.y)*scale
	update_pose()

func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			touches[event.index] = event.position
		else:
			touches.erase(event.index)
		return
	if event is InputEventScreenDrag:
		if not touches.has(event.index):
			return
		var old: Vector2 = touches[event.index]
		touches[event.index] = event.position
		if touches.size()==1:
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
			drag_button = event.button_index if event.pressed else 0
		update_pose()
	elif event is InputEventMouseMotion:
		if drag_button == MOUSE_BUTTON_LEFT:
			pan(event.relative)
		elif drag_button == MOUSE_BUTTON_RIGHT:
			yaw -= event.relative.x*0.006
			pitch += event.relative.y*0.004
			update_pose()

func snapshot() -> Dictionary:
	return {"x":focus.x,"z":focus.z,"distance":distance,"yaw":yaw,"pitch":pitch}

func restore(data: Dictionary) -> void:
	focus.x = float(data.get("x",350))
	focus.z = float(data.get("z",150))
	distance = float(data.get("distance",5800))
	yaw = float(data.get("yaw",deg_to_rad(22.0)))
	pitch = float(data.get("pitch",deg_to_rad(57.0)))
	update_pose()
