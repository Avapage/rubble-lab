extends RefCounted
## Atomic save with schema version and backup recovery.

const PATH := "user://save.json"
const TMP := "user://save.tmp.json"
const BACKUP := "user://save.backup.json"
const SCHEMA := 1

static func defaults() -> Dictionary:
	return {
		"schema": SCHEMA,
		"total_score": 0,
		"glass_broken": 0,
		"barrel_chains": 0,
		"towers_dropped": 0,
		"contract_stars": {},
		"ball_color": 0,
		"environment": 0,
		"settings": {"shake": 1.0, "haptics": true, "flash": true, "quality": 2, "language": "en", "left_handed": false, "auto_slow": true},
	}

static func load_save() -> Dictionary:
	for candidate in [PATH, BACKUP]:
		if FileAccess.file_exists(candidate):
			var text: String = FileAccess.get_file_as_string(candidate)
			var parsed: Variant = JSON.parse_string(text)
			if parsed is Dictionary and int(parsed.get("schema", 0)) == SCHEMA:
				var merged: Dictionary = defaults()
				for key in parsed.keys():
					merged[key] = parsed[key]
				return merged
	return defaults()

static func store(data: Dictionary) -> bool:
	data["schema"] = SCHEMA
	var text: String = JSON.stringify(data)
	var file := FileAccess.open(TMP, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	file.close()
	if FileAccess.file_exists(PATH):
		var old: String = FileAccess.get_file_as_string(PATH)
		var backup := FileAccess.open(BACKUP, FileAccess.WRITE)
		if backup != null:
			backup.store_string(old)
			backup.close()
	var dir := DirAccess.open("user://")
	if dir == null:
		return false
	if dir.file_exists("save.json"):
		dir.remove("save.json")
	if dir.rename("save.tmp.json", "save.json") != OK:
		return false
	var backup := FileAccess.open(BACKUP, FileAccess.WRITE)
	if backup != null:
		backup.store_string(text)
		backup.close()
	return true
