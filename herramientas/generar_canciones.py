#!/usr/bin/env python3
"""Compone las canciones incluidas: sintetiza el audio y escribe su partitura.

Las notas y el sonido salen de los mismos datos, así que siempre encajan.
Necesita numpy y ffmpeg:  python3 herramientas/generar_canciones.py
"""
import subprocess
from pathlib import Path

import numpy as np

SR = 44100
RES = 192
SEMI = RES // 4  # una semicorchea
RAIZ = Path(__file__).resolve().parent.parent / "canciones"
azar = np.random.default_rng(7)


def hz(midi):
    return 440.0 * 2 ** ((midi - 69) / 12)


def filtrar(x, bajo=None, alto=None):
    """Filtro suave en frecuencia: deja pasar entre «alto» y «bajo» hercios."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = np.ones_like(f)
    if bajo:
        g /= 1 + (f / bajo) ** 4
    if alto:
        g *= 1 - 1 / (1 + (f / alto) ** 4)
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def sierra(f, n, fase=0.0):
    t = np.arange(n) * f / SR + fase
    return 2 * (t % 1) - 1


def envolvente(n, ataque, caida, suelta=0.03):
    t = np.arange(n) / SR
    e = np.minimum(t / ataque, 1) * np.exp(-t * caida)
    r = min(int(suelta * SR), n)
    e[-r:] *= np.linspace(1, 0, r)
    return e


def guitarra(midis, segundos, solo=False):
    n = int(segundos * SR)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for m in midis:
        vibrato = 1 + (0.006 * np.sin(2 * np.pi * 5.5 * t) * np.clip(t * 3 - 0.6, 0, 1) if solo else 0)
        for desafine in (0.997, 1.003):
            fase = np.cumsum(hz(m) * desafine * vibrato) / SR + azar.random()
            x += 2 * (fase % 1) - 1
    x = np.tanh(x * (1.6 if solo else 1.3)) * envolvente(n, 0.004, 1.2 if solo else 1.8)
    return x


def bajo(m, segundos):
    n = int(segundos * SR)
    t = np.arange(n) / SR
    return (sierra(hz(m), n) * 0.5 + np.sin(2 * np.pi * hz(m) * t)) * envolvente(n, 0.005, 3)


def bombo():
    t = np.arange(int(0.28 * SR)) / SR
    return np.sin(2 * np.pi * (48 * t + 9 * (1 - np.exp(-t * 32)))) * np.exp(-t * 13) * 1.1


def caja():
    n = int(0.22 * SR)
    t = np.arange(n) / SR
    return azar.normal(0, 0.4, n) * np.exp(-t * 20) + np.sin(2 * np.pi * 190 * t) * np.exp(-t * 28) * 0.7


def plato(segundos, caida):
    n = int(segundos * SR)
    return filtrar(azar.normal(0, 0.35, n), alto=7000) * np.exp(-np.arange(n) / SR * caida)


class Cancion:
    def __init__(self, carpeta, titulo, bpm, compases, dificultad):
        self.carpeta, self.titulo, self.bpm, self.dificultad = carpeta, titulo, bpm, dificultad
        self.semi = 60 / bpm / 4
        self.n = int((compases * 16 * self.semi + 2.5) * SR)
        self.base = np.zeros((2, self.n))
        self.guit = np.zeros(self.n)
        self.notas = []  # (semicorchea, largo, midis, tipo)
        self.frases = []
        self.secciones = []

    def poner(self, pista, sonido, semi, volumen=1.0, pan=0.0):
        i = int(semi * self.semi * SR)
        s = sonido[: max(self.n - i, 0)] * volumen
        if pista is self.guit:
            self.guit[i : i + len(s)] += s
        else:
            self.base[0, i : i + len(s)] += s * (1 - max(pan, 0))
            self.base[1, i : i + len(s)] += s * (1 + min(pan, 0))

    def bateria(self, compas, bombos, cajas, charles=2, crash=False):
        for b in bombos:
            self.poner(None, bombo(), compas * 16 + b, 0.9)
        for c in cajas:
            self.poner(None, caja(), compas * 16 + c, 0.55)
        for h in range(0, 16, charles):
            self.poner(None, plato(0.09, 55), compas * 16 + h, 0.5 if h % 4 == 0 else 0.3, 0.35)
        if crash:
            self.poner(None, plato(1.6, 3), compas * 16, 0.6, -0.3)

    def linea_bajo(self, compas, raiz, ritmo):
        for inicio, largo in ritmo:
            self.poner(None, bajo(raiz, largo * self.semi * 0.95), compas * 16 + inicio, 0.33)

    def colchon(self, compas, midis, compases=1):
        n = int(16 * compases * self.semi * SR)
        x = sum(sierra(hz(m) * d, n, azar.random()) for m in midis for d in (0.996, 1.004))
        e = np.minimum(np.minimum(np.arange(n) / (0.25 * SR), 1), np.arange(n)[::-1] / (0.2 * SR))
        self.poner(None, filtrar(x, bajo=1100) * np.clip(e, 0, 1), compas * 16, 0.045)

    def tocar(self, compas, notas):
        """notas: (semicorchea, largo, midis[, tipo]); tipo «t» = tap, «l» = larga."""
        for inicio, largo, midis, *tipo in notas:
            tipo = tipo[0] if tipo else ""
            solo = len(midis) == 1 and midis[0] >= 62
            x = guitarra(midis, largo * self.semi * (1 if tipo == "l" else 0.93), solo)
            self.poner(self.guit, x, compas * 16 + inicio, 0.3 if solo else 0.24)
            self.notas.append((compas * 16 + inicio, largo, tuple(midis), tipo))

    def frase(self, compas, compases=1):
        self.frases.append((compas * 16, compases * 16))

    def seccion(self, compas, nombre):
        self.secciones.append((compas * 16, nombre))

    # --- Partitura -------------------------------------------------------
    def carriles(self):
        """Asigna trastes siguiendo la altura de las notas dentro de cada dos compases."""
        salida, previa = [], None
        for bloque in range(0, max(n[0] for n in self.notas) + 1, 32):
            notas = [n for n in self.notas if bloque <= n[0] < bloque + 32]
            alturas = sorted({n[2][0] for n in notas})
            for inicio, largo, midis, tipo in sorted(notas):
                lugar = alturas.index(midis[0])
                if len(alturas) > 5:
                    carril = round(lugar * 4 / (len(alturas) - 1))
                else:
                    carril = lugar + (5 - len(alturas)) // 2
                acorde = len(midis) > 1
                if acorde:
                    carril = min(carril, 3)
                elif previa and previa[1] == carril and previa[0] != midis[0] and inicio - previa[2] <= 2:
                    # Dos notas distintas y seguidas no deben caer en el mismo traste.
                    carril += 1 if midis[0] > previa[0] and carril < 4 or carril == 0 else -1
                previa = None if acorde else (midis[0], carril, inicio)
                salida.append((inicio, largo, [carril, carril + 1] if acorde else [carril], tipo))
        return salida

    def nivel(self, nombre):
        paso, tope, acordes, hueco = {
            "Expert": (1, 5, True, 1), "Hard": (2, 5, True, 2),
            "Medium": (4, 4, False, 4), "Easy": (4, 3, False, 8),
        }[nombre]
        elegidas = []
        for inicio, largo, trastes, tipo in self.carriles():
            if inicio % paso or elegidas and inicio - elegidas[-1][0] < hueco:
                continue
            if tope < 5:
                trastes = sorted({round(t * (tope - 1) / 4) for t in trastes})
            if not acordes:
                trastes = trastes[:1]
            elegidas.append((inicio, largo, trastes, tipo if nombre == "Expert" else tipo.replace("t", "")))
        return elegidas

    def chart(self):
        t = ["[Song]", "{", f'  Name = "{self.titulo}"', '  Artist = "Trastea"',
             '  Charter = "nonodev96"', "  Offset = 0", f"  Resolution = {RES}",
             '  MusicStream = "song.ogg"', '  GuitarStream = "guitar.ogg"', "}",
             "[SyncTrack]", "{", "  0 = TS 4", f"  0 = B {round(self.bpm * 1000)}", "}", "[Events]", "{"]
        t += [f'  {i * SEMI} = E "section {n}"' for i, n in self.secciones] + ["}"]
        for nivel in ("Expert", "Hard", "Medium", "Easy"):
            lineas = []
            for inicio, largo, trastes, tipo in self.nivel(nivel):
                dura = largo * SEMI - SEMI // 2 if tipo == "l" else 0
                lineas += [(inicio * SEMI, 1, f"N {c} {dura}") for c in trastes]
                if tipo == "t":
                    lineas.append((inicio * SEMI, 2, "N 6 0"))
            lineas += [(i * SEMI, 0, f"S 2 {d * SEMI}") for i, d in self.frases]
            t += [f"[{nivel}Single]", "{"] + [f"  {a} = {c}" for a, _, c in sorted(lineas)] + ["}"]
        return "\n".join(t) + "\n"

    def guardar(self):
        destino = RAIZ / self.carpeta
        destino.mkdir(parents=True, exist_ok=True)
        g = filtrar(self.guit, bajo=4200, alto=110)
        eco = int(3 * self.semi * SR)
        izq, der = g.copy(), g.copy()
        izq[eco:] += g[:-eco] * 0.22
        der[eco * 2 :] += g[: -eco * 2] * 0.15
        g2 = np.stack([izq, der])
        b2 = np.tanh(self.base * 0.9)
        pico = np.abs(g2 + b2).max() / 0.89
        for nombre, x in (("song", b2 / pico), ("guitar", g2 / pico)):
            pcm = (np.clip(x, -1, 1).T * 32767).astype("<i2").tobytes()
            subprocess.run(
                ["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-",
                 "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", "3", str(destino / f"{nombre}.ogg")],
                input=pcm, check=True)
        (destino / "notes.chart").write_text(self.chart())
        (destino / "song.ini").write_text(
            f"[song]\nname = {self.titulo}\nartist = Trastea\ncharter = nonodev96\n"
            f"diff_guitar = {self.dificultad}\ndelay = 0\n")
        print(self.titulo, {k: len(self.nivel(k)) for k in ("Easy", "Medium", "Hard", "Expert")})


def quinta(m):
    return [m, m + 7]


def primer_ensayo():
    """Rock tranquilo en la menor: la-fa-do-sol."""
    c = Cancion("primer-ensayo", "Primer ensayo", 112, 34, 1)
    raices = [45, 41, 48, 43]
    triadas = [[57, 60, 64], [53, 57, 60], [55, 60, 64], [55, 59, 62]]
    c.seccion(0, "Intro")
    for k in range(34):
        r = k % 4
        final = k >= 32
        if final:
            break
        if k >= 2:
            c.bateria(k, [0, 8, 10] if k % 2 else [0, 6, 8], [4, 12] + ([14, 15] if k % 8 == 1 else []),
                      crash=k % 8 == 2)
            c.linea_bajo(k, raices[(k - 2) % 4] - 12, [(i, 2) for i in range(0, 16, 2)])
            c.colchon(k, triadas[(k - 2) % 4])
        else:
            for h in (0, 4, 8, 12):
                c.poner(None, plato(0.09, 45), k * 16 + h, 0.7)
    # Estrofa: acordes a negras y corcheas
    for k in range(8):
        r = raices[k % 4]
        c.tocar(2 + k, [(0, 4, quinta(r)), (4, 4, quinta(r)), (8, 2, quinta(r)), (10, 2, quinta(r)),
                        (12, 4, quinta(r + (2 if k % 2 else 0)))])
    c.seccion(2, "Estrofa")
    c.frase(4), c.frase(8)
    # Melodía
    c.seccion(10, "Melodia")
    mel = [[(0, 4, 69), (4, 4, 72), (8, 2, 76), (10, 2, 74), (12, 4, 72)],
           [(0, 4, 69), (4, 4, 72), (8, 8, 77, "l")],
           [(0, 4, 76), (4, 4, 74), (8, 2, 72), (10, 2, 74), (12, 4, 76)],
           [(0, 4, 74), (4, 4, 71), (8, 8, 67, "l")]]
    for k in range(8):
        c.tocar(10 + k, [(i, l, [m], *t) for i, l, m, *t in mel[k % 4]])
    c.frase(11), c.frase(15)
    # Estribillo: acordes largos y respuesta
    c.seccion(18, "Estribillo")
    for k in range(8):
        r = raices[k % 4]
        if k % 2 == 0:
            c.tocar(18 + k, [(0, 8, quinta(r), "l"), (8, 4, quinta(r)), (12, 4, quinta(r))])
        else:
            t = triadas[k % 4]
            c.tocar(18 + k, [(0, 4, quinta(r)), (4, 2, [t[0] + 12]), (6, 2, [t[1] + 12]), (8, 2, [t[2] + 12]),
                             (10, 2, [t[1] + 12]), (12, 4, [t[0] + 12])])
    c.frase(20), c.frase(24)
    # Solo sencillo con ligados y cierre
    c.seccion(26, "Solo")
    escala = [69, 72, 74, 76, 79]
    dibujos = [[0, 1, 2, 3, 4, 3, 2, 1], [4, 3, 2, 3, 2, 1, 0, 1], [0, 2, 1, 3, 2, 4, 3, 1], [4, 3, 4, 2, 3, 1, 2, 0]]
    for k in range(6):
        c.tocar(26 + k, [(i * 2, 2, [escala[g]]) for i, g in enumerate(dibujos[k % 4])])
    c.frase(28)
    c.tocar(32, [(0, 16, quinta(45), "l")])
    c.poner(None, plato(2, 2), 32 * 16, 0.7)
    c.poner(None, bombo(), 32 * 16)
    c.poner(None, bajo(33, 16 * c.semi), 32 * 16, 0.4)
    c.guardar()


def turbina():
    """Rápida, en mi menor, con ligados, taps y Star Power."""
    c = Cancion("turbina", "Turbina", 154, 60, 4)
    raices = [40, 43, 48, 47, 40, 43, 45, 47]
    triadas = {40: [52, 55, 59], 43: [55, 59, 62], 48: [55, 60, 64], 47: [54, 59, 62], 45: [57, 60, 64]}
    for h in range(4):
        c.poner(None, plato(0.09, 45), h * 4, 0.8)
    for k in range(1, 58):
        r = raices[((k - 1) // 1) % 8]
        calma = 25 <= k < 33
        if calma:
            c.bateria(k, [0, 10], [8], 4, crash=k == 25)
            c.linea_bajo(k, r - 12 if r > 43 else r, [(0, 16)])
        else:
            c.bateria(k, [0, 2, 6, 8, 10, 14] if k % 2 else [0, 4, 6, 8, 12],
                      [4, 12] + ([13, 14, 15] if k % 8 == 0 else []), crash=k % 8 == 1)
            c.linea_bajo(k, r - 12 if r > 43 else r, [(i, 2) for i in range(0, 16, 2)])
        c.colchon(k, triadas[r])
    acorde = lambda k: raices[(k - 1) % 8]
    c.seccion(1, "Riff")
    def riff(k):
        r = acorde(k)
        if k % 2:
            c.tocar(k, [(0, 2, quinta(r)), (2, 1, [r]), (3, 1, [r]), (4, 2, quinta(r + 3)), (6, 2, [r]),
                        (8, 2, quinta(r + 5)), (10, 1, [r]), (11, 1, [r]), (12, 2, quinta(r + 3)), (14, 2, [r])])
        else:
            c.tocar(k, [(0, 2, quinta(r)), (2, 1, [r]), (3, 1, [r]), (4, 2, [r + 3]), (6, 2, [r + 5]),
                        (8, 8, quinta(r), "l")])
    for k in range(1, 9):
        riff(k)
    c.frase(3), c.frase(7)
    c.seccion(9, "Estrofa")
    for k in range(9, 17):
        r = acorde(k)
        if k % 4 == 0:
            t = [m + 12 for m in triadas[r]]
            c.tocar(k, [(i, 1, [t[j % 3] + (12 if j % 6 > 2 else 0)]) for j, i in enumerate(range(0, 12))] + [(12, 4, [t[0]])])
        else:
            c.tocar(k, [(0, 3, quinta(r)), (3, 3, quinta(r)), (6, 2, quinta(r)), (8, 3, quinta(r + 2)),
                        (11, 3, quinta(r + 2)), (14, 2, quinta(r))])
    c.frase(12), c.frase(15)
    c.seccion(17, "Estribillo")
    coro = [[(0, 6, 76, "l"), (6, 2, 74), (8, 2, 71), (10, 2, 74), (12, 4, 76)],
            [(0, 6, 79, "l"), (6, 2, 78), (8, 2, 76), (10, 2, 74), (12, 4, 71)],
            [(0, 2, 72), (2, 2, 76), (4, 2, 79), (6, 2, 76), (8, 8, 84, "l")],
            [(0, 2, 83), (2, 2, 81), (4, 2, 78), (6, 2, 76), (8, 8, 75, "l")]]
    def estribillo(inicio):
        for j in range(8):
            c.tocar(inicio + j, [(i, l, [m], *t) for i, l, m, *t in coro[j % 4]])
    estribillo(17)
    c.frase(18), c.frase(22)
    c.seccion(25, "Calma")
    for k in range(25, 33):
        t = [m + 12 for m in triadas[acorde(k)]]
        c.tocar(k, [(0, 4, [t[0]]), (4, 4, [t[1]]), (8, 4, [t[2]]), (12, 4, [t[1]])] if k % 2
                else [(0, 16, [t[2]], "l")])
    c.frase(27, 2)
    c.seccion(33, "Solo")
    escala = [64, 67, 69, 71, 74, 76, 79, 81, 83, 86]
    for k in range(33, 49):
        b = (k - 33) % 8
        if b in (0, 4):
            idx = [0, 1, 2, 3, 2, 3, 4, 3, 4, 5, 4, 5, 6, 5, 6, 7]
        elif b in (1, 5):
            idx = [8, 7, 6, 7, 6, 5, 6, 5, 4, 5, 4, 3, 4, 3, 2, 1]
        elif b in (2, 3):
            idx = None
            t = triadas[acorde(k)]
            arpegio = [t[0] + 12, t[1] + 12, t[2] + 12, t[1] + 12]
            c.tocar(k, [(i, 1, [arpegio[i % 4]], "t") for i in range(16)])
        elif b == 6:
            idx = [4, 5, 4, 3, 4, 3, 2, 3, 2, 1, 2, 1, 0, 1, 2, 3]
        else:
            idx = None
            c.tocar(k, [(0, 2, [83]), (2, 2, [81]), (4, 2, [79]), (6, 2, [78]), (8, 8, [76], "l")])
        if idx:
            c.tocar(k, [(i, 1, [escala[g]]) for i, g in enumerate(idx)])
    c.frase(35), c.frase(40), c.frase(45)
    c.seccion(49, "Final")
    estribillo(49)
    c.frase(50), c.frase(54)
    c.tocar(57, [(0, 2, quinta(40)), (2, 2, quinta(40)), (4, 2, quinta(43)), (6, 2, quinta(45)), (8, 4, quinta(46)), (12, 4, quinta(47))])
    c.tocar(58, [(0, 16, quinta(40), "l")])
    c.poner(None, plato(2, 2), 58 * 16, 0.7)
    c.poner(None, bombo(), 58 * 16)
    c.poner(None, bajo(40, 16 * c.semi), 58 * 16, 0.4)
    c.guardar()


def efectos():
    """Golpe apagado del rasgueo de más, palillo de la cuenta atrás y Star Power."""
    n = int(0.09 * SR)
    t = np.arange(n) / SR
    sonidos = {
        "fallo": filtrar(azar.normal(0, 1, n), bajo=900, alto=150) * np.exp(-t * 45) * 0.9,
        "palillo": np.sin(2 * np.pi * 1900 * t) * np.exp(-t * 90) * 0.6,
    }
    m = int(0.9 * SR)
    t = np.arange(m) / SR
    sonidos["star_power"] = sum(
        np.sin(2 * np.pi * hz(k) * np.maximum(t - i * 0.06, 0)) * np.exp(-np.maximum(t - i * 0.06, 0) * 5) * (t > i * 0.06)
        for i, k in enumerate((76, 83, 88, 95))) * 0.16
    for nombre, x in sonidos.items():
        subprocess.run(
            ["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", "1", "-i", "-", "-map_metadata",
             "-1", "-fflags", "+bitexact", str(RAIZ.parent / "audio" / f"{nombre}.wav")],
            input=(np.clip(x, -1, 1) * 32767).astype("<i2").tobytes(), check=True)


if __name__ == "__main__":
    primer_ensayo()
    turbina()
    efectos()
