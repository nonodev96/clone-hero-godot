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
  // Makes several stems last 1/speed times as long at the same pitch. Short slices of the
  // original are overlapped, each taken from where it best continues the previous one
  // (WSOLA). The stems share the cuts, so they stay in step with each other.
  stretch(notify, speed, rate) {
    const stems = this.stems.map((buffer) => new Float32Array(buffer));
    this.stems = [];
    const frames = stems[0].length / 2;
    const hop = Math.round(rate * 0.022 / 4) * 4, size = hop * 2, reach = Math.round(rate * 0.012 / 4);
    const mono = new Float32Array(frames + size * 2), coarse = new Float32Array(mono.length >> 2);
    for (const stem of stems) for (let n = 0; n < frames; n++) mono[n] += stem[n * 2] + stem[n * 2 + 1];
    for (let n = 0; n < coarse.length; n++) coarse[n] = mono[n * 4] + mono[n * 4 + 1] + mono[n * 4 + 2] + mono[n * 4 + 3];
    const likeness = (data, a, b, length) => {
      let product = 0, energy = 1e-6;
      for (let n = 0; n < length; n++) { product += data[a + n] * data[b + n]; energy += data[b + n] * data[b + n]; }
      return product / Math.sqrt(energy);
    };
    const length = Math.floor(frames / speed), cuts = [0];
    for (let i = 1; i * hop < length; i++) {
      const next = Math.min(cuts[i - 1] + hop, frames), middle = (i + 1) * hop * speed;
      // What counts is where the middle of each slice falls: that is its loudest point.
      const ideal = Math.max(0, Math.min(Math.round(middle - hop), frames));
      let best = ideal >> 2, top = -Infinity;
      for (let c = Math.max((ideal >> 2) - reach, 0); c <= (ideal >> 2) + reach; c++) {
        const value = likeness(coarse, next >> 2, c, hop >> 2);
        if (value > top) { top = value; best = c; }
      }
      let cut = best * 4;
      top = -Infinity;
      for (let c = Math.max(best * 4 - 4, 0); c <= best * 4 + 4; c++) {
        const value = likeness(mono, next, c, hop);
        if (value > top) { top = value; cut = c; }
      }
      cuts.push(cut);
    }
    const fade = Float32Array.from({ length: size }, (_, n) => 0.5 - 0.5 * Math.cos(Math.PI * n / hop));
    stems.forEach((stem, index) => {
      const sum = new Float32Array((length + size) * 2);
      cuts.forEach((cut, i) => {
        const at = i * hop;
        for (let n = i ? 0 : hop; n < size && cut + n < frames; n++) {
          sum[(at + n) * 2] += stem[(cut + n) * 2] * fade[n];
          sum[(at + n) * 2 + 1] += stem[(cut + n) * 2 + 1] * fade[n];
        }
        if (!i) for (let n = 0; n < hop * 2; n++) sum[n] = stem[n];
      });
      const pcm = new Int16Array(length * 2);
      for (let n = 0; n < pcm.length; n++) pcm[n] = Math.max(-1, Math.min(1, sum[n])) * 32767;
      notify(index, pcm.buffer);
    });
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


## Stretches stems in time without changing their pitch. Returns 16-bit stereo samples.
static func stretch(stems: Array[PackedVector2Array], speed: float, rate: float) -> Array[PackedByteArray]:
	for stem in stems:
		bridge().addStem(Marshalls.raw_to_base64(stem.to_byte_array()))
	var result: Array[PackedByteArray] = []
	_callback = JavaScriptBridge.create_callback(
		func(args: Array) -> void:
			result.append(JavaScriptBridge.js_buffer_to_packed_byte_array(args[1]))
	)
	bridge().stretch(_callback, speed, rate)
	return result
