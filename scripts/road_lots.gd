extends RefCounted
## Original, road-relative zoning guides. Only drawn while road construction is selected.
const GEO=preload("res://scripts/road_geometry.gd")
const CELL:=10.0
const ROWS:=4
const BUCKET:=80.0
var terrain:Node3D
var road_segments:Dictionary={}
var occupied:Dictionary={}
var next_cell:=0
var lot_vertices:=PackedVector3Array()
var lot_uv:=PackedVector2Array()
var lot_indices:=PackedInt32Array()
var cell_count:=0
var cells:Array=[]
var lot_colors:=PackedColorArray()
var zone_colors:Dictionary={}

func _key(p:Vector2)->Vector2i:
	return Vector2i(floori(p.x/BUCKET),floori(p.y/BUCKET))

func prepare(roads:Array)->void:
	road_segments.clear()
	for i in range(roads.size()):
		var road:Dictionary=roads[i]
		if str(road.get("structure","surface"))!="surface":continue
		var path:=GEO.points(road)
		for j in range(path.size()-1):
			var a:=path[j];var b:=path[j+1]
			var bounds:=Rect2(a,Vector2.ZERO).expand(b).grow(float(road.width)*0.5+CELL*ROWS+9.0)
			var seg:={"a":a,"b":b,"r":float(road.width)*0.5,"id":i}
			var from:=_key(bounds.position);var to:=_key(bounds.end)
			for x in range(from.x,to.x+1):
				for y in range(from.y,to.y+1):
					var k:=Vector2i(x,y)
					if not road_segments.has(k):road_segments[k]=[]
					road_segments[k].append(seg)

func begin(reset_occupancy:bool=true)->void:
	if reset_occupancy:occupied.clear();next_cell=0
	lot_vertices.clear();lot_uv.clear();lot_indices.clear();lot_colors.clear();cells.clear();cell_count=0

static func _stations(path:Array[Vector2],cell_size:float)->Array[Vector2]:
	# Arc-length stations make consistent 10m frontage even on curved roads.
	var result:Array[Vector2]=[path[0]]
	var target:=cell_size;var travelled:=0.0
	for i in range(path.size()-1):
		var length:=path[i].distance_to(path[i+1])
		if length<0.001:continue
		while target<=travelled+length+0.0001:
			result.append(path[i].lerp(path[i+1],clampf((target-travelled)/length,0,1)))
			target+=cell_size
		travelled+=length
	if result[-1].distance_to(path[-1])>cell_size*0.55:result.append(path[-1])
	return result

static func _normal(path:Array[Vector2],i:int)->Vector2:
	var a:Vector2=(path[i]-path[i-1]).normalized() if i>0 else (path[1]-path[0]).normalized()
	var b:Vector2=(path[i+1]-path[i]).normalized() if i<path.size()-1 else a
	var normal:=Vector2(-a.y-b.y,a.x+b.x).normalized()
	return normal if normal.length_squared()>0.5 else Vector2(-a.y,a.x)

func add_path(path:Array[Vector2],width:float,own_id:int,buildings:Array,kind:String="road_small")->void:
	if path.size()<2 or kind.begins_with("highway"):return
	var cell_size:=8.0 if kind=="road_one" else (12.0 if kind=="road_wide" else 10.0)
	var row_count:=3 if kind=="road_one" else 4
	var stations:=_stations(path,cell_size)
	for i in range(stations.size()-1):
		var a:=stations[i];var b:=stations[i+1]
		var n1:=_normal(stations,i);var n2:=_normal(stations,i+1)
		for side in [-1.0,1.0]:
			for row in range(row_count):
				var start:float=float(side)*(width*0.5+0.65+cell_size*row)
				var end:float=start+float(side)*cell_size
				var c0:=a+n1*start;var c1:=b+n2*start
				var c2:=b+n2*end;var c3:=a+n1*end
				var center:Vector2=(c0+c1+c2+c3)*0.25
				var corners:=[c0,c1,c2,c3]
				if not _valid(center,corners,cell_size*(row+0.5)+0.65,own_id,buildings):continue
				if not _claim(corners):continue
				var id:="%d:%d:%d:%d"%[own_id,int(side),i,row]
				var direction:Vector2=(n1+n2).normalized()*-float(side)
				var cell:={"id":id,"road":own_id,"side":int(side),"row":row,"station":i,"center":center,"corners":[c0,c1,c2,c3],"size":cell_size,"rotation":atan2(direction.x,direction.y)}
				cells.append(cell)
				var color:Color=zone_colors.get(id,Color(0.81,0.92,0.79,0.0))
				_cell(c0,c1,c2,c3,center,color)

func _valid(center:Vector2,corners:Array,own_dist:float,own_id:int,buildings:Array)->bool:
	if absf(center.x)>2985 or absf(center.y)>2985:return false
	var h:float=terrain.surface_height_at(center.x,center.y)
	if h<terrain.WATER_LEVEL+1.0:return false
	for p in corners:
		if absf(p.x)>2990 or absf(p.y)>2990:return false
		var ch:float=terrain.surface_height_at(p.x,p.y)
		if ch<terrain.WATER_LEVEL+0.7 or absf(ch-h)>4.0:return false
	for seg in road_segments.get(_key(center),[]):
		if int(seg.id)==own_id:continue
		var dist:=center.distance_to(Geometry2D.get_closest_point_to_segment(center,seg.a,seg.b))-float(seg.r)
		if dist<5.7:return false
		for corner in corners:
			if Vector2(corner).distance_to(Geometry2D.get_closest_point_to_segment(corner,seg.a,seg.b))<float(seg.r)+0.2:return false
		if dist+0.1<own_dist:return false
	for b in buildings:
		if center.distance_to(Vector2(b.x,b.z))<float(b.radius)+4:return false
	return true

# Separating axis test: touching edges are permitted, positive overlap is not.
static func overlaps(a:Array,b:Array)->bool:
	for polygon in [a,b]:
		for i in range(polygon.size()):
			var e:Vector2=polygon[(i+1)%polygon.size()]-polygon[i]
			var axis:=Vector2(-e.y,e.x).normalized()
			if axis.length_squared()<0.01:continue
			var amin:=INF;var amax:=-INF;var bmin:=INF;var bmax:=-INF
			for p in a:amin=minf(amin,axis.dot(p));amax=maxf(amax,axis.dot(p))
			for p in b:bmin=minf(bmin,axis.dot(p));bmax=maxf(bmax,axis.dot(p))
			if minf(amax,bmax)-maxf(amin,bmin)<=0.08:return false
	return true

func _claim(corners:Array)->bool:
	# Reject collapsed or folded cells on the inner side of a tight curve.
	var sign_value:=0.0
	for i in range(4):
		var a:Vector2=corners[(i+1)%4]-corners[i]
		var b:Vector2=corners[(i+2)%4]-corners[(i+1)%4]
		var cross:=a.cross(b)
		if absf(cross)<0.15:return false
		if sign_value!=0.0 and signf(cross)!=sign_value:return false
		sign_value=signf(cross)
	var bounds:=Rect2(corners[0],Vector2.ZERO)
	for p in corners:bounds=bounds.expand(p)
	var low:=Vector2i(floori(bounds.position.x/20.0),floori(bounds.position.y/20.0));var high:=Vector2i(floori(bounds.end.x/20.0),floori(bounds.end.y/20.0))
	var checked:Dictionary={}
	for x in range(low.x,high.x+1):
		for y in range(low.y,high.y+1):
			for other in occupied.get(Vector2i(x,y),[]):
				if checked.has(other.id):continue
				checked[other.id]=true
				if overlaps(corners,other.corners):return false
	var entry:={"id":next_cell,"corners":corners};next_cell+=1
	for x in range(low.x,high.x+1):
		for y in range(low.y,high.y+1):
			var k:=Vector2i(x,y)
			if not occupied.has(k):occupied[k]=[]
			occupied[k].append(entry)
	return true

func _cell(a:Vector2,b:Vector2,c:Vector2,d:Vector2,center:Vector2,color:Color)->void:
	var base:=lot_vertices.size()
	var coords:=[a,b,c,d,center]
	for p in coords:
		lot_vertices.append(Vector3(p.x,terrain.surface_height_at(p.x,p.y)+0.32,p.y))
		lot_colors.append(color)
	lot_uv.append_array(PackedVector2Array([Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1),Vector2(0.5,0.5)]))
	lot_indices.append_array(PackedInt32Array([base,base+1,base+4,base+1,base+2,base+4,base+2,base+3,base+4,base+3,base,base+4]))
	cell_count+=1

func mesh()->ArrayMesh:
	if lot_indices.is_empty():return null
	var arr:=[];arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=lot_vertices;arr[Mesh.ARRAY_COLOR]=lot_colors;arr[Mesh.ARRAY_TEX_UV]=lot_uv;arr[Mesh.ARRAY_INDEX]=lot_indices
	var normals:=PackedVector3Array();normals.resize(lot_vertices.size());normals.fill(Vector3.UP)
	arr[Mesh.ARRAY_NORMAL]=normals
	var result:=ArrayMesh.new();result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return result
