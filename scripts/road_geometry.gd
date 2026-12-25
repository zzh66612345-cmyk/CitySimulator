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
	var count:=clampi(ceili((a.distance_to(control)+control.distance_to(b))/12.0),8,160)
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
