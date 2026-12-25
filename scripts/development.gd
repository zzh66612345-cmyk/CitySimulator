extends RefCounted
## Persistent parcels and time-based construction. Zoning describes land, not buildings.
const MAX_ACTIVE:=10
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
			if z.is_empty() or z.kind!=kind or taken.has(id) or absf(wrapf(float(z.rotation)-float(first.rotation),-PI,PI))>0.32:
				return []
			result.append(id)
	return result

func reconcile(zones:Dictionary,roads:Array,legacy:bool=false)->void:
	# Keep completed and in-progress lots stable unless underlying cells are re-zoned.
	var taken:Dictionary={}
	for id in plots.keys():
		var plot:Dictionary=plots[id]
		var valid:=int(plot.road)<roads.size() and int(plot.road)>=0
		for cell in plot.cells:
			if not zones.has(cell) or zones[cell].kind!=plot.kind or taken.has(cell):
				valid=false;break
		if not valid:plots.erase(id)
		else:
			for cell in plot.cells:taken[cell]=true
	# Only actual road-frontage cells start a parcel; never create a landlocked house.
	var fronts:Array=[]
	for id in zones:
		var parts:=str(id).split(":")
		if parts.size()!=4 or int(parts[3])!=0:continue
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
	# Demand determines priority, never permission. Reserve a crew for the oldest
	# waiting lot, then prioritize demand. Even a city with zero demand progresses.
	var admissions:Dictionary={}
	if active<MAX_ACTIVE and not waiting.is_empty():
		var oldest=waiting.pop_front()
		plots[oldest].started=true
		active+=1;render_changed=true
		waiting.sort_custom(func(a,b):
			var pa:bool=allowed.get(plots[a].kind,true);var pb:bool=allowed.get(plots[b].kind,true)
			return pa if pa!=pb else int(plots[a].order)<int(plots[b].order))
	for id in waiting:
		if active>=MAX_ACTIVE:break
		var kind:String=plots[id].kind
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
		var q:Vector2=(p-Vector2(plot.x,plot.z)).rotated(float(plot.rotation))
		if absf(q.x)<=float(plot.width)*0.5 and absf(q.y)<=float(plot.depth)*0.5:return plot
	return {}
