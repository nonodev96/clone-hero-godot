class_name Web
## What has to be asked of JavaScript in the browser: picking files and decoding audio,
## which the browser does faster than Godot and with Opus support.

const SOURCE := """
window.trastea = {
  pick(notify) {
    const input = document.createElement('input');
    input.type = 'file';
    input.multiple = true;
    input.accept = '.zip,.sng,.chart,.mid,.ini,.ogg,.mp3,.opus,.wav';
    input.style.display = 'none';
    input.onchange = async () => {
      const files = [...input.files];
      input.remove();
      notify('start', files.length, null);
      for (const file of files) {
        try { notify('file', file.name, await file.arrayBuffer()); }
        catch (e) { console.warn('Could not read ' + file.name, e); }
      }
      notify('end', '', null);
    };
    document.body.append(input);
    input.click();
  },
  stems: [],
  addStem(base64) {
    const text = atob(base64);
    const data = new Uint8Array(text.length);
    for (let i = 0; i < text.length; i++) data[i] = text.charCodeAt(i);
    this.stems.push(data.buffer);
  },
  async mix(notify) {
    const stems = this.stems;
    this.stems = [];
    try {
      const context = new OfflineAudioContext(2, 1, 44100);
      let left = new Float32Array(0), right = left;
      for (const stem of stems) {
        const audio = await context.decodeAudioData(stem);
        if (audio.length > left.length) {
          const a = new Float32Array(audio.length), b = new Float32Array(audio.length);
          a.set(left); b.set(right);
          left = a; right = b;
        }
        const l = audio.getChannelData(0);
        const r = audio.numberOfChannels > 1 ? audio.getChannelData(1) : l;
        for (let n = 0; n < l.length; n++) { left[n] += l[n]; right[n] += r[n]; }
      }
      const pcm = new Int16Array(left.length * 2);
      for (let n = 0; n < left.length; n++) {
        pcm[n * 2] = Math.max(-1, Math.min(1, left[n])) * 32767;
        pcm[n * 2 + 1] = Math.max(-1, Math.min(1, right[n])) * 32767;
      }
      notify(pcm.buffer);
    } catch (e) {
      console.warn('Could not read the audio', e);
      notify(null);
    }
  },
  // Godot gets presses once per frame. The moment each one happened is noted here, so it
  // is judged by that instant even on a slow device.
  stamps: { key: [], touch: [] },
  age(kind) {
    const stamp = this.stamps[kind].shift();
    return stamp === undefined ? 0 : Math.max(0, performance.now() - stamp) / 1000;
  },
  forget() {
    this.stamps.key.length = this.stamps.touch.length = 0;
  },
};
for (const type of ['keydown', 'keyup']) {
  addEventListener(type, (e) => {
    if (!e.repeat) trastea.stamps.key.push(e.timeStamp);
  }, true);
}
for (const type of ['touchstart', 'touchend', 'touchcancel']) {
  addEventListener(type, (e) => {
    for (const _ of e.changedTouches) trastea.stamps.touch.push(e.timeStamp);
  }, { capture: true, passive: true });
}
"""

static var _bridge: JavaScriptObject
static var _callback: JavaScriptObject  # must be kept or it is freed too early
## One mix per bus. They are reused because Godot doesn't free the browser's copy of a
## discarded AudioStream, and a song takes tens of megabytes.
static var _mixes: Dictionary[String, AudioStreamWAV] = {}
static var _mixed_paths: Dictionary[String, Array] = {}


static func bridge() -> JavaScriptObject:
	if _bridge == null:
		JavaScriptBridge.eval(SOURCE, true)
		_bridge = JavaScriptBridge.get_interface("trastea")
	return _bridge


## Seconds since the press being handled actually happened.
static func age(event: InputEvent) -> float:
	if event is InputEventKey:
		return bridge().age("key")
	if event is InputEventScreenTouch:
		return bridge().age("touch")
	return 0.0


## Opens the file picker. Calls on_start() and then on_done(files).
static func pick_files(on_start: Callable, on_done: Callable) -> void:
	var files: Dictionary[String, PackedByteArray] = {}
	_callback = JavaScriptBridge.create_callback(
		func(args: Array) -> void:
			match args[0]:
				"start": on_start.call()
				"file": files[args[1]] = JavaScriptBridge.js_buffer_to_packed_byte_array(args[2])
				"end": on_done.call(files)
	)
	bridge().pick(_callback)


## The browser's audio clock. Godot's playback position is no use here: its counter stays
## still for the first second and assumes the device runs at 44100 Hz.
static func audio_context() -> JavaScriptObject:
	return JavaScriptBridge.get_interface("trasteaAudio")


static func latency(context: JavaScriptObject) -> float:
	var total := 0.0
	for part: Variant in [context.baseLatency, context.outputLatency]:
		if part is float or part is int:
			total += part
	return total


## Decodes and mixes several files into one stream, ready to play on that bus.
## Returns null on failure.
static func mix_files(bus: String, paths: Array[String]) -> AudioStreamWAV:
	if _mixed_paths.get(bus, []) == paths:
		return _mixes[bus]
	for path in paths:
		bridge().addStem(Marshalls.raw_to_base64(FileAccess.get_file_as_bytes(path)))
	var response := {}
	_callback = JavaScriptBridge.create_callback(
		func(args: Array) -> void:
			response["pcm"] = (
				JavaScriptBridge.js_buffer_to_packed_byte_array(args[0]) if args[0] else PackedByteArray()
			)
	)
	bridge().mix(_callback)
	while response.is_empty():
		await (Engine.get_main_loop() as SceneTree).process_frame
	if response.pcm.is_empty():
		return null
	var audio: AudioStreamWAV = _mixes.get_or_add(bus, AudioStreamWAV.new())
	audio.format = AudioStreamWAV.FORMAT_16_BITS
	audio.mix_rate = 44100
	audio.stereo = true
	audio.data = response.pcm
	_mixed_paths[bus] = paths
	AudioServer.register_stream_as_sample(audio)
	return audio
