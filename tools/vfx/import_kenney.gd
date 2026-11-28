extends SceneTree
## Imports Kenney Particle Pack (CC0, https://kenney.nl/assets/particle-pack) sprites for battle effects.
## godot --headless --path . --script tools/vfx/import_kenney.gd -- <kenney_particlePack/PNG> [preview.png]
## Writes assets/vfx/<name>.png at 256 px (white on transparent) and optionally a labelled-by-order preview.

const SIZE := 256
const OUT := "res://assets/vfx/"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var source: String = args[0]
	var names: Array = []
	for file in DirAccess.get_files_at(source):
		if file.ends_with(".png"): names.append(file.get_basename())
	names.sort()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var preview := Image.create(10 * 128, int(ceil(names.size() / 10.0)) * 128, false, Image.FORMAT_RGBA8)
	preview.fill(Color("1c1f23"))
	for index in names.size():
		var image := Image.load_from_file(source.path_join(names[index] + ".png"))
		image.convert(Image.FORMAT_RGBA8)
		image.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
		# Kenney sprites are white shapes; keep brightness in alpha so tints stay clean.
		for y in image.get_height():
			for x in image.get_width():
				var c := image.get_pixel(x, y)
				image.set_pixel(x, y, Color(1, 1, 1, c.a * c.get_luminance()))
		image.save_png(ProjectSettings.globalize_path(OUT + names[index] + ".png"))
		var thumb := image.duplicate()
		thumb.resize(120, 120)
		var tile := Image.create(120, 120, false, Image.FORMAT_RGBA8)
		tile.fill(Color("1c1f23"))
		tile.blend_rect(thumb, Rect2i(0, 0, 120, 120), Vector2i.ZERO)
		preview.blit_rect(tile, Rect2i(0, 0, 120, 120), Vector2i(index % 10, index / 10) * 128 + Vector2i(4, 4))
	if args.size() > 1: preview.save_png(args[1])
	print(", ".join(names))
	quit()
