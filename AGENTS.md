# AGENTS.md

Guía técnica del proyecto. El [README](README.md) es la presentación.

## Comandos

Godot 4.7.2, con la plantilla de exportación web sin hilos.

```bash
godot --headless --path . --import                                         # la primera vez y al añadir recursos o class_name
godot --headless --path . --script tests/run.gd                            # pruebas
mkdir -p build/web
godot --headless --path . --export-release Web build/web/index.html        # versión web
python3 -m http.server -d build/web                                        # verla en http://localhost:8000
python3 tools/generate_songs.py                                            # rehacer las canciones; necesita numpy y ffmpeg
```

Godot sale sin error aunque un script falle: busca `SCRIPT ERROR` en lo que escribe.

## Mapa

| Carpeta | Qué hay |
| --- | --- |
| `core` | Lectores (`.chart`, `.mid`, `.sng`), mapa de tempo, biblioteca de canciones y reglas. Sin pantalla ni sonido, para poder probarlo |
| `game` | La partida: `game_session.gd` une música, reglas y controles; `stage.gd` es el mástil en 3D; `hud.gd`, los puntos; `music_player.gd`, el audio y el reloj |
| `ui` | Menús, textos en español e inglés, calibrador y puente con JavaScript. `settings.gd` guarda las preferencias; `settings_screen.gd` es su pantalla, `widgets.gd` sus controles y `preview.gd` el mástil en directo |
| `songs`, `audio` | Generados por `tools/generate_songs.py` |
| `tests` | `run.gd`: cada función `test_…` es una prueba |

## Reglas

- Código en inglés: nombres, comentarios, archivos y pruebas. Documentación, commits y pull requests, en español. Sin atribuciones a una IA.
- Cada texto va en los dos idiomas, en `ui/texts.gd`.
- Un cambio en `core` lleva su prueba.
- Una preferencia nueva va en `Settings` (variable, `_names` y, si tiene límites, `RANGES` o `CHOICES`) y en su sección de `settings_screen.gd`. Quien la use debe leerla en cada fotograma o cuando cambie `Settings.revision`.
- Solo GDScript y el renderizador Compatibility: es lo que se exporta a web.
- Nada de lo que abre el usuario sale de su dispositivo.

## Lo que no es evidente

- **El reloj es el audio.** `MusicPlayer` avanza con el reloj del sistema y se corrige poco a poco con el del audio. En web no uses `get_playback_position()`: en Godot 4.7 se queda parado el primer segundo y supone 44100 Hz. Se usa `AudioContext.currentTime`; el script de `html/head_include`, en `export_presets.cfg`, lo deja en `window.trasteaAudio`.
- **Las pulsaciones se juzgan por cuándo ocurrieron**, no por el fotograma en el que llegan (`Web.age`). Los mandos no: el navegador solo deja mirarlos una vez por fotograma.
- **En web el audio se reproduce como muestra** (`default_playback_type.web=1`), con poco retardo. No admite efectos en los buses. Las canciones del usuario las descomprime el navegador.
- **Rendimiento.** Lo que cuesta son los píxeles, no GDScript, que ya se ejecuta dentro de WebAssembly.
  - `stage.gd` coloca las notas un poco por adelantado y mueve el grupo entero; solo las recoloca si algo cambia. El tamaño según la distancia, los cortes de las notas largas y el vuelo de las chispas los calculan los sombreadores.
  - El fondo se pinta a un octavo de resolución.
  - Cada pieza de `hud.gd` se redibuja solo cuando cambia lo que enseña, y los textos se animan con la escala: cada tamaño de letra nuevo hay que generarlo.
  - `quality.gd` decide el suavizado, la resolución y el resplandor del 3D. En automático los baja si la partida no llega a 48 fps, y recuerda dónde se quedó. En cualquier calidad limita la memoria que ocupa la imagen.
  - Los primeros fotogramas dibujan de todo, invisible, para que los sombreadores se compilen antes de la primera nota.
- **La práctica no ralentiza el reloj.** `Practice` crea una partitura con los tiempos más largos y `MusicPlayer.load_excerpt` carga solo ese trozo de audio, ya estirado. El resto funciona como en una partida normal. En web lo estira `stretch`, en `ui/web.gd`, sin cambiar el tono; en escritorio suena más grave.
- **Canciones incluidas**: hay que apuntarlas en `Library.BUNDLED`, y sus `.chart` y `.ini` entran en la exportación por `include_filter`.
- **Márgenes y puntos**: constantes al principio de `core/rhythm_engine.gd`. Puntos, multiplicador, Star Power y estrellas siguen el [manual de Clone Hero](https://wiki.clonehero.net/books/clone-hero-manual/page/how-to-play). El manual no da el margen de acierto: los tres de `MARGINS` (±70, ±100 y ±140 ms) son una elección nuestra. Entre notas muy juntas el margen se reduce a la mitad de su distancia, sin bajar de 70 ms, para no confundir una con la siguiente.
- **Formatos**: [GuitarGame_ChartFormats](https://thenathannator.github.io/GuitarGame_ChartFormats/) y [SngFileFormat](https://github.com/mdsitton/SngFileFormat).

## Publicación

`.github/workflows/web.yaml` prueba y exporta en cada pull request, y publica `main` en GitHub Pages.
