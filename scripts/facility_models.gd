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
const SIZES:={"wind":Vector2(19,16),"diesel":Vector2(43,32),"intake":Vector2(19,17),"water_house":Vector2(29,24),"outfall":Vector2(23,13),"recycling":Vector2(59,45),"water_tower":Vector2(22,22),"coal":Vector2(64,48)}
const SHORE:={"intake":8.4,"outfall":6.3}
# Saved V0.7 facilities keep their old footprint, output, and location.
const LEGACY:={"pump":"intake","power":"diesel","sewage":"recycling"}
const LEGACY_SCALE:={"pump":0.94,"power":0.60,"sewage":0.47}
static func has(kind:String)->bool:
	return SCENES.has(kind) or LEGACY.has(kind) or kind in ["water_tower","coal"]
static func is_shore(kind:String)->bool:
	return SHORE.has(kind)
static func size_for(kind:String)->Vector2:
	var key:String=LEGACY.get(kind,kind)
	return Vector2(SIZES.get(key,Vector2(20,20)))*float(LEGACY_SCALE.get(kind,1.0))
static func instance_for(kind:String)->Node3D:
	var key:String=LEGACY.get(kind,kind)
	if key in ["water_tower","coal"]:return _new_model(key)
	if not SCENES.has(key):return null
	var node:Node3D=SCENES[key].instantiate()
	node.scale=Vector3.ONE*float(LEGACY_SCALE.get(kind,1.0))
	for mesh in node.find_children("*","MeshInstance3D",true,false):
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

static func _part(parent:Node3D,mesh:Mesh,pos:Vector3,color:Color)->MeshInstance3D:
	var node:=MeshInstance3D.new();node.mesh=mesh;node.position=pos
	var mat:=StandardMaterial3D.new();mat.albedo_color=color;mat.roughness=0.77;node.material_override=mat;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;parent.add_child(node);return node
static func _box(parent:Node3D,pos:Vector3,sz:Vector3,color:Color)->MeshInstance3D:
	var m:=BoxMesh.new();m.size=sz;return _part(parent,m,pos,color)
static func _cylinder(parent:Node3D,pos:Vector3,r:float,h:float,color:Color,top:float=-1)->MeshInstance3D:
	var m:=CylinderMesh.new();m.top_radius=r if top<0 else top;m.bottom_radius=r;m.height=h;m.radial_segments=24;return _part(parent,m,pos,color)
static func _new_model(kind:String)->Node3D:
	var root:=Node3D.new()
	var concrete:=Color("#a8aba6");var metal:=Color("#638493");var dark:=Color("#45545a")
	if kind=="water_tower":
		_box(root,Vector3(0,0.19,0),Vector3(20,0.38,20),concrete)
		for x in [-5.0,5.0]:
			for z in [-5.0,5.0]:
				_cylinder(root,Vector3(x,7.5,z),0.48,15.0,metal)
				_box(root,Vector3(x,0.55,z),Vector3(2.5,0.8,2.5),dark)
		for y in [4.0,9.0,14.0]:
			for side in [-5.0,5.0]:
				_box(root,Vector3(side,y,0),Vector3(0.24,0.30,10.0),metal)
				_box(root,Vector3(0,y,side),Vector3(10.0,0.30,0.24),metal)
		_cylinder(root,Vector3(0,16,0),6.9,3.0,metal,8.0)
		_cylinder(root,Vector3(0,20.5,0),8.0,6.0,Color("#d5dee0"))
		_cylinder(root,Vector3(0,24.1,0),8.0,1.3,metal,4.0)
		_cylinder(root,Vector3(0,7,0),0.55,14.0,dark)
		for y in range(1,15):_box(root,Vector3(6.3,y,0),Vector3(0.4,0.11,1.25),Color("#c8b169"))
		_box(root,Vector3(0,1.75,8),Vector3(5.5,3.0,4),concrete)
	else:
		_box(root,Vector3(0,0.2,0),Vector3(62,0.4,46),concrete)
		_box(root,Vector3(-8,6,-4),Vector3(32,11.6,26),Color("#b6b7a9"))
		_box(root,Vector3(-8,12,-4),Vector3(33,0.8,27),dark)
		for x in [-19.0,-9.0,1.0]:
			_box(root,Vector3(x,4.7,9.1),Vector3(5,6.5,0.15),Color("#3c5e69"))
			_box(root,Vector3(x,10,9.35),Vector3(5,1.2,0.5),metal)
		for x in [14.0,24.0]:
			_cylinder(root,Vector3(x,19,-10),2.9,37,Color("#a6a19a"),2.1)
			for y in [30.0,35.0]:_cylinder(root,Vector3(x,y,-10),2.25,2.0,Color("#b76147"),2.18)
		for x in [13.0,22.0]:
			_box(root,Vector3(x,2.3,11),Vector3(8,4.2,12),Color("#777f80"))
			_cylinder(root,Vector3(x,5.3,11),3.55,2.0,dark)
		_box(root,Vector3(-16,1.3,17),Vector3(21,2.2,8),Color("#514d46"))
		_box(root,Vector3(-16,2.6,17),Vector3(19,0.35,6.5),Color("#343937"))
		_box(root,Vector3(-2,4.2,13),Vector3(14,1.5,2.6),metal).rotation.z=-0.25
		_box(root,Vector3(14,1.7,20),Vector3(20,3.0,5),Color("#65777b"))
	return root
