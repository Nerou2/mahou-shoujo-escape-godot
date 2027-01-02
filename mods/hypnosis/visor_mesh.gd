extends MeshInstance3D

static var built: ArrayMesh

func _init() -> void:
	if not built:
		built = ArrayMesh.new()
		_band(PI, 0.0, 0.28, 0.06, Color("#2a253b"))
		_band(1.42, 0.045, 0.77, 0.12, Color("#3c354b"))
		_band(1.11, 0.17, 0.49, 0.018, Color("#f35f9c"), true)
	mesh = built

# Sweep the strap, shell and matte screen around the same oval.
static func _band(arc: float, depth: float, height: float, thickness: float, tint: Color, screen := false) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.85
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if screen: material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	const STEPS := 72
	for i in STEPS + 1:
		var angle := lerpf(-arc, arc, i / float(STEPS))
		var normal := Vector3(sin(angle), 0, cos(angle))
		var center := Vector3(0.93 * normal.x, 0.19 * normal.z, 1.04 * normal.z) + normal * depth
		if screen: center.y += 0.026
		var up := Vector3.UP * height * 0.5
		var outer := center + normal * thickness
		var corners := [outer + up, outer - up, center - up, center + up]
		for j in 4:
			surface.set_normal([normal, Vector3.DOWN, -normal, Vector3.UP][j])
			surface.add_vertex(corners[j])
			surface.add_vertex(corners[(j + 1) % 4])
			if i > 0:
				var k := (i-1)*8 + 2*j
				for index in [k,k+8,k+1,k+1,k+8,k+9]: surface.add_index(index)
		if arc < PI and (i == 0 or i == STEPS):
			for index in [0,1,3,0,3,5]: surface.add_index(i*8 + index)
	surface.commit(built)
