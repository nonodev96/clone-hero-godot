# AGENTS.md

Guía técnica del proyecto. El [README](README.md) es la presentación.

## Comandos

Godot 4.7.2, con la plantilla de exportación web sin hilos.

```bash
godot --headless --path . --import                                         # la primera vez y al añadir recursos o class_name
godot --headless --path . --script pruebas/ejecutar.gd                     # pruebas
mkdir -p build/web
godot --headless --path . --export-release Web build/web/index.html        # versión web
python3 -m http.server -d build/web                                        # verla en http://localhost:8000
python3 herramientas/generar_canciones.py                                  # rehacer las canciones; necesita numpy y ffmpeg
```

Godot sale sin error aunque un script falle: busca `SCRIPT ERROR` en lo que escribe.

## Mapa

| Carpeta | Qué hay |
| --- | --- |
| `nucleo` | Lectores (`.chart`, `.mid`, `.sng`), mapa de tempo, biblioteca de canciones y reglas. Sin pantalla ni sonido, para poder probarlo |
| `juego` | La partida: `juego.gd` une música, reglas y controles; `escenario.gd` es el mástil en 3D; `marcador.gd`, los puntos; `reproductor.gd`, el audio y el reloj |
| `interfaz` | Menús, ajustes, textos en español e inglés, calibrador y puente con JavaScript |
| `canciones`, `audio` | Generados por `herramientas/generar_canciones.py` |
| `pruebas` | `ejecutar.gd`: cada función `prueba_…` es una prueba |

## Reglas

- Código, comentarios, commits y pull requests en español. Sin atribuciones a una IA.
- Cada texto va en los dos idiomas, en `interfaz/textos.gd`.
- Un cambio en `nucleo` lleva su prueba.
- Solo GDScript y el renderizador Compatibility: es lo que se exporta a web.
- Nada de lo que abre el usuario sale de su dispositivo.

## Lo que no es evidente

- **El reloj es el audio.** `Reproductor` avanza con el reloj del sistema y se corrige poco a poco con el del audio. En web no uses `get_playback_position()`: en Godot 4.7 se queda parado el primer segundo y supone 44100 Hz. Se usa `AudioContext.currentTime`; el script de `html/head_include`, en `export_presets.cfg`, lo deja en `window.trasteaAudio`.
- **Las pulsaciones se juzgan por cuándo ocurrieron**, no por el fotograma en el que llegan (`Web.edad`). Los mandos no: el navegador solo deja mirarlos una vez por fotograma.
- **En web el audio se reproduce como muestra** (`default_playback_type.web=1`), con poco retardo. No admite efectos en los buses. Las canciones del usuario las descomprime el navegador.
- **Canciones incluidas**: hay que apuntarlas en `Biblioteca.INCLUIDAS`, y sus `.chart` y `.ini` entran en la exportación por `include_filter`.
- **Márgenes y puntos**: constantes al principio de `nucleo/motor.gd`. Puntos, multiplicador, Star Power y estrellas siguen el [manual de Clone Hero](https://wiki.clonehero.net/books/clone-hero-manual/page/how-to-play). El manual no da el margen de acierto: los ±70 ms son una elección nuestra.
- **Formatos**: [GuitarGame_ChartFormats](https://thenathannator.github.io/GuitarGame_ChartFormats/) y [SngFileFormat](https://github.com/mdsitton/SngFileFormat).

## Publicación

`.github/workflows/web.yaml` prueba y exporta en cada pull request, y publica `main` en GitHub Pages.
