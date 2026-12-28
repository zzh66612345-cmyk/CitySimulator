extends SceneTree
func _initialize()->void:call_deferred("_verify")
# JSON parses numbers as floats, while the restored fiscal counters are typed ints.
func _same_fiscal(a:Dictionary,b:Dictionary)->bool:
	for k in ["last_slot","ledger_day","unpaid"]:
		if int(a.get(k,-1))!=int(b.get(k,-1)):return false
	for bucket in ["rates","last","today","yesterday"]:
		var x:Dictionary=a.get(bucket,{});var y:Dictionary=b.get(bucket,{})
		if bucket=="rates" and not y.has("office"):
			if int(x.get("office",-1))!=int(y.get("ind",10)):return false
			if x.size()!=y.size()+1:return false
		elif x.size()!=y.size():return false
		for k in y:
			if not x.has(k) or absf(float(x[k])-float(y[k]))>0.00001:return false
	return true
func _verify()->void:
	var args:=OS.get_cmdline_user_args()
	var previous:=int(args[2]) if args.size()>2 else 23
	var manifest=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var target:=int(manifest.version_code)
	var legacy:=root.get_node_or_null("UpdateManager")
	var manager=legacy
	if manager==null:push_error("Missing UpdateManager");quit(1);return
	manager.boot()
	await process_frame
	await process_frame
	for i in range(4):await process_frame
	if previous>=24 and legacy.get_node_or_null("ExtendedUpdateManager")!=null:manager=legacy.get_node("ExtendedUpdateManager")
	if manager.current_code()!=previous:
		push_error("Expected prior installed version");quit(2);return
	current_scene.load_game()
	var old_city=current_scene.construction
	if old_city.demography.total<=0 or old_city.buildings.size()!=7:
		push_error("Missing populated old test city");quit(5);return
	if not current_scene.save_game():
		push_error("Cannot persist old city");quit(5);return
	var old_save=JSON.parse_string(FileAccess.get_file_as_string("user://city-save.json"))
	var expected_people:int=old_city.demography.total
	if not old_save is Dictionary or not old_save.get("construction",{}).has("development"):
		push_error("Missing old saved parcels");quit(5);return
	if args.size()<2 or not manager.test_local_pack(args[0],args[1]):
		push_error("Upgrade activation failed");quit(3);return
	await process_frame
	await process_frame
	for i in range(4):await process_frame
	if manager.current_code()!=target or current_scene==null or not current_scene.get_script().resource_path.begins_with("res://updates/v%d/"%target):
		push_error("New scene did not activate");quit(4);return
	current_scene.load_game()
	var new_city=current_scene.construction
	if new_city.roads!=old_save.construction.roads or new_city.zones!=old_save.construction.zones or new_city.buildings!=old_save.construction.buildings or new_city.funds!=int(old_save.construction.funds):
		push_error("Old road layout, zoning, facility or cash changed");quit(6);return
	var plots:Dictionary=old_save.construction.development.plots
	if new_city.development.plots.size()!=plots.size() or new_city.committed_grid.visible:
		push_error("Old parcels were lost");quit(7);return
	for id in plots:
		if not new_city.development.plots.has(id) or absf(float(new_city.development.plots[id].progress)-float(plots[id].progress))>0.00001:
			push_error("Construction progress changed on upgrade");quit(8);return
	if new_city.demography.total!=expected_people or new_city.network.gateways.size()!=2:
		push_error("Old residents or gateways lost");quit(9);return
	if not _same_fiscal(new_city.economy.snapshot(),old_save.construction.economy) or new_city.time_speed!=int(old_save.construction.time_speed):
		push_error("Old fiscal state or time speed changed: %s vs %s"%[new_city.economy.snapshot(),old_save.construction.economy]);quit(11);return
	for car in new_city.cars:
		if not car.local and not str(new_city.roads[new_city.network.edges[car.edge].road].kind).begins_with("highway"):
			push_error("Background traffic entered urban roads");quit(10);return
	print("CITY_CHAIN_TEST_OK")
	quit()
