extends SceneTree
## Desktop upgrade-chain test: run against the original V0.1.1 project with V0.4 already mounted on disk.
func _initialize()->void:
	call_deferred("_verify")

func _verify()->void:
	var manager:=root.get_node_or_null("UpdateManager")
	if manager==null:
		push_error("Missing UpdateManager");quit(1);return
	manager.boot()
	await process_frame
	await process_frame
	if manager.current_code()!=5:
		push_error("Expected installed V0.4");quit(2);return
	var old_save=JSON.parse_string(FileAccess.get_file_as_string("user://city-save.json"))
	if not old_save is Dictionary or old_save.get("construction",{}).get("roads",[]).size()<1:
		push_error("Missing V0.4 test save");quit(5);return
	var arguments:=OS.get_cmdline_user_args()
	if arguments.size()<2 or not manager.test_local_pack(arguments[0],arguments[1]):
		push_error("Upgrade activation failed");quit(3);return
	await process_frame
	await process_frame
	if manager.current_code()!=6 or current_scene==null or not current_scene.get_script().resource_path.begins_with("res://updates/v6/"):
		push_error("V0.5 scene did not activate");quit(4);return
	current_scene.load_game()
	var new_city=current_scene.construction
	if new_city.roads.size()!=old_save.construction.roads.size() or new_city.buildings.size()!=old_save.construction.buildings.size() or new_city.watered!=1 or new_city.funds!=int(old_save.construction.funds):
		push_error("Legacy city save did not survive upgrade");quit(6);return
	if new_city.roads!=old_save.construction.roads:
		push_error("Road geometry changed during migration");quit(7);return
	if new_city.committed_grid.visible:
		push_error("Road grid visible outside road mode");quit(8);return
	print("CITY_CHAIN_TEST_OK")
	quit()
