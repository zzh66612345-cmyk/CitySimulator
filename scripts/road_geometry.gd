extends RefCounted
## Path utilities shared by validation, rendering, snapping and saves.
static func points(road:Dictionary)->Array[Vector2]:
	var result:Array[Vector2]=[]
	for p in road.get("path",[road.a,road.b]):
		result.append(Vector2(float(p[0]),float(p[1])))
	return result

static func length(path:Array[Vector2])->float:
	var result:=0.0
	for i in range(path.size()-1):result+=path[i].distance_to(path[i+1])
	return result

static func distance(p:Vector2,path:Array[Vector2])->float:
	var best:=INF
	for i in range(path.size()-1):
		best=minf(best,p.distance_to(Geometry2D.get_closest_point_to_segment(p,path[i],path[i+1])))
	return best

static func quadratic(a:Vector2,control:Vector2,b:Vector2)->Array[Vector2]:
	var result:Array[Vector2]=[]
	var count:=clampi(ceili((a.distance_to(control)+control.distance_to(b))/5.0),12,320)
	for i in range(count+1):
		var t:=float(i)/count
		var p:=a.lerp(control,t).lerp(control.lerp(b,t),t)
		if result.is_empty() or p.distance_to(result[-1])>0.05:result.append(p)
	return result

static func densify(path:Array[Vector2],spacing:float=6.0)->Array[Vector2]:
	var result:Array[Vector2]=[]
	for i in range(path.size()-1):
		var count:=maxi(1,ceili(path[i].distance_to(path[i+1])/spacing))
		for j in range(count):result.append(path[i].lerp(path[i+1],float(j)/count))
	result.append(path[-1])
	return result

# Arc-length position of a point projected onto the road centerline.
static func station(p:Vector2,path:Array[Vector2])->Dictionary:
	var best:=INF;var along:=0.0;var total:=0.0;var nearest:=p;var direction:=Vector2.DOWN
	for i in range(path.size()-1):
		var a:=path[i];var b:=path[i+1];var l:=a.distance_to(b)
		if l<0.001:continue
		var q:=Geometry2D.get_closest_point_to_segment(p,a,b)
		if p.distance_squared_to(q)<best:
			best=p.distance_squared_to(q);along=total+a.distance_to(q);nearest=q;direction=(b-a)/l
		total+=l
	return {"along":along,"length":total,"point":nearest,"direction":direction,"distance":sqrt(best)}

# Offset-arm outline with tangent corner fillets. Shared by every junction type.
static func junction_outline(center:Vector2,arms:Array,reach:float,asphalt:bool)->PackedVector2Array:
	var sorted:=arms.duplicate()
	sorted.sort_custom(func(a,b):return Vector2(a.dir).angle()<Vector2(b.dir).angle())
	var polygon:=PackedVector2Array()
	for i in range(sorted.size()):
		var a:Dictionary=sorted[i];var b:Dictionary=sorted[(i+1)%sorted.size()]
		var da:Vector2=a.dir;var db:Vector2=b.dir
		var na:=Vector2(-da.y,da.x);var nb:=Vector2(-db.y,db.x)
		var ha:=float(a.width)*0.5-(1.2 if a.highway else 1.65) if asphalt else float(a.width)*0.5
		var hb:=float(b.width)*0.5-(1.2 if b.highway else 1.65) if asphalt else float(b.width)*0.5
		var begin:=center+da*reach-na*ha
		var finish:=center+da*reach+na*ha
		var next:=center+db*reach-nb*hb
		polygon.append(begin);polygon.append(finish)
		var hit=Geometry2D.line_intersects_line(finish,da,next,db)
		if hit is Vector2 and Vector2(hit).distance_to(center)<reach*1.5 and (Vector2(hit)-finish).dot(da)<0.01 and (Vector2(hit)-next).dot(db)<0.01:
			var corner:Vector2=hit
			var radius:=minf(2.8,minf(finish.distance_to(corner),next.distance_to(corner))*0.6)
			var x:=corner+(finish-corner).normalized()*radius
			var y:=corner+(next-corner).normalized()*radius
			polygon.append(x)
			for j in range(1,6):
				var t:=float(j)/5.0
				polygon.append(x.lerp(corner,t).lerp(corner.lerp(y,t),t))
	# Eliminate consecutive duplicate vertices; very acute angles fall back to
	# a safe convex join rather than emitting a self-intersecting road mesh.
	var clean:=PackedVector2Array()
	for p in polygon:
		if clean.is_empty() or clean[-1].distance_to(p)>0.02:clean.append(p)
	if clean.size()>2 and clean[0].distance_to(clean[-1])<0.02:clean.remove_at(clean.size()-1)
	if Geometry2D.triangulate_polygon(clean).is_empty():
		clean=Geometry2D.convex_hull(polygon)
		if clean.size()>1:clean.remove_at(clean.size()-1)
	return clean
