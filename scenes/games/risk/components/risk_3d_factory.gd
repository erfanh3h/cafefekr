class_name Risk3DFactory
extends RefCounted

# ==============================================================================
# RISK STRIKE — CAFE FEKR 3D WAR-ROOM TABLETOP & SCULPTED CONTINENT BUILDER
# - Sits directly on the global Cafe Fekr green felt tabletop (no redundant outer table slab)
# - Sculpted multi-tier 3D Continent Islands with citadel keeps, garrison stacks & rotating crowns
# - Interactive 3D Continent & Strategy Decks + Interactive 3D Battle Dice Arena
# - Dynamic 3D Tactical Attack Arc between source and target continents
# ==============================================================================

const MAP_WIDTH: float = 1.14
const MAP_LENGTH: float = 0.76
const MAP_TEXTURE_PATH: String = "res://assets/models/mobile/textures/risk_world_map.png"

# Anchored directly over the painted continents of risk_world_map.png (3:2 equirectangular art)
# Mapping: X = (u - 0.5) * MAP_WIDTH, Z = (v - 0.5) * MAP_LENGTH
const CONTINENT_META: Dictionary = {
	"NorthAmerica": {
		"fa": "آمریکای شمالی",
		"pos": Vector3(-0.348, 0.062, -0.106),
		"radius": 0.052,
		"domination": 6,
	},
	"Europe": {
		"fa": "اروپا",
		"pos": Vector3(0.055, 0.062, -0.125),
		"radius": 0.050,
		"domination": 5,
	},
	"Asia": {
		"fa": "آسیا",
		"pos": Vector3(0.306, 0.062, -0.095),
		"radius": 0.056,
		"domination": 8,
	},
	"SouthAmerica": {
		"fa": "آمریکای جنوبی",
		"pos": Vector3(-0.234, 0.062, 0.130),
		"radius": 0.049,
		"domination": 3,
	},
	"Africa": {
		"fa": "آفریقا",
		"pos": Vector3(0.017, 0.062, 0.062),
		"radius": 0.051,
		"domination": 4,
	},
	"Australia": {
		"fa": "اقیانوسیه",
		"pos": Vector3(0.400, 0.062, 0.175),
		"radius": 0.047,
		"domination": 3,
	},
}

# Stylized real-world continent polygon outlines (local XZ coordinates, scaled around origin)
const CONTINENT_SHAPES: Dictionary = {
	"NorthAmerica": [
		Vector2(-0.145, -0.075), Vector2(-0.095, -0.105), Vector2(0.015, -0.110),
		Vector2(0.095, -0.088), Vector2(0.122, -0.042), Vector2(0.092, 0.008),
		Vector2(0.055, 0.048), Vector2(0.042, 0.092), Vector2(0.012, 0.115),
		Vector2(-0.018, 0.090), Vector2(-0.036, 0.048), Vector2(-0.082, 0.026),
		Vector2(-0.120, -0.005), Vector2(-0.148, -0.042),
	],
	"SouthAmerica": [
		Vector2(-0.055, -0.100), Vector2(0.012, -0.108), Vector2(0.072, -0.068),
		Vector2(0.098, -0.015), Vector2(0.076, 0.042), Vector2(0.038, 0.088),
		Vector2(-0.006, 0.122), Vector2(-0.036, 0.105), Vector2(-0.046, 0.048),
		Vector2(-0.068, -0.005), Vector2(-0.082, -0.055),
	],
	"Europe": [
		Vector2(-0.105, -0.035), Vector2(-0.068, -0.088), Vector2(0.005, -0.102),
		Vector2(0.086, -0.082), Vector2(0.108, -0.020), Vector2(0.088, 0.045),
		Vector2(0.035, 0.072), Vector2(-0.028, 0.080), Vector2(-0.086, 0.062),
		Vector2(-0.112, 0.018),
	],
	"Africa": [
		Vector2(-0.102, -0.075), Vector2(-0.040, -0.105), Vector2(0.045, -0.098),
		Vector2(0.102, -0.052), Vector2(0.116, 0.005), Vector2(0.082, 0.062),
		Vector2(0.042, 0.108), Vector2(-0.002, 0.125), Vector2(-0.040, 0.092),
		Vector2(-0.058, 0.032), Vector2(-0.098, 0.002), Vector2(-0.115, -0.040),
	],
	"Asia": [
		Vector2(-0.145, -0.078), Vector2(-0.065, -0.112), Vector2(0.052, -0.115),
		Vector2(0.148, -0.085), Vector2(0.168, -0.022), Vector2(0.132, 0.042),
		Vector2(0.078, 0.082), Vector2(0.018, 0.092), Vector2(-0.025, 0.055),
		Vector2(-0.072, 0.082), Vector2(-0.118, 0.042), Vector2(-0.148, -0.010),
	],
	"Australia": [
		Vector2(-0.098, -0.032), Vector2(-0.045, -0.082), Vector2(0.042, -0.085),
		Vector2(0.098, -0.042), Vector2(0.105, 0.028), Vector2(0.062, 0.075),
		Vector2(-0.012, 0.085), Vector2(-0.076, 0.060), Vector2(-0.105, 0.015),
	],
}

static var _continent_extruded_cache: Dictionary = {}

static func _get_extruded_continent_mesh(c_id: String, scale_xz: float, height: float) -> ArrayMesh:
	var key: String = "%s_%.3f_%.4f" % [c_id, scale_xz, height]
	if _continent_extruded_cache.has(key):
		return _continent_extruded_cache[key]
	var pts_raw: Array = CONTINENT_SHAPES.get(c_id, [])
	if pts_raw.size() < 3:
		return null
	var poly := PackedVector2Array()
	for v: Variant in pts_raw:
		poly.append((v as Vector2) * scale_xz)
	var tris: PackedInt32Array = Geometry2D.triangulate_polygon(poly)
	if tris.is_empty():
		return null

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y_top: float = height * 0.5
	var y_bot: float = -height * 0.5

	# Top cap (+Y)
	for ti: int in range(0, tris.size(), 3):
		var a: Vector2 = poly[tris[ti]]
		var b: Vector2 = poly[tris[ti + 1]]
		var c: Vector2 = poly[tris[ti + 2]]
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(a.x, y_top, a.y))
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(c.x, y_top, c.y))
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(b.x, y_top, b.y))

	# Beveled/vertical outer coastal cliff walls
	var n_pts: int = poly.size()
	for i: int in range(n_pts):
		var p0: Vector2 = poly[i]
		var p1: Vector2 = poly[(i + 1) % n_pts]
		var edge: Vector2 = (p1 - p0).normalized()
		var out_n := Vector3(edge.y, 0.0, -edge.x).normalized()
		var v0t := Vector3(p0.x, y_top, p0.y)
		var v1t := Vector3(p1.x, y_top, p1.y)
		var v0b := Vector3(p0.x * 1.03, y_bot, p0.y * 1.03)
		var v1b := Vector3(p1.x * 1.03, y_bot, p1.y * 1.03)
		st.set_normal(out_n)
		st.add_vertex(v0t)
		st.set_normal(out_n)
		st.add_vertex(v1t)
		st.set_normal(out_n)
		st.add_vertex(v1b)

		st.set_normal(out_n)
		st.add_vertex(v0t)
		st.set_normal(out_n)
		st.add_vertex(v1b)
		st.set_normal(out_n)
		st.add_vertex(v0b)

	var mesh: ArrayMesh = st.commit()
	_continent_extruded_cache[key] = mesh
	return mesh

const CONTINENT_ADJACENCY: Dictionary = {
	"NorthAmerica": ["SouthAmerica", "Europe", "Asia"],
	"SouthAmerica": ["NorthAmerica", "Africa"],
	"Europe": ["NorthAmerica", "Africa", "Asia"],
	"Africa": ["SouthAmerica", "Europe", "Asia"],
	"Asia": ["NorthAmerica", "Europe", "Africa", "Australia"],
	"Australia": ["Asia"],
}

const STRATEGY_META: Dictionary = {
	"Army": {
		"fa": "ارتش کمکی",
		"icon": "⚔️",
		"short": "تاس + سپر / ۱ قاره",
		"desc": "در نبرد به سقف تاس (۳ حمله / ۲ دفاع) کمک کرده و سپر تلفات می‌شود؛ خارج از نبرد ۱ کارت قاره می‌کشد.",
		"color": Color(0.82, 0.24, 0.22),
		"needs_target_player": false,
		"needs_target_continent": false,
		"combat_only": false,
	},
	"Backup": {
		"fa": "پشتیبانی لجستیک",
		"icon": "📦",
		"short": "دریافت ۲ کارت قاره",
		"desc": "فوراً ۲ کارت قاره از دسته به دست شما اضافه می‌کند.",
		"color": Color(0.20, 0.56, 0.82),
		"needs_target_player": false,
		"needs_target_continent": false,
		"combat_only": false,
	},
	"Expand": {
		"fa": "پیشروی سریع",
		"icon": "🧭",
		"short": "۱ قاره + حمله آزاد",
		"desc": "۱ کارت قاره می‌کشد و تا پایان نوبت محدودیت هم‌مرزی قاره‌ها را برمی‌دارد.",
		"color": Color(0.18, 0.66, 0.42),
		"needs_target_player": false,
		"needs_target_continent": false,
		"combat_only": false,
	},
	"Bomb": {
		"fa": "بمباران تاکتیکی",
		"icon": "💣",
		"short": "حذف ۲ استراتژی حریف",
		"desc": "تا ۲ کارت استراتژی (یا ۱ کارت قاره) از دست حریف انتخابی حذف می‌کند.",
		"color": Color(0.86, 0.44, 0.16),
		"needs_target_player": true,
		"needs_target_continent": false,
		"combat_only": false,
	},
	"Destroy": {
		"fa": "تخریب پایگاه",
		"icon": "💥",
		"short": "حذف ۱ کارت قاره حریف",
		"desc": "۱ کارت قاره مشخص از قاره‌های حریف انتخابی را نابود می‌کند.",
		"color": Color(0.78, 0.20, 0.34),
		"needs_target_player": true,
		"needs_target_continent": true,
		"combat_only": false,
	},
	"Spy": {
		"fa": "جاسوس نفوذی",
		"icon": "🕵️",
		"short": "سرقت ۱ کارت از حریف",
		"desc": "۱ کارت تصادفی از دست حریف انتخابی سرقت کرده و به دست شما می‌دهد.",
		"color": Color(0.54, 0.28, 0.78),
		"needs_target_player": true,
		"needs_target_continent": false,
		"combat_only": false,
	},
	"Canon": {
		"fa": "توپخانه سنگین",
		"icon": "🎯",
		"short": "+۱ به بالاترین تاس",
		"desc": "در حمله یا دفاع به بالاترین تاس شما در نبرد +۱ امتیاز اضافه می‌کند.",
		"color": Color(0.84, 0.64, 0.18),
		"needs_target_player": false,
		"needs_target_continent": false,
		"combat_only": false,
	},
	"Cancel": {
		"fa": "لغو تهاجم",
		"icon": "🛡️",
		"short": "لغو فوری حمله حریف",
		"desc": "در زمان دفاع، حمله فعلی دشمن را فوراً و بدون تلفات لغو می‌کند.",
		"color": Color(0.20, 0.68, 0.74),
		"needs_target_player": false,
		"needs_target_continent": false,
		"combat_only": true,
	},
}

static func disable_shadows_recursive(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ch: Node in node.get_children():
		disable_shadows_recursive(ch)


static func fa_digits(input: Variant) -> String:
	var s: String = str(input)
	var en: Array[String] = ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"]
	var fa: Array[String] = ["۰", "۱", "۲", "۳", "۴", "۵", "۶", "۷", "۸", "۹"]
	for i: int in range(10):
		s = s.replace(en[i], fa[i])
	return s

static var _cached_risk_die_meshes: Dictionary = {}
static var _cached_domination_meshes: Dictionary = {}

static func build_tabletop_and_board_frame(parent: Node3D, mats: Dictionary, font: Font) -> Dictionary:
	var refs: Dictionary = {}
	var root: Node3D = Node3D.new()
	root.name = "TableAndBoardArchitecture"
	parent.add_child(root)
	refs["root"] = root

	var y_felt: float = 0.059

	# 1. Carved Royal Walnut & Brass World Map Frame (3:2 ratio matching risk_world_map.png)
	var frame_root: Node3D = Node3D.new()
	frame_root.name = "WarMapFrame"
	root.add_child(frame_root)

	# Outer walnut wooden map board plinth under the illustrated world map
	var map_plinth: MeshInstance3D = MeshInstance3D.new()
	var mp_bm: BoxMesh = BoxMesh.new()
	mp_bm.size = Vector3(1.22, 0.005, 0.84)
	mp_bm.material = mats["walnut"]
	map_plinth.mesh = mp_bm
	map_plinth.position = Vector3(0.0, y_felt - 0.001, 0.0)
	map_plinth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	frame_root.add_child(map_plinth)

	# Dark recessed inner shadow molding framing the teal ocean canvas
	var inner_mat: Material = mats["charcoal"]
	var inner_molding: Array[Dictionary] = [
		{"pos": Vector3(0.0, y_felt + 0.0028, -0.376), "size": Vector3(1.150, 0.004, 0.008)},
		{"pos": Vector3(0.0, y_felt + 0.0028, 0.376), "size": Vector3(1.150, 0.004, 0.008)},
		{"pos": Vector3(-0.570, y_felt + 0.0028, 0.0), "size": Vector3(0.008, 0.004, 0.760)},
		{"pos": Vector3(0.570, y_felt + 0.0028, 0.0), "size": Vector3(0.008, 0.004, 0.760)},
	]
	for mspec: Dictionary in inner_molding:
		var im_mi := MeshInstance3D.new()
		var im_bm := BoxMesh.new()
		im_bm.size = mspec["size"]
		im_bm.material = inner_mat
		im_mi.mesh = im_bm
		im_mi.position = mspec["pos"]
		im_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		frame_root.add_child(im_mi)

	var bezel_specs: Array[Dictionary] = [
		{"pos": Vector3(0.0, y_felt + 0.0042, -0.388), "size": Vector3(1.178, 0.008, 0.016)},
		{"pos": Vector3(0.0, y_felt + 0.0042, 0.388), "size": Vector3(1.178, 0.008, 0.016)},
		{"pos": Vector3(-0.581, y_felt + 0.0042, 0.0), "size": Vector3(0.016, 0.008, 0.792)},
		{"pos": Vector3(0.581, y_felt + 0.0042, 0.0), "size": Vector3(0.016, 0.008, 0.792)},
	]
	for bspec: Dictionary in bezel_specs:
		var bz_mi: MeshInstance3D = MeshInstance3D.new()
		var bz_bm: BoxMesh = BoxMesh.new()
		bz_bm.size = bspec["size"]
		bz_bm.material = mats["brass"]
		bz_mi.mesh = bz_bm
		bz_mi.position = bspec["pos"]
		bz_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		frame_root.add_child(bz_mi)

	# 4 Corner Brass Bolsters + Gold Rivets around the War-Map Perimeter
	for cx: float in [-0.581, 0.581]:
		for cz: float in [-0.388, 0.388]:
			var bolster: MeshInstance3D = MeshInstance3D.new()
			var bl_cyl: CylinderMesh = CylinderMesh.new()
			bl_cyl.top_radius = 0.019
			bl_cyl.bottom_radius = 0.023
			bl_cyl.height = 0.010
			bl_cyl.radial_segments = 12
			bl_cyl.material = mats["bronze"]
			bolster.mesh = bl_cyl
			bolster.position = Vector3(cx, y_felt + 0.005, cz)
			bolster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			frame_root.add_child(bolster)
			var rivet := MeshInstance3D.new()
			var rv_cyl := CylinderMesh.new()
			rv_cyl.top_radius = 0.008
			rv_cyl.bottom_radius = 0.009
			rv_cyl.height = 0.012
			rv_cyl.radial_segments = 10
			rv_cyl.material = mats["gold"]
			rivet.mesh = rv_cyl
			rivet.position = Vector3(cx, y_felt + 0.006, cz)
			rivet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			frame_root.add_child(rivet)
	BaseGameBoard.bake_and_replace_static_meshes(frame_root, "BakedWarMapFrame", true)

	# 2. Illustrated Vintage World Map Canvas (sibling of frame_root so UVs/texture are never baked)
	var world_map_mi: MeshInstance3D = MeshInstance3D.new()
	world_map_mi.name = "WorldMapSurface"
	var map_qm: QuadMesh = QuadMesh.new()
	map_qm.size = Vector2(MAP_WIDTH, MAP_LENGTH)
	world_map_mi.mesh = map_qm
	var map_mat: StandardMaterial3D = null
	if ResourceLoader.exists(MAP_TEXTURE_PATH):
		var map_tex: Texture2D = load(MAP_TEXTURE_PATH) as Texture2D
		if map_tex != null:
			map_mat = StandardMaterial3D.new()
			map_mat.albedo_texture = map_tex
			map_mat.albedo_color = Color(1.0, 0.99, 0.96)
			map_mat.roughness = 0.74
			map_mat.metallic = 0.02
			map_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	world_map_mi.material_override = map_mat if map_mat != null else mats.get("ocean_bed", mats["emerald_velvet"])
	world_map_mi.position = Vector3(0.0, y_felt + 0.0022, 0.0)
	world_map_mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	world_map_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(world_map_mi)
	refs["world_map"] = world_map_mi

	# 3. Interactive 3D Dice Rolling Tray (Hidden outside combat; pops up over map center during rolls!)
	var dice_arena: Node3D = Node3D.new()
	dice_arena.name = "CentralDiceArena"
	dice_arena.position = Vector3(0.0, 0.125, 0.02)
	dice_arena.scale = Vector3(1.0, 1.0, 1.0)
	dice_arena.visible = false
	root.add_child(dice_arena)
	refs["dice_arena"] = dice_arena

	var arena_base: Node3D = Node3D.new()
	arena_base.name = "ArenaBase"
	dice_arena.add_child(arena_base)

	var arena_rim: MeshInstance3D = MeshInstance3D.new()
	var ar_cyl: CylinderMesh = CylinderMesh.new()
	ar_cyl.top_radius = 0.148
	ar_cyl.bottom_radius = 0.158
	ar_cyl.height = 0.016
	ar_cyl.radial_segments = 16 if HudTheme.is_mobile() else 20
	ar_cyl.material = mats["bronze"]
	arena_rim.mesh = ar_cyl
	arena_rim.position = Vector3(0.0, 0.008, 0.0)
	arena_base.add_child(arena_rim)

	var arena_bed: MeshInstance3D = MeshInstance3D.new()
	var ab_cyl: CylinderMesh = CylinderMesh.new()
	ab_cyl.top_radius = 0.134
	ab_cyl.bottom_radius = 0.134
	ab_cyl.height = 0.018
	ab_cyl.radial_segments = 16 if HudTheme.is_mobile() else 20
	ab_cyl.material = mats["emerald_velvet"]
	arena_bed.mesh = ab_cyl
	arena_bed.position = Vector3(0.0, 0.009, 0.0)
	arena_base.add_child(arena_bed)
	BaseGameBoard.bake_and_replace_static_meshes(arena_base, "BakedDiceArenaBase", true)

	if not HudTheme.is_mobile():
		var dice_light: OmniLight3D = OmniLight3D.new()
		dice_light.name = "DiceSpotlight"
		dice_light.light_color = Color(1.0, 0.95, 0.82)
		dice_light.light_energy = 1.15
		dice_light.omni_range = 0.65
		dice_light.position = Vector3(0.0, 0.24, 0.0)
		dice_arena.add_child(dice_light)

	var dice_area: Area3D = Area3D.new()
	dice_area.name = "DiceArenaHitArea"
	dice_area.set_meta("interact_type", "dice_arena")
	var dice_col: CollisionShape3D = CollisionShape3D.new()
	var dice_cyl: CylinderShape3D = CylinderShape3D.new()
	dice_cyl.radius = 0.16
	dice_cyl.height = 0.08
	dice_col.shape = dice_cyl
	dice_col.position = Vector3(0.0, 0.03, 0.0)
	dice_area.add_child(dice_col)
	dice_arena.add_child(dice_area)

	# 4. Left & Right Interactive 3D Draw Decks in the Upper Command Bay (clears Z=-0.42 frame edge!)
	refs["continent_deck"] = _build_draw_deck(
		root,
		Vector3(-0.40, y_felt + 0.003, -0.535),
		"continent",
		"دسته قاره 🗺️",
		Color(0.12, 0.48, 0.30),
		mats,
		font
	)
	refs["strategy_deck"] = _build_draw_deck(
		root,
		Vector3(0.40, y_felt + 0.003, -0.535),
		"strategy",
		"دسته استراتژی ⚡",
		Color(0.58, 0.16, 0.18),
		mats,
		font
	)

	# 5. Outer clutter props intentionally omitted for maximum tabletop clarity & 3-4P seat breathing room
	return refs

static func _build_compass_rose_inlay(parent: Node3D, pos: Vector3, radius: float, mats: Dictionary) -> void:
	var comp: Node3D = Node3D.new()
	comp.position = pos
	parent.add_child(comp)

	var ring: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = radius * 0.78
	torus.outer_radius = radius * 0.90
	torus.rings = 24
	torus.ring_segments = 8
	torus.material = mats.get("ocean_line", mats["brass"])
	ring.mesh = torus
	ring.scale = Vector3(1.0, 0.25, 1.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	comp.add_child(ring)

	for rot_deg: float in [0.0, 45.0]:
		for axis: float in [0.0, 90.0]:
			var needle: MeshInstance3D = MeshInstance3D.new()
			var nb: BoxMesh = BoxMesh.new()
			nb.size = Vector3(radius * (1.7 if rot_deg == 0.0 else 1.25), 0.0009, 0.0032)
			nb.material = mats.get("ocean_line", mats["brass"])
			needle.mesh = nb
			needle.rotation_degrees.y = rot_deg + axis
			needle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			comp.add_child(needle)

	var center_gem: MeshInstance3D = MeshInstance3D.new()
	var cg_cyl: CylinderMesh = CylinderMesh.new()
	cg_cyl.top_radius = radius * 0.16
	cg_cyl.bottom_radius = radius * 0.20
	cg_cyl.height = 0.0022
	cg_cyl.radial_segments = 12
	cg_cyl.material = mats["bronze"]
	center_gem.mesh = cg_cyl
	center_gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	comp.add_child(center_gem)

static func _build_war_room_surround_props(parent: Node3D, mats: Dictionary, y_felt: float) -> void:
	var props: Node3D = Node3D.new()
	props.name = "WarRoomSurroundProps"
	parent.add_child(props)

	# Western Flank: Brass Naval Spyglass on the Felt
	var spy: Node3D = Node3D.new()
	spy.position = Vector3(-0.615, y_felt + 0.014, 0.24)
	spy.rotation_degrees.y = -28.0
	props.add_child(spy)
	var tube_specs: Array[Dictionary] = [
		{"z": -0.036, "r": 0.010, "h": 0.064, "m": "brass"},
		{"z": 0.012, "r": 0.0135, "h": 0.068, "m": "leather"},
		{"z": 0.058, "r": 0.0165, "h": 0.052, "m": "brass"},
	]
	for tspec: Dictionary in tube_specs:
		var seg: MeshInstance3D = MeshInstance3D.new()
		var sc: CylinderMesh = CylinderMesh.new()
		sc.top_radius = tspec["r"]
		sc.bottom_radius = tspec["r"]
		sc.height = tspec["h"]
		sc.radial_segments = 12
		sc.material = mats[tspec["m"]]
		seg.mesh = sc
		seg.position = Vector3(0.0, 0.0, tspec["z"])
		seg.rotation_degrees.x = 90.0
		spy.add_child(seg)

	# Eastern Flank: Miniature Brass & Iron Field Cannon
	var cannon: Node3D = Node3D.new()
	cannon.position = Vector3(0.615, y_felt + 0.002, 0.24)
	cannon.rotation_degrees.y = 68.0
	props.add_child(cannon)

	var carriage: MeshInstance3D = MeshInstance3D.new()
	var car_bm: BoxMesh = BoxMesh.new()
	car_bm.size = Vector3(0.034, 0.014, 0.082)
	car_bm.material = mats["dark_wood"]
	carriage.mesh = car_bm
	carriage.position = Vector3(0.0, 0.011, 0.0)
	cannon.add_child(carriage)

	for wx: float in [-0.022, 0.022]:
		var wheel: MeshInstance3D = MeshInstance3D.new()
		var w_c: CylinderMesh = CylinderMesh.new()
		w_c.top_radius = 0.019
		w_c.bottom_radius = 0.019
		w_c.height = 0.007
		w_c.radial_segments = 12
		w_c.material = mats["bronze"]
		wheel.mesh = w_c
		wheel.position = Vector3(wx, 0.019, 0.012)
		wheel.rotation_degrees.z = 90.0
		cannon.add_child(wheel)

	var barrel: MeshInstance3D = MeshInstance3D.new()
	var br_cyl: CylinderMesh = CylinderMesh.new()
	br_cyl.top_radius = 0.011
	br_cyl.bottom_radius = 0.016
	br_cyl.height = 0.110
	br_cyl.radial_segments = 14
	br_cyl.material = mats.get("iron", mats["charcoal"])
	barrel.mesh = br_cyl
	barrel.position = Vector3(0.0, 0.030, -0.010)
	barrel.rotation_degrees = Vector3(82.0, 0.0, 0.0)
	cannon.add_child(barrel)
	BaseGameBoard.bake_and_replace_static_meshes(props, "BakedWarRoomProps", true)

static func _build_draw_deck(
	parent: Node3D,
	pos: Vector3,
	deck_type: String,
	title_fa: String,
	back_col: Color,
	mats: Dictionary,
	font: Font
) -> Dictionary:
	var deck_root: Node3D = Node3D.new()
	deck_root.name = "Deck_" + deck_type
	deck_root.position = pos
	parent.add_child(deck_root)

	# Sleek Walnut & Brass Card Shoe Tray (matches war-room board frame)
	var tray_mi: MeshInstance3D = MeshInstance3D.new()
	var tray_bm: BoxMesh = BoxMesh.new()
	tray_bm.size = Vector3(0.144, 0.0055, 0.114)
	tray_bm.material = mats["walnut"]
	tray_mi.mesh = tray_bm
	tray_mi.position = Vector3(0.0, 0.0028, 0.0)
	tray_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	deck_root.add_child(tray_mi)

	var tray_rim: MeshInstance3D = MeshInstance3D.new()
	var tr_bm: BoxMesh = BoxMesh.new()
	tr_bm.size = Vector3(0.148, 0.0038, 0.118)
	tr_bm.material = mats["bronze"]
	tray_rim.mesh = tr_bm
	tray_rim.position = Vector3(0.0, 0.0018, 0.0)
	tray_rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	deck_root.add_child(tray_rim)

	var stack_node: Node3D = Node3D.new()
	stack_node.name = "CardStackVisual"
	deck_root.add_child(stack_node)

	var top_mat: StandardMaterial3D = StandardMaterial3D.new()
	top_mat.albedo_color = back_col
	top_mat.roughness = 0.34
	top_mat.metallic = 0.14

	var card_layers: Array = []
	for i: int in range(8):
		var layer_mi: MeshInstance3D = MeshInstance3D.new()
		var layer_bm: BoxMesh = BoxMesh.new()
		layer_bm.size = Vector3(0.124, 0.0022, 0.096)
		layer_bm.material = mats["parchment"] if i < 7 else top_mat
		layer_mi.mesh = layer_bm
		layer_mi.position = Vector3(0.0, 0.0065 + float(i) * 0.0022, 0.0)
		layer_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stack_node.add_child(layer_mi)
		if i == 7:
			# Crisp framed top card surface (real back_risk.png for Strategy, emerald-gold compass tile for Continent)
			var gold_frame := MeshInstance3D.new()
			var gf_bm := BoxMesh.new()
			gf_bm.size = Vector3(0.118, 0.0008, 0.090)
			gf_bm.material = mats["gold"]
			gold_frame.mesh = gf_bm
			gold_frame.position = Vector3(0.0, 0.0013, 0.0)
			gold_frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			layer_mi.add_child(gold_frame)

			if deck_type == "strategy" and ResourceLoader.exists("res://assets/images/cards/back_risk.png"):
				var rb_tex := load("res://assets/images/cards/back_risk.png") as Texture2D
				if rb_tex != null:
					var rb_mat := StandardMaterial3D.new()
					rb_mat.albedo_texture = rb_tex
					rb_mat.roughness = 0.30
					var rb_mi := MeshInstance3D.new()
					var rb_qm := QuadMesh.new()
					rb_qm.size = Vector2(0.088, 0.116)
					rb_mi.mesh = rb_qm
					rb_mi.material_override = rb_mat
					rb_mi.position = Vector3(0.0, 0.0019, 0.0)
					rb_mi.rotation_degrees = Vector3(-90.0, 90.0, 0.0)
					rb_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					layer_mi.add_child(rb_mi)
			elif deck_type == "continent":
				var c_face := MeshInstance3D.new()
				var cf_bm := BoxMesh.new()
				cf_bm.size = Vector3(0.110, 0.0008, 0.082)
				cf_bm.material = top_mat
				c_face.mesh = cf_bm
				c_face.position = Vector3(0.0, 0.0018, 0.0)
				c_face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				layer_mi.add_child(c_face)

				var emblem := MeshInstance3D.new()
				var em_tor := TorusMesh.new()
				em_tor.inner_radius = 0.018
				em_tor.outer_radius = 0.022
				em_tor.rings = 16
				em_tor.ring_segments = 8
				em_tor.material = mats["gold"]
				emblem.mesh = em_tor
				emblem.position = Vector3(0.0, 0.0025, 0.0)
				emblem.scale = Vector3(1.0, 0.35, 1.0)
				emblem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				layer_mi.add_child(emblem)

				var emblem_dot := MeshInstance3D.new()
				var ed_cyl := CylinderMesh.new()
				ed_cyl.top_radius = 0.008
				ed_cyl.bottom_radius = 0.009
				ed_cyl.height = 0.0012
				ed_cyl.radial_segments = 12
				ed_cyl.material = mats["gold"]
				emblem_dot.mesh = ed_cyl
				emblem_dot.position = Vector3(0.0, 0.0024, 0.0)
				emblem_dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				layer_mi.add_child(emblem_dot)
		card_layers.append(layer_mi)

	var glow_mi: MeshInstance3D = MeshInstance3D.new()
	var glow_bm: BoxMesh = BoxMesh.new()
	glow_bm.size = Vector3(0.158, 0.0038, 0.128)
	glow_bm.material = mats["glow_gold"]
	glow_mi.mesh = glow_bm
	glow_mi.position = Vector3(0.0, 0.0032, 0.0)
	glow_mi.visible = false
	deck_root.add_child(glow_mi)

	# Compact Corner Brass Medallion for Remaining Card Count (never obscures card art!)
	var badge_disc := MeshInstance3D.new()
	var bd_cyl := CylinderMesh.new()
	bd_cyl.top_radius = 0.020
	bd_cyl.bottom_radius = 0.022
	bd_cyl.height = 0.004
	bd_cyl.radial_segments = 16
	bd_cyl.material = mats["charcoal"]
	badge_disc.mesh = bd_cyl
	badge_disc.position = Vector3(0.048, 0.027, -0.036)
	badge_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	deck_root.add_child(badge_disc)

	var badge_rim := MeshInstance3D.new()
	var br_tor := TorusMesh.new()
	br_tor.inner_radius = 0.019
	br_tor.outer_radius = 0.0225
	br_tor.rings = 16
	br_tor.ring_segments = 8
	br_tor.material = mats["gold"]
	badge_rim.mesh = br_tor
	badge_rim.position = Vector3(0.048, 0.0285, -0.036)
	badge_rim.scale = Vector3(1.0, 0.4, 1.0)
	badge_rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	deck_root.add_child(badge_rim)

	var count_lbl: Label3D = Label3D.new()
	count_lbl.text = "۴۲"
	if font:
		count_lbl.font = font
	count_lbl.font_size = 28
	count_lbl.pixel_size = 0.00072
	count_lbl.modulate = Color(1.0, 0.94, 0.56)
	count_lbl.outline_size = 7
	count_lbl.outline_modulate = Color(0.02, 0.01, 0.01, 0.98)
	count_lbl.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	count_lbl.position = Vector3(0.048, 0.031, -0.036)
	deck_root.add_child(count_lbl)

	# Slim Dark-Obsidian Nameplate Under Deck (matches continent ribbons!)
	var plate_bg := MeshInstance3D.new()
	var pb_bm := BoxMesh.new()
	pb_bm.size = Vector3(0.118, 0.003, 0.028)
	pb_bm.material = mats["charcoal"]
	plate_bg.mesh = pb_bm
	plate_bg.position = Vector3(0.0, 0.004, 0.072)
	plate_bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	deck_root.add_child(plate_bg)

	var plate_trim := MeshInstance3D.new()
	var pt_bm := BoxMesh.new()
	pt_bm.size = Vector3(0.123, 0.002, 0.032)
	pt_bm.material = mats["bronze"]
	plate_trim.mesh = pt_bm
	plate_trim.position = Vector3(0.0, 0.003, 0.072)
	plate_trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	deck_root.add_child(plate_trim)

	var title_lbl: Label3D = Label3D.new()
	title_lbl.text = "قاره" if deck_type == "continent" else "استراتژی"
	if font:
		title_lbl.font = font
	title_lbl.font_size = 24
	title_lbl.pixel_size = 0.00070
	title_lbl.modulate = Color(0.98, 0.92, 0.72)
	title_lbl.outline_size = 6
	title_lbl.outline_modulate = Color(0.02, 0.01, 0.01, 0.98)
	title_lbl.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	title_lbl.position = Vector3(0.0, 0.007, 0.072)
	deck_root.add_child(title_lbl)

	# Generous Hitbox for Direct 3D Deck Tapping
	var area: Area3D = Area3D.new()
	area.name = "DeckHitArea"
	area.set_meta("interact_type", "deck")
	area.set_meta("deck_type", deck_type)
	var col: CollisionShape3D = CollisionShape3D.new()
	var box_shape: BoxShape3D = BoxShape3D.new()
	box_shape.size = Vector3(0.18, 0.08, 0.16)
	col.shape = box_shape
	col.position = Vector3(0.0, 0.030, 0.0)
	area.add_child(col)
	deck_root.add_child(area)

	return {
		"root": deck_root,
		"stack": stack_node,
		"layers": card_layers,
		"glow": glow_mi,
		"count_lbl": count_lbl,
		"title_lbl": title_lbl,
	}

# ==============================================================================
# REGION CONNECTORS — THIN, SUBTLE, BEHIND REGIONS, NEVER CROSSING LABELS
# ==============================================================================

static func build_sea_lane_bridges(parent: Node3D, mats: Dictionary) -> Dictionary:
	var bridges: Dictionary = {}
	var bridges_root: Node3D = Node3D.new()
	bridges_root.name = "SeaLaneBridges"
	parent.add_child(bridges_root)

	var y_line: float = 0.0615
	var built_pairs: Dictionary = {}
	for c_a: String in CONTINENT_ADJACENCY.keys():
		for c_b: String in CONTINENT_ADJACENCY[c_a]:
			var pair_key: String = (c_a + "_" + c_b) if c_a < c_b else (c_b + "_" + c_a)
			if built_pairs.has(pair_key):
				continue
			built_pairs[pair_key] = true

			var pos_a: Vector3 = CONTINENT_META[c_a]["pos"]
			var pos_b: Vector3 = CONTINENT_META[c_b]["pos"]
			var rad_a: float = float(CONTINENT_META[c_a]["radius"])
			var rad_b: float = float(CONTINENT_META[c_b]["radius"])

			if pair_key == "Asia_NorthAmerica":
				# Clean curved trans-Pacific Alaska <-> Kamchatka dashed arc across the far north (never hits Europe!)
				var wrap_node: Node3D = Node3D.new()
				wrap_node.name = "Bridge_" + pair_key
				bridges_root.add_child(wrap_node)
				var na_pos: Vector3 = CONTINENT_META["NorthAmerica"]["pos"]
				var as_pos: Vector3 = CONTINENT_META["Asia"]["pos"]
				var p0 := Vector2(na_pos.x - 0.055, na_pos.z - 0.042)
				var p3 := Vector2(as_pos.x + 0.062, as_pos.z - 0.042)
				var p1 := Vector2(na_pos.x - 0.050, -0.352)
				var p2 := Vector2(as_pos.x + 0.055, -0.352)
				var steps: int = 18
				var prev := p0
				for si: int in range(1, steps + 1):
					var t: float = float(si) / float(steps)
					var omt: float = 1.0 - t
					var pt: Vector2 = (omt * omt * omt) * p0 + (3.0 * omt * omt * t) * p1 + (3.0 * omt * t * t) * p2 + (t * t * t) * p3
					if si % 2 == 1:
						var seg_v: Vector2 = pt - prev
						var seg_l: float = seg_v.length()
						var dash_mi := MeshInstance3D.new()
						var dash_bm := BoxMesh.new()
						dash_bm.size = Vector3(0.0055, 0.0022, maxf(0.012, seg_l * 0.88))
						dash_bm.material = mats["bridge_idle"]
						dash_mi.mesh = dash_bm
						var mid_pt: Vector2 = (prev + pt) * 0.5
						dash_mi.position = Vector3(mid_pt.x, y_line, mid_pt.y)
						dash_mi.rotation.y = atan2(seg_v.x, seg_v.y)
						dash_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						wrap_node.add_child(dash_mi)
					prev = pt
				for ep: Vector2 in [p0, p3]:
					var stud := MeshInstance3D.new()
					var st_cyl := CylinderMesh.new()
					st_cyl.top_radius = 0.0055
					st_cyl.bottom_radius = 0.0065
					st_cyl.height = 0.0036
					st_cyl.radial_segments = 10
					st_cyl.material = mats["brass"]
					stud.mesh = st_cyl
					stud.position = Vector3(ep.x, y_line + 0.0007, ep.y)
					wrap_node.add_child(stud)
				bridges[pair_key] = wrap_node
				continue

			# Graceful curved dashed cartography sea-lane arcs (no stiff boxy bars!)
			var curve_offsets: Dictionary = {
				"NorthAmerica_SouthAmerica": Vector2(0.024, 0.0),
				"Europe_NorthAmerica": Vector2(0.0, -0.044),
				"Africa_SouthAmerica": Vector2(0.0, 0.032),
				"Africa_Europe": Vector2(-0.022, 0.0),
				"Asia_Europe": Vector2(0.0, -0.026),
				"Africa_Asia": Vector2(0.028, 0.022),
				"Asia_Australia": Vector2(0.034, -0.010),
			}
			var diff: Vector3 = pos_b - pos_a
			var dir: Vector2 = Vector2(diff.x, diff.z).normalized()
			var start_trim: float = rad_a + 0.009
			var end_trim: float = rad_b + 0.009
			var p_start: Vector2 = Vector2(pos_a.x, pos_a.z) + dir * start_trim
			var p_end: Vector2 = Vector2(pos_b.x, pos_b.z) - dir * end_trim
			var ctrl_2d: Vector2 = (p_start + p_end) * 0.5 + (curve_offsets.get(pair_key, Vector2.ZERO) as Vector2)

			var bridge_node: Node3D = Node3D.new()
			bridge_node.name = "Bridge_" + pair_key
			bridges_root.add_child(bridge_node)

			var seg_steps: int = 12
			var prev_b: Vector2 = p_start
			for si: int in range(1, seg_steps + 1):
				var tb: float = float(si) / float(seg_steps)
				var omtb: float = 1.0 - tb
				var pt_b: Vector2 = (omtb * omtb) * p_start + (2.0 * omtb * tb) * ctrl_2d + (tb * tb) * p_end
				if si % 2 == 1:
					var sv: Vector2 = pt_b - prev_b
					var sl: float = sv.length()
					if sl > 0.002:
						var dash_b := MeshInstance3D.new()
						var dbm := BoxMesh.new()
						dbm.size = Vector3(0.0055, 0.0022, maxf(0.009, sl * 0.92))
						dbm.material = mats["bridge_idle"]
						dash_b.mesh = dbm
						var mp_b: Vector2 = (prev_b + pt_b) * 0.5
						dash_b.position = Vector3(mp_b.x, y_line, mp_b.y)
						dash_b.rotation.y = atan2(sv.x, sv.y)
						dash_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						bridge_node.add_child(dash_b)
				prev_b = pt_b

			for ep: Vector2 in [p_start, p_end]:
				var stud: MeshInstance3D = MeshInstance3D.new()
				var st_cyl: CylinderMesh = CylinderMesh.new()
				st_cyl.top_radius = 0.0052
				st_cyl.bottom_radius = 0.0062
				st_cyl.height = 0.0032
				st_cyl.radial_segments = 10
				st_cyl.material = mats["brass"]
				stud.mesh = st_cyl
				stud.position = Vector3(ep.x, y_line + 0.0006, ep.y)
				stud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				bridge_node.add_child(stud)

			bridges[pair_key] = bridge_node

	return bridges

static func set_bridge_material(bridge_obj: Node, mat: Material) -> void:
	if not is_instance_valid(bridge_obj):
		return
	if bridge_obj is MeshInstance3D:
		(bridge_obj as MeshInstance3D).material_override = mat
	for ch: Node in bridge_obj.get_children():
		if ch is MeshInstance3D:
			(ch as MeshInstance3D).material_override = mat

# ==============================================================================
# SIX SCULPTED 3D CONTINENT ISLANDS ON THE CAFE FEKR FELT
# ==============================================================================

static func build_continent_node(
	parent: Node3D,
	c_id: String,
	mats: Dictionary,
	font: Font,
	_rook_mesh: Mesh,
	knight_mesh: Mesh,
	_king_mesh: Mesh
) -> Dictionary:
	var meta: Dictionary = CONTINENT_META[c_id]
	var pos: Vector3 = meta["pos"]
	var rad: float = float(meta["radius"])
	var cont_mat: StandardMaterial3D = RiskMaterials.get_continent_material(c_id, false)

	var root: Node3D = Node3D.new()
	root.name = "Continent_" + c_id
	root.position = pos
	parent.add_child(root)

	var is_mob: bool = HudTheme.is_mobile()
	var seg_cont: int = 18 if is_mob else 28
	var seg_tor_ring: int = 6 if is_mob else 8

	# Compact translucent brass-rimmed circular hub medallion so real-world topography shines through!
	# 1. Subtle Contact Shadow Ring
	var shadow_plinth: MeshInstance3D = MeshInstance3D.new()
	var sp_tor: TorusMesh = TorusMesh.new()
	sp_tor.inner_radius = rad + 0.002
	sp_tor.outer_radius = rad + 0.011
	sp_tor.rings = seg_cont
	sp_tor.ring_segments = seg_tor_ring
	sp_tor.material = mats["charcoal"]
	shadow_plinth.mesh = sp_tor
	shadow_plinth.position = Vector3(0.0, 0.0018, 0.0)
	shadow_plinth.scale = Vector3(1.0, 0.45, 1.0)
	shadow_plinth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(shadow_plinth)

	# 2. Ownership Indicator Brass/Faction Bezel Ring (Hollow so painted continent stays visible!)
	var ownership_bezel: MeshInstance3D = MeshInstance3D.new()
	var bz_tor: TorusMesh = TorusMesh.new()
	bz_tor.inner_radius = rad - 0.0015
	bz_tor.outer_radius = rad + 0.0065
	bz_tor.rings = seg_cont
	bz_tor.ring_segments = seg_tor_ring
	bz_tor.material = mats["bronze"]
	ownership_bezel.mesh = bz_tor
	ownership_bezel.position = Vector3(0.0, 0.0062, 0.0)
	ownership_bezel.scale = Vector3(1.0, 0.65, 1.0)
	ownership_bezel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ownership_bezel)

	# 3. Translucent Tinted Enamel Medallion Face
	var plateau: MeshInstance3D = MeshInstance3D.new()
	var pl_cyl: CylinderMesh = CylinderMesh.new()
	pl_cyl.top_radius = rad - 0.001
	pl_cyl.bottom_radius = rad - 0.001
	pl_cyl.height = 0.0022
	pl_cyl.radial_segments = seg_cont
	pl_cyl.rings = 1
	pl_cyl.material = cont_mat
	plateau.mesh = pl_cyl
	plateau.position = Vector3(0.0, 0.0038, 0.0)
	plateau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(plateau)

	var inner_rim: MeshInstance3D = MeshInstance3D.new()
	var ir_tor: TorusMesh = TorusMesh.new()
	ir_tor.inner_radius = rad - 0.0045
	ir_tor.outer_radius = rad - 0.0015
	ir_tor.rings = seg_cont
	ir_tor.ring_segments = seg_tor_ring
	ir_tor.material = mats["gold"]
	inner_rim.mesh = ir_tor
	inner_rim.position = Vector3(0.0, 0.0072, 0.0)
	inner_rim.scale = Vector3(1.0, 0.35, 1.0)
	inner_rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(inner_rim)

	# Citadel mesh intentionally omitted to keep medallion clean and garrison counts unobstructed
	var citadel_mi: MeshInstance3D = null

	# 4. Crisp Ring Highlight for Selection / Valid Targets
	var aura_ring: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = rad + 0.006
	torus.outer_radius = rad + 0.016
	torus.rings = seg_cont
	torus.ring_segments = 8 if is_mob else 10
	torus.material = mats["glow_gold"]
	aura_ring.mesh = torus
	aura_ring.position = Vector3(0.0, 0.009, 0.0)
	aura_ring.scale = Vector3(1.0, 0.65, 1.0)
	aura_ring.visible = false
	root.add_child(aura_ring)

	# 5. Domination Token Coin + Miniature Golden 3D Crown at North Edge
	var token_node: Node3D = build_domination_token_3d(c_id, mats, _king_mesh, 0.72)
	token_node.position = Vector3(0.0, 0.010, -rad - 0.012)
	root.add_child(token_node)

	# 6. Slim Low-Profile Tabletop Name & Progress Ribbon (Zero tilt clipping, zero neighbor overlap!)
	var ribbon_w: float = maxf(0.118, rad * 2.15)
	var plaque_base: MeshInstance3D = MeshInstance3D.new()
	var pb_box: BoxMesh = BoxMesh.new()
	pb_box.size = Vector3(ribbon_w, 0.0036, 0.033)
	pb_box.material = mats["charcoal"]
	plaque_base.mesh = pb_box
	plaque_base.position = Vector3(0.0, 0.0085, rad + 0.020)
	root.add_child(plaque_base)

	var plaque_trim: MeshInstance3D = MeshInstance3D.new()
	var pt_box: BoxMesh = BoxMesh.new()
	pt_box.size = Vector3(ribbon_w + 0.005, 0.0024, 0.037)
	pt_box.material = mats["bronze"]
	plaque_trim.mesh = pt_box
	plaque_trim.position = Vector3(0.0, 0.0072, rad + 0.020)
	root.add_child(plaque_trim)

	var dom_req: int = int(meta.get("domination", 4))
	var name_lbl: Label3D = Label3D.new()
	name_lbl.text = "%s\n۰/%s 👑" % [str(meta["fa"]), fa_digits(dom_req)]
	if font:
		name_lbl.font = font
	name_lbl.font_size = 27
	name_lbl.line_spacing = -2.0
	name_lbl.pixel_size = 0.00084
	name_lbl.modulate = Color(1.0, 0.96, 0.86)
	name_lbl.outline_size = 8
	name_lbl.outline_modulate = Color(0.02, 0.01, 0.01, 0.99)
	name_lbl.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	name_lbl.position = Vector3(0.0, 0.012, rad + 0.020)
	root.add_child(name_lbl)

	# 7. Clean Non-Overlapping Faction Poker-Chip Counters Sized for Medallion
	var default_slots: Dictionary = {
		1: Vector3(-0.029, 0.014, -0.002),
		2: Vector3(0.029, 0.014, -0.002),
		3: Vector3(-0.029, 0.014, -0.032),
		4: Vector3(0.029, 0.014, -0.032),
	}
	var shared_disc_cyl: CylinderMesh = CylinderMesh.new()
	shared_disc_cyl.top_radius = 0.022
	shared_disc_cyl.bottom_radius = 0.024
	shared_disc_cyl.height = 0.007
	shared_disc_cyl.radial_segments = 16 if is_mob else 24
	shared_disc_cyl.rings = 1

	var shared_rim_tor: CylinderMesh = CylinderMesh.new()
	shared_rim_tor.top_radius = 0.025
	shared_rim_tor.bottom_radius = 0.026
	shared_rim_tor.height = 0.0035
	shared_rim_tor.radial_segments = 16 if is_mob else 24
	shared_rim_tor.material = mats["gold"]

	var garrisons: Dictionary = {}
	for p_idx: int in [1, 2, 3, 4]:
		var g_node: Node3D = Node3D.new()
		g_node.name = "Garrison_P%d" % p_idx
		g_node.position = default_slots[p_idx]
		g_node.visible = false
		root.add_child(g_node)

		var f_mat: StandardMaterial3D = RiskMaterials.get_faction_material(p_idx, false)

		var gold_base := MeshInstance3D.new()
		gold_base.mesh = shared_rim_tor
		gold_base.position = Vector3(0.0, 0.002, 0.0)
		g_node.add_child(gold_base)

		var stack_discs: Array[MeshInstance3D] = []
		for s_i: int in range(3):
			var disc_mi: MeshInstance3D = MeshInstance3D.new()
			disc_mi.mesh = shared_disc_cyl
			disc_mi.material_override = f_mat
			disc_mi.position = Vector3(0.0, 0.0055 + float(s_i) * 0.005, 0.0)
			g_node.add_child(disc_mi)
			stack_discs.append(disc_mi)

		# Invisible placeholder piece ref kept for dictionary compatibility (no overlapping tank/cannon clutter!)
		var piece_mi: MeshInstance3D = MeshInstance3D.new()
		piece_mi.visible = false
		g_node.add_child(piece_mi)

		var cnt_lbl: Label3D = Label3D.new()
		cnt_lbl.text = "۱"
		if font:
			cnt_lbl.font = font
		cnt_lbl.font_size = 46
		cnt_lbl.pixel_size = 0.00088
		cnt_lbl.modulate = Color.WHITE
		cnt_lbl.outline_size = 11
		cnt_lbl.outline_modulate = Color(0.02, 0.01, 0.01, 0.99)
		cnt_lbl.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		cnt_lbl.position = Vector3(0.0, 0.024, 0.0)
		g_node.add_child(cnt_lbl)

		garrisons[p_idx] = {
			"node": g_node,
			"piece": piece_mi,
			"stack_discs": stack_discs,
			"label": cnt_lbl,
		}

	var status_lbl: Label3D = make_label_3d(
		"",
		font,
		32,
		Color(1.0, 0.94, 0.72),
		0.00095
	)
	status_lbl.name = "TacticalStatusLabel"
	status_lbl.position = Vector3(0.0, 0.072, -0.004)
	status_lbl.outline_size = 12
	status_lbl.visible = false
	root.add_child(status_lbl)

	# 8. Generous Mobile-Friendly Raycast Area3D for Tapping the Continent Hub
	var area: Area3D = Area3D.new()
	area.name = "ContinentHitArea"
	area.set_meta("interact_type", "continent")
	area.set_meta("continent", c_id)
	var col: CollisionShape3D = CollisionShape3D.new()
	var cyl_shape: CylinderShape3D = CylinderShape3D.new()
	cyl_shape.radius = maxf(0.105, rad + 0.036)
	cyl_shape.height = 0.090
	col.shape = cyl_shape
	col.position = Vector3(0.0, 0.030, 0.0)
	area.add_child(col)
	root.add_child(area)

	return {
		"root": root,
		"base_pos": pos,
		"plateau": plateau,
		"ownership_bezel": ownership_bezel,
		"plaque_trim": plaque_trim,
		"citadel": citadel_mi,
		"aura": aura_ring,
		"token_node": token_node,
		"name_lbl": name_lbl,
		"status_lbl": status_lbl,
		"garrisons": garrisons,
	}

static func layout_continent_garrisons(c_ref: Dictionary, present_players: Array[int]) -> void:
	var garrisons: Dictionary = c_ref["garrisons"]
	var count: int = present_players.size()
	var positions: Array[Vector3] = []
	if count == 1:
		positions = [Vector3(0.0, 0.006, -0.001)]
	elif count == 2:
		positions = [
			Vector3(-0.026, 0.006, -0.001),
			Vector3(0.026, 0.006, -0.001),
		]
	elif count == 3:
		positions = [
			Vector3(-0.027, 0.006, 0.010),
			Vector3(0.0, 0.006, -0.024),
			Vector3(0.027, 0.006, 0.010),
		]
	else:
		positions = [
			Vector3(-0.025, 0.006, 0.010),
			Vector3(0.025, 0.006, 0.010),
			Vector3(-0.025, 0.006, -0.028),
			Vector3(0.025, 0.006, -0.028),
		]

	for i: int in range(present_players.size()):
		var p_idx: int = present_players[i]
		if garrisons.has(p_idx):
			var g_node: Node3D = garrisons[p_idx]["node"]
			g_node.position = positions[min(i, positions.size() - 1)]

static func build_domination_token_3d(
	c_id: String,
	mats: Dictionary,
	crown_mesh: Mesh,
	scale_mult: float = 1.0
) -> Node3D:
	var token: Node3D = Node3D.new()
	token.name = "DominationToken_" + c_id
	token.scale = Vector3.ONE * scale_mult

	var cache_key: String = "%s_%d" % [c_id, 1 if crown_mesh != null else 0]
	var baked_mesh: ArrayMesh = _cached_domination_meshes.get(cache_key, null)
	if baked_mesh == null:
		var tmp_root: Node3D = Node3D.new()
		var coin_mi: MeshInstance3D = MeshInstance3D.new()
		var coin_cyl: CylinderMesh = CylinderMesh.new()
		coin_cyl.top_radius = 0.019
		coin_cyl.bottom_radius = 0.021
		coin_cyl.height = 0.005
		coin_cyl.radial_segments = 14 if HudTheme.is_mobile() else 18
		coin_cyl.rings = 1
		coin_cyl.material = mats["gold"]
		coin_mi.mesh = coin_cyl
		tmp_root.add_child(coin_mi)

		var jewel_mi: MeshInstance3D = MeshInstance3D.new()
		var jewel_cyl: CylinderMesh = CylinderMesh.new()
		jewel_cyl.top_radius = 0.013
		jewel_cyl.bottom_radius = 0.013
		jewel_cyl.height = 0.006
		jewel_cyl.radial_segments = 12 if HudTheme.is_mobile() else 16
		jewel_cyl.rings = 1
		jewel_cyl.material = RiskMaterials.get_continent_material(c_id, false)
		jewel_mi.mesh = jewel_cyl
		jewel_mi.position = Vector3(0.0, 0.001, 0.0)
		tmp_root.add_child(jewel_mi)

		if crown_mesh:
			var cr_mi: MeshInstance3D = MeshInstance3D.new()
			cr_mi.mesh = crown_mesh
			cr_mi.scale = Vector3(0.55, 0.65, 0.55)
			cr_mi.position = Vector3(0.0, 0.004, 0.0)
			cr_mi.material_override = mats["gold"]
			tmp_root.add_child(cr_mi)

		baked_mesh = BaseGameBoard.bake_node_tree_to_mesh(tmp_root, true)
		tmp_root.free()
		if baked_mesh != null:
			_cached_domination_meshes[cache_key] = baked_mesh

	if baked_mesh != null:
		var tok_mi: MeshInstance3D = MeshInstance3D.new()
		tok_mi.name = "BakedDominationToken"
		tok_mi.mesh = baked_mesh
		if HudTheme.is_mobile():
			tok_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		token.add_child(tok_mi)

	return token

# 3D Commander Bastion Stations Along Table Edges (Interactive + Crown Trophies + Card Stacks)
static func build_player_station(
	parent: Node3D,
	p_idx: int,
	pos: Vector3,
	rot_y_deg: float,
	is_local: bool,
	mats: Dictionary,
	font: Font,
	king_mesh: Mesh
) -> Dictionary:
	var station: Node3D = Node3D.new()
	station.name = "PlayerStation_P%d" % p_idx
	station.position = pos
	station.rotation_degrees.y = rot_y_deg
	parent.add_child(station)

	var f_mat_idle: StandardMaterial3D = RiskMaterials.get_faction_material(p_idx, false)
	var f_mat_active: StandardMaterial3D = RiskMaterials.get_faction_material(p_idx, true)

	var plinth: MeshInstance3D = MeshInstance3D.new()
	var p_bm: BoxMesh = BoxMesh.new()
	p_bm.size = Vector3(0.24, 0.012, 0.105)
	p_bm.material = mats["charcoal"]
	plinth.mesh = p_bm
	plinth.position = Vector3(0.0, 0.006, 0.0)
	station.add_child(plinth)

	var rim: MeshInstance3D = MeshInstance3D.new()
	var r_bm: BoxMesh = BoxMesh.new()
	r_bm.size = Vector3(0.248, 0.005, 0.113)
	r_bm.material = f_mat_idle
	rim.mesh = r_bm
	rim.position = Vector3(0.0, 0.0025, 0.0)
	station.add_child(rim)

	var active_glow: MeshInstance3D = MeshInstance3D.new()
	var ag_bm: BoxMesh = BoxMesh.new()
	ag_bm.size = Vector3(0.262, 0.003, 0.128)
	ag_bm.material = mats["glow_gold"]
	active_glow.mesh = ag_bm
	active_glow.position = Vector3(0.0, 0.0015, 0.0)
	active_glow.visible = false
	station.add_child(active_glow)

	var target_glow: MeshInstance3D = MeshInstance3D.new()
	var tg_bm: BoxMesh = BoxMesh.new()
	tg_bm.size = Vector3(0.270, 0.004, 0.134)
	tg_bm.material = mats["glow_crimson"]
	target_glow.mesh = tg_bm
	target_glow.position = Vector3(0.0, 0.002, 0.0)
	target_glow.visible = false
	station.add_child(target_glow)

	var cmd_pad: MeshInstance3D = MeshInstance3D.new()
	var cp_cyl: CylinderMesh = CylinderMesh.new()
	cp_cyl.top_radius = 0.022
	cp_cyl.bottom_radius = 0.026
	cp_cyl.height = 0.005
	cp_cyl.radial_segments = 16
	cp_cyl.material = mats["brass"]
	cmd_pad.mesh = cp_cyl
	cmd_pad.position = Vector3(-0.080, 0.015, -0.004)
	station.add_child(cmd_pad)

	var b_fort: MeshInstance3D = Mobile3DAssets.create_risk_unit("fortress", 0.056, f_mat_idle, mats.get("brass", null))
	var commander_mi: MeshInstance3D = b_fort if b_fort != null else MeshInstance3D.new()
	if b_fort != null:
		commander_mi.position = Vector3(-0.080, 0.017, -0.004)
	elif king_mesh:
		commander_mi.mesh = king_mesh
		commander_mi.scale = Vector3(0.40, 0.40, 0.40)
		commander_mi.position = Vector3(-0.080, 0.018, -0.004)
		commander_mi.material_override = f_mat_idle
	else:
		var s_m: SphereMesh = SphereMesh.new()
		s_m.radius = 0.016
		s_m.height = 0.032
		commander_mi.mesh = s_m
		commander_mi.position = Vector3(-0.080, 0.032, -0.004)
		commander_mi.material_override = f_mat_idle
	station.add_child(commander_mi)

	for sx: float in [0.054, 0.094]:
		var sock: MeshInstance3D = MeshInstance3D.new()
		var sk_cyl: CylinderMesh = CylinderMesh.new()
		sk_cyl.top_radius = 0.015
		sk_cyl.bottom_radius = 0.017
		sk_cyl.height = 0.004
		sk_cyl.radial_segments = 14
		sk_cyl.material = mats["bronze"]
		sock.mesh = sk_cyl
		sock.position = Vector3(sx, 0.014, -0.012)
		station.add_child(sock)

	var assets_container: Node3D = Node3D.new()
	assets_container.name = "StationAssets"
	station.add_child(assets_container)

	var stats_lbl: Label3D = Label3D.new()
	stats_lbl.text = "👑۰  🃏۰"
	if font:
		stats_lbl.font = font
	stats_lbl.font_size = 38
	stats_lbl.pixel_size = 0.00108
	stats_lbl.modulate = RiskMaterials.FACTION_COLORS.get(p_idx, Color.WHITE).lightened(0.45)
	stats_lbl.outline_size = 10
	stats_lbl.outline_modulate = Color(0.02, 0.01, 0.01, 0.98)
	stats_lbl.rotation_degrees = Vector3(-68.0, 0.0, 0.0)
	stats_lbl.position = Vector3(0.015, 0.018, 0.034)
	station.add_child(stats_lbl)

	var name_lbl: Label3D = Label3D.new()
	name_lbl.visible = false
	station.add_child(name_lbl)

	var area: Area3D = Area3D.new()
	area.name = "StationHitArea"
	area.set_meta("interact_type", "station")
	area.set_meta("player_index", p_idx)
	var col: CollisionShape3D = CollisionShape3D.new()
	var b_sh: BoxShape3D = BoxShape3D.new()
	b_sh.size = Vector3(0.28, 0.08, 0.14)
	col.shape = b_sh
	col.position = Vector3(0.0, 0.035, 0.0)
	area.add_child(col)
	station.add_child(area)

	return {
		"root": station,
		"active_glow": active_glow,
		"target_glow": target_glow,
		"name_lbl": name_lbl,
		"stats_lbl": stats_lbl,
		"commander_mi": commander_mi,
		"f_mat_idle": f_mat_idle,
		"f_mat_active": f_mat_active,
		"assets_container": assets_container,
		"is_local": is_local,
		"base_w": 0.24,
	}

static func populate_station_assets_3d(
	station_ref: Dictionary,
	p_data: Dictionary,
	mats: Dictionary,
	_font: Font,
	crown_mesh: Mesh
) -> void:
	var container: Node3D = station_ref.get("assets_container", null)
	if not is_instance_valid(container):
		return
	for ch: Node in container.get_children():
		ch.queue_free()

	var tokens: Array = p_data.get("tokens", [])
	var conts: Dictionary = p_data.get("continents", {})
	var c_total: int = 0
	for k: Variant in conts.keys():
		c_total += int(conts[k])
	var s_total: int = int(p_data.get("strategies_count", 0))

	var stats_lbl: Label3D = station_ref.get("stats_lbl", null)
	if is_instance_valid(stats_lbl):
		var role_prefix: String = "شما · " if bool(station_ref.get("is_local", false)) else ""
		stats_lbl.text = "%s👑%s  🗺️%s  ⚡%s" % [
			role_prefix,
			fa_digits(tokens.size()),
			fa_digits(c_total),
			fa_digits(s_total),
		]

	var crown_xs: Array[float] = [0.054, 0.094]
	for i: int in range(min(2, tokens.size())):
		var cr_mi: MeshInstance3D = MeshInstance3D.new()
		if crown_mesh:
			cr_mi.mesh = crown_mesh
			cr_mi.scale = Vector3(0.64, 0.70, 0.64)
		else:
			var cyl: CylinderMesh = CylinderMesh.new()
			cyl.top_radius = 0.012
			cyl.bottom_radius = 0.014
			cyl.height = 0.012
			cr_mi.mesh = cyl
		cr_mi.material_override = mats["gold"]
		cr_mi.position = Vector3(crown_xs[i], 0.016, -0.012)
		container.add_child(cr_mi)

	var c_layers: int = clampi(int(ceil(float(c_total) / 2.0)), 0, 5)
	for i: int in range(c_layers):
		var c_mi: MeshInstance3D = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = Vector3(0.034, 0.0025, 0.046)
		bm.material = mats.get("continent_card_back", mats["emerald_velvet"])
		c_mi.mesh = bm
		c_mi.position = Vector3(-0.026, 0.014 + float(i) * 0.0026, -0.010)
		container.add_child(c_mi)

	var s_layers: int = clampi(int(ceil(float(s_total) / 2.0)), 0, 5)
	for i: int in range(s_layers):
		var s_mi: MeshInstance3D = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = Vector3(0.034, 0.0025, 0.046)
		bm.material = mats.get("die_attacker", mats["crimson_wax"])
		s_mi.mesh = bm
		s_mi.position = Vector3(0.014, 0.014 + float(i) * 0.0026, -0.010)
		container.add_child(s_mi)
		if i == s_layers - 1 and ResourceLoader.exists("res://assets/images/cards/back_risk.png"):
			var sb_tex := load("res://assets/images/cards/back_risk.png") as Texture2D
			if sb_tex != null:
				var sb_mat := StandardMaterial3D.new()
				sb_mat.albedo_texture = sb_tex
				sb_mat.roughness = 0.34
				var sb_mi := MeshInstance3D.new()
				var sb_qm := QuadMesh.new()
				sb_qm.size = Vector2(0.032, 0.044)
				sb_mi.mesh = sb_qm
				sb_mi.material_override = sb_mat
				sb_mi.position = Vector3(0.0, 0.0015, 0.0)
				sb_mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
				sb_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				s_mi.add_child(sb_mi)

static func build_3d_die(is_attacker: bool, mats: Dictionary, _font: Font = null, _final_val: int = 1) -> Node3D:
	var die_root: Node3D = Node3D.new()
	die_root.name = "BattleDie3D"
	var s: float = 0.068
	var half: float = s * 0.5

	var cube_pivot: Node3D = Node3D.new()
	cube_pivot.name = "CubePivot"
	die_root.add_child(cube_pivot)

	var b_die: MeshInstance3D = Mobile3DAssets.create_die(s, mats["die_attacker"] if is_attacker else mats["die_defender"])
	if b_die != null:
		b_die.name = "BlenderBattleDie"
		cube_pivot.add_child(b_die)
		return die_root

	var die_key: int = 1 if is_attacker else 0
	var baked_die: ArrayMesh = _cached_risk_die_meshes.get(die_key, null)
	if baked_die == null:
		var tmp_pivot: Node3D = Node3D.new()
		var body_mi: MeshInstance3D = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = Vector3(s, s, s)
		bm.material = mats["die_attacker"] if is_attacker else mats["die_defender"]
		body_mi.mesh = bm
		tmp_pivot.add_child(body_mi)

		var stud_sph: SphereMesh = SphereMesh.new()
		stud_sph.radius = 0.0064
		stud_sph.height = 0.0128
		stud_sph.radial_segments = 8
		stud_sph.rings = 4
		stud_sph.material = mats["gold"] if is_attacker else mats["brass"]
		for cx: float in [-half * 0.94, half * 0.94]:
			for cy: float in [-half * 0.94, half * 0.94]:
				for cz: float in [-half * 0.94, half * 0.94]:
					var stud_mi: MeshInstance3D = MeshInstance3D.new()
					stud_mi.mesh = stud_sph
					stud_mi.position = Vector3(cx, cy, cz)
					tmp_pivot.add_child(stud_mi)

		var edge_t: float = 0.0046
		var edge_l: float = s * 0.94
		var trim_mat: Material = mats["gold"] if is_attacker else mats["brass"]
		var bx: BoxMesh = BoxMesh.new()
		bx.size = Vector3(edge_l, edge_t, edge_t)
		bx.material = trim_mat
		var by: BoxMesh = BoxMesh.new()
		by.size = Vector3(edge_t, edge_l, edge_t)
		by.material = trim_mat
		var bz: BoxMesh = BoxMesh.new()
		bz.size = Vector3(edge_t, edge_t, edge_l)
		bz.material = trim_mat
		for s1: float in [-half * 0.96, half * 0.96]:
			for s2: float in [-half * 0.96, half * 0.96]:
				var ex: MeshInstance3D = MeshInstance3D.new()
				ex.mesh = bx
				ex.position = Vector3(0.0, s1, s2)
				tmp_pivot.add_child(ex)

				var ey: MeshInstance3D = MeshInstance3D.new()
				ey.mesh = by
				ey.position = Vector3(s1, 0.0, s2)
				tmp_pivot.add_child(ey)

				var ez: MeshInstance3D = MeshInstance3D.new()
				ez.mesh = bz
				ez.position = Vector3(s1, s2, 0.0)
				tmp_pivot.add_child(ez)

		var d: float = s * 0.265
		var face_pips: Dictionary = {
			Vector3(0, 1, 0): [Vector2(0, 0)],
			Vector3(0, -1, 0): [Vector2(-d, -d), Vector2(-d, 0), Vector2(-d, d), Vector2(d, -d), Vector2(d, 0), Vector2(d, d)],
			Vector3(0, 0, 1): [Vector2(-d, -d), Vector2(d, d)],
			Vector3(0, 0, -1): [Vector2(-d, -d), Vector2(d, -d), Vector2(0, 0), Vector2(-d, d), Vector2(d, d)],
			Vector3(1, 0, 0): [Vector2(-d, -d), Vector2(0, 0), Vector2(d, d)],
			Vector3(-1, 0, 0): [Vector2(-d, -d), Vector2(d, -d), Vector2(-d, d), Vector2(d, d)],
		}
		var pm_one: SphereMesh = SphereMesh.new()
		pm_one.radius = 0.0086
		pm_one.height = 0.0172
		pm_one.radial_segments = 10
		pm_one.rings = 5
		pm_one.material = mats["pip_ivory"]
		var pm_std: SphereMesh = SphereMesh.new()
		pm_std.radius = 0.0068
		pm_std.height = 0.0136
		pm_std.radial_segments = 10
		pm_std.rings = 5
		pm_std.material = mats["pip_ivory"]
		for normal: Vector3 in face_pips.keys():
			var is_one_face: bool = (normal == Vector3(0, 1, 0))
			for uv: Vector2 in face_pips[normal]:
				var pip_mi: MeshInstance3D = MeshInstance3D.new()
				pip_mi.mesh = pm_one if is_one_face else pm_std
				var p3: Vector3 = Vector3.ZERO
				if absf(normal.y) > 0.5:
					p3 = Vector3(uv.x, normal.y * (half + 0.0018), uv.y)
				elif absf(normal.z) > 0.5:
					p3 = Vector3(uv.x, uv.y, normal.z * (half + 0.0018))
				else:
					p3 = Vector3(normal.x * (half + 0.0018), uv.y, uv.x)
				pip_mi.position = p3
				tmp_pivot.add_child(pip_mi)

		baked_die = BaseGameBoard.bake_node_tree_to_mesh(tmp_pivot, true)
		tmp_pivot.free()
		if baked_die != null:
			_cached_risk_die_meshes[die_key] = baked_die

	if baked_die != null:
		var die_mi: MeshInstance3D = MeshInstance3D.new()
		die_mi.name = "BakedBattleDie"
		die_mi.mesh = baked_die
		if HudTheme.is_mobile():
			die_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cube_pivot.add_child(die_mi)

	return die_root

static func make_label_3d(
	text_str: String,
	font: Font,
	font_sz: int = 44,
	col: Color = Color.WHITE,
	px_size: float = 0.0012
) -> Label3D:
	var lbl: Label3D = Label3D.new()
	lbl.text = text_str
	if font:
		lbl.font = font
	lbl.font_size = font_sz
	lbl.pixel_size = px_size
	lbl.modulate = col
	lbl.outline_size = 14
	lbl.outline_modulate = Color(0.03, 0.02, 0.01, 0.98)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	return lbl

static func get_die_rotation_for_value(val: int) -> Vector3:
	match clampi(val, 1, 6):
		1:
			return Vector3(0.0, 0.0, 0.0)
		2:
			return Vector3(-90.0, 0.0, 0.0)
		3:
			return Vector3(0.0, 0.0, 90.0)
		4:
			return Vector3(0.0, 0.0, -90.0)
		5:
			return Vector3(90.0, 0.0, 0.0)
		6:
			return Vector3(180.0, 0.0, 0.0)
	return Vector3.ZERO
