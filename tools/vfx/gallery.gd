extends SceneTree
## Preview battle effects. Windowed: godot --path . --script tools/vfx/gallery.gd -- <out_dir> [ids...]
## Up to 4 ids: full-size frames per moment; otherwise contact sheets of 8 effects at 4 moments.

var CELL := Vector2(360, 450)
const TIMES := [0.06, 0.16, 0.3, 0.55]

class Backdrop extends Node2D:
	var cells: Array = []
	func _draw() -> void:
		draw_rect(Rect2(0, 0, 1440, 900), Color("23262a"))
		for cell in cells:
			draw_rect(Rect2(cell.target - Vector2(65, 89), Vector2(130, 178)), Color("4a4f55"))
			draw_rect(Rect2(cell.target - Vector2(65, 89), Vector2(130, 178)), Color("8a9098"), false, 2)
			draw_rect(Rect2(cell.source - Vector2(30, 40), Vector2(60, 80)), Color("3a3f44"))
			draw_string(ThemeDB.fallback_font, cell.target + Vector2(-60, 120), cell.id, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("c8ccd0"))

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://vfx"
	var ids: Array = args.slice(1) if args.size() > 1 else VfxLibrary.builtin().keys()
	DisplayServer.window_set_size(Vector2i(1440, 900))
	root.size = Vector2i(1440, 900)
	while VfxTextures.warm_step(): pass
	var zoom := ids.size() <= 4
	if zoom: CELL = Vector2(720, 450)
	var per_page := 4 if zoom else 8
	var page := 0
	while page * per_page < ids.size():
		var chunk := ids.slice(page * per_page, page * per_page + per_page)
		var backdrop := Backdrop.new()
		root.add_child(backdrop)
		var stage := VfxStage.new()
		root.add_child(stage)
		for index in chunk.size():
			var origin := Vector2(index % (2 if zoom else 4), index / (2 if zoom else 4)) * CELL
			var cell := {"id": chunk[index], "target": origin + (Vector2(470, 170) if zoom else Vector2(200, 150)), "source": origin + (Vector2(110, 360) if zoom else Vector2(70, 380))}
			backdrop.cells.append(cell)
		backdrop.queue_redraw()
		await process_frame
		for cell in backdrop.cells:
			stage.play(VfxLibrary.get_recipe(cell.id), {"from": cell.source, "to": cell.target, "rect": Rect2(-65, -89, 130, 178), "board": cell.target})
		var started := Time.get_ticks_msec()
		var frames: Array = []
		for moment in TIMES:
			while (Time.get_ticks_msec() - started) / 1000.0 < moment: await process_frame
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			if zoom: image.save_png("%s/vfx_zoom%d_t%d.png" % [out, page + 1, int(moment * 100)])
			image.resize(720, 450)
			frames.append(image)
		var sheet := Image.create(1440, 900, false, frames[0].get_format())
		for index in frames.size():
			sheet.blit_rect(frames[index], Rect2i(0, 0, 720, 450), Vector2i(index % 2, index / 2) * Vector2i(720, 450))
		sheet.save_png("%s/vfx_page%d.png" % [out, page + 1])
		stage.queue_free()
		backdrop.queue_free()
		for frame in 30: await process_frame
		page += 1
	quit()
