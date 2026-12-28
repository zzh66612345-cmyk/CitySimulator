extends RefCounted
## Original city architecture, metres rather than tile-sized copies. Instanced for mobile.
var terrain:Node3D
var batches:Dictionary={}
var track_windows:=false
var current_home:=""
var window_material:=ShaderMaterial.new()
var site_light_material:=StandardMaterial3D.new()
var finished_kinds:Dictionary={}
var window_batches:Array=[]
var window_states:Dictionary={}
var lit_window_count:=0
var decks:Dictionary={}
var footings:Dictionary={}
var gardens:Dictionary={}
var garden_count:=0
var fence_count:=0
const CITY_SURFACE=preload("res://scripts/city_surface.gdshader")
const GROUND=preload("res://scripts/planning_grid.gdshader")
const ACCESS=preload("res://scripts/lot_access.gd")
const NIGHT=preload("res://scripts/night_lights.gdshader")
const WALLS:=[Color("#d9cbb0"),Color("#d4d6d1"),Color("#bd9e84"),Color("#b1b9b7"),Color("#e1d6c4"),Color("#b7afa1")]
const ROOFS:=[Color("#8a5344"),Color("#555f63"),Color("#906e55"),Color("#68635b"),Color("#a06b55"),Color("#4e595a")]
const GLASS:=Color("#476a7c")
const DARK:=Color("#40515b")
const CONCRETE:=Color("#9b9c92")
const LAWN:=Color("#78945a")

func _add(key:String,color:Color,p:Vector3,size:Vector3,angle:float)->void:
	if minf(size.x,minf(size.y,size.z))<=0.015:return
	var chunk:=Vector3(floorf(p.x/500.0)*500+250,0,floorf(p.z/500.0)*500+250)
	var id:=key+color.to_html()+"@%d:%d"%[roundi(chunk.x),roundi(chunk.z)]
	if not batches.has(id):batches[id]={"color":color,"transforms":[],"chunk":chunk,"owners":[]}
	batches[id].transforms.append(Transform3D(Basis(Vector3.UP,angle).scaled_local(size),p-chunk))
	if key=="window":batches[id].owners.append(current_home)

func _part(z:Dictionary,deck:float,offset:Vector3,size:Vector3,color:Color,key:String="box",turn:float=0.0)->void:
	var ang:float=z.rotation
	var center:=Vector3(float(z.x),deck,float(z.z))
	var pos:=center+Basis(Vector3.UP,ang)*offset
	if color in [LAWN,CONCRETE,Color("#bcb9a9")] and offset.y<=0.15 and size.y<0.30:pos.y=terrain.surface_height_at(pos.x,pos.z)+size.y*0.5+0.05
	if key=="sphere" and offset.y<2.0:pos.y=terrain.surface_height_at(pos.x,pos.z)+size.y*0.48
	_add("window" if track_windows and not current_home.is_empty() and color==GLASS else key,color,pos,size,ang+turn)

func _deck(z:Dictionary)->float:
	# Level the actual building footprint rather than the highest corner of the
	# entire zoned parcel (which previously lifted houses above adjacent roads).
	var env:=ACCESS.envelope(z)
	var p:=Vector2(z.x,z.z)
	var size:Vector2=env.size
	var center:Vector2=env.center
	var high:float=-INF
	for i in range(5):
		for j in range(5):
			var q:=p+(center+Vector2((float(i)/4.0-0.5)*size.x,(float(j)/4.0-0.5)*size.y)).rotated(-float(z.rotation))
			high=maxf(high,terrain.surface_height_at(q.x,q.y))
	return high+0.065

func _foundation(z:Dictionary,deck:float,center:Vector2,w:float,d:float)->void:
	# Batched skirt segments reach the terrain at every sampled edge rather
	# than using a tall rectangular slab across the entire lot.
	var p:=Vector2(z.x,z.z)
	var chunk:=Vector3(floorf(p.x/500.0)*500+250,0,floorf(p.y/500.0)*500+250)
	var id:=Vector2i(int(chunk.x),int(chunk.z))
	if not footings.has(id):
		var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);footings[id]={"st":st,"chunk":chunk}
	var st:SurfaceTool=footings[id].st
	var half:=Vector2(w,d)*0.5
	var corners:=[center+Vector2(-half.x,-half.y),center+Vector2(half.x,-half.y),center+Vector2(half.x,half.y),center+Vector2(-half.x,half.y)]
	for side in range(4):
		var a:Vector2=corners[side];var b:Vector2=corners[(side+1)%4]
		var steps:=maxi(1,ceili(a.distance_to(b)/2.5))
		for i in range(steps):
			var q:=p+a.lerp(b,float(i)/steps).rotated(-float(z.rotation))
			var r:=p+a.lerp(b,float(i+1)/steps).rotated(-float(z.rotation))
			var low_q:float=minf(deck-0.025,terrain.surface_height_at(q.x,q.y)-0.16)
			var low_r:float=minf(deck-0.025,terrain.surface_height_at(r.x,r.y)-0.16)
			var normal:=Vector3(r.y-q.y,0,q.x-r.x).normalized()
			for v in [Vector3(q.x,deck,q.y),Vector3(q.x,low_q,q.y),Vector3(r.x,deck,r.y),Vector3(r.x,deck,r.y),Vector3(q.x,low_q,q.y),Vector3(r.x,low_r,r.y)]:
				st.set_normal(normal);st.add_vertex(v-chunk)

func _block(z:Dictionary,deck:float,center:Vector2,w:float,d:float,h:float,wall:Color,base:float=0)->void:
	if base==0.0:_foundation(z,deck,center,w,d)
	_part(z,deck,Vector3(center.x,base+h*0.5,center.y),Vector3(w,h,d),wall)
	# Slightly darker plinth and parapet add readable massing at city-scale zoom.
	_part(z,deck,Vector3(center.x,base+0.09,center.y),Vector3(w+0.08,0.18,d+0.08),Color("#888982"))
	_part(z,deck,Vector3(center.x,base+h+0.15,center.y),Vector3(w+0.22,0.3,d+0.22),Color("#747f80"))

func _windows(z:Dictionary,deck:float,c:Vector2,w:float,d:float,h:float,base:float=0.0,residential:bool=true)->void:
	var floors:=clampi(floori(h/3.15),1,15)
	var glass:=Color("#544b40") if bool(z.get("abandoned",false)) else GLASS
	var nx:=clampi(floori(w/3.0),1,7)
	var nz:=clampi(floori(d/3.3),1,6)
	for f in range(floors):
		var y:=base+minf(h-0.70,float(f)*3.1+1.7)
		for side in [-1.0,1.0]:
			for i in range(nx):
				var x:=c.x-w*0.5+w*(float(i)+0.5)/nx
				_part(z,deck,Vector3(x,y,c.y+side*(d*0.5+0.035)),Vector3(minf(1.65,w/nx*0.67),1.25 if residential else 1.8,0.10),glass,"detail")
				if residential and (i+int(z.variant))%2==0:
					_part(z,deck,Vector3(x,y-0.73,c.y+side*(d*0.5+0.13)),Vector3(minf(1.90,w/nx*0.76),0.16,0.30),Color("#c4c6bb"),"detail")
				if residential and side>0 and f>0 and (i+f+int(z.variant))%3==0:
					_part(z,deck,Vector3(x,y-0.83,c.y+d*0.5+0.52),Vector3(minf(2.3,w/nx*0.82),0.18,1.1),CONCRETE,"detail")
					_part(z,deck,Vector3(x,y-0.33,c.y+d*0.5+1.02),Vector3(minf(2.3,w/nx*0.82),0.72,0.1),Color("#889da4"),"detail")
			for i in range(nz):
				var zz:=c.y-d*0.5+d*(float(i)+0.5)/nz
				_part(z,deck,Vector3(c.x+side*(w*0.5+0.035),y,zz),Vector3(0.10,1.20 if residential else 1.8,minf(1.6,d/nz*0.7)),glass,"detail")

func _entry(z:Dictionary,deck:float,w:float,d:float,center:Vector2=Vector2.ZERO)->void:
	var front:float= center.y+d*0.5
	_part(z,deck,Vector3(center.x,1.12,front+0.06),Vector3(minf(1.8,w*0.28),2.24,0.14),DARK)
	_part(z,deck,Vector3(center.x,0.1,front+0.7),Vector3(minf(2.8,w*0.4),0.2,1.4),CONCRETE)
	

func _shrub(z:Dictionary,deck:float,x:float,zz:float,s:float)->void:
	_part(z,deck,Vector3(x,0.66*s,zz),Vector3(1.3*s,1.25*s,1.3*s),Color("#527745"),"sphere")

func _house(z:Dictionary,deck:float)->void:
	var v:int=z.variant
	var pw:float=z.width;var pd:float=z.depth
	var w:=minf(pw*0.74,21.0);var d:=ACCESS.building_depth(z,minf(pd*0.68,15.5))
	var center:=Vector2(0,ACCESS.building_center(z,d))
	var h:=3.6+float(v%3)*2.65+float(int(z.get("level",1))-1)*0.65
	var wall:Color=WALLS[v]
	if bool(z.get("abandoned",false)):wall=wall.darkened(0.44)
	_block(z,deck,center,w,d,h,wall)
	_windows(z,deck,center,w,d,h)
	if v in [0,1,2,4]:
		var roof_height:=minf(3.3,w*0.28+0.5)
		_part(z,deck,Vector3(center.x,h-0.04,center.y),Vector3(w+0.95,0.17,d+0.9),ROOFS[v].darkened(0.16))
		_part(z,deck,Vector3(center.x,h+roof_height*0.5,center.y),Vector3(w+0.9,roof_height,d+0.9),ROOFS[v],"roof")
		_part(z,deck,Vector3(w*0.24,h+roof_height*0.66,center.y-d*0.2),Vector3(0.8,2.4,0.8),Color("#936c59"))
	else:
		# Modern split-level home: a taller wing and flat overhanging roof.
		var wing_w:=w*0.52
		_block(z,deck,Vector2(-w*0.24,center.y-d*0.08),wing_w,d*0.80,2.8,wall.lightened(0.09),h)
		_part(z,deck,Vector3(0,h+0.22,center.y),Vector3(w+0.65,0.44,d+0.65),ROOFS[v])
	_entry(z,deck,w,d,center)
	# A recessed-looking covered entrance and a porch support give houses depth.
	var entrance_z:float=center.y+d*0.5
	if pd*0.46>entrance_z+1.3:
		_part(z,deck,Vector3(0,2.57,entrance_z+0.65),Vector3(minf(3.2,w*0.40),0.22,1.7),ROOFS[v])
		for side in [-1.0,1.0]:
			_part(z,deck,Vector3(side*minf(1.33,w*0.16),1.25,entrance_z+1.22),Vector3(0.18,2.5,0.18),Color("#d5d3c7"),"detail")
	# Roof trim and contrasting door canopy make the silhouette readable.
	_part(z,deck,Vector3(0,2.45,entrance_z+0.35),Vector3(minf(2.6,w*0.35),0.18,0.85),ROOFS[v].darkened(0.12))
	if v in [0,1,2,4]:
		var rh:=minf(3.3,w*0.28+0.5)
		_part(z,deck,Vector3(0,h+rh-0.04,center.y),Vector3(0.25,0.22,d+1.04),ROOFS[v].darkened(0.18),"detail")

func _low_shop(z:Dictionary,deck:float)->void:
	var v:int=z.variant
	var pw:float=z.width;var pd:float=z.depth
	var w:=pw*0.81;var d:=ACCESS.building_depth(z,pd*0.62)
	var c:=Vector2(0,ACCESS.building_center(z,d));var h:=4.5+float(v%3)*2.6
	_block(z,deck,c,w,d,h,WALLS[(v+2)%6])
	_windows(z,deck,c,w,d,h,0,false)
	var front:=c.y+d*0.5
	for side in [-1.0,1.0]:
		_part(z,deck,Vector3(side*(w*0.5-0.3),h*0.5,front+0.1),Vector3(0.48,h,0.45),Color("#b6b8a9"),"detail")
	_part(z,deck,Vector3(0,1.65,front+0.07),Vector3(w*0.89,2.9,0.16),GLASS)
	var bays:=clampi(int(w/3),2,9)
	for i in range(bays+1):
		_part(z,deck,Vector3(-w*0.45+w*0.9*i/bays,1.64,front+0.17),Vector3(0.16,3.0,0.15),Color("#c8c8b8"))
	_part(z,deck,Vector3(0,3.5,front+0.55),Vector3(w*0.97,0.4,1.25),ROOFS[v])
	_part(z,deck,Vector3(0,3.93,front+0.09),Vector3(w*0.58,0.45,0.14),Color("#bdad85") if v%2==0 else Color("#668b95"))
	_part(z,deck,Vector3(0,h+0.65,c.y-d*0.2),Vector3(w*0.24,1.1,d*0.30),Color("#939a97"))
func _tower(z:Dictionary,deck:float,residential:bool)->void:
	var v:int=z.variant;var pw:float=z.width;var pd:float=z.depth
	var w:=pw*0.72;var d:=ACCESS.building_depth(z,pd*0.66)/1.12
	var c:=Vector2(0,ACCESS.building_center(z,d*1.12))
	var base:=3.4 if residential else 4.8
	var floors:=clampi(roundi((pw*pd)/180.0)+v+3,5,14)
	var h:=float(floors+int(z.get("level",1))-1)*3.2
	var wall:Color=WALLS[v] if residential else Color("#93aab1").lerp(Color("#708b9a"),float(v)*0.14)
	if str(z.kind)=="office":wall=Color("#b0c7d0").lerp(Color("#577f91"),float(v)*0.15)
	if bool(z.get("abandoned",false)):wall=wall.darkened(0.42)
	_block(z,deck,c,w*1.15,d*1.12,base,Color("#a4a5a0"))
	_windows(z,deck,c,w*1.15,d*1.12,base,0,false)
	_block(z,deck,c,w,d,h,wall,base)
	_windows(z,deck,c,w,d,h,base,residential)
	if v%2==0:
		# A contrasting service core creates different silhouettes across blocks.
		var core_w:=w*0.25
		_block(z,deck,Vector2(-w*0.38,c.y-d*0.08),core_w,d*0.85,h+2.5,Color("#8a989b"),base)
	else:
		_part(z,deck,Vector3(0,base+h+1.1,c.y-d*0.15),Vector3(w*0.53,2.1,d*0.43),Color("#9baba9"))
	for side in [-1.0,1.0]:
		_part(z,deck,Vector3(side*w*0.36,base+h+0.55,c.y+d*0.27),Vector3(w*0.16,0.9,d*0.23),Color("#687d82"))
		if not residential:
			_part(z,deck,Vector3(side*w*0.35,base+h*0.5,c.y+d*0.5+0.07),Vector3(0.20,h,0.22),Color("#d0d4ce"))
		_shrub(z,deck,side*pw*0.36,-pd*0.40,1.0)
	# Rooftop mechanical units and facade fins improve depth at street level.
	for x in [-0.27,0.27]:
		_part(z,deck,Vector3(w*x,base+h+0.65,c.y-d*0.16),Vector3(2.5,1.05,2.0),Color("#a8afb0"),"detail")
		_part(z,deck,Vector3(w*x,base+h+1.21,c.y-d*0.16),Vector3(2.1,0.12,1.65),Color("#525c60"),"detail")
	_entry(z,deck,w*1.15,d*1.12,c)

func _industry(z:Dictionary,deck:float)->void:
	var w:float=float(z.width)*0.80;var d:float=ACCESS.building_depth(z,float(z.depth)*0.62)
	var c:=Vector2(0,ACCESS.building_center(z,d))
	var sector:=str(z.get("sector","auto"))
	var h:=6.5+float(int(z.variant)%3)*1.6
	var wall:Color={"farming":Color("#c0ae88"),"forestry":Color("#9b8765"),"mining":Color("#a49a8b"),"warehouse":Color("#a9b6bc"),"manufacturing":Color("#b0afa7")}.get(sector,Color("#a9aaa1"))
	if sector=="warehouse":h=7.5
	elif sector in ["farming","forestry","mining"]:h=5.2
	_block(z,deck,c,w,d,h,wall)
	_part(z,deck,Vector3(0,h+0.85,c.y),Vector3(w+0.45,1.7,d+0.4),Color("#777d81"),"roof")
	for i in range(maxi(2,int(w/5))):
		var x:float=-w*0.44+w*(float(i)+0.5)/maxi(2,int(w/5))
		_part(z,deck,Vector3(x,1.7,c.y+d*0.5+0.06),Vector3(2.6,3.3,0.16),Color("#57646a"))
		_part(z,deck,Vector3(x,h-1.3,c.y+d*0.5+0.04),Vector3(2.2,0.9,0.1),GLASS)
	if sector in ["auto","manufacturing"]:
		_part(z,deck,Vector3(w*0.33,h+2.7,c.y-d*0.25),Vector3(1.35,5.4,1.35),Color("#8c7468"))
	elif sector=="warehouse":
		for i in range(3):_part(z,deck,Vector3(w*(float(i)-1.0)*0.28,h+1.0,c.y),Vector3(maxf(1.0,w*0.20),0.6,d*0.55),Color("#648296"),"detail")
	else:
		# Small sector-specific equipment on the industrial roof: silos, timber
		# handling machinery and mineral hoppers (not copied assets).
		var color:Color={"farming":Color("#c9c2a0"),"forestry":Color("#917452"),"mining":Color("#75828b")}[sector]
		for i in range(2):
			_part(z,deck,Vector3(w*(float(i)-0.5)*0.35,h+2.0,c.y-d*0.20),Vector3(maxf(1.0,w*0.22),3.0,maxf(1.0,d*0.30)),color,"detail")
	_part(z,deck,Vector3(-w*0.30,h+0.75,c.y-d*0.2),Vector3(3.2,1.3,2.8),Color("#8f9899"))

func _site(z:Dictionary,deck:float,stage:int)->void:
	var w:float=z.width;var d:float=z.depth
	var env:=ACCESS.envelope(z)
	var bsize:Vector2=env.size;var c:Vector2=env.center
	var bw:=bsize.x;var bd:=bsize.y;var cz:=c.y
	_foundation(z,deck,c,bw,bd)
	_part(z,deck,Vector3(0,0.025,cz),Vector3(bw,0.05,bd),Color("#a58e70"))
	if stage==0:return # Reserved site, no completed building.
	for x in [-0.38,0.38]:
		_part(z,deck,Vector3(w*x,2.4,d*0.36),Vector3(0.13,4.8,0.13),Color("#9a927b"))
		_part(z,deck,Vector3(w*x,4.8,d*0.36),Vector3(0.9,0.25,0.7),Color("#ffd49a"),"site_lamp")
	_part(z,deck,Vector3(0,0.17,cz),Vector3(bw,0.34,bd),Color("#a6a69e"))
	for side in [-1.0,1.0]:
		_part(z,deck,Vector3(side*w*0.43,0.75,0),Vector3(0.13,1.5,d*0.88),Color("#bba16c"))
		_part(z,deck,Vector3(0,0.75,side*d*0.44),Vector3(w*0.86,1.5,0.13),Color("#bba16c"))
	var target_h:=5.0+float(int(z.variant)%3)*2.0 if not str(z.kind).ends_with("high") else 20.0+float(z.variant)*3
	var h:=target_h*0.58 if stage==2 else target_h*0.90
	if stage>=2:
		var floors:=clampi(int(h/3.1),1,12)
		for f in range(floors+1):
			_part(z,deck,Vector3(0,0.34+f*3.1,cz),Vector3(bw,0.23,bd),CONCRETE)
		for x in [-0.43,0.0,0.43]:
			for zz in [-0.43,0.43]:
				_part(z,deck,Vector3(bw*x,h*0.5+0.34,cz+bd*zz),Vector3(0.42,h,0.42),Color("#939a96"))
		if stage==3:
			_part(z,deck,Vector3(0,h*0.37,cz),Vector3(bw*0.96,h*0.73,bd*0.95),WALLS[int(z.variant)])
			_windows(z,deck,Vector2(0,cz),bw*0.96,bd*0.95,h*0.73)
	# Yellow tower crane on larger construction sites; compact scaffolding on small sites.
	var mast:=maxf(7.0,h+4.0)
	var mx:float=-w*0.38;var mz:float=-d*0.30
	_part(z,deck,Vector3(mx,mast*0.5,mz),Vector3(0.50,mast,0.5),Color("#d1a443"))
	_part(z,deck,Vector3(mx+w*0.27,mast,mz),Vector3(w*0.82,0.36,0.42),Color("#d1a443"))
	_part(z,deck,Vector3(mx+w*0.60,mast*0.75,mz),Vector3(0.08,mast*0.5,0.08),DARK)
	_part(z,deck,Vector3(w*0.25,0.48,d*0.25),Vector3(2.1,0.96,2.0),Color("#bd8c45"))
	# Construction materials, temporary site hut and crane counterweight.
	for i in range(3):
		_part(z,deck,Vector3(w*0.30,0.22+float(i)*0.23,-d*0.32),Vector3(minf(w*0.17,2.1),0.21,2.0),Color("#b8a68b"),"detail")
	_part(z,deck,Vector3(mx-w*0.10,mast-0.28,mz),Vector3(minf(w*0.15,2.4),0.75,0.82),Color("#8a8981"),"detail")
	if w>=20 and d>=20:
		_part(z,deck,Vector3(w*0.31,1.1,d*0.29),Vector3(2.4,2.2,3.6),Color("#9daeb1"))
		_part(z,deck,Vector3(w*0.31,2.25,d*0.29),Vector3(2.55,0.19,3.75),Color("#687d84"))
		_part(z,deck,Vector3(w*0.31,1.37,d*0.29+1.83),Vector3(1.3,0.83,0.08),GLASS,"detail")


func _ground_triangle(st:SurfaceTool,chunk:Vector3,a:Vector2,b:Vector2,c:Vector2,color:Color,lift:float,depth:int=0)->void:
	# Split long triangles so sloping ground never cuts through a flat yard.
	if depth<6 and maxf(a.distance_to(b),maxf(b.distance_to(c),c.distance_to(a)))>7.0:
		var ab:Vector2=(a+b)*0.5;var bc:Vector2=(b+c)*0.5;var ca:Vector2=(c+a)*0.5
		_ground_triangle(st,chunk,a,ab,ca,color,lift,depth+1)
		_ground_triangle(st,chunk,ab,b,bc,color,lift,depth+1)
		_ground_triangle(st,chunk,ca,bc,c,color,lift,depth+1)
		_ground_triangle(st,chunk,ab,bc,ca,color,lift,depth+1)
		return
	for p in [a,b,c]:
		st.set_normal(Vector3.UP);st.set_color(color)
		st.add_vertex(Vector3(p.x,terrain.surface_height_at(p.x,p.y)+lift,p.y)-chunk)

func _garden_surface(st:SurfaceTool,chunk:Vector3,polygon:PackedVector2Array,color:Color,lift:float)->void:
	var triangles:=Geometry2D.triangulate_polygon(polygon)
	for i in range(0,triangles.size(),3):
		_ground_triangle(st,chunk,polygon[triangles[i]],polygon[triangles[i+1]],polygon[triangles[i+2]],color,lift)

func _fence_rail(a:Vector2,b:Vector2,height:float,color:Color)->void:
	var n:int=maxi(1,ceili(a.distance_to(b)/3.0))
	for i in range(n):
		var q:=a.lerp(b,float(i)/n);var r:=a.lerp(b,float(i+1)/n)
		var mid:Vector2=(q+r)*0.5;var dir:Vector2=(r-q).normalized()
		var y0:float=terrain.surface_height_at(q.x,q.y);var y1:float=terrain.surface_height_at(r.x,r.y)
		_add("detail",color,Vector3(q.x,y0+height*0.5,q.y),Vector3(0.14,height,0.14),0.0)
		# Short terrain-following rail sections avoid floating retaining walls.
		_add("detail",color,Vector3(mid.x,(y0+y1)*0.5+height*0.66,mid.y),Vector3(0.14,0.22+absf(y1-y0)*0.7,q.distance_to(r)+0.06),atan2(dir.x,dir.y))
		fence_count+=1

func _garden_tree(p:Vector2,scale:float,variant:int)->void:
	var y:float=terrain.surface_height_at(p.x,p.y)
	_add("detail",Color("#77674e"),Vector3(p.x,y+scale*0.72,p.y),Vector3(0.25*scale,1.5*scale,0.25*scale),0)
	var palette:=[Color("#42693c"),Color("#537849"),Color("#67874e")]
	for i in range(3):
		var angle:=float(i)*TAU/3.0+variant
		var q:=p+Vector2(cos(angle),sin(angle))*scale*0.36
		_add("sphere",palette[(variant+i)%3],Vector3(q.x,y+scale*(1.50+0.15*i),q.y),Vector3(scale*1.35,scale*1.55,scale*1.35),angle)

func _landscape(source:Dictionary,z:Dictionary,deck:float,stage:int)->void:
	var polygon:=ACCESS.polygon(source)
	if polygon.size()<4:return
	var origin:=Vector2(z.x,z.z)
	var chunk:=Vector3(floorf(origin.x/500.0)*500+250,0,floorf(origin.y/500.0)*500+250)
	var key:=Vector2i(int(chunk.x),int(chunk.z))
	if not gardens.has(key):
		var tool:=SurfaceTool.new();tool.begin(Mesh.PRIMITIVE_TRIANGLES);gardens[key]={"st":tool,"chunk":chunk}
	var st:SurfaceTool=gardens[key].st
	var variant:=int(z.variant)
	var lawn:=Color("#78945a").lerp(Color("#809b60"),float(variant)/5.0)
	if stage<4:lawn=Color("#aa9a79") if stage>0 else Color("#8c986b")
	if bool(z.get("abandoned",false)):lawn=Color("#89906a")
	_garden_surface(st,chunk,polygon,lawn,0.035)
	garden_count+=1
	var env:=ACCESS.envelope(z);var bc:Vector2=env.center;var half:Vector2=env.size*0.5
	# Low-cost contact shadow hugs the actual terrain, while the lawn remains lit.
	var shade:=PackedVector2Array()
	for v in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		var q:Vector2=origin+(bc+v*(half+Vector2(0.45,0.48))).rotated(-float(z.rotation))
		if not Geometry2D.is_point_in_polygon(q,polygon):shade.clear();break
		shade.append(q)
	if shade.size()==4:_garden_surface(st,chunk,shade,lawn.darkened(0.25),0.07)
	if stage!=4 or z.kind!="res_low":return
	# Private property boundaries follow the exact road-relative polygon.
	# Leave the whole street-facing edge open for entrances and parking.
	var front_count:=int(source.get("front_count",2))
	var border:=Color("#938a72") if variant%2==0 else Color("#596e4a")
	for i in range(front_count-1,polygon.size()):
		var a:=polygon[i].lerp(origin,0.018);var b:=polygon[(i+1)%polygon.size()].lerp(origin,0.018)
		_fence_rail(a,b,0.88 if variant%2==0 else 0.67,border)
	# Select actual open space in the garden; never place trees inside the house,
	# on the street, or in the entrance apron.
	for side in [-1.0,1.0]:
		var q:=origin+Vector2(side*float(z.width)*0.39,-float(z.depth)*0.36).rotated(-float(z.rotation))
		var local:Vector2=(q-origin).rotated(float(z.rotation))-bc
		if Geometry2D.is_point_in_polygon(q,polygon) and (absf(local.x)>half.x+1.25 or absf(local.y)>half.y+1.25):
			_garden_tree(q,1.55+0.17*variant,variant)
	# Small clipped shrubs flank the front entrance without obscuring the door.
	for side in [-1.0,1.0]:
		var q:=origin+Vector2(side*minf(half.x*0.78,3.7),bc.y+half.y+0.52).rotated(-float(z.rotation))
		if Geometry2D.is_point_in_polygon(q,polygon) and not ACCESS.has_parking(z):
			var y:float=terrain.surface_height_at(q.x,q.y)
			_add("sphere",Color("#587d46"),Vector3(q.x,y+0.48,q.y),Vector3(0.95,0.9,0.95),0)

func draw(parent:Node3D,plots:Dictionary,development,finished:bool=false)->void:
	batches.clear();footings.clear();gardens.clear();decks.clear();garden_count=0;fence_count=0;track_windows=finished
	if finished:
		window_batches.clear();window_states.clear();finished_kinds.clear();lit_window_count=0
		if window_material.shader==null:
			window_material.shader=NIGHT;window_material.set_shader_parameter("off_color",GLASS)
	for id in plots:
		var source:Dictionary=plots[id]
		var z:=ACCESS.geometry(source)
		current_home=str(id) if finished else ""
		if finished:finished_kinds[str(id)]=str(z.kind)
		var deck:=_deck(z)
		decks[id]=deck
		var stage:int=development.stage(z)
		_landscape(source,z,deck,stage)
		if stage<4:_site(z,deck,stage)
		else:
			match str(z.kind):
				"res_low":_house(z,deck)
				"com_low":_low_shop(z,deck)
				"res_high":_tower(z,deck,true)
				"com_high","office":_tower(z,deck,false)
				"ind_low":_industry(z,deck)
			if bool(z.get("abandoned",false)):
				var w:float=float(z.width);var d:float=float(z.depth)
				# Boarded entrance, weeds and visibly disused frontage.
				_part(z,deck,Vector3(0,1.05,d*0.31),Vector3(2.6,2.1,0.23),Color("#8a7458"))
				for side in [-1.0,1.0]:
					for i in range(3):_shrub(z,deck,side*(w*0.33+0.25),d*(float(i)*0.24-0.25),0.75)
	for garden in gardens.values():
		var node:=MeshInstance3D.new();node.mesh=garden.st.commit();node.position=garden.chunk
		var mat:=ShaderMaterial.new();mat.shader=GROUND
		node.material_override=mat;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(node)
	for f in footings.values():
		var node:=MeshInstance3D.new();node.mesh=f.st.commit();node.position=f.chunk
		var mat:=StandardMaterial3D.new();mat.albedo_color=Color("#85877b");mat.roughness=0.95;mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		node.material_override=mat;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;parent.add_child(node)
	# Shared meshes + material batches, not individual nodes for every window.
	for id in batches:
		var b:Dictionary=batches[id]
		var mesh:Mesh
		if id.begins_with("roof"):
			var roof:=PrismMesh.new();roof.size=Vector3.ONE;mesh=roof
		elif id.begins_with("sphere"):
			var ball:=SphereMesh.new();ball.radius=0.5;ball.height=1.0;ball.radial_segments=7;ball.rings=4;mesh=ball
		else:
			var box:=BoxMesh.new();box.size=Vector3.ONE;mesh=box
		var material:=StandardMaterial3D.new();material.albedo_color=b.color;material.roughness=0.91
		var windows:bool=id.begins_with("window")
		var selected:Material=window_material if windows else (site_light_material if id.begins_with("site_lamp") else material)
		if id.begins_with("roof") or (id.begins_with("box") and b.color in WALLS):
			var textured:=ShaderMaterial.new();textured.shader=CITY_SURFACE
			textured.set_shader_parameter("tint",b.color)
			textured.set_shader_parameter("grain_strength",0.14 if id.begins_with("roof") else 0.07)
			textured.set_shader_parameter("grain_scale",2.8 if id.begins_with("roof") else 5.0)
			selected=textured
		mesh.surface_set_material(0,selected)
		var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_custom_data=windows;mm.mesh=mesh;mm.instance_count=b.transforms.size()
		for i in range(b.transforms.size()):
			mm.set_instance_transform(i,b.transforms[i])
			if windows:mm.set_instance_custom_data(i,Color(0,0,0,1))
		var instance:=MultiMeshInstance3D.new();instance.multimesh=mm;instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.position=b.chunk
		if finished and (id.begins_with("roof") or id.begins_with("sphere") or (id.begins_with("box") and b.color in WALLS)):
			instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if id.begins_with("detail") or id.begins_with("sphere") or windows:
			instance.visibility_range_end=1550.0
			instance.visibility_range_end_margin=100.0
		parent.add_child(instance)
		if windows:window_batches.append({"mm":mm,"owners":b.owners,"active":[]})

func update_windows(demography,night:float,utilities=null,refresh_state:bool=true)->void:
	site_light_material.albedo_color=Color("#a4a7a0").lerp(Color("#ffd49a"),night)
	site_light_material.emission_enabled=true;site_light_material.emission=Color("#ffd49a");site_light_material.emission_energy_multiplier=night*3.0
	if window_material.shader==null:return
	window_material.set_shader_parameter("night",night)
	if not refresh_state:return
	var state:Dictionary={}
	for id in demography.homes:
		var home:Dictionary=demography.homes[id]
		var count:int=int(demography.resident_count.get(id,0))
		if count>0 and bool(home.service[2]):
			state[id]=clampf(float(count)/maxi(1,int(home.capacity))*0.65,0.025,0.65)
	if utilities!=null:
		var staff:Dictionary={}
		for family in demography.households.values():
			for person in family.members:
				var job:String=str(person.get("job",""))
				if not job.is_empty():staff[job]=int(staff.get(job,0))+1
		for id in finished_kinds:
			if not str(finished_kinds[id]).begins_with("res") and bool(utilities.zone_service.get(id,[false,false,false])[2]):
				var workers:int=staff.get(id,0)
				var cap:int=demography.workplaces.get(id,{}).get("capacity",1)
				var hours_factor:=0.15 if demography.hour<6.0 or demography.hour>22.0 else 0.65 if str(finished_kinds[id])=="office" and demography.hour>18.0 else 1.0
				state[id]=clampf(float(workers)/maxi(1,cap)*0.45*hours_factor,0,0.45)
	if state==window_states:return
	window_states=state;lit_window_count=0
	var seen:Dictionary={}
	for batch in window_batches:
		var mm:MultiMesh=batch.mm
		for i in range(batch.owners.size()):
			var id:String=batch.owners[i]
			var ordinal:int=int(seen.get(id,0));seen[id]=ordinal+1
			var fraction:float=float(state.get(id,0.0))
			var active:=fraction>0.0 and (ordinal==0 or float(posmod(hash(id)*17+ordinal*479,1000))/1000.0<fraction)
			if active:lit_window_count+=1
			if i>=batch.active.size():batch.active.append(active);mm.set_instance_custom_data(i,Color(1 if active else 0,0,0,1))
			elif bool(batch.active[i])!=active:batch.active[i]=active;mm.set_instance_custom_data(i,Color(1 if active else 0,0,0,1))
