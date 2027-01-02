# Trastea

Juego de ritmo para guitarra hecho con Godot. Se toca en el navegador, con teclado, en la pantalla del móvil o con una guitarra que funcione como mando, y abre canciones en el formato de Clone Hero.

![Una partida con el Star Power activado](docs/screenshot.png)

## Cómo se juega

Las notas bajan por cinco carriles. Cuando una llega a su aro, pulsa su traste y rasguea.

| | Teclado | Guitarra o mando de Xbox |
| --- | --- | --- |
| Trastes | A S J K L | A, B, Y, X, LB |
| Rasgueo | Flechas arriba y abajo | Cruceta arriba y abajo |
| Star Power | Espacio; en el móvil, el botón de la estrella | Back, o levantar la guitarra |
| Palanca | Mayús | Palanca |
| Pausa | Escape | Start |

En **Ajustes** puedes cambiar cualquier control. Con **Tocar sin rasguear** basta con pulsar el traste, y en pantalla táctil siempre se juega así: toca el carril.

- **Tapa pequeña y negra**: se rasguea.
- **Tapa grande y blanca** (HOPO): si llevas racha, basta con el traste.
- **Tapa grande y negra** (tap): basta con el traste, siempre.
- **Barra morada**: al aire, se rasguea sin pulsar nada.
- **Estrella con borde celeste**: acierta toda la frase para llenar el Star Power. Con media barra puedes activarlo y dobla los puntos.

Si fallas mucho, cambia **Ajustes → Juego → Margen para acertar**. Con **Amplio** puedes tocar hasta 140 ms antes o después de cada nota, y tocar de más no rompe la racha.

Si las notas no van con la música, por ejemplo con altavoces Bluetooth, usa **Ajustes → Sonido → Calibrar**. Al terminar una canción, el juego avisa si sueles tocar tarde o pronto y lo corrige con un botón.

## Practicar

**Practicar** repite un tramo de la canción entre el 50 y el 100 % de la velocidad, sin cambiar el tono. Elige una parte o arrastra sobre el dibujo de la canción. Si quieres, cada vuelta bien tocada va un poco más rápida. No cuenta para los récords.

## Ajustes

![Los ajustes, con el mástil en directo al lado](docs/settings.png)

Se abren desde el menú o desde la pausa, y cada cambio se ve al momento en el mástil de al lado. Puedes cambiar la calidad de la imagen, los colores de las notas (también para daltonismo), la cámara, el mástil, el fondo, los efectos, los marcadores, el sonido y los controles.

La calidad **Automática** baja sola si el dispositivo no da para más. Si te sobra potencia, **Ultra** dibuja a más resolución que la pantalla.

## Abrir tus canciones

Pulsa **Abrir canción** o arrástrala a la ventana. Vale un `.zip`, un `.sng` o los archivos de la carpeta: `notes.chart` o `notes.mid`, `song.ini` y el audio en `.ogg`, `.mp3`, `.opus` o `.wav`. Se guardan en tu dispositivo y no se envían a ningún sitio.

Las dos canciones incluidas son originales y las genera [un script](tools/generate_songs.py).

## Desarrollo

Abre la carpeta con [Godot 4.7](https://godotengine.org/download) y pulsa F5. En escritorio funciona todo menos el audio Opus, que solo abre la versión web. Los detalles técnicos están en [AGENTS.md](AGENTS.md).

Trastea no tiene relación con Clone Hero ni con Guitar Hero.
