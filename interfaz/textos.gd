class_name Textos
## Textos de la interfaz en español e inglés: clave -> [español, inglés].

const TEXTOS := {
	"LEMA": ["Toca la guitarra con lo que tengas a mano", "Play guitar with whatever you have at hand"],
	"ABRIR": ["Abrir canción", "Open song"],
	"ABRIR_AYUDA": [
		"Un .zip o .sng, o los archivos de la carpeta de una canción de Clone Hero. También puedes arrastrarlos aquí. Se guardan en este dispositivo.",
		"A .zip or .sng, or the files in a Clone Hero song folder. You can also drop them here. They stay on this device."],
	"ABRIENDO": ["Abriendo la canción…", "Opening the song…"],
	"CARGANDO": ["Preparando el audio…", "Preparing the audio…"],
	"ANADIDA": ["Canción añadida", "Song added"],
	"ANADIDAS": ["%d canciones añadidas", "%d songs added"],
	"BORRAR": ["Quitar", "Remove"],
	"BORRAR_SEGURO": ["Pulsa otra vez para quitarla", "Press again to remove it"],
	"TOCAR": ["Tocar", "Play"],
	"DEMO": ["Ver demostración", "Watch a demo"],
	"DEMOSTRACION": ["DEMOSTRACIÓN", "DEMO"],
	"AJUSTES": ["Ajustes", "Settings"],
	"VOLVER": ["Volver", "Back"],
	"DIFICULTAD": ["Dificultad", "Difficulty"],
	"INSTRUMENTO": ["Instrumento", "Instrument"],
	"Easy": ["Fácil", "Easy"], "Medium": ["Media", "Medium"],
	"Hard": ["Difícil", "Hard"], "Expert": ["Experto", "Expert"],
	"Guitar": ["Guitarra", "Guitar"], "Co-op": ["Cooperativo", "Co-op"], "Bass": ["Bajo", "Bass"],
	"Rhythm": ["Rítmica", "Rhythm"], "Keys": ["Teclado", "Keys"],
	"NOTAS": ["%d notas", "%d notes"],
	"PARTITURA_DE": ["Partitura de %s", "Charted by %s"],
	"MEJOR": ["Mejor: %s", "Best: %s"],
	"SIN_RASGUEO": ["Tocar sin rasguear", "Play without strumming"],
	"SIN_RASGUEO_AYUDA": [
		"Basta con pulsar el traste a tiempo.",
		"Just press the fret in time."],
	"CON_RASGUEO_AYUDA": [
		"Mantén los trastes y rasguea a tiempo.",
		"Hold the frets and strum in time."],
	"TECLA_TRASTES": ["Trastes: %s", "Frets: %s"], "TECLA_RASGUEO": ["Rasgueo: %s", "Strum: %s"],
	"VELOCIDAD": ["Velocidad de las notas", "Note speed"],
	"CALIBRACION": ["Retardo del sonido", "Audio delay"],
	"CALIBRAR": ["Calibrar", "Calibrate"],
	"CALIBRAR_AYUDA": [
		"Pulsa cualquier tecla, o toca la pantalla, al ritmo de los golpes. Van %d de 12.",
		"Press any key, or tap the screen, in time with the clicks. %d of 12 so far."],
	"CALIBRAR_MAL": [
		"Los golpes han salido muy irregulares. Prueba otra vez.",
		"Your taps were too uneven. Try again."],
	"CALIBRAR_BIEN": ["Retardo medido: %d ms", "Measured delay: %d ms"],
	"VOLUMEN": ["Volumen de la música", "Music volume"],
	"EFECTOS": ["Volumen de los efectos", "Effects volume"],
	"ZURDO": ["Modo zurdo", "Left-handed"],
	"IDIOMA": ["Idioma", "Language"],
	"CONTROLES": ["Controles", "Controls"],
	"CONTROLES_AYUDA": [
		"Elige una acción y pulsa la tecla o el botón de tu guitarra.",
		"Choose an action, then press the key or the button on your guitar."],
	"PULSA": ["Pulsa una tecla o un botón…", "Press a key or a button…"],
	"RESTABLECER": ["Restablecer controles", "Reset controls"],
	"traste_1": ["Traste verde", "Green fret"], "traste_2": ["Traste rojo", "Red fret"],
	"traste_3": ["Traste amarillo", "Yellow fret"], "traste_4": ["Traste azul", "Blue fret"],
	"traste_5": ["Traste naranja", "Orange fret"],
	"rasgueo_arriba": ["Rasgueo arriba", "Strum up"], "rasgueo_abajo": ["Rasgueo abajo", "Strum down"],
	"star_power": ["Star Power", "Star Power"], "palanca": ["Palanca", "Whammy"],
	"pausa": ["Pausa", "Pause"],
	"TECLA_ARRIBA": ["Flecha arriba", "Up arrow"], "TECLA_ABAJO": ["Flecha abajo", "Down arrow"],
	"TECLA_ESPACIO": ["Espacio", "Space"],
	"BOTON": ["Botón %d", "Button %d"], "EJE": ["Eje %d%s", "Axis %d%s"],
	"PAUSA": ["Pausa", "Paused"], "SEGUIR": ["Seguir", "Resume"],
	"REPETIR": ["Empezar de nuevo", "Restart"], "SALIR": ["Elegir otra canción", "Choose another song"],
	"ACTIVAR_SP": ["¡ACTIVA STAR POWER!", "ACTIVATE STAR POWER!"],
	"RACHA": ["Racha de %d", "%d note streak"],
	"ACIERTOS": ["Notas acertadas", "Notes hit"],
	"MEJOR_RACHA": ["Mejor racha", "Best streak"], "DE_MAS": ["Rasgueos de más", "Overstrums"],
	"FRASES": ["Frases de Star Power", "Star Power phrases"],
	"RECORD": ["Nuevo récord", "New record"],
	"ERROR_SIN_NOTAS": [
		"No hay ninguna partitura: falta notes.chart o notes.mid.",
		"There is no chart: notes.chart or notes.mid is missing."],
	"ERROR_SIN_GUITARRA": [
		"La partitura no se puede leer o no tiene ninguna pista de cinco trastes.",
		"The chart can't be read or has no five-fret track."],
	"ERROR_SIN_AUDIO": [
		"Falta el audio. Elige a la vez las notas y los archivos .ogg, .mp3, .opus o .wav.",
		"The audio is missing. Choose the notes and the .ogg, .mp3, .opus or .wav files together."],
	"ERROR_GUARDAR": ["No se ha podido guardar: no queda espacio.", "Couldn't save: there is no space left."],
	"ERROR_AUDIO": ["No se ha podido leer el audio de esta canción.", "This song's audio can't be read."],
}


static func preparar() -> void:
	var es := Translation.new()
	es.locale = "es"
	var en := Translation.new()
	en.locale = "en"
	for clave: String in TEXTOS:
		es.add_message(clave, TEXTOS[clave][0])
		en.add_message(clave, TEXTOS[clave][1])
	TranslationServer.add_translation(es)
	TranslationServer.add_translation(en)
