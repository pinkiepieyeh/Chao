extends SceneTree
## Validates every recipe in <in.json> with VfxRecipe and writes the messages to <out.json>.
## Driven by tests/run_vfx_parity.mjs, which compares them with server/src/vfx_recipe.js.

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var cases: Array = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var results: Array = []
	for recipe in cases: results.append(VfxRecipe.validate(recipe))
	var file := FileAccess.open(args[1], FileAccess.WRITE)
	file.store_string(JSON.stringify(results))
	file.close()
	quit(0)
