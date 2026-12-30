extends RefCounted
## Persistent parcels and time-based construction. Zoning describes land, not buildings.
const MAX_ACTIVE:=10
const LOTS=preload("res://scripts/road_lots.gd")
const GEO=preload("res://scripts/road_geometry.gd")
var plots:Dictionary={}
var serial:=0
var queued:=0
var active:=0
var finished:=0
var render_changed:=false

func _key(road:int,side:int,station:int,row:int)->String:
	return "%d:%d:%d:%d"%[road,side,station,row]

func _cells(zones:Dictionary,road:int,side:int,station:int,cols:int,rows:int,kind:String,taken:Dictionary)->Array:
	var result:Array=[]
	var first:Dictionary=zones.get(_key(road,side,station,0),{})
	if first.is_empty():return result
	for col in range(cols):
		for row in range(rows):
			var id:=_key(road,side,station+col,row)
			var z:Dictionary=zones.get(id,{})
			if z.is_empty() or z.kind!=kind or taken.has(id) or absf(wrapf(float(z.rotation)-float(first.rotation),-PI,PI))>0.56:
				return []
			result.append(id)
	return result


# Form a parcel from the precise outside edges of its contiguous roadside cells.
# This is deliberately derived from station IDs, not from a world-axis rectangle.
static func parcel_geometry(plot:Dictionary,road:Dictionary,cached_stations:Array[Vector2]=[])->Dictionary:
	var first:=str(plot.cells[0]).split(":")
	if first.size()!=4:return {}
	var side:=float(first[1]);var start:=int(first[2]);var finish:=start;var last_row:=0
	for cell in plot.cells:
		var parts:=str(cell).split(":")
		finish=maxi(finish,int(parts[2]));last_row=maxi(last_row,int(parts[3]))
	var size:=float(plot.size)
	var stations:=cached_stations if not cached_stations.is_empty() else LOTS._stations(GEO.points(road),size)
	if start<0 or finish+1>=stations.size():return {}
	var front:Array[Vector2]=[];var rear:Array[Vector2]=[]
	var edge:=float(road.width)*0.5+0.65
	for i in range(start,finish+2):
		var n:=LOTS._normal(stations,i)*side
		front.append(stations[i]+n*edge)
		rear.append(stations[i]+n*(edge+size*(last_row+1)))
	var polygon:Array[Vector2]=front.duplicate()
	for i in range(rear.size()-1,-1,-1):polygon.append(rear[i])
	var middle:=Vector2.ZERO
	for v in polygon:middle+=v
	middle/=polygon.size()
	var along:Vector2=(front[-1]-front[0]).normalized()
	if along.length_squared()<0.5:return {}
	var face:=Vector2(-along.y,along.x)
	if face.dot((front[0]+front[-1]-rear[0]-rear[-1])*0.5)<0:face=-face
	var ang:=atan2(face.x,face.y)
	var local:=PackedVector2Array()
	for v in polygon:local.append((v-middle).rotated(ang))
	var bounds:=Rect2(local[0],Vector2.ZERO)
	for v in local:bounds=bounds.expand(v)
	# Fit a conservative rectangle within the tapered polygon. Leave clearance
	# for eaves; the remaining wedge-shaped area belongs to the garden.
	var best_area:=0.0;var best:=Rect2()
	var straight:=true
	for i in range(1,front.size()):
		if absf((front[i]-front[i-1]).normalized().cross(along))>0.002:straight=false;break
	if straight:
		best=Rect2(bounds.get_center()-bounds.size*0.48,bounds.size*0.96);best_area=best.get_area()
	for ix in ([] if straight else [-0.12,0.0,0.12]):
		for iz in [-0.15,0.0,0.15]:
			var c:=bounds.get_center()+bounds.size*Vector2(ix,iz)
			for dw in [0.96,0.86,0.74,0.62,0.50]:
				for dd in [0.96,0.86,0.74,0.62]:
					var dimensions:=Vector2(minf(bounds.size.x,float(plot.width))*dw,minf(bounds.size.y,float(plot.depth))*dd)
					var r:=Rect2(c-dimensions*0.5,dimensions)
					if r.get_area()<=best_area:continue
					var valid:=true
					for j in range(5):
						var t:=float(j)/4.0
						for q in [Vector2(lerpf(r.position.x,r.end.x,t),r.position.y),Vector2(lerpf(r.position.x,r.end.x,t),r.end.y),Vector2(r.position.x,lerpf(r.position.y,r.end.y,t)),Vector2(r.end.x,lerpf(r.position.y,r.end.y,t))]:
							if not Geometry2D.is_point_in_polygon(q,local):valid=false;break
						if not valid:break
					if valid:best=r;best_area=r.get_area()
	if best_area<12.0:return {}
	var center:=middle+best.get_center().rotated(-ang)
	var encoded:Array=[]
	for point in polygon:encoded.append([point.x,point.y])
	return {"shape":encoded,"front_count":front.size(),"fit":{"x":center.x,"z":center.y,"width":best.size.x,"depth":best.size.y,"rotation":ang}}

func _adapt_geometry(plot:Dictionary,roads:Array,cache:Dictionary={})->void:
	if plot.cells.is_empty():return
	var r:=int(plot.road)
	if r<0 or r>=roads.size():return
	# Existing IDs, simulation capacities and construction progress remain unchanged.
	var key:="%d:%.2f"%[r,float(plot.size)]
	if not cache.has(key):cache[key]=LOTS._stations(GEO.points(roads[r]),float(plot.size))
	var geometry:=parcel_geometry(plot,roads[r],cache[key])
	for k in geometry:plot[k]=geometry[k]

func reconcile(zones:Dictionary,roads:Array,legacy:bool=false,scope:Dictionary={})->void:
	# Keep completed and in-progress lots stable unless underlying cells are re-zoned.
	var taken:Dictionary={};var station_cache:Dictionary={}
	for id in plots.keys():
		var plot:Dictionary=plots[id]
		var valid:=int(plot.road)<roads.size() and int(plot.road)>=0
		for cell in plot.cells:
			if not zones.has(cell) or zones[cell].kind!=plot.kind or taken.has(cell):
				valid=false;break
		if not valid:plots.erase(id)
		else:
			for cell in plot.cells:taken[cell]=true
			if not plot.has("shape"):_adapt_geometry(plot,roads,station_cache)
	# Only actual road-frontage cells start a parcel; never create a landlocked house.
	var fronts:Array=[]
	for id in zones:
		var parts:=str(id).split(":")
		if parts.size()!=4 or int(parts[3])!=0:continue
		if not scope.is_empty() and not scope.has(parts[0]+":"+parts[1]):continue
		var road:=int(parts[0])
		if road<0 or road>=roads.size() or str(roads[road].kind).begins_with("highway"):continue
		fronts.append({"id":id,"road":road,"side":int(parts[1]),"station":int(parts[2])})
	fronts.sort_custom(func(a,b):return a.road<b.road if a.road!=b.road else (a.side<b.side if a.side!=b.side else a.station<b.station))
	for f in fronts:
		if taken.has(f.id):continue
		var z:Dictionary=zones[f.id]
		var kind:String=z.kind
		var rng:=RandomNumberGenerator.new();rng.seed=hash(f.id+kind)
		var high:=kind.ends_with("high") or kind in ["ind_low","office"]
		# Vary frontage and depth. Two cells minimum; high density needs a genuine plot.
		var want_width:=rng.randi_range(2,4) if high else rng.randi_range(1,3)
		var want_depth:=rng.randi_range(2,4) if high else rng.randi_range(2,4)
		var best:Array=[]
		var best_score:=-INF
		var cols:=0;var rows:=0
		for w in range(1,want_width+1):
			for d in range(1,want_depth+1):
				if w*d<(4 if high else 2) or (high and w<2):continue
				var cells:=_cells(zones,f.road,f.side,f.station,w,d,kind,taken)
				if cells.is_empty():continue
				var score:=float(w*d)-absf(w-want_width)*0.12-absf(d-want_depth)*0.10
				if score>best_score:best=cells;best_score=score;cols=w;rows=d
		if best.is_empty():continue
		var center:=Vector2.ZERO
		for cell in best:
			var c:Dictionary=zones[cell];center+=Vector2(c.x,c.z);taken[cell]=true
		center/=best.size()
		var size:float=z.size
		var variant:=rng.randi_range(0,5)
		var duration:=rng.randf_range(17.0,26.0) if not high else rng.randf_range(30.0,48.0)
		serial+=1
		plots[f.id]={"kind":kind,"road":f.road,"cells":best,"x":center.x,"z":center.y,"rotation":z.rotation,"width":cols*size,"depth":rows*size,"size":size,"variant":variant,"duration":duration,"progress":1.0 if legacy else 0.0,"started":legacy,"order":serial}
		_adapt_geometry(plots[f.id],roads,station_cache)
	_counts()

func stage(plot:Dictionary)->int:
	if not bool(plot.get("started",false)):return 0
	var p:float=plot.progress
	if p>=1:return 4
	if p>=0.68:return 3
	if p>=0.27:return 2
	return 1

func _counts()->void:
	queued=0;active=0;finished=0
	for plot in plots.values():
		match stage(plot):
			0:queued+=1
			4:finished+=1
			_:active+=1

func advance(seconds:float,allowed:Dictionary={})->bool:
	render_changed=false
	if seconds<=0:return false
	_counts()
	var completed:=false
	var waiting:Array=[]
	for id in plots:
		var plot:Dictionary=plots[id]
		var old:=stage(plot)
		if old==0:waiting.append(id)
		elif old<4:
			plot.progress=minf(1.0,float(plot.progress)+seconds/float(plot.duration))
			var next:=stage(plot)
			if next!=old:render_changed=true
			if next==4:completed=true;active-=1
	waiting.sort_custom(func(a,b):return int(plots[a].order)<int(plots[b].order))
	# Existing sites finish; new sites require actual demand. An empty filter is
	# used only by the explicit sandbox/test construction path.
	var admissions:Dictionary={}
	for id in waiting:
		if active>=MAX_ACTIVE:break
		var kind:String=plots[id].kind
		if not allowed.is_empty() and not bool(allowed.get(kind,false)):continue
		if int(admissions.get(kind,0))>=2:continue
		admissions[kind]=int(admissions.get(kind,0))+1
		plots[id].started=true
		active+=1;render_changed=true
	_counts()
	return completed

func completed_plots()->Dictionary:
	var result:Dictionary={}
	for id in plots:
		if stage(plots[id])==4:result[id]=plots[id]
	return result

func snapshot()->Dictionary:
	return {"plots":plots.duplicate(true),"serial":serial}

func restore(data:Dictionary)->void:
	plots=data.get("plots",{}) if data.get("plots",{}) is Dictionary else {}
	serial=int(data.get("serial",0))
	_counts()

func hit(p:Vector2)->Dictionary:
	for plot in plots.values():
		if plot.has("shape"):
			var polygon:=PackedVector2Array()
			for v in plot.shape:polygon.append(Vector2(v[0],v[1]))
			if Geometry2D.is_point_in_polygon(p,polygon):return plot
			continue
		var q:Vector2=(p-Vector2(plot.x,plot.z)).rotated(float(plot.rotation))
		if absf(q.x)<=float(plot.width)*0.5 and absf(q.y)<=float(plot.depth)*0.5:return plot
	return {}
