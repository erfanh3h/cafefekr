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
			var micro_r := get_micro_roughness_texture()
			if micro_r != null:
				mat.roughness_texture = micro_r
				mat.roughness = 1.0
			else:
				mat.roughness = roughness
			mat.metallic = 0.0
			_board_top_mats[key] = mat
	if _board_top_mats.has(key):
		var top_idx: int = get_surface_index("board_cabinet.glb", "BoardPlaySurface", 2)
		mi.set_surface_override_material(top_idx, _board_top_mats[key])
	if not _board_top_mats.has("__walnut_frame__"):
		var wf_tex := get_texture("walnut_frame_512.png")
		if wf_tex != null:
			var wf_mat := StandardMaterial3D.new()
			wf_mat.albedo_texture = wf_tex
			wf_mat.roughness = 0.42
			wf_mat.metallic = 0.0
			_board_top_mats["__walnut_frame__"] = wf_mat
	if _board_top_mats.has("__walnut_frame__"):
		var wf_idx: int = get_surface_index("board_cabinet.glb", "WalnutFrame", 0)
		mi.set_surface_override_material(wf_idx, _board_top_mats["__walnut_frame__"])
	return mi


static func get_micro_roughness_texture() -> Texture2D:
	return get_texture("micro_grain_rough_256.png")


static func get_mesh_from_path(res_path: String) -> Mesh:
	if not ResourceLoader.exists(res_path):
		return null
	var packed = load(res_path)
	if packed == null or not (packed is PackedScene):
		return null
	var inst: Node = (packed as PackedScene).instantiate()
	var mi: MeshInstance3D = _find_first_mesh_instance(inst)
	var mesh: Mesh = mi.mesh if mi != null else null
	inst.free()
	return mesh


## Batch many static identical pieces into a single GPU draw call via MultiMeshInstance3D.
static func create_multimesh_batch(
	mesh: Mesh,
	transforms: Array[Transform3D],
	override_mat: Material = null,
	disable_shadow_on_mobile: bool = true
) -> MultiMeshInstance3D:
	if mesh == null or transforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	if override_mat != null:
		mmi.material_override = override_mat
	if disable_shadow_on_mobile and (OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")):
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


# ==============================================================================
# PHASE 2 MOBILE HELPERS (Quoridor, Risk, Othello, Yinsh, FekrBekr, MSweeper,
# Tic-Tac-Toe, Coup, Rock-Paper-Scissors)
# ==============================================================================

static func create_quoridor_wall(length: float, height: float, thick: float, body_mat: Material, trim_mat: Material = null) -> MeshInstance3D:
	var mi := _make_instance("quoridor_wall.glb", true)
	if mi == null:
		return null
	mi.name = "QuoridorWallMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	mi.scale = Vector3(
		length / maxf(0.001, aabb.size.x),
		height / maxf(0.001, aabb.size.y),
		thick / maxf(0.001, aabb.size.z)
	)
	if body_mat != null:
		mi.set_surface_override_material(get_surface_index("quoridor_wall.glb", "WallBody", 0), body_mat)
	if trim_mat != null:
		mi.set_surface_override_material(get_surface_index("quoridor_wall.glb", "WallTrim", 1), trim_mat)
	return mi


static func create_risk_unit(unit_type: String, target_height: float, body_mat: Material, accent_mat: Material = null) -> MeshInstance3D:
	var fname := "risk_soldier.glb"
	match unit_type:
		"tank": fname = "risk_tank.glb"
		"cannon": fname = "risk_cannon.glb"
		"fortress": fname = "risk_fortress.glb"
		_: fname = "risk_soldier.glb"
	var mi := _make_instance(fname, true)
	if mi == null:
		return null
	mi.name = "RiskUnit_%s" % unit_type
	var aabb: AABB = mi.mesh.get_aabb()
	var s: float = target_height / maxf(0.001, aabb.size.y)
	mi.scale = Vector3(s, s, s)
	if body_mat != null:
		mi.set_surface_override_material(get_surface_index(fname, "RiskBody", 0), body_mat)
	if accent_mat != null:
		mi.set_surface_override_material(get_surface_index(fname, "RiskAccent", 1), accent_mat)
	return mi


static func create_othello_disc(target_radius: float, target_height: float, top_mat: Material, bot_mat: Material) -> MeshInstance3D:
	var mi := _make_instance("othello_disc.glb", true)
	if mi == null:
		return null
	mi.name = "OthelloDiscMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	mi.scale = Vector3(
		(target_radius * 2.0) / maxf(0.001, aabb.size.x),
		target_height / maxf(0.001, aabb.size.y),
		(target_radius * 2.0) / maxf(0.001, aabb.size.z)
	)
	if top_mat != null:
		mi.set_surface_override_material(get_surface_index("othello_disc.glb", "OthelloTop", 0), top_mat)
	if bot_mat != null:
		mi.set_surface_override_material(get_surface_index("othello_disc.glb", "OthelloBottom", 1), bot_mat)
	return mi


static func create_yinsh_ring(target_outer_radius: float, target_height: float, ring_mat: Material) -> MeshInstance3D:
	var mi := _make_instance("yinsh_ring.glb", true)
	if mi == null:
		return null
	mi.name = "YinshRingMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	mi.scale = Vector3(
		(target_outer_radius * 2.0) / maxf(0.001, aabb.size.x),
		target_height / maxf(0.001, aabb.size.y),
		(target_outer_radius * 2.0) / maxf(0.001, aabb.size.z)
	)
	if ring_mat != null:
		mi.material_override = ring_mat
	return mi


static func create_code_peg(target_height: float, peg_mat: Material = null) -> MeshInstance3D:
	var mi := _make_instance("code_peg.glb", true)
	if mi == null:
		return null
	mi.name = "CodePegMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	var s: float = target_height / maxf(0.001, aabb.size.y)
	mi.scale = Vector3(s, s, s)
	if peg_mat != null:
		mi.material_override = peg_mat
	return mi


static func create_mine_naval(target_diameter: float) -> MeshInstance3D:
	var mi := _make_instance("mine_naval.glb", true)
	if mi == null:
		return null
	mi.name = "MineNavalMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	var s: float = target_diameter / maxf(0.001, aabb.size.x)
	mi.scale = Vector3(s, s, s)
	return mi


static func create_flag_marker(target_height: float) -> MeshInstance3D:
	var mi := _make_instance("flag_marker.glb", true)
	if mi == null:
		return null
	mi.name = "FlagMarkerMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	var s: float = target_height / maxf(0.001, aabb.size.y)
	mi.scale = Vector3(s, s, s)
	return mi


static func create_ttt_piece(is_x: bool, target_span: float, mat: Material) -> MeshInstance3D:
	var fname := "ttt_x.glb" if is_x else "ttt_o.glb"
	var mi := _make_instance(fname, true)
	if mi == null:
		return null
	mi.name = "TTTXMesh" if is_x else "TTTOMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	var s: float = target_span / maxf(0.001, aabb.size.x)
	mi.scale = Vector3(s, s, s)
	if mat != null:
		mi.material_override = mat
	return mi


static func create_coin_token(target_radius: float, target_height: float, coin_mat: Material = null) -> MeshInstance3D:
	var mi := _make_instance("coin_token.glb", true)
	if mi == null:
		return null
	mi.name = "CoinTokenMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	mi.scale = Vector3(
		(target_radius * 2.0) / maxf(0.001, aabb.size.x),
		target_height / maxf(0.001, aabb.size.y),
		(target_radius * 2.0) / maxf(0.001, aabb.size.z)
	)
	if coin_mat != null:
		mi.material_override = coin_mat
	return mi


static func create_rps_prop(choice_type: String, target_span: float) -> MeshInstance3D:
	var fname := "rps_rock.glb"
	match choice_type:
		"paper": fname = "rps_paper.glb"
		"cutter", "scissors": fname = "rps_scissors.glb"
		_: fname = "rps_rock.glb"
	var mi := _make_instance(fname, true)
	if mi == null:
		return null
	mi.name = "RPSProp_%s" % choice_type
	var aabb: AABB = mi.mesh.get_aabb()
	var max_dim: float = maxf(0.001, maxf(aabb.size.x, aabb.size.z))
	var s: float = target_span / max_dim
	mi.scale = Vector3(s, s, s)
	return mi


# ==============================================================================
# PHASE 3 MOBILE HELPERS (Cafe Lounge Hero Props, Monopoly Tokens, Rewards)
# ==============================================================================

static func create_cafe_abajour(target_height: float, brass_mat: Material = null, shade_mat: Material = null) -> MeshInstance3D:
	var mi := _make_instance("cafe_abajour_lamp.glb", true)
	if mi == null:
		return null
	mi.name = "CafeAbajourMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	var s: float = target_height / maxf(0.001, aabb.size.y)
	mi.scale = Vector3(s, s, s)
	if brass_mat != null:
		mi.set_surface_override_material(get_surface_index("cafe_abajour_lamp.glb", "LampBrass", 0), brass_mat)
	if shade_mat != null:
		mi.set_surface_override_material(get_surface_index("cafe_abajour_lamp.glb", "LampShade", 1), shade_mat)
	return mi


static func create_cafe_lantern(target_height: float, brass_mat: Material = null, glass_mat: Material = null) -> MeshInstance3D:
	var mi := _make_instance("cafe_lantern.glb", true)
	if mi == null:
		return null
	mi.name = "CafeLanternMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	var s: float = target_height / maxf(0.001, aabb.size.y)
	mi.scale = Vector3(s, s, s)
	if brass_mat != null:
		mi.set_surface_override_material(get_surface_index("cafe_lantern.glb", "LanternBrass", 0), brass_mat)
	if glass_mat != null:
		mi.set_surface_override_material(get_surface_index("cafe_lantern.glb", "LanternGlass", 1), glass_mat)
	return mi


static func create_cafe_teacup(target_height: float, cup_mat: Material = null, saucer_mat: Material = null) -> MeshInstance3D:
	var mi := _make_instance("cafe_teacup.glb", true)
	if mi == null:
		return null
	mi.name = "CafeTeacupMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	var s: float = target_height / maxf(0.001, aabb.size.y)
	mi.scale = Vector3(s, s, s)
	if cup_mat != null:
		mi.set_surface_override_material(get_surface_index("cafe_teacup.glb", "CupBody", 0), cup_mat)
	if saucer_mat != null:
		mi.set_surface_override_material(get_surface_index("cafe_teacup.glb", "SaucerBrass", 1), saucer_mat)
	return mi


static func create_cafe_teapot(target_height: float, pot_mat: Material = null) -> MeshInstance3D:
	var mi := _make_instance("cafe_teapot.glb", true)
	if mi == null:
		return null
	mi.name = "CafeTeapotMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	var s: float = target_height / maxf(0.001, aabb.size.y)
	mi.scale = Vector3(s, s, s)
	if pot_mat != null:
		mi.material_override = pot_mat
	return mi


static func create_cafe_samovar(target_height: float, brass_mat: Material = null, dark_mat: Material = null) -> MeshInstance3D:
	var mi := _make_instance("cafe_samovar.glb", true)
	if mi == null:
		return null
	mi.name = "CafeSamovarMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	var s: float = target_height / maxf(0.001, aabb.size.y)
	mi.scale = Vector3(s, s, s)
	if brass_mat != null:
		mi.set_surface_override_material(get_surface_index("cafe_samovar.glb", "BrassBody", 0), brass_mat)
	if dark_mat != null:
		mi.set_surface_override_material(get_surface_index("cafe_samovar.glb", "AccentDark", 1), dark_mat)
	return mi


static func create_cafe_hourglass(target_height: float, brass_mat: Material = null, glass_mat: Material = null) -> MeshInstance3D:
	var mi := _make_instance("cafe_hourglass.glb", true)
	if mi == null:
		return null
	mi.name = "CafeHourglassMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	var s: float = target_height / maxf(0.001, aabb.size.y)
	mi.scale = Vector3(s, s, s)
	if brass_mat != null:
		mi.set_surface_override_material(get_surface_index("cafe_hourglass.glb", "HourglassBrass", 0), brass_mat)
	if glass_mat != null:
		mi.set_surface_override_material(get_surface_index("cafe_hourglass.glb", "HourglassGlass", 1), glass_mat)
	return mi


static func create_cafe_book(target_size: Vector3, cover_mat: Material = null, pages_mat: Material = null) -> MeshInstance3D:
	var mi := _make_instance("cafe_book.glb", true)
	if mi == null:
		return null
	mi.name = "CafeBookMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	mi.scale = Vector3(
		target_size.x / maxf(0.001, aabb.size.x),
		target_size.y / maxf(0.001, aabb.size.y),
		target_size.z / maxf(0.001, aabb.size.z)
	)
	if cover_mat != null:
		mi.set_surface_override_material(get_surface_index("cafe_book.glb", "BookCover", 0), cover_mat)
	if pages_mat != null:
		mi.set_surface_override_material(get_surface_index("cafe_book.glb", "BookPages", 1), pages_mat)
	return mi


static func create_monopoly_token(gamer_id: int, target_height: float, body_mat: Material, trim_mat: Material = null) -> MeshInstance3D:
	match gamer_id:
		1:
			var hat := _make_instance("monopoly_hat.glb", true)
			if hat != null:
				hat.name = "Token_Hat"
				var s: float = target_height / maxf(0.001, hat.mesh.get_aabb().size.y)
				hat.scale = Vector3(s * 0.9, s * 0.9, s * 0.9)
				if body_mat != null:
					hat.material_override = body_mat
				return hat
		2:
			var car := _make_instance("monopoly_car.glb", true)
			if car != null:
				car.name = "Token_Car"
				var s: float = target_height / maxf(0.001, car.mesh.get_aabb().size.y)
				car.scale = Vector3(s * 0.72, s * 0.72, s * 0.72)
				if body_mat != null:
					car.material_override = body_mat
				return car
		3:
			var ship := _make_instance("monopoly_ship.glb", true)
			if ship != null:
				ship.name = "Token_Ship"
				var s: float = target_height / maxf(0.001, ship.mesh.get_aabb().size.y)
				ship.scale = Vector3(s * 0.85, s * 0.85, s * 0.85)
				if body_mat != null:
					ship.material_override = body_mat
				return ship
	return create_royal_pawn(target_height, body_mat, trim_mat)


static func create_card_deck(target_size: Vector3, back_mat: Material = null, edge_mat: Material = null) -> MeshInstance3D:
	var mi := _make_instance("card_deck.glb", true)
	if mi == null:
		return null
	mi.name = "CardDeckMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	mi.scale = Vector3(
		target_size.x / maxf(0.001, aabb.size.x),
		target_size.y / maxf(0.001, aabb.size.y),
		target_size.z / maxf(0.001, aabb.size.z)
	)
	if back_mat != null:
		mi.set_surface_override_material(get_surface_index("card_deck.glb", "CardBack", 0), back_mat)
	if edge_mat != null:
		mi.set_surface_override_material(get_surface_index("card_deck.glb", "CardEdge", 1), edge_mat)
	return mi


static func create_trophy_cup(target_height: float, gold_mat: Material = null) -> MeshInstance3D:
	var mi := _make_instance("trophy_cup.glb", true)
	if mi == null:
		return null
	mi.name = "TrophyCupMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	var s: float = target_height / maxf(0.001, aabb.size.y)
	mi.scale = Vector3(s, s, s)
	if gold_mat != null:
		mi.material_override = gold_mat
	return mi


static func create_reward_chest(target_width: float, wood_mat: Material = null, brass_mat: Material = null) -> MeshInstance3D:
	var mi := _make_instance("reward_chest.glb", true)
	if mi == null:
		return null
	mi.name = "RewardChestMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	var s: float = target_width / maxf(0.001, aabb.size.x)
	mi.scale = Vector3(s, s, s)
	if wood_mat != null:
		mi.set_surface_override_material(get_surface_index("reward_chest.glb", "ChestWood", 0), wood_mat)
	if brass_mat != null:
		mi.set_surface_override_material(get_surface_index("reward_chest.glb", "ChestBrass", 1), brass_mat)
	return mi


static func create_doubling_cube(target_size: float, mat: Material = null) -> MeshInstance3D:
	var mi := _make_instance("doubling_cube.glb", true)
	if mi == null:
		return null
	mi.name = "DoublingCubeMesh"
	var aabb: AABB = mi.mesh.get_aabb()
	var s: float = target_size / maxf(0.001, aabb.size.x)
	mi.scale = Vector3(s, s, s)
	if mat != null:
		mi.material_override = mat
	return mi
