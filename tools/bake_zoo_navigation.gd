extends SceneTree
## Bakes worlds/zoo/zoo_navigation_mesh.tres from the static colliders of the
## zoo's "navigation_source" nodes (ground and crates). Run it again after
## moving or adding any:
## godot --headless --path . -s tools/bake_zoo_navigation.gd

const ZOO := "res://worlds/zoo/zoo.tscn"
const OUTPUT := "res://worlds/zoo/zoo_navigation_mesh.tres"


func _initialize() -> void:
	var mesh := NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	mesh.geometry_source_group_name = &"navigation_source"
	mesh.geometry_collision_mask = 1
	mesh.cell_size = 0.25
	mesh.cell_height = 0.25
	mesh.agent_radius = 0.5
	mesh.agent_height = 1.5
	mesh.agent_max_climb = 0.25
	var zoo := (load(ZOO) as PackedScene).instantiate()
	# Only the colliders matter; without its script the zoo spawns nothing.
	zoo.set_script(null)
	for child in zoo.get_children():
		if not child.is_in_group(&"navigation_source"):
			child.free()
	root.add_child(zoo)
	await process_frame
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, zoo)
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	print("polygons: ", mesh.get_polygon_count(), " save: ", ResourceSaver.save(mesh, OUTPUT))
	quit()
