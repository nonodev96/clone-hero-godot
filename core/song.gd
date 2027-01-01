class_name Song
extends RefCounted
## A song folder in Clone Hero format: notes, song.ini and audio.

const AUDIO: Array[String] = ["ogg", "mp3", "wav", "opus"]
## Known audio stems and the instrument each one plays.
const STEMS := {
	"song": "", "guitar": "Guitar", "rhythm": "Rhythm", "bass": "Bass", "keys": "Keys",
	"vocals": "", "vocals_1": "", "vocals_2": "", "drums": "", "drums_1": "", "drums_2": "",
	"drums_3": "", "drums_4": "", "crowd": "",
}
const CHART_KEYS := {
	"musicstream": "", "guitarstream": "Guitar", "rhythmstream": "Rhythm",
	"bassstream": "Bass", "keysstream": "Keys", "drumstream": "", "drum2stream": "",
	"drum3stream": "", "drum4stream": "", "vocalstream": "", "crowdstream": "",
}

var folder := ""
var user_added := false  # opened by the user
var title := ""
var artist := ""
var charter := ""
var delay := 0.0  # seconds until the audio comes in
var duration := 0.0
var chart: Chart
## Audio file path -> instrument it carries, or "" for backing tracks.
var audios: Dictionary[String, String] = {}
var error := ""


static func read_ini(text_value: String) -> Dictionary[String, String]:
	var data_bytes: Dictionary[String, String] = {}
	for line in text_value.split("\n"):
		line = line.strip_edges()
		var equals := line.find("=")
		if equals > 0 and not line.begins_with(";") and not line.begins_with("["):
			data_bytes[line.substr(0, equals).strip_edges().to_lower()] = line.substr(equals + 1).strip_edges()
	return data_bytes


## Removes the color tags Clone Hero allows in texts.
static func strip_tags(text_value: String) -> String:
	var tags := RegEx.create_from_string("<[^>]*>")
	return tags.sub(text_value, "", true).strip_edges()


static func open_song(song_folder: String, names: PackedStringArray) -> Song:
	var song := Song.new()
	song.folder = song_folder
	var ini: Dictionary[String, String] = {}
	if names.has("song.ini"):
		ini = read_ini(ChartReader.text_value(FileAccess.get_file_as_bytes(song_folder.path_join("song.ini"))))
	var notes_file := pick_notes_file(names)
	if notes_file == "":
		song.error = "ERROR_NO_NOTES"
		return song
	var data_bytes := FileAccess.get_file_as_bytes(song_folder.path_join(notes_file))
	if notes_file.get_extension() == "chart":
		song.chart = ChartReader.read(data_bytes)
	else:
		song.chart = MidiReader.read(data_bytes, ini)
	if song.chart == null or song.chart.tracks.is_empty():
		song.error = "ERROR_NO_GUITAR"
		return song

	var p := song.chart
	song.title = strip_tags(ini.get("name", p.field("name")))
	if song.title == "":
		song.title = song_folder.get_file()
	song.artist = strip_tags(ini.get("artist", p.field("artist")))
	song.charter = strip_tags(ini.get("charter", ini.get("frets", p.field("charter"))))
	song.delay = ini["delay"].to_float() / 1000.0 if ini.has("delay") else p.offset_seconds
	for track in p.tracks:
		var last_note: Chart.Note = track.notes.back()
		song.duration = maxf(
			song.duration, p.tick_to_seconds(last_note.tick + last_note.longest_length())
		)

	for key: String in CHART_KEYS:
		var entry_name := p.field(key).replace("\\", "/").get_file().to_lower()
		if entry_name != "" and names.has(entry_name) and entry_name.get_extension() in AUDIO:
			song.audios[song_folder.path_join(entry_name)] = CHART_KEYS[key]
	for entry_name in names:
		var path := song_folder.path_join(entry_name)
		if entry_name.get_extension() in AUDIO and STEMS.has(entry_name.get_basename()):
			if not song.audios.has(path):
				song.audios[path] = STEMS[entry_name.get_basename()]
	if song.audios.is_empty():
		# With no known names, the audio is used if there is only one file.
		var loose := Array(names).filter(
			func(n: String) -> bool: return n.get_extension() in AUDIO and n != "preview.ogg"
		)
		if loose.size() == 1:
			song.audios[song_folder.path_join(loose[0])] = ""
	if song.audios.is_empty():
		song.error = "ERROR_NO_AUDIO"
	return song


static func pick_notes_file(names: PackedStringArray) -> String:
	for entry_name in ["notes.chart", "notes.mid"]:
		if names.has(entry_name):
			return entry_name
	for entry_name in names:
		if entry_name.get_extension() in ["chart", "mid"]:
			return entry_name
	return ""
