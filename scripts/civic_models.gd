extends RefCounted
## Original metre-scale buildings. Mesh parts are merged by colour, not independent draw calls.
const DATA=preload("res://scripts/civic_catalog.gd")
var parts:Dictionary={}
var target:Node3D
func box(p:Vector3,s:Vector3,c:String,angle:float=0.0)->void:
	var m:=BoxMesh.new();m.size=s
	add_mesh(m,p,c,Basis(Vector3.UP,angle))
func cylinder(p:Vector3,r:float,h:float,c:String,top:float=-1)->void:
	var m:=CylinderMesh.new();m.top_radius=r if top<0 else top;m.bottom_radius=r;m.height=h;m.radial_segments=10;m.rings=1
	add_mesh(m,p,c)
func add_mesh(m:Mesh,p:Vector3,c:String,b:Basis=Basis.IDENTITY)->void:
	if not parts.has(c):
		var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);parts[c]=st
	var st:SurfaceTool=parts[c];st.append_from(m,0,Transform3D(b,p))
func slab(x:float,z:float,w:float,d:float,c:String="#828c82")->void:
	box(Vector3(x,0.14,z),Vector3(w,0.28,d),c)
func block(x:float,z:float,w:float,d:float,h:float,wall:String,roof:String,floors:int=1,windows:bool=true)->void:
	box(Vector3(x,h/2+0.26,z),Vector3(w,h,d),wall)
	box(Vector3(x,h+0.54,z),Vector3(w+0.5,0.56,d+0.5),roof)
	if not windows:return
	for level in range(floors):
		var y:=0.65+(float(level)+0.55)*h/floors
		for i in range(maxi(2,floori(w/3.7))):
			var xx:=x-w*0.5+(i+0.5)*w/maxi(2,floori(w/3.7))
			for side in [-1.0,1.0]:box(Vector3(xx,y,z+side*(d/2+0.02)),Vector3(1.65,1.75,0.10),"#416b7c")
		for i in range(maxi(2,floori(d/4.2))):
			var zz:=z-d*0.5+(i+0.5)*d/maxi(2,floori(d/4.2))
			for side in [-1.0,1.0]:box(Vector3(x+side*(w/2+0.02),y,zz),Vector3(0.10,1.65,1.6),"#416b7c")
func door(x:float,z:float,w:float=2.5,h:float=2.8)->void:
	box(Vector3(x,h/2+0.28,z),Vector3(w,h,0.16),"#29424c")
	box(Vector3(x,h+0.48,z+0.42),Vector3(w+0.7,0.26,1.0),"#aab7b7")
func garage(x:float,z:float,w:float,h:float,c:String)->void:
	box(Vector3(x,h/2+0.28,z),Vector3(w,h,0.16),c)
	for y in range(1,int(h)):box(Vector3(x,y+0.32,z+0.10),Vector3(w,0.08,0.04),"#c2c4bd")
func cross(x:float,y:float,z:float,size:float)->void:
	box(Vector3(x,y,z),Vector3(size/3,size,0.24),"#c44943");box(Vector3(x,y,z+0.03),Vector3(size,size/3,0.22),"#c44943")
func tree(x:float,z:float,h:float=3.0)->void:
	cylinder(Vector3(x,h*0.30,z),0.16,h*0.6,"#6d5948")
	cylinder(Vector3(x,h*0.80,z),0.96,h*0.9,"#53794c",0.1)
func parking(x:float,z:float,w:float,d:float)->void:
	slab(x,z,w,d,"#535d62")
	var n:=maxi(1,floori(w/3.4))
	for i in range(n+1):
		box(Vector3(x-w/2+i*w/n,0.30,z),Vector3(0.09,0.04,d*0.68),"#dddcc8")
func columns(x:float,z:float,w:float,n:int,h:float)->void:
	for i in range(n):
		var at:=x-w/2+i*w/maxi(1,n-1)
		cylinder(Vector3(at,h/2+0.25,z),0.39,h,"#d6d0bc",0.35)
		box(Vector3(at,0.38,z),Vector3(1.0,0.5,1.0),"#a9a99d")
func facade_sign(x:float,y:float,z:float,w:float,c:String)->void:
	box(Vector3(x,y,z),Vector3(w,1.1,0.25),c)
func build(kind:String)->Node3D:
	if not DATA.has(kind):return null
	parts.clear();target=Node3D.new()
	var sz:Vector2=DATA.TYPES[kind].size;var w:=sz.x;var d:=sz.y
	slab(0,0,w,d,"#85986c" if kind in ["cemetery","primary","secondary","university","landfill"] else "#a8aaa1")
	match kind:
		"police":
			block(-4,-3,16,14,8,"#d5dce0","#526f88",2)
			block(8,-2,8,13,4.6,"#a3b9c5","#506474",1,false)
			garage(8,4.55,5.8,3.6,"#435c71");door(-4,4.04);facade_sign(-4,7.4,4.1,8,"#315e91")
			parking(-4,7.5,13,6);box(Vector3(10,5.1,-5),Vector3(2,0.4,2),"#587da2")
		"clinic":
			block(0,-2,16,10,4.8,"#f1e7db","#74888a")
			door(0,3.06);cross(0,4.15,3.16,1.9);parking(0,5.9,13,4.6)
		"hospital":
			block(0,-4,19,23,18,"#e3e7e3","#607784",5)
			block(-16,-2,12,19,10,"#c8d8db","#6b8288",3)
			block(16,-2,12,19,7,"#e3e7e3","#657e83",2)
			door(0,7.6,5.2,3.5);cross(0,14.8,7.64,4)
			parking(-14,12,14,8);parking(14,12,14,8)
			box(Vector3(0,19,-5),Vector3(12,0.2,12),"#3e484b")
			for x in [-2.0,2.0]:box(Vector3(x,19.2,-5),Vector3(0.8,0.06,6),"#e3e0cc")
			box(Vector3(0,19.2,-5),Vector3(4,0.06,0.8),"#e3e0cc")
		"government":
			block(0,-3,33,19,12,"#d9d3bd","#74817f",3)
			columns(0,7.9,18,6,8);box(Vector3(0,8.65,8.4),Vector3(21,0.85,4),"#ded8c4")
			for i in range(4):box(Vector3(0,0.35+i*0.22,11-i*0.9),Vector3(20-i*1.1,0.50+i*0.28,2),"#c8c3b3")
			door(0,6.6,4,4);cylinder(Vector3(-15,4.3,11),0.09,8.2,"#657074")
			box(Vector3(-13.5,7.5,11),Vector3(2.8,1.5,0.09),"#467a96")
			tree(15,11)
		"fire_station":
			block(-6,-3,15,14,6,"#bb6b58","#535d60",2,false)
			block(8,-3,13,14,7,"#d4d6d1","#69737b",2)
			for x in [-10.0,-2.0]:garage(x,4.06,5.9,4.8,"#b83b35")
			door(8,4.06);facade_sign(-6,5.6,4.15,12,"#e9d4bd")
			slab(0,7.4,27,6,"#656d71");block(-11,-8,5,5,12,"#ad6252","#424f55",1)
		"prison":
			block(0,-8,33,18,12,"#b5b7ac","#687373",4)
			block(-16,6,10,13,5,"#9fa9a6","#657275",1)
			block(16,6,10,13,5,"#9fa9a6","#657275",1)
			for sx in [-1.0,1.0]:
				box(Vector3(sx*(w/2-1),2.2,0),Vector3(0.65,4.4,d-2),"#858a83")
				for zz in [-d/2+2,d/2-2]:
					block(sx*(w/2-2),zz,3.6,3.6,7,"#a4aaa4","#59676b",1)
				box(Vector3(sx*16,2.2,d/2-1),Vector3(21,4.4,0.65),"#858a83")
			box(Vector3(0,2.2,-d/2+1),Vector3(w-2,4.4,0.65),"#858a83")
			garage(0,d/2-0.9,9,4.4,"#647078");slab(0,10,15,15,"#7d8784")
		"primary","secondary","university":
			var levels:=2 if kind=="primary" else (3 if kind=="secondary" else 4)
			var bw:=w*0.86;var bd:=d*0.35
			block(0,-d*0.25,bw,bd,float(levels)*3.5,"#dfd2ae" if kind=="primary" else "#c2d0cf","#657985",levels)
			door(0,-d*0.25+bd/2+0.06,3.2,3.0)
			if kind=="university":
				block(-w*0.34,d*0.05,w*0.22,d*0.24,12,"#d5d5c6","#62777b",3)
				block(w*0.34,d*0.05,w*0.22,d*0.24,12,"#d5d5c6","#62777b",3)
			var field_w:=w*0.53;var field_d:=d*0.29
			slab(0,d*0.28,field_w,field_d,"#8d6352" if kind=="primary" else "#669163")
			for side in [-1.0,1.0]:
				box(Vector3(side*(field_w/2-0.4),0.33,d*0.28),Vector3(0.13,0.045,field_d-0.8),"#ede8ce")
				box(Vector3(side*(w/2-2),0.2,d*0.28),Vector3(2.5,0.25,field_d+1),"#a4b58c")
				tree(side*(w/2-2),d*0.34)
			box(Vector3(0,0.33,d*0.28),Vector3(0.12,0.04,field_d-0.8),"#ede8ce")
		"national_library":
			block(0,-4,36,23,11,"#d4d2c0","#73817c",3)
			box(Vector3(0,6,7.6),Vector3(17,9,0.4),"#456b79")
			for i in range(-3,4):box(Vector3(i*2.5,6,7.9),Vector3(0.17,9.0,0.3),"#d5d6ca")
			columns(0,9.1,28,7,8.3)
			box(Vector3(0,9,9.6),Vector3(32,0.9,4),"#d0cbbb")
			door(0,8.06,5,3.8);slab(0,13,29,5.5,"#c3c4b6")
			tree(-18,12);tree(18,12)
		"landfill":
			for side in [-1.0,1.0]:
				box(Vector3(side*(w/2-1.15),1.3,0),Vector3(1.5,2.6,d-1),"#9f9377")
			for z in [-d/2+1,d/2-1]:box(Vector3(0,1.1,z),Vector3(w-4,2.2,1.5),"#9f9377")
			for j in range(5):
				for i in range(7):
					var h:=1.0+float((i*13+j*7)%5)*0.65
					cylinder(Vector3(-20+i*6.4,h/2+0.25,-14+j*5.3),3.6,h,["#746c58","#8b8165","#67675c"][(i+j)%3],1.1)
			block(17,12,12,10,4,"#b1ad9c","#657175",1);slab(0,15,14,8,"#535d60")
		"incinerator":
			block(-8,-4,27,24,14,"#c1c4bd","#68787d",2)
			block(15,-5,14,20,7,"#aeb7b7","#526772",1)
			for x in [0.0,9.0]:
				cylinder(Vector3(x,16,-11),1.65,31,"#a3b0b2",1.2)
				cylinder(Vector3(x,26,-11),1.44,3.0,"#ab6d56")
			for x in [-15.0,-5.0]:garage(x,8.06,7,5,"#606f73")
			slab(0,12,44,8,"#626c70");door(15,5.06)
		"waste_recovery":
			block(-5,-5,w*0.65,d*0.64,8,"#a9b6a9","#47756b",1)
			for x in [-12.0,0.0,12.0]:
				box(Vector3(x,1.3,8),Vector3(7,2.6,5),["#5384a3","#67a36a","#bd9e58"][int((x+12)/12)])
			box(Vector3(14,1.2,-6),Vector3(5,2.4,11),"#8a9290")
		"waste_transfer":
			block(0,-5,w*0.83,d*0.58,7,"#b3b5aa","#677c7a",1)
			for x in [-9.0,0.0,9.0]:garage(x,2.2,6,5,"#687779")
			slab(0,8,w-4,8,"#636b6b")
			box(Vector3(12,2.4,-5),Vector3(4,4.8,6),"#c39c54")
		"cemetery":
			slab(0,0,3,d,"#b9b4a2");slab(0,3,w-4,2.2,"#b9b4a2")
			block(0,-d*0.38,9,7,4,"#c7c3b4","#707c78",1);door(0,-d*0.38+3.56)
			for side in [-1.0,1.0]:
				for i in range(5):
					for j in range(4):
						var x:float=float(side)*(4.3+i*3.55);var z:=-9.0+j*5.6
						box(Vector3(x,0.38,z),Vector3(1.5,0.35,2.5),"#bdbdb3")
						box(Vector3(x,0.88,z-0.9),Vector3(1.36,1.2,0.34),"#a2a9a6")
				tree(side*(w/2-2),d/2-2,4)
		"crematorium":
			block(0,-3,24,14,6,"#bdb5a4","#74746e",1)
			block(8,-8,8,7,8,"#aaa99a","#686e6c",1,false)
			cylinder(Vector3(10,10,-9),0.82,18,"#92978f",0.68)
			columns(0,5,12,4,4.4);box(Vector3(0,5,5.8),Vector3(15,0.55,3),"#b5b5aa");door(0,4.06,3.6)
			parking(7,9.0,12,5.5);tree(-11,8.5,4)
	for c in parts:
		var st:SurfaceTool=parts[c];var m:=st.commit()
		var mat:=StandardMaterial3D.new();mat.albedo_color=Color(c);mat.roughness=0.88
		var n:=MeshInstance3D.new();n.mesh=m;n.material_override=mat;n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;target.add_child(n)
	return target
static func instance_for(kind:String)->Node3D:
	return new().build(kind)
