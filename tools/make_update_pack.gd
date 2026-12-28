extends SceneTree
## Build a self-contained gameplay PCK, including the extended updater.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()<3:
		push_error("Usage: --script tools/make_update_pack.gd -- CODE VERSION OUTPUT_DIRECTORY")
		quit(1)
		return
	var code := int(args[0])
	var version := args[1]
	var out := ProjectSettings.globalize_path(args[2])
	if not out.is_absolute_path():
		out=ProjectSettings.globalize_path("res://"+out)
	DirAccess.make_dir_recursive_absolute(out)
	var stage := out.path_join("stage")
	DirAccess.make_dir_recursive_absolute(stage)
	var ignore := FileAccess.open(stage.path_join(".gdignore"),FileAccess.WRITE)
	if ignore:
		ignore.close()
	var prefix := "res://updates/v%d/"%code
	var pack_name := "city-update-v%d.pck"%code
	var pack_path := out.path_join(pack_name)
	var pack := PCKPacker.new()
	if pack.pck_start(pack_path)!=OK:
		quit(2)
		return
	var files := ["update_manager.gd","main.gd","terrain.gd","camera.gd","city.gd","water.gdshader","facade.gdshader","city_surface.gdshader","trees.gd","construction.gd","road_geometry.gd","planning_grid.gdshader","lot_grid.gdshader","road_lots.gd","toolbar_icons.gd","city_network.gd","utility_network.gd","zone_models.gd","development.gd","demography.gd","people_view.gd","city_sky.gdshader","facility_models.gd","economy.gd","city_lights.gd","night_lights.gdshader","effluent.gdshader","tool_previews.gd","street_pool.gdshader","vehicle_models.gd","lot_access.gd","civic_catalog.gd","civic_models.gd","civic_services.gd","society.gd","utility_alerts.gd","urban_systems.gd","urban_view.gd"]
	for name in files:
		var content := FileAccess.get_file_as_string("res://scripts/"+name)
		if content.is_empty():
			push_error("Missing source: "+name)
			quit(3)
			return
		content=content.replace("res://scripts/",prefix+"scripts/")
		content=content.replace("res://assets/ui-font.otf",prefix+"ui-font.res")
		if name=="facility_models.gd":
			content=content.replace("res://assets/utilities/",prefix+"assets/utilities/").replace(".glb",".scn")
		if name=="main.gd":
			var regex:=RegEx.new()
			regex.compile('const VERSION := "[^"]+"')
			content=regex.sub(content,'const VERSION := "'+version+'"')
		var path := stage.path_join(name)
		var f := FileAccess.open(path,FileAccess.WRITE)
		f.store_string(content)
		f.close()
		if pack.add_file(prefix+"scripts/"+name,path)!=OK:
			quit(4)
			return
	var scene_content := FileAccess.get_file_as_string("res://main.tscn").replace("res://scripts/",prefix+"scripts/")
	var scene_path := stage.path_join("main.tscn")
	var f := FileAccess.open(scene_path,FileAccess.WRITE)
	f.store_string(scene_content)
	f.close()
	if pack.add_file(prefix+"main.tscn",scene_path)!=OK:
		quit(4)
		return
	var font := load("res://assets/ui-font.otf")
	var font_path := stage.path_join("ui-font.res")
	if ResourceSaver.save(font,font_path,ResourceSaver.FLAG_COMPRESS)!=OK:
		quit(5)
		return
	if pack.add_file(prefix+"ui-font.res",font_path)!=OK:
		quit(6)
		return
	for asset in ["wind_turbine","diesel_power","river_intake_pump","water_pump_house","sewage_outfall","wastewater_recycling"]:
		var model:=load("res://assets/utilities/"+asset+".glb") as PackedScene
		var model_path:=stage.path_join(asset+".scn")
		if model==null or ResourceSaver.save(model,model_path,ResourceSaver.FLAG_COMPRESS|ResourceSaver.FLAG_BUNDLE_RESOURCES)!=OK:
			push_error("Cannot package facility "+asset);quit(7);return
		if pack.add_file(prefix+"assets/utilities/"+asset+".scn",model_path)!=OK:
			quit(7);return
	# Test-only physical payload proves compatibility above the historical ceiling.
	if "--test-large" in args:
		var padding_path:=stage.path_join("large-test.bin")
		var padding:=FileAccess.open(padding_path,FileAccess.WRITE)
		var chunk:=PackedByteArray()
		chunk.resize(1024*1024)
		for i in range(70):padding.store_buffer(chunk)
		padding.close()
		if pack.add_file(prefix+"large-test.bin",padding_path)!=OK:
			quit(8);return
	if pack.flush()!=OK:
		quit(6)
		return
	var pf := FileAccess.open(pack_path,FileAccess.READ)
	var size := pf.get_length()
	pf.close()
	var manifest := {"schema":1,"min_base_code":2,"version_code":code,"version":version,"pack_name":pack_name,"entry":prefix+"main.tscn","bytes":size,"sha256":FileAccess.get_sha256(pack_path)}
	var meta := FileAccess.open(out.path_join("city-update-v%d.json"%code),FileAccess.WRITE)
	meta.store_string(JSON.stringify(manifest,"\t"))
	meta.close()
	print("CITY_PACK_OK ",pack_path," ",size)
	quit()
