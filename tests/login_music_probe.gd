extends "res://scripts/main.gd"
## Real start-up flow: the login theme from the sync stage, the hand-over to the home scene song on entering.
## Run in a window with APPDATA / FRONTLINE_PROFILE_PATH pointing to scratch folders and SHOTS_DIR set.

func _ready() -> void:
	HomeScenePack.choose("ark-shiye")
	super._ready()
	audio_system.set_preference("background_mute", false)
	_probe.call_deferred()

func _note(label: String) -> void:
	var stream: AudioStream = audio_system.current_music()
	var name := "login theme" if stream == audio_system.tracks.get("login") else "scene song" if stream != null and stream == audio_system.menu_music else "login theme (fallback)" if stream == audio_system.tracks.get("login") else str(stream)
	print("LOGIN %-16s startup=%s stage=%s now=%s gains=%s playing=%s" % [label, is_instance_valid(startup), str(startup.get("stage")) if is_instance_valid(startup) else "-", name, str(audio_system.gains), audio_system.music_players[audio_system._music_slot].playing])

func _probe() -> void:
	await get_tree().create_timer(1.0).timeout
	_note("sync")
	await get_tree().create_timer(5.0).timeout
	_note("after sync")
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOTS_DIR").path_join("20-startup.png"))
	_startup_enter()
	_note("entered")
	await get_tree().create_timer(0.4).timeout
	_note("fading")
	await get_tree().create_timer(1.6).timeout
	_note("home")
	get_tree().quit()
