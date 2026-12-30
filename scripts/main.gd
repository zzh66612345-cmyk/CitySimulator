extends Node

const TERRAIN = preload("res://scripts/terrain.gd")
const CITY = preload("res://scripts/city.gd")
const CAMERA = preload("res://scripts/camera.gd")
const CONSTRUCTION = preload("res://scripts/construction.gd")
const FONT = preload("res://assets/ui-font.otf")
const SAVE_PATH := "user://city-save.json"
const SETTINGS_PATH := "user://settings.json"
const LOG_PATH := "user://city.log"
const VERSION := "0.21"
const CIVIC_DATA=preload("res://scripts/civic_catalog.gd")
const CIVIC_MODELS=preload("res://scripts/civic_models.gd")
const PREVIEWS=preload("res://scripts/tool_previews.gd")
const ICONS=preload("res://scripts/toolbar_icons.gd")

var world: Node3D
var interface: CanvasLayer
var root: Control
var camera: Camera3D
var terrain: Node3D
var construction: Node3D
var tool_row: HBoxContainer
var tool_scroll:ScrollContainer
var action_scroll:ScrollContainer
var action_row: HBoxContainer
var action_buttons: Dictionary={}
var tool_status: Label
var confirm_road:Button
var cancel_road:Button
var toolbar_panel:VBoxContainer
var brush_button:Button
var fill_button:Button
var city_hud:PanelContainer
var status_pill:PanelContainer
var road_measure:PanelContainer
var measure_label:Label
var view_button:Button
var move_button:Button
var autosave_elapsed:=0.0
var straight_button:Button
var curve_button:Button
var city_status: Label
var utility_alert_overlay:Control
var utility_report_button:Button
var date_status:Label
var speed_button:Button
var demand_bars:Array=[]
var day_progress:ProgressBar
var pause_button:Button
var news_button:Button
var layer_label:Label
var last_speed:=1
const LAYERS:=[["none","关闭图层"],["power","电力"],["water","供水"],["sewage","排污"],["garbage","垃圾"],["education","学校"],["happiness","居民幸福度"],["wind","风力与风向"],["traffic","车流量"],["land","地价"],["ore","矿产资源"],["fertile","土地肥力"],["forest","林木资源"],["pollution","污染"],["services","医疗与治安"],["district","行政区"],["transit","公共交通"]]
var sky_material:ShaderMaterial
var game_env:Environment
var game_sun:DirectionalLight3D
var rain:CPUParticles3D
var sky_elapsed:=0.0
var category_buttons: Dictionary = {}
var selected_category := "browse"
var scene_mode := "menu"
var preferences := {"quality":1,"fps":60,"music":0.7,"sound":0.8}
var log_lines: Array[String] = []
var update_label: Label
var update_progress: ProgressBar
var update_action: Button
var current_dialog: Control
var title_theme: Theme
var tool_previews:Node
var follow_panel:PanelContainer
var follow_label:Label
var follow_clock:=0.0
const EXTENDED_UPDATER=preload("res://scripts/update_manager.gd")
var updater:Node

func _setup_updater()->bool:
	# An installed APK's old autoload cannot be replaced by an ordinary PCK.
	# Instead keep it as a bootstrap and mount all later content via this node.
	if UpdateManager.has_method("supports_unlimited_updates"):
		updater=UpdateManager
		return false
	updater=UpdateManager.get_node_or_null("ExtendedUpdateManager")
	if is_instance_valid(updater):return false
	updater=EXTENDED_UPDATER.new()
	updater.name="ExtendedUpdateManager"
	updater.configure_bridge(UpdateManager.current_code(),UpdateManager.version(),get_script().resource_path.get_base_dir().get_base_dir()+"/main.tscn")
	UpdateManager.add_child(updater)
	return true


func _ready() -> void:
	var stored := _read_json(SETTINGS_PATH)
	preferences.merge(stored,true)
	var previous := FileAccess.get_file_as_string(LOG_PATH)
	if not previous.is_empty():
		for line in previous.split("\n",false):
			log_lines.append(line)
	_log("启动 V"+VERSION)
	title_theme = _theme()
	tool_previews=PREVIEWS.new();add_child(tool_previews)
	var new_bridge:=_setup_updater()
	updater.changed.connect(_refresh_update_ui)
	show_menu()
	if new_bridge:
		UpdateManager.mark_ready()
		updater.call_deferred("resume_bridge")
	else:updater.mark_ready()
	if "--update-test" in OS.get_cmdline_user_args():
		call_deferred("_update_test")
		return
	if "--v21-test" in OS.get_cmdline_user_args():
		call_deferred("_focused_v21_test")
	elif "--self-test" in OS.get_cmdline_user_args():
		call_deferred("_self_test")
	elif "--v10-test" in OS.get_cmdline_user_args():
		call_deferred("_focused_v10_test")
	elif "--v17-test" in OS.get_cmdline_user_args():
		call_deferred("_focused_v17_test")
	elif "--v16-test" in OS.get_cmdline_user_args():
		call_deferred("_focused_v16_test")
	elif "--v15-test" in OS.get_cmdline_user_args():
		call_deferred("_focused_v15_test")
	elif "--v14-test" in OS.get_cmdline_user_args():
		call_deferred("_focused_v14_test")
	elif "--v13-test" in OS.get_cmdline_user_args():
		call_deferred("_focused_v13_test")
	elif "--v12-test" in OS.get_cmdline_user_args():
		call_deferred("_focused_v12_test")
	elif "--v20-preview" in OS.get_cmdline_user_args():
		call_deferred("_preview_v20")
	elif "--preview" in OS.get_cmdline_user_args():
		call_deferred("_preview")

func _preview_v20()->void:
	start_game({})
	var c=construction
	c.time_speed=0
	c.place_road(Vector2(950,160),Vector2(1300,160),"road_wide")
	c.place_road(Vector2(1100,160),Vector2(1100,-100),"road_small")
	c.place_road(Vector2(1100,160),Vector2(1100,360),"road_small")
	c.place_road(Vector2(1300,160),Vector2(1450,35),"road_small")
	c.place_road(Vector2(1300,160),Vector2(1450,295),"road_small")
	c.place_building(c._snap_build_lot(Vector2(1030,204),"house"),"house")
	camera.focus=Vector3(1145,0,135);camera.distance=260;camera.update_pose()
	_select_category("browse")
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/city-v20-roads.png")
	camera.view_mode="street";camera.focus=Vector3(1095,0,-62);camera.distance=70;camera.yaw=0.05;camera.update_pose()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/city-v202-road-contact.png")
	camera.view_mode="auto";camera.focus=Vector3(1145,0,135);camera.distance=260;camera.update_pose()
	pause_menu()
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/city-v20-menu.png")
	var panel:Control=current_dialog.get_child(1)
	var screen:=get_viewport().get_visible_rect().size
	assert(panel.position.x>=0 and panel.position.y>=0 and panel.position.x+panel.size.x<=screen.x+1 and panel.position.y+panel.size.y<=screen.y+1)
	close_dialog();_select_category("road")
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/city-v20-tools.png")
	print("CITY_V20_PREVIEW_OK")
	get_tree().quit()

func _theme() -> Theme:
	var theme := Theme.new()
	theme.default_font = FONT
	theme.default_font_size = 21
	for state in ["normal","hover","pressed","disabled","focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("#1d3544") if state=="normal" else Color("#345567")
		if state=="pressed":
			box.bg_color = Color("#466e82")
		if state=="disabled":
			box.bg_color = Color("#364148")
		if state=="focus":
			box.bg_color = Color(0,0,0,0)
		box.set_corner_radius_all(7)
		box.set_border_width_all(1 if state!="focus" else 2)
		box.border_color = Color("#67858e") if state!="focus" else Color("#d7f0dc")
		box.content_margin_left = 18
		box.content_margin_right = 18
		box.content_margin_top = 9
		box.content_margin_bottom = 9
		theme.set_stylebox(state,"Button",box)
	theme.set_color("font_color","Button",Color("#edf5f2"))
	theme.set_color("font_disabled_color","Button",Color("#9da9ad"))
	theme.set_color("font_color","Label",Color("#edf5f2"))
	return theme

func _log(message: String) -> void:
	var line := Time.get_datetime_string_from_system().replace("T"," ")+"  "+message
	log_lines.append(line)
	if log_lines.size()>180:
		log_lines=log_lines.slice(-180)
	var f := FileAccess.open(LOG_PATH,FileAccess.WRITE)
	if f:
		f.store_string("\n".join(log_lines))
	print(line)

func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}

func _write_json(path: String,data: Dictionary) -> bool:
	var temp := path+".tmp"
	var f := FileAccess.open(temp,FileAccess.WRITE)
	if f == null:
		_log("无法写入文件")
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	var result := DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(path))
	if result != OK:
		_log("保存文件失败")
	return result==OK

func _clear() -> void:
	if is_instance_valid(world):
		remove_child(world)
		world.queue_free()
	if is_instance_valid(interface):
		remove_child(interface)
		interface.queue_free()
	current_dialog=null
	follow_panel=null;follow_label=null
	camera=null
	terrain=null
	construction=null
	road_measure=null
	measure_label=null
	category_buttons.clear()
	demand_bars.clear();sky_material=null;game_env=null;game_sun=null;date_status=null
	world=Node3D.new()
	add_child(world)
	interface=CanvasLayer.new()
	add_child(interface)
	root=Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter=Control.MOUSE_FILTER_IGNORE
	root.theme=title_theme
	interface.add_child(root)

func _lighting() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode=Environment.BG_SKY
	e.background_color=Color("#24434c")
	var sky := Sky.new()
	var material := ProceduralSkyMaterial.new()
	material.sky_top_color=Color("#6fa2cc")
	material.sky_horizon_color=Color("#cadbe4")
	material.ground_bottom_color=Color("#859586")
	material.ground_horizon_color=Color("#d0dcd8")
	if scene_mode=="game":
		sky_material=ShaderMaterial.new();sky_material.shader=preload("res://scripts/city_sky.gdshader")
		sky.sky_material=sky_material
		sky.radiance_size=Sky.RADIANCE_SIZE_32
		sky.process_mode=Sky.PROCESS_MODE_INCREMENTAL
	else:sky.sky_material=material
	e.sky=sky
	e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color=Color("#d2e2ed") if scene_mode=="menu" else Color("#b5c3ce")
	e.ambient_light_energy=0.58 if scene_mode=="menu" else 0.38
	# No distance fog on the 6 km playable map: Compatibility fog washed out the entire view.
	e.fog_enabled=scene_mode=="menu"
	e.fog_light_color=Color("#b9cdd8")
	e.fog_density=0.000018
	env.environment=e
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-48,-31,0)
	sun.light_color=Color("#fff2d9")
	sun.light_energy=1.0 if scene_mode=="menu" else 0.87
	sun.shadow_enabled=scene_mode=="menu"
	sun.directional_shadow_max_distance=2000
	world.add_child(sun)
	if scene_mode=="game":game_env=e;game_sun=sun

func _update_sky(refresh_state:bool=true)->void:
	if not is_instance_valid(construction) or not is_instance_valid(game_sun) or sky_material==null:return
	var hour:float=construction.demography.hour+construction.population_clock*24.0/240.0
	var angle:float=(hour-6.0)*TAU/24.0
	var direction:=Vector3(cos(angle)*0.85,sin(angle),0.28).normalized()
	var day_factor:=smoothstep(-0.18,0.42,direction.y)
	var sunset:=clampf(1.0-absf(direction.y)*4.2,0,1)*smoothstep(-0.20,0.05,direction.y)
	var top:=Color("#101d38").lerp(Color("#4b8bc6"),day_factor)
	var horizon:=Color("#21354d").lerp(Color("#c7dce8"),day_factor).lerp(Color("#d4a478"),sunset*0.65)
	sky_material.set_shader_parameter("zenith",top);sky_material.set_shader_parameter("horizon",horizon)
	sky_material.set_shader_parameter("sun_direction",direction);sky_material.set_shader_parameter("daylight",day_factor)
	sky_material.set_shader_parameter("cloud_offset",float(construction.demography.day)*0.16+hour*0.021)
	game_sun.look_at_from_position(Vector3.ZERO,-direction,Vector3.UP)
	var weather:float=construction.urban.weather_amount
	sky_material.set_shader_parameter("weather",weather)
	if is_instance_valid(rain) and is_instance_valid(camera):
		rain.emitting=weather>0.52 and camera.distance<270 and not construction.simulation_paused
		rain.position=Vector3(camera.focus.x,terrain.surface_height_at(camera.focus.x,camera.focus.z)+62,camera.focus.z)
	sky_material.set_shader_parameter("zenith",top.lerp(Color("#697e8b"),weather*day_factor))
	sky_material.set_shader_parameter("horizon",horizon.lerp(Color("#a3b3b9"),weather*day_factor))
	game_sun.light_energy=lerpf(0.13,0.87,day_factor)*(1.0-weather*0.45)
	# Real near-city sun shadows are a high-quality option, not a cost on every phone.
	game_sun.shadow_enabled=int(preferences.get("quality",1))==2 and direction.y>0.06 and camera.distance<850
	game_sun.directional_shadow_max_distance=760.0
	game_sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	game_sun.light_color=Color("#9cb4df").lerp(Color("#fff2d9"),day_factor).lerp(Color("#ffc998"),sunset*0.44)
	game_env.ambient_light_color=Color("#9bafce").lerp(Color("#b5c3ce"),day_factor)
	game_env.ambient_light_energy=lerpf(0.27,0.38,day_factor)
	if construction.is_road_tool() and construction.road_structure=="tunnel":
		game_sun.light_color=Color("#7dbae5");game_sun.light_energy=0.48
		game_env.ambient_light_color=Color("#75a7cc");game_env.ambient_light_energy=0.56
	construction.update_night_lighting(1.0-smoothstep(-0.17,0.10,direction.y),refresh_state)

func _label(text: String,size: int=21) -> Label:
	var item := Label.new()
	item.text=text
	item.add_theme_font_size_override("font_size",size)
	return item

func _button(text: String,callback: Callable) -> Button:
	var b := Button.new()
	b.text=text
	b.custom_minimum_size=Vector2(0,53)
	b.pressed.connect(callback)
	return b

func _panel(color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color=color
	style.set_corner_radius_all(12)
	style.set_border_width_all(1)
	style.border_color=Color("#6e8a8c")
	style.content_margin_left=24
	style.content_margin_right=24
	style.content_margin_top=22
	style.content_margin_bottom=22
	p.add_theme_stylebox_override("panel",style)
	return p

func _centered_panel(width: float, height: float) -> PanelContainer:
	var p := _panel(Color(0.035,0.09,0.13,0.92))
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	p.offset_left=-width/2
	p.offset_right=width/2
	p.offset_top=-height/2
	p.offset_bottom=height/2
	return p

func _shade(parent: Control,color: Color) -> ColorRect:
	var shade := ColorRect.new()
	shade.color=color
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(shade)
	return shade

func show_menu() -> void:
	_clear()
	scene_mode="menu"
	Engine.max_fps=30
	_lighting()
	world.add_child(CITY.new())
	_shade(root,Color(0.02,0.055,0.09,0.21))
	var panel := _centered_panel(330,386)
	root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",12)
	panel.add_child(column)
	var heading := _label("城市模拟器",43)
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(heading)
	var b := _button("继续游戏",load_game)
	b.disabled=_read_json(SAVE_PATH).is_empty()
	column.add_child(b)
	column.add_child(_button("新的游戏",choose_map))
	column.add_child(_button("设置",show_settings))
	column.add_child(_button("退出",confirm_exit))
	var version := _label("V"+VERSION,17)
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	version.offset_left=-100
	version.offset_right=-20
	version.offset_top=-40
	version.offset_bottom=-15
	version.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(version)
	_apply_quality()

func _new_dialog(width: float,height: float) -> VBoxContainer:
	close_dialog()
	current_dialog=Control.new()
	current_dialog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	current_dialog.mouse_filter=Control.MOUSE_FILTER_STOP
	root.add_child(current_dialog)
	if is_instance_valid(camera):
		camera.cancel_gesture()
		camera.active=false
		if is_instance_valid(construction):
			construction.road_pointer_abort();construction.zone_abort();construction.simulation_paused=true
	_shade(current_dialog,Color(0.01,0.04,0.07,0.67))
	var screen:=get_viewport().get_visible_rect().size
	var p := _centered_panel(minf(width,screen.x-36),minf(height,screen.y-28))
	current_dialog.add_child(p)
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	scroll.scroll_deadzone=12;scroll.follow_focus=true;scroll.clip_contents=true
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	p.add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation",11)
	scroll.add_child(col)
	call_deferred("_fit_dialog_content",current_dialog,col)
	return col

func _fit_dialog_content(dialog:Control,col:VBoxContainer)->void:
	if not is_instance_valid(dialog) or dialog!=current_dialog or not is_instance_valid(col):return
	_fit_dialog_node(col)
	# Prevent a new dialogue from inheriting the previous menu's scroll offset.
	var scroll:=col.get_parent() as ScrollContainer
	if scroll!=null:scroll.scroll_vertical=0

func _fit_dialog_node(node:Node)->void:
	if node is Label:
		node.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		node.mouse_filter=Control.MOUSE_FILTER_IGNORE
		if node.get_parent() is HBoxContainer:node.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	elif node is Button:
		node.clip_text=true
		node.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		node.mouse_filter=Control.MOUSE_FILTER_PASS
	for child in node.get_children():_fit_dialog_node(child)

func _horizontal_tools(parent:Container,row:HBoxContainer)->ScrollContainer:
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone=12
	scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.mouse_filter=Control.MOUSE_FILTER_PASS
	row.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(scroll);scroll.add_child(row)
	return scroll

func close_dialog() -> void:
	if is_instance_valid(current_dialog):
		current_dialog.queue_free()
		current_dialog=null
	if is_instance_valid(camera):
		camera.active=true
		camera.cancel_gesture()
		if is_instance_valid(construction):construction.simulation_paused=false

func choose_map() -> void:
	var col := _new_dialog(470,270)
	col.add_child(_label("选择地图",32))
	col.add_child(_label("河谷平原   6 × 6 公里",25))
	col.add_child(_label("面积 36 平方公里 · 原始自然地形",19))
	var start := _button("开始游戏",func():
		if not _read_json(SAVE_PATH).is_empty():
			var c := _new_dialog(430,230)
			c.add_child(_label("覆盖现有存档？",30))
			c.add_child(_button("确认开始",func(): start_game({}, {}, true)))
			c.add_child(_button("取消",choose_map))
		else:
			start_game({}, {}, true)
	)
	col.add_child(start)
	col.add_child(_button("返回",close_dialog))

func start_game(snapshot: Dictionary, city_data: Dictionary={},new_map:bool=false) -> void:
	_clear()
	scene_mode="game"
	autosave_elapsed=0.0
	Engine.max_fps=60
	_lighting()
	terrain=TERRAIN.new()
	world.add_child(terrain)
	camera=CAMERA.new()
	camera.terrain_ref=terrain
	world.add_child(camera)
	camera.make_current()
	construction=CONSTRUCTION.new()
	construction.terrain=terrain
	construction.city_camera=camera
	world.add_child(construction)
	if new_map:construction.seed_external_roads()
	else:construction.restore(city_data)
	if new_map:camera.focus=Vector3(1120,0,160);camera.distance=1350;camera.update_pose()
	rain=CPUParticles3D.new();rain.emitting=false;rain.amount=180;rain.lifetime=1.25
	rain.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX;rain.emission_box_extents=Vector3(90,8,90)
	rain.direction=Vector3(0.16,-1.0,0.05);rain.spread=4;rain.gravity=Vector3(0,-27,0)
	rain.initial_velocity_min=42;rain.initial_velocity_max=58;rain.local_coords=false
	var drop:=BoxMesh.new();drop.size=Vector3(0.045,1.6,0.045)
	var rain_mat:=StandardMaterial3D.new();rain_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;rain_mat.albedo_color=Color(0.62,0.78,0.83,0.48);rain_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;drop.material=rain_mat
	rain.mesh=drop;rain.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;world.add_child(rain)
	_update_sky()
	camera.map_tapped.connect(_on_map_tap)
	camera.road_pointer.connect(_on_road_pointer)
	if not snapshot.is_empty():
		camera.restore(snapshot)
	utility_alert_overlay=preload("res://scripts/utility_alerts.gd").new()
	utility_alert_overlay.city=construction;utility_alert_overlay.camera=camera;utility_alert_overlay.face=FONT
	root.add_child(utility_alert_overlay)
	var top := HBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left=20
	top.offset_right=-20
	top.offset_top=18
	top.offset_bottom=72
	root.add_child(top)
	top.add_child(_button("城市数据",show_layers))
	top.add_child(_button("城市管理",show_city_dashboard))
	var stretch:=Control.new();stretch.size_flags_horizontal=Control.SIZE_EXPAND_FILL;stretch.mouse_filter=Control.MOUSE_FILTER_IGNORE;top.add_child(stretch)
	news_button=_button("城市消息 · 暂无异常",show_news)
	news_button.custom_minimum_size.x=230;news_button.clip_text=true;news_button.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;news_button.add_theme_font_size_override("font_size",17)
	top.add_child(news_button)
	var right_space:=Control.new();right_space.size_flags_horizontal=Control.SIZE_EXPAND_FILL;right_space.mouse_filter=Control.MOUSE_FILTER_IGNORE;top.add_child(right_space)
	view_button=_button(_view_text(),func():
		camera.cycle_view()
		view_button.text=_view_text()
		save_game())
	view_button.icon=ICONS.make("view")
	view_button.add_theme_constant_override("icon_max_width",30)
	view_button.add_theme_font_size_override("font_size",17)
	top.add_child(view_button)
	camera.view_changed.connect(func():view_button.text=_view_text())
	var gesture_button:=_button("手势",show_gestures)
	gesture_button.custom_minimum_size.x=66;top.add_child(gesture_button)
	top.add_child(_button("设置",pause_menu))
	_build_toolbar()
	_build_time_bar()
	_build_measure()
	construction.changed.connect(_refresh_construction)
	_refresh_construction()
	_apply_quality()
	_log("地图加载完成：36个地形区块，%d棵树" % terrain.tree_count)
	save_game()

func _view_text()->String:
	return {"auto":"自动视角","plan":"俯视","street":"立体","manual":"自由视角"}.get(camera.view_mode,"自动视角")

func _icon_button(id:String,title:String,callback:Callable)->Button:
	var b:=_button("",callback)
	b.icon=ICONS.make(id)
	if b.icon==null:b.text=title
	b.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
	b.expand_icon=true
	b.add_theme_constant_override("icon_max_width",38)
	b.custom_minimum_size=Vector2(66,53)
	b.tooltip_text=title
	return b

func _build_toolbar() -> void:
	selected_category="browse"
	# No full-width dark panel: only the separate buttons and small status pills.
	toolbar_panel=VBoxContainer.new()
	toolbar_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	toolbar_panel.offset_left=248;toolbar_panel.offset_right=-12
	toolbar_panel.offset_top=-121;toolbar_panel.offset_bottom=-10
	toolbar_panel.alignment=BoxContainer.ALIGNMENT_END
	toolbar_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	toolbar_panel.add_theme_constant_override("separation",6)
	root.add_child(toolbar_panel)
	city_hud=_panel(Color(0.05,0.13,0.16,0.82))
	city_hud.position=Vector2(20,78)
	var hs:=city_hud.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	hs.content_margin_left=9;hs.content_margin_right=9;hs.content_margin_top=5;hs.content_margin_bottom=5
	city_hud.add_theme_stylebox_override("panel",hs);city_hud.mouse_filter=Control.MOUSE_FILTER_IGNORE
	city_status=_label("",15);city_status.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var hud_col:=VBoxContainer.new();hud_col.add_theme_constant_override("separation",4);hud_col.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hud_col.add_child(city_status)
	var demand_row:=HBoxContainer.new();demand_row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for i in range(3):
		var label:=_label(["住","商","工"][i],14);label.mouse_filter=Control.MOUSE_FILTER_IGNORE;demand_row.add_child(label)
		var bar:=ProgressBar.new();bar.custom_minimum_size=Vector2(47,12);bar.max_value=100;bar.show_percentage=false;bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var fill:=StyleBoxFlat.new();fill.bg_color=[Color("#52bf70"),Color("#559cdd"),Color("#dfb749")][i]
		var back:=StyleBoxFlat.new();back.bg_color=Color("#2c3d43");bar.add_theme_stylebox_override("fill",fill);bar.add_theme_stylebox_override("background",back)
		demand_row.add_child(bar);demand_bars.append(bar)
	hud_col.add_child(demand_row)
	var demands:=_button("六类建设需求",show_demands);demands.custom_minimum_size.y=32;demands.add_theme_font_size_override("font_size",15);hud_col.add_child(demands)
	layer_label=_label("",14);hud_col.add_child(layer_label)
	utility_report_button=_button("管网状态",show_utility_report);utility_report_button.custom_minimum_size.y=34;utility_report_button.add_theme_font_size_override("font_size",15)
	hud_col.add_child(utility_report_button);city_hud.add_child(hud_col);root.add_child(city_hud)
	var status_row:=HBoxContainer.new();status_row.alignment=BoxContainer.ALIGNMENT_CENTER;status_row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	status_pill=_panel(Color(0.04,0.13,0.15,0.85))
	var ts:=hs.duplicate() as StyleBoxFlat;status_pill.add_theme_stylebox_override("panel",ts)
	status_pill.mouse_filter=Control.MOUSE_FILTER_IGNORE
	tool_status=_label("",16);tool_status.mouse_filter=Control.MOUSE_FILTER_IGNORE;tool_status.clip_text=true;tool_status.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;tool_status.custom_minimum_size.x=400;status_pill.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	status_pill.add_child(tool_status);status_row.add_child(status_pill);toolbar_panel.add_child(status_row)
	action_row=HBoxContainer.new()
	action_row.alignment=BoxContainer.ALIGNMENT_CENTER;action_row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	action_scroll=_horizontal_tools(toolbar_panel,action_row);action_scroll.custom_minimum_size.y=48
	tool_row=HBoxContainer.new()
	tool_row.alignment=BoxContainer.ALIGNMENT_CENTER
	tool_row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	tool_row.add_theme_constant_override("separation",5)
	tool_scroll=_horizontal_tools(toolbar_panel,tool_row);tool_scroll.custom_minimum_size.y=103
	var categories:=HBoxContainer.new()
	categories.alignment=BoxContainer.ALIGNMENT_CENTER
	categories.mouse_filter=Control.MOUSE_FILTER_IGNORE
	categories.add_theme_constant_override("separation",5)
	for pair in [["browse","浏览"],["road","道路"],["water","水系统"],["energy","电力"],["building","分区"],["civic","公共服务"],["education","教育"],["sanitation","垃圾与殡葬"],["transit","公共交通"],["planning","城市管理"],["terrain","地形"]]:
		var id:String=pair[0]
		var b:=_icon_button(id,pair[1],func(): _select_category(id))
		b.toggle_mode=true;categories.add_child(b);category_buttons[id]=b
	var undo:=_icon_button("undo","撤销",func():
		var before:int=construction.history.size()
		construction.undo()
		if construction.history.size()!=before:save_game())
	categories.add_child(undo);var category_scroll:=_horizontal_tools(toolbar_panel,categories);category_scroll.custom_minimum_size.y=64
	_select_category("browse")

func _build_time_bar()->void:
	var panel:=_panel(Color(0.04,0.10,0.13,0.89))
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	panel.offset_left=12;panel.offset_right=240;panel.offset_top=-116;panel.offset_bottom=-10
	var style:=panel.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	style.content_margin_left=10;style.content_margin_right=10;style.content_margin_top=8;style.content_margin_bottom=8
	panel.add_theme_stylebox_override("panel",style)
	root.add_child(panel)
	var col:=VBoxContainer.new();col.add_theme_constant_override("separation",4);panel.add_child(col)
	date_status=_label("",16);col.add_child(date_status)
	day_progress=ProgressBar.new();day_progress.max_value=24;day_progress.show_percentage=false;day_progress.custom_minimum_size=Vector2(185,9)
	var base:=StyleBoxFlat.new();base.bg_color=Color("#31465a");base.set_corner_radius_all(4)
	var fill:=StyleBoxFlat.new();fill.bg_color=Color("#e2b96d");fill.set_corner_radius_all(4)
	day_progress.add_theme_stylebox_override("background",base);day_progress.add_theme_stylebox_override("fill",fill);col.add_child(day_progress)
	var row:=HBoxContainer.new();col.add_child(row)
	speed_button=_button("1×",func():
		last_speed=1+(last_speed%3);construction.time_speed=last_speed;_refresh_construction();save_game(true))
	speed_button.custom_minimum_size=Vector2(84,33);row.add_child(speed_button)
	pause_button=_button("暂停",func():
		if construction.time_speed>0:last_speed=construction.time_speed;construction.time_speed=0
		else:construction.time_speed=last_speed
		_refresh_construction();save_game(true))
	pause_button.custom_minimum_size=Vector2(86,33);row.add_child(pause_button)
	last_speed=maxi(1,construction.time_speed)

func _build_measure()->void:
	road_measure=_panel(Color(0.035,0.14,0.16,0.93))
	var style:=road_measure.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	style.content_margin_left=11;style.content_margin_right=11
	style.content_margin_top=7;style.content_margin_bottom=7
	road_measure.add_theme_stylebox_override("panel",style)
	road_measure.mouse_filter=Control.MOUSE_FILTER_IGNORE
	measure_label=_label("",17)
	measure_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	road_measure.add_child(measure_label)
	road_measure.hide()
	root.add_child(road_measure)

func _process(_delta:float)->void:
	_update_vehicle_follow(_delta)
	if scene_mode=="game" and is_instance_valid(construction) and not construction.simulation_paused:
		autosave_elapsed+=_delta
		sky_elapsed+=_delta
		if sky_elapsed>=0.033:sky_elapsed=0.0;_update_sky(false)
		if autosave_elapsed>=15.0:
			autosave_elapsed=0.0
			save_game(true)
	if not is_instance_valid(road_measure) or not is_instance_valid(construction) or not is_instance_valid(camera):return
	var visible:bool=construction.is_road_tool() and construction.draft_path.size()>1 and not is_instance_valid(current_dialog)
	road_measure.visible=visible
	if not visible:return
	var path:Array=construction.draft_path
	var half:float=float(construction.draft_result.get("length",0))*0.5
	var endpoint:Vector2=path[0]
	for i in range(path.size()-1):
		var a:Vector2=path[i];var b:Vector2=path[i+1];var seg:=a.distance_to(b)
		if half<=seg:endpoint=a.lerp(b,half/maxf(0.001,seg));break
		half-=seg;endpoint=b
	var point:=Vector3(endpoint.x,terrain.surface_height_at(endpoint.x,endpoint.y)+3.0,endpoint.y)
	if camera.is_position_behind(point):
		road_measure.hide();return
	var wanted:=camera.unproject_position(point)+Vector2(0,-38)
	measure_label.text="%d 米 · %s %d° · 费用 %d"%[roundi(float(construction.draft_result.get("length",0))),construction.draft_angle_name,construction.draft_angle,int(construction.draft_result.get("cost",0))]
	road_measure.reset_size()
	var rect:=get_viewport().get_visible_rect().size
	road_measure.position=Vector2(clampf(wanted.x-road_measure.size.x*0.5,12,rect.x-road_measure.size.x-12),clampf(wanted.y,90,rect.y-270-road_measure.size.y))

func _select_category(id:String)->void:
	if id!="browse":_stop_vehicle_follow()
	selected_category=id
	if is_instance_valid(camera):
		camera.browse_mode=id=="browse";camera.cancel_gesture();camera.set_navigation(id=="building")
	move_button=null
	for child in action_row.get_children():action_row.remove_child(child);child.queue_free()
	action_buttons.clear();action_row.hide();action_scroll.hide()
	tool_row.visible=id!="browse";tool_scroll.visible=tool_row.visible;tool_scroll.scroll_horizontal=0
	toolbar_panel.offset_top=-214 if id in ["road","water","energy","civic","education","sanitation","building"] else (-150 if id!="browse" else -88)
	status_pill.visible=id!="browse"
	for key in category_buttons:
		category_buttons[key].set_pressed_no_signal(key==id)
	for child in tool_row.get_children():
		tool_row.remove_child(child);child.queue_free()
	var choices:Array=[]
	match id:
		"road":choices=[["road_one","单行道"],["road_small","双车道"],["road_wide","四车道"],["highway_2","双道高速"],["highway_4","四道高速"]]
		"water":choices=[["utility_view","管网"],["intake","取水泵 3500"],["water_house","取水房 4400"],["outfall","排污口 3200"],["recycling","污水回收站 9200"],["water_tower","水塔 5200"]]
		"energy":choices=[["utility_view","管网"],["wind","风力发电 4200"],["diesel","柴油发电 7800"],["coal","燃煤发电 16500"],["power_line","架空电网 7/米"]]
		"building":choices=[["res_low","低密住宅"],["res_high","高密住宅"],["com_low","低密商业"],["com_high","高密商业"],["ind_low","工业区"],["office","办公区"],["zone_erase","清除"]]
		"transit":choices=[["transit_bus","公交站点"],["transit_metro","地铁站点"],["transit_rail","铁路站点"]]
		"planning":choices=[["district_paint","划分行政区"],["district_erase","擦除行政区"]]
		"terrain":choices=[["terrain_raise","抬升地形"],["terrain_lower","降低地形"],["terrain_level","平整地形"]]
		"civic","education","sanitation":choices=CIVIC_DATA.choices(id)
		_:choices=[["browse","浏览"]]
	for choice in choices:
		var tool_id:String=choice[0]
		var b:=_button(choice[1],func(): _choose_tool(tool_id))
		b.custom_minimum_size.y=40
		b.add_theme_font_size_override("font_size",16)
		b.toggle_mode=true;b.set_meta("tool_id",tool_id)
		b.tooltip_text=choice[1]
		if id in ["road","water","energy","civic","education","sanitation","building"]:
			b.icon=tool_previews.texture_for(tool_id)
			b.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
			b.vertical_icon_alignment=VERTICAL_ALIGNMENT_TOP
			b.expand_icon=true;b.add_theme_constant_override("icon_max_width",110)
			b.custom_minimum_size=Vector2(92,88) if id=="building" else Vector2(102,91)
			b.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
		var small:=b.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
		small.content_margin_left=9;small.content_margin_right=9
		small.content_margin_top=7;small.content_margin_bottom=7
		if id in ["road","water","energy","civic","education","sanitation","building"]:small.bg_color=Color("#1d3544");small.content_margin_left=7;small.content_margin_right=7
		if construction.ZONE_TYPES.has(tool_id):
			small.bg_color=construction.ZONE_TYPES[tool_id].darkened(0.47)
			small.border_color=construction.ZONE_TYPES[tool_id]
		b.add_theme_stylebox_override("normal",small)
		var pressed:=small.duplicate() as StyleBoxFlat;pressed.bg_color=small.bg_color.lightened(0.23);pressed.set_border_width_all(2)
		b.add_theme_stylebox_override("pressed",pressed)
		tool_row.add_child(b)
	if id=="building":
		brush_button=_button("选格",func(): construction.set_zone_mode("brush"))
		fill_button=_button("涂满",func(): construction.set_zone_mode("fill"))
		for b in [brush_button,fill_button]:
			b.toggle_mode=true;b.custom_minimum_size=Vector2(65,40)
			b.add_theme_font_size_override("font_size",16);tool_row.add_child(b)
	if id=="road":
		straight_button=_button("直线",func(): construction.set_road_mode("straight"))
		curve_button=_button("曲线",func(): construction.set_road_mode("curve"))
		for b in [straight_button,curve_button]:
			b.custom_minimum_size=Vector2(62,40);b.toggle_mode=true;b.add_theme_font_size_override("font_size",16);tool_row.add_child(b)
		cancel_road=_button("×",func(): construction.clear_draft())
		confirm_road=_button("✓",func():
			if construction.confirm_draft():save_game())
		for b in [cancel_road,confirm_road]:
			b.custom_minimum_size=Vector2(52,40);b.add_theme_font_size_override("font_size",21)
			b.add_theme_stylebox_override("normal",style_action(b==confirm_road));tool_row.add_child(b)
	if id in ["road","building"]:
		move_button=_button("涂色" if id=="building" else "移动",func():
			camera.set_navigation(not camera.navigation)
			_refresh_construction())
		move_button.toggle_mode=true;move_button.custom_minimum_size=Vector2(65,40)
		move_button.add_theme_font_size_override("font_size",16);tool_row.add_child(move_button)
	if id=="transit":
		tool_row.add_child(_button("清除站点",func():construction.urban.line_draft.clear();construction._set_status("已取消线路规划")))
		tool_row.add_child(_button("✓ 确认线路",func():
			var u=construction.urban;var before:int=u.line_serial
			var result:String=u.confirm_line(construction)
			if u.line_serial>before:
				construction.history.append({"kind":"transit","id":str(u.line_serial),"cost":int(u.lines[str(u.line_serial)].cost)})
				construction._calculate_water();save_game()
			construction._set_status(result)))
		tool_row.add_child(_button("线路管理",show_transit))
	if id=="planning":
		tool_row.add_child(_button("政策与贷款",show_management))
		tool_row.add_child(_button("城市统计",show_stats))
		tool_row.add_child(_button("信息图层",show_layers))
	# Keep previous default two-lane construction so existing touch workflows still apply.
	if id=="road":
		construction.select_tool("road_small")
		_highlight_tool();_refresh_construction();return
	_choose_tool(str(choices[0][0]))
	_highlight_tool()
	_refresh_construction()

func _choose_tool(id:String)->void:
	construction.select_tool(id)
	if construction.is_placement_tool():
		camera.set_navigation(false)
		construction.preview_placement(Vector2(camera.focus.x,camera.focus.z))
	_highlight_tool();_refresh_construction()

func _action(id:String,label:String,callback:Callable)->void:
	var b:=_button(label,callback)
	b.custom_minimum_size=Vector2(76,38);b.add_theme_font_size_override("font_size",16)
	b.toggle_mode=id in ["surface","bridge","tunnel","toll","pan"]
	action_row.add_child(b);action_buttons[id]=b

func _refresh_actions()->void:
	var placement:bool=construction.is_placement_tool()
	var road:bool=selected_category=="road"
	var signature:="road" if road else ("placement" if placement else "")
	if str(action_row.get_meta("signature",""))!=signature or (not signature.is_empty() and action_buttons.is_empty()):
		for child in action_row.get_children():action_row.remove_child(child);child.queue_free()
		action_buttons.clear();action_row.set_meta("signature",signature)
		if road:
			for pair in [["surface","地面"],["bridge","桥梁"],["tunnel","隧道"]]:
				var mode:String=pair[0]
				_action(mode,pair[1],func():
					if not construction.is_road_tool():construction.select_tool("highway_4")
					construction.set_structure(mode))
			_action("toll","收费站",func():_choose_tool("toll"))
		if not signature.is_empty():
			_action("cancel","× 取消",func():construction.clear_placement())
			_action("confirm","✓ 放置",func():
				if construction.confirm_placement():save_game())
			_action("pan","移动地图",func():camera.set_navigation(not camera.navigation);_refresh_construction())
	action_row.visible=not signature.is_empty();action_scroll.visible=action_row.visible
	_update_sky(false)
	if action_row.visible:
		toolbar_panel.offset_top=-260
		for mode in ["surface","bridge","tunnel","toll"]:
			if action_buttons.has(mode):action_buttons[mode].set_pressed_no_signal((construction.tool=="toll" and mode=="toll") or (construction.is_road_tool() and construction.road_structure==mode))
		for key in ["cancel","confirm","pan"]:
			action_buttons[key].visible=placement
		action_buttons.confirm.disabled=not bool(construction.placement_result.get("ok",false))
		action_buttons.cancel.disabled=construction.placement_point==null
		action_buttons.pan.set_pressed_no_signal(camera.navigation)
	else:
		toolbar_panel.offset_top=-214 if selected_category in ["road","water","energy","civic","education","sanitation","building"] else (-150 if selected_category!="browse" else -88)

func style_action(confirm:bool)->StyleBoxFlat:
	var s:=StyleBoxFlat.new()
	s.bg_color=Color("#257b58") if confirm else Color("#8f4845")
	s.set_corner_radius_all(7)
	s.content_margin_left=12;s.content_margin_right=12
	return s

func _highlight_tool()->void:
	for b in tool_row.get_children():
		if b is Button and b.has_meta("tool_id"):
			b.set_pressed_no_signal(str(b.get_meta("tool_id",""))==construction.tool)

func _refresh_construction()->void:
	if not is_instance_valid(construction) or not is_instance_valid(city_status) or not is_instance_valid(tool_status):
		return
	var residents=construction.demography
	city_status.text="资金 %d · 人口 %d/%d\n就业 %d/%d · 迁入 %d 户\n水 %d/%d  污水 %d/%d  电 %d/%d\n施工 %d · 待建 %d · 完工 %d"%[construction.funds,residents.total,construction.population,residents.employed,residents.working,residents.pending.size(),construction.water_used,construction.water_capacity,construction.sewage_used,construction.sewage_capacity,construction.electricity_used,construction.electricity_capacity,construction.development.active,construction.development.queued,construction.development.finished]
	if is_instance_valid(date_status):date_status.text="第 %d 天  %02d:%02d"%[residents.day,int(residents.hour),int(fposmod(residents.hour,1.0)*60)]
	if is_instance_valid(speed_button):speed_button.text="%d×"%last_speed if construction.time_speed==0 else "%d×"%construction.time_speed
	if is_instance_valid(pause_button):pause_button.text="继续" if construction.time_speed==0 else "暂停"
	if is_instance_valid(day_progress):
		day_progress.value=residents.hour
		var fill:=day_progress.get_theme_stylebox("fill") as StyleBoxFlat
		fill.bg_color=Color("#e2b96d") if residents.hour>=6 and residents.hour<18 else Color("#638ab6")
	if is_instance_valid(news_button):
		var n:int=construction.city_alerts.size()+construction.utility_alert_records.size()
		news_button.text="城市消息 · 暂无异常"
		if not construction.city_alerts.is_empty():
			var warning:Dictionary=construction.city_alerts[0]
			var tag:String={"garbage":"垃圾积压","death":"殡葬待处理","fire":"火情","health":"居民患病","security":"治安事件","abandoned":"房屋废弃"}.get(warning.kind,"服务异常")
			news_button.text="%s · %s (%d)"%[warning.title,tag,n]
			news_button.tooltip_text=str(warning.detail)
		elif n>0:
			var count:Vector3i=construction.utility_alert_counts
			news_button.text="管网异常 · %s (%d)"%["缺水" if count.x>0 else "排污不足" if count.y>0 else "缺电",n]
		news_button.modulate=Color("#ffd7a2") if n>0 else Color.WHITE
	if is_instance_valid(layer_label):
		layer_label.text=""
		for pair in LAYERS:
			if pair[0]==construction.urban.selected_layer and pair[0]!="none":layer_label.text="图层："+str(pair[1]);break
		if construction.urban.selected_layer=="wind":layer_label.text+=" · 风力 %d%%"%roundi(construction.utilities.wind_factor*100.0)
		layer_label.visible=not layer_label.text.is_empty()
	for i in range(demand_bars.size()):demand_bars[i].value=residents.demand[i]

	if is_instance_valid(utility_report_button):
		var a:Vector3i=construction.utility_alert_counts
		utility_report_button.text="缺水 %d · 排污 %d · 缺电 %d"%[a.x,a.y,a.z] if a!=Vector3i.ZERO else "管网状态 · 正常"
		utility_report_button.modulate=Color("#ffd3ad") if a!=Vector3i.ZERO else Color.WHITE
	city_hud.reset_size()
	status_pill.visible=selected_category!="browse" or not construction.status.begins_with("单指")
	tool_status.text=construction.status
	if construction.is_road_tool() and construction.draft_path.size()>1:
		tool_status.text="确认或取消铺设" if construction.draft_result.get("ok",false) else construction.status
	var zoning:bool=construction.is_zone_tool()
	if camera.zone_edit!=zoning:
		camera.cancel_gesture();camera.zone_edit=zoning;camera.set_navigation(zoning)
	camera.placement_edit=construction.is_placement_tool()
	camera.set_road_edit(construction.is_road_tool() or zoning)
	_refresh_actions()
	if is_instance_valid(move_button):
		move_button.set_pressed_no_signal(not camera.navigation if zoning else camera.navigation)
		move_button.disabled=not camera.road_edit
		if zoning:tool_status.text="点击建设 · 单指移动地图" if camera.navigation else "涂色模式 · 再点恢复移动"
		elif camera.navigation:tool_status.text="移动模式 · 再点移动恢复建设"
	if selected_category=="building" and is_instance_valid(brush_button):
		brush_button.set_pressed_no_signal(construction.zone_mode=="brush")
		fill_button.set_pressed_no_signal(construction.zone_mode=="fill")
		brush_button.disabled=not construction.is_zone_tool();fill_button.disabled=not construction.is_zone_tool()
	if selected_category=="road" and is_instance_valid(confirm_road):
		confirm_road.disabled=not bool(construction.draft_result.get("ok",false))
		confirm_road.visible=construction.is_road_tool();cancel_road.visible=construction.is_road_tool();straight_button.visible=construction.is_road_tool();curve_button.visible=construction.is_road_tool();move_button.visible=construction.is_road_tool()
		cancel_road.disabled=construction.draft_start==null
		straight_button.set_pressed_no_signal(construction.road_mode=="straight")
		curve_button.set_pressed_no_signal(construction.road_mode=="curve")
	if is_instance_valid(tool_row):
		_highlight_tool()

func _on_road_pointer(phase:String,screen:Vector2)->void:
	if not is_instance_valid(construction) or is_instance_valid(current_dialog):return
	if phase=="abort":
		construction.road_pointer_abort();construction.zone_abort();return
	var p=camera.map_point(screen)
	if not p is Vector2:
		if phase=="up":construction.road_pointer_abort();construction.zone_abort()
		return
	if construction.is_placement_tool():
		construction.preview_placement(p);return
	if construction.is_zone_tool():
		var before:int=construction.history.size()
		match phase:
			"down":construction.zone_pointer_down(p)
			"move":construction.zone_pointer_move(p)
			"up":construction.zone_pointer_up(p)
		if before!=construction.history.size():save_game()
		return
	match phase:
		"down":construction.road_pointer_down(p)
		"move":construction.road_pointer_move(p)
		"up":construction.road_pointer_up(p)

func _on_map_tap(screen:Vector2)->void:
	if not is_instance_valid(construction) or is_instance_valid(current_dialog):return
	if construction.tool=="browse":
		if construction.followed_vehicle>=0:_stop_vehicle_follow()
		var best:=INF;var car_hit:Dictionary={};var person_hit:Dictionary={}
		# Compare screen-space distances across pedestrians and traffic, rather
		# than always selecting a nearby car first. Distant tiny traffic isn't tappable.
		if camera.distance<=1100.0:
			for car in construction.cars:
				var point:Vector3=car.body.position+Vector3.UP*1.0
				if camera.is_position_behind(point):continue
				var dist:=camera.unproject_position(point).distance_to(screen)
				var limit:=clampf(1400.0/maxf(camera.distance,40),7.0,22.0)
				if dist<limit and dist<best:best=dist;car_hit=car
		if camera.distance<=260.0:
			for a in construction.people.agents.values():
				if not a.has("position") or not a.get("displayed",false):continue
				var q:Vector2=a.position
				var point:=Vector3(q.x,terrain.surface_height_at(q.x,q.y)+1.5,q.y)
				if camera.is_position_behind(point):continue
				var dist:=camera.unproject_position(point).distance_to(screen)
				if dist<17 and dist<best:best=dist;person_hit=a;car_hit={}
		if not car_hit.is_empty():show_vehicle_detail(int(car_hit.body.get_instance_id()));return
		if not person_hit.is_empty():
			for h_id in construction.demography.households:
				var fam:Dictionary=construction.demography.households[h_id]
				for person in fam.members:
					if int(person.id)==int(person_hit.person.id):show_citizen_detail({"person":person,"home":fam.home,"household":h_id,"agent":person_hit},0);return
		var id:String=construction.pick_building(camera.project_ray_origin(screen),camera.project_ray_normal(screen))
		if not id.is_empty():show_building_detail(id);return
	var p=camera.map_point(screen)
	if p is Vector2:
		var before:int=construction.history.size()
		construction.tap(p)
		if construction.tool=="browse":
			if construction.inspected_manual>=0:show_building_detail("m:%d"%construction.inspected_manual)
			elif not construction.inspected_plot.is_empty():show_building_detail(construction.inspected_plot)
			elif camera.distance<=500.0:
				var road:int=construction.network.nearest(p,16.0)
				if road>=0 and construction.ROAD_GEOMETRY.distance(p,construction.network.road_paths[road])<=float(construction.roads[road].width)*0.5:show_road_detail(road)
		if construction.history.size()!=before or construction.tool.begins_with("district_"):save_game()

func save_game(quiet:bool=false) -> bool:
	if not is_instance_valid(camera):
		return false
	var ok := _write_json(SAVE_PATH,{"schema":6,"map":"river_valley_6km","camera":camera.snapshot(),"construction":construction.snapshot() if is_instance_valid(construction) else {}})
	if ok and not quiet:
		_log("游戏已保存")
	return ok

func load_game() -> void:
	var data := _read_json(SAVE_PATH)
	var snapshot = data.get("camera",{})
	if data.get("map","")=="river_valley_6km" and snapshot is Dictionary:
		start_game(snapshot,data.get("construction",{}) if data.get("construction",{}) is Dictionary else {})
	else:
		notice("无法读取存档")

func show_utility_report()->void:
	var c=construction;var u=c.utilities
	var col:=_new_dialog(830,590)
	col.add_child(_label("城市管网",30))
	col.add_child(_label("使用量 / 供应容量   ·   未满足需求   ·   受影响建筑",18))
	for k in range(3):
		var row:=HBoxContainer.new();col.add_child(row)
		var item:=_label(["供水","排污","电力"][k],22);item.modulate=[Color("#49b7ee"),Color("#d1a0ee"),Color("#ffcd5c")][k];item.custom_minimum_size.x=100;row.add_child(item)
		row.add_child(_label("%d / %d       缺口 %d       %d 栋"%[u.used[k],u.capacity[k],u.shortage[k],c.utility_alert_counts[k]],21))
		var locate:=_button("定位",func():
			for alert in c.utility_alert_records:
				if int(alert.mask)&(1<<k):
					camera.focus=Vector3(alert.point.x,0,alert.point.z);camera.distance=135;camera.update_pose();close_dialog();return)
		locate.custom_minimum_size=Vector2(90,38);locate.disabled=c.utility_alert_counts[k]==0;row.add_child(locate)
	col.add_child(_label("本地电力 %d · 外网容量 %d · 进口 %d · 出口 %d"%[u.local_generation,u.external_capacity,u.import_power,u.export_power],19))
	col.add_child(_label("实际收集污水 %d · 处理 %d · 再生供水 +%d"%[u.wastewater_collected,u.wastewater_treated,u.recycled_water],20))
	col.add_child(_label("放大：楼顶独立警示   缩小：按区域汇总缺失建筑数量",18))
	col.add_child(_label("未连接与容量不足均会显示，点击建筑查看原因。",17))
	var toggle:=_button("隐藏地图警示" if utility_alert_overlay.enabled else "显示地图警示",func():
		utility_alert_overlay.enabled=not utility_alert_overlay.enabled;utility_alert_overlay.queue_redraw();show_utility_report())
	col.add_child(toggle);col.add_child(_button("返回游戏",close_dialog))

func show_population()->void:
	var d=construction.demography
	var col:=_new_dialog(810,632)
	col.add_child(_label("人口与住宅",29))
	col.add_child(_label("人口 %d / %d 人    家庭 %d 户    规划住宅容量 %d 人"%[d.total,d.capacity,d.households.size(),d.planned_capacity],22))
	col.add_child(_label("已接通空位 %d · 空置容量 %d · 迁入预留 %d 人"%[d.housing_available(),maxi(0,d.capacity-d.total),d.pending_people],18))
	var grid:=GridContainer.new();grid.columns=5;grid.add_theme_constant_override("h_separation",20);grid.add_theme_constant_override("v_separation",7);col.add_child(grid)
	for heading in ["住宅类型","建筑数","入住人数","家庭户数","已接通空位"]:grid.add_child(_label(heading,16))
	for kind in ["res_low","res_high","house"]:
		var h:Dictionary=d.housing.get(kind,{"homes":0,"capacity":0,"population":0,"families":0,"units":0,"available":0})
		for value in [{"res_low":"低密住宅","res_high":"高密住宅","house":"独立住宅"}[kind],str(h.homes),"%d/%d"%[h.population,h.capacity],"%d/%d"%[h.families,h.units],str(h.available)]:
			grid.add_child(_label(str(value),17))
	col.add_child(_label("儿童 %d · 青少年 %d · 成年 %d · 老年 %d    男 %d · 女 %d"%[d.ages.x,d.ages.y,d.ages.z,d.ages.w,d.sexes.x,d.sexes.y],18))
	col.add_child(_label("就业 %d/%d · 岗位 %d · 健康 %d%% · 幸福度 %d%%"%[d.employed,d.working,d.jobs,d.average_health,d.satisfaction],18))
	col.add_child(_label("迁入 %d · 迁出 %d · 出生 %d · 死亡 %d · 市内迁居 %d 户"%[d.moved_in,d.moved_out,d.births,d.deaths,int(d.lifecycle.get("relocated",0))],18))
	col.add_child(_label("外部入口 %d · 等待出发 %d 户 · 行驶途中 %d 户"%[d.gateway_count,d.queued_arrivals,d.traveling_arrivals],18))
	col.add_child(_label("结婚 %d · 独立成家 %d · 退休 %d · 毕业 %d"%[d.lifecycle.marriages,d.lifecycle.independent,d.lifecycle.retirements,d.lifecycle.graduates],18))
	col.add_child(_label("住宅需求 %d%% · 商业 %d%% · 工业 %d%%"%[d.demand.x,d.demand.y,d.demand.z],18))
	col.add_child(_label("点击已完工住宅可查看入住人数、户数和缺少的服务。",16))
	col.add_child(_button("返回",close_dialog))

func _business_kind(kind:String)->String:
	return {"com_low":"低密商业","com_high":"高密商业","ind_low":"工业区","office":"办公区","shop":"商店","factory":"工厂"}.get(kind,CIVIC_DATA.TYPES.get(kind,{}).get("name",kind))

func _social_tabs(col:VBoxContainer,active:String)->void:
	var row:=HBoxContainer.new();col.add_child(row)
	for item in [["总览",show_society],["市民档案",show_citizens],["企业经营",show_businesses]]:
		var b:=_button(item[0],item[1]);b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;b.disabled=item[0]==active;row.add_child(b)

func show_society()->void:
	var c=construction;var s=c.society;var d=c.demography
	var col:=_new_dialog(900,620)
	col.add_child(_label("城市社会",30));_social_tabs(col,"总览")
	var active:=0
	for key in s.live:
		if s._running(c,key,s._now(c)):active+=1
	col.add_child(_label("居民 %d 人   家庭 %d 户   实际就业 %d/%d   幸福度 %d%%"%[d.total,d.households.size(),d.employed,d.working,d.satisfaction],21))
	col.add_child(_label("企业 %d 家   运营 %d 家   在途货运 %d 批"%[s.companies.size(),active,s.shipments.size()],20))
	col.add_child(_label("最近一小时 · 生产 %d   消费 %d/%d   未满足 %d"%[s.last.get("produced",0),s.last.get("sold",0),s.last.get("demand",0),s.last.get("unmet",0)],20))
	col.add_child(_label("累计商品流通 · 本地 %d   外部进口 %d   出口 %d"%[s.totals.get("local",0),s.totals.get("import",0),s.totals.get("export",0)],19))
	col.add_child(_label("在校 · 小学 %d   中学 %d   大学 %d   缺学位 %d"%[s.school_counts.get("primary",0),s.school_counts.get("secondary",0),s.school_counts.get("higher",0),s.school_waiting],19))
	var waiting:=0;var dispatched:=0
	for event in s.incidents:
		if int(event.arrival)>=0:dispatched+=1
		else:waiting+=1
	col.add_child(_label("公共服务事件 · 等待 %d   响应中 %d   未及时处置 %d"%[waiting,dispatched,s.event_counts.get("failed",0)],19))
	col.add_child(_label("累计处理 · 医疗 %d   治安 %d   消防 %d"%[s.event_counts.get("health",0),s.event_counts.get("security",0),s.event_counts.get("fire",0)],19))
	col.add_child(_label("商品流通每小时结算；入学、家庭变化与服务事件每日更新。",17))
	col.add_child(_button("返回游戏",close_dialog))

func _social_scroll(col:VBoxContainer)->VBoxContainer:
	var rows:=VBoxContainer.new();rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL;rows.add_theme_constant_override("separation",6);col.add_child(rows)
	return rows

func show_citizens(page:int=0)->void:
	var d=construction.demography
	var col:=_new_dialog(900,620)
	col.add_child(_label("市民档案",30));_social_tabs(col,"市民档案")
	var entries:Array=[]
	for id in d.households:
		for p in d.households[id].members:entries.append({"person":p,"household":id,"home":d.households[id].home})
	var pages:=maxi(1,ceili(float(entries.size())/12.0));page=clampi(page,0,pages-1)
	col.add_child(_label("共 %d 人 · 第 %d/%d 页 · 点击查看个人及家庭"%[entries.size(),page+1,pages],18))
	var rows:=_social_scroll(col)
	if entries.is_empty():rows.add_child(_label("尚无居民迁入",22))
	for i in range(page*12,mini(entries.size(),page*12+12)):
		var entry:Dictionary=entries[i];var p:Dictionary=entry.person
		var work:Dictionary=d.workplaces.get(str(p.job),{})
		var title:="%s  ·  %d岁  ·  %s  ·  %s   ·  %s"%[p.name,int(p.age),"男" if int(p.sex)==0 else "女",_business_kind(work.kind) if not work.is_empty() else ("未就业" if p.age>=18 and p.age<65 else "非劳动人口"),p.activity]
		var b:=_button(title,func():show_citizen_detail(entry,page));b.custom_minimum_size.y=42;rows.add_child(b)
	var footer:=HBoxContainer.new();col.add_child(footer)
	var prev:=_button("上一页",func():show_citizens(page-1));prev.disabled=page==0;footer.add_child(prev)
	var next:=_button("下一页",func():show_citizens(page+1));next.disabled=page+1>=pages;footer.add_child(next)
	var back:=_button("返回游戏",close_dialog);back.size_flags_horizontal=Control.SIZE_EXPAND_FILL;footer.add_child(back)

func show_citizen_detail(entry:Dictionary,page:int)->void:
	var p:Dictionary=entry.person;var d=construction.demography
	var col:=_new_dialog(770,590)
	col.add_child(_label("%s  ·  市民编号 %d"%[p.name,p.id],30))
	col.add_child(_label("年龄 %d 岁   性别 %s   学历 %s"%[int(p.age),"男" if int(p.sex)==0 else "女",["未入学","小学","中学","大学"][clampi(int(p.education),0,3)]],21))
	col.add_child(_label("人生阶段 %s · 婚姻 %s · 居住 %d 天"%[p.get("life_stage",""),p.get("marital",""),p.get("days_in_city",0)],18))
	col.add_child(_label("健康 %d%%   幸福度 %d%%   当前活动 %s"%[p.health,p.happy,p.activity],20))
	col.add_child(_label("个人余额 %d   小时收入 %d   %s"%[p.wallet,p.income,"等待医疗" if int(p.sick)>0 else "健康状态稳定"],20))
	var job:Dictionary=d.workplaces.get(str(p.job),{})
	var school:Dictionary=d.workplaces.get(str(p.school),{})
	col.add_child(_label("工作单位：%s   学校：%s"%[_business_kind(job.kind) if not job.is_empty() else "无",_business_kind(school.kind) if not school.is_empty() else "无"],19))
	col.add_child(_label("出行方式：%s · 住房支出 %d"%[{"walk":"步行","car":"驾车","bus":"公交","metro":"地铁","rail":"铁路","taxi":"出租车","unserved":"无法抵达"}.get(p.get("travel_mode",""),"暂无"),int(p.get("housing_cost",0))],18))
	var home:Dictionary=d.homes.get(entry.home,{})
	if not home.is_empty():col.add_child(_label("居住位置 %.0f, %.0f · 家庭编号 %s"%[home.x,home.z,entry.household],18))
	var actual:Dictionary=entry.get("agent",{})
	var source:String=construction.lot_name(str(entry.home))
	var destination:String=construction.lot_name(str(p.destination)) if not str(p.destination).is_empty() else source
	if not actual.is_empty():
		var target:=str(actual.get("target",""))
		if target.is_empty():destination="住所附近步行"
		else:
			destination=construction.lot_name(target)
			if not bool(actual.forward):
				var old:=source;source=destination;destination=old
	col.add_child(_label("来自："+source+"  →  前往："+destination,19))
	var family:Dictionary=d.households.get(entry.household,{});var members:=PackedStringArray()
	for person in family.get("members",[]):
		var relation:="本人" if int(person.id)==int(p.id) else ("伴侣" if int(person.id)==int(p.partner) else ("父母" if person.id in p.parents else ("子女" if p.id in person.parents else "同住")))
		members.append("%s %s %d岁"%[relation,person.name,int(person.age)])
	var family_label:=_label("家庭成员："+ "、".join(members),18);family_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;col.add_child(family_label)
	col.add_child(_button("返回市民档案",func():show_citizens(page)))
	col.add_child(_button("定位住所",func():
		if not home.is_empty():
			camera.focus=Vector3(float(home.x),0,float(home.z));camera.distance=145;camera.update_pose()
		close_dialog()))

func show_businesses(page:int=0)->void:
	var c=construction;var s=c.society
	var col:=_new_dialog(950,620)
	col.add_child(_label("企业经营",30));_social_tabs(col,"企业经营")
	var keys:Array=s.companies.keys()
	var pages:=maxi(1,ceili(float(keys.size())/10.0));page=clampi(page,0,pages-1)
	col.add_child(_label("共 %d 家企业 · 第 %d/%d 页 · 点击企业查看地址和经营明细"%[keys.size(),page+1,pages],18))
	var rows:=_social_scroll(col)
	if keys.is_empty():rows.add_child(_label("尚无已完工商业或工业建筑",22))
	for i in range(page*10,mini(keys.size(),page*10+10)):
		var key:String=keys[i];var firm:Dictionary=s.companies[key];var work:Dictionary=s._work(c,key)
		var state:="营业" if s._running(c,key,s._now(c)) else ("停业" if int(firm.closed_until)>s._now(c) else "等待工人或水电")
		var label:="%s · %s · 员工 %d/%d · 商品 %d · 余额 %d"%[_business_kind(firm.kind),state,s.staff.get(s.live.get(key,""),0),work.get("capacity",0),firm.goods,firm.cash]
		var b:=_button(label,func():show_business_detail(key,page));b.custom_minimum_size.y=46;rows.add_child(b)
	var footer:=HBoxContainer.new();col.add_child(footer)
	var prev:=_button("上一页",func():show_businesses(page-1));prev.disabled=page==0;footer.add_child(prev)
	var next:=_button("下一页",func():show_businesses(page+1));next.disabled=page+1>=pages;footer.add_child(next)
	var back:=_button("返回游戏",close_dialog);back.size_flags_horizontal=Control.SIZE_EXPAND_FILL;footer.add_child(back)

func show_business_detail(key:String,page:int)->void:
	var c=construction;var s=c.society;var firm:Dictionary=s.companies[key];var work:Dictionary=s._work(c,key)
	var col:=_new_dialog(780,570)
	col.add_child(_label(_business_kind(firm.kind)+" · 企业经营档案",30))
	col.add_child(_label("企业地址 %.0f, %.0f · 经营等级 %d"%[work.x,work.z,firm.level],20))
	col.add_child(_label("员工 %d/%d · %s"%[s.staff.get(s.live[key],0),work.capacity,"营业" if s._running(c,key,s._now(c)) else "暂停营业"],20))
	col.add_child(_label("原料库存 %d · 商品库存 %d · 在途补货 %d"%[firm.raw,firm.goods,s._reserved(key,"goods")+s._reserved(key,"raw")],21))
	col.add_child(_label("账户余额 %d · 累计经营收支 %+d"%[firm.cash,firm.profit],21))
	col.add_child(_label("累计生产 %d · 累计零售 %d · 小时营业收入 %d"%[firm.produced,firm.sold,firm.sales],20))
	if s._industry(str(firm.kind)):_add_industry_detail(col,key,func():show_business_detail(key,page))
	col.add_child(_button("返回企业名单",func():show_businesses(page)))
	col.add_child(_button("定位企业",func():camera.focus=Vector3(float(work.x),0,float(work.z));camera.distance=155;camera.update_pose();close_dialog()))

func _add_industry_detail(col:VBoxContainer,key:String,refresh:Callable)->void:
	var s=construction.society
	var info:Dictionary=s.industry_info(construction,key)
	if info.is_empty():return
	col.add_child(_label("工业类型 · %s · %s"%[info.name,info.condition],20))
	col.add_child(_label("原料 %d · 商品 %d · 在途补货 %d · 累计发货 %d"%[info.raw,info.goods,info.inbound,info.outbound],18))
	col.add_child(_label("本小时产量 %d · 累计开采 %d · 累计生产 %d"%[info.output,info.extracted,info.produced],18))
	if int(info.stock)>=0:col.add_child(_label("当地可用资源 %d"%info.stock,18))
	var selection:=OptionButton.new();selection.custom_minimum_size.y=48
	var ids:Array=s.INDUSTRY_SECTORS.keys()
	for sector in ids:
		selection.add_item(str(s.INDUSTRY_SECTORS[sector]))
	selection.select(ids.find(info.sector))
	selection.item_selected.connect(func(i:int):
		if s.set_industry_sector(key,str(ids[i])):construction._redraw_development(true);save_game(true);refresh.call())
	col.add_child(selection)

func show_industry(page:int=0)->void:
	var c=construction;var s=c.society
	var col:=_new_dialog(820,660);col.add_child(_label("工业与物流",30))
	var keys:Array=[]
	var raw:=0;var goods:=0;var workers:=0;var output:=0
	for key in s.companies:
		if not s._industry(str(s.companies[key].kind)):continue
		keys.append(key);var info:Dictionary=s.industry_info(c,key)
		raw+=int(info.get("raw",0));goods+=int(info.get("goods",0));workers+=int(info.get("workers",0));output+=int(info.get("output",0))
	col.add_child(_label("工业企业 %d · 员工 %d · 本小时产量 %d"%[keys.size(),workers,output],20))
	col.add_child(_label("原料库存 %d · 商品库存 %d · 在途运输 %d"%[raw,goods,s.shipments.size()],18))
	col.add_child(_label("原料开采 → 加工制造 → 仓储物流 → 商业与界外市场",19))
	var pages:=maxi(1,ceili(float(keys.size())/8.0));page=clampi(page,0,pages-1)
	if keys.is_empty():col.add_child(_label("先规划工业区，等待工厂施工与工人入驻。",18))
	for key in keys.slice(page*8,page*8+8):
		var info:Dictionary=s.industry_info(c,key);var id:String=str(s.live[key])
		col.add_child(_button("%s · %s · %s"%[c.lot_name(id),info.name,info.condition],func():show_building_detail(id)))
	var row:=HBoxContainer.new();col.add_child(row)
	var prev:=_button("上一页",func():show_industry(page-1));prev.disabled=page==0;row.add_child(prev)
	row.add_child(_label("%d / %d"%[page+1,pages],18))
	var next:=_button("下一页",func():show_industry(page+1));next.disabled=page>=pages-1;row.add_child(next)
	col.add_child(_button("自然资源图层",func():close_dialog();_select_category("browse");c.urban.selected_layer="ore"))
	col.add_child(_button("返回游戏",close_dialog))

func show_gestures()->void:
	var col:=_new_dialog(710,525)
	col.add_child(_label("触屏操作",29))
	for line in ["单指拖动 · 移动地图（建设道路时规划路径）","双指捏合 · 缩放地图","双指旋转 · 自由旋转视角","双指同向上下滑动 · 俯仰（下压至近地平视）","双指同向左右滑动 · 平移地图","浏览模式双击地面 · 聚焦并放大","三指同时触摸 · 恢复自动视角与朝向","建筑预览可拖动 · 双指移动视角 · ✓ 放置"]:
		col.add_child(_label(line,19))
	col.add_child(_button("返回",close_dialog))

func show_civic()->void:
	var service=construction.civic
	service.rebuild(construction)
	var col:=_new_dialog(720,610)
	col.add_child(_label("公共服务",29))
	var operating:=0
	for f in service.facilities.values():
		if f.active:operating+=1
	col.add_child(_label("运行设施 %d/%d · 治安风险 %d%% · 消防风险 %d%%"%[operating,service.facilities.size(),service.security_risk,service.fire_risk],18))
	col.add_child(_label("已服务需求 / 实际需求 · 可用容量",17))
	var grid:=GridContainer.new();grid.columns=2;grid.add_theme_constant_override("h_separation",25);grid.add_theme_constant_override("v_separation",9)
	col.add_child(grid)
	for id in CIVIC_DATA.SERVICE_NAMES:
		var stats:Dictionary=service.summary[id]
		var label:=_label("%s   %d/%d   ·   %d"%[CIVIC_DATA.SERVICE_NAMES[id],stats.served,stats.need,stats.capacity],18)
		label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;grid.add_child(label)
	col.add_child(_label("垃圾积压 %d · 已收集 %d   |   待殡葬 %d · 已处理 %d"%[service.garbage_backlog,service.garbage_processed,service.death_backlog,service.deaths_processed],17))
	col.add_child(_label("垃圾实际处理 %d · 未完成服务任务 %d"%[service.waste_treated,service.orders.size()],17))
	col.add_child(_label("设施需接通道路、水、污水处理和电力",17))
	col.add_child(_button("服务调度中心",show_dispatch_center))
	col.add_child(_button("返回",close_dialog))

func _focus_lot(id:String)->void:
	var z:Dictionary=construction.lot_info(id)
	if z.is_empty():return
	_stop_vehicle_follow();camera.focus=Vector3(z.x,0,z.z);camera.distance=130;camera.update_pose();close_dialog()

func show_dispatch_center(page:int=0)->void:
	var c=construction;var service=c.civic
	var col:=_new_dialog(800,640)
	col.add_child(_label("服务调度中心",29))
	var active:=0;var queued:=0;var returning:=0
	for o in service.orders:
		match str(o.phase):
			"queued":queued+=1
			"returning":returning+=1
			_:active+=1
	col.add_child(_label("等待 %d · 在途 %d · 已装载 %d · 垃圾积压 %d"%[queued,active,returning,service.garbage_backlog],18))
	var tabs:=HBoxContainer.new();col.add_child(tabs)
	tabs.add_child(_button("设施车队",show_service_fleets))
	tabs.add_child(_button("完成记录",show_service_history))
	tabs.add_child(_button("查看车辆",show_vehicle_list))
	var items:Array=service.orders.duplicate()
	items.sort_custom(service._compare_orders)
	var pages:=maxi(1,ceili(float(items.size())/8.0));page=clampi(page,0,pages-1)
	if items.is_empty():col.add_child(_label("没有待派发的清运任务。未入队的积压仍会继续申请服务。",18))
	for o in items.slice(page*8,page*8+8):
		var id:String=str(o.home)
		var idx:int=service.facility_index(str(o.facility))
		var facility:String=c.lot_name("m:%d"%idx) if idx>=0 else "设施不可用"
		var kind:="转运" if o.get("transfer",false) else ("垃圾" if o.kind=="garbage" else "殡葬")
		var row:=HBoxContainer.new();col.add_child(row)
		var label:=_label("%s · %s · %d 单位%s\n%s → %s"%[kind,c.lot_name(id),int(o.amount)," · 优先" if service.priority_targets.has(id) else "",service.order_status(o),facility],17)
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(label)
		var vehicle_id:=-1
		for car in c.cars:
			if int(o.id) in car.get("service_orders",[]):vehicle_id=int(car.body.get_instance_id());break
		if vehicle_id>=0:
			var uid:=vehicle_id;row.add_child(_button("跟随",func():_start_vehicle_follow(uid)))
		else:row.add_child(_button("定位",func():_focus_lot(id)))
	var pager:=HBoxContainer.new();col.add_child(pager)
	var prev:=_button("上一页",func():show_dispatch_center(page-1));prev.disabled=page<=0;pager.add_child(prev)
	pager.add_child(_label("%d / %d"%[page+1,pages],18))
	var next:=_button("下一页",func():show_dispatch_center(page+1));next.disabled=page>=pages-1;pager.add_child(next)
	col.add_child(_button("返回游戏",close_dialog))

func show_service_fleets()->void:
	var c=construction
	var col:=_new_dialog(780,620);col.add_child(_label("设施车队",29))
	var waste_budget:Dictionary=c.civic.waste_dispatch_budget(c)
	for index in c.civic.facilities:
		var f:Dictionary=c.civic.facilities[index]
		if f.service not in ["garbage","death"]:continue
		var id:="m:%d"%int(index);var count:=0;var runs:Dictionary={}
		for o in c.civic.orders:
			if o.facility!=f.key:continue
			count+=1
			if o.phase!="queued":runs[int(o.get("fleet_id",o.id))]=true
		var row:=HBoxContainer.new();col.add_child(row)
		var label:=_label("%s · %s\n车队 %d/%d · 任务 %d · 库存 %d/%d"%[c.lot_name(id),f.reason,runs.size(),f.fleet,count,f.stored,f.storage_limit],17)
		if f.service=="garbage":label.text+="\n按垃圾量预计追加 %d 辆（受车队及路况限制）"%int(waste_budget.get(f.key,0))
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(label)
		row.add_child(_button("详情",func():show_building_detail(id)))
	col.add_child(_button("返回调度中心",show_dispatch_center))

func show_service_history()->void:
	var c=construction
	var col:=_new_dialog(760,620);col.add_child(_label("已完成清运记录",29))
	col.add_child(_label("只有车辆实际返回并卸载，才会生成完成记录。",18))
	if c.civic.last_completed.is_empty():col.add_child(_label("暂无已完成记录。",18))
	for i in range(c.civic.last_completed.size()-1,maxi(-1,c.civic.last_completed.size()-31),-1):
		var o:Dictionary=c.civic.last_completed[i]
		var hour:=posmod(int(o.slot),24);var day:=floori(float(o.slot)/24.0)
		var kind:="垃圾转运" if o.get("transfer",false) else ("垃圾收集" if o.kind=="garbage" else "殡葬接运")
		col.add_child(_label("第%d天 %02d时 · %s · %d 单位"%[day,hour,kind,int(o.amount)],17))
	col.add_child(_button("返回调度中心",show_dispatch_center))

func show_vehicle_list(page:int=0)->void:
	var c=construction
	var col:=_new_dialog(750,620);col.add_child(_label("车辆与交通",29))
	var items:Array=c.cars.duplicate()
	items.sort_custom(func(a,b):return int(b.get("service_sample",false))<int(a.get("service_sample",false)))
	var pages:=maxi(1,ceili(float(items.size())/9.0));page=clampi(page,0,pages-1)
	col.add_child(_label("地图中可见车辆 %d · 可点击车辆查看任务和路线"%items.size(),18))
	for car in items.slice(page*9,page*9+9):
		var id:int=car.body.get_instance_id()
		var d:Dictionary=c.vehicle_details(car)
		var row:=HBoxContainer.new();col.add_child(row)
		var label:=_label("%s · %s · %d km/h\n%s"%[d.name,d.purpose,d.speed,d.status],18)
		label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(label)
		row.add_child(_button("详情",func():show_vehicle_detail(id)))
		row.add_child(_button("跟随",func():_start_vehicle_follow(id)))
	var pager:=HBoxContainer.new();col.add_child(pager)
	var prev:=_button("上一页",func():show_vehicle_list(page-1));prev.disabled=page==0;pager.add_child(prev)
	pager.add_child(_label("%d / %d"%[page+1,pages],18))
	var next:=_button("下一页",func():show_vehicle_list(page+1));next.disabled=page>=pages-1;pager.add_child(next)
	col.add_child(_button("交通流量图层",func():close_dialog();_select_category("browse");construction.urban.selected_layer="traffic"))
	col.add_child(_button("返回游戏",close_dialog))

func show_vehicle_detail(id:int)->void:
	var car:Dictionary=construction.vehicle_by_id(id)
	if car.is_empty():notice("车辆已离开地图");return
	var d:Dictionary=construction.vehicle_details(car)
	var col:=_new_dialog(620,480);col.add_child(_label(str(d.name),29))
	col.add_child(_label("用途 · "+str(d.purpose),20))
	col.add_child(_label("%s · 当前速度 %d km/h"%[d.status,d.speed],20))
	col.add_child(_label("来自 · "+str(d.origin),19))
	if not str(d.destination).is_empty():col.add_child(_label("前往 · "+str(d.destination),19))
	col.add_child(_label("本段剩余路线 %d 米"%d.remaining,19))
	if int(d.cargo_units)>0:col.add_child(_label("货物 · %s %d 单位"%["原料" if d.cargo=="raw" else "商品",d.cargo_units],18))
	if int(d.capacity)>0:
		col.add_child(_label("垃圾载量 %d / %d 单位 · 剩余容量 %d"%[d.loaded,d.capacity,maxi(0,int(d.capacity)-int(d.loaded))],19))
		var load_bar:=ProgressBar.new();load_bar.max_value=d.capacity;load_bar.value=d.loaded;load_bar.custom_minimum_size.y=19;col.add_child(load_bar)
	elif int(d.requested)>0:col.add_child(_label("已装载 %d / %d 单位 · 待停靠 %d"%[d.loaded,d.requested,d.queued],18))
	col.add_child(_button("跟随车辆与显示路线",func():_start_vehicle_follow(id)))
	col.add_child(_button("返回游戏",close_dialog))

func _start_vehicle_follow(id:int)->void:
	var car:Dictionary=construction.vehicle_by_id(id)
	if car.is_empty():notice("车辆已离开地图");return
	close_dialog();_select_category("browse");_stop_vehicle_follow()
	construction.followed_vehicle=id
	var p:Vector3=car.body.position;camera.focus=p;camera.distance=95;camera.update_pose()
	follow_panel=_panel(Color(0.035,0.09,0.13,0.91));root.add_child(follow_panel)
	follow_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	follow_panel.offset_left=-290;follow_panel.offset_right=-14;follow_panel.offset_top=88;follow_panel.offset_bottom=230
	var col:=VBoxContainer.new();follow_panel.add_child(col)
	follow_label=_label("",17);col.add_child(follow_label)
	var buttons:=HBoxContainer.new();col.add_child(buttons)
	buttons.add_child(_button("详情",func():show_vehicle_detail(id)))
	buttons.add_child(_button("停止跟随",_stop_vehicle_follow))
	follow_clock=1.0;_update_vehicle_follow(0)

func _stop_vehicle_follow()->void:
	if is_instance_valid(construction):construction.stop_vehicle_follow()
	if is_instance_valid(follow_panel):follow_panel.queue_free()
	follow_panel=null;follow_label=null

func _update_vehicle_follow(delta:float)->void:
	if not is_instance_valid(follow_panel) or not is_instance_valid(construction):return
	if construction.followed_vehicle<0:_stop_vehicle_follow();return
	var car:Dictionary=construction.vehicle_by_id(construction.followed_vehicle)
	if car.is_empty():_stop_vehicle_follow();return
	if is_instance_valid(current_dialog):return
	var position:Vector3=car.body.position
	camera.focus.x=lerpf(camera.focus.x,position.x,clampf(delta*5.0,0,1))
	camera.focus.z=lerpf(camera.focus.z,position.z,clampf(delta*5.0,0,1))
	camera.update_pose()
	follow_clock+=delta
	if follow_clock<0.25:return
	follow_clock=0.0
	var d:Dictionary=construction.vehicle_details(car)
	follow_label.text="%s\n%s · %d km/h\n剩余路线 %d 米"%[d.name,d.status,d.speed,d.remaining]
	if int(d.capacity)>0:follow_label.text+="\n载量 %d / %d"%[d.loaded,d.capacity]
	elif int(d.requested)>0:follow_label.text+="\n载量 %d / %d"%[d.loaded,d.requested]
	construction.update_follow_route(car)

func show_road_detail(id:int)->void:
	var c=construction;var data:Dictionary=c.road_details(id)
	if data.is_empty():return
	var r:Dictionary=c.roads[id]
	var name:String={"road_one":"单行道","road_small":"双车道","road_wide":"四车道","highway_2":"双车道高速","highway_4":"四车道高速"}.get(r.kind,"道路")
	var col:=_new_dialog(640,470);col.add_child(_label(name,29))
	col.add_child(_label("长度 %d 米 · 宽度 %.1f 米 · %d 车道"%[data.length,data.width,data.lanes],20))
	col.add_child(_label("限速 %d km/h · 采样平均 %d km/h"%[data.limit,data.speed],19))
	col.add_child(_label("当前在途 %d 辆 · 缓行 %d 辆 · 沿街地块 %d"%[data.vehicles,data.waiting,data.buildings],18))
	col.add_child(_button("查看城市车流量",func():close_dialog();c.urban.selected_layer="traffic"))
	col.add_child(_button("返回游戏",close_dialog))

func show_finance()->void:
	var col:=_new_dialog(710,640)
	var e=construction.economy
	col.add_child(_label("城市财政",30))
	col.add_child(_label("国库  %d   ·   小时预算（预估）"%construction.funds,21))
	var summary:=_label("",20);col.add_child(summary)
	var costs:=_label("",18);col.add_child(costs)
	var net:=_label("",22);col.add_child(net)
	var update_budget:=func():
		var b:Dictionary=e.budget(construction)
		summary.text="住宅税 +%d   商业税 +%d   工业税 +%d   办公税 +%d"%[b.res,b.com,b.ind,b.office]
		costs.text="道路维护 %d   设施 %d   燃料 %d · 购电 %d / 售电 +%d"%[b.roads,b.services,b.fuel,b.get("power_import",0),b.get("power_export",0)]
		net.text="收入 %d  ·  支出 %d  ·  净额 %+d / 小时"%[b.income,b.expenses,b.net]
		net.modulate=Color("#96e3af") if int(b.net)>=0 else Color("#f3b17d")
	update_budget.call()
	col.add_child(_label("税率调整",19))
	var names:Dictionary={"res":"住宅","com":"商业","ind":"工业","office":"办公"}
	for key in ["res","com","ind","office"]:
		var row:=HBoxContainer.new();row.add_theme_constant_override("separation",14)
		var name_label:=_label(names[key],20);name_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var value:=_label("%d%%"%int(e.rates[key]),20);value.custom_minimum_size.x=66;value.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		var minus:=_button("−",func():e.set_rate(key,int(e.rates[key])-1);value.text="%d%%"%int(e.rates[key]);update_budget.call())
		var plus:=_button("+",func():e.set_rate(key,int(e.rates[key])+1);value.text="%d%%"%int(e.rates[key]);update_budget.call())
		minus.custom_minimum_size=Vector2(70,42);plus.custom_minimum_size=Vector2(70,42)
		row.add_child(minus);row.add_child(value);row.add_child(plus);col.add_child(row)
	var funding:=HBoxContainer.new()
	var f_label:=_label("公共服务预算 %d%%"%e.service_funding,20);f_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;funding.add_child(f_label)
	for delta in [-10,10]:
		var b:=_button("−" if delta<0 else "+",func():
			e.service_funding=clampi(e.service_funding+delta,50,150);f_label.text="公共服务预算 %d%%"%e.service_funding;construction.civic.rebuild(construction);update_budget.call())
		b.custom_minimum_size=Vector2(70,42);funding.add_child(b)
	col.add_child(funding)
	col.add_child(_label("今日已结算：收入 %d   实付 %d   净额 %+d"%[int(e.today.get("income",0)),int(e.today.get("paid",0)),int(e.today.get("net",0))],18))
	col.add_child(_label("未支付维护及燃料 %d · 高速收费累计 +%d"%[e.unpaid,construction.toll_revenue],17))
	col.add_child(_label("公交票款 +%d · 交通运营 %d · 贷款余额 %d"%[construction.urban.income_hour,construction.urban.cost_hour,construction.urban.loan_balance],17))
	col.add_child(_button("贷款与行政区",show_management))
	col.add_child(_button("完成",func():save_game(true);close_dialog()))

func pause_menu() -> void:
	var col := _new_dialog(370,390)
	col.add_child(_label("游戏菜单",30))
	col.add_child(_button("继续游玩",close_dialog))
	col.add_child(_button("保存游戏",func():
		notice("游戏已保存" if save_game() else "保存失败")
	))
	col.add_child(_button("设置",show_settings))
	col.add_child(_button("返回主界面",func():
		save_game()
		show_menu()
	))

func _back() -> void:
	if scene_mode=="game":
		pause_menu()
	else:
		close_dialog()

func notice(message: String) -> void:
	var col := _new_dialog(430,155)
	col.add_child(_label(message,25))
	col.add_child(_button("确定",_back))

func confirm_exit() -> void:
	var col := _new_dialog(420,205)
	col.add_child(_label("确定退出游戏？",30))
	col.add_child(_button("退出",func():
		if scene_mode=="game":
			save_game()
		get_tree().quit()
	))
	col.add_child(_button("取消",close_dialog))

func _apply_quality() -> void:
	var q := clampi(int(preferences.get("quality",1)),0,2)
	Engine.max_fps=int(preferences.get("fps",60)) if scene_mode=="game" else 30
	if is_instance_valid(construction):construction.traffic_render_interval=[1.0/24,1.0/30,1.0/45][q]
	get_viewport().scaling_3d_scale=[0.65,0.85,1.0][q]

func _save_preferences() -> void:
	_write_json(SETTINGS_PATH,preferences)

func _volume(col: VBoxContainer,label: String,key: String) -> void:
	var row := HBoxContainer.new()
	var l := _label(label,21)
	l.custom_minimum_size.x=90
	row.add_child(l)
	var s := HSlider.new()
	s.max_value=1.0
	s.step=0.05
	s.value=float(preferences.get(key,0.7))
	s.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	s.custom_minimum_size=Vector2(0,38)
	row.add_child(s)
	var percent := _label("%d%%"%roundi(s.value*100.0),18)
	percent.custom_minimum_size.x=58
	row.add_child(percent)
	s.value_changed.connect(func(value: float):
		preferences[key]=value
		percent.text="%d%%"%roundi(value*100)
		_save_preferences()
	)
	col.add_child(row)

func show_settings() -> void:
	var col := _new_dialog(500,490)
	col.add_child(_label("设置",32))
	var row := HBoxContainer.new()
	row.add_child(_label("画质",21))
	var options := OptionButton.new()
	for text in ["流畅","标准","高清"]:
		options.add_item(text)
	options.select(int(preferences.get("quality",1)))
	options.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	options.item_selected.connect(func(idx:int):
		preferences["quality"]=idx
		_apply_quality()
		_save_preferences()
	)
	row.add_child(options)
	col.add_child(row)
	var fps:=OptionButton.new()
	for n in [30,60,90]:fps.add_item("%d FPS"%n,n)
	fps.select([30,60,90].find(int(preferences.get("fps",60))))
	fps.item_selected.connect(func(i:int):preferences.fps=fps.get_item_id(i);_apply_quality();_save_preferences())
	col.add_child(fps)
	_volume(col,"音乐","music")
	_volume(col,"音效","sound")
	col.add_child(_label("音频将在后续版本开放",16))
	col.add_child(_button("检查更新",check_update))
	col.add_child(_button("运行日志",show_logs))
	col.add_child(_button("返回",_back))

func show_logs() -> void:
	var col := _new_dialog(790,490)
	col.add_child(_label("运行日志",31))
	var editor := TextEdit.new()
	editor.editable=false
	editor.text="\n".join(log_lines)
	editor.custom_minimum_size=Vector2(0,320)
	editor.size_flags_vertical=Control.SIZE_EXPAND_FILL
	editor.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	col.add_child(editor)
	editor.scroll_vertical=log_lines.size()
	var row:=HBoxContainer.new()
	var copy:=_button("复制日志",func(): DisplayServer.clipboard_set(editor.text))
	copy.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(copy)
	var back:=_button("返回",show_settings)
	back.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(back)
	col.add_child(row)

func check_update() -> void:
	var col := _new_dialog(550,300)
	col.add_child(_label("游戏内更新",31))
	update_label=_label("",21)
	update_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	update_label.custom_minimum_size.y=65
	col.add_child(update_label)
	update_progress=ProgressBar.new()
	update_progress.max_value=100
	update_progress.custom_minimum_size.y=35
	col.add_child(update_progress)
	update_action=_button("检查更新",func():
		if updater.state=="available":
			updater.download_and_apply()
		else:
			updater.check_for_update()
	)
	col.add_child(update_action)
	col.add_child(_button("返回",show_settings))
	_refresh_update_ui()
	if updater.state=="idle" or updater.state=="error" or updater.state=="current":
		updater.check_for_update()

func _refresh_update_ui() -> void:
	if not is_instance_valid(update_label) or not is_instance_valid(update_progress) or not is_instance_valid(update_action):
		return
	update_label.text=updater.message if not updater.message.is_empty() else "当前版本 V"+updater.version()
	update_progress.value=updater.progress*100.0
	update_progress.visible=updater.state=="downloading" or updater.state=="applying"
	update_action.disabled=updater.state in ["checking","downloading","applying"]
	update_action.text="下载并更新" if updater.state=="available" else "重新检查"

func _update_test() -> void:
	var args := OS.get_cmdline_user_args()
	var idx := args.find("--update-test")
	assert(idx>=0 and idx+2<args.size())
	var manifest=JSON.parse_string(FileAccess.get_file_as_string(args[idx+1]))
	if updater.state=="booting":return
	if manifest is Dictionary and updater.current_code()==int(manifest.get("version_code",0)):
		assert(VERSION==updater.version())
		assert(scene_mode=="menu")
		print("CITY_UPDATE_TEST_OK "+VERSION)
		_self_test()
		return
	assert(updater.test_local_pack(args[idx+1],args[idx+2]))

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_PAUSED and is_instance_valid(camera):
		camera.cancel_gesture()
		if is_instance_valid(construction):construction.simulation_paused=true
		save_game()
	if what==NOTIFICATION_APPLICATION_RESUMED and is_instance_valid(construction):
		construction.simulation_paused=is_instance_valid(current_dialog)
	if what==NOTIFICATION_WM_GO_BACK_REQUEST:
		if is_instance_valid(current_dialog):
			close_dialog()
		elif scene_mode=="game":
			pause_menu()
		else:
			confirm_exit()

func _test_v21_demand()->void:
	var demo=preload("res://scripts/demography.gd")
	var sample:Dictionary={"population":400,"labor":220,"employed":170,"educated":80,"operational_jobs":170,"happiness":85,"free_homes":10,"commercial":20,"unemployed_basic":25,"unemployed_skilled":25}
	var baseline:Dictionary=demo.estimate_demand(sample)
	var changed:=sample.duplicate();changed.operational_jobs=300;changed.employed=215;changed.unemployed_basic=3;changed.unemployed_skilled=2
	var with_work:Dictionary=demo.estimate_demand(changed)
	assert(with_work.migration>baseline.migration and with_work.scores.res_low>=baseline.scores.res_low)
	assert(with_work.scores.ind_low<baseline.scores.ind_low and with_work.scores.office<baseline.scores.office)
	changed.free_homes=500;changed.free_low=240;changed.free_high=260
	var with_homes:Dictionary=demo.estimate_demand(changed)
	assert(with_homes.scores.res_low<with_work.scores.res_low and with_homes.scores.res_high<with_work.scores.res_high)
	changed=sample.duplicate();changed.future_com=130
	assert(demo.estimate_demand(changed).scores.com_low<baseline.scores.com_low)
	changed=sample.duplicate();changed.access_gap=0.8
	assert(demo.estimate_demand(changed).scores.com_low>baseline.scores.com_low)
	changed=sample.duplicate();changed.affordability=0.2
	assert(demo.estimate_demand(changed).scores.com_low<baseline.scores.com_low)
	var market=preload("res://scripts/society.gd").new()
	market.last={"demand":100,"affordable":60,"access_shortfall":15,"stock_shortfall":30}
	market._observe_market()
	assert(is_equal_approx(market.market_signals.affordability,0.6) and is_equal_approx(market.market_signals.access_gap,0.25) and is_equal_approx(market.market_signals.stock_gap,0.5))
	var restored=preload("res://scripts/society.gd").new();restored.restore(market.snapshot())
	assert(restored.market_signals==market.market_signals and restored.market_samples==1)
	# Actual assignment: preserve jobs; block disconnected, offline and unqualified work.
	var workforce=demo.new()
	var skilled:Dictionary=workforce._person(30.0,0);skilled.education=3;skilled.job="office"
	var basic:Dictionary=workforce._person(30.0,1);basic.education=1;basic.job="offline"
	var child:Dictionary=workforce._person(12.0,0);child.job="near"
	workforce.homes={"home":{"x":0.0,"z":0.0,"commute":1}}
	workforce.households={"one":{"home":"home","members":[skilled,basic,child]}}
	workforce.workplaces={"office":{"kind":"office","x":40.0,"z":0.0,"commute":1,"capacity":1,"operational":true},"near":{"kind":"shop","x":80.0,"z":0.0,"commute":1,"capacity":1,"operational":true},"offline":{"kind":"factory","x":1.0,"z":0.0,"commute":1,"capacity":4,"operational":false},"disconnected":{"kind":"factory","x":2.0,"z":0.0,"commute":2,"capacity":4,"operational":true}}
	workforce._assign_jobs()
	assert(skilled.job=="office" and basic.job=="near" and child.job=="")
	workforce.closed_jobs={"near":true};workforce._assign_jobs()
	assert(skilled.job=="office" and basic.job=="")
	print("CITY_V21_DEMAND_OK")

func _test_v21_zone_fill(target:Dictionary)->void:
	var c=construction
	var road_children:Array=[]
	for child in c.visual.get_children():road_children.append(child.get_instance_id())
	var road_edges:int=c.network.edges.size()
	var before:int=c.zone_local_commits
	var started:=Time.get_ticks_usec()
	c.zone_pointer_down(target.center);c.zone_pointer_up(target.center)
	var elapsed:=float(Time.get_ticks_usec()-started)/1000.0
	assert(c.zone_local_commits==before+1)
	assert(c.network.edges.size()==road_edges and c.visual.get_child_count()==road_children.size())
	for i in range(road_children.size()):assert(c.visual.get_child(i).get_instance_id()==road_children[i])
	assert(c.zones.size()>1 and c.development.plots.size()>1 and c.queued_visual.mesh!=null)
	var saved:Dictionary=c.zones.duplicate(true)
	started=Time.get_ticks_usec();c._rebuild()
	var full:=float(Time.get_ticks_usec()-started)/1000.0
	assert(c.zones==saved)
	print("CITY_V21_FILL_OK cells=%d parcels=%d total_ms=%.2f local_ms=%.2f full_rebuild_ms=%.2f"%[c.zones.size(),c.development.plots.size(),elapsed,c.zone_commit_ms,full])

func _focused_v21_test()->void:
	_test_v21_demand()
	start_game({})
	assert(construction.place_road(Vector2(800,-300),Vector2(1400,-300),"road_small"))
	_select_category("building");construction.select_tool("res_high");construction.set_zone_mode("fill")
	var target:Dictionary={}
	for cell in construction.zone_cells:
		if cell.road==0:target=cell;break
	assert(not target.is_empty())
	_test_v21_zone_fill(target)
	assert(save_game())
	var count:int=construction.zones.size()
	show_menu();load_game()
	assert(construction.zones.size()==count and construction.queued_visual.mesh!=null)
	construction.undo();assert(construction.zones.is_empty())
	print("CITY_V21_FOCUSED_OK")
	get_tree().quit()

func _self_test() -> void:
	_test_v21_demand()
	assert(scene_mode=="menu")
	start_game({})
	assert(terrain.terrain_tiles==36)
	assert(not (world.get_child(0) as WorldEnvironment).environment.fog_enabled)
	assert(terrain.tree_count>1000)
	assert(absf(terrain.surface_height_at(terrain.surface_x[120],-3000)-terrain.surface_y[120])<0.01)
	assert(terrain.height_at(terrain.river_x(0),0)<terrain.WATER_LEVEL)
	assert(terrain.height_at(1100,0)>terrain.WATER_LEVEL)
	assert(absf(terrain.height_at(terrain.river_x(0)+terrain.river_width(0),0)-terrain.WATER_LEVEL)<0.01)
	assert(construction.place_road(Vector2(650,-100),Vector2(1000,-100),"road_small"))
	assert(construction._snap_build_lot(Vector2(802,-67),"house").distance_to(Vector2(800,-83.2))<2.0)
	assert(construction.place_building(Vector2(800,-65),"house"))
	var pump:=Vector2(terrain.river_x(0)+terrain.river_width(0)+65,0)
	assert(construction.place_building(pump,"pump"))
	assert(construction.place_pipe(pump,Vector2(800,-65)))
	assert(construction.watered==1 and construction.water_capacity==construction.UTILITIES.SOURCE_CAP.pump.x)
	assert(construction.funds<construction.START_FUNDS)
	construction.undo()
	assert(construction.watered==0)
	assert(construction.place_pipe(pump,Vector2(800,-65)))
	assert(construction.watered==1)
	camera.pan(Vector2(35,-22))
	var expected: Dictionary=camera.snapshot()
	construction.roads[0].erase("path") # V0.2 legacy saves contained endpoints only.
	assert(save_game())
	show_menu()
	load_game()
	assert(absf(float(camera.snapshot().x)-float(expected.x))<0.01)
	assert(construction.roads.size()==1 and construction.buildings.size()==2 and construction.watered==1)
	# Legacy straight road + confirmed curved route, junction, cancellation, no pre-confirm debit.
	_select_category("road")
	var initial_funds:int=construction.funds
	construction.road_pointer_down(Vector2(1000,-100))
	construction.road_pointer_move(Vector2(1000,100))
	construction.road_pointer_up(Vector2(1000,100))
	assert(construction.roads.size()==1 and construction.funds==initial_funds and construction.draft_result.ok)
	assert(construction.draft_lot_count>0 and construction.committed_lot_count>0)
	assert(construction.draft_angle_name=="夹角" and absi(construction.draft_angle-90)<=1)
	construction.clear_draft()
	assert(construction.funds==initial_funds and construction.roads.size()==1)
	assert(construction.draft_grid.mesh==null and construction.draft_lot_count==0)
	_select_category("browse")
	assert(not construction.committed_grid.visible and construction.committed_grid.mesh==null)
	_select_category("road")
	construction.set_road_mode("curve")
	construction.road_pointer_down(Vector2(1000,-100))
	construction.road_pointer_move(Vector2(1200,100))
	construction.road_pointer_up(Vector2(1200,100))
	assert(construction.draft_result.ok and construction.draft_path.size()>8)
	var old_control:Vector2=construction.draft_control
	construction.road_pointer_down(Vector2(1080,40))
	construction.road_pointer_move(Vector2(1110,20))
	construction.road_pointer_up(Vector2(1110,20))
	assert(construction.draft_control.distance_to(old_control)>1 and construction.draft_result.ok)
	assert(construction.confirm_draft())
	assert(construction.roads.size()==2 and construction.junctions.size()>0 and construction.funds<initial_funds)
	assert(save_game())
	show_menu()
	load_game()
	assert(construction.roads.size()==2 and construction.roads[1].path.size()>8)
	construction.undo()
	assert(construction.roads.size()==1 and construction.funds==initial_funds)
	# Crossing a legacy segment, and invalid duplicate.
	assert(construction.place_road(Vector2(900,-240),Vector2(900,40),"road_small"))
	assert(construction.junctions.size()>0)
	assert(not construction.place_road(Vector2(900,-240),Vector2(900,40),"road_small"))
	_select_category("browse")
	camera.distance=110;camera.update_pose()
	assert(camera.pitch<deg_to_rad(50))
	assert(camera.cycle_view()=="plan" and camera.pitch>deg_to_rad(75))
	assert(camera.cycle_view()=="street" and camera.pitch<deg_to_rad(40))
	# Test street utility connectivity, directional roads and real zone painting.
	construction.place_road(Vector2(1250,-200),Vector2(1450,-200),"road_one")
	assert(construction.roads[-1].kind=="road_one")
	var one_id:int=construction.roads.size()-1
	var directed:=0
	for e in construction.network.edges:
		if e.road==one_id:
			assert(construction.network.nodes[e.b].x>construction.network.nodes[e.a].x)
			directed+=1
	assert(directed>0)
	assert(construction.place_road(Vector2(1450,-200),Vector2(1650,-200),"highway_2"))
	_select_category("building")
	assert(construction.committed_grid.visible and construction.zone_cells.size()>0)
	var target:Dictionary={}
	for cell in construction.zone_cells:
		assert(not str(construction.roads[cell.road].kind).begins_with("highway"))
		if cell.road==one_id:target=cell
	assert(not target.is_empty())
	construction.zone_pointer_down(target.center);construction.zone_pointer_up(target.center)
	assert(construction.zones.size()==1 and construction.development.plots.is_empty())
	construction.set_zone_mode("fill");construction.select_tool("res_high")
	_test_v21_zone_fill(target)
	assert(construction.zones.size()>1)
	assert(construction.development.plots.size()>1 and construction.development.plots.size()<construction.zones.size())
	for plot in construction.development.plots.values():
		assert(plot.cells.size()>=4 and str(plot.cells[0]).ends_with(":0"))
		assert(construction.development.stage(plot)==0)
	construction.advance_development(0.55)
	assert(construction.development.active>0 and construction.development.active<=10)
	construction.advance_development(10.0)
	var old_plot:Dictionary=construction.development.snapshot()
	assert(save_game())
	show_menu();load_game()
	assert(construction.development.plots.size()==old_plot.plots.size())
	for id in old_plot.plots:
		assert(construction.development.plots.has(id))
		assert(construction.development.plots[id].cells==old_plot.plots[id].cells)
		assert(absf(float(construction.development.plots[id].progress)-float(old_plot.plots[id].progress))<0.00001)
		assert(construction.development.plots[id].started==old_plot.plots[id].started)
	for i in range(12):construction.advance_development(50.0)
	assert(construction.development.queued==0 and construction.development.active==0 and construction.development.finished>0)
	assert(construction.population>12)
	construction.undo()
	assert(construction.zones.size()==1)
	assert(save_game())
	show_menu();load_game()
	assert(construction.zones.size()==1 and not construction.committed_grid.visible)
	assert(construction.place_building(Vector2(1340,-270),"power"))
	assert(construction.electricity_capacity==construction.UTILITIES.SOURCE_CAP.power.z)
	assert(construction.utilities.road_service[one_id][2])
	assert(not construction.utilities.road_service[0][2])
	assert(construction.network.signals.size()>0)
	_select_category("road")
	camera.focus=Vector3(1350,0,-200);camera.distance=260;camera.update_pose()
	var touch:=InputEventScreenTouch.new();touch.index=0;touch.pressed=true;touch.position=Vector2(500,300)
	camera._unhandled_input(touch)
	var second:=InputEventScreenTouch.new();second.index=1;second.pressed=true;second.position=Vector2(700,300)
	camera._unhandled_input(second)
	assert(construction.draft_start==null and not construction.pointer_active)
	var pinch:=InputEventScreenDrag.new();pinch.index=1;pinch.position=Vector2(760,300)
	var previous_distance:float=camera.distance
	camera._unhandled_input(pinch)
	assert(camera.distance<previous_distance)
	second.pressed=false;second.position=pinch.position;camera._unhandled_input(second)
	touch.pressed=false;camera._unhandled_input(touch)
	assert(camera.touches.is_empty() and construction.draft_start==null)
	camera.set_navigation(true)
	var prior_focus:Vector3=camera.focus
	touch.pressed=true;camera._unhandled_input(touch)
	var drag:=InputEventScreenDrag.new();drag.index=0;drag.position=touch.position+Vector2(70,40)
	camera._unhandled_input(drag)
	touch.pressed=false;touch.position=drag.position;camera._unhandled_input(touch)
	assert(camera.focus.distance_to(prior_focus)>1 and construction.draft_start==null)
	_select_category("browse")
	print("CITY_DEVELOPMENT_TOUCH_OK")
	# New world has free through highway, two gateway entries and a starter connection.
	start_game({}, {}, true)
	assert(construction.roads.size()==3 and construction.funds==construction.START_FUNDS)
	assert(construction.network.gateways.size()==2 and construction.demography.total==0)
	assert(construction.network.arrival_route(2,Vector2(1050,160)).size()>2)
	var shore_x:float=terrain.river_x(160)+terrain.river_width(160)+110
	assert(construction.place_road(Vector2(850,160),Vector2(shore_x,160),"road_small"))
	var water_site:=Vector2(terrain.river_x(160)+terrain.river_width(160)+65,160)
	assert(construction.place_building(water_site,"pump"))
	assert(construction.place_building(Vector2(1050,215),"power"))
	assert(construction.place_building(Vector2(1150,215),"sewage"))
	_select_category("building")
	construction.set_zone_mode("fill")
	for cell in construction.zone_cells:
		if int(cell.road)==2 and int(cell.side)==1 and int(cell.row)==0:
			construction.zone_pointer_down(cell.center);construction.zone_pointer_up(cell.center);break
	assert(construction.development.plots.size()>0)
	for i in range(12):construction.advance_development(55.0)
	assert(construction.demography.capacity>0 and construction.demography.accessible_capacity>0)
	construction.demography.tick(3.1,construction.development.plots)
	assert(construction.demography.pending.size()>0 and construction.demography.total==0)
	for i in range(44):construction.demography.tick(3.1,construction.development.plots)
	assert(construction.demography.total>0 and construction.demography.moved_in>0)
	construction.update_night_lighting(1.0)
	assert(construction.zone_models.lit_window_count>0 and construction.city_lights.enabled_lamps>0)
	assert(float(construction.zone_models.window_material.get_shader_parameter("night"))==1.0)
	construction.update_night_lighting(0.0)
	assert(float(construction.zone_models.window_material.get_shader_parameter("night"))==0.0)
	# Build real industrial plots and assign jobs to actual adults.
	_select_category("building")
	construction.select_tool("ind_low");construction.set_zone_mode("fill")
	for cell in construction.zone_cells:
		if int(cell.road)==2 and int(cell.side)==-1 and int(cell.row)==0:
			construction.zone_pointer_down(cell.center);construction.zone_pointer_up(cell.center);break
	for i in range(16):construction.advance_development(55.0)
	assert(construction.demography.jobs>0 and construction.demography.employed>0)
	var expected_residents:int=construction.demography.total
	_test_v09_economy_and_commute()

	assert(save_game())
	show_menu();load_game()
	assert(construction.demography.total==expected_residents and construction.network.gateways.size()==2)
	assert(sky_material!=null and game_env.background_mode==Environment.BG_SKY)
	show_population()
	print("CITY_POPULATION_GATEWAY_OK")
	_test_v08_facilities()
	_test_v10_civic()
	_test_v11_growth_touch()
	_test_v12_infrastructure()
	_test_v13_society()
	_test_v14_utilities()
	_test_v15_urban()
	_test_v16_city()
	_test_v17_neighbourhood()
	pause_menu()
	show_settings()
	show_logs()
	show_menu()
	print("CITY_SELF_TEST_OK")
	get_tree().quit()

func _test_v09_economy_and_commute()->void:
	var c=construction
	var e=c.economy
	var estimate:Dictionary=e.budget(c)
	assert(estimate.res>0 and estimate.ind>0 and estimate.expenses>0)
	var before:int=c.funds
	e.last_slot=e.slot(c.demography)-1
	assert(e.settle(c))
	assert(c.funds==before+int(estimate.net))
	assert(not e.settle(c) and c.funds==before+int(estimate.net))
	e.set_rate("res",15)
	assert(e.budget(c).res>estimate.res)
	e.set_rate("res",10)
	var selected:Dictionary={}
	for family in c.demography.households.values():
		for person in family.members:
			if not str(person.job).is_empty():
				selected={"home":c.demography.homes[family.home],"job":c.demography.workplaces[person.job]};break
		if not selected.is_empty():break
	assert(not selected.is_empty())
	var h:Dictionary=selected.home;var j:Dictionary=selected.job
	var route:Dictionary=c.network.commute_route(h.road,Vector2(h.x,h.z),j.road,Vector2(j.x,j.z))
	assert(not route.is_empty())
	for i in range(route.route.size()-1):
		assert(c.network.edges[route.route[i]].b==c.network.edges[route.route[i+1]].a)
	assert(not c.network.commute_route(j.road,Vector2(j.x,j.z),h.road,Vector2(h.x,h.z)).is_empty())
	var old_hour:float=c.demography.hour
	c.demography.hour=8.65;c._sync_commuters()
	assert(c.commuters_started+c.commuters_walked>0)
	# Verify a 100 m commuting journey uses a real directed street edge and stops at its destination.
	var longer:Dictionary=c.network.commute_route(2,Vector2(1000,160),2,Vector2(1100,160))
	assert(not longer.is_empty() and longer.length>=99.0)
	c._new_car(int(longer.route[0]),float(longer.start),longer.route,0,true)
	var motor:Dictionary=c.cars[-1];motor["commute"]=-100;motor["destination"]=longer.end
	var completed_before:int=c.commuters_finished
	for i in range(160):
		c.traffic_clock+=0.2;c._advance_traffic(0.2)
	assert(c.commuters_finished>completed_before)
	c.demography.hour=old_hour
	var directed=c.NETWORK.new()
	directed.rebuild([{"a":[0,0],"b":[100,0],"kind":"road_one","width":8.0}],[])
	assert(not directed.commute_route(0,Vector2(10,0),0,Vector2(90,0)).is_empty())
	assert(directed.commute_route(0,Vector2(90,0),0,Vector2(10,0)).is_empty())
	assert(directed.commute_component(0,Vector2(10,0))==-1)
	c.time_speed=0;c._process(0.25);assert(c.demography.hour==old_hour)
	c.cycle_speed();assert(c.time_speed==1)
	var saved:Dictionary=e.snapshot()
	var copy=c.ECONOMY.new();copy.restore(saved,c.demography)
	assert(copy.rates==e.rates and copy.today==e.today and copy.last_slot==e.last_slot)
	show_finance();close_dialog()
	print("CITY_V09_ECONOMY_COMMUTE_OK")

func _test_v08_facilities()->void:
	start_game({}, {}, true)
	var c=construction
	assert(c.network.through_routes().size()==2 and c.cars.is_empty() and c.local_traffic_size==0)
	c.traffic_spawn_clock=3.0;c._sync_local_traffic()
	assert(c.cars.size()==1 and c.network.gateways.has(int(c.network.edges[c.cars[0].edge].a)) and float(c.cars[0].distance)==0.0)
	assert(c.demography.total==0 and c.demography.pending.is_empty())
	assert(c.city_lights.lamps.size()>0 and c.city_lights.enabled_lamps==0)
	# Repeatedly move background cars through highway junctions and world exits.
	for step in range(18):
		for car in c.cars:car.distance=float(c.network.edges[int(car.edge)].length)-0.01
		c._advance_traffic(0.25)
		for car in c.cars:
			assert(not car.local and int(c.network.edges[int(car.edge)].road)==0)
	c.demography.tick(25.0,c.development.plots)
	assert(c.demography.total==0 and c.demography.pending.is_empty())
	print("CITY_THROUGH_TRAFFIC_OK")
	var z:=160.0
	var x:float=terrain.river_x(z)+terrain.river_width(z)+60.0
	var z2:=310.0
	var x2:float=terrain.river_x(z2)+terrain.river_width(z2)+60.0
	assert(c.place_road(Vector2(850,z),Vector2(x,z),"road_small"))
	assert(c.place_road(Vector2(x,z),Vector2(x2,z2),"road_small"))
	assert(c.place_building(Vector2(x,z),"intake"))
	assert(c.water_capacity==0 and not c.utilities.facility_state[0].active)
	assert(c.place_building(Vector2(1030,220),"wind"))
	assert(c.wind_rotors.size()==1 and c.electricity_capacity>0 and c.water_capacity==c.UTILITIES.SOURCE_CAP.intake.x)
	var rotor:Dictionary=c.wind_rotors[0]
	var shaft:Vector3=rotor.node.basis.y;var blade:Vector3=rotor.node.basis.x
	c._process(0.10)
	assert(rotor.node.basis.y.distance_to(shaft)<0.0001 and rotor.node.basis.x.distance_to(blade)>0.001)
	assert(c.city_lights.enabled_lamps>0)
	assert(c.place_building(Vector2(1150,220),"diesel"))
	assert(c.electricity_capacity>420)
	assert(c.place_building(Vector2(980,100),"water_house"))
	assert(c.water_capacity==c.UTILITIES.SOURCE_CAP.intake.x+c.UTILITIES.SOURCE_CAP.water_house.x)
	assert(c.place_building(Vector2(x2,z2),"outfall"))
	assert(c.sewage_capacity==c.UTILITIES.SOURCE_CAP.outfall.y)
	assert(c.place_building(Vector2(1040,105),"house"))
	assert(c.utilities.manual_service[-1]==[true,true,true] and c.utilities.pollution_sites.size()==1)
	assert(c.pollution_visual.get_child_count()==4 and c.effluent_materials.size()==2)
	assert(c.utilities.facility_state[4].discharge>0)
	var stream:MeshInstance3D=c.pollution_visual.get_child(0)
	var stream_uv:PackedVector2Array=stream.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	assert(stream_uv.size()>0 and stream_uv[0].y==0.0 and stream_uv[-1].y==1.0)
	c.update_night_lighting(1.0);assert(c.manual_lit_windows==0)
	assert(c.utilities.air_pollution_at(Vector2(1040,105))>0.0)
	# Verify a real operating upstream outfall contaminates a nearby downstream intake.
	var old_outfall:Dictionary=c.buildings[4].duplicate(true)
	var upstream:Dictionary=c._shore_location(Vector2(terrain.river_x(145)+terrain.river_width(145),145),"outfall")
	c.buildings[4].x=upstream.point.x;c.buildings[4].z=upstream.point.y
	c._calculate_water()
	assert(c.utilities.facility_state[0].get("polluted",false))
	c.buildings[4]=old_outfall;c._calculate_water()
	assert(not c.utilities.facility_state[0].get("polluted",false))
	assert(c.place_building(Vector2(1155,75),"recycling"))
	assert(c.sewage_capacity==c.UTILITIES.SOURCE_CAP.outfall.y+c.UTILITIES.SOURCE_CAP.recycling.y and c.utilities.pollution_sites.is_empty() and c.pollution_visual.get_child_count()==0)
	assert(c.demography.accessible_capacity==12)
	var before_fuel:int=c.funds
	c.economy.last_slot=c.economy.slot(c.demography)-1
	var upkeep:Dictionary=c.economy.budget(c)
	assert(upkeep.fuel>=5 and upkeep.fuel<=35 and upkeep.income==0)
	c._tick_utilities()
	assert(c.funds==before_fuel-int(upkeep.expenses))
	c._tick_utilities();assert(c.funds==before_fuel-int(upkeep.expenses))
	# A household must actually reach its home, not be credited by a timer.
	c.demography.tick(3.1,c.development.plots,false)
	assert(c.demography.total==0 and not c.demography.pending.is_empty())
	c._sync_local_traffic()
	var migration:Dictionary={}
	for car in c.cars:
		if car.has("arrival"):migration=car;break
	assert(not migration.is_empty())
	assert(c.network.gateways.has(int(c.network.edges[migration.edge].a)) and float(migration.distance)==0.0)
	assert(c.parking_slots.has(str(migration.target_slot)))
	var saved_position:Vector3=migration.body.position
	c._rebuild()
	assert(is_instance_valid(migration.body) and migration.body.position==saved_position)
	var trip:Dictionary=migration.trip
	for i in range(2200):
		if float(trip.progress)>=1.0:break
		c.traffic_clock+=0.15;c._advance_traffic(0.15)
	assert(float(trip.progress)>=1.0 and c.demography.total==0)
	assert(migration.has("parked") and c.parking_slots.has(str(migration.current_slot)))
	var bay:Vector2=c.parking_slots[str(migration.current_slot)].point
	assert(Vector2(migration.body.position.x,migration.body.position.z).distance_to(bay)<0.04)
	assert(c.building_access_count>0 and c.access_visual.get_child_count()>0)
	c.demography.tick(0.1,c.development.plots,false)
	assert(c.demography.total>0)
	for i in range(48):c.demography.tick(3.1,c.development.plots)
	# Build tools expose only roadside lots; browsing hides them.
	c.select_tool("house");assert(c.committed_grid.visible and c.committed_lot_count>0)
	c.select_tool("browse");assert(not c.committed_grid.visible)
	c.update_night_lighting(1.0)
	assert(c.city_lights.pools.visible and c.city_lights.pools.get_child_count()>0)
	var pool:Node3D=c.city_lights.pools.get_child(0)
	var light_count:int=c.city_lights.enabled_lamps
	var old_focus:Vector3=camera.focus
	var old_distance:float=camera.distance
	camera.focus=Vector3(-2300,0,2300);camera.distance=3000;camera.update_pose()
	c.update_night_lighting(1.0)
	assert(c.city_lights.pools.get_child(0)==pool and c.city_lights.pools.visible and c.city_lights.enabled_lamps==light_count and c.city_lights.actual_lights.is_empty())
	camera.focus=old_focus;camera.distance=old_distance;camera.update_pose()
	c.update_night_lighting(0.0);assert(not c.city_lights.pools.visible)
	var signal_network=c.NETWORK.new()
	signal_network.rebuild([{"a":[-60,0],"b":[60,0],"kind":"road_small","width":12.0,"bridge":false},{"a":[0,-60],"b":[0,60],"kind":"road_small","width":12.0,"bridge":false}],[{"p":Vector2.ZERO,"width":12.0,"bridge":false}])
	assert(signal_network.signals.size()==1 and signal_network.crosswalks.size()==4)
	var node:int=signal_network.signals.keys()[0]
	var direction:Vector2=signal_network.signals[node].axis
	assert(signal_network.signal_state(node,direction,4.0)==2 and signal_network.signal_state(node,direction,10.0)==1)
	assert(signal_network.signal_state(node,direction,15.0)==0 and signal_network.pedestrian_green(node,29.0))
	assert(not signal_network.green(node,direction,29.0))
	_test_v092_signal_motion(c,signal_network,node,direction)
	for edge in signal_network.parking_frontage(0,Vector2(35,14),false):
		var e:Dictionary=signal_network.edges[edge.edge]
		var dir:Vector2=(signal_network.nodes[e.b]-signal_network.nodes[e.a]).normalized()
		assert(dir.x>0.99)
	assert(not signal_network.parking_frontage(0,Vector2(35,14),false).is_empty())
	# Building selection: drag pans without painting; explicit paint remains available.
	_select_category("building")
	var before_history:int=c.history.size()
	var focus_before:Vector3=camera.focus
	var t:=InputEventScreenTouch.new();t.index=0;t.pressed=true;t.position=Vector2(600,300)
	camera._unhandled_input(t)
	var d:=InputEventScreenDrag.new();d.index=0;d.position=Vector2(730,320)
	camera._unhandled_input(d)
	t.pressed=false;t.position=d.position;camera._unhandled_input(t)
	assert(camera.focus.distance_to(focus_before)>1.0 and c.history.size()==before_history and not c.zone_active)
	_select_category("browse")
	print("CITY_V092_TRAFFIC_LIGHTING_OK")
	print("CITY_V093_FRONTAGE_TRAFFIC_OK")
	c.update_night_lighting(1.0);assert(c.manual_lit_windows>0)
	c.update_night_lighting(0.0)
	var saved_city:Dictionary=c.snapshot()
	assert(save_game());show_menu();load_game();c=construction
	assert(c.buildings.size()==7 and c.demography.total>0 and c.wind_rotors.size()==1)
	assert(c.funds==int(saved_city.funds))
	for i in range(c.buildings.size()):
		var actual:Dictionary=c.buildings[i];var saved:Dictionary=saved_city.buildings[i]
		assert(actual.kind==saved.kind and int(actual.cost)==int(saved.cost))
		assert(Vector2(actual.x,actual.z).distance_to(Vector2(saved.x,saved.z))<0.001)
		assert(absf(float(actual.rotation)-float(saved.rotation))<0.00001)
	_select_category("energy");assert(category_buttons.has("energy") and tool_row.get_child_count()==5)
	for b in tool_row.get_children():assert(b.icon!=null)
	_select_category("water");assert(tool_row.get_child_count()==6)
	for b in tool_row.get_children():assert(b.icon!=null)
	_select_category("road")
	for i in range(5):assert(tool_row.get_child(i).icon!=null)
	_select_category("browse")
	print("CITY_V08_FACILITIES_OK")
	print("CITY_V091_VISUALS_OK")

func _test_v10_civic()->void:
	var c=construction
	var saved_city:Dictionary=c.snapshot()
	# Verify all fourteen models contain real three-dimensional meshes.
	assert(CIVIC_DATA.TYPES.size()==16)
	for id in CIVIC_DATA.TYPES:
		var model:=CIVIC_MODELS.instance_for(id)
		assert(model!=null and model.get_child_count()>=3)
		for child in model.get_children():assert(child.mesh.get_aabb().size.length()>0.1)
		model.free()
	# Add three operating public facilities to a populated city, using the same placement path as the player.
	for id in ["clinic","landfill","cemetery"]:
		var built:=false
		for x in range(890,1240,15):
			if built:break
			for z in [100.0,220.0]:
				var pos:Vector2=c._snap_build_lot(Vector2(x,z),id)
				if c.place_building(pos,id):built=true;break
		assert(built,"Cannot place "+id)
		var index:int=c.buildings.size()-1
		assert(c.civic.facilities.has(index) and c.civic.facilities[index].active,"Service missing utilities: "+id)
		assert(c.BUILD_TYPES[id].cost==CIVIC_DATA.TYPES[id].cost)
		assert(c.slots_by_lot.has("m:%d"%index))
	assert(c.civic.summary.health.capacity>0 and c.civic.summary.health.served>0)
	assert(c.economy.budget(c).services>=15)
	# The initial access road meets a limited-access highway; turning around
	# onto the same road at that junction is illegal. Add a local turnaround street.
	assert(c.place_road(Vector2(1220,160),Vector2(1220,-180),"road_small"))
	var home_id:String=str(c.demography.homes.keys()[0])
	c.demography.death_events[home_id]=2
	# This fixture must create a visibly marked pickup, rather than rely on
	# incidental sub-threshold garbage generated during earlier tests.
	c.civic.garbage_waiting[home_id]=c.civic.GARBAGE_ALERT_THRESHOLD+12
	c.civic.last_day=c.demography.day-1;c.civic.day_tick(c)

	assert(not c.civic.orders.is_empty())
	# Elapsed time alone must not collect the garbage.
	var processed:int=c.civic.garbage_processed
	c.civic.settle_orders(c,c.demography.day*24+int(c.demography.hour)+24)
	assert(c.civic.garbage_processed==processed and c.civic.deaths_processed==0)
	for i in range(c.cars.size()-1,-1,-1):c._retire_car(i)
	for step in range(14000):
		if step%10==0:c.civic.fleet_tick(c)
		c.traffic_clock+=0.1;c._advance_traffic(0.1)
		if c.civic.garbage_processed>processed and c.civic.deaths_processed==2:break
	assert(c.civic.garbage_processed>processed and c.civic.deaths_processed==2,"Service cars did not complete route")
	assert(c.civic.storage.size()==2)
	_test_v18_logistics(c)
	var history:Dictionary=c.civic.snapshot()
	var copy=c.CIVIC.new()
	copy.restore(history,c.demography.day);assert(copy.storage==history.storage and copy.deaths_processed==2)
	# Finite cemetery capacity cannot accept more requests after it fills.
	var full:Dictionary=c.civic.facilities[c.buildings.size()-1]
	c.civic.storage[full.key]=int(full.storage_limit);c.civic.rebuild(c)
	assert(not c.civic.facilities[c.buildings.size()-1].active)
	c.civic.restore(history,c.demography.day);c.civic.rebuild(c)
	# A facility with no power cannot deliver service.
	var index:int=c.buildings.size()-1;var old:Array=c.utilities.manual_service[index].duplicate()
	c.utilities.manual_service[index][2]=false;c.civic.rebuild(c)
	assert(not c.civic.facilities[index].active)
	c.utilities.manual_service[index]=old;c.civic.rebuild(c)
	for category in CIVIC_DATA.GROUPS:
		_select_category(category)
		assert(tool_row.get_child_count()==CIVIC_DATA.choices(category).size())
		for b in tool_row.get_children():assert(b.icon!=null)
	_select_category("browse");show_civic();close_dialog()
	c.restore(saved_city);assert(save_game())
	print("CITY_V10_CIVIC_OK")

func _test_v18_logistics(c)->void:
	var previous:Dictionary=c.civic.snapshot()
	for i in range(c.cars.size()-1,-1,-1):c._retire_car(i)
	c.civic.orders.clear()
	var depot:Dictionary={};var index:=-1;var clinic:=-1
	for i in c.civic.facilities:
		var f:Dictionary=c.civic.facilities[i]
		if f.kind=="landfill":depot=f;index=int(i)
		if f.kind=="clinic":clinic=int(i)
	assert(index>=0 and clinic>=0)
	var home:String=str(c.demography.homes.keys()[0]);var stop:String="m:%d"%clinic
	var base:String="m:%d"%index
	assert(not c.service_slots_by_lot[home].is_empty() and not c.service_slots_by_lot[base].is_empty())
	assert(not c.service_plan(base,home,false).is_empty() and not c.service_plan(home,stop,false).is_empty())
	var before:int=c.civic.garbage_processed
	var first:int=c.civic.order_serial+1;c.civic.order_serial+=2
	c.civic.orders=[{"id":first,"home":home,"facility":depot.key,"kind":"garbage","amount":12,"phase":"outbound","fleet_id":first},{"id":first+1,"home":stop,"facility":depot.key,"kind":"garbage","amount":15,"phase":"queued"}]
	assert(c._dispatch_sample_trip(base,home,"garbage",first))
	var collected_two:=false
	var stopped:Dictionary={};var verified_dwell:=0
	assert(is_equal_approx(c.WASTE_STOP_SECONDS,2.5))
	assert(int(c.civic.waste_dispatch_budget(c).get(depot.key,-1))==1,"An uncommitted truck must not suppress a visible warning")
	for i in range(18000):
		c.traffic_clock+=0.12;c._advance_traffic(0.12)
		for car in c.cars:
			if car.get("service_orders",[]).size()==2:collected_two=true
			if car.get("collecting",false) and car.has("parked"):
				stopped[int(car.service_order)]=float(car.parked)
		for order in c.civic.orders:
			var oid:=int(order.id)
			if order.phase=="returning" and stopped.has(oid):
				assert(float(stopped[oid])>=2.5-0.13 and float(stopped[oid])<=3.0,"Garbage was loaded before the curbside dwell")
				stopped.erase(oid);verified_dwell+=1
		if c.civic.garbage_processed==before+27:break
	assert(collected_two and verified_dwell>=2 and c.civic.garbage_processed==before+27,"Multi-stop waste truck did not deliver both pickups")
	assert(c.civic.orders.is_empty())
	for j in range(c.cars.size()-1,-1,-1):c._retire_car(j)
	c.civic.garbage_waiting.clear();c.civic.orders.clear();c.civic.rebuild(c)
	var capacity:int=c.civic.facilities[index].truck_capacity
	# One vehicle for small total waste, multiple vehicles for multiple loads.
	c.civic.orders=[{"id":900000,"home":home,"facility":depot.key,"kind":"garbage","amount":capacity-1,"phase":"queued"}]
	assert(int(c.civic.waste_dispatch_budget(c).get(depot.key,-1))==1)
	c.civic.orders.append({"id":900001,"home":stop,"facility":depot.key,"kind":"garbage","amount":capacity+2,"phase":"queued"})
	assert(int(c.civic.waste_dispatch_budget(c).get(depot.key,-1))==3)
	c.civic.orders.clear()
	var run:int=c.civic.order_serial+1;c.civic.order_serial+=2
	var baseline:int=c.civic.garbage_processed
	c.civic.orders=[{"id":run,"home":home,"facility":depot.key,"kind":"garbage","amount":capacity-20,"phase":"outbound","fleet_id":run},{"id":run+1,"home":stop,"facility":depot.key,"kind":"garbage","amount":70,"phase":"queued"}]
	c.civic.rebuild(c)
	assert(c._dispatch_sample_trip(base,home,"garbage",run))
	var seen_pickup:=false;var seen_partial:=false
	for j in range(18000):
		c.traffic_clock+=0.12;c._advance_traffic(0.12)
		for car in c.cars:
			if run not in car.get("service_orders",[]):continue
			var load:Dictionary=c.civic.truck_load(car)
			assert(int(load.loaded)<=capacity)
			if car.get("collecting",false) and int(car.service_order)==run:
				seen_pickup=true;assert(int(load.loaded)<=20)
			if int(load.loaded)==capacity:seen_partial=true
		if c.civic.garbage_processed>=baseline+capacity:break
	assert(seen_pickup and seen_partial and c.civic.garbage_processed==baseline+capacity)
	assert(c.civic.waiting_at(stop,"garbage")==50)
	print("CITY_V20_WASTE_OK")
	_test_v201_route_pickup(c,depot,index)
	print("CITY_V201_WASTE_OK")
	_test_v202_waste(c,depot,index,home,stop)
	c.civic.restore(previous,c.demography.day);c.civic.rebuild(c)
	for i in range(c.cars.size()-1,-1,-1):c._retire_car(i)
	# Real transfer facility and recycler must accept and process material on a
	# connected road. Restore the previous test city after the fixture.
	var prior_city:Dictionary=c.snapshot()
	assert(c.place_road(Vector2(1220,-180),Vector2(1220,-460),"road_small"))
	var recovery:=-1;var transfer:=-1
	for item in [["waste_recovery",Vector2(1280,-290)],["waste_transfer",Vector2(1160,-385)]]:
		var built:=false
		for dz in [0.0,25.0,-25.0,50.0]:
			if c.place_building(c._snap_build_lot(item[1]+Vector2(0,dz),item[0]),item[0]):built=true;break
		assert(built)
		if item[0]=="waste_recovery":recovery=c.buildings.size()-1
		else:transfer=c.buildings.size()-1
	for i in range(c.cars.size()-1,-1,-1):c._retire_car(i)
	c.civic.orders.clear();c.civic.garbage_waiting.clear();c.civic.death_waiting.clear()
	var depot_key:String=c.civic.facilities[index].key
	var rkey:String=c.civic.facilities[recovery].key
	var tkey:String=c.civic.facilities[transfer].key
	c.civic.emptying[depot_key]=true;c.civic.storage[depot_key]=0
	c.civic.storage[tkey]=90;c.civic.storage[rkey]=0;c.civic.rebuild(c)
	assert(c.civic.facilities[transfer].active and c.civic.facilities[recovery].active)
	c.civic._transfer_requests(c)
	assert(c.civic.orders.size()==1 and c.civic.orders[0].transfer and c.civic.orders[0].facility==rkey)
	for i in range(18000):
		if i%12==0:c.civic.fleet_tick(c)
		c.traffic_clock+=0.12;c._advance_traffic(0.12)
		if int(c.civic.storage.get(rkey,0))==90:break
	assert(int(c.civic.storage.get(tkey,0))==0 and int(c.civic.storage.get(rkey,0))==90,"Transfer trucks must unload at a processing facility")
	var treated:int=c.civic.waste_treated
	c.civic.generation_slot=c.demography.day*24+int(c.demography.hour)-2
	c.civic.day_tick(c)
	assert(c.civic.waste_treated>treated and int(c.civic.storage.get(rkey,0))<90)
	_test_v19_dispatch(c,index,recovery,depot_key,rkey,home)
	c.restore(prior_city)
	print("CITY_V18_LOGISTICS_OK")

func _test_v202_waste(c,depot:Dictionary,index:int,home:String,stop:String)->void:
	for i in range(c.cars.size()-1,-1,-1):c._retire_car(i)
	c.civic.garbage_waiting.clear();c.civic.death_waiting.clear();c.civic.orders.clear()
	var a:int=c.civic.order_serial+1;c.civic.order_serial+=3
	c.civic.orders=[{"id":a,"home":home,"facility":depot.key,"kind":"garbage","amount":3,"phase":"queued","created":0},{"id":a+1,"home":stop,"facility":depot.key,"kind":"garbage","amount":28,"phase":"queued","created":10}]
	c.civic.rebuild(c);c._refresh_city_alerts()
	assert(not c.civic.needs_collection(home) and c.civic.needs_collection(stop))
	assert(int(c.civic.garbage_waiting.get(home,0))==3 and c.civic.orders.size()==1,"Legacy tiny orders must release capacity without losing garbage")
	var marked:=false
	for warning in c.city_alerts:
		if warning.kind=="garbage":
			assert(warning.id!=home)
			if warning.id==stop:marked=true
	assert(marked)
	assert(int(c.civic.waste_dispatch_budget(c).get(depot.key,0))==1)
	c.civic.fleet_tick(c)
	assert(c.civic.orders[0].phase=="outbound" and c.civic.orders[0].home==stop)
	assert(c.cars.size()==1 and str(c.cars[0].trip_target)==stop)
	assert(not c.civic.pickup_at(c,a+1,home),"Wrong address must not clear the order")
	var before:int=c.civic.garbage_processed
	for j in range(18000):
		c.traffic_clock+=0.12;c._advance_traffic(0.12)
		for car in c.cars:
			assert(str(car.get("trip_target",""))!=home,"Unmarked building must not be a stop")
		if c.civic.garbage_processed==before+28 and c.cars.is_empty():break
	assert(c.civic.garbage_processed==before+28 and c.cars.is_empty())
	assert(c.civic.waiting_at(home,"garbage")==3 and not c.civic.needs_collection(stop))
	c.civic.garbage_waiting[home]=int(c.civic.garbage_waiting.get(home,0))+5;c.civic.refresh_waiting()
	assert(c.civic.needs_collection(home),"Several small batches must combine into one warning")
	assert(not c._dispatch_sample_trip("m:%d"%index,home,"fire"),"No emergency trip without incident")
	var point:=Vector2(c.demography.homes[home].x,c.demography.homes[home].z)
	assert(absf(c._road_y(point,false)-terrain.surface_height_at(point.x,point.y)-0.22)<0.001)
	var verts:=PackedVector3Array();var triangles:=PackedInt32Array()
	c._terrain_triangle(point,point+Vector2(14,0),point+Vector2(0,14),false,{},0.13,verts,triangles)
	assert(verts.size()>3 and triangles.size()==verts.size(),"Junction surface must actually be subdivided")
	for v in verts:assert(absf(v.y-terrain.surface_height_at(v.x,v.z)-0.35)<0.002)
	print("CITY_V202_SERVICE_ROAD_OK")

func _test_v201_route_pickup(c,depot:Dictionary,index:int)->void:
	for i in range(c.cars.size()-1,-1,-1):c._retire_car(i)
	c.civic.orders.clear();c.civic.garbage_waiting.clear();c.civic.rebuild(c)
	var base:="m:%d"%index
	var lots:Array=[]
	for id in c.service_slots_by_lot:
		if str(id)!=base and not c.service_slots_by_lot[id].is_empty():lots.append(str(id))
	var found:Dictionary={}
	# Build a road-route fixture from actual bays. Choose a stop on a forward
	# edge and another legal bay as the final assigned destination.
	for via_id in lots:
		if not found.is_empty():break
		var via_plan:Dictionary=c.service_plan(base,str(via_id),false)
		if via_plan.is_empty():continue
		for target_id in lots:
			if target_id==via_id:continue
			var target_plan:Dictionary=c.service_plan(str(via_id),str(target_id),false)
			if target_plan.is_empty():continue
			var via:Dictionary=c.parking_slots[via_plan.dest];var target:Dictionary=c.parking_slots[target_plan.dest]
			var onward:Dictionary=c.network.parking_commute(int(via.road),via.point,int(target.road),target.point)
			if onward.is_empty() or int(via_plan.plan.route[-1])!=int(onward.route[0]):continue
			var route:Array=via_plan.plan.route.duplicate()
			route.append_array(onward.route.slice(1))
			if route.size()==via_plan.plan.route.size() and float(onward.end)<=float(via_plan.plan.end)+1.0:continue
			var order:int=c.civic.order_serial+1;c.civic.order_serial+=2
			c.civic.orders=[{"id":order,"home":target_id,"facility":depot.key,"kind":"garbage","amount":25,"phase":"outbound","fleet_id":order},{"id":order+1,"home":via_id,"facility":depot.key,"kind":"garbage","amount":15,"phase":"queued"}]
			var leg:int=via_plan.plan.route.size()-1
			var position:=maxi(0,leg-1)
			var fake:Dictionary={"service_orders":[order],"target_slot":target_plan.dest,"route":route,"route_pos":position,"distance":float(via_plan.plan.start) if position==0 else 0.0,"destination":float(onward.end),"velocity":0.0}
			c.civic.refresh_waiting()
			var picked:Dictionary=c.civic.route_pickup(c,fake)
			if not picked.is_empty() and int(picked.id)==order+1:
				found={"id":order,"via":via_id,"target":target_id,"via_plan":via_plan,"target_slot":target_plan.dest,"route":route,"end":onward.end}
				break
	assert(not found.is_empty(),"No legal on-route waste fixture found")
	# Launch the normal vehicle towards the intermediate bay, then set the
	# route to continue to the final bay, just as an outbound collection route.
	assert(c._dispatch_sample_trip(base,str(found.via),"garbage",int(found.id)))
	var car:Dictionary=c.cars[-1]
	assert(str(car.target_slot)==str(found.via_plan.dest))
	c._release_slot(str(car.target_slot),car);car.target_slot=found.target_slot;c._claim_slot(str(found.target_slot),car)
	car.trip_target=found.target;car.route=found.route;car.destination=found.end
	var initial:int=c.civic.garbage_processed;var diverted:=false;var resumed:=false
	var primary:=int(found.id);var via:=primary+1
	for i in range(18000):
		c.traffic_clock+=0.12;c._advance_traffic(0.12)
		for truck in c.cars:
			if primary not in truck.get("service_orders",[]):continue
			if truck.has("waste_resume"):diverted=true;assert(int(truck.service_order)==via)
			elif diverted and int(truck.service_order)==primary:resumed=true
			assert(int(c.civic.truck_load(truck).requested)<=int(c.civic.truck_load(truck).capacity))
		if c.civic.garbage_processed==initial+40:break
	assert(diverted and resumed and c.civic.garbage_processed==initial+40,"Truck must collect the roadside pile and then resume its original order")
	assert(c.civic.orders.is_empty())

func _test_v19_dispatch(c,depot:int,recovery:int,depot_key:String,rkey:String,home:String)->void:
	# Emptying mode must be able to remove the final seven units, even when
	# the regular batching threshold is fifteen.
	for j in range(c.cars.size()-1,-1,-1):c._retire_car(j)
	c.civic.orders.clear();c.civic.storage[depot_key]=7;c.civic.storage[rkey]=0
	c.civic.emptying[depot_key]=true;c.civic.rebuild(c)
	c.civic._transfer_requests(c)
	var order:Dictionary={}
	for o in c.civic.orders:
		if o.get("source_key","")==depot_key:order=o;break
	assert(not order.is_empty() and int(order.amount)==7)
	var oid:=int(order.id)
	var start_records:int=c.civic.last_completed.size()
	for j in range(18000):
		if j%12==0:c.civic.fleet_tick(c)
		c.traffic_clock+=0.12;c._advance_traffic(0.12)
		if int(c.civic.storage.get(depot_key,-1))==0:break
	assert(int(c.civic.storage.get(depot_key,-1))==0,"Final landfill stock never transferred")
	assert(int(c.civic.storage.get(rkey,0))==7)
	assert(c.civic.last_completed.size()>start_records)
	assert(c.civic.last_completed[-1].amount==7)
	assert(not c.civic.failed_dispatch.has(oid))
	c.civic.mark_priority(home,true)
	assert(c.civic._compare_orders({"kind":"garbage","home":home,"created":9,"amount":3},{"kind":"garbage","home":"other","created":1,"amount":99}))
	var snapshot:Dictionary=c.civic.snapshot()
	var copy=c.CIVIC.new()
	copy.restore(snapshot,c.demography.day)
	assert(copy.priority_targets.has(home) and copy.last_completed==snapshot.last_completed)
	# Manual building indices may shift when a road demolishes another site.
	copy.garbage_waiting["m:1"]=4;copy.garbage_waiting["m:2"]=9
	copy.priority_targets["m:2"]=true;copy.waste_fraction["m:2"]=0.7
	copy.orders.append({"id":9999,"home":"m:2","kind":"garbage","phase":"queued","amount":8})
	copy.remap_manual({"m:2":"m:1"})
	assert(copy.garbage_waiting["m:1"]==9 and not copy.garbage_waiting.has("m:2"))
	assert(copy.priority_targets.has("m:1") and copy.waste_fraction["m:1"]==0.7)
	assert(copy.orders[-1].home=="m:1")
	# Exercise the actual view and generated route geometry, not a mock dialog.
	assert(c._dispatch_sample_trip("m:%d"%recovery,home,"garbage"))
	var car:Dictionary=c.cars[-1]
	var details:Dictionary=c.vehicle_details(car)
	assert(details.name=="垃圾清运车" and details.remaining>0)
	var vid:int=car.body.get_instance_id()
	show_vehicle_detail(vid);close_dialog()
	_start_vehicle_follow(vid)
	assert(is_instance_valid(follow_panel) and c.followed_vehicle==vid and is_instance_valid(c.route_visual))
	_stop_vehicle_follow()
	assert(c.followed_vehicle<0)
	show_dispatch_center();close_dialog();show_service_fleets();close_dialog();show_service_history();close_dialog()
	show_vehicle_list();close_dialog();show_road_detail(0);close_dialog()
	assert(c.road_details(0).length>0)
	print("CITY_V19_SERVICE_TRAFFIC_OK")

func _test_v11_growth_touch()->void:
	var c=construction
	var plan=c.development
	var previous:Dictionary=plan.snapshot()
	# V0.18 demand gates new starts; already-started sites still finish.
	# Demand recovery reopens the queue without losing the 98 approved parcels.
	plan.plots={};plan.serial=0
	for j in range(98):
		plan.plots[str(j)]={"kind":"res_low","started":false,"duration":20.0,"order":j,"progress":0.0}
	var no_demand:Dictionary={"res_low":false}
	for j in range(150):
		plan.advance(5.0,no_demand)
		assert(plan.active<=plan.MAX_ACTIVE)
	assert(plan.finished==0 and plan.queued==98 and plan.active==0)
	for j in range(150):
		plan.advance(5.0,{"res_low":true})
		assert(plan.active<=plan.MAX_ACTIVE)
	assert(plan.finished==98 and plan.queued==0 and plan.active==0)
	plan.restore(previous)
	var d=c.demography
	assert(d.total>0 and d.resident_count.values().size()==d.homes.size())
	var total_check:=0
	for id in d.homes:
		total_check+=int(d.resident_count[id])
		assert(int(d.vacancy[id])>=0)
	assert(total_check==d.total and d.sexes.x+d.sexes.y==d.total)
	assert(c.utilities._house_load(0).x==1 and c.utilities._house_load(12).x==12)
	# A rejected reservation frees its unit without adding a phantom resident.
	var old_pending:Array=d.pending.duplicate(true);var old_clock:float=d.tick_clock
	var old_total:int=d.total
	var home_id:String=str(d.homes.keys()[0])
	d.pending=[{"home":home_id,"members":[{"id":-1}],"duration":50.0,"progress":0.0,"wait":46.0,"dispatched":false}]
	d.tick_clock=-1000;d.tick(0.8,c.development.plots,false)
	assert(d.pending.is_empty() and d.total==old_total)
	d.pending=[{"home":home_id,"members":[{"id":-2}],"duration":50.0,"progress":0.5,"last_progress":0.5,"stalled":149.5,"dispatched":true}]
	d.tick(0.8,c.development.plots,false)
	assert(d.pending.size()==1 and float(d.pending[0].stalled)>150.0 and d.total==old_total)
	var gateway:int=c.network.gateways[0]
	var entry:int=c.network.outgoing[gateway][0]
	var exit_route:Array=c.network.exit_from_edge(entry)
	assert(not exit_route.is_empty() and exit_route[0]==entry and c.network.gateways.has(int(c.network.edges[exit_route[-1]].b)))
	for j in range(exit_route.size()-1):assert(c.network.legal_transition(exit_route[j],exit_route[j+1]))
	d.pending=old_pending;d.tick_clock=old_clock;d.arrival_cooldown.clear();d._stats(c.development.plots)
	_select_category("browse")
	var a:=InputEventScreenTouch.new();a.index=0;a.pressed=true;a.position=Vector2(500,280);camera._unhandled_input(a)
	var b:=InputEventScreenTouch.new();b.index=1;b.pressed=true;b.position=Vector2(730,280);camera._unhandled_input(b)
	var pitch_before:float=camera.pitch
	for index in [0,1]:
		var drag:=InputEventScreenDrag.new();drag.index=index;drag.position=Vector2(500 if index==0 else 730,300);camera._unhandled_input(drag)
	assert(camera.multi_mode=="tilt" and camera.pitch>pitch_before and camera.view_mode=="manual")
	var t:=InputEventScreenTouch.new();t.index=2;t.pressed=true;t.position=Vector2(620,380);camera._unhandled_input(t)
	assert(camera.view_mode=="auto")
	camera.cancel_gesture()
	show_population();close_dialog();show_gestures();close_dialog()
	print("CITY_V11_GROWTH_TOUCH_OK")

func _focused_v12_test()->void:
	start_game({}, {}, true)
	_test_v12_infrastructure()
	get_tree().quit()

func _test_v12_infrastructure()->void:
	var c=construction
	var previous:Dictionary=c.snapshot()
	# Isolate destructive testing; restore all pre-existing save data afterward.
	close_dialog();_select_category("browse")
	c.restore({});c.seed_external_roads()
	assert(c.place_road(Vector2(800,-250),Vector2(1100,-250),"road_wide"))
	assert(c.place_road(Vector2(950,-410),Vector2(950,-85),"road_small"))
	_select_category("building")
	var lots:Array=c.zone_cells
	assert(lots.size()>20)
	for i in range(lots.size()):
		for j in range(i+1,lots.size()):
			if Vector2(lots[i].center).distance_to(lots[j].center)<20:
				assert(not c.LOTS.overlaps(lots[i].corners,lots[j].corners))
	_select_category("civic")
	_choose_tool("clinic")
	c.preview_placement(Vector2(2300,2200))
	assert(not c.placement_result.ok and c.placement_visual.get_child_count()>0)
	var initial_funds:int=c.funds
	c.preview_placement(Vector2(840,-220))
	assert(c.placement_result.ok)
	assert(c.funds==initial_funds)
	assert(c.confirm_placement())
	var b:Dictionary=c.buildings[-1]
	var center:=Vector2(b.x,b.z)
	# A surface road through a building has both red and unaffected portions.
	var path:Array[Vector2]=[center-Vector2(0,45),center+Vector2(0,100)]
	var preview:Dictionary=c._validate_road(path,"road_small","surface")
	assert(preview.ok and preview.affected_buildings.size()==1 and preview.cost>0)
	assert(c._conflict_at(center,preview) and not c._conflict_at(path[-1],preview))
	assert(c.buildings.size()==1)
	assert(c.place_road_path(path,"road_small","surface") and c.buildings.is_empty())
	c.undo();assert(c.buildings.size()==1)
	# Underground crossing is a separate grade and doesn't bulldoze a building.
	var tunneled:Array[Vector2]=[Vector2(825,-390),Vector2(825,-100)]
	_select_category("road");c.set_structure("tunnel")
	assert(c.tunnel_overlay.visible)
	assert(c.place_road_path(tunneled,"road_small","tunnel"))
	var tunnel_id:int=c.roads.size()-1
	assert(c.network.component(tunnel_id)!=c.network.component(3))
	assert(c._road_y(Vector2(825,-245),false,c.roads[tunnel_id])<terrain.surface_height_at(825,-245)-8.0)
	var bridged:Array[Vector2]=[Vector2(1050,-390),Vector2(1050,-100)]
	assert(c.place_road_path(bridged,"road_small","bridge"))
	var bridge_id:int=c.roads.size()-1
	assert(c.network.component(bridge_id)!=c.network.component(3))
	assert(c._road_y(Vector2(1050,-245),true,c.roads[bridge_id])>terrain.surface_height_at(1050,-245)+8.0)
	_choose_tool("toll");c.preview_placement(Vector2(1480,-1850))
	assert(c.placement_result.ok and c.confirm_placement() and c.tolls.size()==1)
	var saved:Dictionary=c.snapshot()
	assert(saved.tolls.size()==1 and str(saved.roads[tunnel_id].structure)=="tunnel")
	c.restore(saved);assert(c.tolls.size()==1)
	_select_category("browse")
	camera.distance=1.0;camera.view_mode="manual";camera.update_pose()
	assert(camera.distance<=15.1)
	c.restore(previous);_select_category("browse")
	print("CITY_V12_INFRASTRUCTURE_OK")

func _focused_v14_test()->void:
	start_game({}, {}, true)
	_test_v14_utilities()
	get_tree().quit()

func _test_v14_utilities()->void:
	var c=construction
	var net=c.NETWORK.new()
	var u=c.UTILITIES.new()
	var roads:Array=[{"a":[0,0],"b":[1000,0],"kind":"road_small","width":12.0,"bridge":false},{"a":[0,500],"b":[1000,500],"kind":"road_small","width":12.0,"bridge":false}]
	net.rebuild(roads,[])
	var b:Array=[{"kind":"intake","x":80,"z":30,"radius":10},{"kind":"diesel","x":180,"z":30,"radius":10},{"kind":"recycling","x":280,"z":30,"radius":10},{"kind":"house","x":380,"z":30,"radius":10},{"kind":"shop","x":480,"z":30,"radius":10},{"kind":"house","x":380,"z":530,"radius":10}]
	u.rebuild(net,roads,[],b,{},c.BUILD_TYPES,1,8.0,true,{"m:3":12},{"m:4":8})
	assert(u.recycled_water>0 and u.recycled_water<=floori(u.wastewater_treated*0.72))
	assert(u.capacity.x==c.UTILITIES.SOURCE_CAP.intake.x+u.recycled_water and u.pollution_sites.is_empty())
	assert(u.manual_service[3]==[true,true,true] and u.manual_service[5]==[false,false,false])
	assert(u.requested==u.used+u.shortage and u.used.x<=u.capacity.x and u.used.y<=u.capacity.y and u.used.z<=u.capacity.z)
	var busy:Vector3i=u.manual_demand[4]
	u.rebuild(net,roads,[],b,{},c.BUILD_TYPES,1,8.0,true,{"m:3":12})
	assert(u.manual_demand[4].x<busy.x)
	u.rebuild(net,roads,[],b,{},c.BUILD_TYPES,1,8.0,true,{"m:3":4000})
	assert(u.shortage.x>0 and u.shortage.y>0 and u.road_pressure[0][0]==1 and u.road_pressure[0][1]==1)
	var no_intake:=b.duplicate();no_intake.remove_at(0)
	u.rebuild(net,roads,[],no_intake,{},c.BUILD_TYPES)
	assert(u.recycled_water==0 and u.capacity.x==0 and u.wastewater_collected==0)
	var overlay=preload("res://scripts/utility_alerts.gd")
	var samples:Array=[{"point":Vector3(10,10,10),"mask":3},{"point":Vector3(15,10,12),"mask":5},{"point":Vector3(500,10,10),"mask":4}]
	assert(overlay.clusters(samples,100.0).size()==3)
	var districts:Array=overlay.clusters(samples,1000.0)
	assert(districts.size()==2 and districts[0].counts==Vector3i(2,1,1) and districts[0].mask==7)
	var old:Dictionary=c.snapshot()
	c.restore({});c.seed_external_roads()
	assert(c.place_building(Vector2(1040,105),"house"))
	assert(c.utility_alert_counts==Vector3i.ONE and c.utility_alert_records[0].mask==7)
	assert(c.place_road(Vector2(1000,160),Vector2(1000,-100),"road_small"))
	assert(c.signal_heads.size()>=3)
	for head in c.signal_heads:
		var dir:Vector2=head.dir
		var pos:Vector3=head.amber.global_position
		var offset:=Vector2(pos.x,pos.z)-Vector2(c.network.nodes[head.node])
		var n:=Vector2(-dir.y,dir.x)
		assert(offset.dot(n)<0 and offset.dot(n)>-float(c.roads[head.road].width)*0.5)
		var lens:Vector3=head.red.global_transform.basis.y
		assert(Vector2(lens.x,lens.z).normalized().dot(dir)>0.99)
		assert(int(head.red.visible)+int(head.amber.visible)+int(head.green.visible)==1)
	show_utility_report();close_dialog()
	c.restore(old)
	print("CITY_V14_UTILITIES_OK")

func _focused_v13_test()->void:
	_test_v08_facilities()
	_test_v13_society()
	get_tree().quit()

func _test_v13_society()->void:
	var c=construction;var old:Dictionary=c.snapshot()
	assert(c.demography.total>0)
	# Extend the developed street with real industrial and commercial parcels.
	assert(c.place_road(Vector2(1220,160),Vector2(1220,-180),"road_small"))
	for item in [["factory",Vector2(1270,-105)],["shop",Vector2(1170,-20)],["primary",Vector2(1170,-125)],["clinic",Vector2(1270,25)]]:
		var ok:=false
		for delta in [0.0,20.0,-20.0,40.0,-40.0]:
			var position:Vector2=c._snap_build_lot(item[1]+Vector2(0,delta),item[0])
			if c.place_building(position,item[0]):ok=true;break
		assert(ok,"V13 fixture "+str(item[0]))
	var d=c.demography;var s=c.society
	var homes:Array=d.homes.keys()
	var h:Dictionary=d.households.values()[0]
	var members:Array=h.members
	# Existing adults, plus a school-aged child; no phantom population added by market.
	while members.size()<5:members.append(d._person(30.0,0))
	members[0].age=10.0;members[0].education=0
	d._stats(c.development.plots);c._calculate_water()
	var keys:Dictionary={}
	for id in d.workplaces:
		var j:Dictionary=d.workplaces[id]
		if j.kind in ["factory","shop","primary","clinic"]:keys[j.kind]=id
	assert(keys.size()==4)
	for i in range(1,5):
		var type:String=["factory","shop","primary","clinic"][i-1]
		members[i].job=keys[type];members[i].age=30.0
	d._stats(c.development.plots);s.reconcile(c)
	var people:int=d.total
	assert(s.staff[keys.factory]>0 and s.staff[keys.shop]>0)
	assert(not str(members[0].name).is_empty())
	# Initial raw/material orders use a legal route; settlement cannot duplicate them.
	var start:int=s._now(c)
	s.last_hour=start-1;s.tick(c)
	assert(not s.shipments.is_empty())
	var first:Dictionary=s.snapshot();s.tick(c);assert(s.snapshot()==first)
	for hstep in range(1,12):
		var slot:int=start+hstep;d.day=int(slot/24);d.hour=float(slot%24)
		s.tick(c)
	assert(int(s.totals.get("import",0))>0 and int(s.totals.get("produced",0))>0 and int(s.totals.get("sold",0))>0 and int(s.totals.get("local",0))>0)
	assert(d.total==people)
	for firm in s.companies.values():assert(int(firm.goods)>=0 and int(firm.raw)>=0 and int(firm.cash)>=0)
	s._daily(c,s._now(c));assert(not str(members[0].school).is_empty())
	# Isolate this fixture from randomly generated daily events. The real
	# clinic has only one crew, so unrelated patients must not occupy it.
	for i in range(c.cars.size()-1,-1,-1):c._retire_car(i)
	s.incidents.clear()
	members[0].sick=1
	s.incidents.append({"kind":"health","person":int(members[0].id),"due":s._now(c)+24,"arrival":-1,"facility":""})
	var handled:int=s.event_counts.health
	var emergency:Dictionary={}
	var emergency_id:=-1
	for step in range(10000):
		if step%40==0:s._incidents(c,s._now(c))
		if emergency.is_empty():
			for car in c.cars:
				if car.get("vehicle_type","")=="health" and car.has("incident_id"):
					emergency=car;emergency_id=int(car.incident_id);break
			if not emergency.is_empty():
				assert(str(emergency.trip_target)==str(h.home))
				assert(not s.vehicle_arrived(c,emergency_id,"invalid:lot"))
				assert(int(s.event_counts.health)==handled and int(members[0].sick)==1)
				s._incidents(c,s._now(c))
				var duplicates:=0
				for car in c.cars:
					if int(car.get("incident_id",-1))==emergency_id:duplicates+=1
				assert(duplicates==1)
		c.traffic_clock+=0.1;c._advance_traffic(0.1)
		if int(s.event_counts.health)>handled and int(members[0].sick)==0:break
	assert(not emergency.is_empty() and int(s.event_counts.health)>handled and int(members[0].sick)==0,"Ambulance did not reach designated resident")
	var returned:=false
	for step in range(10000):
		c.traffic_clock+=0.1;c._advance_traffic(0.1)
		if emergency not in c.cars:returned=true;break
	assert(returned,"Emergency vehicle must return to its own depot")
	# Exercise both other emergency classes on the same proven staffed
	# facility/road fixture. The production catalog maps each class to its
	# own facility, but their actual dispatch/arrival/return code is shared.
	var clinic_index:=int(str(keys.clinic).substr(2))
	var clinic_service:String=c.civic.facilities[clinic_index].service
	for kind in ["fire","security"]:
		c.civic.facilities[clinic_index].service=kind
		s.incidents=[{"kind":kind,"home_key":s._key(d.homes[h.home]),"due":s._now(c)+24,"arrival":-1,"facility":""}]
		var count:int=s.event_counts[kind];var assigned:Dictionary={}
		for step in range(10000):
			if step%40==0:s._incidents(c,s._now(c))
			for car in c.cars:
				if car.get("vehicle_type","")==kind and car.has("incident_id"):
					assigned=car
					assert(str(car.trip_target)==str(h.home) and str(car.service_origin)==str(keys.clinic))
			c.traffic_clock+=0.1;c._advance_traffic(0.1)
			if int(s.event_counts[kind])>count and not assigned.is_empty() and assigned not in c.cars:break
		assert(int(s.event_counts[kind])==count+1 and not assigned.is_empty() and assigned not in c.cars,"Emergency trip did not process and return: "+kind)
	c.civic.facilities[clinic_index].service=clinic_service
	print("CITY_V202_EMERGENCY_OK")
	var saved:Dictionary=c.snapshot()
	c.restore(saved)
	assert(c.demography.total==people and c.society.last_hour==int(saved.society.last_hour))
	assert(c.society.shipments==saved.society.shipments and c.society.totals==saved.society.totals)
	show_society();show_citizens();show_businesses();close_dialog()
	# New industry sectors persist and the extraction stock is independently tracked.
	var factory_key:String=s._key(d.workplaces[keys.factory])
	assert(s.set_industry_sector(factory_key,"warehouse"))
	assert(s.industry_info(c,factory_key).sector=="warehouse")
	var industry_save:Dictionary=s.snapshot()
	var industry_copy=preload("res://scripts/society.gd").new();industry_copy.restore(industry_save)
	assert(industry_copy.companies[factory_key].sector=="warehouse")
	assert(s.set_industry_sector(factory_key,"manufacturing"))
	var point:=Vector2(500,500)
	var forest:int=c.urban.industry_remaining(point,"forestry")
	var taken:int=c.urban.extract_industry(point,"forestry",10)
	assert(c.urban.industry_remaining(point,"forestry")==forest-taken)
	for dirs in [[Vector2.RIGHT,Vector2.UP,Vector2.LEFT,Vector2.DOWN],[Vector2.RIGHT,Vector2.UP,Vector2.LEFT],[Vector2.RIGHT,Vector2( -0.5,0.866),Vector2(-0.5,-0.866)]]:
		var arms:Array=[]
		for dir in dirs:arms.append({"dir":dir,"width":12.0,"highway":false})
		var poly:PackedVector2Array=c.ROAD_GEOMETRY.junction_outline(Vector2.ZERO,arms,10.0,true)
		assert(poly.size()>=6 and not Geometry2D.triangulate_polygon(poly).is_empty())
	var target_id:String=str(d.homes.keys()[0]);var home:Dictionary=d.homes[target_id]
	var p:=Vector3(home.x,terrain.surface_height_at(home.x,home.z)+100,home.z)
	assert(c.pick_building(p,Vector3.DOWN)==target_id)
	show_industry();close_dialog()
	print("CITY_V20_SYSTEMS_OK")
	c.restore(old);assert(save_game())
	print("CITY_V13_SOCIAL_OK")

func _test_v092_signal_motion(c,net,node:int,axis:Vector2)->void:
	# Isolated controlled intersection: stop before stripe, wait for crossing,
	# then turn with continuous positions. Keep the actual saved city intact.
	var old_net=c.network;var old_roads:Array=c.roads;var old_cars:Array=c.cars
	var old_owner:Dictionary=c.junction_owner;var old_agents:Dictionary=c.people.agents
	var old_clock:float=c.traffic_clock;var old_finished:int=c.commuters_finished
	c.network=net;c.roads=net.roads;c.cars=[];c.junction_owner={};c.people.agents={}
	var incoming:=-1;var outgoing:=-1
	for i in range(net.edges.size()):
		var edge:Dictionary=net.edges[i];var d:Vector2=c._direction(i)
		if int(edge.b)==node and absf(d.dot(axis))>0.9:incoming=i
		if int(edge.a)==node and absf(d.dot(axis))<0.1:outgoing=i
	assert(incoming>=0 and outgoing>=0)
	var edge:Dictionary=net.edges[incoming]
	var stop:float=float(edge.length)-net.stop_distance(node)
	c._new_car(incoming,stop-8.0,[incoming,outgoing],0,true)
	var motor:Dictionary=c.cars[0];motor.commute=-80;motor.destination=float(net.edges[outgoing].length)-8.0
	c.traffic_clock=15.0
	for i in range(100):c._advance_traffic(0.1)
	assert(int(motor.edge)==incoming and float(motor.distance)<=stop+0.02 and float(motor.distance)>=stop-0.5)
	# Even a green light is not enough while an actual pedestrian is crossing.
	c.people.agents={"test":{"crossing":true,"route":{"node":node}}}
	c.traffic_clock=4.0
	for i in range(20):c._advance_traffic(0.1)
	assert(float(motor.distance)<=stop+0.02)
	c.people.agents={}
	var turned:=false
	var previous:Vector3=motor.body.position
	for i in range(130):
		c._advance_traffic(0.1)
		if not is_instance_valid(motor.body):break
		var p:Vector3=motor.body.position
		assert(Vector2(previous.x,previous.z).distance_to(Vector2(p.x,p.z))<1.8)
		previous=p
		if int(motor.edge)==outgoing:turned=true
		if turned:break
	assert(turned)
	for i in range(c.cars.size()-1,-1,-1):c._retire_car(i)
	c.network=old_net;c.roads=old_roads;c.cars=old_cars;c.junction_owner=old_owner
	c.people.agents=old_agents;c.traffic_clock=old_clock;c.commuters_finished=old_finished

func _verify_tool_images(ids:Array)->void:
	for id in ids:
		var texture:Texture2D=tool_previews.texture_for(id)
		var img:=texture.get_image()
		assert(not img.is_empty())
		var covered:=0
		for y in range(0,img.get_height(),4):
			for x in range(0,img.get_width(),4):
				if img.get_pixel(x,y).a>0.4:covered+=1
		assert(covered>12)
	print("CITY_TOOL_MODELS_RENDERED ",ids)

func _preview() -> void:
	await get_tree().create_timer(2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-menu.png")
	start_game({}, {}, true)
	construction.funds=500000
	var curve:Array[Vector2]=construction.ROAD_GEOMETRY.quadratic(Vector2(1000,500),Vector2(1350,500),Vector2(1350,850))
	construction.place_road_path(curve,"road_small")
	var curve_road:int=construction.roads.size()-1
	_select_category("building");construction.select_tool("res_low");construction.set_zone_mode("fill")
	for side in [-1,1]:
		for cell in construction.zone_cells:
			if cell.road==curve_road and cell.side==side and cell.row==0:
				construction.zone_pointer_down(cell.center);construction.zone_pointer_up(cell.center);break
	for i in range(80):
		if construction.development.queued+construction.development.active==0:break
		construction.advance_development(60.0)
	_select_category("browse")
	preferences.quality=2;_apply_quality()
	construction.demography.hour=13.0;_update_sky()
	camera.focus=Vector3(1255,0,625);camera.distance=490;camera.view_mode="manual";camera.pitch=deg_to_rad(67);camera.update_pose()
	await get_tree().create_timer(2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-v17-curved-neighbourhood.png")
	camera.focus=Vector3(1290,0,646);camera.distance=125;camera.pitch=deg_to_rad(43);camera.update_pose()
	await get_tree().create_timer(2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-v17-residential-close.png")
	preferences.quality=1;_apply_quality()

	start_game({})
	await get_tree().create_timer(2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-map.png")
	camera.focus=Vector3(terrain.river_x(0)+95,0,0);camera.distance=450;camera.update_pose()
	await get_tree().create_timer(2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-river.png")
	var group:Dictionary=terrain.tree_groups[terrain.tree_groups.size()/2]
	var tr:Transform3D=group.transforms[0]
	camera.focus=tr.origin;camera.distance=100;camera.update_pose()
	await get_tree().create_timer(2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-trees.png")
	construction.place_road(Vector2(650,-100),Vector2(1000,-100),"road_small")
	construction.place_road(Vector2(1000,-100),Vector2(1000,130),"road_wide")
	construction.place_road_path(construction.ROAD_GEOMETRY.quadratic(Vector2(650,-100),Vector2(470,-100),Vector2(510,100)),"road_small")
	construction.place_road(Vector2(900,-260),Vector2(900,100),"road_small")
	construction.place_building(Vector2(800,-65),"house")
	construction.place_building(Vector2(888,-64),"shop")
	var pump:=Vector2(terrain.river_x(0)+terrain.river_width(0)+65,0)
	construction.place_building(pump,"pump")
	construction.place_pipe(pump,Vector2(800,-65))
	camera.focus=Vector3(800,0,-55);camera.distance=590;camera.update_pose()
	_select_category("road")
	construction.road_pointer_down(Vector2(1000,130))
	construction.road_pointer_move(Vector2(700,130))
	construction.road_pointer_up(Vector2(700,130))
	await get_tree().create_timer(2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-build.png")
	_select_category("browse")
	camera.focus=Vector3(820,0,-65);camera.distance=125;camera.update_pose()
	await get_tree().create_timer(2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-building-close.png")
	# Paint two different density zones, render the colored grid and built city.
	_select_category("building")
	construction.set_zone_mode("fill")
	var target:Dictionary={}
	for cell in construction.zone_cells:
		if int(cell.road)==0 and int(cell.side)==-1:target=cell;break
	if not target.is_empty():
		construction.zone_pointer_down(target.center);construction.zone_pointer_up(target.center)
	construction.select_tool("res_high")
	for cell in construction.zone_cells:
		if int(cell.road)==1 and int(cell.side)==1:
			construction.zone_pointer_down(cell.center);construction.zone_pointer_up(cell.center);break
	construction.select_tool("com_low")
	for cell in construction.zone_cells:
		if int(cell.road)==0 and int(cell.side)==1 and int(cell.row)==0:
			construction.zone_pointer_down(cell.center);construction.zone_pointer_up(cell.center);break
	construction.select_tool("com_high")
	for cell in construction.zone_cells:
		if int(cell.road)==3 and int(cell.side)==-1 and int(cell.row)==0:
			construction.zone_pointer_down(cell.center);construction.zone_pointer_up(cell.center);break
	camera.focus=Vector3(830,0,-25);camera.distance=520;camera.view_mode="auto";camera.update_pose()
	await get_tree().create_timer(2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-zoning.png")
	_select_category("browse")
	camera.distance=420;camera.update_pose()
	construction.advance_development(0.55)
	construction.advance_development(12.0)
	await get_tree().create_timer(2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-construction.png")
	for i in range(20):construction.advance_development(55.0)
	await get_tree().create_timer(2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-zoned-city.png")
	camera.focus=Vector3(840,0,-127);camera.distance=105;camera.update_pose()
	await get_tree().create_timer(2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-models-close.png")
	camera.focus=Vector3(830,0,-25);camera.distance=420;camera.update_pose()
	_select_category("water")
	await get_tree().create_timer(2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-utilities.png")
	start_game({}, {}, true)
	camera.focus=Vector3(850,0,0);camera.distance=7750;camera.update_pose()
	await get_tree().create_timer(2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-highway.png")
	var shore_x:float=terrain.river_x(160)+terrain.river_width(160)+110
	construction.place_road(Vector2(850,160),Vector2(shore_x,160),"road_small")
	construction.place_building(Vector2(terrain.river_x(160)+terrain.river_width(160)+65,160),"pump")
	construction.place_building(Vector2(1050,215),"power")
	construction.place_building(Vector2(1150,215),"sewage")
	_select_category("building")
	construction.set_zone_mode("fill")
	for cell in construction.zone_cells:
		if int(cell.road)==2 and int(cell.side)==1 and int(cell.row)==0:
			construction.zone_pointer_down(cell.center);construction.zone_pointer_up(cell.center);break
	for i in range(12):construction.advance_development(55.0)
	for i in range(44):construction.demography.tick(3.1,construction.development.plots)
	_select_category("browse")
	construction.demography.hour=10.0;_update_sky()
	var near_person:=Vector2(1030,156)
	if not construction.demography.households.is_empty():
		var family:Dictionary=construction.demography.households.values()[0]
		var home:Dictionary=construction.demography.homes[family.home]
		var walk:Dictionary=construction.people._route(home,construction.network)
		if not walk.is_empty():near_person=Vector2(walk.a).lerp(walk.b,0.5)
	camera.focus=Vector3(near_person.x,0,near_person.y);camera.view_mode="street";camera.distance=36;camera.yaw=0;camera.update_pose()
	await get_tree().create_timer(2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-citizens.png")
	show_population()
	await get_tree().create_timer(1).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-population.png")
	close_dialog()
	construction.demography.hour=18.3;_update_sky()
	await get_tree().create_timer(2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-sunset.png")
	start_game({}, {}, true)
	var x:float=terrain.river_x(160)+terrain.river_width(160)+60.0
	var x2:float=terrain.river_x(310)+terrain.river_width(310)+60.0
	construction.place_road(Vector2(850,160),Vector2(x,160),"road_small")
	construction.place_road(Vector2(x,160),Vector2(x2,310),"road_small")
	assert(construction.place_building(Vector2(x,160),"intake"))
	assert(construction.place_building(Vector2(1030,220),"wind"))
	assert(construction.place_building(Vector2(1150,220),"diesel"))
	assert(construction.place_building(Vector2(980,100),"water_house"))
	assert(construction.place_building(Vector2(x2,310),"outfall"))
	assert(construction.place_building(Vector2(1040,105),"house"))
	construction.demography.hour=13.0;_update_sky()
	var discharge:Dictionary=construction.buildings[4]
	camera.view_mode="auto";camera.focus=Vector3(discharge.x,0,discharge.z+12);camera.distance=103;camera.yaw=-1.65;camera.update_pose()
	_select_category("browse")
	await get_tree().create_timer(2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-v091-outfall-flow.png")
	camera.focus=Vector3(discharge.x,0,discharge.z+60);camera.distance=250;camera.update_pose()
	await get_tree().create_timer(1).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-v091-plume.png")
	for i in range(48):construction.demography.tick(3.1,construction.development.plots)
	construction.demography.hour=20.3;_update_sky()
	camera.focus=Vector3(1040,0,145);camera.distance=125;camera.yaw=0.15;camera.update_pose()
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-v091-night.png")
	assert(construction.place_building(Vector2(1155,75),"recycling"))
	construction.demography.hour=11.0;_update_sky()
	camera.view_mode="auto";camera.focus=Vector3(1060,0,152);camera.distance=260;camera.yaw=0.2;camera.update_pose()
	_select_category("energy")
	await get_tree().create_timer(2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-v08-energy.png")
	_verify_tool_images(["utility_view","wind","diesel","coal","power_line"])
	get_viewport().get_texture().get_image().save_png("/tmp/city-v091-energy-tools.png")
	_select_category("water")
	var loc:Dictionary=construction.buildings[0];camera.focus=Vector3(loc.x,0,loc.z);camera.distance=80;camera.yaw=-1.65;camera.update_pose()
	await get_tree().create_timer(2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-v08-intake.png")
	_verify_tool_images(["intake","water_house","outfall","recycling","water_tower"])
	get_viewport().get_texture().get_image().save_png("/tmp/city-v091-water-tools.png")
	loc=construction.buildings[4];camera.focus=Vector3(loc.x,0,loc.z);camera.distance=85;camera.update_pose()
	await get_tree().create_timer(2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-v08-outfall.png")
	loc=construction.buildings[6];camera.focus=Vector3(loc.x,0,loc.z);camera.distance=115;camera.yaw=0.4;camera.update_pose()
	await get_tree().create_timer(2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-v08-recycling.png")
	_select_category("road")
	camera.focus=Vector3(1060,0,152);camera.distance=260;camera.yaw=0.2;camera.update_pose()
	await get_tree().create_timer(1).timeout
	_verify_tool_images(["road_one","road_small","road_wide","highway_2","highway_4"])
	get_viewport().get_texture().get_image().save_png("/tmp/city-v091-road-tools.png")
	for category in CIVIC_DATA.GROUPS:
		_select_category(category)
		await get_tree().create_timer(1.4).timeout
		var ids:Array=[]
		for choice in CIVIC_DATA.choices(category):ids.append(choice[0])
		_verify_tool_images(ids)
		get_viewport().get_texture().get_image().save_png("/tmp/city-v10-"+category+".png")
	_select_category("browse")
	show_civic()
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-v10-services.png")
	close_dialog()
	show_finance()
	await get_tree().create_timer(1).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-v09-finance.png")
	close_dialog()
	show_society()
	await get_tree().create_timer(0.7).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-v13-society.png")
	show_citizens()
	await get_tree().create_timer(0.7).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-v13-citizens.png")
	close_dialog();start_game({}, {}, true)
	construction.place_building(Vector2(1040,105),"house")
	construction.place_building(Vector2(1135,105),"house")
	camera.focus=Vector3(1090,0,135);camera.distance=140;camera.update_pose()
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-v14-alert-close.png")
	camera.distance=1000;camera.update_pose()
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-v14-alert-district.png")
	show_utility_report()
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-v14-grid.png")
	close_dialog();start_game({}, {}, true)
	construction.funds=500000
	assert(construction.place_road(Vector2(1000,160),Vector2(1000,-100),"road_small"))
	assert(construction.place_road(Vector2(1000,-100),Vector2(1200,-100),"road_small"))
	assert(construction.place_road(Vector2(1200,-100),Vector2(1200,160),"road_small"))
	for kind in ["bus","rail","metro"]:
		construction.urban.add_stop(construction,Vector2(990,50),kind)
		construction.urban.add_stop(construction,Vector2(1210,0),kind)
		assert(construction.urban.confirm_line(construction).contains("建设成功"))
	_select_category("transit")
	camera.focus=Vector3(1100,0,35);camera.distance=460;camera.update_pose()
	construction.demography.hour=13.0;_update_sky()
	await get_tree().create_timer(1.2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-v15-transit.png")
	show_transit()
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-v15-lines.png")
	close_dialog();construction.urban.create_district();construction.urban.paint_district(Vector2(1000,50))
	show_management()
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-v15-management.png")
	show_stats()
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/city-v15-stats.png")
	get_tree().quit()

func show_transit()->void:
	var u=construction.urban
	var col:=_new_dialog(810,605)
	col.add_child(_label("公共交通管理",29))
	col.add_child(_label("累计乘车 %d 人次 · 完成失败 %d · 本小时票款 %d"%[u.total_rides,u.failed_rides,u.income_hour],18))
	var mode:Dictionary=u.mobility
	col.add_child(_label("步行 %d · 驾车 %d · 公交 %d · 地铁 %d · 铁路 %d · 出租 %d · 无法出行 %d"%[mode.get("walk",0),mode.get("car",0),mode.get("bus",0),mode.get("metro",0),mode.get("rail",0),mode.get("taxi",0),mode.get("unserved",0)],16))
	var list:=_social_scroll(col)
	for id in u.lines:
		var line:Dictionary=u.lines[id]
		var row:=HBoxContainer.new()
		var label:=_label("%s · %d站 · %.0f米 · %s · 乘客 %d"%[line.name,line.stops.size(),line.length,"运行" if line.active else "断开",line.riders],17)
		label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(label)
		row.add_child(_button("班次 %d×"%line.frequency,func():line.frequency=1+int(line.frequency)%3;save_game(true);show_transit()))
		row.add_child(_button("删除",func():u.remove_line(construction,id);construction._calculate_water();save_game(true);show_transit()))
		list.add_child(row)
	if u.lines.is_empty():list.add_child(_label("尚未建设线路，请在道路旁依次设置至少两个站点。",18))
	col.add_child(_button("出租车服务：启用" if u.taxi_enabled else "出租车服务：停用",func():u.taxi_enabled=not u.taxi_enabled;save_game(true);show_transit()))
	col.add_child(_button("返回线路建设",func():close_dialog();_select_category("transit")))

func show_management()->void:
	var u=construction.urban
	var col:=_new_dialog(790,630)
	col.add_child(_label("行政区与城市政策",29))
	col.add_child(_label("国库 %d · 贷款余额 %d · 已偿还 %d · 利息 %d"%[construction.funds,u.loan_balance,u.loan_paid,u.loan_interest],18))
	var finance:=HBoxContainer.new()
	finance.add_child(_button("借款 20000",func():u.borrow(construction,20000);save_game(true);show_management()))
	finance.add_child(_button("偿还 10000",func():u.repay(construction,10000);save_game(true);show_management()))
	finance.add_child(_button("新建行政区",func():u.create_district();save_game(true);show_management()))
	col.add_child(finance)
	var list:=_social_scroll(col)
	var chooser:=OptionButton.new()
	var ids:Array=u.districts.keys()
	for id in ids:chooser.add_item(str(u.districts[id].name))
	if not ids.is_empty():
		if not ids.has(u.selected_district):u.selected_district=ids[0]
		chooser.select(ids.find(u.selected_district))
		chooser.item_selected.connect(func(i:int):u.selected_district=ids[i];show_management())
		list.add_child(chooser)
		var id:String=u.selected_district
		var name_edit:=LineEdit.new();name_edit.text=str(u.districts[id].name);name_edit.max_length=18
		name_edit.text_submitted.connect(func(value:String):
			if not value.strip_edges().is_empty():u.districts[id].name=value.strip_edges();save_game(true))
		list.add_child(name_edit)
		u.collect_stats(construction)
		var stat:Dictionary=u.district_stats.get(id,{})
		list.add_child(_label("居民 %d · 就业岗位 %d · 住宅容量 %d · 垃圾积压 %d"%[stat.get("population",0),stat.get("jobs",0),stat.get("homes",0),stat.get("garbage",0)],18))
		for pair in [["free_transit","免费公共交通"],["green","绿色社区"],["low_tax","低税政策"],["education","教育扶持"]]:
			var policy:String=pair[0]
			var toggle:=CheckButton.new();toggle.text=pair[1];toggle.button_pressed=bool(u.districts[id].policies.get(policy,false))
			toggle.toggled.connect(func(v:bool):u.set_policy(id,policy,v);construction._calculate_water();save_game(true))
			list.add_child(toggle)
	else:list.add_child(_label("先创建行政区，然后点击地图划分范围。",18))
	col.add_child(_button("划分行政区",func():close_dialog();_select_category("planning")))
	col.add_child(_button("完成",func():save_game(true);close_dialog()))

func show_city_dashboard()->void:
	var col:=_new_dialog(620,540)
	col.add_child(_label("城市管理",30))
	for pair in [["人口与家庭",show_population],["财政与电力交易",show_finance],["公共服务",show_civic],["服务调度中心",show_dispatch_center],["车辆与交通",show_vehicle_list],["社会与企业",show_society],["工业与物流",show_industry],["建设需求",show_demands],["城市统计",show_stats],["城市管网",show_utility_report]]:
		col.add_child(_button(pair[0],pair[1]))
	col.add_child(_button("返回游戏",close_dialog))

func show_layers()->void:
	var col:=_new_dialog(740,610)
	col.add_child(_label("城市数据可视化",29))
	var list:=_social_scroll(col)
	var grid:=GridContainer.new();grid.columns=3;grid.add_theme_constant_override("h_separation",7);grid.add_theme_constant_override("v_separation",7);list.add_child(grid)
	for pair in LAYERS:
		var id:String=pair[0]
		var b:=_button(pair[1],func():
			close_dialog();_select_category("browse");construction.urban.selected_layer=id;construction._set_status("信息图层 · "+str(pair[1])))
		b.custom_minimum_size=Vector2(208,47);b.toggle_mode=true;b.set_pressed_no_signal(construction.urban.selected_layer==id);grid.add_child(b)
	col.add_child(_label("红色：缺口、积压或拥堵 · 绿色：正常 / 高覆盖",17))
	col.add_child(_button("关闭",close_dialog))

func show_demands()->void:
	var d=construction.demography
	var col:=_new_dialog(720,600)
	col.add_child(_label("城市建设需求",30))
	for i in range(6):
		var key:String=["res_low","res_high","com_low","com_high","ind_low","office"][i]
		var row:=HBoxContainer.new();col.add_child(row)
		var name_label:=_label(["低密住宅","高密住宅","低密商业","高密商业","工业","办公"][i],20);name_label.custom_minimum_size.x=120;row.add_child(name_label)
		var bar:=ProgressBar.new();bar.max_value=100;bar.value=d.zone_demand[key];bar.custom_minimum_size=Vector2(300,26);bar.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var fill:=StyleBoxFlat.new();fill.bg_color=construction.ZONE_TYPES[key];bar.add_theme_stylebox_override("fill",fill);row.add_child(bar)
	var f:Dictionary=d.demand_factors
	col.add_child(_label("当前空余住宅 %d 人 · 空余岗位 %d · 失业率 %d%%"%[d.housing_available(),int(f.get("jobs_open",0)),roundi(float(f.get("unemployment",0.0))*100)],18))
	col.add_child(_label("消费支付能力 %d%% · 商店可达缺口 %d%% · 缺货 %d%%"%[roundi(float(f.get("affordability",1.0))*100),roundi(float(f.get("access_gap",0.0))*100),roundi(float(f.get("stock_gap",0.0))*100)],17))
	var info:=_label("需求随入住、就业、消费、学历及已规划供应变化；需求高并不保证建筑立即开工。",17);info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;col.add_child(info)
	col.add_child(_button("关闭",close_dialog))

func show_news()->void:
	var c=construction
	var col:=_new_dialog(780,610)
	col.add_child(_label("城市信息中心",29))
	if c.city_alerts.is_empty() and c.utility_alert_records.is_empty():col.add_child(_label("目前未发现待处理事件。",20))
	var list:=_social_scroll(col)
	for r in c.city_alerts:
		var item:Dictionary=r
		var row:=HBoxContainer.new();list.add_child(row)
		var body:=_label(str(r.title)+"  "+str(r.detail),17);body.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;body.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(body)
		row.add_child(_button("定位",func():_focus_alert(item)))
	for k in range(3):
		var count:int=c.utility_alert_counts[k]
		if count==0:continue
		var idx:=k
		list.add_child(_button("%s：%d 栋受影响 · 查看位置"%[["缺水","排污困难","缺电"][k],count],func():
			for r in c.utility_alert_records:
				if int(r.mask)&(1<<idx):_focus_alert(r);return))
	col.add_child(_button("返回游戏",close_dialog))

func _focus_alert(item:Dictionary)->void:
	camera.focus=Vector3(item.point.x,0,item.point.z);camera.distance=150;camera.update_pose();close_dialog()

func show_building_detail(id:String)->void:
	var c=construction;var z:Dictionary=c.lot_info(id)
	if z.is_empty():return
	var col:=_new_dialog(700,535)
	col.add_child(_label(c.lot_name(id),30))
	var manual:=id.begins_with("m:")
	var idx:=int(id.substr(2)) if manual else -1
	var service:Array=c.utilities.manual_service[idx] if manual else c.utilities.zone_service.get(id,[false,false,false])
	col.add_child(_label("供水 %s · 排污 %s · 电力 %s"%["正常" if service[0] else "缺水","正常" if service[1] else "不足","正常" if service[2] else "缺电"],20))
	if manual and c.UTILITIES.SOURCE_CAP.has(z.kind):col.add_child(_label(c._facility_status(idx),18))
	elif manual and c.CIVIC_DATA.has(z.kind):
		col.add_child(_label(c.civic.description(idx),18))
		if z.kind=="landfill":
			var key:String=c.civic._storage_key(z)
			col.add_child(_button("停止清运" if c.civic.emptying.get(key,false) else "清运填埋场",func():
				c.civic.emptying[key]=not c.civic.emptying.get(key,false);c.civic.rebuild(c);save_game(true);show_building_detail(id)))
	var home:Dictionary=c.demography.homes.get(id,{})
	if not home.is_empty():
		col.add_child(_label("入住 %d / %d 人 · 家庭 %d 户 · 幸福度 %d%%"%[c.demography.resident_count.get(id,0),home.capacity,c.demography.family_count.get(id,0),c.demography.home_happiness.get(id,0)],20))
		col.add_child(_label("垃圾积压 %d · 待殡葬接运 %d"%[c.civic.waiting_at(id,"garbage"),c.civic.waiting_at(id,"death")],19))
	if home.is_empty() and c.civic.targets.has(id):col.add_child(_label("垃圾积压 %d"%c.civic.waiting_at(id,"garbage"),19))
	if c.civic.targets.has(id):
		col.add_child(_button("取消优先清运" if c.civic.priority_targets.has(id) else "设为优先清运",func():
			c.civic.mark_priority(id,not c.civic.priority_targets.has(id));save_game(true);show_building_detail(id)))
	var firm:Dictionary=c.society.companies.get(c.society._key(z),{})
	if not firm.is_empty():
		col.add_child(_label("就业 %d · 商品 %d · 企业余额 %d"%[c.society.staff.get(id,0),firm.goods,firm.cash],19))
		if c.society._industry(str(firm.kind)):
			_add_industry_detail(col,c.society._key(z),func():show_building_detail(id))
	var road:int=c.network.nearest(Vector2(z.x,z.z),120.0,true)
	col.add_child(_label("接入道路：%s"%("道路 %d"%road if road>=0 else "未接入"),18))
	var incoming:=0;var outgoing:=0
	for car in c.cars:
		if str(car.get("trip_target",""))==id:incoming+=1
		if str(car.get("trip_origin",""))==id:outgoing+=1
	col.add_child(_label("当前车辆 · 前往 %d 辆 · 离开 %d 辆"%[incoming,outgoing],18))
	if not manual:
		var state:Dictionary=c.urban.property.get(id,{})
		col.add_child(_label("建设进度 %d%% · 等级 %d · 地价 %d · %s"%[roundi(float(z.progress)*100),state.get("level",1),state.get("value",40),"已废弃" if state.get("abandoned",false) else "正常"],19))
	var list:=_social_scroll(col)
	for r in c.city_alerts:
		if r.id==id:list.add_child(_label(str(r.detail),17))
	col.add_child(_button("完成",close_dialog))

func show_stats()->void:
	var u=construction.urban;u.collect_stats(construction)
	var st:Dictionary=u.city_stats
	var col:=_new_dialog(790,610)
	col.add_child(_label("城市统计",29))
	col.add_child(_label("人口 %d · 就业 %d/%d · 住宅容量 %d"%[st.population,st.employed,st.jobs,st.housing],20))
	col.add_child(_label("满意度 %d%% · 平均地价 %d · 升级建筑 %d · 废弃建筑 %d"%[st.happiness,st.average_value,st.upgraded,st.abandoned],18))
	col.add_child(_label("道路车辆 %d · 缓行 %d · 垃圾积压 %d · 矿产开采 %d"%[st.vehicles,st.traffic_stopped,st.garbage,u.extraction_total],18))
	col.add_child(_label("天气 %s · 公交累计 %d · 债务 %d"%[u.weather,u.total_rides,u.loan_balance],18))
	col.add_child(_label("最近七天 · 人口 / 就业 / 资金 / 满意度",18))
	var list:=_social_scroll(col)
	var max_pop:=maxi(1,int(st.population))
	for day in u.history:max_pop=maxi(max_pop,int(day.population))
	for i in range(maxi(0,u.history.size()-7),u.history.size()):
		var h:Dictionary=u.history[i]
		var row:=HBoxContainer.new();row.add_child(_label("第%d天  %d"%[h.day,h.population],16))
		var bar:=ProgressBar.new();bar.max_value=max_pop;bar.value=h.population;bar.show_percentage=false;bar.custom_minimum_size=Vector2(130,15);row.add_child(bar)
		row.add_child(_label("就业 %d · %d元 · %d%%"%[h.jobs,h.funds,h.happiness],16));list.add_child(row)
	col.add_child(_button("完成",close_dialog))

func _focused_v15_test()->void:
	start_game({}, {}, true)
	_test_v15_urban()
	get_tree().quit()

func _test_v15_urban()->void:
	var c=construction;var old:Dictionary=c.snapshot()
	c.restore({});c.seed_external_roads()
	c.funds=500000
	assert(c.place_road(Vector2(1000,160),Vector2(1000,-100),"road_small"))
	assert(c.place_road(Vector2(1000,-100),Vector2(1200,-100),"road_small"))
	assert(c.place_road(Vector2(1200,-100),Vector2(1200,160),"road_small"))
	var u=c.urban
	u.add_stop(c,Vector2(990,50),"bus");u.add_stop(c,Vector2(1210,0),"bus")
	assert(u.line_draft.size()==2)
	var result:String=u.confirm_line(c)
	assert(u.lines.size()==1,result)
	assert(u.lines["1"].legs.size()==2)
	c._sync_transit_cars()
	var bus:Dictionary={}
	for a in c.cars:
		if a.has("bus_id"):bus=a;break
	assert(not bus.is_empty(),"No bus started")
	var previous:float=bus.get("distance",bus.get("at",0.0))
	for _i in range(150):c._advance_traffic(0.05)
	assert(float(bus.get("distance",bus.get("at",0.0)))!=previous or int(bus.bus_leg)>0)
	for kind in ["metro","rail"]:
		u.add_stop(c,Vector2(990,50),kind);u.add_stop(c,Vector2(1210,0),kind)
		result=u.confirm_line(c)
		assert(result.contains("建设成功"),result)
	assert(u.lines.size()==3)
	c.urban_view.rebuild()
	assert(c.urban_view.trains.size()==2)
	assert(not u.line_for(Vector2(990,50),Vector2(1210,0)).is_empty())
	var id:String=u.create_district()
	u.paint_district(Vector2(1000,160));u.set_policy(id,"low_tax",true)
	assert(u.policy(Vector2(1000,160),"low_tax"))
	var cash:int=c.funds
	assert(u.borrow(c,20000) and c.funds==cash+20000)
	assert(u.repay(c,4000)==4000 and u.loan_balance==16000)
	var point:=Vector2(2000,300)
	var stock:int=u.resource_remaining(point)
	assert(u.extract(point,10)==10 and u.resource_remaining(point)==stock-10)
	var h:float=terrain.height_at(point.x,point.y)
	assert(c.edit_terrain(point,"raise"))
	assert(terrain.height_at(point.x,point.y)>h+3.9)
	c.undo()
	assert(absf(terrain.height_at(point.x,point.y)-h)<0.01)
	var snapshot:Dictionary=c.snapshot()
	c.restore(snapshot)
	assert(c.urban.lines.size()==3 and c.urban.policy(Vector2(1000,160),"low_tax") and c.urban.loan_balance==16000)
	_select_category("transit");show_transit();close_dialog()
	_select_category("planning");show_management();close_dialog();show_stats();close_dialog();show_layers();close_dialog()
	_select_category("terrain");_select_category("browse")
	c.restore(old)
	print("CITY_V15_URBAN_OK")

func _focused_v16_test()->void:
	start_game({}, {}, true)
	_test_v16_city()
	get_tree().quit()

func _test_v16_city()->void:
	var c=construction;var old:Dictionary=c.snapshot()
	for type in ["water_tower","coal"]:
		var model:Node3D=c.FACILITIES.instance_for(type)
		assert(model!=null and model.get_child_count()>8);model.free()
	for id in ["water","energy","building"]:
		_select_category(id)
		for b in tool_row.get_children():
			if b.has_meta("tool_id"):assert(b.icon!=null,"Missing model "+str(b.get_meta("tool_id")))
	_select_category("browse")
	show_layers();close_dialog();show_demands();close_dialog();show_news();close_dialog()
	assert(is_instance_valid(day_progress) and is_instance_valid(pause_button) and is_instance_valid(news_button))
	# A water tower stores charged water only once per simulation hour, then
	# supplies from finite stock if intake is removed. A boundary link pays for imported electricity.
	var test_net=c.NETWORK.new();var test_u=c.UTILITIES.new()
	var test_roads:Array=[{"a":[1000,100],"b":[2955,100],"kind":"road_small","width":12.0,"bridge":false}]
	test_net.rebuild(test_roads,[])
	var wire:Array=[{"a":[2900,100],"b":[2955,100]}]
	var sources:Array=[{"kind":"intake","x":1100,"z":130,"radius":16},{"kind":"water_tower","x":1200,"z":130,"radius":16},{"kind":"house","x":1300,"z":130,"radius":11}]
	test_u.rebuild(test_net,test_roads,[],sources,{},c.BUILD_TYPES,1,8.0,true,{"m:2":6},{},wire)
	assert(test_u.import_power>0 and test_u.export_power==0 and int(test_u.facility_state[1].stored)>0)
	var stored:int=test_u.facility_state[1].stored
	test_u.rebuild(test_net,test_roads,[],sources,{},c.BUILD_TYPES,1,8.0,true,{"m:2":6},{},wire)
	assert(int(test_u.facility_state[1].stored)==stored)
	sources.remove_at(0)
	test_u.rebuild(test_net,test_roads,[],sources,{},c.BUILD_TYPES,1,9.0,true,{"m:1":6},{},wire)
	assert(test_u.manual_service[1][0] and int(test_u.facility_state[0].stored)<stored)
	# Test separate electric groups, external connector, imports and exports.
	var net=c.network
	c.restore({});c.seed_external_roads();c.funds=500000
	assert(c.place_road(Vector2(1000,160),Vector2(1000,400),"road_small"))
	assert(c.place_road(Vector2(1600,400),Vector2(1600,650),"road_small"))
	var a:int=c.roads.size()-2;var b:int=c.roads.size()-1
	assert(c.utilities.e_key(a)!=c.utilities.e_key(b))
	assert(c.place_power_line(Vector2(1000,400),Vector2(1600,400)))
	assert(c.utilities.e_key(a)==c.utilities.e_key(b))
	assert(c.network.component(a)!=c.network.component(b))
	assert(c.place_power_line(Vector2(1600,400),Vector2(2950,400)))
	assert(c.utilities.external_capacity>=4000)
	assert(c.place_building(c._snap_build_lot(Vector2(1060,310),"coal"),"coal"))
	assert(c.utilities.local_generation>=6500 and c.utilities.export_power>0 and c.utilities.import_power==0)
	assert(c.economy.budget(c).power_export>0)
	var snap:Dictionary=c.snapshot()
	c.restore(snap);assert(c.power_lines.size()==2 and c.utilities.export_power>0)
	c.restore(old)
	print("CITY_V16_CITY_OK")

func _focused_v10_test()->void:
	_test_v08_facilities()
	_test_v10_civic()
	get_tree().quit()

func _focused_v17_test()->void:
	start_game({}, {}, true)
	_test_v17_neighbourhood()
	get_tree().quit()

func _test_v17_neighbourhood()->void:
	var c=construction
	var previous:Dictionary=c.snapshot()
	c.restore({});c.seed_external_roads();c.funds=500000
	var path:Array[Vector2]=c.ROAD_GEOMETRY.quadratic(Vector2(1000,500),Vector2(1350,500),Vector2(1350,850))
	assert(c.place_road_path(path,"road_small"))
	var road:int=c.roads.size()-1
	_select_category("building");c.select_tool("res_low");c.set_zone_mode("fill")
	for side in [-1,1]:
		for cell in c.zone_cells:
			if cell.road==road and cell.side==side and cell.row==0:
				c.zone_pointer_down(cell.center);c.zone_pointer_up(cell.center);break
	assert(c.development.plots.size()>6)
	var curved:=0;var angles:Dictionary={}
	for id in c.development.plots:
		var p:Dictionary=c.development.plots[id]
		var poly:PackedVector2Array=c.ACCESS.polygon(p)
		assert(poly.size()>=4 and Geometry2D.triangulate_polygon(poly).size()>0)
		var visual:Dictionary=c.ACCESS.geometry(p)
		var env:Dictionary=c.ACCESS.envelope(visual)
		var center:=Vector2(visual.x,visual.z)
		angles[roundi(rad_to_deg(float(visual.rotation))/10)]=true
		if poly.size()>4:curved+=1
		for x in [-0.5,0.5]:
			for y in [-0.5,0.5]:
				var q:Vector2=center+(Vector2(env.center)+Vector2(x,y)*Vector2(env.size)).rotated(-float(visual.rotation))
				assert(Geometry2D.is_point_in_polygon(q,poly),"Building extends beyond curved parcel")
	assert(curved>0 and angles.size()>3)
	for i in range(80):
		if c.development.queued+c.development.active==0:break
		c.advance_development(60.0)
	assert(c.development.finished==c.development.plots.size())
	assert(c.zone_models.garden_count>0 and c.zone_models.fence_count>0 and c.building_access_count>5)
	c.select_tool("res_low");assert(c.zone_visual.visible and c.finished_visual.visible)
	assert(c.place_road(Vector2(1700,500),Vector2(1810,500),"road_small"))
	assert(c.place_road(Vector2(1810,500),Vector2(1910,500),"road_small"))
	var joined:=false
	for j in c.junctions:
		if j.p.distance_to(Vector2(1810,500))<2:joined=bool(j.get("through",false))
	assert(joined,"Straight roads should not produce junction patches")
	print("CITY_V18_JUNCTION_OK")
	# Simulate a V0.16 save without derived parcel geometry. Preserve all
	# persistent plots, zoning, finances, and construction completion.
	var old:Dictionary=c.snapshot()
	for plot in old.development.plots.values():
		plot.erase("shape");plot.erase("fit");plot.erase("front_count")
	c.restore(old)
	assert(c.development.plots.size()==old.development.plots.size() and c.funds==old.funds)
	for id in old.development.plots:
		assert(c.development.plots[id].has("shape") and c.development.plots[id].progress==old.development.plots[id].progress)
	c.restore(previous);_select_category("browse")
	print("CITY_V17_NEIGHBOURHOOD_OK")
