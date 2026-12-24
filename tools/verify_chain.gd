extends SceneTree
## Upgrade V0.5 save with actual painted zones into V0.6 multi-cell completed lots.
func _initialize()->void:
	call_deferred("_verify")

func _verify()->void:
	var manager:=root.get_node_or_null("UpdateManager")
	if manager==null:push_error("Missing UpdateManager");quit(1);return
	manager.boot()
	await process_frame
	await process_frame
	if manager.current_code()!=6:
		push_error("Expected installed V0.5");quit(2);return
	current_scene.load_game()
	current_scene._select_category("building")
	var old_city=current_scene.construction
	old_city.set_zone_mode("fill")
	for cell in old_city.zone_cells:
		if int(cell.road)==0 and int(cell.row)==0:
			old_city.zone_pointer_down(cell.center);old_city.zone_pointer_up(cell.center);break
	if not current_scene.save_game():
		push_error("Cannot persist old zoning");quit(5);return
	var old_save=JSON.parse_string(FileAccess.get_file_as_string("user://city-save.json"))
	if not old_save is Dictionary or old_save.get("construction",{}).get("zones",{}).size()<4:
		push_error("Missing V0.5 zoned save");quit(5);return
	var arguments:=OS.get_cmdline_user_args()
	if arguments.size()<2 or not manager.test_local_pack(arguments[0],arguments[1]):
		push_error("Upgrade activation failed");quit(3);return
	await process_frame
	await process_frame
	if manager.current_code()!=7 or current_scene==null or not current_scene.get_script().resource_path.begins_with("res://updates/v7/"):
		push_error("V0.6 scene did not activate");quit(4);return
	current_scene.load_game()
	var new_city=current_scene.construction
	if new_city.roads.size()!=old_save.construction.roads.size() or new_city.buildings.size()!=old_save.construction.buildings.size() or not new_city.supplied[0] or new_city.funds!=int(old_save.construction.funds):
		push_error("Legacy city save did not survive upgrade");quit(6);return
	if new_city.roads!=old_save.construction.roads or new_city.zones!=old_save.construction.zones:
		push_error("Road or zoning changed during migration");quit(7);return
	if new_city.committed_grid.visible or new_city.development.plots.is_empty() or new_city.development.plots.size()>=new_city.zones.size():
		push_error("Migration did not merge parcels");quit(8);return
	for plot in new_city.development.plots.values():
		if new_city.development.stage(plot)!=4 or plot.cells.size()<2:
			push_error("Existing city should retain completed multi-cell lots");quit(9);return
	print("CITY_CHAIN_TEST_OK")
	quit()
