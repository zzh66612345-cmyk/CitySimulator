extends Node3D
## Initial city-building gameplay. Data is independent of rendering and persisted in the save.
signal changed
const ROAD_GEOMETRY=preload("res://scripts/road_geometry.gd")
const GRID_SIZE:=10.0
const CITY_SURFACE=preload("res://scripts/city_surface.gdshader")
var road_materials:Dictionary={}
const ACCESS=preload("res://scripts/lot_access.gd")
const LOTS=preload("res://scripts/road_lots.gd")
const NETWORK=preload("res://scripts/city_network.gd")
const UTILITIES=preload("res://scripts/utility_network.gd")
const ECONOMY=preload("res://scripts/economy.gd")
const DEMOGRAPHY=preload("res://scripts/demography.gd")
const VEHICLE_MODELS=preload("res://scripts/vehicle_models.gd")
const PEOPLE=preload("res://scripts/people_view.gd")
const DEVELOPMENT=preload("res://scripts/development.gd")
const CITY_LIGHTS=preload("res://scripts/city_lights.gd")
const EFFLUENT=preload("res://scripts/effluent.gdshader")
const CIVIC_DATA=preload("res://scripts/civic_catalog.gd")
const CIVIC_MODELS=preload("res://scripts/civic_models.gd")
const CIVIC=preload("res://scripts/civic_services.gd")
const WASTE_STOP_SECONDS:=2.5
const FACILITIES=preload("res://scripts/facility_models.gd")
const ZONE_MODELS=preload("res://scripts/zone_models.gd")
const ZONE_TYPES:={"res_low":Color("#46bd6b"),"res_high":Color("#377ad8"),"com_low":Color("#80d34b"),"com_high":Color("#44b4eb"),"ind_low":Color("#d5ab46"),"office":Color("#b994d6"),"zone_erase":Color("#d8c8aa")}
const START_FUNDS:=250000
const ROAD_TYPES:={
	"road_one":{"width":8.0,"price":6,"lanes":1,"highway":false,"oneway":true},
	"road_small":{"width":12.0,"price":8,"lanes":2,"highway":false,"oneway":false},
	"road_wide":{"width":23.0,"price":15,"lanes":4,"highway":false,"oneway":false},
	"highway_2":{"width":17.0,"price":18,"lanes":2,"highway":true,"oneway":false},
	"highway_4":{"width":27.0,"price":28,"lanes":4,"highway":true,"oneway":false}
}
const BUILD_TYPES:={
	"crematorium":CIVIC_DATA.TYPES["crematorium"],
	"cemetery":CIVIC_DATA.TYPES["cemetery"],
	"incinerator":CIVIC_DATA.TYPES["incinerator"],
	"waste_recovery":CIVIC_DATA.TYPES["waste_recovery"],
	"waste_transfer":CIVIC_DATA.TYPES["waste_transfer"],
	"landfill":CIVIC_DATA.TYPES["landfill"],
	"national_library":CIVIC_DATA.TYPES["national_library"],
	"university":CIVIC_DATA.TYPES["university"],
	"secondary":CIVIC_DATA.TYPES["secondary"],
	"primary":CIVIC_DATA.TYPES["primary"],
	"prison":CIVIC_DATA.TYPES["prison"],
	"fire_station":CIVIC_DATA.TYPES["fire_station"],
	"government":CIVIC_DATA.TYPES["government"],
	"hospital":CIVIC_DATA.TYPES["hospital"],
	"clinic":CIVIC_DATA.TYPES["clinic"],
	"police":CIVIC_DATA.TYPES["police"],
	"house":{"radius":11.0,"cost":900,"demand":10,"population":12},
	"shop":{"radius":15.0,"cost":1500,"demand":15,"population":0},
	"factory":{"radius":20.0,"cost":2700,"demand":25,"population":0},
	"pump":{"radius":13.0,"cost":3500,"demand":0,"population":0},
	"sewage":{"radius":17.0,"cost":4800,"demand":0,"population":0},
	"power":{"radius":18.0,"cost":6000,"demand":0,"population":0},
	"wind":{"radius":13.0,"cost":4200,"demand":0,"population":0},
	"diesel":{"radius":27.0,"cost":7800,"demand":0,"population":0},
	"intake":{"radius":14.0,"cost":3500,"demand":0,"population":0},
	"water_house":{"radius":19.0,"cost":4400,"demand":0,"population":0},
	"outfall":{"radius":14.0,"cost":3200,"demand":0,"population":0},
	"recycling":{"radius":38.0,"cost":9200,"demand":0,"population":0},
	"water_tower":{"radius":16.0,"cost":5200,"demand":0,"population":0},
	"coal":{"radius":40.0,"cost":16500,"demand":0,"population":0},
}
var terrain:Node3D
var funds:=START_FUNDS
var roads:Array=[]
var pipes:Array=[]
var power_lines:Array=[]
var inspected_manual:=-1
var inspected_person:=-1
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
var road_mode:="straight"
var road_structure:="surface"
var tunnel_overlay:Node3D
var tolls:Array=[]
var toll_revenue:=0
var placement_visual:Node3D
var placement_result:Dictionary={}
var placement_point:Variant=null
var placement_kind:=""
var facade_windows:Dictionary={}
var work_lights:Array=[]
var work_light_material:=StandardMaterial3D.new()
var last_window_signature:=-1
var draft_start:Variant=null
var draft_end:Variant=null
var draft_control:Variant=null
var draft_path:Array[Vector2]=[]
var draft_result:Dictionary={}
var draft_visual:Node3D
var junctions:Array=[]
var pointer_bending:=false
var pointer_active:=false
var lot_builder:=LOTS.new()
var committed_grid:MeshInstance3D
var draft_grid:MeshInstance3D
var committed_lot_count:=0
var draft_lot_count:=0
var draft_angle:=0
var draft_angle_name:="方位角"
var draft_reference:=Vector2.UP
var lot_material:=ShaderMaterial.new()
var preview_lot_material:=ShaderMaterial.new()
var network:=NETWORK.new()
var utilities:=UTILITIES.new()
var zone_models:=ZONE_MODELS.new()
var development:=DEVELOPMENT.new()
var demography:=DEMOGRAPHY.new()
var people:Node3D
var city_camera:Camera3D
var population_clock:=0.0
var migrating_zones:=false
var development_clock:=0.0
var simulation_paused:=false
var time_speed:=1
var economy:=ECONOMY.new()
var civic:=CIVIC.new()
var society:=preload("res://scripts/society.gd").new()
var urban:=preload("res://scripts/urban_systems.gd").new()
var urban_view:Node3D
var traffic_render_interval:=0.033
var last_city_stats:=0.0
var commute_shift:=-1
var commute_seen:Dictionary={}
var commute_samples:Array=[]
var commute_rebuild:=true
var commuters_started:=0
var commuters_finished:=0
var commuters_walked:=0
var zone_buckets:Dictionary={}
var zone_sides:Dictionary={}
var queued_visual:MeshInstance3D
var queued_signature:=-1
var zone_commit_ms:=0.0
var zone_local_commits:=0
var pointer_before:Dictionary={}
var zones:Dictionary={}
var zone_cells:Array=[]
var zone_pending:Dictionary={}
var zone_mode:="brush"
var zone_active:=false
var zone_last:Variant=null
var selection_builder:=LOTS.new()
var zone_visual:Node3D
var finished_visual:Node3D
var site_visual:Node3D
var inspected_plot:=""
var traffic_visual:Node3D
var signal_heads:Array=[]
var cars:Array=[]
var traffic_clock:=0.0
var traffic_accumulator:=0.0
const TRAFFIC_STEP:=1.0/30.0
var traffic_index:Dictionary={}
var traffic_index_active:=false
var lighting_refresh_clock:=0.0
var incident_retry_clock:=0.0
var traffic_rng:=RandomNumberGenerator.new()
var sewage_used:=0
var sewage_capacity:=0
var electricity_used:=0
var electricity_capacity:=0
var utility_clock:=0.0
var utility_alert_records:Array=[]
var city_alerts:Array=[]
var city_alert_revision:=0
var utility_alert_counts:=Vector3i.ZERO
var alert_revision:=0
var manual_decks:Dictionary={}
var plot_decks:Dictionary={}
var fuel_billed_hour:=-1
var fuel_enabled:=true
var wind_rotors:Array=[]
var pollution_visual:Node3D
var city_lights:Node3D
var night_amount:=0.0
var outfall_sites:Dictionary={}
var effluent_materials:Array[ShaderMaterial]=[]
var effluent_time:=0.0
var manual_windows:Dictionary={}
var civic_windows:Dictionary={}
var civic_lit_windows:=0
var manual_window_glow:=StandardMaterial3D.new()
var manual_window_dark:=StandardMaterial3D.new()
var manual_lit_windows:=0
var local_traffic_size:=0
var traffic_batch:MultiMeshInstance3D
var traffic_render_clock:=0.0
var facility_markers:Dictionary={}
var vehicle_batches:Dictionary={}
var access_visual:Node3D
var parking_slots:Dictionary={}
var slots_by_lot:Dictionary={}
var service_slots_by_lot:Dictionary={}
var parking_owner:Dictionary={}
var traffic_gateway_cursor:=0
var resident_cars_seeded:=false
var parked_registry:Dictionary={}
var building_access_count:=0
var junction_owner:Dictionary={}
var road_signature:=-1
var through_routes_cache:Array=[]
var through_target:=0
var traffic_spawn_clock:=0.0
const VEHICLE_NAMES:={"sedan":"家用轿车","suv":"越野车","van":"厢式客货车","truck":"货运卡车","bus":"公交车","taxi":"出租车","garbage":"垃圾清运车","health":"救护车","fire":"消防车","security":"警车","death":"殡葬接运车"}
var followed_vehicle:=-1
var route_visual:MeshInstance3D
var route_visual_signature:=-1
var planned_service_routes:Dictionary={}


func _ready()->void:
	visual=Node3D.new();add_child(visual)
	pipe_visual=Node3D.new();add_child(pipe_visual)
	info_visual=Node3D.new();add_child(info_visual)
	draft_visual=Node3D.new();add_child(draft_visual)
	tunnel_overlay=Node3D.new();add_child(tunnel_overlay);tunnel_overlay.hide()
	placement_visual=Node3D.new();add_child(placement_visual)
	work_light_material.albedo_color=Color("#fff0bb");work_light_material.emission_enabled=true;work_light_material.emission=Color("#ffdd97")
	zone_visual=Node3D.new();add_child(zone_visual)
	finished_visual=Node3D.new();zone_visual.add_child(finished_visual)
	site_visual=Node3D.new();zone_visual.add_child(site_visual)
	queued_visual=MeshInstance3D.new();queued_visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;zone_visual.add_child(queued_visual)
	var queue_mat:=StandardMaterial3D.new();queue_mat.albedo_color=Color("#8d9871");queue_mat.roughness=0.96;queue_mat.cull_mode=BaseMaterial3D.CULL_DISABLED;queued_visual.material_override=queue_mat
	traffic_visual=Node3D.new();add_child(traffic_visual)
	access_visual=Node3D.new();add_child(access_visual)
	pollution_visual=Node3D.new();add_child(pollution_visual)
	city_lights=CITY_LIGHTS.new();add_child(city_lights)
	manual_window_dark.albedo_color=Color("#4b6c79");manual_window_dark.roughness=0.65
	manual_window_glow.albedo_color=Color("#ffce82");manual_window_glow.emission_enabled=true;manual_window_glow.emission=Color("#ffd49a")
	people=PEOPLE.new();add_child(people)
	urban_view=preload("res://scripts/urban_view.gd").new();urban_view.city=self;add_child(urban_view)
	zone_models.terrain=terrain
	traffic_rng.seed=51296
	lot_builder.terrain=terrain
	selection_builder.terrain=terrain
	lot_material.shader=preload("res://scripts/lot_grid.gdshader")
	preview_lot_material.shader=lot_material.shader
	preview_lot_material.set_shader_parameter("line_color",Color(0.68,0.95,0.89,0.78))
	committed_grid=MeshInstance3D.new();committed_grid.material_override=lot_material
	committed_grid.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	committed_grid.visible=false;add_child(committed_grid)
	draft_grid=MeshInstance3D.new();draft_grid.material_override=preview_lot_material
	draft_grid.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	draft_grid.visible=false;add_child(draft_grid)

func _vec(a:Array)->Vector2:
	return Vector2(float(a[0]),float(a[1]))
func _ary(p:Vector2)->Array:
	return [p.x,p.y]
func _point(d:Dictionary)->Vector2:
	return Vector2(float(d.x),float(d.z))
func _inside(p:Vector2)->bool:
	return absf(p.x)<2975 and absf(p.y)<2975
func _land(p:Vector2)->bool:
	return _inside(p) and terrain.surface_height_at(p.x,p.y)>terrain.WATER_LEVEL+1.0
func _dist(p:Vector2,a:Vector2,b:Vector2)->float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))

func _snap(p:Vector2,water:bool)->Vector2:
	var step:=GRID_SIZE if water else 5.0
	var result:=p.snapped(Vector2(step,step))
	var best:=18.0 if water else 16.0
	for segment in (pipes if water else roads):
		var path:Array[Vector2]=ROAD_GEOMETRY.points(segment)
		if not water and str(segment.get("structure","surface"))!="surface":
			for q in [path[0],path[-1]]:
				if q.distance_to(p)<best:result=q;best=q.distance_to(p)
			continue
		for j in range(path.size()-1):
			var q:=Geometry2D.get_closest_point_to_segment(p,path[j],path[j+1])
			if q.distance_to(p)<best:
				result=q;best=q.distance_to(p)
		for q in [path[0],path[-1]]:
			if q.distance_to(p)<22:
				result=q;best=0
	if water:
		for building in buildings:
			if building.kind in ["pump","intake"] and _point(building).distance_to(p)<best:
				result=_point(building);best=result.distance_to(p)
	return result

func select_tool(id:String)->void:
	if tool.begins_with("transit_") and not id.begins_with("transit_"):urban.line_draft.clear()
	if id=="browse":urban.selected_layer="none"
	tool=id
	if id.begins_with("transit_"):urban.selected_layer="transit"
	elif id.begins_with("district_"):urban.selected_layer="district"
	clear_placement(false)
	if not is_road_tool():road_structure="surface";tunnel_overlay.hide()
	inspected_plot="";inspected_manual=-1;inspected_person=-1
	zone_pending.clear();zone_active=false;zone_last=null
	zone_visual.visible=true
	clear_draft(false)
	_update_committed_grid()
	anchor=null
	_remove_marker()
	show_water=id in ["pipe","pump","sewage","power","utility_view","power_line"] or FACILITIES.has(id)
	pipe_visual.visible=show_water
	info_visual.visible=show_water
	match id:
		"road_one","road_small","road_wide","highway_2","highway_4":status="拖动规划道路，确认后建设"
		"pipe":status="点击管线起点，再点击终点"
		"pump":status="在河岸陆地点击放置取水站"
		"house","shop","factory":status="点击道路旁的空地放置建筑"
		"res_low","res_high","com_low","com_high","ind_low","office","zone_erase":status="点击或拖动选择道路地块" if zone_mode=="brush" else "点击一个地块涂满同侧连通区域"
		"sewage":status="在道路旁放置污水处理站"
		"power":status="在道路旁放置发电站"
		"wind":status="道路旁空地 · 风力决定发电量 · 4200"
		"diesel":status="道路旁空地 · 稳定发电 · 燃料费 35/小时"
		"intake":status="点选河岸 · 自动贴合水面 · 需要附近道路及电力"
		"water_house":status="道路旁 · 加压储水 · 与取水泵接入同一管网"
		"outfall":status="点选河岸 · 自动朝向河流 · 排放污水会污染河流"
		"recycling":status="道路旁空地 · 需要电力 · 优先处理污水"
		"toll":status="拖动收费站模型至四道高速，确认后建设"
		"power_line":status="点击两个端点建设电网 · 连接地图边界可自动购售电"
		"utility_view":status="蓝色自来水 · 紫色污水 · 黄色电力 · 红色满载 · 灰色未连接"
		_:status="单指拖动 · 双指缩放与旋转"
	if id.begins_with("transit_"):status="点击道路旁连续设置站点，至少两站后确认"
	if id.begins_with("district_"):status="点击地图划分或擦除行政区"
	if id.begins_with("terrain_"):status="点击空地修改地形 · 自动保护道路、河岸和建筑"
	if CIVIC_DATA.has(id):status="道路旁空地 · "+CIVIC_DATA.TYPES[id].name+" · "+str(CIVIC_DATA.TYPES[id].cost)
	changed.emit()

func cancel()->void:
	select_tool("browse")

func tap(p:Vector2)->void:
	if tool.begins_with("transit_"):
		_set_status(urban.add_stop(self,p,tool.trim_prefix("transit_")));return
	if tool in ["district_paint","district_erase"]:
		urban.paint_district(p,tool=="district_erase");urban.collect_stats(self);_set_status("已更新行政区 · "+str(urban.districts.get(urban.selected_district,{}).get("name","未命名")));return
	if tool.begins_with("terrain_"):
		edit_terrain(p,tool.trim_prefix("terrain_"));return
	if tool=="browse":
		inspected_manual=-1;inspected_person=-1
		var plot:Dictionary=development.hit(p)
		if not plot.is_empty():
			inspected_plot=str(plot.cells[0])
			_inspect_plot()
			return
		inspected_plot=""
		for b in buildings:
			if _point(b).distance_to(p)<=float(b.radius)+8:
				var idx:=buildings.find(b);inspected_manual=idx
				var service:Array=utilities.manual_service[idx]
				status="%s · 水%s 污水%s 电%s"%[_building_name(b.kind),"通" if service[0] else "缺","通" if service[1] else "缺","通" if service[2] else "缺"]
				if UTILITIES.SOURCE_CAP.has(b.kind):status=_facility_status(idx)
				elif CIVIC_DATA.has(b.kind):status=_building_name(b.kind)+" · "+civic.description(idx)
				elif b.kind=="house":
					var id:="m:%d"%idx
					status+=" · 入住 %d/12 人 · %d 户 · %s"%[int(demography.resident_count.get(id,0)),int(demography.family_count.get(id,0)),demography.home_status(id)]
				elif b.kind in ["shop","factory"]:
					var firm:Dictionary=society.companies.get(society._key(b),{})
					if not firm.is_empty():status+=" · 员工 %d · 商品 %d · 余额 %d"%[society.staff.get("m:%d"%idx,0),firm.goods,firm.cash]
				elif utilities.polluted_manual(idx):status+=" · 水质污染"
				status+=_shortage_text(idx)
				if not FACILITIES.has(b.kind) and utilities.air_pollution_at(_point(b))>0.35:status+=" · 空气污染"
				changed.emit()
				return
		return
	if is_zone_tool():
		zone_pointer_down(p);zone_pointer_up(p);return
	if tool=="utility_view":return
	if is_road_tool():
		road_pointer_down(p)
		road_pointer_up(p)
		return
	if tool in ["pipe","power_line"]:
		var q:=_snap(p,tool=="pipe") if tool=="pipe" else p.snapped(Vector2(2,2))
		if anchor==null:
			if not _inside(q) or (tool=="power_line" and not _land(q)):
				_set_status("请选择陆地上的有效起点")
				return
			anchor=q
			_mark(q)
			_set_status("已选起点，点击终点完成建设")
			return
		var a:Vector2=anchor
		var success:=place_pipe(a,q) if tool=="pipe" else place_power_line(a,q)
		if success:
			anchor=q
			_mark(q)
			status+=" · 可继续建设"
			changed.emit()
		return
	if is_placement_tool():preview_placement(p)

func edit_terrain(p:Vector2,mode:String)->bool:
	if not _inside(p):return false
	var radius:=65.0
	for road in roads:
		if ROAD_GEOMETRY.distance(p,ROAD_GEOMETRY.points(road))<radius+float(road.width)*0.5+8.0:_set_status("不可修改道路下方地形");return false
	for b in buildings:
		if p.distance_to(_point(b))<radius+float(b.radius)+8.0:_set_status("不可修改建筑下方地形");return false
	for z in zones.values():
		if p.distance_to(_point(z))<radius+float(z.size)+8.0:_set_status("请先清除受影响的规划分区");return false
	if funds<250:_set_status("资金不足");return false
	if not terrain.edit_ground(p,mode,radius):_set_status("此处不可编辑 · 河岸或地图边界受到保护");return false
	funds-=250;history.append({"kind":"terrain","cost":250});_rebuild();_set_status("地形修改完成 · 费用 250");return true

func _inspect_plot()->void:
	var plot:Dictionary=development.plots.get(inspected_plot,{})
	if plot.is_empty():inspected_plot="";return
	var label:String={"res_low":"低密度住宅","res_high":"高密度住宅","com_low":"低密度商业","com_high":"高密度商业","ind_low":"工业区","office":"办公区"}.get(plot.kind,"分区")
	var stage:int=development.stage(plot)
	if stage<4:
		_set_status("%s · %s %d%% · %d 格"%[label,["待开工","基础施工","主体施工","装修工程","已完工"][stage],roundi(float(plot.progress)*100),plot.cells.size()])
	else:
		var service:Array=utilities.zone_service.get(inspected_plot,[false,false,false])
		var extra:=""
		if demography.homes.has(inspected_plot):
			var h:Dictionary=demography.homes[inspected_plot]
			extra=" · 入住 %d/%d 人 · %d/%d 户 · %s"%[int(demography.resident_count.get(inspected_plot,0)),int(h.capacity),int(demography.family_count.get(inspected_plot,0)),int(h.units),demography.home_status(inspected_plot)]
		elif demography.workplaces.has(inspected_plot):
			var work:Dictionary=demography.workplaces[inspected_plot]
			extra=" · 员工 %d/%d"%[society.staff.get(inspected_plot,0),work.capacity]
			var firm:Dictionary=society.companies.get(society._key(work),{})
			if not firm.is_empty():extra+=" · 商品 %d · 余额 %d"%[firm.goods,firm.cash]
		_set_status("%s · 已完工 · 水%s 污水%s 电%s%s"%[label,"通" if service[0] else "缺","通" if service[1] else "缺","通" if service[2] else "缺",extra+_shortage_text(inspected_plot)+" · 等级 %d · 地价 %d%s"%[int(plot.get("level",1)),int(urban.property.get(inspected_plot,{}).get("value",40))," · 已废弃" if plot.get("abandoned",false) else ""]])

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
	marker.position=Vector3(p.x,maxf(terrain.surface_height_at(p.x,p.y),terrain.WATER_LEVEL)+1.1,p.y)
	add_child(marker)

func _building_name(kind:String)->String:
	if CIVIC_DATA.has(kind):return CIVIC_DATA.TYPES[kind].name
	return {"house":"住宅","shop":"商业","factory":"工业","pump":"取水站","sewage":"污水站","power":"发电站","wind":"风力发电","diesel":"柴油发电厂","intake":"取水泵","water_house":"取水房","outfall":"排污口","recycling":"污水回收站","coal":"煤炭发电厂","water_tower":"水塔"}.get(kind,"建筑")

func _facility_status(index:int)->String:
	var state:Dictionary=utilities.facility_state.get(index,{})
	if state.is_empty():return _building_name(buildings[index].kind)
	var kind:String=state.kind
	var unit:="发电" if kind in ["wind","diesel","power","coal"] else ("处理" if kind in ["outfall","recycling","sewage"] else "供水")
	var label:="%s · %s"%[_building_name(kind),state.reason]
	if state.active:
		label+=" · %s %d"%[unit,int(state.output)]
		if int(state.load)>0:label+=" · 耗电 %d"%int(state.load)
		if kind=="outfall":label+=" · 排放 %d"%int(state.get("discharge",0))
		if kind in ["sewage","recycling"]:label+=" · 实际处理 %d · 再生水 +%d"%[int(state.get("treated",0)),int(state.get("reclaimed",0))]
		if bool(state.get("polluted",false)):label+=" · 水源受污染"
		if kind=="wind":label+=" · 风力 %d%%"%roundi(utilities.wind_factor*100)
		if kind=="diesel":label+=" · 燃料 35/小时 · 空气污染"
	return label

func is_road_tool()->bool:
	return ROAD_TYPES.has(tool)

func is_zone_tool()->bool:
	return ZONE_TYPES.has(tool)

func set_zone_mode(mode:String)->void:
	zone_pending.clear();zone_active=false;zone_mode=mode
	_set_status("点击或拖动选择单个地块" if mode=="brush" else "点击涂满同侧连通地块")

func _zone_key(p:Vector2)->Vector2i:
	return Vector2i(floori(p.x/24.0),floori(p.y/24.0))

func _zone_at(p:Vector2)->Dictionary:
	var best:Dictionary={}
	var distance:=INF
	var key:=_zone_key(p)
	var candidates:Array=[]
	for x in range(-1,2):
		for y in range(-1,2):candidates.append_array(zone_buckets.get(key+Vector2i(x,y),[]))
	for cell in candidates:
		var center:Vector2=cell.center
		var d:=p.distance_to(center)
		if d<distance and Geometry2D.is_point_in_polygon(p,PackedVector2Array(cell.corners)):
			best=cell;distance=d
	return best

func zone_pointer_down(p:Vector2)->void:
	if not is_zone_tool():return
	zone_pending.clear();zone_active=true;zone_last=null
	zone_pointer_move(p)

func zone_pointer_move(p:Vector2)->void:
	if not zone_active:return
	var before:=zone_pending.size()
	if zone_mode=="fill" and before>0:return
	if zone_mode=="brush" and zone_last!=null:
		var from:Vector2=zone_last
		var n:=mini(80,maxi(1,ceili(from.distance_to(p)/4.0)))
		for i in range(1,n+1):_collect_zone(from.lerp(p,float(i)/n))
	else:_collect_zone(p)
	zone_last=p
	if zone_pending.size()!=before:
		selection_builder.begin()
		var color:Color=ZONE_TYPES[tool]
		for c in zone_pending.values():
			var q:Array=c.corners
			selection_builder._cell(q[0],q[1],q[2],q[3],c.center,color)
		draft_grid.mesh=selection_builder.mesh();draft_grid.visible=true
		_set_status("已选择 %d 格，松手完成"%zone_pending.size())

func _collect_zone(p:Vector2)->void:
	var cell:=_zone_at(p)
	if cell.is_empty():return
	if zone_pending.has(cell.id):return
	if zone_mode=="fill":
		if not zone_pending.is_empty():return
		# Flood only the selected road-side connected block, stopping at missing cells.
		var neighbours:Dictionary=zone_sides.get("%d:%d"%[cell.road,cell.side],{})
		var first:=Vector2i(cell.station,cell.row)
		var queue:Array[Vector2i]=[first]
		var visited:Dictionary={first:true}
		var head:=0
		while head<queue.size():
			var k:=queue[head];head+=1
			if not neighbours.has(k):continue
			var item:Dictionary=neighbours[k]
			zone_pending[item.id]=item
			for offset in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				var next:Vector2i=k+offset
				if not visited.has(next) and neighbours.has(next):visited[next]=true;queue.append(next)
	else:zone_pending[cell.id]=cell

func zone_pointer_up(p:Vector2)->void:
	if not zone_active:return
	zone_pointer_move(p)
	zone_active=false;zone_last=null
	draft_grid.mesh=null;draft_grid.visible=false
	if zone_pending.is_empty():return
	var old:Dictionary={}
	for id in zone_pending:
		var c:Dictionary=zone_pending[id]
		if tool=="zone_erase":
			if zones.has(id):old[id]=zones[id].duplicate(true);zones.erase(id)
		else:
			if zones.has(id) and zones[id].kind==tool:continue
			old[id]=zones[id].duplicate(true) if zones.has(id) else null
			zones[id]={"kind":tool,"x":c.center.x,"z":c.center.y,"size":c.size,"rotation":c.rotation,"road":c.road}
	zone_pending.clear()
	if old.is_empty():return
	var prior_plots:Dictionary={}
	for id in development.plots:
		var plot:Dictionary=development.plots[id]
		for cell in plot.cells:
			if old.has(cell):
				prior_plots[id]=plot.duplicate(true);break
	history.append({"kind":"zone","old":old,"prior_plots":prior_plots})
	_rebuild_zones(old,prior_plots)
	_set_status("已规划 %d 格 · 建筑将分批开工"%old.size())

func zone_abort()->void:
	zone_pending.clear();zone_active=false;zone_last=null
	draft_grid.mesh=null;draft_grid.visible=false

func set_road_mode(mode:String)->void:
	road_mode=mode
	clear_draft(false)
	_set_status("拖动规划曲线，松手后可调弯度" if mode=="curve" else "拖动规划道路，确认后建设")

func set_structure(mode:String)->void:
	if mode not in ["surface","bridge","tunnel"]:return
	road_structure=mode
	clear_draft(false);_update_committed_grid()
	tunnel_overlay.visible=mode=="tunnel" and is_road_tool()
	_set_status({"surface":"地面道路 · 拖动规划","bridge":"桥梁 · 拖动选择两端","tunnel":"地下隧道 · 蓝色地下视图 · 拖动选择洞口"}[mode])

func clear_draft(notify:bool=true)->void:
	draft_start=null;draft_end=null;draft_control=null;draft_path.clear();draft_result={}
	pointer_active=false;pointer_bending=false;pointer_before.clear()
	draft_angle=0;draft_angle_name="方位角"
	draft_lot_count=0
	if is_instance_valid(draft_grid):
		draft_grid.mesh=null;draft_grid.visible=false
	if is_instance_valid(draft_visual):
		for child in draft_visual.get_children():
			draft_visual.remove_child(child);child.queue_free()
	if is_instance_valid(committed_grid) and committed_grid.visible:_update_committed_grid()
	if notify:_set_status("已取消规划")

func road_pointer_down(p:Vector2)->void:
	if not is_road_tool():return
	pointer_before={"start":draft_start,"end":draft_end,"control":draft_control}
	pointer_active=true
	pointer_bending=road_mode=="curve" and draft_end!=null
	if draft_start==null:
		draft_start=_snap(p,false)
		draft_end=null;draft_control=null
		_set_status("拖动选择终点")

func road_pointer_move(p:Vector2)->void:
	if not pointer_active or draft_start==null:return
	if pointer_bending:
		# The handle is on the actual curve: convert the midpoint to a Bezier control.
		var target:Vector2=p*2.0-(Vector2(draft_start)+Vector2(draft_end))*0.5
		if draft_control!=null and target.distance_to(draft_control)<1.0:return
		draft_control=target
	else:
		var next:=_snap_road_end(p)
		if draft_end!=null and next.distance_to(draft_end)<0.1:return
		draft_end=next
		if road_mode=="curve":
			var delta:Vector2=draft_end-draft_start
			draft_control=(Vector2(draft_start)+Vector2(draft_end))*0.5+Vector2(-delta.y,delta.x)*0.22
	_update_draft()

func road_pointer_up(p:Vector2)->void:
	if not pointer_active:return
	if draft_start!=null and (draft_end!=null or Vector2(draft_start).distance_to(p)>8.0):
		road_pointer_move(p)
	pointer_active=false
	pointer_bending=false;pointer_before.clear()

func road_pointer_abort()->void:
	if pointer_active and not pointer_before.is_empty():
		if pointer_before.start==null:clear_draft(false)
		else:
			draft_start=pointer_before.start;draft_end=pointer_before.end;draft_control=pointer_before.control
			if draft_end!=null:_update_draft()
	pointer_active=false;pointer_bending=false;pointer_before.clear()

func _update_draft()->void:
	if draft_start==null or draft_end==null:return
	var a:Vector2=draft_start
	var b:Vector2=draft_end
	if a.distance_to(b)<1:
		draft_path.clear();draft_result={"ok":false,"reason":"道路太短","length":0.0,"cost":0,"bridge":false}
	else:
		if road_mode=="curve" and draft_control!=null:
			draft_path=ROAD_GEOMETRY.quadratic(a,draft_control,b)
		else:
			draft_path.assign([a,b])
		draft_result=_validate_road(draft_path,tool,road_structure)
		_measure_angle(draft_path)
	for child in draft_visual.get_children():
		draft_visual.remove_child(child);child.queue_free()
	if draft_path.size()>1:
		var color:=Color("#62b9ed") if road_structure=="tunnel" else (Color("#e4ce78") if road_structure=="bridge" else Color("#55d8a0"))
		if not draft_result.ok:color=Color("#ef7967")
		var samples:=ROAD_GEOMETRY.densify(draft_path,4.0)
		var base_color:=color
		var batch:Array[Vector2]=[samples[0]]
		for i in range(samples.size()-1):
			var mid:Vector2=(samples[i]+samples[i+1])*0.5
			var blocked:bool=draft_result.ok and _conflict_at(mid, draft_result)
			var next_color:=Color("#ef7967") if blocked else color
			if next_color!=base_color and batch.size()>1:
				_path_band(draft_visual,batch,float(ROAD_TYPES[tool].width),base_color,0,1.05,bool(draft_result.bridge),false,true)
				batch=[samples[i]]
			base_color=next_color;batch.append(samples[i+1])
		if batch.size()>1:_path_band(draft_visual,batch,float(ROAD_TYPES[tool].width),base_color,0,1.05,bool(draft_result.bridge),false,true)
		var w:float=ROAD_TYPES[tool].width
		var profile:=draft_result.duplicate()
		for side in [-1.0,1.0]:
			_path_band(draft_visual,samples,0.32,Color("#f4f2d9"),float(side)*(w*0.5-0.8),1.16,bool(draft_result.bridge),false,true)
		if int(ROAD_TYPES[tool].lanes)>1:
			_path_band(draft_visual,samples,0.28,Color("#f8e3a0"),0,1.18,bool(draft_result.bridge),false,true,true)
		_draft_dot(a,Color("#f2f8df"))
		_draft_dot(b,color)
		_draw_angle_guide(draft_path)
		_draw_distance_guides(draft_path)
		if road_mode=="curve":
			_draft_dot(draft_path[draft_path.size()/2],Color("#f2d181"))
	_update_draft_grid()
	var warning:="确认或取消" if draft_result.ok else str(draft_result.reason)
	if draft_result.ok and not draft_result.get("conflict_shapes",[]).is_empty():warning="红色路段将拆除 %d 栋 · %d 格地块"%[int(draft_result.demolish_count),draft_result.affected_zones.size()]
	status="%d 米 · %s %d° · 费用 %d · %s"%[roundi(float(draft_result.length)),draft_angle_name,draft_angle,int(draft_result.cost),warning]
	changed.emit()

func _road_reference(p:Vector2,direction:Vector2)->Dictionary:
	var best:=4.0
	var ref:=Vector2.UP
	var found:=false
	for road in roads:
		if str(road.get("structure","surface"))!="surface":continue
		var path:=ROAD_GEOMETRY.points(road)
		for i in range(path.size()-1):
			var q:=Geometry2D.get_closest_point_to_segment(p,path[i],path[i+1])
			var dist:=q.distance_to(p)
			if dist>best:continue
			var toward_a:Vector2=(path[i]-q).normalized()
			var toward_b:Vector2=(path[i+1]-q).normalized()
			# At a junction use the adjoining leg; in the middle use the closer axis.
			var candidate:=toward_a if toward_a.length_squared()>0.5 else toward_b
			if toward_b.length_squared()>0.5 and absf(direction.angle_to(toward_b))<absf(direction.angle_to(candidate)):
				candidate=toward_b
			if candidate.length_squared()>0.5:
				ref=candidate;best=dist;found=true
	return {"found":found,"direction":ref}

func _snap_road_end(p:Vector2)->Vector2:
	var end:=_snap(p,false)
	if draft_start==null:return end
	for road in roads:
		if str(road.get("structure","surface"))=="surface" and ROAD_GEOMETRY.distance(end,ROAD_GEOMETRY.points(road))<0.5:return end
	var delta:Vector2=end-Vector2(draft_start)
	if delta.length()<14:return end
	var reference:=_road_reference(Vector2(draft_start),delta.normalized())
	var ref:Vector2=reference.direction
	var angle:=ref.angle_to(delta)
	var target:=roundf(angle/(PI/4.0))*(PI/4.0)
	if absf(angle-target)<deg_to_rad(4):
		return Vector2(draft_start)+ref.rotated(target)*delta.length()
	return end

func _measure_angle(path:Array[Vector2])->void:
	if path.size()<2:return
	var tangent:Vector2=(path[1]-path[0]).normalized()
	var reference:=_road_reference(path[0],tangent)
	draft_reference=reference.direction
	if reference.found:
		draft_angle_name="夹角"
		draft_angle=roundi(rad_to_deg(absf(draft_reference.angle_to(tangent))))
	else:
		draft_angle_name="方位角"
		draft_angle=posmod(roundi(rad_to_deg(atan2(tangent.x,-tangent.y))),360)

func _update_committed_grid()->void:
	if not is_instance_valid(committed_grid):return
	committed_grid.visible=(is_road_tool() and road_structure=="surface") or is_zone_tool() or BUILD_TYPES.has(tool)
	if not committed_grid.visible:
		zone_cells.clear();zone_buckets.clear();zone_sides.clear();committed_grid.mesh=null;committed_lot_count=0;return
	lot_builder.prepare(roads)
	lot_builder.zone_colors.clear()
	for id in zones:lot_builder.zone_colors[id]=ZONE_TYPES.get(zones[id].kind,Color.WHITE)
	lot_builder.begin()
	for i in range(roads.size()):
		if str(roads[i].get("structure","surface"))!="surface":continue
		lot_builder.add_path(ROAD_GEOMETRY.points(roads[i]),float(roads[i].width),i,buildings,str(roads[i].kind))
	zone_cells=lot_builder.cells.duplicate(true)
	zone_buckets.clear();zone_sides.clear()
	for cell in zone_cells:
		var key:=_zone_key(cell.center)
		if not zone_buckets.has(key):zone_buckets[key]=[]
		zone_buckets[key].append(cell)
		var side_key:="%d:%d"%[cell.road,cell.side]
		if not zone_sides.has(side_key):zone_sides[side_key]={}
		zone_sides[side_key][Vector2i(cell.station,cell.row)]=cell
	committed_lot_count=lot_builder.cell_count
	committed_grid.mesh=lot_builder.mesh()

func _update_draft_grid()->void:
	draft_grid.visible=is_road_tool() and road_structure=="surface" and draft_path.size()>1
	if not draft_grid.visible:
		draft_grid.mesh=null;draft_lot_count=0;return
	# Use one spatial claim index for the existing AND provisional road cells.
	# Existing grid is re-cut around the preview, so crossing grids never stack.
	var all:=roads.duplicate()
	var encoded:Array=[]
	for p in draft_path:encoded.append(_ary(p))
	all.append({"a":encoded[0],"b":encoded[-1],"path":encoded,"width":ROAD_TYPES[tool].width,"kind":tool})
	lot_builder.prepare(all);lot_builder.begin()
	for i in range(roads.size()):
		if str(roads[i].get("structure","surface"))!="surface":continue
		lot_builder.add_path(ROAD_GEOMETRY.points(roads[i]),float(roads[i].width),i,buildings,str(roads[i].kind))
	committed_grid.mesh=lot_builder.mesh()
	lot_builder.begin(false)
	if float(draft_result.get("length",0))<=1800:
		lot_builder.add_path(draft_path,float(ROAD_TYPES[tool].width),roads.size(),buildings,tool)
	draft_lot_count=lot_builder.cell_count;draft_grid.mesh=lot_builder.mesh()

func _draw_distance_guides(path:Array[Vector2])->void:
	var travelled:=0.0;var step:=maxf(25.0,float(draft_result.get("length",0))/48.0);var next:=step
	for i in range(path.size()-1):
		var a:=path[i];var b:=path[i+1];var length:=a.distance_to(b)
		while next<travelled+length-5:
			var p:=a.lerp(b,(next-travelled)/length)
			var direction:Vector2=(b-a).normalized();var normal:=Vector2(-direction.y,direction.x)
			var half:float=ROAD_TYPES[tool].width*0.5+2.5
			_path_band(draft_visual,[p-normal*half,p+normal*half],0.40,Color("#e4f2cb"),0,1.25,false,false,true)
			_guide_dot(p+normal*half)
			_guide_dot(p-normal*half)
			next+=step
		travelled+=length
	# Alignment guide to an existing nearby endpoint in a common world axis.
	var end:Vector2=path[-1]
	var best:=INF;var target:Variant=null
	for r in roads:
		for q in [ROAD_GEOMETRY.points(r)[0],ROAD_GEOMETRY.points(r)[-1]]:
			var d:float=end.distance_to(q)
			if d>10 and d<350 and d<best and (absf(end.x-q.x)<4 or absf(end.y-q.y)<4):
				best=d;target=q
	if target is Vector2:
		_path_band(draft_visual,ROAD_GEOMETRY.densify([end,target]),0.42,Color("#d9eac4"),0,1.1,false,false,true,true)

func _guide_dot(p:Vector2)->void:
	var mesh:=CylinderMesh.new();mesh.top_radius=1.25;mesh.bottom_radius=1.25;mesh.height=0.2;mesh.radial_segments=10
	var node:=MeshInstance3D.new();node.mesh=mesh;node.position=Vector3(p.x,terrain.surface_height_at(p.x,p.y)+1.8,p.y);node.material_override=_mat(Color("#f5e7b4"),true);draft_visual.add_child(node)
func _draw_angle_guide(path:Array[Vector2])->void:
	if float(draft_result.get("length",0))<35:return
	var tangent:Vector2=(path[1]-path[0]).normalized()
	var center:=path[0]
	var angle:=draft_reference.angle_to(tangent)
	var radius:=clampf(float(draft_result.length)*0.14,15,30)
	var points:Array[Vector2]=[]
	var segments:=maxi(3,ceili(absf(angle)*12))
	for i in range(segments+1):
		points.append(center+draft_reference.rotated(angle*float(i)/segments)*radius)
	if absf(angle)>0.05:
		_path_band(draft_visual,points,0.7,Color("#fff4c8"),0,1.3,false,false,true)
	_path_band(draft_visual,[center,center+draft_reference*radius],0.45,Color("#fff4c8"),0,1.2,false,false,true)

func _draft_dot(p:Vector2,color:Color)->void:
	var mesh:=CylinderMesh.new();mesh.top_radius=4;mesh.bottom_radius=4;mesh.height=0.5;mesh.radial_segments=20
	var node:=MeshInstance3D.new();node.mesh=mesh
	node.position=Vector3(p.x,maxf(terrain.surface_height_at(p.x,p.y),terrain.WATER_LEVEL)+3.2,p.y)
	node.material_override=_mat(color,true);draft_visual.add_child(node)

func confirm_draft()->bool:
	if draft_path.size()<2:return false
	var path:=draft_path.duplicate()
	if not place_road_path(path,tool,road_structure):return false
	clear_draft(false)
	changed.emit()
	return true

func _validate_road(path:Array[Vector2],kind:String,structure:String="surface")->Dictionary:
	var length:float=ROAD_GEOMETRY.length(path)
	var result:={"ok":false,"reason":"","length":length,"cost":0,"bridge":structure=="bridge","structure":structure,"affected_buildings":[],"affected_zones":[],"affected_plots":[],"conflict_shapes":[],"demolish_count":0}
	if not ROAD_TYPES.has(kind) or path.size()<2 or not _land(path[0]) or not _land(path[-1]):
		result.reason="道路两端必须位于陆地";return result
	if length<14 or length>1800:
		result.reason="道路长度须在14至1800米之间";return result
	var width:float=ROAD_TYPES[kind].width
	result.cost=ceili(length*float(ROAD_TYPES[kind].price)*(2.4 if structure=="bridge" else (3.2 if structure=="tunnel" else 1.0)))+(700 if structure!="surface" else 0)
	if structure!="surface" and length<90:result.reason="桥梁与隧道至少需要90米";return result
	for i in range(1,path.size()-1):
		var a:Vector2=path[i]-path[i-1]
		var b:Vector2=path[i+1]-path[i]
		var angle:=absf(a.angle_to(b))
		if angle>0.03 and minf(a.length(),b.length())/angle<width*0.65:
			result.reason="曲线过急，请减小弯度";return result
	# Surface roads can clear only their own footprint; tunnels/bridges only
	# conflict at their approaches. Keep planned demolition non-destructive until ✓.
	var conflict_path:=ROAD_GEOMETRY.densify(path,5.0)
	if structure!="surface":
		var entrance:Array[Vector2]=[]
		for p in conflict_path:
			if p.distance_to(path[0])<27.0 or p.distance_to(path[-1])<27.0:entrance.append(p)
		conflict_path=entrance
	var width_margin:=width*0.5
	for i in range(buildings.size()):
		var building:Dictionary=buildings[i]
		var polygon:=_footprint(_point(building),_building_size(str(building.kind)),float(building.get("rotation",0.0)))
		if _corridor_hits(polygon,conflict_path,width_margin+0.25,structure!="surface"):
			result.affected_buildings.append(i);result.conflict_shapes.append({"polygon":polygon,"radius":width_margin+0.25})
	var station_cache:Dictionary={}
	for id in zones:
		var z:Dictionary=zones[id];var point:=Vector2(z.x,z.z)
		var polygon:=_footprint(point,Vector2.ONE*float(z.size),float(z.rotation))
		var parts:=str(id).split(":")
		var road_id:=int(z.get("road",-1))
		if parts.size()==4 and road_id>=0 and road_id<roads.size():
			var r:Dictionary=roads[road_id]
			if not station_cache.has(road_id):station_cache[road_id]=LOTS._stations(ROAD_GEOMETRY.points(r),float(z.size))
			var stations:Array[Vector2]=station_cache[road_id]
			var station:=int(parts[2]);var row:=int(parts[3]);var side:=float(parts[1])
			if station>=0 and station+1<stations.size():
				var n1:=LOTS._normal(stations,station)*side;var n2:=LOTS._normal(stations,station+1)*side
				var inner:=float(r.width)*0.5+0.65+float(z.size)*row
				var outer:=inner+float(z.size)
				polygon=[stations[station]+n1*inner,stations[station+1]+n2*inner,stations[station+1]+n2*outer,stations[station]+n1*outer]
		if _corridor_hits(polygon,conflict_path,width_margin,structure!="surface"):
			result.affected_zones.append(id);result.conflict_shapes.append({"polygon":polygon,"radius":width_margin})
	var affected:Dictionary={}
	for id in result.affected_zones:affected[id]=true
	for id in development.plots:
		var plot:Dictionary=development.plots[id]
		for cell in plot.cells:
			if affected.has(cell):
				result.affected_plots.append(id);break
	result.demolish_count=result.affected_buildings.size()+result.affected_plots.size()
	for road in roads:
		var existing:=ROAD_GEOMETRY.points(road)
		var same_end:bool=(existing[0].distance_to(path[0])<3 and existing[-1].distance_to(path[-1])<3) or (existing[-1].distance_to(path[0])<3 and existing[0].distance_to(path[-1])<3)
		var sample:Vector2=path[0].lerp(path[-1],0.5) if path.size()==2 else path[path.size()/2]
		if same_end and str(road.get("structure","surface"))==structure and ROAD_GEOMETRY.distance(sample,existing)<5:
			result.reason="此处已有道路";return result
	var samples:=ROAD_GEOMETRY.densify(path,10)
	var last_y:float=terrain.surface_height_at(samples[0].x,samples[0].y)
	for j in range(1,samples.size()):
		var p:=samples[j]
		if not _inside(p):result.reason="道路超出地图";return result
		var h:float=terrain.surface_height_at(p.x,p.y)
		if h<terrain.WATER_LEVEL+0.5 and structure=="surface":result.bridge=true
		if structure=="surface" and absf(h-last_y)>samples[j].distance_to(samples[j-1])*0.38 and h>terrain.WATER_LEVEL+6 and last_y>terrain.WATER_LEVEL+6:
			result.reason="地形过陡，请调整道路路线";return result
		last_y=h
	if structure=="surface" and result.bridge:result.cost+=500
	if funds<int(result.cost):result.reason="资金不足";return result
	result.ok=true
	return result

func place_road(a:Vector2,b:Vector2,kind:String)->bool:
	return place_road_path([a,b],kind)

func _hits_path(p:Vector2,radius:float,path:Array[Vector2],structure:String)->bool:
	if structure=="surface":return ROAD_GEOMETRY.distance(p,path)<radius
	for point in path:
		if p.distance_to(point)<radius:return true
	return false

func _conflict_at(p:Vector2,result:Dictionary)->bool:
	for shape in result.get("conflict_shapes",[]):
		if _point_polygon_distance(p,shape.polygon)<float(shape.radius):return true
	return false

func place_road_path(path:Array[Vector2],kind:String,structure:String="surface")->bool:
	var result:=_validate_road(path,kind,structure)
	if not result.ok:
		_set_status(result.reason);return false
	var encoded:Array=[]
	for p in path:encoded.append(_ary(p))
	var demolished:=_demolish_road_conflicts(result)
	roads.append({"a":_ary(path[0]),"b":_ary(path[-1]),"path":encoded,"width":ROAD_TYPES[kind].width,"kind":kind,"bridge":result.bridge,"structure":structure,"cost":result.cost,"oneway":ROAD_TYPES[kind].oneway,"highway":ROAD_TYPES[kind].highway,"utilities":true})
	funds-=int(result.cost);history.append(demolished if not demolished.is_empty() else "road")
	_rebuild()
	_set_status("已建设 %d 米%s  −%d · 拆除 %d"%[roundi(float(result.length)),"隧道" if structure=="tunnel" else ("桥梁" if result.bridge else "道路"),int(result.cost),int(result.demolish_count)])
	return true

# Manual building IDs are indexed in older saves. Shift only surviving IDs,
# never accidentally transfer residents/jobs to a different building.
func _remap_manual_ids(mapping:Dictionary)->void:
	civic.remap_manual(mapping)
	for id in demography.households.keys():
		var family:Dictionary=demography.households[id]
		var home:=str(family.home)
		if home.begins_with("m:"):
			if not mapping.has(home):
				demography.moved_out+=family.members.size();demography.households.erase(id);continue
			family.home=mapping[home]
		for person in family.members:
			var job:=str(person.get("job",""))
			if job.begins_with("m:"):person.job=mapping.get(job,"")
			for key in ["school","destination"]:
				var value:=str(person.get(key,""))
				if value.begins_with("m:"):person[key]=mapping.get(value,"")
	for i in range(demography.pending.size()-1,-1,-1):
		var trip:Dictionary=demography.pending[i];var home:=str(trip.home)
		if home.begins_with("m:"):
			if not mapping.has(home):demography.pending.remove_at(i)
			else:trip.home=mapping[home]
	var deaths:Dictionary={}
	for id in demography.death_events:
		var key:String=str(id)
		if key.begins_with("m:"):key=str(mapping.get(key,""))
		if not key.is_empty():deaths[key]=demography.death_events[id]
	demography.death_events=deaths
	demography.arrival_cooldown.clear()

func _demolish_road_conflicts(result:Dictionary)->Dictionary:
	if result.affected_buildings.is_empty() and result.affected_zones.is_empty():return {}
	var action:={"kind":"road_demolition","prior_buildings":buildings.duplicate(true),"mapping":{},"zones":{},"plots":{}}
	var damaged:Dictionary={}
	for id in result.affected_buildings:damaged[int(id)]=true
	if not damaged.is_empty():
		var surviving:Array=[]
		for i in range(buildings.size()):
			if damaged.has(i):
				if CIVIC_DATA.has(str(buildings[i].kind)):civic.remove_building(buildings[i])
			else:
				action.mapping["m:%d"%i]="m:%d"%surviving.size();surviving.append(buildings[i])
		_remap_manual_ids(action.mapping);buildings=surviving
	var erase:Dictionary={}
	for id in result.affected_zones:erase[id]=true
	for id in result.affected_plots:
		if not development.plots.has(id):continue
		action.plots[id]=development.plots[id].duplicate(true)
		for cell in development.plots[id].cells:erase[cell]=true
		development.plots.erase(id)
	for id in erase:
		if zones.has(id):action.zones[id]=zones[id].duplicate(true);zones.erase(id)
	return action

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

func _shore_location(p:Vector2,kind:String)->Dictionary:
	var side:=1.0 if p.x>=terrain.river_x(p.y) else -1.0
	var z:=p.y
	var x:float=terrain.river_x(z)+side*terrain.river_width(z)
	var slope:float=(terrain.river_x(z+3.0)+side*terrain.river_width(z+3.0)-terrain.river_x(z-3.0)-side*terrain.river_width(z-3.0))/6.0
	var outward:=Vector2(side,-slope*side).normalized()
	var point:=Vector2(x,z)+outward*float(FACILITIES.SHORE[kind])
	var front:=-outward
	return {"point":point,"rotation":atan2(front.x,front.y),"shore":Vector2(x,z)}

func _building_size(kind:String)->Vector2:
	if CIVIC_DATA.has(kind):return CIVIC_DATA.TYPES[kind].size
	if FACILITIES.has(kind):return FACILITIES.size_for(kind)
	return {"house":Vector2(17,17),"shop":Vector2(25,22),"factory":Vector2(33,30)}.get(kind,Vector2(20,20))

func _footprint(p:Vector2,size:Vector2,angle:float,margin:float=0.0)->Array:
	var half:=size*0.5+Vector2.ONE*margin
	var out:Array=[]
	for corner in [Vector2(-half.x,-half.y),Vector2(half.x,-half.y),Vector2(half.x,half.y),Vector2(-half.x,half.y)]:out.append(p+corner.rotated(-angle))
	return out

func _point_polygon_distance(p:Vector2,polygon:Array)->float:
	if Geometry2D.is_point_in_polygon(p,PackedVector2Array(polygon)):return 0.0
	var d:=INF
	for i in range(polygon.size()):d=minf(d,_dist(p,polygon[i],polygon[(i+1)%polygon.size()]))
	return d

func _corridor_hits(poly:Array,path:Array[Vector2],radius:float,points_only:bool=false)->bool:
	if path.is_empty():return false
	var bounds:=Rect2(poly[0],Vector2.ZERO)
	for p in poly:bounds=bounds.expand(p)
	bounds=bounds.grow(radius)
	var route_bounds:=Rect2(path[0],Vector2.ZERO)
	for p in path:route_bounds=route_bounds.expand(p)
	if not bounds.intersects(route_bounds.grow(0.1),true):return false
	for p in path:
		if _point_polygon_distance(p,poly)<radius:return true
	if points_only:return false
	for i in range(path.size()-1):
		for j in range(poly.size()):
			if Geometry2D.segment_intersects_segment(path[i],path[i+1],poly[j],poly[(j+1)%poly.size()]) is Vector2:return true
			if _dist(poly[j],path[i],path[i+1])<radius:return true
	return false

func _validate_building(p:Vector2,kind:String,grid_required:bool=false)->Dictionary:
	var result:={"ok":false,"reason":"此处不能放置建筑","point":p,"rotation":0.0,"cost":0}
	if not BUILD_TYPES.has(kind) or not _inside(p):return result
	var cost:int=BUILD_TYPES[kind].cost;result.cost=cost
	var shoreline:=FACILITIES.is_shore(kind)
	var shore_face:Dictionary={}
	if shoreline:
		var shore_distance:float=absf(absf(p.x-terrain.river_x(p.y))-terrain.river_width(p.y))
		if shore_distance>130:result.reason="请点击河岸附近";return result
		shore_face=_shore_location(p,kind);p=shore_face.point
	elif not _land(p):return result
	var radius:float=BUILD_TYPES[kind].radius
	var face:=_building_face(p)
	var rotation:float=shore_face.rotation if shoreline else face.rotation
	result.point=p;result.rotation=rotation
	if absf(p.x)+radius>2985 or absf(p.y)+radius>2985:
		result.reason="建筑超出地图";return result
	var h:float=terrain.surface_height_at(p.x,p.y)
	var footprint:=_footprint(p,_building_size(kind),rotation,0.5)
	if not shoreline:
		for q in footprint:
			if not _land(q) or absf(terrain.surface_height_at(q.x,q.y)-h)>7:
				result.reason="地块不平坦或靠近水面";return result
	else:
		var landward:Vector2=(p-Vector2(shore_face.shore)).normalized()
		if terrain.surface_height_at(p.x+landward.x*14,p.y+landward.y*14)>terrain.WATER_LEVEL+3.5:
			result.reason="河岸过陡，请选择平缓位置";return result
	for building in buildings:
		var other:=_footprint(_point(building),_building_size(str(building.kind)),float(building.get("rotation",0.0)),0.5)
		if LOTS.overlaps(footprint,other):
			result.reason="与现有建筑重叠";return result
	for z in zones.values():
		if LOTS.overlaps(footprint,_footprint(Vector2(z.x,z.z),Vector2.ONE*float(z.size),float(z.rotation))):
			result.reason="与规划建筑重叠";return result
	var near_road:=false
	for road in roads:
		if str(road.get("structure","surface"))!="surface":continue
		var path:=ROAD_GEOMETRY.points(road)
		if _corridor_hits(footprint,path,float(road.width)*0.5+0.35):
			result.reason="建筑不能覆盖道路";return result
		var distance:=ROAD_GEOMETRY.distance(p,path)
		if distance<radius+float(road.width)*0.5+55 and not str(road.kind).begins_with("highway"):
			near_road=true
	if kind=="pump":
		var shore:float=absf(p.x-terrain.river_x(p.y))-terrain.river_width(p.y)
		if shore<15 or shore>115:result.reason="取水站必须放在河岸附近";return result
	elif not shoreline and not near_road:result.reason="请先建设附近道路";return result
	if grid_required:
		var grid_ok:=false
		var entry:Vector2=p+Vector2(sin(rotation),cos(rotation))*_building_size(kind).y*0.5
		for cell in zone_cells:
			if int(cell.row)!=0:continue
			if int(cell.road)==int(face.road) and Vector2(cell.center).distance_to(entry)<maxf(18.0,_building_size(kind).x*0.5+10.0):
				grid_ok=true;break
			if shoreline and Vector2(cell.center).distance_to(p)<radius+48.0:grid_ok=true;break
		if not grid_ok:result.reason="需要连接道路网格";return result
	if funds<cost:result.reason="资金不足";return result
	result.ok=true;result.reason="确认放置";return result

func place_building(p:Vector2,kind:String)->bool:
	var result:=_validate_building(p,kind)
	if not result.ok:_set_status(result.reason);return false
	p=result.point
	var cost:int=result.cost
	buildings.append({"x":p.x,"z":p.y,"kind":kind,"radius":BUILD_TYPES[kind].radius,"cost":cost,"rotation":result.rotation})
	funds-=cost;history.append("building")
	_rebuild()
	var extra:=""
	if CIVIC_DATA.has(kind):extra=" · "+civic.description(buildings.size()-1)
	if UTILITIES.SOURCE_CAP.has(kind):extra=" · "+str(utilities.facility_state.get(buildings.size()-1,{}).get("reason",""))
	_set_status("已放置%s  −%d%s"%[_building_name(kind),cost,extra])
	return true

func is_placement_tool()->bool:
	return BUILD_TYPES.has(tool) or tool=="toll"

func clear_placement(notify:bool=true)->void:
	placement_result={};placement_point=null;placement_kind=""
	if is_instance_valid(placement_visual):
		for child in placement_visual.get_children():placement_visual.remove_child(child);child.queue_free()
	if notify:_set_status("已取消放置")

func _toll_result(p:Vector2)->Dictionary:
	var result:={"ok":false,"reason":"收费站须放在四车道高速公路直线段","point":p,"rotation":0.0,"road":-1,"cost":6000}
	var best:=35.0
	for i in range(roads.size()):
		var r:Dictionary=roads[i]
		if r.kind!="highway_4" or str(r.get("structure","surface"))!="surface" or bool(r.bridge):continue
		var st:=ROAD_GEOMETRY.station(p,ROAD_GEOMETRY.points(r))
		if float(st.distance)>=best or float(st.along)<35 or float(st.length)-float(st.along)<35:continue
		var ahead:=ROAD_GEOMETRY.station(Vector2(st.point)+Vector2(st.direction)*22,ROAD_GEOMETRY.points(r))
		var behind:=ROAD_GEOMETRY.station(Vector2(st.point)-Vector2(st.direction)*22,ROAD_GEOMETRY.points(r))
		if absf(Vector2(ahead.direction).dot(behind.direction))<0.985:continue
		best=float(st.distance);result.road=i;result.point=st.point;result.rotation=atan2(st.direction.x,st.direction.y)
	if int(result.road)<0:return result
	for j in junctions:
		if Vector2(j.p).distance_to(result.point)<45:result.reason="收费站需远离交叉口";return result
	for t in tolls:
		if Vector2(t.x,t.z).distance_to(result.point)<100:result.reason="与现有收费站过近";return result
	if funds<int(result.cost):result.reason="资金不足";return result
	result.ok=true;result.reason="确认建设收费站";return result

func _draw_toll(parent:Node3D,t:Dictionary,local_model:bool=false)->Node3D:
	var site:=Node3D.new();parent.add_child(site)
	if not local_model:
		var point:=Vector2(t.x,t.z);site.position=Vector3(point.x,_road_y(point,false),point.y);site.rotation.y=float(t.rotation)
	for x in [-13.1,-6.0,0.0,6.0,13.1]:
		_box(site,Vector3(x,0.4,0),Vector3(0.9,0.8,12.0),Color("#a6aca7"))
		_box(site,Vector3(x,2.7,0),Vector3(0.65,5.4,0.75),Color("#d3d7d1"))
		if absf(x)<10:
			_box(site,Vector3(x,1.7,-2.5),Vector3(1.3,2.6,2.2),Color("#e2e2d4"))
			_box(site,Vector3(x,2.20,-1.34),Vector3(1.1,0.7,0.12),Color("#517f93"))
	_box(site,Vector3(0,6.0,0),Vector3(29,0.75,10),Color("#476d84"))
	_box(site,Vector3(0,5.5,-5.15),Vector3(28,0.55,0.3),Color("#b4c9d1"))
	for x in [-9.5,-3.1,3.1,9.5]:
		_box(site,Vector3(x,5.2,-5.0),Vector3(1.5,0.7,0.2),Color("#60dc9f"))
		_box(site,Vector3(x,5.2,5.0),Vector3(1.5,0.7,0.2),Color("#60dc9f"))
	return site

func preview_placement(raw:Vector2)->void:
	if not is_placement_tool():return
	placement_point=raw
	var result:=_toll_result(raw) if tool=="toll" else _validate_building(_snap_build_lot(raw,tool),tool,true)
	placement_result=result
	if placement_kind!=tool or placement_visual.get_child_count()==0:
		for child in placement_visual.get_children():placement_visual.remove_child(child);child.queue_free()
		placement_kind=tool
		if tool=="toll":_draw_toll(placement_visual,{},true)
		else:
			var model:Node3D=CIVIC_MODELS.instance_for(tool) if CIVIC_DATA.has(tool) else (FACILITIES.instance_for(tool) if FACILITIES.has(tool) else null)
			if model!=null:placement_visual.add_child(model)
			else:_box(placement_visual,Vector3(0,4,0),Vector3(_building_size(tool).x,8,_building_size(tool).y),Color("#c5ccbf"))
		var size:=Vector2(28,12) if tool=="toll" else _building_size(tool)
		_box(placement_visual,Vector3(0,-0.04,0),Vector3(size.x+0.8,0.12,size.y+0.8),Color("#9eb29b"))
	var point:Vector2=result.point
	placement_visual.position=Vector3(point.x,maxf(terrain.surface_height_at(point.x,point.y),terrain.WATER_LEVEL)+0.65,point.y)
	placement_visual.rotation.y=float(result.rotation)
	var tint:=StandardMaterial3D.new();tint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	tint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	tint.albedo_color=Color(0.30,0.92,0.62,0.31) if result.ok else Color(1.0,0.19,0.17,0.50)
	for mesh in placement_visual.find_children("*","MeshInstance3D",true,false):
		mesh.material_overlay=tint;mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_set_status("%s · 费用 %d · %s"%["收费站" if tool=="toll" else _building_name(tool),int(result.cost),str(result.reason)])

func confirm_placement()->bool:
	if placement_point==null or not is_placement_tool():return false
	preview_placement(placement_point)
	if not bool(placement_result.get("ok",false)):return false
	var result:=placement_result.duplicate()
	if tool=="toll":
		var point:Vector2=result.point
		tolls.append({"x":point.x,"z":point.y,"road":result.road,"rotation":result.rotation,"cost":result.cost,"fee":12,"passed":0})
		funds-=int(result.cost);history.append("toll")
		clear_placement(false);_rebuild();_set_status("收费站已建设 · 每车收费 12");return true
	var kind:=tool
	clear_placement(false)
	return place_building(result.point,kind)

func undo()->void:
	if placement_point!=null:
		clear_placement();return
	if draft_start!=null:
		clear_draft();return
	if history.is_empty():
		_set_status("没有可撤销的建设");return
	var action=history.pop_back()
	if action is Dictionary and action.get("kind","")=="terrain":
		if not terrain.edits.is_empty():terrain.edits.pop_back();terrain.refresh_edit_mesh();funds+=int(action.cost)
		_rebuild();_set_status("已撤销地形修改");return
	if action is Dictionary and action.get("kind","")=="transit":
		if urban.lines.has(action.id):urban.remove_line(self,action.id);funds+=int(action.cost)
		_rebuild();_set_status("已撤销交通线路");return
	if action is Dictionary and action.get("kind","")=="road_demolition":
		if not roads.is_empty():
			var r:Dictionary=roads.pop_back();funds+=int(r.cost)
		if not action.mapping.is_empty():
			var inverse:Dictionary={}
			for id in action.mapping:inverse[action.mapping[id]]=id
			_remap_manual_ids(inverse);buildings=action.prior_buildings
		elif action.prior_buildings.size()>buildings.size():buildings=action.prior_buildings
		for id in action.zones:zones[id]=action.zones[id]
		for id in action.plots:development.plots[id]=action.plots[id]
		_rebuild();_set_status("已撤销道路及其拆除");return
	if str(action)=="toll":
		if not tolls.is_empty():funds+=int(tolls.pop_back().cost)
		_rebuild();_set_status("已撤销收费站");return
	if action is Dictionary and action.get("kind","")=="zone":
		var affected:Dictionary={};var dirty_changes:Dictionary={}
		for id in action.old:dirty_changes[id]=zones.get(id,action.old[id])
		for id in development.plots.keys():
			for cell in development.plots[id].cells:
				if action.old.has(cell):
					affected[id]=development.plots[id];development.plots.erase(id);break
		for id in action.get("prior_plots",{}):development.plots[id]=action.prior_plots[id]
		for id in action.old:
			if action.old[id]==null:zones.erase(id)
			else:zones[id]=action.old[id]
		_rebuild_zones(dirty_changes,affected,true);_set_status("已撤销分区");return
	var kind:String=str(action)
	var target:Array=roads if kind=="road" else (pipes if kind=="pipe" else (power_lines if kind=="power_line" else buildings))
	if not target.is_empty():
		var data:Dictionary=target.pop_back()
		if kind=="building" and CIVIC_DATA.has(str(data.kind)):civic.remove_building(data)
		funds+=int(data.cost)
	anchor=null;_remove_marker()
	_rebuild()
	_set_status("已撤销上一步建设")

func snapshot()->Dictionary:
	return {"funds":funds,"tolls":tolls.duplicate(true),"toll_revenue":toll_revenue,"roads":roads.duplicate(true),"pipes":pipes.duplicate(true),"power_lines":power_lines.duplicate(true),"utility_storage":utilities.snapshot(),"buildings":buildings.duplicate(true),"history":history.duplicate(true),"zones":zones.duplicate(true),"development":development.snapshot(),"demography":demography.snapshot(),"fuel_billed_hour":fuel_billed_hour,"fuel_enabled":fuel_enabled,"economy":economy.snapshot(),"civic":civic.snapshot(),"society":society.snapshot(),"urban":urban.snapshot(),"terrain_edits":terrain.edits.duplicate(true),"time_speed":time_speed}

func restore(data:Dictionary)->void:
	road_signature=-1
	funds=clampi(int(data.get("funds",START_FUNDS)),0,100000000)
	roads=data.get("roads",[]) if data.get("roads",[]) is Array else []
	tolls=data.get("tolls",[]) if data.get("tolls",[]) is Array else []
	toll_revenue=int(data.get("toll_revenue",0))
	pipes=data.get("pipes",[]) if data.get("pipes",[]) is Array else []
	power_lines=data.get("power_lines",[]).duplicate(true);utilities.restore(data.get("utility_storage",{}))
	buildings=data.get("buildings",[]) if data.get("buildings",[]) is Array else []
	history=data.get("history",[]) if data.get("history",[]) is Array else []
	zones=data.get("zones",{}) if data.get("zones",{}) is Dictionary else {}
	migrating_zones=not data.has("development") and not zones.is_empty()
	development.restore(data.get("development",{}))
	demography.restore(data.get("demography",{}))
	economy.restore(data.get("economy",{}),demography)
	civic.restore(data.get("civic",{}),demography.day)
	society.restore(data.get("society",{}));demography.market_signals=society.market_signals.duplicate()
	urban.restore(data.get("urban",{}));terrain.restore_edits(data.get("terrain_edits",[]))
	time_speed=clampi(int(data.get("time_speed",1)),0,3)
	fuel_billed_hour=int(data.get("fuel_billed_hour",-1));fuel_enabled=bool(data.get("fuel_enabled",true))
	_rebuild()

func _seed_road(path:Array[Vector2],kind:String)->void:
	var encoded:Array=[]
	for p in path:encoded.append(_ary(p))
	var spec:Dictionary=ROAD_TYPES[kind]
	roads.append({"a":encoded[0],"b":encoded[-1],"path":encoded,"width":spec.width,"kind":kind,"bridge":false,"cost":0,"oneway":spec.oneway,"highway":spec.highway,"utilities":true,"starter":true})

func seed_external_roads()->void:
	if not roads.is_empty():return
	economy.initialize(demography)
	# Free highway traverses the entire east bank; its boundary ends are the gateways.
	_seed_road([Vector2(1520,-2995),Vector2(1480,-1800),Vector2(1420,-800),Vector2(1420,0),Vector2(1510,1300),Vector2(1600,2995)],"highway_4")
	_seed_road([Vector2(1420,0),Vector2(1340,45),Vector2(1250,160)],"highway_2")
	_seed_road([Vector2(1250,160),Vector2(850,160)],"road_small")
	_rebuild()

func _calculate_water()->void:
	var completed:=development.completed_plots()
	var resident_loads:Dictionary={}
	var worker_loads:Dictionary={}
	for family in demography.households.values():
		resident_loads[family.home]=int(resident_loads.get(family.home,0))+family.members.size()
		for person in family.members:
			var job:String=person.get("job","")
			if not job.is_empty():worker_loads[job]=int(worker_loads.get(job,0))+1
	utilities.rebuild(network,roads,pipes,buildings,completed,BUILD_TYPES,demography.day,demography.hour,fuel_enabled,resident_loads,worker_loads,power_lines)
	water_capacity=utilities.capacity.x;water_used=utilities.used.x
	sewage_capacity=utilities.capacity.y;sewage_used=utilities.used.y
	electricity_capacity=utilities.capacity.z;electricity_used=utilities.used.z
	powered_pipes.assign(utilities.pipe_power)
	supplied.clear();watered=0;population=0
	for i in range(buildings.size()):
		var b:Dictionary=buildings[i]
		var service:Array=utilities.manual_service[i]
		supplied.append(bool(service[0]))
		if UTILITIES.SOURCE_CAP.has(b.kind):continue
		if service[0]:watered+=1
		population+=int(BUILD_TYPES.get(b.kind,{"population":0}).population)
	for id in completed:
		var z:Dictionary=completed[id]
		var service:Array=utilities.zone_service.get(id,[false,false,false])
		if service[0]:watered+=1
		if z.kind=="res_low":population+=maxi(4,roundi(float(z.cells.size())*3.5))
		elif z.kind=="res_high":population+=roundi(float(z.cells.size())*16.0)
	demography.reconcile(completed,buildings,network,utilities,development.plots)
	population=demography.capacity
	demography.district_bonuses.clear();demography.district_rent.clear()
	for id in demography.homes:
		var h:Dictionary=demography.homes[id];var pos:=_point(h)
		demography.district_bonuses[id]=(5 if urban.policy(pos,"green") else 0)+(4 if urban.policy(pos,"low_tax") else 0)
		demography.district_rent[id]=maxi(1,roundi(float(urban.property.get(id,{}).get("value",40))/18.0))
	civic.rebuild(self)
	society.reconcile(self)
	_refresh_alert_data()

func _alert_mask(service:Array)->int:
	var mask:=0
	for k in range(3):
		if k>=service.size() or not service[k]:mask|=1<<k
	return mask

func _manual_alert_height(kind:String)->float:
	return float({"house":12,"shop":13,"factory":27,"wind":79,"diesel":27,"intake":10,"water_house":12,"water_tower":27,"coal":42,"outfall":10,"recycling":12,"pump":10,"sewage":10,"power":20,"hospital":21,"government":15,"university":22,"national_library":16,"fire_station":15}.get(kind,12))

func _plot_alert_height(z:Dictionary)->float:
	var v:=int(z.variant)
	if str(z.kind).ends_with("high") or z.kind=="office":return float(clampi(roundi(float(z.width)*float(z.depth)/180.0)+v+3,5,14))*3.2+8.0
	if z.kind=="res_low":return 10.0+float(v%3)*2.65
	if z.kind=="ind_low":return 15.0+float(v%3)*1.6
	return 8.0+float(v%3)*2.6

func _refresh_alert_data()->void:
	var next:Array=[];var counts:=Vector3i.ZERO
	for i in range(buildings.size()):
		var b:Dictionary=buildings[i];var mask:=0
		if UTILITIES.SOURCE_CAP.has(b.kind):
			var state:Dictionary=utilities.facility_state.get(i,{})
			if not state.get("active",false):
				if state.get("reason","")=="缺电" or b.kind in ["power","wind","diesel","coal"]:mask=4
				elif b.kind in ["sewage","outfall","recycling"]:mask=2
				else:mask=1
		else:mask=_alert_mask(utilities.manual_service[i])
		if mask==0:continue
		var pos:=_point(b)
		var deck:float=manual_decks.get(i,terrain.surface_height_at(pos.x,pos.y))
		next.append({"id":"m:%d"%i,"mask":mask,"point":Vector3(pos.x,deck+_manual_alert_height(b.kind),pos.y)})
		for k in range(3):
			if mask&(1<<k):counts[k]+=1
	for id in development.completed_plots():
		var z:Dictionary=development.plots[id]
		var mask:=_alert_mask(utilities.zone_service.get(id,[false,false,false]))
		if mask==0:continue
		var deck:float=plot_decks.get(id,terrain.surface_height_at(z.x,z.z))
		next.append({"id":id,"mask":mask,"point":Vector3(z.x,deck+_plot_alert_height(z),z.z)})
		for k in range(3):
			if mask&(1<<k):counts[k]+=1
	if utility_alert_records!=next:utility_alert_records=next;alert_revision+=1
	utility_alert_counts=counts
	_refresh_city_alerts()

func lot_info(id:String)->Dictionary:
	if id.begins_with("m:"):
		var i:=int(id.substr(2))
		if i>=0 and i<buildings.size():return buildings[i]
	return development.plots.get(id,{})

# Pick the actual 3D building volume, not just the ground below the camera ray.
func pick_building(origin:Vector3,direction:Vector3)->String:
	var best:=INF;var found:=""
	var lots:Dictionary=development.plots.duplicate()
	for i in range(buildings.size()):lots["m:%d"%i]=buildings[i]
	for id in lots:
		var manual:=str(id).begins_with("m:");var z:Dictionary=lots[id] if manual else ACCESS.geometry(lots[id])
		var center:=_point(z)
		var size:=_building_size(str(z.kind)) if manual else Vector2(float(z.width),float(z.depth))
		var ground:float=manual_decks.get(int(str(id).substr(2)),terrain.surface_height_at(center.x,center.y)) if manual else plot_decks.get(id,terrain.surface_height_at(center.x,center.y))
		var height:=_manual_alert_height(z.kind) if manual else (_plot_alert_height(z) if float(z.progress)>=1.0 else maxf(2.0,_plot_alert_height(z)*float(z.progress)))
		var basis:=Basis(Vector3.UP,float(z.get("rotation",0.0)))
		var transform:=Transform3D(basis,Vector3(center.x,ground,center.y))
		var local:=transform.affine_inverse()
		var bounds:=AABB(Vector3(-size.x*0.5,-0.5,-size.y*0.5),Vector3(size.x,height+1.0,size.y))
		var hit=bounds.intersects_ray(local*origin,local.basis*direction)
		if hit is Vector3:
			var distance:=origin.distance_to(transform*hit)
			if distance<best:best=distance;found=str(id)
	return found

func lot_name(id:String)->String:
	var z:=lot_info(id)
	if z.is_empty():return "建筑"
	var label:String=BUILD_TYPES.get(z.kind,{}).get("name",{"res_low":"低密住宅","res_high":"高密住宅","com_low":"低密商业","com_high":"高密商业","ind_low":"工业区","office":"办公楼"}.get(z.kind,str(z.kind)))
	if BUILD_TYPES.has(z.kind):label=_building_name(z.kind)
	return "%s %03d"%[label,posmod(hash(id),1000)]

func _city_warning(id:String,kind:String,detail:String)->Dictionary:
	var z:=lot_info(id)
	if z.is_empty():return {}
	var p:=_point(z)
	var deck:float=terrain.surface_height_at(p.x,p.y)
	var height:=_manual_alert_height(z.kind) if id.begins_with("m:") else _plot_alert_height(z)
	return {"id":id,"kind":kind,"title":lot_name(id),"detail":detail,"point":Vector3(p.x,deck+height+2,p.y)}

func _refresh_city_alerts()->void:
	var next:Array=[]
	var en_route:Dictionary={}
	for o in civic.orders:
		if o.phase=="outbound":en_route[str(o.home)+":"+str(o.kind)]=true
	# Iterate actual pending demand instead of checking every building twice.
	for key in civic.waiting_totals:
		var kind:=str(key).get_slice(":",0)
		var id:=str(key).substr(kind.length()+1)
		if not civic.targets.has(id):continue
		var n:int=civic.waiting_at(id,kind)
		if n<=0 or (kind=="garbage" and not civic.needs_collection(id)):continue
		var status:="等待设施或合法往返路线"
		if en_route.has(id+":"+kind):status="服务车辆正在前往"
		var capacity:int=civic.summary.get(kind,{}).get("capacity",0)
		if capacity<=0:status="无可用设施，请建设或扩容"+("垃圾站" if kind=="garbage" else "墓地或火葬场")
		var w:=_city_warning(id,kind,("垃圾积压 %d 单位"%n if kind=="garbage" else "待接运 %d 人"%n)+" · "+status)
		if not w.is_empty():next.append(w)
	for t in society.incidents:
		var id:String=str(t.get("home",""))
		if id.is_empty():continue
		var caption:String={"fire":"火情","security":"治安事件","health":"居民患病"}.get(t.kind,"服务事件")
		var w:=_city_warning(id,str(t.kind),caption+(" · 服务车辆正在前往" if t.get("dispatched",false) else " · 等待服务车辆"))
		if not w.is_empty():next.append(w)
	for id in urban.property:
		if not bool(urban.property[id].get("abandoned",false)):continue
		var w:=_city_warning(str(id),"abandoned","建筑已废弃 · 改善需求与公共服务，或拆除重建")
		if not w.is_empty():next.append(w)
	next.sort_custom(func(a,b):
		var priority:Dictionary={"fire":0,"health":1,"security":2,"death":3,"garbage":4,"abandoned":5}
		return int(priority.get(a.kind,6))<int(priority.get(b.kind,6)))
	if next!=city_alerts:city_alerts=next;city_alert_revision+=1

func _shortage_text(id:Variant)->String:
	var causes:Array=utilities.shortage_causes.get(id,[])
	var labels:=PackedStringArray()
	for k in range(mini(3,causes.size())):
		if not str(causes[k]).is_empty():labels.append(["缺水","排污","缺电"][k]+":"+str(causes[k]))
	return " · "+" ".join(labels) if not labels.is_empty() else ""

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

func _road_y(p:Vector2,bridge:bool,profile:Dictionary={})->float:
	var h:float=terrain.surface_height_at(p.x,p.y)+0.22
	var ground:=h
	if bridge:
		var shore:float=absf(p.x-terrain.river_x(p.y))-terrain.river_width(p.y)
		var blend:=1.0-smoothstep(20.0,95.0,shore)
		h=lerpf(h,maxf(h,terrain.WATER_LEVEL+8.0),blend)
	var structure:=str(profile.get("structure","surface"))
	if structure!="surface":
		var axis:Array[Vector2]=ROAD_GEOMETRY.points(profile)
		var st:=ROAD_GEOMETRY.station(p,axis)
		var ends:=minf(float(st.along),float(st.length)-float(st.along))
		var rise:=smoothstep(0.0,minf(50.0,float(st.length)*0.44),ends)
		if structure=="bridge":h=lerpf(ground,maxf(h+10.5,terrain.WATER_LEVEL+10.5),rise)
		else:h-=12.0*rise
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
		var p_y:float=maxf(terrain.surface_height_at(p.x,p.y),terrain.WATER_LEVEL)+elevation if water else _road_y(p,bridge)+elevation
		var q_y:float=maxf(terrain.surface_height_at(q.x,q.y),terrain.WATER_LEVEL)+elevation if water else _road_y(q,bridge)+elevation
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

func _junction_add(p:Vector2,width:float,bridge:bool,road_ids:Array=[])->void:
	for j in junctions:
		if p.distance_to(j.p)<3.0:
			j.width=maxf(j.width,width)
			j.bridge=bool(j.bridge) or bridge
			for id in road_ids:
				if not j.roads.has(id):j.roads.append(id)
			return
	junctions.append({"p":p,"width":width,"bridge":bridge,"roads":road_ids.duplicate()})

func _find_junctions()->void:
	junctions.clear()
	var paths:Array=[]
	for road in roads:paths.append(ROAD_GEOMETRY.points(road))
	for i in range(roads.size()):
		for j in range(i+1,roads.size()):
			var a:Array[Vector2]=paths[i];var b:Array[Vector2]=paths[j]
			var width:float=maxf(roads[i].width,roads[j].width)
			var bridge:bool=roads[i].bridge or roads[j].bridge
			var a_sep:=str(roads[i].get("structure","surface"))!="surface"
			var b_sep:=str(roads[j].get("structure","surface"))!="surface"
			for p in [a[0],a[-1]]:
				if ROAD_GEOMETRY.distance(p,b)<1.5 and (not b_sep or p.distance_to(b[0])<1.5 or p.distance_to(b[-1])<1.5):_junction_add(p,width,false if a_sep or b_sep else bridge,[i,j])
			for p in [b[0],b[-1]]:
				if ROAD_GEOMETRY.distance(p,a)<1.5 and (not a_sep or p.distance_to(a[0])<1.5 or p.distance_to(a[-1])<1.5):_junction_add(p,width,false if a_sep or b_sep else bridge,[i,j])
			if a_sep or b_sep:continue
			for k in range(a.size()-1):
				for m in range(b.size()-1):
					var hit=Geometry2D.segment_intersects_segment(a[k],a[k+1],b[m],b[m+1])
					if hit is Vector2:_junction_add(hit,width,bridge,[i,j])

	# Collect true incident arms, including the two halves of a crossing segment.
	for j in junctions:
		var arms:Array=[]
		for rid in j.roads:
			var road:Dictionary=roads[rid]
			var path:Array[Vector2]=paths[rid]
			for k in range(path.size()-1):
				var a:Vector2=path[k];var b:Vector2=path[k+1]
				if Geometry2D.get_closest_point_to_segment(j.p,a,b).distance_to(j.p)>1.6:continue
				for q in [a,b]:
					if q.distance_to(j.p)<0.8:continue
					var direction:Vector2=(q-j.p).normalized()
					var merged:=false
					for arm in arms:
						if direction.dot(arm.dir)>0.98:arm.width=maxf(arm.width,road.width);merged=true;break
					if not merged:arms.append({"dir":direction,"width":road.width,"highway":ROAD_TYPES[road.kind].highway})
		j.arms=arms
		j.through=arms.size()==2 and arms[0].dir.dot(arms[1].dir)<-0.985 and absf(arms[0].width-arms[1].width)<0.1 and arms[0].highway==arms[1].highway

func _near_junction(p:Vector2)->bool:
	for j in junctions:
		if not j.get("through",false) and p.distance_to(j.p)<float(j.width)*0.70+4:return true
	return false

func _path_normal(path:Array[Vector2],i:int)->Vector2:
	var a:Vector2=(path[i]-path[i-1]).normalized() if i>0 else (path[1]-path[0]).normalized()
	var b:Vector2=(path[i+1]-path[i]).normalized() if i<path.size()-1 else a
	var ra:=Vector2(-a.y,a.x);var rb:=Vector2(-b.y,b.x)
	var normal:Vector2=(ra+rb).normalized()
	if normal.length_squared()<0.01:return rb
	return normal/clampf(normal.dot(rb),0.45,1.0)

func _mesh_surface(parent:Node3D,verts:PackedVector3Array,indices:PackedInt32Array,color:Color,unshaded:bool)->void:
	if indices.is_empty():return
	var ns:=PackedVector3Array();ns.resize(verts.size());ns.fill(Vector3.UP)
	var arr:=[];arr.resize(Mesh.ARRAY_MAX);arr[Mesh.ARRAY_VERTEX]=verts;arr[Mesh.ARRAY_NORMAL]=ns;arr[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	var node:=MeshInstance3D.new();node.mesh=mesh
	var mat:=_mat(color,unshaded);mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	if color in [Color("#444a4d"),Color("#505658"),Color("#bbb9ae"),Color("#999d91"),Color("#9d9e96")] and not unshaded:
		if not road_materials.has(color):
			var texture:=ShaderMaterial.new();texture.shader=CITY_SURFACE;texture.set_shader_parameter("tint",color);texture.set_shader_parameter("grain_strength",0.16);texture.set_shader_parameter("grain_scale",5.0);road_materials[color]=texture
		node.material_override=road_materials[color]
	else:node.material_override=mat
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;parent.add_child(node)

func _path_band(parent:Node3D,path:Array[Vector2],width:float,color:Color,offset:float,elevation:float,bridge:bool,marking:bool=false,unshaded:bool=false,dashed:bool=false,profile:Dictionary={})->void:
	if path.size()<2:return
	var verts:=PackedVector3Array();var indices:=PackedInt32Array()
	var travel:=0.0
	for i in range(path.size()-1):
		var segment_length:=path[i].distance_to(path[i+1])
		var start_distance:=travel
		travel+=segment_length
		if marking and _near_junction((path[i]+path[i+1])*0.5):continue
		# Exact-length lane dashes, regardless of tessellation or curve length.
		var intervals:Array=[]
		if dashed:
			var pos:=start_distance
			while pos<travel-0.001:
				var period:=fposmod(pos,12.0)
				var finish:=minf(travel,pos+(7.0-period if period<7.0 else 12.0-period))
				if finish<=pos+0.0001:finish=minf(travel,pos+0.001)
				if period<7.0:intervals.append(Vector2((pos-start_distance)/segment_length,(finish-start_distance)/segment_length))
				pos=finish
		else:intervals.append(Vector2(0,1))
		var n0:=_path_normal(path,i);var n1:=_path_normal(path,i+1)
		for interval in intervals:
			var base:=verts.size()
			var across:=maxi(1,ceili(width/2.5))
			for t in [interval.x,interval.y]:
				var center:=path[i].lerp(path[i+1],t)
				var normal:=n0.lerp(n1,t)
				for k in range(across+1):
					var p:Vector2=center+normal*(offset+width*(float(k)/across-0.5))
					verts.append(Vector3(p.x,_road_y(p,bridge,profile)+elevation,p.y))
			for k in range(across):
				var v:=base+k;var w:=v+across+1
				indices.append_array(PackedInt32Array([v,w,v+1,v+1,w,w+1]))
	_mesh_surface(parent,verts,indices,color,unshaded)

# A narrow sloping verge is a real mesh, not a vertical floating slab.
func _verge_strip(outline:PackedVector2Array,normals:PackedVector2Array,bridge:bool,profile:Dictionary={},elevation:float=0.0)->void:
	if outline.size()<2:return
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(outline.size()-1):
		var a:=outline[i];var b:=outline[i+1]
		var av:=Vector3(a.x,_road_y(a,bridge,profile)+elevation+0.012,a.y)
		var bv:=Vector3(b.x,_road_y(b,bridge,profile)+elevation+0.012,b.y)
		var ao:=a+normals[i]*1.25;var bo:=b+normals[i+1]*1.25
		var ag:=Vector3(ao.x,terrain.surface_height_at(ao.x,ao.y)-0.045,ao.y)
		var bg:=Vector3(bo.x,terrain.surface_height_at(bo.x,bo.y)-0.045,bo.y)
		if bridge:ag=av-Vector3.UP*0.48;bg=bv-Vector3.UP*0.48
		# Match the outer vertex to the real terrain palette and let the
		# terrain shader blend its noise into the compacted verge.
		var edge_color:=Color("#858a77")
		var ga:Color=terrain._terrain_color(ag.x,ag.z,ag.y,Vector3.UP) if not bridge else edge_color
		var gb:Color=terrain._terrain_color(bg.x,bg.z,bg.y,Vector3.UP) if not bridge else edge_color
		var vertices:=[av,bv,ag,ag,bv,bg] if (bv-av).cross(ag-av).y<0 else [av,ag,bv,ag,bg,bv]
		for v in vertices:
			st.set_color(ga if v==ag else (gb if v==bg else edge_color));st.add_vertex(v)
	st.generate_normals()
	var node:=MeshInstance3D.new();node.mesh=st.commit()
	if bridge:
		var mat:=_mat(Color("#6d7476"));mat.cull_mode=BaseMaterial3D.CULL_DISABLED;node.material_override=mat
	else:node.material_override=terrain.terrain_material
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;visual.add_child(node)

func _road_skirt(path:Array[Vector2],width:float,bridge:bool,profile:Dictionary)->void:
	for side in [-1.0,1.0]:
		var outline:=PackedVector2Array();var normals:=PackedVector2Array()
		for i in range(path.size()):
			var n:=_path_normal(path,i)*float(side)
			outline.append(path[i]+n*width*0.5);normals.append(n.normalized())
		_verge_strip(outline,normals,bridge,profile)

func _terrain_triangle(a:Vector2,b:Vector2,c:Vector2,bridge:bool,profile:Dictionary,elevation:float,verts:PackedVector3Array,indices:PackedInt32Array)->void:
	# Subdivide large polygons so T/Y/X junctions and caps follow the same
	# rendered terrain instead of stretching a plane across hills.
	if maxf(a.distance_to(b),maxf(b.distance_to(c),c.distance_to(a)))>4.0:
		var ab:=(a+b)*0.5;var bc:=(b+c)*0.5;var ca:=(c+a)*0.5
		_terrain_triangle(a,ab,ca,bridge,profile,elevation,verts,indices)
		_terrain_triangle(ab,b,bc,bridge,profile,elevation,verts,indices)
		_terrain_triangle(ca,bc,c,bridge,profile,elevation,verts,indices)
		_terrain_triangle(ab,bc,ca,bridge,profile,elevation,verts,indices)
		return
	var base:=verts.size()
	for q in [a,b,c]:verts.append(Vector3(q.x,_road_y(q,bridge,profile)+elevation,q.y))
	indices.append_array(PackedInt32Array([base,base+1,base+2]))

func _terrain_polygon(poly:PackedVector2Array,bridge:bool,profile:Dictionary,elevation:float,color:Color)->void:
	var tris:=Geometry2D.triangulate_polygon(poly)
	var verts:=PackedVector3Array();var indices:=PackedInt32Array()
	for k in range(0,tris.size(),3):
		_terrain_triangle(poly[tris[k]],poly[tris[k+1]],poly[tris[k+2]],bridge,profile,elevation,verts,indices)
	_mesh_surface(visual,verts,indices,color,false)

func _junction_patch(j:Dictionary)->void:
	if j.get("through",false) or j.get("arms",[]).size()<2:return
	var highway:=true
	for arm in j.arms:highway=highway and bool(arm.highway)
	var reach:=float(j.width)*0.5+3.2
	for surface in [false,true]:
		var hull:=ROAD_GEOMETRY.junction_outline(j.p,j.arms,reach,surface)
		if hull.size()<3:continue
		var color:=Color("#444a4d") if highway else Color("#505658")
		if not surface:color=Color("#9d9e96") if highway else Color("#999d91")
		_terrain_polygon(hull,j.bridge,{},0.145 if surface else 0.015,color)
		if not surface and not j.bridge:
			var outline:=PackedVector2Array();var normals:=PackedVector2Array()
			for k in range(hull.size()):
				var a:Vector2=hull[k];var b:Vector2=hull[(k+1)%hull.size()]
				var steps:=maxi(1,ceili(a.distance_to(b)/2.5))
				for m in range(steps):
					var q:=a.lerp(b,float(m)/steps);outline.append(q);normals.append((q-Vector2(j.p)).normalized())
			outline.append(outline[0]);normals.append(normals[0])
			_verge_strip(outline,normals,false,{},0.015)

func _road_end(path:Array[Vector2],end:int,d:Dictionary,shoulder:float,highway:bool)->void:
	var p:=path[end]
	for j in junctions:
		if p.distance_to(j.p)<2.5:return
	# Never cap an external highway entrance or a bridge/tunnel portal.
	if absf(p.x)>2980.0 or absf(p.y)>2980.0 or d.bridge:return
	var direction:Vector2=(p-path[1 if end==0 else end-1]).normalized()
	var n:=Vector2(-direction.y,direction.x)
	for top in [false,true]:
		var half:=float(d.width)*0.5-(shoulder if top else 0.0)
		var depth:=1.1 if top else 2.0
		var polygon:=PackedVector2Array();var normals:=PackedVector2Array()
		for k in range(17):
			var a:=PI*float(k)/16.0
			polygon.append(p+n*cos(a)*half+direction*sin(a)*depth)
			normals.append((n*cos(a)+direction*sin(a)).normalized())
		_terrain_polygon(polygon,false,d,0.13 if top else 0.0,Color("#444a4d") if top and highway else (Color("#505658") if top else Color("#999d91")))
		if not top:_verge_strip(polygon,normals,false,d)
	# A restrained end line, level with the pavement.
	_path_band(visual,[p-n*(float(d.width)*0.5-shoulder),p+n*(float(d.width)*0.5-shoulder)],0.18,Color("#a9ada0"),0,0.18,false,false,false,false,d)

func _plant_batch(points:Array,tree:bool)->void:
	if points.is_empty():return
	var crown:=SphereMesh.new();crown.radius=0.5;crown.height=1.0;crown.radial_segments=8;crown.rings=5
	var trunk:=CylinderMesh.new();trunk.top_radius=0.1;trunk.bottom_radius=0.15;trunk.height=1.0;trunk.radial_segments=6
	for is_trunk in ([false,true] if tree else [false]):
		var mesh:Mesh=trunk if is_trunk else crown
		mesh.surface_set_material(0,_mat(Color("#725d46") if is_trunk else (Color("#638044") if tree else Color("#718e48"))))
		var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=mesh;mm.instance_count=points.size()
		for i in range(points.size()):
			var at:Vector3=points[i];var height:=2.6 if tree else 0.48
			var scale:=Vector3(1,1.5,1) if is_trunk else Vector3(1.4,height,1.4) if tree else Vector3(0.66,height,0.66)
			var pos:=at+Vector3.UP*(0.75 if is_trunk else (2.0 if tree else 0.24))
			mm.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(scale),pos))
		var node:=MultiMeshInstance3D.new();node.multimesh=mm;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;visual.add_child(node)

func _road_landscape(path:Array[Vector2],d:Dictionary,highway:bool)->void:
	if d.bridge or str(d.get("structure","surface"))!="surface":return
	var spacing:=40.0 if highway else 26.0
	var axis:=ROAD_GEOMETRY.points(d)
	var bounds:=Rect2(axis[0],Vector2.ZERO)
	for q in axis:bounds=bounds.expand(q)
	bounds=bounds.grow(80.0)
	var neighbours:Array=[];var access_points:Array=[]
	for other in roads:
		if other==d:continue
		var other_path:=ROAD_GEOMETRY.points(other)
		var rect:=Rect2(other_path[0],Vector2.ZERO)
		for q in other_path:rect=rect.expand(q)
		if bounds.intersects(rect.grow(float(other.width)+2.0),true):neighbours.append({"path":other_path,"width":other.width})
	if not highway:
		var rid:=roads.find(d)
		for plot in development.plots.values():
			if int(plot.road)!=rid:continue
			access_points.append(ACCESS.layout(plot).front)
		for building in buildings:
			var center:=_point(building)
			if not bounds.has_point(center):continue
			var station:Dictionary=ROAD_GEOMETRY.station(center,axis)
			if float(station.distance)<float(building.radius)+float(d.width)*0.5+8.0:
				var nearest:Vector2=station.point
				access_points.append(nearest+(center-nearest).normalized()*float(d.width)*0.5)
	var distance:=0.0;var next:=spacing*0.55;var bushes:Array=[];var trees:Array=[]
	for i in range(path.size()-1):
		var a:=path[i];var b:=path[i+1];var length:=a.distance_to(b)
		while next<distance+length:
			var p:=a.lerp(b,(next-distance)/length)
			if not _near_junction(p) and p.distance_to(path[0])>10 and p.distance_to(path[-1])>10:
				var dir:Vector2=(b-a).normalized();var normal:=Vector2(-dir.y,dir.x)
				for side in [-1.0,1.0]:
					var q:=p+normal*float(side)*(float(d.width)*0.5+(0.8 if highway else -0.42))
					if _land(q):
						var blocked:=false
						for other in neighbours:
							if ROAD_GEOMETRY.distance(q,other.path)<float(other.width)*0.5+1.3:blocked=true;break
						if not blocked:
							for entry in access_points:
								if absf((Vector2(entry)-q).dot(dir))<3.8 and Vector2(entry).distance_to(q)<12.0:blocked=true;break
						if not blocked:
							var y:float=terrain.surface_height_at(q.x,q.y) if highway else _road_y(q,false,d)+0.10
							var at:=Vector3(q.x,y,q.y)
							if float(d.width)>=20 and int(next/spacing)%3==0:trees.append(at)
							else:bushes.append(at)
			next+=spacing
		distance+=length
	_plant_batch(bushes,false);_plant_batch(trees,true)

func _road_draw(d:Dictionary)->void:
	var path:=ROAD_GEOMETRY.densify(ROAD_GEOMETRY.points(d),3.0)
	var width:float=d.width;var bridge:bool=d.bridge
	var kind:String=d.kind
	var highway:bool=ROAD_TYPES[kind].highway
	var lanes:int=ROAD_TYPES[kind].lanes
	var shoulder:=1.2 if highway else 1.65
	var structure:=str(d.get("structure","surface"))
	if structure=="tunnel":
		_draw_tunnel(d,path)
		return
	_road_skirt(path,width,bridge,d)
	_path_band(visual,path,width,Color("#9d9e96") if highway else Color("#999d91"),0,0,bridge,false,false,false,d)
	_path_band(visual,path,width-2.0*shoulder,Color("#444a4d") if highway else Color("#505658"),0,0.13,bridge,false,false,false,d)
	for end in [0,path.size()-1]:_road_end(path,end,d,shoulder,highway)
	_road_landscape(path,d,highway)
	var lane_edge:=width*0.5-shoulder-0.22
	for side in [-1.0,1.0]:
		_path_band(visual,path,0.48,Color("#d8d6ce"),side*lane_edge,0.19,bridge,true,false,false,d)
		if not highway:
			# Raised curb seam, outside the vehicle surface, follows curved roads.
			_path_band(visual,path,0.24,Color("#8f9691"),side*(width*0.5-0.18),0.10,bridge,true,false,false,d)
	if kind=="road_one":
		var distance:=0.0;var next:=13.0
		for i in range(path.size()-1):
			var a:=path[i];var b:=path[i+1];var length:=a.distance_to(b)
			while next<distance+length:
				var p:=a.lerp(b,(next-distance)/length)
				if not _near_junction(p):
					var dir:Vector2=(b-a).normalized();var right:=Vector2(-dir.y,dir.x)
					_path_band(visual,[p-dir*2.3,p+dir*2.3],0.45,Color("#d8ca98"),0,0.20,bridge,false,false,false,d)
					for side in [-1.0,1.0]:
						_path_band(visual,[p+dir*2.3,p+dir*0.7+right*float(side)*1.1],0.45,Color("#d8ca98"),0,0.20,bridge,false,false,false,d)
				next+=26.0
			distance+=length
	elif lanes==4:
		for side in [-1.0,1.0]:
			_path_band(visual,path,0.48,Color("#d8d6ce"),side*(lane_edge*0.52),0.19,bridge,true,false,true,d)
			_path_band(visual,path,0.33,Color("#d5b65f"),side*0.42,0.19,bridge,true,false,false,d)
	else:
		_path_band(visual,path,0.56,Color("#d5b65f"),0,0.19,bridge,true,false,not highway,d)
	if highway:
		# Painted shoulder and median visually distinguish limited-access highways.
		_path_band(visual,path,0.52,Color("#c4d0d2"),0,0.19,bridge,true,false,false,d)
	if bridge:
		var last:=path[0]
		for p in path:
			var ground:float=terrain.surface_height_at(p.x,p.y)
			var y:=_road_y(p,true,d)
			if p.distance_to(last)>38 and y-ground>3.0:
				_box(visual,Vector3(p.x,(ground+y)*0.5,p.y),Vector3(3.8,y-ground,3.8),Color("#aaa99a"));last=p
		for side in [-1.0,1.0]:
			_path_band(visual,path,0.58,Color("#c2c8c8"),float(side)*(width*0.5-0.35),1.04,true,false,false,false,d)
			_path_band(visual,path,0.34,Color("#656e75"),float(side)*(width*0.5-0.35),0.48,true,false,false,false,d)

func _draw_tunnel(d:Dictionary,path:Array[Vector2])->void:
	_path_band(visual,path,float(d.width),Color("#4b5359"),0,0.10,false,false,false,false,d)
	var width:float=d.width
	for side in [-1.0,1.0]:
		_path_band(visual,path,0.45,Color("#d4d7d4"),side*(width*0.5-1.2),0.24,false,false,false,false,d)
	for end in [0,path.size()-1]:
		var p:Vector2=path[end]
		var next:Vector2=path[1] if end==0 else path[path.size()-2]
		var dir:Vector2=(next-p).normalized()
		var site:=Node3D.new();visual.add_child(site)
		site.position=Vector3(p.x,_road_y(p,false),p.y);site.rotation.y=atan2(dir.x,dir.y)
		for side in [-1.0,1.0]:
			_box(site,Vector3(side*(width*0.5+0.3),2.8,0),Vector3(1.1,5.6,3.6),Color("#a7b0b1"))
			_box(site,Vector3(side*(width*0.5+0.3),0.4,8),Vector3(0.85,1.0,15),Color("#8f9c9d"))
		_box(site,Vector3(0,5.6,0),Vector3(width+2.0,1.0,3.6),Color("#a7b0b1"))
		_box(site,Vector3(0,2.5,2.0),Vector3(width-1.4,4.7,0.20),Color("#162028"))
	_path_band(tunnel_overlay,path,width*0.80,Color("#388ca8"),0,1.2,false,false,true)
	_path_band(tunnel_overlay,path,0.7,Color("#bdeeff"),0,1.42,false,false,true,true)

func _draw_utility_road(i:int)->void:
	var d:Dictionary=roads[i]
	if str(d.get("structure","surface"))=="tunnel":return
	var path:=ROAD_GEOMETRY.densify(ROAD_GEOMETRY.points(d),8.0)
	var service:Array=utilities.road_service[i]
	var colors:=[Color("#58cfff"),Color("#c099e5"),Color("#ffdc65")]
	for k in range(3):
		var color:Color=Color("#839094") if not service[k] else (Color("#e97565") if int(utilities.road_pressure[i][k])==1 else colors[k])
		var offset:float=(float(k)-1.0)*minf(3.1,float(d.width)*0.26)
		_path_band(pipe_visual,path,1.15,color,offset,0.75,bool(d.bridge),false,true)

func _draw_intersection(node_id:int)->void:
	var p:Vector2=network.nodes[node_id]
	var data:Dictionary=network.signals[node_id]
	for arm in data.arms:
		var direction:Vector2=arm.dir
		var normal:=Vector2(-direction.y,direction.x)
		var center:=p+direction*float(data.setback)
		var width:float=float(arm.width)-3.3
		var stripes:=maxi(3,floori(width/1.35))
		for k in range(stripes):
			var offset:float=(float(k)+0.5)*width/stripes-width*0.5
			var q:=center+normal*offset
			_path_band(visual,[q-direction*1.4,q+direction*1.4],0.72,Color("#dad8cf"),0,0.20,false,false,false)
		var line:=center+direction*3.5
		var incoming:=false
		for edge_id in network.road_edges.get(arm.road,[]):
			var edge:Dictionary=network.edges[edge_id]
			if edge.b==node_id and (network.nodes[edge.a]-p).normalized().dot(direction)>0.92:incoming=true;break
		if not incoming:continue
		_path_band(visual,[line-normal*width*0.48,line+normal*(width*0.48 if str(roads[arm.road].kind)=="road_one" else 0.0)],0.38,Color("#d4d1c6"),0,0.20,false)
		var pos:=center-normal*(float(arm.width)*0.5-0.55)+direction*2.2
		var reach:=maxf(1.7,float(arm.width)*0.28-0.55)
		if str(roads[arm.road].kind)=="road_one":reach=float(arm.width)*0.5-0.55
		var h:=_road_y(pos,false)
		var pole:=Node3D.new();visual.add_child(pole);pole.position=Vector3(pos.x,h,pos.y)
		pole.rotation.y=atan2(direction.x,direction.y)
		_box(pole,Vector3(0,2.65,0),Vector3(0.23,5.3,0.23),Color("#78847f"))
		_box(pole,Vector3(-reach*0.5,5.15,0),Vector3(reach+0.32,0.18,0.18),Color("#78847f"))
		_box(pole,Vector3(-reach,5.0,0),Vector3(1.82,0.68,0.47),Color("#293438"))
		var lamps:Array=[]
		for k in range(3):
			var lens:=MeshInstance3D.new();var disk:=CylinderMesh.new()
			disk.top_radius=0.22;disk.bottom_radius=0.22;disk.height=0.09;disk.radial_segments=12
			lens.mesh=disk;lens.rotation.x=PI*0.5;lens.position=Vector3(-reach-0.57+k*0.57,5.0,0.28)
			lens.material_override=_mat([Color("#ff574b"),Color("#ffc14d"),Color("#55e791")][k],true)
			pole.add_child(lens);lamps.append(lens)
			lens.visible=network.signal_state(node_id,direction,traffic_clock)==k if k==1 else network.signal_state(node_id,direction,traffic_clock)==(2 if k==2 else 0)
		signal_heads.append({"node":node_id,"dir":direction,"road":arm.road,"pole":pole,"red":lamps[0],"amber":lamps[1],"green":lamps[2]})

func vehicle_by_id(id:int)->Dictionary:
	for car in cars:
		if is_instance_valid(car.body) and car.body.get_instance_id()==id:return car
	return {}

func vehicle_details(car:Dictionary)->Dictionary:
	if car.is_empty():return {}
	var kind:String=str(car.get("vehicle_type","sedan"))
	var description:String="过境交通" if not car.local else "城市出行"
	if car.has("arrival"):description="家庭迁入"
	elif car.has("commute"):description="居民通勤"
	elif car.has("bus_id"):description="公共交通"
	elif car.get("service_sample",false):description="公共服务"
	elif kind=="truck":description="货物配送" if car.local else "过境货运"
	var source:=str(car.get("trip_origin",car.get("service_origin","")))
	var origin:="界外高速公路" if source.is_empty() else lot_name(source)
	if source.is_empty() and car.has("parked") and parking_slots.has(str(car.get("current_slot",""))):origin=lot_name(str(parking_slots[car.current_slot].lot))
	var destination:=lot_name(str(car.trip_target)) if not str(car.get("trip_target","")).is_empty() else ""
	var key:=str(car.get("target_slot",""))
	if parking_slots.has(key):destination=lot_name(str(parking_slots[key].lot))
	elif car.has("bus_id"):destination="公交线路 "+str(car.bus_id)
	elif not car.local:destination="地图外部"
	elif car.has("parked") and parking_slots.has(str(car.get("current_slot",""))):destination=lot_name(str(parking_slots[car.current_slot].lot))
	elif car.get("shuttle",false):destination="地图外部"
	if car.has("bus_id"):
		origin="公交线路 "+str(car.bus_id)
		var line:Dictionary=urban.lines.get(str(car.bus_id),{})
		if not line.is_empty():destination="公交线路 "+str(car.bus_id)+" · 第 %d 站"% (int(car.get("bus_leg",0))+1)
	var status:="行驶中"
	if car.has("parked"):status="正在收集垃圾" if car.get("collecting",false) and kind=="garbage" else ("现场处置中" if car.get("responding",false) else ("停靠装卸" if car.get("service_sample",false) else "已停车"))
	elif car.has("bus_dwell"):status="公交停站"
	elif car.has("access"):status="进出车位"
	elif float(car.velocity)<0.5:status="等待通行"
	if kind=="garbage" and car.get("collecting",false) and car.has("parked"):
		status="路边收集垃圾 · 剩余 %.1f 秒"%maxf(0.0,WASTE_STOP_SECONDS-float(car.parked))
	elif kind=="garbage" and car.get("retire_at_bay",false) and not car.has("parked"):status="返回设施卸货" if float(car.velocity)>=0.5 else "返场途中 · 等待通行"
	elif kind in ["health","fire","security"] and car.get("retire_at_bay",false):status="事件已处理 · 返回原站"
	var loaded:=0;var requested:=0;var queued:=0
	for o in civic.orders:
		if int(o.id) in car.get("service_orders",[]):
			requested+=int(o.amount)
			if o.phase=="returning":loaded+=int(o.amount)
			else:queued+=1
	var remaining:=0.0
	for j in range(int(car.route_pos),car.route.size()):
		var edge_id:int=int(car.route[j])
		if edge_id<0 or edge_id>=network.edges.size():continue
		var edge:Dictionary=network.edges[edge_id]
		var start:float=float(car.distance) if j==int(car.route_pos) else 0.0
		var end:float=float(car.get("destination",edge.length)) if j==car.route.size()-1 else float(edge.length)
		remaining+=maxf(0.0,end-start)
	return {"name":VEHICLE_NAMES.get(kind,kind),"origin":origin,"capacity":int(civic.truck_load(car).capacity) if kind=="garbage" else 0,"cargo":str(car.get("cargo","")),"cargo_units":int(car.get("cargo_units",0)),"purpose":description,"status":status,"speed":roundi(float(car.velocity)*3.6),"destination":destination,"remaining":roundi(remaining),"loaded":loaded,"requested":requested,"queued":queued}

func road_details(id:int)->Dictionary:
	if id<0 or id>=roads.size():return {}
	var moving:=0;var waiting:=0;var speed:=0.0
	for car in cars:
		if car.has("parked") or car.has("access"):continue
		if int(car.edge)<0 or int(car.edge)>=network.edges.size() or int(network.edges[car.edge].road)!=id:continue
		moving+=1;speed+=float(car.velocity)
		if float(car.velocity)<3.0:waiting+=1
	var r:Dictionary=roads[id]
	var buildings_count:=0
	for z in development.plots.values():
		if int(z.road)==id:buildings_count+=1
	for b in buildings:
		if network.nearest(Vector2(b.x,b.z),float(b.radius)+55,true)==id:buildings_count+=1
	return {"length":roundi(ROAD_GEOMETRY.length(ROAD_GEOMETRY.points(r))),"lanes":ROAD_TYPES[r.kind].lanes,"limit":108 if str(r.kind).begins_with("highway") else 40,"vehicles":moving,"waiting":waiting,"speed":roundi(speed*3.6/maxi(1,moving)),"buildings":buildings_count,"width":r.width}

func stop_vehicle_follow()->void:
	followed_vehicle=-1;route_visual_signature=-1
	if is_instance_valid(route_visual):route_visual.queue_free()
	route_visual=null

# One low-cost surface mesh marks the remaining route. Updated only when the
# vehicle changes edges or gets a new destination; never edits the road itself.
func update_follow_route(car:Dictionary)->void:
	var sig:=hash([car.route,car.route_pos,car.get("destination",-1),car.get("parked",-1)>=0])
	if sig==route_visual_signature:return
	route_visual_signature=sig
	if is_instance_valid(route_visual):route_visual.queue_free()
	route_visual=null
	if car.has("parked") or car.route.is_empty():return
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count:=0
	for j in range(int(car.route_pos),car.route.size()):
		var id:=int(car.route[j])
		if id<0 or id>=network.edges.size():continue
		var e:Dictionary=network.edges[id];var r:Dictionary=roads[e.road]
		if r.get("structure","surface")=="tunnel":continue
		var a:Vector2=network.nodes[e.a];var b:Vector2=network.nodes[e.b]
		var start:float=0.0
		var finish:float=float(car.get("destination",e.length))/maxf(0.1,float(e.length)) if j==car.route.size()-1 else 1.0
		var right:=Vector2(-(b-a).y,(b-a).x).normalized()*1.25
		var aa:=a.lerp(b,start);var bb:=a.lerp(b,clampf(finish,0,1))
		if aa.distance_to(bb)<0.1:continue
		var steps:=maxi(1,ceili(aa.distance_to(bb)/12.0))
		for k in range(steps):
			var pa:=aa.lerp(bb,float(k)/steps);var pb:=aa.lerp(bb,float(k+1)/steps)
			for q in [pa-right,pb-right,pb+right,pa-right,pb+right,pa+right]:
				st.add_vertex(Vector3(q.x,_road_y(q,r.bridge,r)+0.55,q.y))
			count+=1
	if count==0:return
	route_visual=MeshInstance3D.new();route_visual.mesh=st.commit()
	var mat:=_mat(Color("#53d5c4"),true);mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	route_visual.material_override=mat;route_visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(route_visual)

func _new_car(edge_id:int,distance:float,route:Array,route_pos:int,local:bool)->void:
	var body:=Node3D.new();traffic_visual.add_child(body)
	var colors:=[Color("#d8dedc"),Color("#466c93"),Color("#ae654c"),Color("#d3ad66"),Color("#9ca7ad"),Color("#557063")]
	var color:Color=colors[traffic_rng.randi_range(0,colors.size()-1)]
	var car:={"edge":edge_id,"distance":distance,"body":body,"route":route,"route_pos":route_pos,"local":local,"lane":1,"color":color,"velocity":0.0,"turn":{},"reserved":-1,"scale":traffic_rng.randf_range(0.92,1.09)}
	if not local:car.vehicle_type=["sedan","sedan","sedan","suv","van","truck"][traffic_rng.randi_range(0,5)]
	cars.append(car)
	_position_car(car)

func _make_vehicle_batch(mesh:Mesh,count:int)->MultiMeshInstance3D:
	var mat:=StandardMaterial3D.new();mat.vertex_color_use_as_albedo=true;mat.roughness=0.68;mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0,mat)
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=true;mm.mesh=mesh;mm.instance_count=count;mm.visible_instance_count=0
	var inst:=MultiMeshInstance3D.new();inst.multimesh=mm;inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;traffic_visual.add_child(inst)
	return inst

func _prepare_traffic_batch()->void:
	var mesh:=BoxMesh.new();mesh.size=Vector3.ONE
	traffic_batch=_make_vehicle_batch(mesh,60*10)
	vehicle_batches.clear()
	vehicle_batches.body=_make_vehicle_batch(VEHICLE_MODELS.body(),60)
	vehicle_batches.cabin=_make_vehicle_batch(VEHICLE_MODELS.cabin(),60)
	vehicle_batches.roof=_make_vehicle_batch(VEHICLE_MODELS.roof(),60)
	vehicle_batches.commercial=_make_vehicle_batch(BoxMesh.new(),60*26)
	vehicle_batches.lamps=_make_vehicle_batch(BoxMesh.new(),60*5)
	var lamp_mat:StandardMaterial3D=vehicle_batches.lamps.multimesh.mesh.surface_get_material(0)
	lamp_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	var tire:=CylinderMesh.new();tire.top_radius=0.5;tire.bottom_radius=0.5;tire.height=1.0;tire.radial_segments=12
	vehicle_batches.wheel=_make_vehicle_batch(tire,60*4)
	var hub:=CylinderMesh.new();hub.top_radius=0.5;hub.bottom_radius=0.5;hub.height=1.0;hub.radial_segments=10
	vehicle_batches.hub=_make_vehicle_batch(hub,60*4)

func _vehicle_part(batch:MultiMeshInstance3D,index:int,basis:Basis,origin:Vector3,size:Vector3,color:Color)->void:
	var mm:=batch.multimesh
	if index>=mm.instance_count:return
	mm.set_instance_transform(index,Transform3D(basis.scaled_local(size),origin))
	mm.set_instance_color(index,color)

func _redraw_traffic_batch()->void:
	if not is_instance_valid(traffic_batch):return
	var cursor:=0;var idx:=0;var wheel:=0;var commercial:=0;var lamps:=0
	for car in cars:
		if idx>=60 or wheel>=240:break
		var body:Node3D=car.body;var b:=body.basis.scaled_local(Vector3.ONE*float(car.scale));var p:=body.position;var c:Color=car.color
		var kind:String=car.get("vehicle_type","sedan")
		var large:bool=kind in ["bus","truck","fire","garbage","health","death","van","suv"]
		var half_length:=4.75 if kind=="bus" else (3.15 if kind in ["truck","fire","garbage"] else 2.50 if large else 2.11)
		var half_width:=0.86 if large else 0.62
		var light_y:=0.72 if large else 0.70
		if night_amount>0.28 or (float(car.velocity)<0.5 and not car.has("parked")):
			for side in [-1.0,1.0]:
				if night_amount>0.28:
					_vehicle_part(vehicle_batches.lamps,lamps,b,p+b*Vector3(side*half_width,light_y,half_length+0.025),Vector3(0.34,0.15,0.05),Color("#fff4c9"));lamps+=1
				_vehicle_part(vehicle_batches.lamps,lamps,b,p+b*Vector3(side*half_width,light_y,-half_length-0.025),Vector3(0.30,0.15,0.05),Color("#ff5840") if float(car.velocity)<1.0 else Color("#9f392e"));lamps+=1
		if kind in ["health","fire","security"] and car.has("incident_id") and not car.has("parked"):
			var flash:=posmod(floori(traffic_clock*3.0),2)
			_vehicle_part(vehicle_batches.lamps,lamps,b,p+b*Vector3(0,2.83 if large else 1.64,half_length*0.30 if large else 0.0),Vector3(0.82,0.14,0.28),Color("#ff4a37") if flash==0 else Color("#47acff"));lamps+=1
		if kind in ["bus","truck","fire","garbage","health","death","van","suv"]:
			var bus:=kind=="bus";var length:=9.5 if bus else (6.3 if kind in ["truck","fire","garbage"] else 5.0)
			var height:=2.8 if bus else (1.9 if kind=="suv" else 2.55);var width:=2.45 if bus else (1.95 if kind=="suv" else 2.25)
			if kind in ["truck","garbage","fire"]:
				_vehicle_part(vehicle_batches.commercial,commercial,b,p+b*Vector3(0,0.5,0),Vector3(width,0.8,length),Color("#465257"));commercial+=1
				_vehicle_part(vehicle_batches.commercial,commercial,b,p+b*Vector3(0,1.62,length*0.32),Vector3(width,2.15,length*0.34),c);commercial+=1
				_vehicle_part(vehicle_batches.commercial,commercial,b,p+b*Vector3(0,1.55,-length*0.17),Vector3(width*0.96,2.0,length*0.59),Color("#87918b") if kind=="truck" else c);commercial+=1
				if kind=="truck":
					_vehicle_part(vehicle_batches.commercial,commercial,b,p+b*Vector3(0,1.45,-length*0.48),Vector3(width*0.91,1.73,0.12),Color("#aab2b2"));commercial+=1
					_vehicle_part(vehicle_batches.commercial,commercial,b,p+b*Vector3(0,1.48,-length*0.495),Vector3(0.07,1.65,0.10),Color("#646d70"));commercial+=1
				elif kind=="fire":
					for side in [-1.0,1.0]:
						_vehicle_part(vehicle_batches.commercial,commercial,b,p+b*Vector3(side*0.38,2.83,-0.4),Vector3(0.14,0.18,4.7),Color("#bcc4c6"));commercial+=1
					for z in range(-2,3):
						_vehicle_part(vehicle_batches.commercial,commercial,b,p+b*Vector3(0,2.83,z),Vector3(0.8,0.14,0.12),Color("#bcc4c6"));commercial+=1
				elif kind=="garbage":
					_vehicle_part(vehicle_batches.commercial,commercial,b,p+b*Vector3(0,1.12,-length*0.48),Vector3(width*0.87,1.1,0.38),Color("#485a4b"));commercial+=1
			else:
				_vehicle_part(vehicle_batches.commercial,commercial,b,p+b*Vector3(0,height*0.5,0),Vector3(width,height,length),c);commercial+=1
			_vehicle_part(vehicle_batches.commercial,commercial,b,p+b*Vector3(0,height-0.05,0),Vector3(width*0.94,0.18,length*0.96),Color("#d3dad7"));commercial+=1
			_vehicle_part(vehicle_batches.commercial,commercial,b,p+b*Vector3(0,height*0.70,length*0.5),Vector3(width*0.87,0.92,0.10),Color("#36515f"));commercial+=1
			for side in [-1.0,1.0]:
				if bus:
					for window in range(5):
						_vehicle_part(vehicle_batches.commercial,commercial,b,p+b*Vector3(side*(width*0.5+0.02),height*0.72,-3.65+1.79*window),Vector3(0.07,0.83,1.56),Color("#354e59"));commercial+=1
					_vehicle_part(vehicle_batches.commercial,commercial,b,p+b*Vector3(side*(width*0.5+0.04),0.84,0),Vector3(0.08,0.22,length*0.93),Color("#e6e3cc"));commercial+=1
				else:
					_vehicle_part(vehicle_batches.commercial,commercial,b,p+b*Vector3(side*(width*0.5+0.02),height*0.72,length*0.3),Vector3(0.07,0.78,1.2),Color("#354e59"));commercial+=1
				if kind in ["health","fire","garbage"]:
					var stripe:=Color("#d34740") if kind=="health" else Color("#f4e08c") if kind=="fire" else Color("#d7e3c8")
					_vehicle_part(vehicle_batches.commercial,commercial,b,p+b*Vector3(side*(width*0.5+0.035),1.06,-0.28),Vector3(0.06,0.20,length*0.82),stripe);commercial+=1
				if kind=="health":
					_vehicle_part(vehicle_batches.commercial,commercial,b,p+b*Vector3(side*(width*0.5+0.045),1.62,-0.6),Vector3(0.07,0.24,0.7),Color("#c93a38"));commercial+=1
					_vehicle_part(vehicle_batches.commercial,commercial,b,p+b*Vector3(side*(width*0.5+0.045),1.62,-0.6),Vector3(0.07,0.72,0.24),Color("#c93a38"));commercial+=1
				for z in [-length*0.31,length*0.31]:
					var wp:=p+b*Vector3(side*width*0.46,0.46,z);var wb:=b*Basis(Vector3.FORWARD,PI*0.5)
					_vehicle_part(vehicle_batches.wheel,wheel,wb,wp,Vector3(0.92,0.38,0.92),Color("#20262a"));_vehicle_part(vehicle_batches.hub,wheel,wb,wp+b*Vector3(side*0.20,0,0),Vector3(0.43,0.04,0.43),Color("#8b989e"));wheel+=1
			_vehicle_part(vehicle_batches.commercial,commercial,b,p+b*Vector3(0,(height+0.17 if kind in ["fire","health"] else 0.48),-length*0.42),Vector3(width*0.6,0.17,0.23),Color("#e85248") if kind=="fire" else Color("#5dc5e4") if kind=="health" else Color("#d75a49"));commercial+=1
			continue
		if kind in ["security","taxi"]:
			_vehicle_part(traffic_batch,cursor,b,p+b*Vector3(0,1.64,0),Vector3(0.95,0.18,0.32),Color("#4c9edc") if kind=="security" else Color("#f8d878"));cursor+=1
		_vehicle_part(vehicle_batches.body,idx,b,p,Vector3.ONE,c)
		_vehicle_part(vehicle_batches.cabin,idx,b,p,Vector3.ONE,Color("#36525e"))
		_vehicle_part(vehicle_batches.roof,idx,b,p,Vector3.ONE,c)
		for side in [-1.0,1.0]:
			for z in [-1.35,1.35]:
				var wp:=p+b*Vector3(float(side)*0.87,0.33,z)
				var wb:=b*Basis(Vector3.FORWARD,PI*0.5)
				_vehicle_part(vehicle_batches.wheel,wheel,wb,wp,Vector3(0.68,0.26,0.68),Color("#20262a"))
				_vehicle_part(vehicle_batches.hub,wheel,wb,wp+b*Vector3(float(side)*0.145,0,0),Vector3(0.35,0.035,0.35),Color("#88949b"));wheel+=1
			_vehicle_part(traffic_batch,cursor,b,p+b*Vector3(float(side)*0.62,0.70,2.06),Vector3(0.43,0.19,0.12),Color("#e1dfc4"));cursor+=1
			_vehicle_part(traffic_batch,cursor,b,p+b*Vector3(float(side)*0.62,0.72,-2.10),Vector3(0.40,0.17,0.10),Color("#e26351") if float(car.velocity)<1.0 else Color("#9f433c"));cursor+=1
			_vehicle_part(traffic_batch,cursor,b,p+b*Vector3(float(side)*0.91,1.06,0.58),Vector3(0.23,0.12,0.22),c);cursor+=1
		_vehicle_part(traffic_batch,cursor,b,p+b*Vector3(0,0.51,2.11),Vector3(0.67,0.16,0.06),Color("#555e60"));cursor+=1;idx+=1
	vehicle_batches.commercial.multimesh.visible_instance_count=commercial
	vehicle_batches.lamps.multimesh.visible_instance_count=lamps
	traffic_batch.multimesh.visible_instance_count=cursor
	for key in ["body","cabin","roof"]:vehicle_batches[key].multimesh.visible_instance_count=idx
	for key in ["wheel","hub"]:vehicle_batches[key].multimesh.visible_instance_count=wheel

func _spawn_traffic(preserved:Array=[])->void:
	if network.edges.is_empty():return
	_prepare_traffic_batch()
	through_routes_cache=network.through_routes();through_target=0
	var per_route:=mini(14,32/maxi(1,through_routes_cache.size()))
	for route in through_routes_cache:
		var total:=0.0
		for id in route:total+=float(network.edges[id].length)
		through_target+=mini(per_route,maxi(2,ceili(total/410.0)))
	# Only remap already existing highway cars after the road graph changes.
	# On a new game (or empty load), every new car enters at an external gateway.
	for old in preserved:
		var best:=INF;var match_edge:=-1;var match_route:Array=[];var match_leg:=0;var match_dist:=0.0
		for route in through_routes_cache:
			for j in range(route.size()):
				var id:int=route[j];var e:Dictionary=network.edges[id]
				if _direction(id).dot(old.dir)<0.85:continue
				var a:Vector2=network.nodes[e.a];var b:Vector2=network.nodes[e.b]
				var q:=Geometry2D.get_closest_point_to_segment(old.point,a,b);var score:float=q.distance_to(old.point)
				if score<best:best=score;match_edge=id;match_route=route;match_leg=j;match_dist=a.distance_to(q)
		if match_edge>=0 and best<18.0 and _lane_clear(match_edge,match_dist):
			_new_car(match_edge,match_dist,match_route,match_leg,false)
			cars[-1].color=old.color;cars[-1].lane=old.lane;cars[-1].velocity=old.velocity;_position_car(cars[-1])
	_redraw_traffic_batch()

func _index_traffic_car(car:Dictionary,edge_id:int)->void:
	if not traffic_index.has(edge_id):traffic_index[edge_id]=[]
	if car not in traffic_index[edge_id]:traffic_index[edge_id].append(car)

func _edge_cars(edge_id:int)->Array:
	return traffic_index.get(edge_id,[]) if traffic_index_active else cars

func _lane_clear(edge_id:int,distance:float,except:Dictionary={},lane:int=-1)->bool:
	for c in _edge_cars(edge_id):
		if c==except or c.has("parked") or c.get("retired",false):continue
		if int(c.edge)==edge_id and absf(float(c.distance)-distance)<10.0:
			if lane<0 or int(c.lane)==lane or c.has("lane_change"):return false
		if not c.turn.is_empty() and int(c.turn.next)==edge_id and absf(float(c.turn.entry)-distance)<10.0:return false
	return true

func _slot_available(key:String)->bool:
	return parking_slots.has(key) and not parking_owner.has(key)

func _claim_slot(key:String,car:Dictionary)->void:
	parking_owner[key]=car.body.get_instance_id()

func _release_slot(key:String,car:Dictionary)->void:
	if parking_owner.get(key,-1)==car.body.get_instance_id():parking_owner.erase(key)

func _find_slot(lot:String,permanent:bool,home:bool=true)->String:
	for key in slots_by_lot.get(lot,[]):
		if not _slot_available(key) or not bool(parking_slots[key].get("legal",false)):continue
		if permanent and home and bool(parking_slots[key].temporary):continue
		if not permanent and not bool(parking_slots[key].temporary):continue
		return key
	return ""

func _park_at_slot(car:Dictionary,key:String)->void:
	var slot:Dictionary=parking_slots[key]
	var front:Array=network.parking_frontage(int(slot.road),slot.point,true)
	if front.is_empty():front=network.parking_frontage(int(slot.road),slot.point,false)
	if not front.is_empty():
		car.edge=int(front[0].edge);car.distance=float(front[0].distance)
	var dir:=_direction(int(car.edge))
	var p:Vector2=slot.point
	car.body.position=Vector3(p.x,_access_height(p,int(slot.road))+0.05,p.y)
	car.body.rotation.y=atan2(dir.x,dir.y)
	car.parked=0.0;car.velocity=0.0;car.current_slot=key;car.turn={};car.erase("access");car.erase("target_slot")
	_claim_slot(key,car)

func _seed_saved_resident_cars()->void:
	# Restore resident car inventory in real parking bays, never on a road.
	if resident_cars_seeded:return
	resident_cars_seeded=true
	for family in demography.households.values():
		if parked_registry.size()>=12 or cars.size()>=48:break
		var lot:=str(family.home);var key:=_find_slot(lot,true)
		if key.is_empty():continue
		var slot:Dictionary=parking_slots[key]
		var front:Array=network.parking_frontage(int(slot.road),slot.point,true)
		if front.is_empty():continue
		var owner:=-1
		for p in family.members:
			if float(p.age)>=18 and float(p.age)<65:
				owner=int(p.id)
				if not str(p.job).is_empty():break
		if owner<0 or parked_registry.has(owner):continue
		_new_car(int(front[0].edge),float(front[0].distance),[],0,true)
		var car:Dictionary=cars[-1];car.resident=owner;car.home_lot=lot
		_park_at_slot(car,key);parked_registry[owner]=car

func _sync_transit_cars()->void:
	var running:Dictionary={}
	for car in cars:
		if car.has("bus_id"):running[car.bus_id]=true
	for id in urban.lines:
		if cars.size()>=48:break
		var l:Dictionary=urban.lines[id]
		if l.kind!="bus" or not l.active or running.has(id) or l.legs.is_empty():continue
		var leg:Dictionary=l.legs[0]
		if not _lane_clear(int(leg.route[0]),float(leg.start)):continue
		_new_car(int(leg.route[0]),float(leg.start),leg.route,0,true)
		var car:Dictionary=cars[-1];car.bus_id=id;car.bus_leg=0;car.destination=leg.end;car.bus_dwell=2.0;car.color=Color("#47a4ba");car.vehicle_type="bus";car.lane=1

func _sync_local_traffic()->void:
	_sync_transit_cars()
	_seed_saved_resident_cars()
	var active:Dictionary={};var pending_ids:Dictionary={}
	for trip in demography.pending:pending_ids[int(trip.members[0].id)]=true
	for i in range(cars.size()-1,-1,-1):
		var c:Dictionary=cars[i]
		if c.has("arrival"):
			if not pending_ids.has(int(c.arrival)) and not c.has("parked"):_retire_car(i)
			elif float(c.trip.get("stalled",0.0))>150.0 and c.turn.is_empty() and not c.has("access"):
				var exit:Array=network.exit_from_edge(int(c.edge))
				if not exit.is_empty():
					var trip:Dictionary=c.trip
					demography.arrival_cooldown[trip.home]=45.0;demography.pending.erase(trip)
					_release_slot(str(c.get("target_slot","")),c);_release_junction(c)
					for field in ["arrival","trip","keep_resident","target_slot","destination"]:c.erase(field)
					c.route=exit;c.route_pos=0;c.shuttle=true
					demography.arrivals_changed=true
				else:active[int(c.arrival)]=true
			else:active[int(c.arrival)]=true
		elif c.has("resident") and c.has("parked") and not parking_slots.has(str(c.get("current_slot",""))):_retire_car(i)
	for trip in demography.pending:
		var id:=int(trip.members[0].id)
		if active.has(id) or cars.size()>=48 or float(trip.progress)>=1.0:continue
		var home:Dictionary=demography.homes.get(trip.home,{})
		if home.is_empty() or not home.eligible:continue
		var key:=""
		var plan:Dictionary={}
		var any_access:=false
		# Find a legal round trip in an actual bay. Occupied bays are waiting capacity,
		# not an excuse to spawn on the street or to block all other pending households.
		for candidate in slots_by_lot.get(str(trip.home),[]):
			var slot:Dictionary=parking_slots[candidate]
			if not bool(slot.legal):continue
			if not slot.has("arrival_plan"):
				slot.arrival_plan=network.parking_arrival(int(slot.road),slot.point)
				slot.exit_plan=network.parking_exit(int(slot.road),slot.point)
			if slot.arrival_plan.is_empty() or slot.exit_plan.is_empty():continue
			any_access=true
			if not _slot_available(candidate):continue
			if not bool(slot.temporary) and parked_registry.size()<14:
				key=candidate;plan=slot.arrival_plan;break
			if bool(slot.temporary) and key.is_empty():
				key=candidate;plan=slot.arrival_plan
		if not any_access:
			demography.blocked_access[str(trip.home)]=true
			home.eligible=false
			continue
		if key.is_empty():continue
		var resident_vehicle:=not bool(parking_slots[key].temporary)
		if not _lane_clear(int(plan.route[0]),0.0):continue
		trip.progress=0.0;trip.dispatched=true;trip.wait=0.0;trip.stalled=0.0;trip.last_progress=0.0
		_new_car(int(plan.route[0]),0.0,plan.route,0,true)
		var car:Dictionary=cars[-1]
		car.arrival=id;car.trip_origin="";car.trip_target=str(parking_slots[key].lot);car.destination=plan.end;car.trip=trip;car.route_length=plan.length;car.target_slot=key
		car.keep_resident=resident_vehicle;car.home_lot=str(trip.home)
		_claim_slot(key,car)
	# Release pending requests for inaccessible plots; reconsider after road edits.
	for i in range(demography.pending.size()-1,-1,-1):
		if demography.blocked_access.has(str(demography.pending[i].home)):
			demography.pending.remove_at(i)
	# Only outside gateways spawn through traffic; round-robin both directions.
	var through:=0
	for c in cars:
		if not c.local:through+=1
	local_traffic_size=cars.size()-through
	if through<through_target and cars.size()<48 and not through_routes_cache.is_empty() and traffic_spawn_clock>=2.5:
		for i in range(through_routes_cache.size()):
			var r:=(traffic_gateway_cursor+i)%through_routes_cache.size()
			var route:Array=through_routes_cache[r]
			if not _lane_clear(int(route[0]),0.0):continue
			_new_car(int(route[0]),0.0,route,0,false)
			traffic_gateway_cursor=(r+1)%through_routes_cache.size();traffic_spawn_clock=0.0;break

func _direction(edge_id:int)->Vector2:
	var e:Dictionary=network.edges[edge_id]
	return (network.nodes[e.b]-network.nodes[e.a]).normalized()

func _lane_point(edge_id:int,distance:float,lane:float)->Vector2:
	var e:Dictionary=network.edges[edge_id];var dir:=_direction(edge_id)
	var p:Vector2=network.nodes[e.a]+dir*clampf(distance,0.0,float(e.length))
	var road:Dictionary=roads[e.road]
	if road.kind!="road_one":
		var fraction:=0.22
		if int(ROAD_TYPES[road.kind].lanes)==4:fraction=lerpf(0.125,0.345,clampf(lane,0.0,1.0))
		p+=Vector2(-dir.y,dir.x)*(float(road.width)*fraction)
	return p

func _pose_car(car:Dictionary,p:Vector2,dir:Vector2)->void:
	var edge:Dictionary=network.edges[int(car.edge)]
	var y:=_road_y(p,bool(roads[edge.road].bridge),roads[edge.road])+0.17
	if car.has("access"):y=_access_height(p,int(edge.road))+0.05
	car.body.position=Vector3(p.x,y,p.y)
	if dir.length_squared()>0.01:car.body.rotation.y=atan2(dir.x,dir.y)

func _position_car(car:Dictionary)->void:
	_pose_car(car,_lane_point(int(car.edge),float(car.distance),float(car.get("lane_blend",car.lane))),_direction(int(car.edge)))

func _make_turn(car:Dictionary,next:int,trim_in:float,trim_out:float)->Dictionary:
	var edge:Dictionary=network.edges[int(car.edge)]
	var a:=_lane_point(int(car.edge),float(edge.length)-trim_in,int(car.lane))
	var d1:=_direction(int(car.edge));var d2:=_direction(next)
	var entry_lane:=int(car.lane)
	if int(ROAD_TYPES[roads[network.edges[next].road].kind].lanes)==4:
		if d1.cross(d2)>0.18:entry_lane=1
		elif d1.cross(d2)<-0.18:entry_lane=0
	var b:=_lane_point(next,trim_out,float(entry_lane))
	var c1:=a+d1*maxf(0.5,trim_in*0.66);var c2:=b-d2*maxf(0.5,trim_out*0.66)
	var points:Array[Vector2]=[a];var lengths:Array[float]=[0.0];var length:=0.0
	for j in range(1,17):
		var t:=float(j)/16.0;var q:=a.bezier_interpolate(c1,c2,b,t)
		length+=points[-1].distance_to(q);points.append(q);lengths.append(length)
	return {"points":points,"lengths":lengths,"length":maxf(0.01,length),"progress":0.0,"next":next,"entry":trim_out,"entry_lane":entry_lane,"speed":float(edge.speed) if d1.dot(d2)>0.97 and not network.signals.has(edge.b) else 8.0}

func _access_path(car:Dictionary,leaving:bool)->Dictionary:
	var id:=int(car.edge);var d:=_direction(id)
	var key:=str(car.get("target_slot","") if leaving else car.get("current_slot",""))
	if not parking_slots.has(key):return {}
	var slot:Dictionary=parking_slots[key]
	var lane:=_lane_point(id,float(car.distance),1.0)
	var bay:Vector2=slot.point
	var a:=lane if leaving else bay;var b:=bay if leaving else lane
	var c1:=a+d*2.7;var c2:=b-d*2.7
	var points:Array[Vector2]=[a];var lengths:Array[float]=[0.0];var length:=0.0
	for j in range(1,21):
		var q:=a.bezier_interpolate(c1,c2,b,float(j)/20.0)
		length+=points[-1].distance_to(q);points.append(q);lengths.append(length)
	return {"points":points,"lengths":lengths,"length":maxf(0.01,length),"progress":0.0,"leaving":leaving,"slot":key}

func _begin_departure(car:Dictionary,plan:Dictionary,target:String="")->bool:
	if plan.is_empty() or not car.has("parked") or not parking_slots.has(str(car.get("current_slot",""))):return false
	var first:=int(plan.route[0])
	if not _lane_clear(first,float(plan.start),car,1):return false
	car.edge=first;car.distance=float(plan.start);car.route=plan.route;car.route_pos=0;car.destination=float(plan.end);car.lane=1
	car.erase("lane_blend");car.erase("lane_change");car.turn={};car.velocity=0.0
	var path:=_access_path(car,false)
	if path.is_empty():return false
	if not target.is_empty():car.target_slot=target;_claim_slot(target,car)
	car.access=path;car.erase("parked")
	if traffic_index_active:_index_traffic_car(car,first)
	return true

# Insert an on-route stop without dropping the primary assignment. Both bays
# are claimed by this truck until the primary journey resumes.
func _try_waste_route_pickup(car:Dictionary)->void:
	if str(car.get("vehicle_type",""))!="garbage" or not car.has("service_order") or not car.has("return_lot") or car.get("finish_run",false) or car.has("waste_resume") or int(car.reserved)>=0:return
	if traffic_clock<float(car.get("waste_scan_at",0.0)):return
	car.waste_scan_at=traffic_clock+0.8
	var stop:Dictionary=civic.route_pickup(self,car)
	if stop.is_empty():return
	var oid:int=civic.assign_pickup(int(stop.id),int(car.service_orders[0]),int(stop.amount))
	if oid<0:return
	car.waste_resume={"order":int(car.service_order),"slot":str(car.target_slot)}
	car.service_order=oid;car.service_orders.append(oid)
	car.target_slot=stop.bay;_claim_slot(str(stop.bay),car)
	car.trip_target=str(parking_slots[stop.bay].lot)
	car.route=car.route.slice(int(car.route_pos),int(stop.leg)+1);car.route_pos=0;car.destination=float(stop.at)

func _resume_waste_primary(car:Dictionary,source:String)->bool:
	if not car.has("waste_resume"):return false
	var resume:Dictionary=car.waste_resume
	var target:=str(resume.slot)
	if parking_slots.has(source) and parking_slots.has(target) and parking_owner.get(target,-1)==car.body.get_instance_id():
		var a:Dictionary=parking_slots[source];var b:Dictionary=parking_slots[target]
		var plan:Dictionary=network.parking_commute(int(a.road),a.point,int(b.road),b.point)
		if _begin_departure(car,plan,target):
			car.service_order=int(resume.order);car.trip_origin=str(a.lot);car.trip_target=str(b.lot)
			car.erase("waste_resume");return true
		# Brief traffic congestion should not cause the original order to disappear.
		if not plan.is_empty() and float(car.parked)<18.0:return true
	# The original bay disappeared or could not be reached: requeue the
	# uncollected assignment and retain all actually loaded garbage.
	_release_slot(target,car);civic.lost_vehicle(int(resume.order))
	car.service_orders.erase(int(resume.order));car.erase("waste_resume")
	return false

func _complete_parking(car:Dictionary,key:String)->void:
	if car.has("arrival"):
		car.trip.progress=1.0
		if bool(car.get("keep_resident",false)):
			car.resident=int(car.arrival);parked_registry[int(car.resident)]=car
		else:car.shuttle=true
		car.erase("arrival");car.erase("trip");car.erase("keep_resident")
	if car.has("commute"):
		commuters_finished+=1;car.erase("commute")
	_park_at_slot(car,key)
	if car.has("service_order"):
		if car.get("retire_at_bay",false):
			for oid in car.get("service_orders",[car.service_order]):civic.arrived(self,int(oid),false)
			civic.refresh_after_service(self)
			car.erase("service_order");car.erase("service_orders")
		else:
			# The truck has reached the loading bay but only collects after stopping.
			car.collecting=true
	if car.has("incident_id"):car.responding=true

func _release_junction(car:Dictionary)->void:
	var node:=int(car.reserved)
	if node>=0 and junction_owner.get(node,-1)==car.body.get_instance_id():junction_owner.erase(node)
	car.reserved=-1

func _retire_car(i:int)->void:
	var car:Dictionary=cars[i];_release_junction(car)
	if traffic_index_active:car.retired=true
	if car.has("service_order"):
		for oid in car.get("service_orders",[car.service_order]):civic.lost_vehicle(int(oid))
	if car.has("incident_id"):society.vehicle_lost(int(car.incident_id))
	if car.has("trip"):
		car.trip.dispatched=false;car.trip.progress=0.0;car.trip.wait=0.0
	for key in [str(car.get("current_slot","")),str(car.get("target_slot","")),str(car.get("waste_resume",{}).get("slot",""))]:_release_slot(key,car)
	if car.has("resident"):parked_registry.erase(int(car.resident))
	car.body.queue_free();cars.remove_at(i)

func _travel_progress(car:Dictionary)->void:
	if not car.has("arrival"):return
	var d:=float(car.distance)
	for j in range(int(car.route_pos)):d+=float(network.edges[car.route[j]].length)
	car.trip.progress=maxf(float(car.trip.progress),minf(0.999,d/maxf(1.0,float(car.route_length))))

func _advance_traffic(delta:float)->void:
	traffic_index.clear();traffic_index_active=true
	for c in cars:
		_index_traffic_car(c,int(c.edge))
		if not c.turn.is_empty():_index_traffic_car(c,int(c.turn.next))
	for i in range(cars.size()-1,-1,-1):
		var car:Dictionary=cars[i]
		var edge:Dictionary=network.edges[int(car.edge)]
		if car.has("bus_dwell"):
			car.bus_dwell=maxf(0.0,float(car.bus_dwell)-delta);car.velocity=0.0
			if car.bus_dwell>0:continue
			var l:Dictionary=urban.lines.get(car.bus_id,{})
			if l.is_empty() or not bool(l.active) or l.legs.is_empty():_retire_car(i);continue
			var leg:Dictionary=l.legs[int(car.bus_leg)]
			if int(leg.route[0])!=int(car.edge) or absf(float(leg.start)-float(car.distance))>0.1:_retire_car(i);continue
			car.route=leg.route;car.route_pos=0;car.destination=leg.end;car.erase("bus_dwell")
		if car.has("parked"):
			if car.has("return_lot"):
				car.parked=float(car.parked)+delta
				var dwell:=WASTE_STOP_SECONDS if str(car.get("vehicle_type",""))=="garbage" and car.has("service_order") else 4.0
				if float(car.parked)>=dwell:
					if car.get("collecting",false):
						var lot:=str(parking_slots.get(str(car.current_slot),{}).get("lot",""))
						if civic.pickup_at(self,int(car.service_order),lot):
							if str(car.get("vehicle_type",""))=="garbage":civic.collect_same_lot(self,car)
						else:
							civic.lost_vehicle(int(car.service_order));car.service_orders.erase(int(car.service_order))
							car.finish_run=true
						car.erase("collecting");civic.refresh_after_service(self)
					if car.get("responding",false):
						society.vehicle_arrived(self,int(car.incident_id),str(parking_slots.get(str(car.current_slot),{}).get("lot","")));car.erase("incident_id");car.erase("responding");_refresh_city_alerts()
					var source:=str(car.current_slot)
					if car.has("waste_resume") and _resume_waste_primary(car,source):continue
					if str(car.get("vehicle_type",""))=="garbage" and car.has("service_order") and not car.get("finish_run",false):
						var stop:Dictionary=civic.next_pickup(self,car)
						if not stop.is_empty():
							if stop.get("same_lot",false):
								var oid:int=civic.assign_pickup(int(stop.id),int(car.service_orders[0]),int(stop.amount))
								if oid>=0:car.service_order=oid;car.service_orders.append(oid);car.collecting=true;car.parked=0.0;continue
							elif _begin_departure(car,stop.plan,stop.dest):
								var oid:int=civic.assign_pickup(int(stop.id),int(car.service_orders[0]),int(stop.amount))
								if oid>=0:
									car.service_order=oid;car.service_orders.append(oid);car.trip_origin=str(parking_slots[source].lot);car.trip_target=str(parking_slots[stop.dest].lot)
								continue
							# A temporarily occupied lane is not a reason to abort collection.
							elif float(car.parked)<18.0:continue
						car.finish_run=true
					var target:=str(car.get("return_slot",""))
					if not _slot_available(target):
						target=""
						for bay in service_slots_by_lot.get(str(car.return_lot),[]):
							if _slot_available(bay):target=bay;break
					if target.is_empty():target=_find_slot(str(car.return_lot),false)
					if target.is_empty():target=_find_slot(str(car.return_lot),true,false)
					if parking_slots.has(source) and not target.is_empty():
						var a:Dictionary=parking_slots[source];var b:Dictionary=parking_slots[target];var plan:Dictionary=network.parking_commute(int(a.road),a.point,int(b.road),b.point)
						if _begin_departure(car,plan,target):
							car.trip_origin=str(a.lot);car.trip_target=str(b.lot);car.erase("return_lot");car.retire_at_bay=true
						elif plan.is_empty() and float(car.parked)>80:_retire_car(i)
					elif float(car.parked)>80:
						# Depot/bay removed: recover the outstanding order instead of leaving with invisible waste.
						_retire_car(i)
				continue
			if car.has("retire_at_bay"):
				_retire_car(i);continue
			if car.has("shuttle"):
				car.parked=float(car.parked)+delta
				var key:=str(car.get("current_slot",""))
				if not parking_slots.has(key):_retire_car(i);continue
				if float(car.parked)>=3.0:
					var slot:Dictionary=parking_slots[key]
					if _begin_departure(car,network.parking_exit(int(slot.road),slot.point)):
						car.trip_origin=str(slot.lot);car.trip_target=""
			continue
		if car.has("access"):
			var access:Dictionary=car.access
			access.progress=minf(float(access.length),float(access.progress)+delta*2.5)
			var segment:=1
			while segment<access.lengths.size()-1 and float(access.lengths[segment])<float(access.progress):segment+=1
			var pa:Vector2=access.points[segment-1];var pb:Vector2=access.points[segment]
			var u:=clampf((float(access.progress)-float(access.lengths[segment-1]))/maxf(0.001,float(access.lengths[segment])-float(access.lengths[segment-1])),0,1)
			_pose_car(car,pa.lerp(pb,u),(pb-pa).normalized())
			if float(access.progress)>=float(access.length):
				if access.leaving:
					_complete_parking(car,str(access.slot))
				else:
					_release_slot(str(access.slot),car);car.erase("current_slot");car.erase("access")
			continue
		var turn:Dictionary=car.turn
		if not turn.is_empty():
			car.velocity=move_toward(float(car.velocity),minf(float(edge.speed),float(turn.get("speed",8.0))),delta*4.0)
			turn.progress=minf(float(turn.length),float(turn.progress)+float(car.velocity)*delta)
			var j:=1
			while j<turn.lengths.size()-1 and float(turn.lengths[j])<float(turn.progress):j+=1
			var a:Vector2=turn.points[j-1];var b:Vector2=turn.points[j]
			var t:=clampf((float(turn.progress)-float(turn.lengths[j-1]))/maxf(0.001,float(turn.lengths[j])-float(turn.lengths[j-1])),0,1)
			_pose_car(car,a.lerp(b,t),(b-a).normalized())
			if float(turn.progress)>=float(turn.length):
				car.edge=turn.next;car.distance=turn.entry;car.lane=int(turn.entry_lane);car.erase("lane_blend");car.erase("lane_change");car.route_pos=int(car.route_pos)+1;car.turn={};_release_junction(car);_travel_progress(car)
			continue
		_try_waste_route_pickup(car)
		var route:Array=car.route
		var last_leg:bool=not route.is_empty() and int(car.route_pos)>=route.size()-1
		var destination:float=float(car.get("destination",edge.length)) if last_leg else float(edge.length)
		var next:=-1
		if not last_leg:
			if not route.is_empty():next=int(route[int(car.route_pos)+1])
			else:next=-1
		var node:=int(edge.b);var dir:=_direction(int(car.edge))
		var trim_in:=0.0;var trim_out:=0.0
		var signalized:bool=network.signals.has(node)
		var junction:bool=network.approaches.get(node,[]).size()>=3
		if next>=0:
			var trim:=float(network.signals[node].setback)+2.5 if signalized else (4.0 if junction or dir.dot(_direction(next))<0.97 else 0.8)
			trim_in=minf(trim,float(edge.length)*0.45);trim_out=minf(trim,float(network.edges[next].length)*0.45)
			if int(car.route_pos)+1==route.size()-1 and car.has("destination"):trim_out=minf(trim_out,float(car.destination))
		if next>=0:trim_in=minf(trim_in,maxf(0.0,float(edge.length)-float(car.distance)))
		var end:=destination-trim_in if next>=0 else destination
		var limit:=end;var speed:=float(edge.speed)*lerpf(1.0,0.82,urban.weather_amount)
		if str(car.get("vehicle_type","")) in ["truck","garbage","bus","fire"]:speed=minf(speed,22.0)
		var toll_crossings:Array=[]
		for ti in range(tolls.size()):
			var toll:Dictionary=tolls[ti]
			if int(toll.road)!=int(edge.road):continue
			var tp:=Vector2(toll.x,toll.z)
			var ea:Vector2=network.nodes[edge.a];var eb:Vector2=network.nodes[edge.b]
			if _dist(tp,ea,eb)>0.7:continue
			var td:=ea.distance_to(Geometry2D.get_closest_point_to_segment(tp,ea,eb))
			if absf(td-float(car.distance))<35:speed=minf(speed,5.5)
			if float(car.distance)<td:toll_crossings.append({"index":ti,"at":td})
		var wide:bool=int(ROAD_TYPES[roads[edge.road].kind].lanes)==4
		var desired:=int(car.lane)
		if wide and car.local:
			desired=1
			if next>=0 and dir.cross(_direction(next)) < -0.18:desired=0
		if wide and not car.local and next>=0 and dir.dot(_direction(next))>0.96:
			# On highways, overtake a slower lead vehicle only when the adjacent lane is clear.
			for other in _edge_cars(int(car.edge)):
				if other==car or other.get("retired",false) or int(other.edge)!=int(car.edge) or int(other.lane)!=int(car.lane):continue
				var gap:=float(other.distance)-float(car.distance)
				if gap>5.0 and gap<35.0 and float(other.velocity)<float(edge.speed)*0.70:
					desired=1-int(car.lane);break
		if wide and desired!=int(car.lane) and not car.has("lane_change") and _lane_clear(int(car.edge),float(car.distance),car,desired):
			car.lane_change={"target":desired,"progress":0.0}
		if car.has("lane_change"):
			var change:Dictionary=car.lane_change
			if _lane_clear(int(car.edge),float(car.distance),car,int(change.target)):
				change.progress=minf(1.0,float(change.progress)+delta*0.65)
				car.lane_blend=lerpf(float(car.lane),float(change.target),smoothstep(0.0,1.0,float(change.progress)))
				if float(change.progress)>=1.0:car.lane=int(change.target);car.erase("lane_change");car.erase("lane_blend")
		# Do not brake to a stop just because a lane change is desired early.
		# Only enforce turn-lane alignment on the immediate junction approach.
		if wide and (int(car.lane)!=desired or car.has("lane_change")) and next>=0 and end-float(car.distance)<22.0:
			limit=minf(limit,maxf(float(car.distance),end-4.0))
		if next>=0 and not junction and not _lane_clear(next,trim_out):limit=minf(limit,maxf(float(car.distance),end-1.0))
		if next>=0 and (signalized or junction):
			var stop:=maxf(0.0,float(edge.length)-maxf(trim_in+1.5,network.stop_distance(node)))
			var owner:int=junction_owner.get(node,-1)
			var can_enter:bool=(not signalized or network.green(node,dir,traffic_clock)) and (owner==-1 or owner==car.body.get_instance_id()) and not people.crossing_busy(node) and _lane_clear(next,trim_out)
			if int(car.reserved)!=node:
				if not can_enter:limit=minf(limit,maxf(float(car.distance),stop))
				elif float(car.distance)>=stop-0.8:
					junction_owner[node]=car.body.get_instance_id();car.reserved=node
			if int(car.reserved)!=node and float(car.distance)<stop:limit=minf(limit,stop)
		for other in _edge_cars(int(car.edge)):
			if other==car or other.get("retired",false) or other.has("parked") or int(other.edge)!=int(car.edge):continue
			if int(ROAD_TYPES[roads[edge.road].kind].lanes)==4 and int(other.lane)!=int(car.lane) and not car.has("lane_change") and not other.has("lane_change"):continue
			var gap:=float(other.distance)-float(car.distance)
			if gap>0:limit=minf(limit,maxf(float(car.distance),float(other.distance)-(12.0 if str(other.get("vehicle_type","")) in ["truck","bus","garbage","fire"] or str(car.get("vehicle_type","")) in ["truck","bus","garbage","fire"] else 6.5)))
		if next>=0 and (junction or dir.dot(_direction(next))<0.97) and end-float(car.distance)<18.0:speed=minf(speed,8.0)
		# Braking distance, not a sudden freeze when the light changes.
		if limit<end-0.01:speed=minf(speed,sqrt(maxf(0.0,2.0*4.5*(limit-float(car.distance)))))
		car.velocity=move_toward(float(car.velocity),speed,delta*(3.2 if speed>float(car.velocity) else 6.0))
		car.distance=minf(limit,float(car.distance)+float(car.velocity)*delta)
		for crossing in toll_crossings:
			if float(car.distance)>=float(crossing.at):
				var t:Dictionary=tolls[crossing.index];var fee:int=int(t.fee)
				t.passed=int(t.get("passed",0))+1;toll_revenue+=fee;funds+=fee
		_position_car(car);_travel_progress(car)
		if float(car.distance)>=end-0.01:
			if next>=0:
				if (signalized or junction) and int(car.reserved)!=node:car.velocity=0.0;continue
				if not network.legal_transition(int(car.edge),next):_retire_car(i);continue
				car.turn=_make_turn(car,next,trim_in,trim_out);car.erase("next");_index_traffic_car(car,next)
			elif car.has("bus_id"):
				var l:Dictionary=urban.lines.get(car.bus_id,{})
				if l.is_empty() or not l.active:_retire_car(i);continue
				car.bus_leg=(int(car.bus_leg)+1)%l.legs.size();car.bus_dwell=2.8;car.velocity=0.0;_release_junction(car)
			elif car.has("target_slot"):
				var path:=_access_path(car,true)
				if path.is_empty():_retire_car(i);continue
				car.access=path;car.velocity=2.5;_release_junction(car)
			elif car.has("commute"):
				# Compatibility for isolated test journeys without a parked destination.
				commuters_finished+=1;_retire_car(i)
			elif not car.local or car.has("shuttle"):_retire_car(i)
			else:car.velocity=0.0

	traffic_index_active=false;traffic_index.clear()

func _sync_commuters()->void:
	# Sample a bounded number of actual workers, never invent trips in an empty city.
	var hour:float=demography.hour
	var evening:=hour>=17.0 and hour<20.0
	var morning:=hour>=7.0 and hour<10.0
	if not evening and not morning:return
	var shift:=demography.day*2+(1 if evening else 0)
	if shift!=commute_shift:
		commute_shift=shift;commute_seen.clear();commuters_started=0;commuters_finished=0;commuters_walked=0;commute_rebuild=true
	if commute_rebuild:
		commute_samples.clear()
		# Stratified, stable sample over resident IDs; retain at most 20 per shift.
		var candidates:Array=[]
		for household in demography.households.values():
			var home:Dictionary=demography.homes.get(household.home,{})
			if home.is_empty():continue
			for person in household.members:
				var work:Dictionary=demography.workplaces.get(str(person.get("job","")),{})
				if work.is_empty():continue
				var id:=int(person.id)
				candidates.append({"key":id,"home":home,"work":work,"rank":posmod(id*7919+shift*137,104729)})
		candidates.sort_custom(func(a,b):return int(a.rank)<int(b.rank))
		for i in range(mini(20,candidates.size())):commute_samples.append(candidates[i])
		commute_rebuild=false
	for sample in commute_samples:
		var id:int=sample.key
		var offset:=float(posmod(id*47,90))/60.0
		if commute_seen.has(id) or hour<(17.0 if evening else 7.0)+offset:continue
		var a:Dictionary=sample.work if evening else sample.home
		var b:Dictionary=sample.home if evening else sample.work
		var mode:String=urban.mode_by_person.get(id,"")
		if mode=="walk":commuters_walked+=1;commute_seen[id]=true;continue
		if mode=="unserved":commute_seen[id]=true;continue
		if mode in ["bus","metro","rail"]:commute_seen[id]=true;continue
		if mode=="taxi":
			if _dispatch_sample_trip(str(a.id),str(b.id),"taxi"):commute_seen[id]=true;commuters_started+=1
			continue
		var car:Dictionary=parked_registry.get(id,{})
		if car.is_empty():
			var direct:=Vector2(a.x,a.z).distance_to(Vector2(b.x,b.z))
			if direct<=180.0:commuters_walked+=1
			commute_seen[id]=true;continue
		if not car.has("parked"):continue
		var source:=str(car.get("current_slot",""))
		if not parking_slots.has(source):continue
		var dest_lot:=str(b.get("id",""))
		if dest_lot.is_empty() or str(parking_slots[source].lot)==dest_lot:commute_seen[id]=true;continue
		var target:=_find_slot(dest_lot,true,evening)
		if target.is_empty():continue
		var src:Dictionary=parking_slots[source];var dst:Dictionary=parking_slots[target]
		var plan:=network.parking_commute(int(src.road),src.point,int(dst.road),dst.point)
		if plan.is_empty():continue
		if _begin_departure(car,plan,target):
			car.commute=id;car.trip_origin=str(src.lot);car.trip_target=str(dst.lot);commute_seen[id]=true;commuters_started+=1

func service_plan(source:String,target:String,free_only:bool=true,dedicated:bool=true)->Dictionary:
	# The non-reserving feasibility queries in service allocation reuse paths
	# until bay geometry changes. Actual dispatch still evaluates current traffic.
	var cache_key:=source+">"+target+":"+str(dedicated)
	if not free_only and planned_service_routes.has(cache_key):return planned_service_routes[cache_key]
	var best:Dictionary={}
	var origins:Array=service_slots_by_lot.get(source,[]) if dedicated else slots_by_lot.get(source,[])
	if origins.is_empty():origins=slots_by_lot.get(source,[])
	var destinations:Array=service_slots_by_lot.get(target,[]) if dedicated else slots_by_lot.get(target,[])
	if destinations.is_empty():destinations=slots_by_lot.get(target,[])
	for origin in origins:
		if not parking_slots.has(origin) or not bool(parking_slots[origin].legal) or (free_only and parking_owner.has(origin)):continue
		var a:Dictionary=parking_slots[origin]
		for dest in destinations:
			if not parking_slots.has(dest) or not bool(parking_slots[dest].legal) or (free_only and parking_owner.has(dest)):continue
			var b:Dictionary=parking_slots[dest]
			var plan:Dictionary=network.parking_commute(int(a.road),a.point,int(b.road),b.point)
			if plan.is_empty():continue
			var back:Dictionary=network.parking_commute(int(b.road),b.point,int(a.road),a.point)
			if back.is_empty():continue
			var length:float=float(plan.length)+float(back.length)
			if best.is_empty() or length<float(best.length):best={"origin":origin,"dest":dest,"plan":plan,"length":length}
	if not free_only:
		if planned_service_routes.size()>=4096:planned_service_routes.clear()
		planned_service_routes[cache_key]=best
	return best

func _dispatch_sample_trip(source:String,target:String,kind:String,order_id:int=-1,incident_id:int=-1)->bool:
	if cars.size()>=58:return false
	if kind in ["health","fire","security"] and incident_id<0:return false
	var choice:=service_plan(source,target)
	if choice.is_empty():return false
	var origin:String=choice.origin;var dest:String=choice.dest
	var plan:Dictionary=choice.plan
	_new_car(int(plan.route[0]),float(plan.start),plan.route,0,true)
	var car:Dictionary=cars[-1];_park_at_slot(car,origin)
	if not _begin_departure(car,plan,dest):_retire_car(cars.size()-1);return false
	car.vehicle_type=kind;car.trip_origin=source;car.trip_target=target;car.service_origin=source;car.return_lot=source;car.return_slot=origin;car.service_sample=true
	if order_id>=0:car.service_order=order_id;car.service_orders=[order_id]
	if incident_id>=0:car.incident_id=incident_id
	car.color={"taxi":Color("#f2bf4c"),"fire":Color("#ce423b"),"health":Color("#e1e8e5"),"security":Color("#768ea4"),"death":Color("#444b51"),"garbage":Color("#689455")}.get(kind,Color("#709b63"))
	return true

func _sync_trade_traffic()->void:
	# Dispatch a bounded visual sample of real orders using legal parking routes.
	# Accounting runs in simulated hours even for orders not represented by a car.
	var budget:=2
	for trip in society.delivered_trips:
		if trip.mode=="service":
			continue # Emergency vehicles are dispatched exclusively by society.incidents.
		if budget<=0 or cars.size()>=48:break
		var source:String=str(trip.get("source_id",society.live.get(trip.get("source",""),"")))
		var target:String=str(trip.get("target_id",society.live.get(trip.get("target",""),"")))
		var destination:=_find_slot(target,false)
		if destination.is_empty():destination=_find_slot(target,true,false)
		if trip.mode=="import":
			if destination.is_empty():continue
			var bay:Dictionary=parking_slots[destination]
			var plan:Dictionary=network.parking_arrival(int(bay.road),bay.point)
			if plan.is_empty() or not _lane_clear(int(plan.route[0]),0.0):continue
			_new_car(int(plan.route[0]),0.0,plan.route,0,true)
			var car:Dictionary=cars[-1]
			car.trip_origin="";car.trip_target=target;car.cargo=str(trip.get("product","goods"));car.cargo_units=int(trip.get("amount",0));car.target_slot=destination;car.destination=plan.end;car.shuttle=true;car.color=Color("#dcad69");car.scale=1.16;car.vehicle_type="truck"
			_claim_slot(destination,car);budget-=1
		else:
			var origin:=_find_slot(source,false)
			if origin.is_empty():origin=_find_slot(source,true,false)
			if origin.is_empty() or (trip.mode!="export" and destination.is_empty()):continue
			var bay:Dictionary=parking_slots[origin]
			var plan:Dictionary=network.parking_exit(int(bay.road),bay.point) if trip.mode=="export" else network.parking_commute(int(bay.road),bay.point,int(parking_slots[destination].road),parking_slots[destination].point)
			if plan.is_empty():continue
			_new_car(int(plan.route[0]),float(plan.start),plan.route,0,true)
			var car:Dictionary=cars[-1]
			_park_at_slot(car,origin)
			if _begin_departure(car,plan,destination):
				car.trip_origin=source;car.trip_target=target;car.cargo=str(trip.get("product","goods"));car.cargo_units=int(trip.get("amount",0));car.shuttle=true;car.color=Color("#dcad69") if trip.mode!="service" else Color("#e26253") if trip.service=="fire" else Color("#dce7f1");car.scale=1.16;car.vehicle_type="truck";budget-=1
			else:_retire_car(cars.size()-1)

func _tick_utilities()->void:
	utility_clock=0.0
	var before_social:int=society.last_hour
	society.tick(self)
	if society.last_hour>before_social:_sync_trade_traffic()
	var upgrade:bool=urban.tick(self)
	economy.settle(self)
	var before:Array=utilities.road_pressure.duplicate(true);var old_pollution:Array=utilities.pollution_sites.duplicate(true)
	var old_pipes:Array=utilities.pipe_power.duplicate()
	_calculate_water()
	if upgrade:_redraw_development(true)
	if before!=utilities.road_pressure or old_pipes!=utilities.pipe_power or old_pollution!=utilities.pollution_sites:
		_refresh_utility_overlays()
	else:
		for index in facility_markers:
			var m:MeshInstance3D=facility_markers[index]
			var active:bool=utilities.facility_state.get(index,{}).get("active",false)
			if is_instance_valid(m):m.material_override=_mat(Color("#53bd87") if active else Color("#e1b15e"))
	changed.emit()

func cycle_speed()->void:
	time_speed=(time_speed+1)%4;changed.emit()

func advance_development(seconds:float,ignore_demand:bool=true)->void:
	var allowed:Dictionary={}
	if not ignore_demand:
		for kind in ["res_low","res_high","com_low","com_high","ind_low","office"]:allowed[kind]=demography.can_start(kind)
	var completed:=development.advance(seconds,allowed)
	if completed:
		_calculate_water();_refresh_utility_overlays()
	if development.render_changed:
		_redraw_development(completed)
		changed.emit()
	if not inspected_plot.is_empty():_inspect_plot()

# Zoning changes do not alter roads, signals, active traffic, or manual
# buildings. Reuse the already validated road-cell geometry and only recolor.
func _recolor_zone_grid()->void:
	if not committed_grid.visible or committed_grid.mesh==null or zone_cells.is_empty():return
	var arrays:Array=committed_grid.mesh.surface_get_arrays(0)
	var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	if vertices.size()!=zone_cells.size()*5:
		_update_committed_grid();return
	var colors:=PackedColorArray();colors.resize(vertices.size())
	for i in range(zone_cells.size()):
		var id:String=zone_cells[i].id
		var color:Color=ZONE_TYPES.get(zones[id].kind,Color.WHITE) if zones.has(id) else Color(0.81,0.92,0.79,0.0)
		for j in range(5):colors[i*5+j]=color
	arrays[Mesh.ARRAY_COLOR]=colors
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays);committed_grid.mesh=mesh

func _rebuild_zones(changes:Dictionary,previous:Dictionary,undoing:bool=false)->void:
	var started:=Time.get_ticks_usec()
	var scope:Dictionary={};var dirty:=Rect2();var has_dirty:=false;var dirty_complete:=true
	for id in changes:
		var parts:=str(id).split(":")
		if parts.size()==4:scope[parts[0]+":"+parts[1]]=true
		var z:Variant=zones.get(id,changes[id])
		if z==null:dirty_complete=false;continue
		var pt:=Vector2(z.x,z.z)
		var rect:=Rect2(pt,Vector2.ZERO).grow(float(z.size)*0.5+5.0)
		dirty=dirty.merge(rect) if has_dirty else rect;has_dirty=true
	var completed_changed:=false
	for p in previous.values():
		if development.stage(p)==4:completed_changed=true;break
	development.reconcile(zones,roads,false,scope);queued_signature=-1
	# Undo may restore a completed parcel as well as remove one.
	if undoing and not completed_changed:
		for p in development.plots.values():
			if development.stage(p)!=4:continue
			for cell in p.cells:
				if changes.has(cell):completed_changed=true;break
			if completed_changed:break
	if completed_changed:
		_calculate_water();_refresh_utility_overlays();commute_rebuild=true
	else:demography._stats(development.plots)
	_redraw_development(completed_changed)
	_recolor_zone_grid()
	var all_buildings:=buildings.duplicate()
	for z in zones.values():all_buildings.append({"x":z.x,"z":z.z,"radius":float(z.size)*0.5})
	terrain.clear_construction(roads,all_buildings,dirty if has_dirty and dirty_complete else Rect2())
	zone_local_commits+=1;zone_commit_ms=float(Time.get_ticks_usec()-started)/1000.0
	changed.emit()

func _redraw_queued(plots:Dictionary)->void:
	# Keep future sites inexpensive: one ground-colored mesh for all reserved
	# parcels, rather than foundations and landscaping for every unstarted lot.
	var signature:=hash(plots.keys())
	if signature==queued_signature:return
	queued_signature=signature
	var vertices:=PackedVector3Array();var indices:=PackedInt32Array()
	for p in plots.values():
		var poly:PackedVector2Array=ACCESS.polygon(p)
		if poly.size()<3:continue
		# Shrink slightly so adjacent plots remain readable from the street.
		var center:=Vector2(p.x,p.z);var base:=vertices.size()
		for v in poly:
			var q:=v.lerp(center,0.045)
			vertices.append(Vector3(q.x,terrain.surface_height_at(q.x,q.y)+0.045,q.y))
		for i in Geometry2D.triangulate_polygon(poly):indices.append(base+i)
	if indices.is_empty():queued_visual.mesh=null;return
	var arr:=[];arr.resize(Mesh.ARRAY_MAX);arr[Mesh.ARRAY_VERTEX]=vertices;arr[Mesh.ARRAY_INDEX]=indices
	var normals:=PackedVector3Array();normals.resize(vertices.size());normals.fill(Vector3.UP);arr[Mesh.ARRAY_NORMAL]=normals
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr);queued_visual.mesh=mesh

func _redraw_development(redraw_complete:bool=true)->void:
	# Ongoing construction does not recreate the completed city every tick.
	var staged:Dictionary={};var queued:Dictionary={}
	for id in development.plots:
		var stage:=development.stage(development.plots[id])
		if stage==0:queued[id]=development.plots[id]
		elif stage<4:staged[id]=development.plots[id]
	_redraw_queued(queued)
	for node in site_visual.get_children():
		site_visual.remove_child(node);node.queue_free()
	zone_models.draw(site_visual,staged,development)
	if redraw_complete:
		for node in finished_visual.get_children():
			finished_visual.remove_child(node);node.queue_free()
		var completed:Dictionary=development.completed_plots()
		for id in completed:
			if completed[id].kind=="ind_low":
				var z:Dictionary=completed[id].duplicate()
				z.sector=str(society.companies.get(society._key(z),{}).get("sector","auto"));completed[id]=z
		zone_models.draw(finished_visual,completed,development,true)
		plot_decks=zone_models.decks.duplicate()
		_refresh_alert_data()
		_rebuild_access()
		update_night_lighting(night_amount)
	zone_visual.visible=true

func _process(delta:float)->void:
	if is_instance_valid(urban_view):urban_view.frame(minf(delta,0.1),minf(delta,0.1)*(0.0 if simulation_paused else time_speed))
	if simulation_paused or time_speed==0:return
	urban.weather_amount=move_toward(urban.weather_amount,urban.weather_target,minf(delta,0.1)*0.035*time_speed)
	var elapsed:=minf(delta,0.25)*time_speed
	lighting_refresh_clock+=delta;incident_retry_clock+=delta
	traffic_spawn_clock+=elapsed
	development_clock+=elapsed
	if development_clock>=0.55:
		var seconds:=development_clock;development_clock=0.0
		if development.active>0 or development.queued>0:advance_development(seconds,false)
	population_clock+=elapsed
	if population_clock>=0.8:
		var seconds:=population_clock;population_clock=0.0
		demography.tick(seconds,development.plots,false)
		civic.day_tick(self)
		civic.fleet_tick(self)
		if incident_retry_clock>=0.8 and society.incidents.any(func(t):return not t.get("dispatched",false)):
			incident_retry_clock=0.0;society._incidents(self,society._now(self))
		_refresh_city_alerts()
		if demography.arrivals_changed:commute_rebuild=true
		_sync_local_traffic()
		if economy.slot(demography)>economy.last_slot:_tick_utilities()
		_sync_commuters()
		if lighting_refresh_clock>=1.0:
			lighting_refresh_clock=0.0;update_night_lighting(night_amount)
		if not inspected_plot.is_empty():_inspect_plot()
		else:changed.emit()
	utility_clock+=elapsed
	if utility_clock>=5.0:
		utility_clock=0.0
		if not buildings.is_empty() or not urban.lines.is_empty() or urban.loan_balance>0:_tick_utilities()
	for rotor in wind_rotors:
		if is_instance_valid(rotor.node):
			rotor.angle=fposmod(float(rotor.angle)+minf(delta,0.1)*time_speed*1.05*utilities.wind_factor,TAU)
			# GLB rotor geometry is in its local XZ plane: local Y is the shaft.
			rotor.node.basis=rotor.rest*Basis(Vector3.UP,float(rotor.angle))
	effluent_time+=minf(delta,0.1)*time_speed
	for mat in effluent_materials:mat.set_shader_parameter("flow_time",effluent_time)
	if is_instance_valid(people):people.draw_frame(minf(delta,0.15)*time_speed,city_camera,demography,network,terrain,population_clock,traffic_clock,junction_owner)
	if network.edges.is_empty():return
	# Fixed simulation steps: avoid 3 expensive full traffic sweeps per
	# rendered frame at 3x. Bound catch-up to prevent a slow-frame spiral.
	traffic_accumulator=minf(traffic_accumulator+minf(delta,0.1)*time_speed,TRAFFIC_STEP*6.0)
	var steps:=0
	while traffic_accumulator>=TRAFFIC_STEP and steps<4:
		traffic_accumulator-=TRAFFIC_STEP;steps+=1
		traffic_clock+=TRAFFIC_STEP;_advance_traffic(TRAFFIC_STEP)
	if steps>0:
		for head in signal_heads:
			var state:int=network.signal_state(head.node,head.dir,traffic_clock)
			if int(head.get("last_state",-1))==state:continue
			head.last_state=state;head.green.visible=state==2;head.amber.visible=state==1;head.red.visible=state==0
	traffic_render_clock+=delta
	if traffic_render_clock>=traffic_render_interval:traffic_render_clock=0.0;_redraw_traffic_batch()


func _access_height(p:Vector2,road:int)->float:
	if road<0 or road>=roads.size():return terrain.surface_height_at(p.x,p.y)+0.10
	var r:Dictionary=roads[road]
	var dist:=ROAD_GEOMETRY.distance(p,ROAD_GEOMETRY.points(r))
	var edge:=float(r.width)*0.5
	return lerpf(_road_y(p,bool(r.bridge))+0.16,terrain.surface_height_at(p.x,p.y)+0.10,smoothstep(edge-0.3,edge+3.5,dist))

func _access_strip(st:SurfaceTool,a:Vector2,b:Vector2,width:float,road:int,color:Color)->void:
	var length:=a.distance_to(b)
	if length<0.04:return
	var n:=Vector2(-(b-a).normalized().y,(b-a).normalized().x)
	var steps:=maxi(1,ceili(length/1.8));var across:=maxi(1,ceili(width/2.0))
	for i in range(steps):
		for j in range(across):
			for uv in [Vector2(0,0),Vector2(0,1),Vector2(1,0),Vector2(1,0),Vector2(0,1),Vector2(1,1)]:
				var q:Vector2=a.lerp(b,(float(i)+uv.y)/steps)+n*((float(j)+uv.x)/across-0.5)*width
				st.set_normal(Vector3.UP);st.set_color(color);st.add_vertex(Vector3(q.x,_access_height(q,road)+0.02,q.y))

func _entry_ramp(st:SurfaceTool,a:Vector2,b:Vector2,road:int,deck:float)->void:
	var length:=a.distance_to(b)
	if length<0.01:return
	var n:=Vector2(-(b-a).normalized().y,(b-a).normalized().x)
	for i in range(4):
		for uv in [Vector2(0,0),Vector2(0,1),Vector2(1,0),Vector2(1,0),Vector2(0,1),Vector2(1,1)]:
			var t:float=(float(i)+uv.y)/4.0
			var p:Vector2=a.lerp(b,t)+n*(uv.x-0.5)*1.8
			var y:=maxf(_access_height(p,road)+0.045,lerpf(deck+0.065,_access_height(p,road)+0.05,smoothstep(0.0,1.0,t)))
			st.set_normal(Vector3.UP);st.set_color(Color("#bab7ab"));st.add_vertex(Vector3(p.x,y,p.y))

func _access_mark(st:SurfaceTool,a:Vector2,b:Vector2,road:int)->void:
	var n:=Vector2(-(b-a).normalized().y,(b-a).normalized().x)*0.055
	for q in [a-n,b-n,a+n,a+n,b-n,b+n]:
		st.set_color(Color("#c7c8be"));st.set_normal(Vector3.UP);st.add_vertex(Vector3(q.x,_access_height(q,road)+0.065,q.y))

func _rebuild_access()->void:
	planned_service_routes.clear()
	if not is_instance_valid(access_visual):return
	for child in access_visual.get_children():access_visual.remove_child(child);child.queue_free()
	var previous_slots:=parking_slots.duplicate()
	parking_slots.clear();slots_by_lot.clear();service_slots_by_lot.clear();building_access_count=0
	var parcels:Dictionary=development.completed_plots()
	for i in range(buildings.size()):
		var b:Dictionary=buildings[i]
		if b.kind not in ["house","shop","factory"] and not CIVIC_DATA.has(b.kind):continue
		var z:=b.duplicate();var size:Vector2=CIVIC_DATA.TYPES[b.kind].size if CIVIC_DATA.has(b.kind) else {"house":Vector2(17,17),"shop":Vector2(25,22),"factory":Vector2(33,30)}[b.kind]
		if CIVIC_DATA.has(b.kind):size.x=minf(size.x,22.0)
		var face:=_building_face(Vector2(b.x,b.z))
		if int(face.road)<0:continue
		z.width=size.x;z.depth=size.y;z.manual=true;z.road=face.road;z.rotation=b.get("rotation",face.rotation)
		parcels["m:%d"%i]=z
	var chunks:Dictionary={}
	for id in parcels:
		var plot:Dictionary=parcels[id]
		var road:=int(plot.road)
		if road<0 or road>=roads.size() or str(roads[road].kind).begins_with("highway"):continue
		var layout:=ACCESS.layout(plot);var center:Vector2=layout.center;var face:Vector2=layout.face
		var rface:=_building_face(center,road)
		if int(rface.road)<0 or float(rface.distance)>120:continue
		var toward:Vector2=(Vector2(rface.nearest)-center).normalized()
		var edge:Vector2=Vector2(rface.nearest)-toward*(float(rface.road_width)*0.5-0.55)
		var key:=Vector2i(floori(center.x/500),floori(center.y/500))
		if not chunks.has(key):
			var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);chunks[key]=st
		var st:SurfaceTool=chunks[key]
		var width:float=minf(float(layout.width)*0.82,22.0) if layout.parking else (2.1 if plot.kind=="res_low" else 4.0)
		var back:Vector2=layout.back
		var front:Vector2=layout.front
		var paved:=Color("#60676a") if layout.parking else Color("#b8b5a4")
		var apron_end:=front+face*minf(0.45,maxf(0.0,(edge-front).dot(face)))
		# Parking / pedestrian approach ends at the actual lot boundary. Any older
		# long setback is crossed by a narrow, terrain-following driveway only.
		_access_strip(st,back,apron_end,width,road,paved)
		_access_strip(st,apron_end,edge,minf(width,4.0),road,Color("#697072") if layout.parking else Color("#b8b5a4"))
		# Connect the building doorway to the apron with an actual smooth ramp.
		if not layout.manual:
			var deck:float=plot_decks.get(id,terrain.surface_height_at(back.x,back.y))
			_entry_ramp(st,back-face*0.35,back+face*minf(1.7,ACCESS.front_depth(plot)-0.2),road,deck)

		building_access_count+=1;slots_by_lot[str(id)]=[]
		for i in range(layout.slots.size()):
			var p:Vector2=layout.slots[i];var along:Vector2=layout.along
			var slot:=""+str(id)+"/"+str(i)
			# Parallel bays are directly connected to the paved frontage, not decorative grass.
			var legal:bool=not network.parking_frontage(road,p,false).is_empty() and not network.parking_frontage(road,p,true).is_empty()
			parking_slots[slot]={"point":p,"road":road,"lot":str(id),"temporary":i==0,"along":along,"legal":legal,"signature":road_signature}
			var previous:Dictionary=previous_slots.get(slot,{})
			if previous.get("signature",-2)==road_signature and previous.get("point",Vector2.INF)==p and previous.has("arrival_plan"):
				parking_slots[slot].arrival_plan=previous.arrival_plan;parking_slots[slot].exit_plan=previous.exit_plan
			slots_by_lot[str(id)].append(slot)
			if not layout.parking:continue
			for side in [-1.0,1.0]:
				_access_mark(st,p+face*float(side)*1.35-along*2.8,p+face*float(side)*1.35+along*2.8,road)
				_access_mark(st,p+along*float(side)*2.8-face*1.35,p+along*float(side)*2.8+face*1.35,road)
		# Independent loading bays are reserved for municipal and emergency vehicles.
		service_slots_by_lot[str(id)]=[]
		var depot:bool=CIVIC_DATA.has(plot.kind)
		var bay_count:=3 if depot else 1
		for i in range(bay_count):
			var along:Vector2=layout.along
			var shift:=(-1.0+float(i))*6.0 if depot else minf(float(layout.width)*0.4,4.5)
			var p:Vector2=edge-toward*1.8+along*shift
			var legal:bool=not network.parking_frontage(road,p,false).is_empty() and not network.parking_frontage(road,p,true).is_empty()
			if not legal:continue
			var slot:="svc:"+str(id)+"/"+str(i)
			parking_slots[slot]={"point":p,"road":road,"lot":str(id),"temporary":true,"along":along,"legal":true,"signature":road_signature}
			service_slots_by_lot[str(id)].append(slot)
			_access_strip(st,p-toward*1.45,p+toward*1.45,4.4,road,Color("#858b87"))
	for st in chunks.values():
		var node:=MeshInstance3D.new();node.mesh=st.commit()
		var mat:=StandardMaterial3D.new();mat.vertex_color_use_as_albedo=true;mat.roughness=0.98;mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		node.material_override=mat;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;access_visual.add_child(node)
	# Drop only stale reservations; normal development does not reset moving cars.
	for key in parking_owner.keys():
		if not parking_slots.has(key):parking_owner.erase(key)

func _snap_build_lot(p:Vector2,kind:String)->Vector2:
	if kind=="pump" or FACILITIES.is_shore(kind) or not BUILD_TYPES.has(kind):return p.snapped(Vector2(5,5))
	var nearest_dist:=maxf(65.0,float(BUILD_TYPES[kind].radius)+28.0)
	var best:=p.snapped(Vector2(GRID_SIZE,GRID_SIZE))
	for road in roads:
		if str(road.kind).begins_with("highway") or str(road.get("structure","surface"))!="surface":continue
		var path:=ROAD_GEOMETRY.points(road)
		var travelled:=0.0
		for i in range(path.size()-1):
			var a:=path[i];var b:=path[i+1]
			var length:=a.distance_to(b)
			if length<0.01:continue
			var q:=Geometry2D.get_closest_point_to_segment(p,a,b)
			var dist:=p.distance_to(q)
			if dist<nearest_dist:
				var direction:Vector2=(b-a).normalized()
				var normal:=Vector2(-direction.y,direction.x)
				var longitudinal:=roundf((travelled+a.distance_to(q))/10.0)*10.0-travelled
				var station:=a+direction*clampf(longitudinal,0,length)
				var side:=1.0 if (p-q).dot(normal)>=0 else -1.0
				var offset:=_building_size(kind).y*0.5+1.1
				best=station+normal*side*(float(road.width)*0.5+offset)
				nearest_dist=dist
			travelled+=length
	return best

func _building_face(p:Vector2,preferred:int=-1)->Dictionary:
	var best:=INF
	var road_id:=-1
	var nearest:=p+Vector2(0,30)
	var road_width:=0.0
	for r in range(roads.size()):
		var road:Dictionary=roads[r]
		if (preferred>=0 and r!=preferred) or str(road.kind).begins_with("highway") or str(road.get("structure","surface"))!="surface":continue
		var path:=ROAD_GEOMETRY.points(road)
		for i in range(path.size()-1):
			var q:=Geometry2D.get_closest_point_to_segment(p,path[i],path[i+1])
			var distance:=q.distance_to(p)
			if distance<best:
				nearest=q;best=distance;road_width=road.width;road_id=r
	var direction:Vector2=(nearest-p).normalized()
	if direction.length_squared()<0.01:direction=Vector2(0,1)
	return {"rotation":atan2(direction.x,direction.y),"nearest":nearest,"distance":best,"road_width":road_width,"road":road_id}

func _ground_footing(p:Vector2,angle:float,size:Vector2,color:Color)->float:
	# Sample the real rendered ground along the entire footprint. A continuous skirt
	# extends below it, while the top is level and supports the structure.
	var outline:Array[Vector2]=[]
	var local_corners:=[Vector2(-size.x/2,-size.y/2),Vector2(size.x/2,-size.y/2),Vector2(size.x/2,size.y/2),Vector2(-size.x/2,size.y/2)]
	var high:float=terrain.surface_height_at(p.x,p.y)
	for i in range(4):
		for j in range(5):
			var local:Vector2=local_corners[i].lerp(local_corners[(i+1)%4],float(j)/5)
			var q:=p+local.rotated(-angle)
			outline.append(q);high=maxf(high,terrain.surface_height_at(q.x,q.y))
	for i in range(1,5):
		for j in range(1,5):
			var q:=p+Vector2((float(i)/5.0-0.5)*size.x,(float(j)/5.0-0.5)*size.y).rotated(-angle)
			high=maxf(high,terrain.surface_height_at(q.x,q.y))
	var deck:=high+0.055
	# Thin, conforming edge shade improves contact without dynamic shadow maps.
	var shadow_v:=PackedVector3Array();var shadow_idx:=PackedInt32Array()
	for i in range(outline.size()):
		var a:=outline[i];var b:=outline[(i+1)%outline.size()]
		var outer_a:=p+(a-p)*1.07;var outer_b:=p+(b-p)*1.07
		var k:=shadow_v.size()
		for q in [a,b,outer_a,outer_b]:
			shadow_v.append(Vector3(q.x,terrain.surface_height_at(q.x,q.y)+0.06,q.y))
		shadow_idx.append_array(PackedInt32Array([k,k+1,k+2,k+2,k+1,k+3]))
	_mesh_surface(visual,shadow_v,shadow_idx,Color("#526548"),false)
	var v:=PackedVector3Array([Vector3(p.x,deck,p.y)])
	var idx:=PackedInt32Array()
	for q in outline:v.append(Vector3(q.x,deck,q.y))
	for i in range(outline.size()):idx.append_array(PackedInt32Array([0,i+1,(i+1)%outline.size()+1]))
	_mesh_surface(visual,v,idx,color,false)
	var skirt_v:=PackedVector3Array();var skirt_idx:=PackedInt32Array()
	for i in range(outline.size()):
		var a:=outline[i];var b:=outline[(i+1)%outline.size()]
		var k:=skirt_v.size()
		skirt_v.append_array(PackedVector3Array([Vector3(a.x,deck,a.y),Vector3(a.x,terrain.surface_height_at(a.x,a.y)-0.28,a.y),Vector3(b.x,deck,b.y),Vector3(b.x,terrain.surface_height_at(b.x,b.y)-0.28,b.y)]))
		skirt_idx.append_array(PackedInt32Array([k,k+1,k+2,k+2,k+1,k+3]))
	_mesh_surface(visual,skirt_v,skirt_idx,color.darkened(0.27),false)
	return deck

func _building_draw(d:Dictionary,index:int)->void:
	var p:=_point(d);var kind:String=d.kind
	var face:=_building_face(p)
	var angle:float=d.get("rotation",face.rotation)
	if CIVIC_DATA.has(kind):
		_draw_civic(d,index,p,angle,face)
		return
	if FACILITIES.has(kind):
		_draw_facility(d,index,p,angle,face)
		return
	var size:Vector2={"house":Vector2(17,17),"shop":Vector2(25,22),"factory":Vector2(33,30),"pump":Vector2(22,22),"sewage":Vector2(29,29),"power":Vector2(30,29)}.get(kind,Vector2(20,20))
	var forward:=Vector2(sin(angle),cos(angle))
	var actual:Vector2={"house":Vector2(14.0,12.0),"shop":Vector2(23.0,19.0),"factory":Vector2(30.0,26.0)}.get(kind,size)
	p+=forward*minf(1.5,maxf(0.0,(size.y-actual.y)*0.5-0.7))
	var deck:=_ground_footing(p,angle,actual,Color("#92968a"))
	var site:=Node3D.new();visual.add_child(site)
	manual_decks[index]=deck
	site.position=Vector3(p.x,deck,p.y);site.rotation.y=angle
	match kind:
		"house":
			_box(site,Vector3(0,0.25,0),Vector3(13.8,0.5,10.8),Color("#b8ada0"))
			_box(site,Vector3(0,4.20,0),Vector3(13,8,10),Color("#e1d3b9"))
			for side in [-1.0,1.0]:
				var roof:=_box(site,Vector3(side*3.2,8.9,0),Vector3(8.1,0.65,11.5),Color("#885b48"))
				roof.rotation.z=-side*0.33
				for z in [-2.7,2.7]:
					_manual_window(index,_box(site,Vector3(side*6.52,4.8,z),Vector3(0.12,2.0,1.75),Color("#466875")))
			for x in [-4.0,4.0]:
				_manual_window(index,_box(site,Vector3(x,4.0,5.04),Vector3(2.3,2.1,0.12),Color("#4b6c79")))
				_box(site,Vector3(x,3.0,5.14),Vector3(2.6,0.19,0.33),Color("#d0c9ae"))
			_box(site,Vector3(0,1.8,5.08),Vector3(2.0,3.2,0.2),Color("#625344"))
			_box(site,Vector3(0,0.09,6.45),Vector3(2.7,0.20,3.3),Color("#c7bba3"))
			_box(site,Vector3(3.2,9.5,-2.3),Vector3(1.2,2.3,1.2),Color("#8c6653"))
		"shop":
			_box(site,Vector3(0,5.6,0),Vector3(22,11,18),Color("#c3c9c2"))
			_box(site,Vector3(0,11.2,0),Vector3(23,0.7,19),Color("#686e70"))
			_box(site,Vector3(0,8.4,9.3),Vector3(22.4,0.8,0.75),Color("#45717a"))
			for x in [-7.0,0.0,7.0]:
				_box(site,Vector3(x,4.1,9.04),Vector3(5.5,5.9,0.13),Color("#38616e"))
				_box(site,Vector3(x,7.4,9.16),Vector3(5.7,0.25,0.3),Color("#d9e1db"))
			_box(site,Vector3(0,2.0,9.15),Vector3(2.5,3.9,0.13),Color("#263e48"))
			for side in [-1.0,1.0]:
				_box(site,Vector3(side*11.04,5.5,0),Vector3(0.1,2.4,12),Color("#637f86"))
		"factory":
			_box(site,Vector3(0,6.2,0),Vector3(28,12,24),Color("#b4a38a"))
			_box(site,Vector3(0,12.6,0),Vector3(30,1,26),Color("#667981"))
			_box(site,Vector3(11,12,-8),Vector3(3.2,24,3.2),Color("#aa735b"))
			_box(site,Vector3(11,23.9,-8),Vector3(4.0,0.8,4.0),Color("#82685a"))
			for x in [-8.0,0.0,8.0]:
				_box(site,Vector3(x,7.0,12.04),Vector3(4.5,2.5,0.15),Color("#526b73"))
			_box(site,Vector3(0,2.9,12.08),Vector3(7.5,5.8,0.17),Color("#727876"))
			for z in [-7.0,0.0,7.0]:
				_box(site,Vector3(-14.05,7.4,z),Vector3(0.14,3.0,4.0),Color("#5f7880"))
		"pump":
			_box(site,Vector3(0,5.1,0),Vector3(17,10,15),Color("#b6d1d0"))
			_box(site,Vector3(0,10.6,0),Vector3(18,1,16),Color("#497d88"))
			_box(site,Vector3(0,2.6,7.55),Vector3(3.2,5.0,0.15),Color("#55777b"))
			var shore:=Vector2(terrain.river_x(p.y)+signf(p.x-terrain.river_x(p.y))*terrain.river_width(p.y)*0.82,p.y)
			_ribbon(visual,p,shore,3.5,Color("#4c969e"),0,1.5,false,true)
		"sewage":
			_box(site,Vector3(0,3.0,-6),Vector3(19,6,9),Color("#a2bab5"))
			for side in [-1.0,1.0]:
				var tank:=CylinderMesh.new();tank.top_radius=5.0;tank.bottom_radius=5.0;tank.height=3.5
				var n:=MeshInstance3D.new();n.mesh=tank;n.position=Vector3(side*6,1.75,5);n.material_override=_mat(Color("#76929c"));site.add_child(n)
		"power":
			_box(site,Vector3(0,5,0),Vector3(23,10,18),Color("#b5b2a8"))
			_box(site,Vector3(0,10.4,0),Vector3(24,0.8,19),Color("#6f8184"))
			for side in [-1.0,1.0]:
				_box(site,Vector3(side*8,12,-4),Vector3(2.5,24,2.5),Color("#8b6e61"))
			_box(site,Vector3(0,2,9.05),Vector3(5,4,0.2),Color("#51636b"))
	if kind not in ["pump","house","shop","factory"] and float(face.distance)<120.0:
		var facing:=Vector2(sin(angle),cos(angle))
		var front:=p+facing*size.y*0.5
		var roadside:Vector2=Vector2(face.nearest)-facing*(float(face.road_width)*0.5+0.4)
		if front.distance_to(roadside)>1.0 and (roadside-front).dot(facing)>0:
			_path_band(visual,ROAD_GEOMETRY.densify([front,roadside]),2.8 if kind=="house" else 5.0,Color("#a5a8a0"),0,-0.13,false)
		var marker_color:=Color("#47b98b") if supplied[index] else Color("#e6b15a")
		_box(info_visual,Vector3(p.x,deck+(18 if kind!="factory" else 28),p.y),Vector3(4,3,4),marker_color)

func _draw_civic(d:Dictionary,index:int,p:Vector2,angle:float,_face:Dictionary)->void:
	var size:Vector2=CIVIC_DATA.TYPES[d.kind].size
	var deck:=_ground_footing(p,angle,size,Color("#a4aa96"))
	var site:=Node3D.new();site.name="Civic_"+str(index)+"_"+str(d.kind);visual.add_child(site)
	manual_decks[index]=deck
	site.position=Vector3(p.x,deck,p.y);site.rotation.y=angle
	var model:=CIVIC_MODELS.instance_for(d.kind)
	if model!=null:
		site.add_child(model);_register_service_lights(site,model,index,size)
	# The shared frontage system draws the driveway and real parking bays.

func _draw_facility(d:Dictionary,index:int,p:Vector2,angle:float,face:Dictionary)->void:
	var kind:String=d.kind
	var size:=FACILITIES.size_for(kind)
	var deck:=_ground_footing(p,angle,size,Color("#a8ada6"))
	var site:=Node3D.new();site.name="Facility_"+str(index)+"_"+kind;visual.add_child(site)
	manual_decks[index]=deck
	site.position=Vector3(p.x,deck,p.y);site.rotation.y=angle
	var model:=FACILITIES.instance_for(kind)
	if model==null:return
	site.add_child(model)
	_register_service_lights(site,model,index,size)
	if kind=="wind":
		var rotor:=model.find_child("Rotor",true,false) as Node3D
		if rotor!=null:wind_rotors.append({"node":rotor,"index":index,"rest":rotor.basis,"angle":0.0})
	if kind=="outfall":outfall_sites[index]=site
	if kind=="pump":
		# Saved pumps are set back from the river: retain their original water inlet pipe.
		var shore:=Vector2(terrain.river_x(p.y)+signf(p.x-terrain.river_x(p.y))*terrain.river_width(p.y)*0.82,p.y)
		_ribbon(visual,p,shore,2.1,Color("#536f80"),0,0.4,false,true)
	if float(face.distance)<120.0:
		var toward:Vector2=(Vector2(face.nearest)-p).normalized()
		var front:=p+toward*size.y*0.5
		var roadside:Vector2=Vector2(face.nearest)-toward*(float(face.road_width)*0.5+0.4)
		if front.distance_to(roadside)>1.0 and (roadside-front).dot(toward)>0:
			_path_band(visual,ROAD_GEOMETRY.densify([front,roadside]),4.2,Color("#9c9f97"),0,-0.13,false)
	var marker_node:=_box(info_visual,Vector3(p.x,deck+(80 if kind=="wind" else 18),p.y),Vector3(3,2.5,3),Color("#53bd87") if utilities.facility_state.get(index,{}).get("active",false) else Color("#e1b15e"))
	facility_markers[index]=marker_node

func _manual_window(index:int,node:MeshInstance3D)->void:
	if not manual_windows.has(index):manual_windows[index]=[]
	manual_windows[index].append(node);node.material_override=manual_window_dark

func _register_service_lights(site:Node3D,model:Node3D,index:int,size:Vector2)->void:
	var items:Array=[]
	for n in model.find_children("*","MeshInstance3D",true,false):
		var mesh:MeshInstance3D=n
		if mesh.mesh==null:continue
		if mesh.material_override is StandardMaterial3D:
			var mat:StandardMaterial3D=mesh.material_override
			if mat.albedo_color.is_equal_approx(Color("#416b7c")):items.append({"node":mesh,"surface":-1,"dark":mat})
		else:
			for j in range(mesh.mesh.get_surface_count()):
				var mat=mesh.mesh.surface_get_material(j)
				if mat is StandardMaterial3D and ("glass" in mat.resource_name.to_lower() or "window" in mat.resource_name.to_lower()):
					items.append({"node":mesh,"surface":j,"dark":mat})
	# Entrance/yard lights for every service, even buildings without glazed facades.
	for x in [-0.38,0.38]:
		var at:=Vector3(size.x*x,0,size.y*0.40)
		_box(site,at+Vector3(0,2.4,0),Vector3(0.13,4.8,0.13),Color("#73818a"))
		var lamp:=_box(site,at+Vector3(0,4.8,0),Vector3(0.65,0.22,0.50),Color("#aeb9b8"))
		items.append({"node":lamp,"surface":-1,"dark":lamp.material_override})
	civic_windows[index]=items

func update_night_lighting(night:float,refresh_state:bool=true)->void:
	night_amount=clampf(night,0,1)
	zone_models.update_windows(demography,night_amount,utilities,refresh_state)
	manual_window_glow.emission_energy_multiplier=night_amount*0.9
	manual_window_glow.albedo_color=Color("#4b6c79").lerp(Color("#ffce82"),night_amount)
	if is_instance_valid(city_lights):city_lights.update(self,night_amount,refresh_state)
	if not refresh_state:return
	manual_lit_windows=0
	for index in manual_windows:
		var id:="m:%d"%index
		var home:Dictionary=demography.homes.get(id,{})
		var residents:int=int(demography.resident_count.get(id,0))
		var fraction:=clampf(float(residents)/maxi(1,int(home.get("capacity",1)))*0.65,0.0,0.65)
		var on:bool=residents>0 and not home.is_empty() and bool(home.service[2])
		for i in range(manual_windows[index].size()):
			var window:MeshInstance3D=manual_windows[index][i]
			var lit:=on and i<ceili(fraction*manual_windows[index].size())
			window.material_override=manual_window_glow if lit else manual_window_dark
			if lit:manual_lit_windows+=1
	civic_lit_windows=0
	for index in civic_windows:
		var powered:bool=index<supplied.size() and bool(supplied[index])
		var service:Array=utilities.manual_service[index] if index<utilities.manual_service.size() else []
		if service.size()>2:powered=bool(service[2])
		for item in civic_windows[index]:
			var node:MeshInstance3D=item.node
			if not is_instance_valid(node):continue
			var mat:Material=manual_window_glow if powered else item.dark
			if int(item.surface)<0:node.material_override=mat
			else:node.set_surface_override_material(int(item.surface),mat)
			if powered:civic_lit_windows+=1

func _effluent_mesh(rows:Array,material:ShaderMaterial)->void:
	# One continuous, UV-mapped surface. The shader supplies smooth alpha & moving foam.
	var verts:=PackedVector3Array();var uv:=PackedVector2Array();var ns:=PackedVector3Array();var indices:=PackedInt32Array()
	for i in range(rows.size()):
		var row:Dictionary=rows[i]
		for j in range(5):
			var u:=float(j)/4.0;var p:Vector3=row.center+row.right*(u-0.5)*float(row.width)
			verts.append(p);uv.append(Vector2(u,float(i)/maxi(1,rows.size()-1)));ns.append(Vector3.UP)
		if i>0:
			for j in range(4):
				var k:=(i-1)*5+j
				indices.append_array(PackedInt32Array([k,k+5,k+1,k+1,k+5,k+6]))
	if indices.is_empty():return
	var arr:=[];arr.resize(Mesh.ARRAY_MAX);arr[Mesh.ARRAY_VERTEX]=verts;arr[Mesh.ARRAY_TEX_UV]=uv;arr[Mesh.ARRAY_NORMAL]=ns;arr[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	var node:=MeshInstance3D.new();node.mesh=mesh;node.material_override=material;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pollution_visual.add_child(node)

func _flow_mat(strength:float,chute:bool)->ShaderMaterial:
	var material:=ShaderMaterial.new();material.shader=EFFLUENT
	material.set_shader_parameter("flow_strength",strength);material.set_shader_parameter("chute",chute);material.set_shader_parameter("flow_time",effluent_time)
	effluent_materials.append(material);return material

func _draw_pollution()->void:
	for n in pollution_visual.get_children():pollution_visual.remove_child(n);n.queue_free()
	effluent_materials.clear()
	# In the river, smooth transparent turbulence follows downstream, never opaque ribbons.
	for source in utilities.pollution_sites:
		var index:=int(source.get("index",-1));var amount:=float(source.amount)
		if amount<=0 or not outfall_sites.has(index):continue
		var site:Node3D=outfall_sites[index]
		var strength:=clampf(amount/180.0,0.12,1.0)
		var stream_mat:=_flow_mat(strength,true)
		for x in [-6.3,0.0,6.3]:
			var rows:Array=[]
			for i in range(17):
				var t:=float(i)/16.0;var z:=lerpf(5.65,16.0,t)
				var local:=Vector3(x,-0.30,z)
				var center:=site.position+site.basis*local
				var level:float=terrain.WATER_LEVEL+0.075
				# Follow the channel floor, then descend into the river at its lip.
				center.y=lerpf(maxf(site.position.y-0.30,level),level,smoothstep(0.55,1.0,t))
				rows.append({"center":center,"right":site.basis.x.normalized(),"width":lerpf(1.6,3.8,strength)*(1.0+0.13*t)})
			_effluent_mesh(rows,stream_mat)
		var origin:=site.position+site.basis*Vector3(0,0,15.0)
		var z0:=origin.z;var side:=1.0 if origin.x>terrain.river_x(z0) else -1.0
		var length:=minf(310.0,65.0+amount*2.2)
		var start_factor:=clampf(absf(origin.x-terrain.river_x(z0))/terrain.river_width(z0),0.20,0.95)
		var plume:Array=[]
		for i in range(33):
			var t:=float(i)/32.0;var z:=minf(2995.0,z0+t*length)
			var rw:float=terrain.river_width(z)
			var width:=lerpf(17.0,28.0+strength*31.0,smoothstep(0.0,0.65,t))*(1.0-0.55*smoothstep(0.67,1.0,t))*(1.0+0.10*sin(t*22.0))
			var factor:=lerpf(start_factor,0.40,smoothstep(0.0,1.0,t))+0.025*sin(t*16.0)*sin(t*PI)
			var offset:=minf(rw-width*0.5-1.4,rw*factor)
			plume.append({"center":Vector3(terrain.river_x(z)+side*maxf(0.0,offset),terrain.WATER_LEVEL+0.055,z),"right":Vector3.RIGHT,"width":width})
		_effluent_mesh(plume,_flow_mat(strength,false))

func _refresh_utility_overlays()->void:
	for n in pipe_visual.get_children():pipe_visual.remove_child(n);n.queue_free()
	for i in range(roads.size()):_draw_utility_road(i)
	for j in range(pipes.size()):
		var d:Dictionary=pipes[j]
		_ribbon(pipe_visual,_vec(d.a),_vec(d.b),4.2,Color("#4adac9") if powered_pipes[j] else Color("#8daab3"),0,1.9,false,true)
	for i in facility_markers:
		var m:MeshInstance3D=facility_markers[i]
		if is_instance_valid(m):m.material_override=_mat(Color("#53bd87") if utilities.facility_state.get(i,{}).get("active",false) else Color("#e1b15e"))
	_draw_pollution()
	update_night_lighting(night_amount)

func _rebuild()->void:
	var roads_changed:bool=road_signature!=hash(roads)
	var parents:Array=[visual,pipe_visual,info_visual,pollution_visual,tunnel_overlay]
	var preserve:Array=[]
	if roads_changed:
		stop_vehicle_follow()
		if road_signature!=-1:
			for car in cars:
				if not car.local:
					var pos:Vector3=car.body.position;var dir:=_direction(int(car.edge))
					preserve.append({"point":Vector2(pos.x,pos.z),"dir":dir,"color":car.color,"lane":car.lane,"velocity":car.velocity})
		civic.reset_fleet();society.reset_fleet()
		parents.append(traffic_visual);cars.clear();junction_owner.clear();people.agents.clear();local_traffic_size=0
		parking_owner.clear();parked_registry.clear();resident_cars_seeded=false;traffic_spawn_clock=2.5;traffic_accumulator=0.0
		demography.blocked_access.clear()
		for trip in demography.pending:
			if float(trip.progress)<1.0:trip.dispatched=false;trip.progress=0.0;trip.wait=0.0
	road_signature=hash(roads)
	for parent in parents:
		for node in parent.get_children():
			parent.remove_child(node);node.queue_free()
	if roads_changed:
		_find_junctions()
		network.rebuild(roads,junctions)
		urban.rebuild_lines(self)
	commute_rebuild=true
	development.reconcile(zones,roads,migrating_zones);migrating_zones=false;queued_signature=-1
	_calculate_water()
	signal_heads.clear();wind_rotors.clear();facility_markers.clear();outfall_sites.clear();manual_windows.clear();civic_windows.clear()
	for road in roads:_road_draw(road)
	for toll in tolls:_draw_toll(visual,toll)
	tunnel_overlay.visible=is_road_tool() and road_structure=="tunnel"
	city_lights.rebuild(self)
	for j in junctions:
		_junction_patch(j)
	for node_id in network.signals:_draw_intersection(node_id)
	for i in range(roads.size()):_draw_utility_road(i)
	for wire in power_lines:_draw_power_line(wire)
	for j in range(pipes.size()):
		var d:Dictionary=pipes[j]
		_ribbon(pipe_visual,_vec(d.a),_vec(d.b),4.2,Color("#4adac9") if powered_pipes[j] else Color("#8daab3"),0,1.9,false,true)
	manual_decks.clear()
	for j in range(buildings.size()):_building_draw(buildings[j],j)
	_draw_pollution()
	pipe_visual.visible=show_water;info_visual.visible=show_water
	_redraw_development()
	var all_buildings:=buildings.duplicate()
	for z in zones.values():all_buildings.append({"x":z.x,"z":z.z,"radius":float(z.size)*0.5})
	terrain.clear_construction(roads,all_buildings)
	if roads_changed:_spawn_traffic(preserve)
	_update_committed_grid()
	changed.emit()

func place_power_line(a:Vector2,b:Vector2)->bool:
	var length:=a.distance_to(b)
	if not _inside(a) or not _inside(b) or not _land(a) or not _land(b) or length<12.0 or length>1800.0:
		_set_status("电网端点须在陆地，距离 12—1800 米");return false
	if power_lines.size()>=160:_set_status("电网已达上限");return false
	for line in power_lines:
		if (_vec(line.a).distance_to(a)<3 and _vec(line.b).distance_to(b)<3) or (_vec(line.a).distance_to(b)<3 and _vec(line.b).distance_to(a)<3):
			_set_status("已有电网");return false
	var cost:=ceili(length*7.0)
	if funds<cost:_set_status("资金不足");return false
	power_lines.append({"a":_ary(a),"b":_ary(b),"length":length,"cost":cost})
	funds-=cost;history.append("power_line");_rebuild()
	_set_status("已建设电网 %.0f 米 · 购电 %d · 售电 %d"%[length,utilities.import_power,utilities.export_power]);return true

func _draw_power_line(wire:Dictionary)->void:
	var a:=_vec(wire.a);var b:=_vec(wire.b);var dir:=(b-a).normalized();var n:=Vector2(-dir.y,dir.x)
	var steps:=maxi(1,ceili(a.distance_to(b)/100.0));var prev:Array=[]
	for i in range(steps+1):
		var p:=a.lerp(b,float(i)/steps);var y:float=terrain.surface_height_at(p.x,p.y)
		var site:=Node3D.new();visual.add_child(site);site.position=Vector3(p.x,y,p.y);site.rotation.y=atan2(dir.x,dir.y)
		_box(site,Vector3(0,8.0,0),Vector3(0.53,16.0,0.53),Color("#737f82"))
		_box(site,Vector3(0,15.0,0),Vector3(8.5,0.45,0.45),Color("#818d90"))
		var current:Array=[]
		for side in [-1.0,0.0,1.0]:
			var q:=p+n*float(side)*3.7
			var pos:=Vector3(q.x,y+15.4,q.y);current.append(pos)
			_box(site,Vector3(side*3.7,15.3,0),Vector3(0.28,0.55,0.28),Color("#e1e4d9"))
		if not prev.is_empty():
			for k in range(3):
				var from:Vector3=prev[k];var to:Vector3=current[k];var mid:Vector3=(from+to)*0.5-Vector3.UP*2.5
				_power_wire_segment(from,mid);_power_wire_segment(mid,to)
		prev=current

func _power_wire_segment(a:Vector3,b:Vector3)->void:
	var n:=_box(visual,(a+b)*0.5,Vector3(0.13,0.13,a.distance_to(b)),Color("#49545b"))
	n.look_at(b,Vector3.UP)
