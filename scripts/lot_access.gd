extends RefCounted
## One physical frontage convention used by parcels, paved approaches and vehicle routes.
static func has_parking(plot:Dictionary)->bool:
	var kind:=str(plot.get("kind",""))
	if kind in ["hospital","government","university","library","police","com_high","res_high","ind_low","factory","shop"]:return true
	if kind in ["res_low","com_low","house"]:return posmod(hash(Vector2(float(plot.x),float(plot.z))),3)==0
	return false

static func front_depth(plot:Dictionary)->float:
	return minf(5.5,maxf(4.6,float(plot.get("depth",20.0))*0.22)) if has_parking(plot) else 2.8

static func building_depth(plot:Dictionary,wanted:float)->float:
	return minf(wanted,maxf(4.0,float(plot.depth)-front_depth(plot)-1.0))

static func building_center(plot:Dictionary,depth:float)->float:
	return float(plot.depth)*0.5-front_depth(plot)-depth*0.5

static func layout(plot:Dictionary)->Dictionary:
	var center:=Vector2(float(plot.x),float(plot.z))
	var ang:=float(plot.get("rotation",0.0));var face:=Vector2(sin(ang),cos(ang));var along:=Vector2(cos(ang),-sin(ang))
	var w:=float(plot.get("width",22.0));var d:=float(plot.get("depth",22.0))
	var manual:=bool(plot.get("manual",false))
	var front:=d*0.5
	var parking:=has_parking(plot)
	var back:=front-front_depth(plot) if not manual else front-0.2
	var parking_z:=front-1.45 if not manual else front+1.8
	var count:=clampi(floori((w-1.0)/7.0),1,3) if parking else 1
	var slots:Array[Vector2]=[]
	for i in range(count):
		var x:float=(float(i)-float(count-1)*0.5)*7.0
		slots.append(center+face*parking_z+along*x)
	return {"center":center,"face":face,"along":along,"width":w,"back":center+face*back,"front":center+face*front,"slots":slots,"manual":manual,"parking":parking}
