extends RefCounted
## Procedural textures (generated once per run, no image files): detail normal map, surface mask and foam noise.
## Mask channels: R = grain, G = pebbles (cellular), B = roughness variation, A = cracks.

static var _normal: ImageTexture
static var _mask: ImageTexture


static func _noise_img(seed_v: int, freq: float, type: int, octaves: int, size: int) -> Image:
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.frequency = freq
	n.noise_type = type
	n.fractal_octaves = octaves
	if type == FastNoiseLite.TYPE_CELLULAR:
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	return n.get_seamless_image(size, size)


static func normal_map() -> ImageTexture:
	if _normal == null:
		var img := _noise_img(11, 0.018, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 5, 512)
		img.convert(Image.FORMAT_RGBA8)
		img.bump_map_to_normal_map(5.0)
		img.generate_mipmaps()
		_normal = ImageTexture.create_from_image(img)
	return _normal


static func mask() -> ImageTexture:
	if _mask == null:
		var s := 256
		var a := _noise_img(23, 0.06, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 4, s)
		var b := _noise_img(37, 0.055, FastNoiseLite.TYPE_CELLULAR, 1, s)
		var c := _noise_img(41, 0.015, FastNoiseLite.TYPE_PERLIN, 3, s)
		var d := _noise_img(53, 0.022, FastNoiseLite.TYPE_CELLULAR, 2, s)
		var out := Image.create(s, s, false, Image.FORMAT_RGBA8)
		for y in s:
			for x in s:
				out.set_pixel(x, y, Color(a.get_pixel(x, y).r, b.get_pixel(x, y).r, c.get_pixel(x, y).r, d.get_pixel(x, y).r))
		out.generate_mipmaps()
		_mask = ImageTexture.create_from_image(out)
	return _mask
