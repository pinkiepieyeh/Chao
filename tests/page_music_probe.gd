extends "res://scripts/main.gd"
## The home scene's song is the music of every page outside battles: switching pages keeps the same stream playing
## without restarting, battles included; field-card music takes over and the song resumes afterwards.
## Run in a window with APPDATA / FRONTLINE_PROFILE_PATH pointing to scratch folders, 视野 cached there.
var failures := 0

func _startup_begin() -> void: _boot_loading=false

func _ready() -> void:
	HomeScenePack.choose("ark-shiye")
	super._ready()
	audio_system.set_preference("background_mute", false)
	store.settings.backend_url="http://127.0.0.1:1";store._ensure_context()
	_probe.call_deferred()

func _check(ok: bool, text: String) -> void:
	if not ok: failures += 1
	print("PAGE %s %s" % ["ok  " if ok else "FAIL", text])

func _player() -> AudioStreamPlayer: return audio_system.music_players[audio_system._music_slot]

func _probe() -> void:
	while page != "home": await get_tree().process_frame
	await get_tree().create_timer(2.5).timeout
	var song: AudioStream = audio_system.menu_music
	_check(song != null and audio_system.current_music() == song, "home plays 视野's song (生命流)")
	var last := _player().get_playback_position()
	for next in ["library","network","settings","workshop","keywords","profile","statistics","gacha","home"]:
		_navigate(next)
		await get_tree().create_timer(0.8).timeout
		var now := _player().get_playback_position()
		_check(audio_system.current_music() == song and _player().playing and now > last, "%-10s same song, still playing, %.1fs -> %.1fs" % [next, last, now])
		last = now
	# A battle keeps the same song going (battles use the home music); a field card with music takes over and the
	# song carries on from where it was when the field ends.
	audio_system.set_scene("battle")
	await get_tree().create_timer(1.5).timeout
	var in_battle := _player().get_playback_position()
	_check(audio_system.current_music() == song and _player().playing and in_battle > last, "battle keeps the song, %.1fs -> %.1fs" % [last, in_battle])
	audio_system.field_music = "probe-field"
	audio_system._crossfade(audio_system.tracks.login)
	await get_tree().create_timer(1.0).timeout
	_check(audio_system.current_music() == audio_system.tracks.login, "field music takes over during its field")
	audio_system.set_field_music("")
	await get_tree().process_frame
	var resumed := _player().get_playback_position()
	_check(audio_system.current_music() == song and absf(resumed - in_battle) < 3.5, "field ends: song resumes at %.1fs (left at %.1fs)" % [resumed, in_battle])
	audio_system.set_scene("menu")
	await get_tree().create_timer(0.5).timeout
	_check(audio_system.current_music() == song and _player().get_playback_position() > resumed, "leaving the battle keeps the song")
	print("PAGE result: %d failures" % failures)
	get_tree().quit()
