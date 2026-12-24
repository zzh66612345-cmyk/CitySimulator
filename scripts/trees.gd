extends RefCounted
## Original reusable tree mesh with visible taper, branches and irregular crown.
var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var i := PackedInt32Array()

func _part(mesh: Mesh, transform: Transform3D, color: Color, noisy: bool=false) -> void:
	var a: Array=mesh.surface_get_arrays(0)
	var vs: PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var inds: PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var base:=v.size()
	for j in range(vs.size()):
		var p:=vs[j]
		if noisy:
			p*=1.0+0.095*sin(p.x*23.0+p.y*17.0+p.z*29.0)+0.045*cos(p.z*39.0-p.x*17.0)
		v.append(transform*p)
		n.append((transform.basis.inverse().transposed()*ns[j]).normalized())
		var shade:=0.92+0.1*sin(p.x*12.0+p.z*8.0+p.y*5.0)
		c.append(Color(color.r*shade,color.g*shade,color.b*shade,1.0))
	for index in inds:
		i.append(base+index)

func _branch(a: Vector3,b: Vector3,r: float,detail: bool) -> void:
	var m:=CylinderMesh.new()
	m.bottom_radius=0.5
	m.top_radius=0.26
	m.height=1.0
	m.radial_segments=7 if detail else 5
	m.rings=1
	var delta:=b-a
	var up:=delta.normalized()
	var right:=Vector3.RIGHT if absf(up.dot(Vector3.UP))>0.98 else Vector3.UP.cross(up).normalized()
	var forward:=right.cross(up).normalized()
	var basis:=Basis(right,up,forward).scaled_local(Vector3(r,delta.length(),r))
	_part(m,Transform3D(basis,(a+b)*0.5),Color("#786048"))

func _crown(pos:Vector3,scale:Vector3,color:Color,detail:bool) -> void:
	var mesh:=SphereMesh.new()
	mesh.radius=0.5
	mesh.height=1.0
	mesh.radial_segments=10 if detail else 7
	mesh.rings=5 if detail else 3
	_part(mesh,Transform3D(Basis.IDENTITY.scaled(scale),pos),color,true)

func make_tree(species:int,detail:bool) -> ArrayMesh:
	v.clear(); n.clear(); c.clear(); i.clear()
	_branch(Vector3.ZERO,Vector3(0,0.83,0),0.085 if species==0 else 0.065,detail)
	if species==0:
		var green:=Color("#4d7636")
		_crown(Vector3(0,0.77,0),Vector3(0.48,0.43,0.44),green,detail)
		var count:=6 if detail else 3
		for j in range(count):
			var angle:=TAU*float(j)/count+0.4
			var p:=Vector3(cos(angle)*0.20,0.63+0.09*sin(j*2.1),sin(angle)*0.19)
			_branch(Vector3(0,0.32+0.03*j,0),p,0.035,detail)
			_crown(p,Vector3(0.33,0.31,0.32),green.lerp(Color("#6c9346"),0.35+0.25*sin(j)),detail)
		_crown(Vector3(0.03,0.93,-0.02),Vector3(0.27,0.20,0.27),Color("#739b48"),detail)
	else:
		for j in range(4 if detail else 3):
			var level:=0.32+float(j)*0.17
			var width:=0.53-float(j)*0.105
			var cone:=CylinderMesh.new()
			cone.bottom_radius=0.5
			cone.top_radius=0.035
			cone.height=1
			cone.radial_segments=10 if detail else 7
			cone.rings=1
			_part(cone,Transform3D(Basis.IDENTITY.scaled(Vector3(width,0.34,width)),Vector3(0,level+0.13,0)),Color("#315e40").lerp(Color("#5f8850"),float(j)*0.19))
	var arr:=[];arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=v.duplicate()
	arr[Mesh.ARRAY_NORMAL]=n.duplicate()
	arr[Mesh.ARRAY_COLOR]=c.duplicate()
	arr[Mesh.ARRAY_INDEX]=i.duplicate()
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return mesh
