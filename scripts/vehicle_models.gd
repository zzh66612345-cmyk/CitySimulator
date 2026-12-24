extends RefCounted
## Original lightweight sedan mesh. Geometry in metres, forward is +Z.
static func loft(profiles:Array)->ArrayMesh:
	# Chamfered octagonal sections retain smooth silhouettes without many triangles.
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(profiles.size()-1):
		var a:Array=profiles[j];var b:Array=profiles[j+1]
		var first:=_ring(a);var second:=_ring(b)
		for i in range(8):
			var k:=(i+1)%8
			for v in [first[i],first[k],second[i],first[k],second[k],second[i]]:st.add_vertex(v)
	for j in [0,profiles.size()-1]:
		var r:=_ring(profiles[j]);var p:Vector3=Vector3(0,float(profiles[j][1]),float(profiles[j][0]))
		for i in range(8):
			var k:=(i+1)%8
			for v in ([p,r[k],r[i]] if j==0 else [p,r[i],r[k]]):st.add_vertex(v)
	st.generate_normals()
	return st.commit()

# [z, middle height, half-width, half-height]
static func _ring(p:Array)->Array[Vector3]:
	var z:float=p[0];var y:float=p[1];var w:float=p[2];var h:float=p[3]
	return [Vector3(-w*0.85,y+h,z),Vector3(w*0.85,y+h,z),Vector3(w,y+h*0.52,z),Vector3(w,y-h*0.58,z),Vector3(w*0.79,y-h,z),Vector3(-w*0.79,y-h,z),Vector3(-w,y-h*0.58,z),Vector3(-w,y+h*0.52,z)]

static func body()->ArrayMesh:
	return loft([[-2.12,0.64,0.74,0.24],[-1.78,0.67,0.90,0.36],[0.0,0.67,0.91,0.38],[1.62,0.68,0.89,0.31],[2.09,0.61,0.76,0.22]])

static func cabin()->ArrayMesh:
	return loft([[-1.45,1.0,0.72,0.14],[-0.84,1.28,0.75,0.26],[0.58,1.28,0.74,0.26],[1.20,1.02,0.73,0.13]])

static func roof()->ArrayMesh:
	return loft([[-0.82,1.49,0.64,0.045],[-0.56,1.54,0.68,0.035],[0.43,1.54,0.68,0.035],[0.61,1.49,0.64,0.04]])
