extends RefCounted
## One frontage convention for geometry, parking bays and traffic access.
static func geometry(plot:Dictionary)->Dictionary:
	if not plot.has("fit"):return plot
	var result:=plot.duplicate();result.original_x=plot.x;result.original_z=plot.z
	for k in plot.fit:result[k]=plot.fit[k]
	return result

static func polygon(plot:Dictionary)->PackedVector2Array:
	var result:=PackedVector2Array()
	for p in plot.get("shape",[]):result.append(Vector2(p[0],p[1]))
	return result

static func has_parking(plot:Dictionary)->bool:
	var kind:=str(plot.get("kind",""))
	if kind in ["hospital","government","university","national_library","police","factory","shop"]:return true
	var n:=posmod(hash(Vector2(float(plot.get("original_x",plot.x)),float(plot.get("original_z",plot.z)))),6)
	if kind in ["com_high","res_high","office"]:return n<4
	if kind=="ind_low":return n<3
	if kind in ["res_low","com_low","house"]:return n<2
	return false

static func front_depth(plot:Dictionary)->float:
	# Parallel bays need less depth than a full parking forecourt; the other lots
	# get a compact front path/drop-off, not an entire asphalt parking area.
	return 3.5 if has_parking(plot) else 2.25

static func building_depth(plot:Dictionary,wanted:float)->float:
	return minf(wanted,maxf(4.0,float(plot.depth)-front_depth(plot)-0.8))

static func building_center(plot:Dictionary,depth:float)->float:
	return float(plot.depth)*0.5-front_depth(plot)-depth*0.5

static func envelope(plot:Dictionary)->Dictionary:
	var pw:=float(plot.width);var pd:=float(plot.depth)
	var w:float;var d:float
	match str(plot.kind):
		"res_low":w=minf(pw*0.74,21.0);d=building_depth(plot,minf(pd*0.68,15.5))
		"com_low":w=pw*0.81;d=building_depth(plot,pd*0.62)
		"res_high","com_high","office":w=pw*0.72*1.15;d=building_depth(plot,pd*0.66)
		_:w=pw*0.80;d=building_depth(plot,pd*0.62)
	return {"size":Vector2(w,d),"center":Vector2(0,building_center(plot,d))}

static func layout(source:Dictionary)->Dictionary:
	var plot:=geometry(source)
	var center:=Vector2(float(plot.x),float(plot.z))
	var ang:=float(plot.get("rotation",0.0));var face:=Vector2(sin(ang),cos(ang));var along:=Vector2(cos(ang),-sin(ang))
	var w:=float(plot.get("width",22.0));var d:=float(plot.get("depth",22.0))
	var manual:=bool(plot.get("manual",false))
	var front:=d*0.5
	var parking:=has_parking(plot)
	var back:=front-front_depth(plot) if not manual else front-1.15
	var parking_z:=front-(1.35 if parking else 0.9) if not manual else front-0.10
	var count:=clampi(floori((w-1.0)/7.0),1,3) if parking else 1
	var slots:Array[Vector2]=[]
	for i in range(count):
		var x:float=(float(i)-float(count-1)*0.5)*7.0
		slots.append(center+face*parking_z+along*x)
	return {"center":center,"face":face,"along":along,"width":w,"back":center+face*back,"front":center+face*front,"slots":slots,"manual":manual,"parking":parking}
