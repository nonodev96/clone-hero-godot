class_name MusicPlayer
extends Node
## Plays the music and tells which second of the song it is at.
## The clock runs smoothly on system time and is gradually corrected with the audio's,
## which is the one in charge: that way notes neither jump nor drift.

## Beyond this error the clock jumps instead of being corrected gradually.
const LARGE_ERROR := 0.1

## One excerpt per bus, reused for the same reason as Web's mixes.
static var _excerpts: Dictionary[String, AudioStreamWAV] = {}

var time := 0.0
var running := false
## Difference between audio and clock on the last frame, for testing.
var error := 0.0

var _delay := 0.0
var _players: Array[AudioStreamPlayer] = []
var _sources: Dictionary[String, Array] = {}  # bus -> streams of the whole song
var _last := 0
var _since_play := 0.0
var _sounding := false
var _web: JavaScriptObject
var _web_start := 0.0  # browser clock instant at which the audio was at 0


## Loads the audio. The instrument is kept apart to mute it on a miss. Returns success.
func load_all(song: Song, instrument: String) -> bool:
	_delay = song.delay
	if not await _load_sources(song, instrument):
		return false
	for bus in _sources:
		for audio: AudioStream in _sources[bus]:
			if (
				OS.has_feature("web") and audio.can_be_sampled()
				and not AudioServer.is_stream_registered_as_sample(audio)
			):
				# Prepared now so there is no hitch when it starts playing.
				AudioServer.register_stream_as_sample(audio)
			_add_player(audio, bus)
	return not _players.is_empty()


## Loads only from one second of the song to another, lasting 1/speed times as long. The
## clock then tells stretched seconds. It can be called again to change the speed.
func load_excerpt(song: Song, instrument: String, from: float, to: float, speed: float) -> bool:
	halt()
	for player in _players:
		player.queue_free()
	_players.clear()
	if _sources.is_empty() and not await _load_sources(song, instrument):
		return false
	var start := maxf(from - song.delay, 0.0)
	var length := to - song.delay - start
	_delay = (start + song.delay) / speed
	if length <= 0.0:
		return true  # there is no music in that part
	var rate := AudioServer.get_mix_rate()
	var on_web := OS.has_feature("web")
	# Outside the web there is nothing to stretch with: it is played slower, and lower.
	var pace := 1.0 if on_web else speed
	var buses: Array[String] = _sources.keys()
	var stems: Array[PackedVector2Array] = []
	for bus in buses:
		stems.append(_mix(_sources[bus], start, int(length * rate / pace), pace))
	var samples: Array[PackedByteArray] = []
	if on_web and speed < 1.0:
		samples = Web.stretch(stems, speed, rate)
	else:
		samples.assign(stems.map(_to_16_bits))
	for i in buses.size():
		var audio: AudioStreamWAV = _excerpts.get_or_add(buses[i], AudioStreamWAV.new())
		audio.format = AudioStreamWAV.FORMAT_16_BITS
		audio.mix_rate = int(rate)
		audio.stereo = true
		audio.data = samples[i]
		if on_web:
			AudioServer.register_stream_as_sample(audio)
		_add_player(audio, buses[i])
	return true


func _add_player(audio: AudioStream, bus: String) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = audio
	player.bus = bus
	add_child(player)
	_players.append(player)


func _load_sources(song: Song, instrument: String) -> bool:
	if OS.has_feature("web"):
		_web = Web.audio_context()
	var groups: Dictionary[String, Array] = {"Instrument": [], "Music": []}
	for path in song.audios:
		var is_own := song.audios[path] == instrument
		groups["Instrument" if is_own else "Music"].append(path)
	for bus in groups:
		var paths: Array[String] = []
		paths.assign(groups[bus])
		if paths.is_empty():
			continue
		var audios: Array[AudioStream] = []
		if OS.has_feature("web") and song.user_added:
			var mixed := await Web.mix_files(bus, paths)
			if mixed:
				audios.append(mixed)
		if audios.is_empty():
			for path in paths:
				var audio := _open_stream(path)
				if audio:
					audios.append(audio)
		if audios.is_empty():
			_sources.clear()
			return false
		_sources[bus] = audios
	return not _sources.is_empty()


## Decodes a piece of several streams into one, with soft ends.
static func _mix(audios: Array, start: float, frames: int, pace: float) -> PackedVector2Array:
	var total := PackedVector2Array()
	for audio: AudioStream in audios:
		var playback := audio.instantiate_playback()
		playback.start(start)
		var part := playback.mix_audio(pace, frames) if start < audio.get_length() else PackedVector2Array()
		part.resize(frames)
		if total.is_empty():
			total = part
		else:
			for i in frames:
				total[i] += part[i]
	var soft := mini(int(AudioServer.get_mix_rate() * 0.2), frames / 2)
	for i in soft:
		total[i] *= float(i) / soft
		total[frames - 1 - i] *= float(i) / soft
	return total


static func _to_16_bits(frames: PackedVector2Array) -> PackedByteArray:
	var samples := PackedByteArray()
	samples.resize(frames.size() * 4)
	for i in frames.size():
		var frame := frames[i].clamp(-Vector2.ONE, Vector2.ONE) * 32767.0
		samples.encode_s16(i * 4, int(frame.x))
		samples.encode_s16(i * 4 + 2, int(frame.y))
	return samples


static func _open_stream(path: String) -> AudioStream:
	if path.begins_with("res://"):
		return load(path)
	match path.get_extension():
		"ogg": return AudioStreamOggVorbis.load_from_file(path)
		"mp3": return AudioStreamMP3.load_from_file(path)
		"wav": return AudioStreamWAV.load_from_file(path)
	return null


func begin(from: float) -> void:
	halt()
	time = from
	_last = Time.get_ticks_usec()
	running = true


func halt() -> void:
	time = now()
	running = false
	_sounding = false
	for player in _players:
		player.stop()


## Exact second of the song right now, even between two frames.
func now() -> float:
	if not running:
		return time
	return time + (Time.get_ticks_usec() - _last) / 1000000.0


func advance() -> void:
	if not running:
		return
	var instant := Time.get_ticks_usec()
	var delta := (instant - _last) / 1000000.0
	_last = instant
	time += delta
	var audio_position := time - _delay
	if not _sounding and audio_position >= 0.0:
		_sounding = true
		_since_play = 0.0
		if _web:
			_web_start = _web.currentTime - audio_position
		for player in _players:
			if audio_position < player.stream.get_length():
				player.play(audio_position)
	if not _sounding:
		return
	_since_play += delta
	var guide := _longest()
	if _since_play < 0.25 or guide == null:
		return  # the audio is still starting or has already ended
	var measured := 0.0
	if _web:
		measured = _web.currentTime - _web_start - Web.latency(_web)
	else:
		measured = (
			guide.get_playback_position() + AudioServer.get_time_since_last_mix()
			- AudioServer.get_output_latency()
		)
	error = measured - audio_position
	time += error if absf(error) > LARGE_ERROR else error * minf(delta * 4.0, 1.0)


func _longest() -> AudioStreamPlayer:
	var best: AudioStreamPlayer = null
	for player in _players:
		if player.playing and (best == null or player.stream.get_length() > best.stream.get_length()):
			best = player
	return best


## Turns the player's instrument down on a miss and back up on a hit.
func set_instrument_audible(audible: bool) -> void:
	var volume := linear_to_db(maxf(Settings.instrument_volume, 0.0001))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Instrument"), volume if audible else volume - 30.0)
