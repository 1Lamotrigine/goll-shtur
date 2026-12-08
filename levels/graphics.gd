extends RefCounted
## Shared high-end rendering setup for every scene (arena, lobby, editor).
## All post-processing lives here so quality can be tuned/cycled in one place.
##   0 = Низкое · 1 = Среднее · 2 = Высокое (default) · 3 = Ультра (+SDFGI)

const QUALITY_NAMES := ["Низкое", "Среднее", "Высокое", "Ультра"]

static var quality := 2
static var _cloud_texture: NoiseTexture2D

## Upgrades a WorldEnvironment's Environment + sky in place. Safe to call repeatedly.
static func enhance_environment(env: Environment, editor_mode := false) -> void:
	if env == null:
		return
	var q := quality
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_white = 6.0

	# Ambient occlusion: deeper contact shadows under props and players.
	env.ssao_enabled = q >= 1
	env.ssao_radius = 1.6
	env.ssao_intensity = 1.9
	env.ssao_power = 1.6
	env.ssao_detail = 0.6
	env.ssao_horizon = 0.06
	env.ssao_sharpness = 0.98
	env.ssao_light_affect = 0.25
	env.ssao_ao_channel_affect = 0.35

	# Screen-space indirect light: colored bounce light from nearby surfaces.
	env.ssil_enabled = q >= 2
	env.ssil_radius = 6.0
	env.ssil_intensity = 1.15
	env.ssil_sharpness = 0.98
	env.ssil_normal_rejection = 1.0

	# Screen-space reflections for glossy surfaces (water, crystals, metal).
	env.ssr_enabled = q >= 2
	env.ssr_max_steps = 64 if q >= 3 else 48
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.3

	# Full global illumination on Ultra.
	env.sdfgi_enabled = q >= 3 and not editor_mode
	if env.sdfgi_enabled:
		env.sdfgi_use_occlusion = true
		env.sdfgi_read_sky_light = true
		env.sdfgi_bounce_feedback = 0.5
		env.sdfgi_cascades = 6
		env.sdfgi_min_cell_size = 0.4
		env.sdfgi_energy = 1.0

	# Soft cinematic bloom.
	env.glow_enabled = true
	env.glow_normalized = true
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_strength = 0.9
	env.glow_hdr_scale = 2.0
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.6)
	env.set_glow_level(2, 0.75)
	env.set_glow_level(3, 0.45)
	env.set_glow_level(4, 0.25)
	env.set_glow_level(5, 0.1 if q >= 2 else 0.0)

	# Volumetric fog with god rays from the sun; it does not tint the sky itself.
	env.volumetric_fog_enabled = q >= 2 and not editor_mode
	if env.volumetric_fog_enabled:
		env.volumetric_fog_density = 0.0028
		env.volumetric_fog_albedo = env.fog_light_color.lerp(Color.WHITE, 0.6)
		env.volumetric_fog_emission = Color.BLACK
		env.volumetric_fog_anisotropy = 0.6
		env.volumetric_fog_length = 110.0
		env.volumetric_fog_detail_spread = 2.0
		env.volumetric_fog_gi_inject = 0.7
		env.volumetric_fog_ambient_inject = 0.2
		env.volumetric_fog_sky_affect = 0.0
		env.volumetric_fog_temporal_reprojection_enabled = true
		env.volumetric_fog_temporal_reprojection_amount = 0.9

	env.adjustment_enabled = true
	if env.sky and env.sky.sky_material is ProceduralSkyMaterial:
		enhance_sky(env.sky.sky_material as ProceduralSkyMaterial)
		env.sky.radiance_size = Sky.RADIANCE_SIZE_256 if q >= 2 else Sky.RADIANCE_SIZE_128

## Adds soft procedural clouds on top of the sky gradient (colors stay untouched).
static func enhance_sky(mat: ProceduralSkyMaterial) -> void:
	if mat == null:
		return
	if quality <= 0:
		mat.sky_cover = null
		return
	mat.sky_cover = cloud_texture()
	var lum := mat.sky_horizon_color.get_luminance()
	mat.sky_cover_modulate = Color(1.0, 1.0, 1.0, clampf(lum * 0.75, 0.12, 0.55))
	mat.use_debanding = true

## Keeps volumetric fog and sky cloud tint in sync when altitude changes the sky dynamically.
static func sync_dynamic_atmosphere(env: Environment, sky_mat: ProceduralSkyMaterial) -> void:
	if env and env.volumetric_fog_enabled:
		env.volumetric_fog_albedo = env.fog_light_color.lerp(Color.WHITE, 0.55)
	if sky_mat and quality > 0:
		var lum := sky_mat.sky_horizon_color.get_luminance()
		sky_mat.sky_cover_modulate = Color(1.0, 1.0, 1.0, clampf(lum * 0.75, 0.12, 0.55))

static func cloud_texture() -> NoiseTexture2D:
	if _cloud_texture:
		return _cloud_texture
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = 4242
	noise.frequency = 0.0042
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 5
	noise.fractal_gain = 0.52
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.55, 0.82])
	ramp.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(1, 1, 1, 1)])
	var tex := NoiseTexture2D.new()
	tex.width = 2048
	tex.height = 1024
	tex.seamless = true
	tex.color_ramp = ramp
	tex.noise = noise
	_cloud_texture = tex
	return tex

## Sun / key light: crisp soft shadows and visible light shafts through the fog.
static func enhance_light(light: DirectionalLight3D) -> void:
	if light == null:
		return
	if light.shadow_enabled:
		light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		light.directional_shadow_blend_splits = true
		light.light_volumetric_fog_energy = 1.8
		light.light_angular_distance = 0.75 if quality >= 2 else 0.0
		light.shadow_blur = 1.4
	else:
		light.light_volumetric_fog_energy = 0.4

static func apply_global_settings() -> void:
	var sizes: Array[int] = [2048, 4096, 4096, 8192]
	var atlas: int = sizes[clampi(quality, 0, 3)]
	RenderingServer.directional_shadow_atlas_set_size(atlas, true)
	var qualities: Array[RenderingServer.ShadowQuality] = [
		RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
		RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
		RenderingServer.SHADOW_QUALITY_SOFT_ULTRA,
	]
	RenderingServer.directional_soft_shadow_filter_set_quality(qualities[clampi(quality, 0, 3)])

## Upgrades a WorldEnvironment node and every directional light next to it.
static func enhance_scene(env_node: WorldEnvironment, lights: Array = [], editor_mode := false) -> void:
	apply_global_settings()
	if env_node:
		enhance_environment(env_node.environment, editor_mode)
	for l in lights:
		if l is DirectionalLight3D:
			enhance_light(l)

## Re-applies the current quality to every environment and light in the running tree.
static func refresh_tree(tree: SceneTree) -> void:
	if tree == null:
		return
	apply_global_settings()
	var editor := tree.current_scene != null and tree.current_scene.name == "LevelEditor"
	for n in tree.root.find_children("*", "WorldEnvironment", true, false):
		enhance_environment((n as WorldEnvironment).environment, editor)
	for n in tree.root.find_children("*", "DirectionalLight3D", true, false):
		enhance_light(n as DirectionalLight3D)

static func cycle_quality(tree: SceneTree) -> String:
	quality = (quality + 1) % QUALITY_NAMES.size()
	refresh_tree(tree)
	return QUALITY_NAMES[quality]
