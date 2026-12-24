extends RefCounted
## Instanced original building models, sized to each road-relative cell.
var terrain:Node3D
var batches:Dictionary={}

func _add(key:String,color:Color,p:Vector3,size:Vector3,angle:float)->void:
	var id:=key+color.to_html()
	if not batches.has(id):batches[id]={"color":color,"transforms":[]}
	batches[id].transforms.append(Transform3D(Basis(Vector3.UP,angle).scaled_local(size),p))

func _part(zone:Dictionary,deck:float,offset:Vector3,size:Vector3,color:Color,key:String="box")->void:
	var ang:float=zone.rotation;var center:=Vector3(float(zone.x),deck,float(zone.z))
	var local:=Basis(Vector3.UP,ang)*offset
	_add(key,color,center+local,size,ang)

func draw(parent:Node3D,zones:Dictionary)->void:
	batches.clear()
	for id in zones:
		var z:Dictionary=zones[id]
		var s:float=z.size;var p:=Vector2(z.x,z.z)
		var deck:float=terrain.surface_height_at(p.x,p.y)
		var lo:=deck;var high:=deck
		for side in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
			var q:Vector2=p+(side*s*0.45).rotated(-float(z.rotation))
			var y:float=terrain.surface_height_at(q.x,q.y)
			lo=minf(lo,y);high=maxf(high,y)
		deck=high+0.14
		var footing_height:=deck-lo+0.35
		_part(z,deck,Vector3(0,-footing_height*0.5,0),Vector3(s*0.90,footing_height,s*0.90),Color("#838d73") if str(z.kind).begins_with("res") else Color("#a5aaa3"))
		var variant:=posmod(hash(str(id)),4)
		var facade:Color=Color("#e0d4b9").lerp(Color("#a9bbbb"),float(variant)*0.19)
		var width:=s*0.66
		var depth:=s*0.64
		var height:=4.0
		match str(z.kind):
			"res_low":height=4.4+variant*0.9
			"res_high":height=20.0+variant*6.0;facade=Color("#c6cfd1").lerp(Color("#a9b2bf"),float(variant)*0.18);width=s*0.72
			"com_low":height=5.7+variant*0.5;facade=Color("#a7c6c7");width=s*0.76
			"com_high":height=23.0+variant*7.0;facade=Color("#7196a8").lerp(Color("#98b5c3"),float(variant)*0.18);width=s*0.74
		_part(z,deck,Vector3(0,height*0.5,0),Vector3(width,height,depth),facade)
		if z.kind=="res_low":
			# low buildings have eaves, pitched roof and a clearly scaled entrance
			_part(z,deck,Vector3(0,height+0.75,0),Vector3(width+0.7,1.7,depth+0.8),Color("#a2624c").lerp(Color("#64737a"),float(variant)*0.16),"roof")
			_part(z,deck,Vector3(0,1.0,depth*0.5+0.05),Vector3(0.85,2.0,0.15),Color("#66584a"))
		else:
			_part(z,deck,Vector3(0,height+0.2,0),Vector3(width+0.35,0.40,depth+0.35),Color("#75828a"))
			if z.kind in ["res_high","com_high"]:
				_part(z,deck,Vector3(0,height+0.85,0),Vector3(width*0.5,1.2,depth*0.5),Color("#a0aaa9"))
		var floors:=clampi(int(height/3.1),1,16)
		for f in range(floors):
			var level:=minf(height-0.7,2.1+f*3.05)
			for side in [-1.0,1.0]:
				_part(z,deck,Vector3(0,level,side*(depth*0.5+0.04)),Vector3(width*0.76,0.9,0.13),Color("#426572"))
				_part(z,deck,Vector3(side*(width*0.5+0.04),level,0),Vector3(0.13,0.9,depth*0.70),Color("#54727e"))
		if str(z.kind).begins_with("com"):
			_part(z,deck,Vector3(0,1.5,depth*0.5+0.07),Vector3(width*0.87,2.6,0.13),Color("#315b6d"))
			_part(z,deck,Vector3(0,3.15,depth*0.5+0.25),Vector3(width,0.28,0.65),Color("#d0a36a" if variant%2==0 else "#62a6b2"))
	# One draw per material/primitive batch, not one node per window.
	for id in batches:
		var b:Dictionary=batches[id]
		var mesh:Mesh
		if id.begins_with("roof"):
			var roof:=PrismMesh.new();roof.size=Vector3.ONE;mesh=roof
		else:
			var box:=BoxMesh.new();box.size=Vector3.ONE;mesh=box
		var material:=StandardMaterial3D.new();material.albedo_color=b.color;material.roughness=0.86
		mesh.surface_set_material(0,material)
		var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=mesh;mm.instance_count=b.transforms.size()
		for i in range(b.transforms.size()):mm.set_instance_transform(i,b.transforms[i])
		var instance:=MultiMeshInstance3D.new();instance.multimesh=mm;instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(instance)
