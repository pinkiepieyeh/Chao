extends SceneTree
## Run: godot --headless --path . --script tests/test_card_effects.gd
## 0.18.0 card effects (media.effects): schema, the effect file cache and which recipe a battle moment plays.

const Presentation = preload("res://scripts/ui/battle_presentation.gd")
const RECIPE := {"format": "chao-vfx-v1", "name": "测试爆闪", "layers": [{"type": "shader", "preset": "flash", "life": 0.3, "color": "#ff40c0"}, {"type": "particles", "texture": "star", "amount": 24, "lifetime": 0.6, "speed": [80, 260], "colors": ["#ffffff", "#ff40c000"]}]}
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
	_schema()
	_effect_files()
	await _presentation()
	print("CARD EFFECTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _text() -> String:
	return JSON.stringify(RECIPE, "", false)

func _id(text: String) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(text.to_utf8_buffer())
	return hash.finish().hex_encode()

func _unit(media: Variant) -> Dictionary:
	var spec := {"schema_version": "1.0.0", "ruleset_version": "frontline-1", "name": "特效测试兵", "flavor_text": "", "kind": "unit", "unit_class": "infantry", "cost": 2, "operation_cost": 1, "attack": 2, "health": 3, "keywords": [], "play_target": null, "abilities": [], "tokens": [], "appearance": {"emblem": "infantry"}}
	if media != null: spec["media"] = media
	return spec

func _compiles(spec: Dictionary) -> bool:
	return CardRuntime.compile_card(spec, CardRuntime.builtin_keywords()).get("ok", false)

func _schema() -> void:
	var hash := "ab".repeat(32)
	_check(_compiles(_unit({"effects": {"attack": "builtin:attack_tank", "death": hash}})), "builtin ids and recipe hashes compile")
	_check(_compiles(_unit({"effects": {"hit": "builtin:hit_large", "deploy": "builtin:summon", "heal": "builtin:heal", "trigger": "builtin:trigger", "play": "builtin:order_friendly"}})), "every slot compiles")
	_check(not _compiles(_unit({"effects": {"move": "builtin:summon"}})), "unknown slots are rejected")
	_check(not _compiles(_unit({"effects": {"attack": "builtin:nuke"}})), "unknown built-in effects are rejected")
	_check(not _compiles(_unit({"effects": {"attack": "AB".repeat(32)}})), "hashes are lower-case hex")
	_check(not _compiles(_unit({"effects": {"attack": RECIPE}})), "a recipe object never sits in a stored card")
	var with_token := _unit({"effects": {"attack": "builtin:attack_generic"}})
	with_token.tokens = [{"token_id": "t", "name": "衍生兵", "unit_class": "infantry", "attack": 1, "health": 1, "keywords": [], "media": {"effects": {"death": "builtin:death_vehicle"}}}]
	with_token.abilities = [{"trigger": "on_play", "effects": [{"op": "summon", "token_id": "t", "amount": 1, "row": "support"}]}]
	_check(_compiles(with_token), "tokens carry their own effects")

func _effect_files() -> void:
	var text := _text()
	var id := _id(text)
	var bytes := text.to_utf8_buffer()
	_check(CardEffectCache.parse(bytes, id).get("name") == "测试爆闪", "a file whose bytes hash to its id parses")
	_check(CardEffectCache.parse(bytes, "0".repeat(64)).is_empty(), "a file under the wrong id is refused")
	var broken := RECIPE.duplicate(true)
	broken.layers[1].amount = 999
	var broken_text := JSON.stringify(broken, "", false)
	_check(CardEffectCache.parse(broken_text.to_utf8_buffer(), _id(broken_text)).is_empty(), "an invalid recipe is refused even with a matching hash")
	_check(CardEffectCache.recipe_for("builtin:hit_large") == VfxLibrary.get_recipe("hit_large"), "builtin: resolves from the library")
	_check(CardEffectCache.custom_ids({"effects": {"attack": id, "hit": "builtin:hit_small", "death": id}}) == [id], "custom ids are listed once, builtins skipped")
	# Pack import copies effect-<id>.json files beside the pack into the cache.
	var folder := "user://test_card_effects_pack"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var good := FileAccess.open(folder.path_join("effect-%s.json" % id), FileAccess.WRITE)
	good.store_string(text)
	good.close()
	var bad := FileAccess.open(folder.path_join("effect-%s.json" % "1".repeat(64)), FileAccess.WRITE)
	bad.store_string(text)
	bad.close()
	CardEffectCache.recipes.erase(id)
	_check(CardEffectCache.import_beside(folder.path_join("pack-000000000000.pack.json")) == 1, "pack import accepts only files that match their names")
	_check(CardEffectCache.recipe_for(id).get("name") == "测试爆闪", "and the imported recipe is ready to play")
	_check(FileAccess.file_exists(CardEffectCache.DIRECTORY.path_join(id + ".json")), "and is kept in the local cache")
	for file in DirAccess.get_files_at(folder): DirAccess.remove_absolute(ProjectSettings.globalize_path(folder.path_join(file)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))

func _face(uid: int, position: Vector2, media := {}) -> CardFace:
	var face := CardFace.new()
	face.spec = {"name": "单位%d" % uid, "kind": "unit", "unit_class": "tank", "cost": 2, "attack": 2, "health": 3, "keywords": [], "abilities": [], "media": media}
	face.compact = true
	face.size = Vector2(146, 200)
	face.position = position
	return face

func _presentation() -> void:
	var id := _id(_text())
	var presentation: Control = Presentation.new()
	presentation.size = Vector2(1440, 900)
	root.add_child(presentation)
	await process_frame
	_check(presentation.card_effect("attack", {"effects": {"attack": "builtin:attack_bomber"}}) == VfxLibrary.get_recipe("attack_bomber"), "a builtin slot replaces the default")
	_check(presentation.card_effect("attack", {"effects": {"hit": "builtin:hit_small"}}).is_empty(), "other moments keep their defaults")
	_check(presentation.card_effect("summon", {"effects": {"deploy": id}}).get("name") == "测试爆闪", "summons use the deploy slot")
	_check(presentation.card_effect("counter", {"effects": {"play": id}}).get("name") == "测试爆闪", "counter reveals use the play slot")
	_check(presentation.card_effect("veteran", {"effects": {"trigger": id}}).is_empty(), "status cues are never replaced")
	var missing := "9".repeat(64)
	_check(presentation.card_effect("hit", {"effects": {"hit": missing}}).is_empty(), "a recipe that is not loaded falls back to the defaults")
	var attacker := _face(1, Vector2(400, 560), {"effects": {"attack": id}})
	var target := _face(2, Vector2(700, 320), {"effects": {"hit": "builtin:hit_hq", "death": id}})
	presentation.add_child(attacker)
	presentation.add_child(target)
	var faces := {"u:1": attacker, "u:2": target}
	var previous := {"u:1": {"position": attacker.position, "hp": 3}, "u:2": {"position": target.position, "hp": 3}}
	var events := [{"id": 1, "kind": "attack", "owner": 0, "amount": 1, "source_uid": 1, "target_uid": 2}, {"id": 2, "kind": "damage", "owner": 0, "amount": 2, "target_uid": 2, "target_owner": 1}, {"id": 3, "kind": "death", "owner": 1, "uid": 2}]
	presentation.play(events, faces, previous, [], 0, {})
	var jobs: Array = presentation.jobs.filter(func(job): return job.kind == "vfx")
	_check(jobs.size() == 3, "attack, hit and death are scheduled (%d)" % jobs.size())
	_check(jobs.any(func(job): return job.cue == "attack" and job.media.get("effects", {}).get("attack") == id), "the attack carries the attacker's effects")
	_check(jobs.any(func(job): return job.cue == "death" and job.media.get("effects", {}).get("death") == id), "the death carries the victim's effects")
	var played: Array = []
	for job in jobs: played.append(presentation.card_effect(job.cue, job.media).get("name", "default"))
	_check(played.count("测试爆闪") == 2 and played.has(VfxLibrary.get_recipe("hit_hq").name), "custom, builtin and custom recipes are chosen (%s)" % [played])
	for frame in 120:
		await process_frame
		if not presentation.running: break
	_check(jobs.all(func(job): return job.fired), "every effect was handed to the stage")
	_check(presentation.stage.busy(), "and the custom recipes play")
	presentation.queue_free()
