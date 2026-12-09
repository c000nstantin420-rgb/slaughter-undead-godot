class_name VoxelBody
extends Node3D
## A voxel humanoid built from six parts, each carrying three material layers:
## skin (outer shell), bone (under it) and organs (the core). Faces are only
## emitted where two different materials meet, so carving a hole reveals the
## layer behind it without regenerating anything beyond the hit part.

const VS := 1.5                     # voxel edge in game pixels
const BONE := Color(0.86, 0.82, 0.72)
const ORGAN := Color(0.55, 0.10, 0.12)

# face order: +x, -x, +y, -y, +z, -z
const FACE_N := [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]
const FACE_SHADE := [0.94, 0.66, 1.45, 0.38, 1.0, 0.58]

var skin_color := Color(0.416, 0.690, 0.416)
var debug_faces := false
var material: StandardMaterial3D
var parts: Array[Dictionary] = []
var origin_offset := Vector3.ZERO


func _init() -> void:
	material = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_BACK


## Parts are laid out in voxel cells, feet at y = 0, facing +z.
func build_humanoid(palette: Dictionary, with_organs := true) -> void:
	var head_col: Color = palette.get("head", Color(0.416, 0.690, 0.416))
	var torso_col: Color = palette.get("torso", head_col)
	var arm_col: Color = palette.get("arms", torso_col)
	var leg_col: Color = palette.get("legs", torso_col.darkened(0.25))
	_add_part("head", Vector3i(8, 8, 9), Vector3i(-4, 24, -4), with_organs, head_col)
	_add_part("torso", Vector3i(8, 11, 9), Vector3i(-4, 13, -4), with_organs, torso_col)
	_add_part("armL", Vector3i(3, 10, 6), Vector3i(-7, 13, -3), false, arm_col)
	_add_part("armR", Vector3i(3, 10, 6), Vector3i(4, 13, -3), false, arm_col)
	_add_part("legL", Vector3i(4, 13, 7), Vector3i(-4, 0, -3), false, leg_col)
	_add_part("legR", Vector3i(4, 13, 7), Vector3i(0, 0, -3), false, leg_col)


func _add_part(part_name: String, dims: Vector3i, cell_offset: Vector3i, with_organs: bool, tint: Color) -> void:
	var node := MeshInstance3D.new()
	node.name = part_name
	node.material_override = material
	node.position = (Vector3(cell_offset) + Vector3(dims) * 0.5) * VS
	add_child(node)

	var total := dims.x * dims.y * dims.z
	var grid := PackedByteArray()
	grid.resize(total)
	var centre := Vector3(dims) * 0.5
	var skeleton: Array[Vector3i] = []
	for x in dims.x:
		for y in dims.y:
			for z in dims.z:
				var depth := _depth(dims, x, y, z)
				var value := 0
				if depth == 0:
					value = 1                                    # skin shell
				elif depth == 1:
					value = 2                                    # bone
					skeleton.append(Vector3i(x, y, z))
				elif with_organs:
					value = 3                                    # organ core
				else:
					value = 2                                    # limbs are bone through and through
				grid[x + dims.x * (y + dims.y * z)] = value
	parts.append({
		"name": part_name,
		"dims": dims,
		"offset": cell_offset,
		"grid": grid,
		"node": node,
		"tint": tint,
		"details": {},
		"alive_cells": _count_solid(grid),
	})


func _depth(dims: Vector3i, x: int, y: int, z: int) -> int:
	return mini(mini(x, dims.x - 1 - x), mini(mini(y, dims.y - 1 - y), mini(z, dims.z - 1 - z)))


func _count_solid(grid: PackedByteArray) -> int:
	var n := 0
	for value in grid:
		if value != 0:
			n += 1
	return n


## Rebuilds this body from another one's voxel grids (shared material, own meshes),
## so a single zombie can be carved without touching the template.
func clone_from(other) -> void:
	material = other.material
	for part in other.parts:
		var node := MeshInstance3D.new()
		node.name = part.name
		node.material_override = material
		node.position = (Vector3(part.offset) + Vector3(part.dims) * 0.5) * VS
		add_child(node)
		parts.append({
			"name": part.name,
			"dims": part.dims,
			"offset": part.offset,
			"grid": (part.grid as PackedByteArray).duplicate(),
			"node": node,
			"tint": part.tint,
			"details": (part.details as Dictionary).duplicate(),
			"alive_cells": part.alive_cells,
		})
	rebuild_all()


func rebuild_all() -> void:
	for part in parts:
		rebuild(part)


func rebuild(part: Dictionary) -> void:
	var dims: Vector3i = part.dims
	var grid: PackedByteArray = part.grid
	var half := Vector3(dims) * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in dims.x:
		for y in dims.y:
			for z in dims.z:
				var value := grid[x + dims.x * (y + dims.y * z)]
				if value == 0:
					continue
				var base: Color = part.tint
				var cell_index := x + dims.x * (y + dims.y * z)
				var details: Dictionary = part.details
				if details.has(cell_index):
					base = details[cell_index]
				elif value == 2:
					base = BONE
				elif value == 3:
					base = ORGAN
				for face in 6:
					var n: Vector3i = FACE_N[face]
					var nx := x + n.x
					var ny := y + n.y
					var nz := z + n.z
					var neighbour := 0
					if nx >= 0 and ny >= 0 and nz >= 0 and nx < dims.x and ny < dims.y and nz < dims.z:
						neighbour = grid[nx + dims.x * (ny + dims.y * nz)]
					if neighbour == value:
						continue
					# per-voxel jitter: identical coplanar quads would merge into a
					# flat silhouette, the noise makes the cube grid readable
					var hashed := ((x * 73856093) ^ (y * 19349663) ^ (z * 83492791)) & 0xFF
					var jitter := 0.90 + 0.20 * float(hashed) / 255.0
					var shade: float = FACE_SHADE[face] * jitter
					if debug_faces:
						# +x red, -x magenta, +y green, -y yellow, +z blue, -z cyan
						var dbg := [Color(1, 0, 0), Color(1, 0, 1), Color(0, 1, 0), Color(1, 1, 0), Color(0, 0, 1), Color(0, 1, 1)]
						st.set_color(dbg[face])
						st.set_normal(Vector3(n))
						_quad(st, Vector3(x, y, z) - half, n)
						continue
					st.set_color(Color(base.r * shade, base.g * shade, base.b * shade, 1.0))
					st.set_normal(Vector3(n))
					_quad(st, Vector3(x, y, z) - half, n)
	part.node.mesh = st.commit()


func _quad(st: SurfaceTool, cell: Vector3, n: Vector3i) -> void:
	# cell is the min corner in voxel cells, converted to pixels
	var p := cell * VS
	var s := Vector3.ONE * VS
	var corners: Array[Vector3]
	if n.x == 1:
		corners = [p + Vector3(s.x, 0, 0), p + Vector3(s.x, s.y, 0), p + Vector3(s.x, s.y, s.z), p + Vector3(s.x, 0, s.z)]
	elif n.x == -1:
		corners = [p, p + Vector3(0, 0, s.z), p + Vector3(0, s.y, s.z), p + Vector3(0, s.y, 0)]
	elif n.y == 1:
		corners = [p + Vector3(0, s.y, 0), p + Vector3(0, s.y, s.z), p + Vector3(s.x, s.y, s.z), p + Vector3(s.x, s.y, 0)]
	elif n.y == -1:
		corners = [p, p + Vector3(s.x, 0, 0), p + Vector3(s.x, 0, s.z), p + Vector3(0, 0, s.z)]
	elif n.z == 1:
		corners = [p + Vector3(0, 0, s.z), p + Vector3(s.x, 0, s.z), p + Vector3(s.x, s.y, s.z), p + Vector3(0, s.y, s.z)]
	else:
		corners = [p, p + Vector3(0, s.y, 0), p + Vector3(s.x, s.y, 0), p + Vector3(s.x, 0, 0)]
	# Godot treats clockwise triangles as front faces: emit 0-2-1 / 0-3-2
	st.add_vertex(corners[0])
	st.add_vertex(corners[2])
	st.add_vertex(corners[1])
	st.add_vertex(corners[0])
	st.add_vertex(corners[3])
	st.add_vertex(corners[2])


## Removes every voxel of every layer inside the sphere; returns the number of
## parts that changed (0 = nothing was hit).
func carve(world_point: Vector3, radius: float) -> int:
	var changed := 0
	for part in parts:
		var node: MeshInstance3D = part.node
		if node.get_parent() != self:
			continue
		var local := to_local(world_point) - node.position
		var dims: Vector3i = part.dims
		var centre := Vector3(dims) * 0.5 * VS
		var voxel := (local - centre) / VS + Vector3(dims) * 0.5
		var cells := int(ceil(radius / VS)) + 1
		var removed := 0
		var grid: PackedByteArray = part.grid
		for x in range(int(voxel.x) - cells, int(voxel.x) + cells + 1):
			if x < 0 or x >= dims.x:
				continue
			for y in range(int(voxel.y) - cells, int(voxel.y) + cells + 1):
				if y < 0 or y >= dims.y:
					continue
				for z in range(int(voxel.z) - cells, int(voxel.z) + cells + 1):
					if z < 0 or z >= dims.z:
						continue
					var index := x + dims.x * (y + dims.y * z)
					if grid[index] == 0:
						continue
					var cell_world := (Vector3(x, y, z) + Vector3(0.5, 0.5, 0.5) - Vector3(dims) * 0.5) * VS + node.position
					if cell_world.distance_to(local) <= radius:
						grid[index] = 0
						removed += 1
		if removed > 0:
			part.grid = grid
			part.alive_cells = int(part.alive_cells) - removed
			rebuild(part)
			changed += 1
	return changed


## Detaches a part so it can be thrown around as a chunk.
func detach(part_name: String, impulse: Vector3) -> Node3D:
	for part in parts:
		if part.name != part_name:
			continue
		var node: MeshInstance3D = part.node
		if node.get_parent() != self:
			return null
		var world := node.global_position
		node.get_parent().remove_child(node)
		get_parent().add_child(node)
		node.global_position = world
		node.set_meta("vel", impulse)
		node.set_meta("spin", Vector3(randf_range(-4, 4), randf_range(-4, 4), randf_range(-4, 4)))
		node.set_meta("life", 3.5)
		return node
	return null


## Overrides the colour of single cells (eyes, mouth, blood, gear).
func paint(part_name: String, cells: Array, color: Color) -> void:
	for part in parts:
		if part.name != part_name:
			continue
		var dims: Vector3i = part.dims
		for cell in cells:
			var c: Vector3i = cell
			if c.x < 0 or c.y < 0 or c.z < 0 or c.x >= dims.x or c.y >= dims.y or c.z >= dims.z:
				continue
			part.details[c.x + dims.x * (c.y + dims.y * c.z)] = color
		rebuild(part)
		return


func part_names() -> Array:
	var out := []
	for part in parts:
		out.append(part.name)
	return out
