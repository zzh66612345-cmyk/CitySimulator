extends RefCounted
## One physical frontage convention used by parcels, paved approaches and vehicle routes.
static func front_depth(plot:Dictionary)->float:
	return minf(8.0,maxf(5.5,float(plot.get("depth",20.0))*0.34))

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
	var back:=front-front_depth(plot) if not manual else front+0.2
	var parking_z:=front-2.75 if not manual else front+2.1
	var count:=clampi(floori((w-1.0)/7.0),1,3)
	var slots:Array[Vector2]=[]
	for i in range(count):
		var x:float=(float(i)-float(count-1)*0.5)*7.0
		slots.append(center+face*parking_z+along*x)
	return {"center":center,"face":face,"along":along,"width":w,"back":center+face*back,"front":center+face*front,"slots":slots,"manual":manual}
