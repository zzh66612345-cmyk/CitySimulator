extends SceneTree
# Runs against the legacy APK project, with the new bridge mounted from a real PCK.
# A second physical PCK has an inert >64 MiB payload. It is never published.
func _initialize()->void:call_deferred("_verify")
func _wait_scene(code:int,extended:bool=false)->bool:
	for i in range(180):
		await process_frame
		var legacy:=root.get_node_or_null("UpdateManager")
		if legacy==null or current_scene==null:continue
		var manager=legacy.get_node_or_null("ExtendedUpdateManager") if extended else legacy
		if manager!=null and manager.current_code()==code and current_scene.get_script()!=null and str(current_scene.get_script().resource_path).begins_with("res://updates/v%d/"%code) and manager.state=="idle":
			return true
	return false
func _fail(msg:String)->void:
	push_error(msg);quit(1)
func _verify()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()<5:_fail("Usage: mode bridge.json bridge.pck large.json large.pck");return
	var mode:=args[0]
	var bridge=JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	var large=JSON.parse_string(FileAccess.get_file_as_string(args[3]))
	var bc:=int(bridge.version_code);var lc:=int(large.version_code)
	if args.has("--require-large") and int(large.bytes)<=64*1024*1024:_fail("Test requires a physical pack above 64MiB");return
	var legacy:=root.get_node_or_null("UpdateManager")
	if legacy==null or legacy.has_method("supports_unlimited_updates"):_fail("Expected legacy APK updater");return
	legacy.boot()
	if mode=="install":
		# The regular legacy scene may finish loading before we activate bridge.
		for i in range(3):await process_frame
		if not legacy.test_local_pack(args[1],args[2]):_fail("Legacy bridge install failed");return
		if not await _wait_scene(bc):_fail("Bridge scene did not load");return
		for i in range(3):await process_frame
		var updater=legacy.get_node_or_null("ExtendedUpdateManager")
		if updater==null or not updater.supports_unlimited_updates():_fail("Extended updater unavailable");return
		if int(large.bytes)>64*1024*1024 and legacy._valid_manifest(large):_fail("Legacy cap should reject the physical large pack");return
		if not updater._valid_manifest(large) or not updater._valid_file(large,args[4]):_fail("New updater rejected physical large pack");return
		# Corrupted manifest/file must not be accepted even without a fixed ceiling.
		var invalid:Dictionary=large.duplicate();invalid.bytes=int(large.bytes)+1
		if updater._valid_file(invalid,args[4]):_fail("Incorrect length accepted");return
		if not updater.test_local_pack(args[3],args[4]):_fail("Large pack activation failed");return
		if not await _wait_scene(lc,true):_fail("Large content scene did not load");return
		if legacy.current_code()!=bc:_fail("Legacy bootstrap pointer changed");return
		var pointer=JSON.parse_string(FileAccess.get_file_as_string("user://updates/active.json"))
		if int(pointer.current.version_code)!=bc or bool(pointer.pending):_fail("Bridge pointer not durable");return
		print("CITY_LARGE_INSTALL_OK ",int(large.bytes))
	elif mode=="restart":
		if not await _wait_scene(lc,true):_fail("Large pack did not survive restart");return
		if legacy.current_code()!=bc:_fail("Legacy bridge disappeared");return
		print("CITY_LARGE_RESTART_OK")
	elif mode=="rollback":
		if not await _wait_scene(bc):_fail("Bridge did not recover from corruption");return
		for i in range(3):await process_frame
		var updater=legacy.get_node_or_null("ExtendedUpdateManager")
		if updater==null or updater.current_code()!=bc:_fail("Extended rollback failed");return
		print("CITY_LARGE_ROLLBACK_OK")
	else:_fail("Unknown mode");return
	quit()
