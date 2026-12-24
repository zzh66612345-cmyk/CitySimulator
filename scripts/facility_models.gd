extends RefCounted
## Original V0.8 facility meshes. Blender assets are metre-scale, front faces +Z.
const SCENES:={
	"wind":preload("res://assets/utilities/wind_turbine.glb"),
	"diesel":preload("res://assets/utilities/diesel_power.glb"),
	"intake":preload("res://assets/utilities/river_intake_pump.glb"),
	"water_house":preload("res://assets/utilities/water_pump_house.glb"),
	"outfall":preload("res://assets/utilities/sewage_outfall.glb"),
	"recycling":preload("res://assets/utilities/wastewater_recycling.glb")
}
const SIZES:={"wind":Vector2(19,16),"diesel":Vector2(43,32),"intake":Vector2(19,17),"water_house":Vector2(29,24),"outfall":Vector2(23,13),"recycling":Vector2(59,45)}
const SHORE:={"intake":8.4,"outfall":6.3}
# Saved V0.7 facilities keep their old footprint, output, and location.
const LEGACY:={"pump":"intake","power":"diesel","sewage":"recycling"}
const LEGACY_SCALE:={"pump":0.94,"power":0.60,"sewage":0.47}
static func has(kind:String)->bool:
	return SCENES.has(kind) or LEGACY.has(kind)
static func is_shore(kind:String)->bool:
	return SHORE.has(kind)
static func size_for(kind:String)->Vector2:
	var key:String=LEGACY.get(kind,kind)
	return Vector2(SIZES.get(key,Vector2(20,20)))*float(LEGACY_SCALE.get(kind,1.0))
static func instance_for(kind:String)->Node3D:
	var key:String=LEGACY.get(kind,kind)
	if not SCENES.has(key):return null
	var node:Node3D=SCENES[key].instantiate()
	node.scale=Vector3.ONE*float(LEGACY_SCALE.get(kind,1.0))
	for mesh in node.find_children("*","MeshInstance3D",true,false):
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node
