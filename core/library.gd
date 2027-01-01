class_name Library
## Bundled songs and those the user opens, which are stored in user://songs.
## On the web, user:// is browser storage: nothing leaves the device.

const USER_SONGS := "user://songs"
const BUNDLED := {
	"res://songs/first-rehearsal": ["notes.chart", "song.ini", "song.ogg", "guitar.ogg"],
	"res://songs/turbine": ["notes.chart", "song.ini", "song.ogg", "guitar.ogg"],
}


static func load_all() -> Array[Song]:
	var list: Array[Song] = []
	for folder: String in BUNDLED:
		list.append(Song.open_song(folder, PackedStringArray(BUNDLED[folder])))
	DirAccess.make_dir_recursive_absolute(USER_SONGS)
	for entry_name in DirAccess.get_directories_at(USER_SONGS):
		var folder := USER_SONGS.path_join(entry_name)
		var song := Song.open_song(folder, DirAccess.get_files_at(folder))
		song.user_added = true
		if song.error == "":
			list.append(song)
	return list


## Reads disk paths (files, folders, .zip or .sng) and stores their songs.
static func import_paths(paths: PackedStringArray) -> Dictionary:
	var files: Dictionary[String, PackedByteArray] = {}
	for path in paths:
		_read_path(path, path.get_file(), files)
	return import_files(files)


static func _read_path(
	path: String, entry_name: String, files: Dictionary[String, PackedByteArray]
) -> void:
	if DirAccess.dir_exists_absolute(path):
		for child in DirAccess.get_files_at(path):
			_read_path(path.path_join(child), entry_name.path_join(child), files)
		for subfolder in DirAccess.get_directories_at(path):
			_read_path(path.path_join(subfolder), entry_name.path_join(subfolder), files)
	elif _is_relevant(entry_name):
		files[entry_name] = FileAccess.get_file_as_bytes(path)


static func _is_relevant(entry_name: String) -> bool:
	return entry_name.get_extension().to_lower() in ["chart", "mid", "ini", "zip", "sng"] + Song.AUDIO


## Stores the songs found in "files" (relative path -> data).
## Returns { saved: folders, error: text key or "" }.
static func import_files(files: Dictionary[String, PackedByteArray]) -> Dictionary:
	var groups: Dictionary[String, Dictionary] = {}
	for entry_name in files:
		match entry_name.get_extension().to_lower():
			"zip": _open_zip(entry_name, files[entry_name], groups)
			"sng": groups[entry_name] = SngReader.read(files[entry_name])
			_: _collect(groups, entry_name, files[entry_name])
	var result := {"saved": [], "error": ""}
	for group in groups:
		var content := groups[group]
		var names := PackedStringArray(content.keys())
		if Song.pick_notes_file(names) == "":
			continue
		# The folder comes from the notes, so opening a song twice doesn't duplicate it.
		var notes: PackedByteArray = content[Song.pick_notes_file(names)]
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		if not notes.is_empty():
			digest.update(notes)
		var folder := USER_SONGS.path_join(digest.finish().hex_encode().left(16))
		DirAccess.make_dir_recursive_absolute(folder)
		for entry_name in names:
			var file := FileAccess.open(folder.path_join(entry_name), FileAccess.WRITE)
			if file == null or not file.store_buffer(content[entry_name]):
				result.error = "ERROR_SAVING"
				break
			file.close()
		if result.error == "":
			var song := Song.open_song(folder, DirAccess.get_files_at(folder))
			result.error = song.error
		if result.error != "":
			remove_button(folder)
		else:
			result.saved.append(folder)
	if result.saved.is_empty() and result.error == "":
		result.error = "ERROR_NO_NOTES"
	return result


static func _collect(
	groups: Dictionary[String, Dictionary], path: String, data_bytes: PackedByteArray
) -> void:
	var entry_name := path.get_file().to_lower()
	if entry_name.get_extension() in ["zip", "sng"] or not _is_relevant(entry_name):
		return
	groups.get_or_add(path.get_base_dir(), {})[entry_name] = data_bytes


static func _open_zip(
	entry_name: String, data_bytes: PackedByteArray, groups: Dictionary[String, Dictionary]
) -> void:
	var temp_path := "user://import.zip"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return
	file.store_buffer(data_bytes)
	file.close()
	var zip := ZIPReader.new()
	if zip.open(temp_path) == OK:
		for path in zip.get_files():
			if path.ends_with("/") or not _is_relevant(path):
				continue
			if path.get_extension().to_lower() == "sng":
				groups[entry_name + "/" + path] = SngReader.read(zip.read_file(path))
			else:
				_collect(groups, entry_name + "/" + path, zip.read_file(path))
		zip.close()
	DirAccess.remove_absolute(temp_path)


static func remove_button(folder: String) -> void:
	if not folder.begins_with(USER_SONGS + "/"):
		return
	for entry_name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(entry_name))
	DirAccess.remove_absolute(folder)
