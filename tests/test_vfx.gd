extends SceneTree
## Run: godot --headless --path . --script tests/test_vfx.gd
## Battle effects: recipe validation, built-in library, cue mapping, playback and presentation timing.

const Presentation = preload("res://scripts/ui/battle_presentation.gd")
const BattleView = preload("res://scripts/ui/battle_view.gd")
var checks := 0
var failures := 0

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_builtin_library()
	_validation()
	_cue_mapping()
	await _playback()
	await _presentation_timing()
	_status_changes()
	_sound_presets()
	print("VFX: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _builtin_library() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(VfxLibrary.PATH))
	_check(raw is Dictionary and raw.size() >= 30, "library has the built-in effects")
	for id in raw:
		_check(VfxRecipe.validate(raw[id]).is_empty(), "built-in %s is valid: %s" % [id, VfxRecipe.validate(raw[id])])
		_check(VfxRecipe.duration(raw[id]) <= VfxRecipe.MAX_DURATION, "built-in %s is short enough" % id)
	_check(VfxLibrary.builtin().size() == raw.size(), "every built-in loads")

func _bad(recipe: Dictionary, contains: String) -> void:
	var error := VfxRecipe.validate(recipe)
	_check(not error.is_empty() and error.contains(contains), "rejects (%s): %s" % [contains, error])

func _validation() -> void:
	var ok := {"format": "chao-vfx-v1", "layers": [{"type": "particles", "texture": "spark", "amount": 20}]}
	_check(VfxRecipe.validate(ok).is_empty(), "a minimal recipe is valid")
	_bad({"layers": ok.layers}, "format")
	_bad({"format": "chao-vfx-v1", "layers": []}, "至少")
	_bad({"format": "chao-vfx-v1", "layers": [{"type": "script", "code": "x"}]}, "type")
	_bad({"format": "chao-vfx-v1", "layers": [{"type": "particles", "texture": "spark", "amount": 999}]}, "amount")
	_bad({"format": "chao-vfx-v1", "layers": [{"type": "particles", "texture": "nope", "amount": 5}]}, "texture")
	_bad({"format": "chao-vfx-v1", "layers": [{"type": "particles", "texture": "dot", "amount": 5, "colors": ["red"]}]}, "colors")
	_bad({"format": "chao-vfx-v1", "layers": [{"type": "particles", "texture": "dot", "amount": 5, "speed": [300, 10]}]}, "最小值")
	_bad({"format": "chao-vfx-v1", "layers": [{"type": "shader", "preset": "custom"}]}, "preset")
	_bad({"format": "chao-vfx-v1", "layers": [{"type": "shader", "preset": "ring", "shader_code": "void fragment(){}"}]}, "shader_code")
	_bad({"format": "chao-vfx-v1", "layers": [{"type": "shake", "strength": 80}]}, "strength")
	_bad({"format": "chao-vfx-v1", "layers": [{"type": "particles", "texture": "dot", "amount": 5, "at": 2.0, "lifetime": 2.0}]}, "总时长")
	var many := {"format": "chao-vfx-v1", "layers": []}
	for i in 6: many.layers.append({"type": "particles", "texture": "dot", "amount": 256})
	_bad(many, "粒子总数")
	var shots := {"format": "chao-vfx-v1", "layers": [{"type": "projectile", "count": 8, "trail": {"texture": "dot", "amount": 200}}]}
	_bad(shots, "粒子总数")
	_bad({"format": "chao-vfx-v1", "layers": [{"type": "projectile", "impact": [{"type": "projectile"}]}]}, "弹道")
	_bad({"format": "chao-vfx-v1", "layers": [{"type": "particles", "texture": "dot", "amount": 5, "anchor": "impact"}]}, "impact")
	var layers := []
	for i in 13: layers.append({"type": "shake"})
	_bad({"format": "chao-vfx-v1", "layers": layers}, "最多")

func _cue_mapping() -> void:
	var cases := [["attack", {"unit_class": "tank"}, "attack_tank"], ["attack", {"unit_class": "bomber"}, "attack_bomber"], ["attack", {}, "attack_generic"],
		["hit", {"amount": 1}, "hit_small"], ["hit", {"amount": 4}, "hit_medium"], ["hit", {"amount": 7}, "hit_large"], ["hit", {"hq": true, "amount": 2}, "hit_hq"],
		["death", {"unit_class": "infantry"}, "death_unit"], ["death", {"unit_class": "tank"}, "death_vehicle"],
		["deploy", {"friendly": false, "unit_class": "infantry"}, "deploy_enemy"], ["keyword", {"keyword": "core.guard"}, "shield"],
		["play", {"card_kind": "field"}, "field"], ["play", {"friendly": false, "card_kind": "order"}, "order_enemy"], ["counter", {}, "counter"]]
	for case in cases:
		_check(case[2] in VfxLibrary.ids_for(case[0], case[1]), "%s %s plays %s" % [case[0], case[1], case[2]])
	_check(VfxLibrary.ids_for("deploy", {"unit_class": "tank"}).size() == 2, "a tank lands heavily as well")
	for cue in ["attack", "hit", "heal", "death", "deploy", "summon", "buff", "debuff", "keyword", "armor", "suppress", "veteran", "trigger", "hq_fortify", "play", "counter"]:
		for id in VfxLibrary.ids_for(cue, {"unit_class": "artillery", "amount": 3}):
			_check(not VfxLibrary.get_recipe(id).is_empty(), "%s maps to a real effect (%s)" % [cue, id])

func _playback() -> void:
	var stage := VfxStage.new()
	root.add_child(stage)
	var board := Node2D.new()
	root.add_child(board)
	stage.shake_target = board
	for id in VfxLibrary.builtin():
		stage.play(VfxLibrary.get_recipe(id), {"from": Vector2(200, 600), "to": Vector2(700, 300), "rect": Rect2(-70, -95, 140, 190), "board": Vector2(720, 450)})
	_check(stage.busy(), "effects are running")
	var peak := 0
	for frame in 200:
		await process_frame
		peak = maxi(peak, stage.get_child_count())
		if not stage.busy(): break
	_check(peak > 20, "effects spawned nodes (%d)" % peak)
	for frame in 400:
		if not stage.busy(): break
		await process_frame
	_check(not stage.busy(), "every effect finishes")
	await process_frame
	_check(stage.get_child_count() == 0, "and frees its nodes (%d left)" % stage.get_child_count())
	_check(board.position.length() < 0.01, "shake returns the board to where it was (%s)" % board.position)
	stage.quality = 0.0
	_check(not stage.play(VfxLibrary.get_recipe("hit_hq"), {"to": Vector2.ZERO}), "quality off plays nothing")
	stage.quality = 0.5
	stage.play(VfxLibrary.get_recipe("hit_large"), {"to": Vector2(100, 100)})
	for frame in 3: await process_frame
	var refraction := stage.get_children().any(func(node): return node.material is ShaderMaterial and node.material.shader == VfxStage.SHADERS.shockwave)
	_check(not refraction, "low quality skips refraction")
	stage.clear()
	stage.queue_free()
	board.queue_free()

func _face(uid: int, unit_class: String, position: Vector2) -> CardFace:
	var face := CardFace.new()
	face.spec = {"name": "单位%d" % uid, "kind": "unit", "unit_class": unit_class, "cost": 2, "attack": 2, "health": 3, "keywords": [], "abilities": []}
	face.compact = true
	face.size = Vector2(146, 200)
	face.position = position
	return face

func _presentation_timing() -> void:
	var presentation: Control = Presentation.new()
	presentation.size = Vector2(1440, 900)
	root.add_child(presentation)
	await process_frame
	var attacker := _face(1, "artillery", Vector2(400, 560))
	var target := _face(2, "infantry", Vector2(700, 320))
	presentation.add_child(attacker)
	presentation.add_child(target)
	var faces := {"u:1": attacker, "u:2": target}
	var previous := {"u:1": {"position": attacker.position, "hp": 3}, "u:2": {"position": target.position, "hp": 3}}
	var events := [{"id": 1, "kind": "attack", "owner": 0, "amount": 1, "source_uid": 1, "target_uid": 2}, {"id": 2, "kind": "damage", "owner": 0, "amount": 2, "target_uid": 2, "target_owner": 1}]
	presentation.play(events, faces, previous, [], 0, {"status": [{"key": "u:1", "cue": "buff"}]})
	var vfx_jobs: Array = presentation.jobs.filter(func(job): return job.kind == "vfx")
	_check(vfx_jobs.size() == 3, "attack, hit and buff effects are scheduled (%d)" % vfx_jobs.size())
	_check(vfx_jobs.any(func(job): return job.cue == "hit" and is_equal_approx(job.at, 0.24)), "an artillery shell lands after its flight")
	var latest := 0.0
	for job in presentation.jobs:
		if job.kind != "vfx": latest = maxf(latest, float(job.at))
	_check(presentation.duration <= latest + 0.4, "effects do not hold up input (%.2f s)" % presentation.duration)
	for frame in 120:
		await process_frame
		if not presentation.running: break
	_check(not presentation.running, "the snapshot animation ends")
	_check(vfx_jobs.all(func(job): return job.fired), "every scheduled effect was handed to the stage")
	_check(presentation.stage.busy(), "and they play on after the snapshot settles")
	presentation.queue_free()

func _status_changes() -> void:
	var before := {"units": [{"uid": 1, "attack": 2, "max_hp": 3, "grants": []}, {"uid": 2, "attack": 3, "max_hp": 3, "grants": []}, {"uid": 3, "attack": 1, "max_hp": 1, "grants": [], "stacks": {"heavy_armor": 0}}],
		"players": [{"max_hp": 20}, {"max_hp": 20}]}
	var after := {"units": [{"uid": 1, "attack": 4, "max_hp": 3, "grants": []}, {"uid": 2, "attack": 1, "max_hp": 3, "grants": [{"modifier_id": 9, "keyword_id": "core.guard"}]},
		{"uid": 3, "attack": 1, "max_hp": 1, "grants": [], "stacks": {"heavy_armor": 2}, "suppressed": false}, {"uid": 4, "attack": 9, "max_hp": 9, "grants": []}],
		"players": [{"max_hp": 22}, {"max_hp": 20}]}
	var changes: Array = BattleView.status_changes(before, after)
	var cues := changes.map(func(change): return "%s:%s" % [change.key, change.cue])
	_check("u:1:buff" in cues, "attack gain is a buff: " + str(cues))
	_check("u:2:debuff" in cues and "u:2:keyword" in cues, "attack loss is a debuff and the new guard shows")
	_check("u:3:armor" in cues, "gained heavy armor shows")
	_check(not cues.any(func(c): return c.begins_with("u:4")), "a new unit gets its deploy effect instead")
	_check("hq:0:hq_fortify" in cues, "headquarters defence gain shows")
	after.units[0]["suppressed"] = true
	cues = BattleView.status_changes(before, after).map(func(change): return "%s:%s" % [change.key, change.cue])
	_check("u:1:suppress" in cues and not "u:1:buff" in cues, "suppression shows on its own")

func _sound_presets() -> void:
	# The same preset list in the game, the build tool and the card website.
	var tool := FileAccess.get_file_as_string("res://tools/audio/build_presets.mjs")
	var site := FileAccess.get_file_as_string("res://web/media.mjs")
	for id in SoundPresets.NAMES:
		_check(ResourceLoader.exists(SoundPresets.path(id)), "preset %s has its sound file" % id)
		_check(tool.contains("['%s', '%s'" % [id, SoundPresets.NAMES[id]]), "build tool lists %s" % id)
		_check(site.contains("%s:'%s'" % [id, SoundPresets.NAMES[id]]), "card website lists %s" % id)
	_check(tool.count("
  ['") == SoundPresets.NAMES.size(), "no preset is missing from the game")
	for cue in ["attack", "damage", "death", "deploy", "summon", "veteran", "buff", "debuff", "suppress", "armor", "hq_fortify"]:
		for info in [{"unit_class": "tank", "amount": 7}, {"unit_class": "infantry", "amount": 1}, {"hq": true}]:
			var key := SoundPresets.default_for(cue, info)
			_check(SoundPresets.NAMES.has(key) or key in preload("res://scripts/ui/frontline_audio.gd").SOUNDS, "%s %s defaults to a real sound (%s)" % [cue, info, key])
	_check(SoundPresets.default_for("attack", {"unit_class": "tank"}) == "cannon", "a tank fires its cannon")
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/cards/examples/valid_unit.json"))
	spec.keywords = []
	spec["media"] = {"sounds": {"attack": "builtin:cannon", "death": "builtin:explosion_large"}}
	var compiled := CardRuntime.compile_card(spec, [])
	_check(compiled.ok, "a card may use preset sounds: " + str(compiled.get("errors", "")))
	spec.media.sounds.attack = "builtin:nope"
	_check(not CardRuntime.compile_card(spec, []).ok, "an unknown preset is rejected")
	spec.media.sounds.attack = "a".repeat(64)
	_check(CardRuntime.compile_card(spec, []).ok, "uploaded sound hashes still work")
