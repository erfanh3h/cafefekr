class_name Mobile3DAssets
extends RefCounted

## Shared loader & factory for mobile-optimized Blender .glb assets
## located in res://assets/models/mobile/.
##
## Features:
##  - Caches extracted Mesh resources once (zero duplicate mesh memory)
##  - Finds surface slots by material name for safe per-player tinting
##  - Disables shadow casting on small props on mobile for steady 60 FPS
##  - Graceful null fallback if an asset has not been imported yet

const MODEL_DIR: String = "res://assets/models/mobile/"
const TEX_DIR: String = "res://assets/models/mobile/textures/"

static var _mesh_cache: Dictionary = {}
static var _mat_index_cache: Dictionary = {}
static var _tex_cache: Dictionary = {}
static var _board_top_mats: Dictionary = {}


static func get_mesh(filename: String) -> Mesh:
	if _mesh_cache.has(filename):
		return _mesh_cache[filename]
	var path: String = MODEL_DIR + filename
	if not ResourceLoader.exists(path):
		return null
	var packed = load(path)
	if packed == null or not (packed is PackedScene):
		return null
	var inst: Node = (packed as PackedScene).instantiate()
	var mi: MeshInstance3D = _find_first_mesh_instance(inst)
	var mesh: Mesh = mi.mesh if mi != null else null
	if mesh != null:
		_mesh_cache[filename] = mesh
		var idx_map: Dictionary = {}
		for s in range(mesh.get_surface_count()):
			var m: Material = mesh.surface_get_material(s)
			if m != null and not m.resource_name.is_empty():
				idx_map[m.resource_name] = s
		_mat_index_cache[filename] = idx_map
	inst.free()
	return mesh


static func get_surface_index(filename: String, material_name: String, fallback: int = 0) -> int:
	if not _mat_index_cache.has(filename):
		get_mesh(filename)
	var idx_map: Dictionary = _mat_index_cache.get(filename, {})
	if idx_map.has(material_name):
		return int(idx_map[material_name])
	return fallback


static func get_texture(filename: String) -> Texture2D:
	if _tex_cache.has(filename):
		return _tex_cache[filename]
	var path: String = TEX_DIR + filename
	if not ResourceLoader.exists(path):
		return null
	var tex = load(path)
	if tex is Texture2D:
		_tex_cache[filename] = tex
		return tex
	return null


static func _find_first_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for ch in node.get_children():
		var found: MeshInstance3D = _find_first_mesh_instance(ch)
		if found != null:
			return found
	return null


static func _make_instance(filename: String, disable_shadow_on_mobile: bool = true) -> MeshInstance3D:
	var mesh: Mesh = get_mesh(filename)
	if mesh == null:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if disable_shadow_on_mobile and (OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Create a centered 3D rounded casino die matching the game's standard face layout:
## +Y = 1 (red), -Y = 6, +Z = 2, -Z = 5, +X = 3, -X = 4.
static func create_die(die_size: float, ivory_override: Material = null) -> MeshInstance3D:
	var mi := _make_instance("die_rounded.glb", true)
	if mi == null:
		return null
	mi.name = "DieMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	var s: float = die_size / maxf(0.001, aabb.size.x)
	mi.scale = Vector3(s, s, s)
	if ivory_override != null:
		var body_idx: int = get_surface_index("die_rounded.glb", "DieIvory", 0)
		mi.set_surface_override_material(body_idx, ivory_override)
	return mi


static func set_die_body_material(die_mi: MeshInstance3D, mat: Material) -> void:
	if not is_instance_valid(die_mi):
		return
	var body_idx: int = get_surface_index("die_rounded.glb", "DieIvory", 0)
	die_mi.set_surface_override_material(body_idx, mat)


## Create a Staunton-inspired royal pawn resting at Y=0 with exact requested height.
static func create_royal_pawn(target_height: float, body_mat: Material, trim_mat: Material = null) -> MeshInstance3D:
	var mi := _make_instance("royal_pawn.glb", true)
	if mi == null:
		return null
	mi.name = "RoyalPawnMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	var s: float = target_height / maxf(0.001, aabb.size.y)
	mi.scale = Vector3(s, s, s)
	if body_mat != null:
		var body_idx: int = get_surface_index("royal_pawn.glb", "PawnBody", 0)
		mi.set_surface_override_material(body_idx, body_mat)
	if trim_mat != null:
		var trim_idx: int = get_surface_index("royal_pawn.glb", "PawnGoldTrim", 1)
		mi.set_surface_override_material(trim_idx, trim_mat)
	return mi


## Create a symmetrical beveled checker disc resting at Y=0 matching requested radius & height.
static func create_checker_disc(target_radius: float, target_height: float, body_mat: Material, trim_mat: Material = null) -> MeshInstance3D:
	var mi := _make_instance("checker_disc.glb", true)
	if mi == null:
		return null
	mi.name = "CheckerDiscMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	var sx: float = (target_radius * 2.0) / maxf(0.001, aabb.size.x)
	var sy: float = target_height / maxf(0.001, aabb.size.y)
	mi.scale = Vector3(sx, sy, sx)
	if body_mat != null:
		var body_idx: int = get_surface_index("checker_disc.glb", "CheckerBody", 0)
		mi.set_surface_override_material(body_idx, body_mat)
	if trim_mat != null:
		var trim_idx: int = get_surface_index("checker_disc.glb", "CheckerGoldInlay", 1)
		mi.set_surface_override_material(trim_idx, trim_mat)
	return mi


## Create a 1-draw-call Monopoly cottage house resting at Y=0.
static func create_monopoly_house(target_width: float) -> MeshInstance3D:
	var mi := _make_instance("monopoly_house.glb", true)
	if mi == null:
		return null
	mi.name = "MonopolyHouseMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	var s: float = target_width / maxf(0.001, aabb.size.x)
	mi.scale = Vector3(s, s, s)
	return mi


## Create a 1-draw-call Monopoly 3-story hotel resting at Y=0.
static func create_monopoly_hotel(target_width: float) -> MeshInstance3D:
	var mi := _make_instance("monopoly_hotel.glb", true)
	if mi == null:
		return null
	mi.name = "MonopolyHotelMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	var s: float = target_width / maxf(0.001, aabb.size.x)
	mi.scale = Vector3(s, s, s)
	return mi


## Create a Battleship warship aligned along the Z axis (bow toward +Z), keel at Y=0.
static func create_warship(ship_len: int, target_total_len: float, override_mat: Material = null) -> MeshInstance3D:
	var fname: String = "ship_patrol_2.glb"
	match ship_len:
		2: fname = "ship_patrol_2.glb"
		3: fname = "ship_destroyer_3.glb"
		4: fname = "ship_cruiser_4.glb"
		_: fname = "ship_carrier_5.glb"
	var mi := _make_instance(fname, true)
	if mi == null:
		return null
	mi.name = "Warship_%d" % ship_len
	var aabb: AABB = mi.mesh.get_aabb()
	var s: float = target_total_len / maxf(0.001, aabb.size.x)
	mi.scale = Vector3(s, s, s)
	# Blender bow is +X -> rotate -90 deg on Y so bow points +Z in Godot
	mi.rotation.y = -PI * 0.5
	if override_mat != null:
		mi.material_override = override_mat
	return mi


## Create a 1-draw-call naval artillery shell centered at (0,0,0), nose pointing -Z for look_at().
static func create_artillery_shell(target_length: float) -> MeshInstance3D:
	var mi := _make_instance("artillery_shell.glb", true)
	if mi == null:
		return null
	mi.name = "ArtilleryShellMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	var s: float = target_length / maxf(0.001, aabb.size.y)
	mi.scale = Vector3(s, s, s)
	# Blender shell nose is +Y in Godot -> rotate -90 deg on X so nose points -Z
	mi.rotation.x = -PI * 0.5
	return mi


## Create the shared luxury walnut board cabinet with any swappable top texture:
##  - "chess_marquetry_512.png"
##  - "generic_emerald_512.png"
##  - "generic_leather_512.png"
##  - "generic_slate_512.png"
## Inner playing field spans [-inner_size*0.5, +inner_size*0.5] in X/Z.
static func create_board_cabinet(inner_size: float, top_texture_name: String = "generic_emerald_512.png", roughness: float = 0.55) -> MeshInstance3D:
	var mi := _make_instance("board_cabinet.glb", true)
	if mi == null:
		return null
	mi.name = "BoardCabinetMesh"
	# Blender inner playing field is 8.0 x 8.0 units
	var s: float = inner_size / 8.0
	mi.scale = Vector3(s, s, s)
	var key: String = "%s_%.2f" % [top_texture_name, roughness]
	if not _board_top_mats.has(key):
		var tex := get_texture(top_texture_name)
		if tex != null:
			var mat := StandardMaterial3D.new()
			mat.albedo_texture = tex
			mat.roughness = roughness
			mat.metallic = 0.0
			_board_top_mats[key] = mat
	if _board_top_mats.has(key):
		var top_idx: int = get_surface_index("board_cabinet.glb", "BoardPlaySurface", 2)
		mi.set_surface_override_material(top_idx, _board_top_mats[key])
	return mi
