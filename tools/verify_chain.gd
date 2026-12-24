extends SceneTree
func _initialize()->void:call_deferred("_verify")
func _verify()->void:
	var manager:=root.get_node_or_null("UpdateManager")
	if manager==null:push_error("Missing UpdateManager");quit(1);return
	manager.boot()
	await process_frame
	await process_frame
	if manager.current_code()!=7:
		push_error("Expected installed V0.6");quit(2);return
	current_scene.load_game()
	current_scene._select_category("building")
	var old_city=current_scene.construction
	old_city.set_zone_mode("fill")
	for cell in old_city.zone_cells:
		if int(cell.road)==0 and int(cell.row)==0:
			old_city.zone_pointer_down(cell.center);old_city.zone_pointer_up(cell.center);break
	old_city.advance_development(0.55);old_city.advance_development(8.0)
	if not current_scene.save_game():
		push_error("Cannot persist V0.6 city");quit(5);return
	var old_save=JSON.parse_string(FileAccess.get_file_as_string("user://city-save.json"))
	if not old_save is Dictionary or old_save.get("construction",{}).get("development",{}).get("plots",{}).size()<2:
		push_error("Missing V0.6 populated parcels");quit(5);return
	var args:=OS.get_cmdline_user_args()
	if args.size()<2 or not manager.test_local_pack(args[0],args[1]):
		push_error("Upgrade activation failed");quit(3);return
	await process_frame
	await process_frame
	if manager.current_code()!=8 or current_scene==null or not current_scene.get_script().resource_path.begins_with("res://updates/v8/"):
		push_error("V0.7 scene did not activate");quit(4);return
	current_scene.load_game()
	var new_city=current_scene.construction
	if new_city.roads!=old_save.construction.roads or new_city.zones!=old_save.construction.zones or new_city.funds!=int(old_save.construction.funds):
		push_error("Old road layout or zoning changed");quit(6);return
	var plots:Dictionary=old_save.construction.development.plots
	if new_city.development.plots.size()!=plots.size() or new_city.committed_grid.visible:
		push_error("Old parcels were lost");quit(7);return
	for id in plots:
		if not new_city.development.plots.has(id) or absf(float(new_city.development.plots[id].progress)-float(plots[id].progress))>0.00001:
			push_error("Construction progress changed on upgrade");quit(8);return
	if new_city.demography.total!=0 or new_city.network.gateways.size()!=0:
		push_error("Old city should not receive an artificial highway or invented residents");quit(9);return
	print("CITY_CHAIN_TEST_OK")
	quit()
