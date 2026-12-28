extends Node
## Stable bootstrap. Game content packs use unique paths and never overwrite the APK.
signal changed
const MIN_BOOTSTRAP_CODE := 2
var base_code: int = int(ProjectSettings.get_setting("citysimulator/base_version_code",2))
var base_version: String = str(ProjectSettings.get_setting("application/config/version","0.1.1"))
const SCHEMA := 1
const BASE_SCENE := "res://main.tscn"
const ROOT := "user://updates/"
# New updater uses its own pointer. The older APK retains active.json pointing
# to a small permanent bridge that can bootstrap this manager on every launch.
const POINTER := ROOT+"extended-active.json"
const REPO := "zzh66612345-cmyk/CitySimulator"
const RELEASES := "https://api.github.com/repos/"+REPO+"/releases?per_page=20"
const ASSET_PREFIX := "https://github.com/"+REPO+"/releases/download/"

var state := "idle"
var message := ""
var progress := 0.0
var candidate: Dictionary = {}
var current: Dictionary = {}
var previous: Dictionary = {}
var active_request: HTTPRequest
var progress_time := 0.0
var bridge_mode := false
var fallback_scene := BASE_SCENE
var pointer_ready := false
var last_received := -1
var last_activity_ms := 0
signal transfer_finished(result: int, response_code: int)

func supports_unlimited_updates() -> bool:
	return true

func configure_bridge(code: int, ver: String, entry: String) -> void:
	bridge_mode=true
	base_code=code
	base_version=ver
	fallback_scene=entry

func resume_bridge() -> void:
	# The bridge is already visible. Do not replace it with itself if the
	# extended pointer is absent, damaged, or an activation was interrupted.
	if not bridge_mode or pointer_ready:return
	boot()

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT))
	set_process(false)

func current_code() -> int:
	return int(current.get("version_code", base_code))

func version() -> String:
	return str(current.get("version",base_version))

func _write_pointer(pending: bool) -> bool:
	var temp := POINTER+".tmp"
	var f := FileAccess.open(temp,FileAccess.WRITE)
	if f==null:
		return false
	f.store_string(JSON.stringify({"current":current,"previous":previous,"pending":pending}))
	f.close()
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(POINTER))==OK

func _read_pointer() -> Dictionary:
	if not FileAccess.file_exists(POINTER):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(POINTER))
	return data if data is Dictionary else {}

func _pack_path(code: int) -> String:
	return ROOT+"city-update-v%d.pck"%code

func _entry(code: int) -> String:
	return "res://updates/v%d/main.tscn"%code

func _valid_manifest(data: Dictionary) -> bool:
	var code := int(data.get("version_code",0))
	var size := int(data.get("bytes",0))
	var sha := str(data.get("sha256","")).to_lower()
	var ver := str(data.get("version",""))
	if int(data.get("schema",0))!=SCHEMA or int(data.get("min_base_code",0))>base_code or int(data.get("min_base_code",0))<MIN_BOOTSTRAP_CODE:
		return false
	if code<=base_code or code>1000000 or size<=0:
		return false
	if sha.length()!=64 or ver.is_empty() or ver.length()>24:
		return false
	for c in sha:
		if not "0123456789abcdef".contains(c):
			return false
	for c in ver:
		if not "0123456789.".contains(c):
			return false
	return str(data.get("pack_name",""))=="city-update-v%d.pck"%code and str(data.get("entry",""))==_entry(code)

func _valid_file(data: Dictionary,path: String) -> bool:
	if not _valid_manifest(data) or not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path,FileAccess.READ)
	if f==null:
		return false
	var size := f.get_length()
	f.close()
	return size==int(data.bytes) and FileAccess.get_sha256(path).to_lower()==str(data.sha256).to_lower()

func _mount(data: Dictionary) -> bool:
	var code := int(data.get("version_code",0))
	if not _valid_file(data,_pack_path(code)):
		return false
	if not ProjectSettings.load_resource_pack(_pack_path(code),false):
		return false
	return ResourceLoader.exists(_entry(code),"PackedScene")

func boot() -> void:
	pointer_ready=true
	var data := _read_pointer()
	var stored = data.get("current",{})
	var backup = data.get("previous",{})
	if bool(data.get("pending",false)):
		# Interrupted activation or failure before the menu was ready.
		stored=backup
		backup={}
	if stored is Dictionary and not stored.is_empty() and _mount(stored):
		current=stored
		previous=backup if backup is Dictionary else {}
		_write_pointer(true)
		if get_tree().change_scene_to_file(_entry(current_code()))==OK:
			state="booting"
			return
	if backup is Dictionary and not backup.is_empty() and _mount(backup):
		current=backup
		previous={}
		_write_pointer(true)
		if get_tree().change_scene_to_file(_entry(current_code()))==OK:
			state="booting"
			return
	current={}
	previous={}
	_write_pointer(false)
	if not bridge_mode:
		get_tree().change_scene_to_file(fallback_scene)

func mark_ready() -> void:
	if not pointer_ready:return
	if state=="booting":state="idle"
	_write_pointer(false)

func _set_status(next: String, msg: String) -> void:
	state=next
	message=msg
	var scene := get_tree().current_scene
	if not msg.is_empty() and is_instance_valid(scene) and scene.has_method("_log"):
		scene._log("更新："+msg)
	changed.emit()

func _asset_url(url: String) -> bool:
	return url.begins_with(ASSET_PREFIX) and not url.contains("..") and not url.contains("?") and not url.contains("#")

func _json(url: String):
	var req := HTTPRequest.new()
	add_child(req)
	req.timeout=20.0
	req.body_size_limit=2*1024*1024
	req.use_threads=true
	var err := req.request(url,["Accept: application/json"])
	if err!=OK:
		req.queue_free()
		return null
	var result: Array = await req.request_completed
	req.queue_free()
	if result[0]!=HTTPRequest.RESULT_SUCCESS or result[1]!=200:
		return null
	return JSON.parse_string((result[3] as PackedByteArray).get_string_from_utf8())

func check_for_update() -> void:
	if state in ["checking","downloading","applying","booting"]:
		return
	candidate={}
	progress=0
	_set_status("checking","正在检查更新……")
	var releases = await _json(RELEASES)
	if not releases is Array:
		_set_status("error","无法连接更新服务器，请重试。")
		return
	var choices: Array[Dictionary] = []
	for release in releases:
		if not release is Dictionary or bool(release.get("draft",false)):
			continue
		var assets = release.get("assets",[])
		if not assets is Array:
			continue
		for asset in assets:
			if not asset is Dictionary:
				continue
			var name := str(asset.get("name",""))
			var url := str(asset.get("browser_download_url",""))
			if not name.begins_with("city-update-v") or not name.ends_with(".json") or not _asset_url(url):
				continue
			var code := name.trim_prefix("city-update-v").trim_suffix(".json").to_int()
			if code<=current_code():
				continue
			var pack_name := "city-update-v%d.pck"%code
			for pack in assets:
				if pack is Dictionary and str(pack.get("name",""))==pack_name and _asset_url(str(pack.get("browser_download_url",""))):
					choices.append({"code":code,"manifest_url":url,"pack_url":str(pack.browser_download_url),"asset_size":int(pack.get("size",0)),"asset_digest":str(pack.get("digest",""))})
	choices.sort_custom(func(a:Dictionary,b:Dictionary):return int(a.code)>int(b.code))
	for choice in choices:
		var meta = await _json(str(choice.manifest_url))
		if not meta is Dictionary or not _valid_manifest(meta) or int(meta.version_code)!=int(choice.code):
			continue
		if int(choice.asset_size)>0 and int(meta.bytes)!=int(choice.asset_size):
			continue
		var digest := str(choice.asset_digest)
		if not digest.is_empty() and digest!="null" and digest!="sha256:"+str(meta.sha256).to_lower():
			continue
		candidate=meta.duplicate(true)
		candidate["url"]=choice.pack_url
		_set_status("available","发现 V%s · %.2f MiB"%[meta.version,float(meta.bytes)/1048576.0])
		return
	_set_status("current","已经是最新兼容版本 V"+version() if choices.is_empty() else "没有可用的兼容更新包。")

func _finish_transfer(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	transfer_finished.emit(result,code)

func _process(delta: float) -> void:
	if state!="downloading" or not is_instance_valid(active_request):
		return
	progress_time+=delta
	if progress_time<0.16:
		return
	progress_time=0.0
	var received:=active_request.get_downloaded_bytes()
	var now:=Time.get_ticks_msec()
	if received!=last_received:
		last_received=received
		last_activity_ms=now
	elif now-last_activity_ms>120000:
		# Cancel only after two minutes with no new data; large active downloads
		# have no total time limit. Resolve the waiting coroutine explicitly.
		active_request.cancel_request()
		transfer_finished.emit(HTTPRequest.RESULT_TIMEOUT,0)
		return
	progress=clampf(float(received)/maxf(float(candidate.get("bytes",1)),1.0),0,0.99)
	changed.emit()

func download_and_apply() -> void:
	if state!="available" or not _valid_manifest(candidate) or not _asset_url(str(candidate.get("url",""))):
		return
	var data := candidate.duplicate(true)
	var path := _pack_path(int(data.version_code))
	var part := path+".part"
	# Keep the current and rollback packages. Demand only the space needed to
	# stream the new package plus a small reserve. No application size ceiling.
	if FileAccess.file_exists(part):DirAccess.remove_absolute(ProjectSettings.globalize_path(part))
	var directory:=DirAccess.open(ROOT)
	if directory!=null:
		var free:=directory.get_space_left()
		if free>0 and free<int(data.bytes)+8*1024*1024:
			_set_status("error","剩余空间不足，原版本未改变。")
			return
	progress=0
	_set_status("downloading","正在下载更新包……")
	for attempt in range(3):
		if FileAccess.file_exists(part):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(part))
		active_request=HTTPRequest.new()
		active_request.use_threads=true
		active_request.timeout=0.0
		active_request.body_size_limit=int(data.bytes)
		active_request.download_file=part
		add_child(active_request)
		active_request.request_completed.connect(_finish_transfer,CONNECT_ONE_SHOT)
		last_received=-1
		last_activity_ms=Time.get_ticks_msec()
		progress_time=0.0
		set_process(true)
		var err := active_request.request(str(data.url))
		var success := false
		if err==OK:
			var result: Array=await transfer_finished
			success=result[0]==HTTPRequest.RESULT_SUCCESS and result[1]==200 and _valid_file(data,part)
		active_request.queue_free()
		active_request=null
		set_process(false)
		if success:
			if DirAccess.rename_absolute(ProjectSettings.globalize_path(part),ProjectSettings.globalize_path(path))!=OK:
				_set_status("error","更新包保存失败，原版本未改变。")
				return
			progress=1.0
			_set_status("applying","校验通过，正在重新加载游戏……")
			await get_tree().process_frame
			_activate(data)
			return
		if attempt<2:
			progress=0.0
			_set_status("downloading","网络或校验失败，正在重试……")
			await get_tree().create_timer(float(attempt+1)).timeout
	if FileAccess.file_exists(part):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(part))
	_set_status("error","更新下载失败，原版本仍可使用。")

func _activate(data: Dictionary) -> bool:
	pointer_ready=true
	if int(data.get("version_code",0))<=current_code() or not _mount(data):
		_set_status("error","更新包不兼容，原版本未改变。")
		return false
	var scene := get_tree().current_scene
	if is_instance_valid(scene) and scene.has_method("save_game") and scene.get("scene_mode")=="game":
		if not scene.save_game():
			_set_status("error","存档失败，已取消更新。")
			return false
	var old := current.duplicate(true)
	var old_previous := previous.duplicate(true)
	previous=old
	current=data.duplicate(true)
	current.erase("url")
	if not _write_pointer(true):
		current=old
		previous=old_previous
		_set_status("error","更新记录写入失败。")
		return false
	var err := get_tree().change_scene_to_file(_entry(current_code()))
	if err!=OK:
		current=old
		previous=old_previous
		_write_pointer(false)
		_set_status("error","新版本加载失败，已恢复原版本。")
		return false
	candidate={}
	_set_status("idle","")
	return true

## Only callable by desktop CI test; validates the same pack activation pipeline.
func test_local_pack(manifest_path: String,source_pack: String) -> bool:
	if OS.has_feature("mobile") or not OS.is_debug_build():
		return false
	var data = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	if not data is Dictionary or not _valid_file(data,source_pack):
		return false
	var code := int(data.version_code)
	if DirAccess.copy_absolute(source_pack,ProjectSettings.globalize_path(_pack_path(code)))!=OK:
		return false
	return _activate(data)
