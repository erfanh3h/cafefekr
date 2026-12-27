class_name RiskMaterials
extends RefCounted

# ==============================================================================
# RISK STRIKE — REFINED TABLETOP PBR PALETTE
# Deep Walnut, Dark Emerald Baize, Muted Antique Gold, Warm Bronze & Charcoal
# ==============================================================================

const CONTINENT_COLORS: Dictionary = {
	"Asia": Color(0.14, 0.50, 0.34),         # Deep Imperial Jade
	"NorthAmerica": Color(0.76, 0.54, 0.18), # Antique Amber Ochre
	"Europe": Color(0.18, 0.40, 0.68),       # Royal Prussian Blue
	"Africa": Color(0.70, 0.32, 0.18),       # Burnished Terracotta
	"Australia": Color(0.50, 0.26, 0.62),    # Regal Amethyst
	"SouthAmerica": Color(0.36, 0.56, 0.22)  # Olive Emerald
}

const FACTION_COLORS: Dictionary = {
	1: Color(0.84, 0.20, 0.22), # Player 1: Imperial Crimson
	2: Color(0.20, 0.54, 0.88), # Player 2: Royal Sapphire
	3: Color(0.18, 0.72, 0.42), # Player 3: Sovereign Emerald
	4: Color(0.88, 0.68, 0.20)  # Player 4: Antique Gold
}

static var _continent_mat_cache: Dictionary = {}
static var _faction_mat_cache: Dictionary = {}

static func create_palette() -> Dictionary:
	var mats: Dictionary = {}
	var wood_tex := Mobile3DAssets.get_texture("royal_walnut_wood.png")
	if wood_tex == null:
		wood_tex = BaseGameBoard.get_shared_wood_texture()
	var felt_tex := BaseGameBoard.get_shared_felt_texture()

	# Deep Royal Walnut Wood (Matching Cafe Atmosphere)
	var walnut = StandardMaterial3D.new()
	walnut.albedo_color = Color(0.82, 0.70, 0.58) if wood_tex != null else Color(0.20, 0.11, 0.06)
	walnut.albedo_texture = wood_tex
	walnut.uv1_scale = Vector3(2.2, 2.2, 2.2)
	walnut.roughness = 0.40
	walnut.metallic = 0.04
	mats["walnut"] = walnut

	# Vintage Nautical Ocean Bed (Real-World World Map Feel)
	var ocean_bed = StandardMaterial3D.new()
	ocean_bed.albedo_color = Color(0.09, 0.24, 0.34)
	ocean_bed.roughness = 0.76
	ocean_bed.metallic = 0.05
	mats["ocean_bed"] = ocean_bed

	# Subtle Nautical Meridian & Latitude Grid Lines
	var map_grid = StandardMaterial3D.new()
	map_grid.albedo_color = Color(0.76, 0.68, 0.44, 0.18)
	map_grid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	map_grid.roughness = 0.65
	mats["map_grid"] = map_grid

	# Carved Dark Mahogany Trim
	var dark_wood = StandardMaterial3D.new()
	dark_wood.albedo_color = Color(0.38, 0.21, 0.12) if wood_tex != null else Color(0.10, 0.055, 0.032)
	dark_wood.albedo_texture = wood_tex
	dark_wood.uv1_scale = Vector3(2.5, 2.5, 2.5)
	dark_wood.roughness = 0.44
	dark_wood.metallic = 0.04
	mats["dark_wood"] = dark_wood
	mats["mahogany"] = dark_wood

	# Dark Charcoal Slate (Shadow Plinths & Name Plaques)
	var charcoal = StandardMaterial3D.new()
	charcoal.albedo_color = Color(0.08, 0.085, 0.095)
	charcoal.roughness = 0.52
	charcoal.metallic = 0.14
	mats["charcoal"] = charcoal

	# Dark Emerald Green Baize Velvet (Central Board Playing Bed)
	var emerald_velvet = StandardMaterial3D.new()
	emerald_velvet.albedo_color = Color(0.28, 0.48, 0.34) if felt_tex != null else Color(0.045, 0.175, 0.115)
	emerald_velvet.albedo_texture = felt_tex
	emerald_velvet.uv1_scale = Vector3(3.0, 3.0, 3.0)
	emerald_velvet.roughness = 0.90
	emerald_velvet.metallic = 0.0
	mats["emerald_velvet"] = emerald_velvet

	# Deep Espresso Leather Inlay (Dice Arena & Card Shoes)
	var leather = StandardMaterial3D.new()
	leather.albedo_color = Color(0.12, 0.07, 0.045)
	leather.roughness = 0.60
	leather.metallic = 0.06
	mats["leather"] = leather

	# Muted Antique Gold / Brushed Brass
	var brass = StandardMaterial3D.new()
	brass.albedo_color = Color(0.80, 0.64, 0.28)
	brass.metallic = 0.84
	brass.roughness = 0.24
	mats["brass"] = brass

	# Warm Antique Bronze (Continent Bezels & Plaques)
	var bronze = StandardMaterial3D.new()
	bronze.albedo_color = Color(0.58, 0.41, 0.20)
	bronze.metallic = 0.80
	bronze.roughness = 0.30
	mats["bronze"] = bronze

	# Sovereign Gold (Domination Coins & Crowns — Subtle Warm Lustre)
	var gold = StandardMaterial3D.new()
	gold.albedo_color = Color(0.94, 0.78, 0.26)
	gold.metallic = 0.90
	gold.roughness = 0.18
	gold.emission_enabled = true
	gold.emission = Color(0.85, 0.64, 0.14)
	gold.emission_energy_multiplier = 0.22
	mats["gold"] = gold

	# Restrained Golden Selection Ring
	var glow_gold = StandardMaterial3D.new()
	glow_gold.albedo_color = Color(0.96, 0.80, 0.28, 0.92)
	glow_gold.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_gold.emission_enabled = true
	glow_gold.emission = Color(0.92, 0.74, 0.20)
	glow_gold.emission_energy_multiplier = 1.25
	mats["glow_gold"] = glow_gold

	# Dedicated Pulsing Source-Continent Ring (gentle fade in/out when deciding where to attack from)
	var glow_source_pulse = StandardMaterial3D.new()
	glow_source_pulse.albedo_color = Color(0.30, 0.96, 0.60, 0.72)
	glow_source_pulse.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_source_pulse.emission_enabled = true
	glow_source_pulse.emission = Color(0.24, 0.90, 0.54)
	glow_source_pulse.emission_energy_multiplier = 0.70
	glow_source_pulse.roughness = 0.24
	mats["glow_source_pulse"] = glow_source_pulse

	# Restrained Emerald Valid Target Ring
	var glow_emerald = StandardMaterial3D.new()
	glow_emerald.albedo_color = Color(0.24, 0.86, 0.50, 0.90)
	glow_emerald.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_emerald.emission_enabled = true
	glow_emerald.emission = Color(0.18, 0.78, 0.42)
	glow_emerald.emission_energy_multiplier = 1.20
	mats["glow_emerald"] = glow_emerald

	# Restrained Crimson Attack Target Ring
	var glow_crimson = StandardMaterial3D.new()
	glow_crimson.albedo_color = Color(0.92, 0.26, 0.24, 0.92)
	glow_crimson.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_crimson.emission_enabled = true
	glow_crimson.emission = Color(0.88, 0.20, 0.18)
	glow_crimson.emission_energy_multiplier = 1.35
	mats["glow_crimson"] = glow_crimson

	# Soft Cream Parchment (Citadel Keeps & Card Cores)
	var parchment = StandardMaterial3D.new()
	parchment.albedo_color = Color(0.93, 0.88, 0.78)
	parchment.roughness = 0.56
	mats["parchment"] = parchment

	# Sea-Lane Bridges (Idle: ultra-subtle inlay; Active: luminous golden/crimson route)
	var bridge_idle = StandardMaterial3D.new()
	bridge_idle.albedo_color = Color(0.62, 0.50, 0.26, 0.20)
	bridge_idle.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bridge_idle.metallic = 0.42
	bridge_idle.roughness = 0.52
	mats["bridge_idle"] = bridge_idle

	var bridge_active = StandardMaterial3D.new()
	bridge_active.albedo_color = Color(0.98, 0.80, 0.28, 0.94)
	bridge_active.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bridge_active.emission_enabled = true
	bridge_active.emission = Color(0.94, 0.72, 0.20)
	bridge_active.emission_energy_multiplier = 1.15
	mats["bridge_active"] = bridge_active

	var bridge_attack = StandardMaterial3D.new()
	bridge_attack.albedo_color = Color(0.96, 0.30, 0.24, 0.96)
	bridge_attack.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bridge_attack.emission_enabled = true
	bridge_attack.emission = Color(0.92, 0.22, 0.18)
	bridge_attack.emission_energy_multiplier = 1.35
	mats["bridge_attack"] = bridge_attack

	# 3D Battle Dice Materials (Neutral ivory dice — each side already has its own colored pit lane)
	var die_neutral = StandardMaterial3D.new()
	die_neutral.albedo_color = Color(0.96, 0.92, 0.82)
	die_neutral.roughness = 0.16
	die_neutral.metallic = 0.06
	die_neutral.emission_enabled = true
	die_neutral.emission = Color(0.95, 0.88, 0.72)
	die_neutral.emission_energy_multiplier = 0.16
	mats["die_neutral"] = die_neutral

	var die_attacker = StandardMaterial3D.new()
	die_attacker.albedo_color = Color(0.88, 0.14, 0.16)
	die_attacker.roughness = 0.18
	die_attacker.metallic = 0.18
	die_attacker.emission_enabled = true
	die_attacker.emission = Color(0.75, 0.10, 0.12)
	die_attacker.emission_energy_multiplier = 0.28
	mats["die_attacker"] = die_attacker

	var die_defender = StandardMaterial3D.new()
	die_defender.albedo_color = Color(0.12, 0.13, 0.16)
	die_defender.roughness = 0.20
	die_defender.metallic = 0.28
	die_defender.emission_enabled = true
	die_defender.emission = Color(0.18, 0.22, 0.30)
	die_defender.emission_energy_multiplier = 0.20
	mats["die_defender"] = die_defender

	var pip_ivory = StandardMaterial3D.new()
	pip_ivory.albedo_color = Color(1.0, 0.98, 0.92)
	pip_ivory.roughness = 0.12
	pip_ivory.emission_enabled = true
	pip_ivory.emission = Color(1.0, 0.96, 0.84)
	pip_ivory.emission_energy_multiplier = 0.65
	mats["pip_ivory"] = pip_ivory

	# Cartography Inlay Lines (Subtle Brass Compass Rose & Meridian Grid)
	var ocean_line = StandardMaterial3D.new()
	ocean_line.albedo_color = Color(0.80, 0.64, 0.26, 0.30)
	ocean_line.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ocean_line.metallic = 0.72
	ocean_line.roughness = 0.34
	mats["ocean_line"] = ocean_line

	# Forged Gunmetal Iron (Cannons, Balls, Hardware)
	var iron = StandardMaterial3D.new()
	iron.albedo_color = Color(0.14, 0.15, 0.18)
	iron.metallic = 0.86
	iron.roughness = 0.30
	mats["iron"] = iron

	# Spyglass Optical Lens
	var glass = StandardMaterial3D.new()
	glass.albedo_color = Color(0.55, 0.82, 0.94, 0.80)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.metallic = 0.14
	glass.roughness = 0.08
	mats["glass"] = glass

	# Tactical Scroll Sealing Wax
	var crimson_wax = StandardMaterial3D.new()
	crimson_wax.albedo_color = Color(0.76, 0.12, 0.14)
	crimson_wax.roughness = 0.28
	crimson_wax.metallic = 0.05
	mats["crimson_wax"] = crimson_wax

	# Bone Ivory (Surround Prop Dice & Cup Accents)
	var ivory = StandardMaterial3D.new()
	ivory.albedo_color = Color(0.95, 0.91, 0.80)
	ivory.roughness = 0.24
	ivory.metallic = 0.04
	mats["ivory"] = ivory

	# Continent Card Back Material for Return Animations
	var cont_card_back = StandardMaterial3D.new()
	cont_card_back.albedo_color = Color(0.12, 0.44, 0.28)
	cont_card_back.roughness = 0.38
	cont_card_back.metallic = 0.14
	mats["continent_card_back"] = cont_card_back

	return mats

static func get_continent_material(c_id: String, is_highlighted: bool = false) -> StandardMaterial3D:
	return get_continent_material_state(c_id, "highlighted" if is_highlighted else "normal")

static func get_continent_material_state(c_id: String, visual_state: String = "normal") -> StandardMaterial3D:
	var key: String = "%s_%s" % [c_id, visual_state]
	if _continent_mat_cache.has(key) and is_instance_valid(_continent_mat_cache[key]):
		return _continent_mat_cache[key]
	var base_col: Color = CONTINENT_COLORS.get(c_id, Color(0.26, 0.48, 0.36))
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	if visual_state == "highlighted":
		var hc: Color = base_col.lightened(0.14)
		hc.a = 0.72
		mat.albedo_color = hc
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness = 0.34
		mat.metallic = 0.16
		mat.emission_enabled = true
		mat.emission = base_col
		mat.emission_energy_multiplier = 0.28
	elif visual_state == "dimmed":
		var dc: Color = base_col.darkened(0.42).lerp(Color(0.08, 0.11, 0.12), 0.34)
		dc.a = 0.42
		mat.albedo_color = dc
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness = 0.65
		mat.metallic = 0.06
	else:
		var nc: Color = base_col
		nc.a = 0.56
		mat.albedo_color = nc
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness = 0.42
		mat.metallic = 0.14
	_continent_mat_cache[key] = mat
	return mat

static func get_faction_material(p_idx: int, is_active: bool = false) -> StandardMaterial3D:
	var cache_key = "%d_%s" % [p_idx, "act" if is_active else "idl"]
	if _faction_mat_cache.has(cache_key) and is_instance_valid(_faction_mat_cache[cache_key]):
		return _faction_mat_cache[cache_key]
	var col: Color = FACTION_COLORS.get(p_idx, Color(0.82, 0.82, 0.82))
	var mat = StandardMaterial3D.new()
	mat.albedo_color = col.lightened(0.10) if is_active else col
	mat.metallic = 0.55
	mat.roughness = 0.26 if is_active else 0.32
	if is_active:
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 0.25
	_faction_mat_cache[cache_key] = mat
	return mat

static func get_ownership_bezel_material(owner_p_idx: int, mats: Dictionary) -> StandardMaterial3D:
	if owner_p_idx <= 0:
		return mats["bronze"]
	var cache_key = "bezel_%d" % owner_p_idx
	if _faction_mat_cache.has(cache_key) and is_instance_valid(_faction_mat_cache[cache_key]):
		return _faction_mat_cache[cache_key]
	var col: Color = FACTION_COLORS.get(owner_p_idx, Color(0.58, 0.41, 0.20))
	var mat = StandardMaterial3D.new()
	mat.albedo_color = col.darkened(0.08)
	mat.metallic = 0.68
	mat.roughness = 0.28
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 0.14
	_faction_mat_cache[cache_key] = mat
	return mat

