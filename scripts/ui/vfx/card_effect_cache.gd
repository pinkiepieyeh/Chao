class_name CardEffectCache
extends RefCounted
## Card effects (media.effects): "builtin:<id>" or the SHA-256 of a chao-vfx-v1 recipe stored as
## data/effects/<id>.json. Recipes are bundled with the game, cached under user://card-effects, or
## downloaded on first use; the bytes must hash to the id and the recipe must pass VfxRecipe.validate.
## A recipe that is not ready yet never delays a battle: the built-in effects play instead.

const MAX_BYTES := 32 * 1024
const DIRECTORY := "user://card-effects"
static var recipes: Dictionary = {}
static var running: Dictionary = {}
static var failures: Dictionary = {}

## The recipe for one slot value, or {} when it is unknown, invalid or still downloading.
static func recipe_for(value: String) -> Dictionary:
	if value.begins_with("builtin:"): return VfxLibrary.get_recipe(value)
	return recipes.get(value, {})

## Effect ids (custom ones only) a card media block refers to.
static func custom_ids(media: Variant) -> Array:
	var ids: Array = []
	if not media is Dictionary or not media.get("effects") is Dictionary: return ids
	for slot in media.effects:
		var value := str(media.effects[slot])
		if CardArtCache.valid_id(value) and not value in ids: ids.append(value)
	return ids

## Starts loading every custom effect of a card media block; returns immediately.
static func prefetch(media: Variant, tree: SceneTree) -> void:
	if tree == null: return
	for id in custom_ids(media):
		if not recipes.has(id) and not running.has(id): fetch(id, tree)

static func fetch(id: String, tree: SceneTree) -> Dictionary:
	if not CardArtCache.valid_id(id): return {}
	if recipes.has(id): return recipes[id]
	if running.has(id):
		while running.has(id): await tree.process_frame
		return recipes.get(id, {})
	if int(failures.get(id, 0)) > Time.get_ticks_msec(): return {}
	var bundled := "res://data/effects/" + id + ".json"
	var cached := DIRECTORY.path_join(id + ".json")
	var bytes := FileAccess.get_file_as_bytes(bundled) if FileAccess.file_exists(bundled) else FileAccess.get_file_as_bytes(cached) if FileAccess.file_exists(cached) else PackedByteArray()
	var downloaded := bytes.is_empty()
	if downloaded:
		running[id] = true
		bytes = await CardArtCache.download("data/effects/" + id + ".json", MAX_BYTES, tree)
		running.erase(id)
	var recipe := parse(bytes, id)
	if recipe.is_empty():
		failures[id] = Time.get_ticks_msec() + 30000
		return {}
	if downloaded: _store(id, bytes)
	recipes[id] = recipe
	return recipe

## Parses and checks the bytes of an effect file; {} when they do not match the id or are not a valid recipe.
static func parse(bytes: PackedByteArray, id: String) -> Dictionary:
	if bytes.is_empty() or bytes.size() > MAX_BYTES: return {}
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	if hash.finish().hex_encode() != id: return {}
	var parsed: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not parsed is Dictionary or not VfxRecipe.validate(parsed).is_empty(): return {}
	return parsed

## Copies effect-<id>.json files next to an imported pack into the local cache. Returns how many were accepted.
static func import_beside(pack_path: String) -> int:
	var folder := pack_path.get_base_dir()
	var count := 0
	for file in DirAccess.get_files_at(folder):
		if not file.begins_with("effect-") or not file.ends_with(".json"): continue
		var id := file.trim_prefix("effect-").trim_suffix(".json")
		var bytes := FileAccess.get_file_as_bytes(folder.path_join(file))
		var recipe := parse(bytes, id)
		if recipe.is_empty(): continue
		_store(id, bytes)
		recipes[id] = recipe
		failures.erase(id)
		count += 1
	return count

static func _store(id: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIRECTORY))
	var file := FileAccess.open(DIRECTORY.path_join(id + ".json"), FileAccess.WRITE)
	if file: file.store_buffer(bytes)
