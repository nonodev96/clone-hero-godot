class_name Web
## Lo que en el navegador hay que pedirle a JavaScript: elegir archivos y descomprimir
## el audio, que el navegador hace más rápido que Godot y además entiende Opus.

const CODIGO := """
window.trastea = {
  elegir(aviso) {
    const entrada = document.createElement('input');
    entrada.type = 'file';
    entrada.multiple = true;
    entrada.accept = '.zip,.sng,.chart,.mid,.ini,.ogg,.mp3,.opus,.wav';
    entrada.style.display = 'none';
    entrada.onchange = async () => {
      const archivos = [...entrada.files];
      entrada.remove();
      aviso('empieza', archivos.length, null);
      for (const a of archivos) {
        try { aviso('archivo', a.name, await a.arrayBuffer()); }
        catch (e) { console.warn('No se ha podido leer ' + a.name, e); }
      }
      aviso('fin', '', null);
    };
    document.body.append(entrada);
    entrada.click();
  },
  grupo: [],
  apuntar(base64) {
    const texto = atob(base64);
    const datos = new Uint8Array(texto.length);
    for (let i = 0; i < texto.length; i++) datos[i] = texto.charCodeAt(i);
    this.grupo.push(datos.buffer);
  },
  async mezclar(aviso) {
    const pistas = this.grupo;
    this.grupo = [];
    try {
      const contexto = new OfflineAudioContext(2, 1, 44100);
      let izq = new Float32Array(0), der = izq;
      for (const pista of pistas) {
        const audio = await contexto.decodeAudioData(pista);
        if (audio.length > izq.length) {
          const a = new Float32Array(audio.length), b = new Float32Array(audio.length);
          a.set(izq); b.set(der);
          izq = a; der = b;
        }
        const i = audio.getChannelData(0);
        const d = audio.numberOfChannels > 1 ? audio.getChannelData(1) : i;
        for (let n = 0; n < i.length; n++) { izq[n] += i[n]; der[n] += d[n]; }
      }
      const pcm = new Int16Array(izq.length * 2);
      for (let n = 0; n < izq.length; n++) {
        pcm[n * 2] = Math.max(-1, Math.min(1, izq[n])) * 32767;
        pcm[n * 2 + 1] = Math.max(-1, Math.min(1, der[n])) * 32767;
      }
      aviso(pcm.buffer);
    } catch (e) {
      console.warn('No se ha podido leer el audio', e);
      aviso(null);
    }
  },
  // Godot recibe las pulsaciones una vez por fotograma. Aquí se apunta cuándo ocurrió
  // cada una, para juzgarla por ese instante aunque el dispositivo vaya lento.
  marcas: { tecla: [], toque: [] },
  edad(tipo) {
    const marca = this.marcas[tipo].shift();
    return marca === undefined ? 0 : Math.max(0, performance.now() - marca) / 1000;
  },
  olvidar() {
    this.marcas.tecla.length = this.marcas.toque.length = 0;
  },
};
for (const tipo of ['keydown', 'keyup']) {
  addEventListener(tipo, (e) => {
    if (!e.repeat) trastea.marcas.tecla.push(e.timeStamp);
  }, true);
}
for (const tipo of ['touchstart', 'touchend', 'touchcancel']) {
  addEventListener(tipo, (e) => {
    for (const _ of e.changedTouches) trastea.marcas.toque.push(e.timeStamp);
  }, { capture: true, passive: true });
}
"""

static var _puente: JavaScriptObject
static var _aviso: JavaScriptObject  # hay que guardarlo o se libera antes de tiempo
## Una mezcla por bus. Se reutilizan porque Godot no libera en el navegador el audio de
## un AudioStream descartado, y una canción ocupa decenas de megas.
static var _mezclas: Dictionary[String, AudioStreamWAV] = {}
static var _mezcladas: Dictionary[String, Array] = {}


static func puente() -> JavaScriptObject:
	if _puente == null:
		JavaScriptBridge.eval(CODIGO, true)
		_puente = JavaScriptBridge.get_interface("trastea")
	return _puente


## Segundos que han pasado desde que ocurrió la pulsación que se está atendiendo.
static func edad(evento: InputEvent) -> float:
	if evento is InputEventKey:
		return puente().edad("tecla")
	if evento is InputEventScreenTouch:
		return puente().edad("toque")
	return 0.0


## Abre el selector de archivos. Llama a empieza() y luego a listo(archivos).
static func elegir(empieza: Callable, listo: Callable) -> void:
	var archivos: Dictionary[String, PackedByteArray] = {}
	_aviso = JavaScriptBridge.create_callback(
		func(datos: Array) -> void:
			match datos[0]:
				"empieza": empieza.call()
				"archivo": archivos[datos[1]] = JavaScriptBridge.js_buffer_to_packed_byte_array(datos[2])
				"fin": listo.call(archivos)
	)
	puente().elegir(_aviso)


## Reloj del audio del navegador. La posición que da Godot aquí no sirve: su contador
## se queda parado el primer segundo y supone que el equipo suena a 44100 Hz.
static func contexto() -> JavaScriptObject:
	return JavaScriptBridge.get_interface("trasteaAudio")


static func retardo(el_contexto: JavaScriptObject) -> float:
	var total := 0.0
	for parte: Variant in [el_contexto.baseLatency, el_contexto.outputLatency]:
		if parte is float or parte is int:
			total += parte
	return total


## Descomprime y mezcla varios archivos en un solo audio, listo para sonar por ese bus.
## Devuelve null si falla.
static func mezclar(bus: String, rutas: Array[String]) -> AudioStreamWAV:
	if _mezcladas.get(bus, []) == rutas:
		return _mezclas[bus]
	for ruta in rutas:
		puente().apuntar(Marshalls.raw_to_base64(FileAccess.get_file_as_bytes(ruta)))
	var respuesta := {}
	_aviso = JavaScriptBridge.create_callback(
		func(datos: Array) -> void:
			respuesta["pcm"] = (
				JavaScriptBridge.js_buffer_to_packed_byte_array(datos[0]) if datos[0] else PackedByteArray()
			)
	)
	puente().mezclar(_aviso)
	while respuesta.is_empty():
		await (Engine.get_main_loop() as SceneTree).process_frame
	if respuesta.pcm.is_empty():
		return null
	var audio: AudioStreamWAV = _mezclas.get_or_add(bus, AudioStreamWAV.new())
	audio.format = AudioStreamWAV.FORMAT_16_BITS
	audio.mix_rate = 44100
	audio.stereo = true
	audio.data = respuesta.pcm
	_mezcladas[bus] = rutas
	AudioServer.register_stream_as_sample(audio)
	return audio
