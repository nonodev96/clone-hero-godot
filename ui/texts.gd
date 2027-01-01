class_name Texts
## Interface texts in Spanish and English: key -> [Spanish, English].

const TEXTS := {
	"TAGLINE": ["Toca la guitarra con lo que tengas a mano", "Play guitar with whatever you have at hand"],
	"OPEN_SONG": ["Abrir canción", "Open song"],
	"OPEN_SONG_HELP": [
		"Un .zip o .sng, o los archivos de la carpeta de una canción de Clone Hero. También puedes arrastrarlos aquí. Se guardan en este dispositivo.",
		"A .zip or .sng, or the files in a Clone Hero song folder. You can also drop them here. They stay on this device."],
	"OPENING": ["Abriendo la canción…", "Opening the song…"],
	"LOADING": ["Preparando el audio…", "Preparing the audio…"],
	"SONG_ADDED": ["Canción añadida", "Song added"],
	"SONGS_ADDED": ["%d canciones añadidas", "%d songs added"],
	"REMOVE": ["Quitar", "Remove"],
	"REMOVE_CONFIRM": ["Pulsa otra vez para quitarla", "Press again to remove it"],
	"PLAY": ["Tocar", "Play"],
	"DEMO": ["Ver demostración", "Watch a demo"],
	"DEMO_LABEL": ["DEMOSTRACIÓN", "DEMO"],
	"SETTINGS": ["Ajustes", "Settings"],
	"BACK": ["Volver", "Back"],
	"DIFFICULTY": ["Dificultad", "Difficulty"],
	"INSTRUMENT": ["Instrumento", "Instrument"],
	"Easy": ["Fácil", "Easy"], "Medium": ["Media", "Medium"],
	"Hard": ["Difícil", "Hard"], "Expert": ["Experto", "Expert"],
	"Guitar": ["Guitarra", "Guitar"], "Co-op": ["Cooperativo", "Co-op"], "Bass": ["Bajo", "Bass"],
	"Rhythm": ["Rítmica", "Rhythm"], "Keys": ["Teclado", "Keys"],
	"NOTES": ["%d notas", "%d notes"],
	"CHARTED_BY": ["Partitura de %s", "Charted by %s"],
	"BEST": ["Mejor: %s", "Best: %s"],
	"STRUMLESS": ["Tocar sin rasguear", "Play without strumming"],
	"STRUMLESS_HELP": [
		"Basta con pulsar el traste a tiempo.",
		"Just press the fret in time."],
	"STRUM_HELP": [
		"Mantén los trastes y rasguea a tiempo.",
		"Hold the frets and strum in time."],
	"FRET_KEYS": ["Trastes: %s", "Frets: %s"], "STRUM_KEY": ["Rasgueo: %s", "Strum: %s"],
	"NOTE_SPEED": ["Velocidad de las notas", "Note speed"],
	"AUDIO_DELAY": ["Retardo del sonido", "Audio delay"],
	"CALIBRATE": ["Calibrar", "Calibrate"],
	"CALIBRATE_HELP": [
		"Pulsa cualquier tecla, o toca la pantalla, al ritmo de los golpes. Van %d de 12.",
		"Press any key, or tap the screen, in time with the clicks. %d of 12 so far."],
	"CALIBRATE_UNEVEN": [
		"Los golpes han salido muy irregulares. Prueba otra vez.",
		"Your taps were too uneven. Try again."],
	"CALIBRATE_OK": ["Retardo medido: %d ms", "Measured delay: %d ms"],
	"MUSIC_VOLUME": ["Volumen de la música", "Music volume"],
	"EFFECTS_VOLUME": ["Volumen de los efectos", "Effects volume"],
	"LEFT_HANDED": ["Modo zurdo", "Left-handed"],
	"LANGUAGE": ["Idioma", "Language"],
	"CONTROLS": ["Controles", "Controls"],
	"CONTROLS_HELP": [
		"Elige una acción y pulsa la tecla o el botón de tu guitarra.",
		"Choose an action, then press the key or the button on your guitar."],
	"PRESS_ANY": ["Pulsa una tecla o un botón…", "Press a key or a button…"],
	"RESET_CONTROLS": ["Restablecer controles", "Reset controls"],
	"fret_1": ["Traste verde", "Green fret"], "fret_2": ["Traste rojo", "Red fret"],
	"fret_3": ["Traste amarillo", "Yellow fret"], "fret_4": ["Traste azul", "Blue fret"],
	"fret_5": ["Traste naranja", "Orange fret"],
	"strum_up": ["Rasgueo arriba", "Strum up"], "strum_down": ["Rasgueo abajo", "Strum down"],
	"star_power": ["Star Power", "Star Power"], "whammy": ["Palanca", "Whammy"],
	"pause": ["Pausa", "Pause"],
	"KEY_NAME_UP": ["Flecha arriba", "Up arrow"], "KEY_NAME_DOWN": ["Flecha abajo", "Down arrow"],
	"KEY_NAME_SPACE": ["Espacio", "Space"],
	"BUTTON": ["Botón %d", "Button %d"], "AXIS": ["Eje %d%s", "Axis %d%s"],
	"PAUSED": ["Pausa", "Paused"], "RESUME": ["Seguir", "Resume"],
	"RESTART": ["Empezar de nuevo", "Restart"], "CHOOSE_ANOTHER": ["Elegir otra canción", "Choose another song"],
	"ACTIVATE_SP": ["¡ACTIVA STAR POWER!", "ACTIVATE STAR POWER!"],
	"PERFECT": ["¡PERFECTO!", "PERFECT!"], "GOOD": ["¡BIEN!", "GOOD!"],
	"EARLY": ["PRONTO", "EARLY"], "LATE": ["TARDE", "LATE"], "MISS": ["FALLO", "MISS"],
	"STREAK_LOST": ["Racha de %d perdida", "%d note streak lost"],
	"STREAK": ["Racha de %d", "%d note streak"],
	"NOTES_HIT": ["Notas acertadas", "Notes hit"],
	"BEST_STREAK": ["Mejor racha", "Best streak"], "OVERSTRUMS": ["Rasgueos de más", "Overstrums"],
	"PHRASES": ["Frases de Star Power", "Star Power phrases"],
	"NEW_RECORD": ["Nuevo récord", "New record"],
	"ERROR_NO_NOTES": [
		"No hay ninguna partitura: falta notes.chart o notes.mid.",
		"There is no chart: notes.chart or notes.mid is missing."],
	"ERROR_NO_GUITAR": [
		"La partitura no se puede leer o no tiene ninguna pista de cinco trastes.",
		"The chart can't be read or has no five-fret track."],
	"ERROR_NO_AUDIO": [
		"Falta el audio. Elige a la vez las notas y los archivos .ogg, .mp3, .opus o .wav.",
		"The audio is missing. Choose the notes and the .ogg, .mp3, .opus or .wav files together."],
	"ERROR_SAVING": ["No se ha podido guardar: no queda espacio.", "Couldn't save: there is no space left."],
	"ERROR_AUDIO": ["No se ha podido leer el audio de esta canción.", "This song's audio can't be read."],
}


static func setup() -> void:
	var es := Translation.new()
	es.locale = "es"
	var en := Translation.new()
	en.locale = "en"
	for key: String in TEXTS:
		es.add_message(key, TEXTS[key][0])
		en.add_message(key, TEXTS[key][1])
	TranslationServer.add_translation(es)
	TranslationServer.add_translation(en)
