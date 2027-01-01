#!/usr/bin/env python3
"""Composes the bundled songs: synthesises the audio and writes their charts.

Notes and sound come from the same data, so they always match.
Needs numpy and ffmpeg:  python3 tools/generate_songs.py
"""
import subprocess
from pathlib import Path

import numpy as np

SR = 44100
RES = 192
SIXTEENTH = RES // 4  # ticks in a sixteenth note
ROOT = Path(__file__).resolve().parent.parent / "songs"
rng = np.random.default_rng(7)


def hz(midi):
    return 440.0 * 2 ** ((midi - 69) / 12)


def band_filter(x, low=None, high=None):
    """Smooth frequency filter: keeps what lies between "high" and "low" hertz."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = np.ones_like(f)
    if low:
        g /= 1 + (f / low) ** 4
    if high:
        g *= 1 - 1 / (1 + (f / high) ** 4)
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def saw(f, n, phase=0.0):
    t = np.arange(n) * f / SR + phase
    return 2 * (t % 1) - 1


def envelope(n, attack, decay, release=0.03):
    t = np.arange(n) / SR
    e = np.minimum(t / attack, 1) * np.exp(-t * decay)
    r = min(int(release * SR), n)
    e[-r:] *= np.linspace(1, 0, r)
    return e


def guitar(midis, seconds, solo=False):
    n = int(seconds * SR)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for m in midis:
        vibrato = 1 + (0.006 * np.sin(2 * np.pi * 5.5 * t) * np.clip(t * 3 - 0.6, 0, 1) if solo else 0)
        for detune in (0.997, 1.003):
            phase = np.cumsum(hz(m) * detune * vibrato) / SR + rng.random()
            x += 2 * (phase % 1) - 1
    x = np.tanh(x * (1.6 if solo else 1.3)) * envelope(n, 0.004, 1.2 if solo else 1.8)
    return x


def bass(m, seconds):
    n = int(seconds * SR)
    t = np.arange(n) / SR
    return (saw(hz(m), n) * 0.5 + np.sin(2 * np.pi * hz(m) * t)) * envelope(n, 0.005, 3)


def kick():
    t = np.arange(int(0.28 * SR)) / SR
    return np.sin(2 * np.pi * (48 * t + 9 * (1 - np.exp(-t * 32)))) * np.exp(-t * 13) * 1.1


def snare():
    n = int(0.22 * SR)
    t = np.arange(n) / SR
    return rng.normal(0, 0.4, n) * np.exp(-t * 20) + np.sin(2 * np.pi * 190 * t) * np.exp(-t * 28) * 0.7


def cymbal(seconds, decay):
    n = int(seconds * SR)
    return band_filter(rng.normal(0, 0.35, n), high=7000) * np.exp(-np.arange(n) / SR * decay)


class Song:
    def __init__(self, folder, title, bpm, measures, difficulty):
        self.folder, self.title, self.bpm, self.difficulty = folder, title, bpm, difficulty
        self.sixteenth = 60 / bpm / 4
        self.n = int((measures * 16 * self.sixteenth + 2.5) * SR)
        self.base = np.zeros((2, self.n))
        self.guitar_track = np.zeros(self.n)
        self.notes = []  # (sixteenth, length, midis, kind)
        self.phrases = []
        self.sections = []

    def place(self, target_track, sound, sixteenth, volume=1.0, pan=0.0):
        i = int(sixteenth * self.sixteenth * SR)
        s = sound[: max(self.n - i, 0)] * volume
        if target_track is self.guitar_track:
            self.guitar_track[i : i + len(s)] += s
        else:
            self.base[0, i : i + len(s)] += s * (1 - max(pan, 0))
            self.base[1, i : i + len(s)] += s * (1 + min(pan, 0))

    def drums(self, measure, kicks, snares, hat_step=2, crash=False):
        for b in kicks:
            self.place(None, kick(), measure * 16 + b, 0.9)
        for c in snares:
            self.place(None, snare(), measure * 16 + c, 0.55)
        for h in range(0, 16, hat_step):
            self.place(None, cymbal(0.09, 55), measure * 16 + h, 0.5 if h % 4 == 0 else 0.3, 0.35)
        if crash:
            self.place(None, cymbal(1.6, 3), measure * 16, 0.6, -0.3)

    def bass_line(self, measure, root, rhythm):
        for start, length in rhythm:
            self.place(None, bass(root, length * self.sixteenth * 0.95), measure * 16 + start, 0.33)

    def pad(self, measure, midis, measures=1):
        n = int(16 * measures * self.sixteenth * SR)
        x = sum(saw(hz(m) * d, n, rng.random()) for m in midis for d in (0.996, 1.004))
        e = np.minimum(np.minimum(np.arange(n) / (0.25 * SR), 1), np.arange(n)[::-1] / (0.2 * SR))
        self.place(None, band_filter(x, low=1100) * np.clip(e, 0, 1), measure * 16, 0.045)

    def play(self, measure, notes):
        """notes: (sixteenth, length, midis[, kind]); kind "t" = tap, "l" = sustain."""
        for start, length, midis, *kind in notes:
            kind = kind[0] if kind else ""
            solo = len(midis) == 1 and midis[0] >= 62
            x = guitar(midis, length * self.sixteenth * (1 if kind == "l" else 0.93), solo)
            self.place(self.guitar_track, x, measure * 16 + start, 0.3 if solo else 0.24)
            self.notes.append((measure * 16 + start, length, tuple(midis), kind))

    def phrase(self, measure, measures=1):
        self.phrases.append((measure * 16, measures * 16))

    def section(self, measure, name):
        self.sections.append((measure * 16, name))

    # --- Chart -----------------------------------------------------------
    def lanes(self):
        """Assigns frets by following the pitch of the notes within every two measures."""
        result, previous = [], None
        for block in range(0, max(n[0] for n in self.notes) + 1, 32):
            notes = [n for n in self.notes if block <= n[0] < block + 32]
            pitches = sorted({n[2][0] for n in notes})
            for start, length, midis, kind in sorted(notes):
                rank = pitches.index(midis[0])
                if len(pitches) > 5:
                    lane = round(rank * 4 / (len(pitches) - 1))
                else:
                    lane = rank + (5 - len(pitches)) // 2
                chord = len(midis) > 1
                if chord:
                    lane = min(lane, 3)
                elif previous and previous[1] == lane and previous[0] != midis[0] and start - previous[2] <= 2:
                    # Two different notes in a row must not land on the same fret.
                    lane += 1 if midis[0] > previous[0] and lane < 4 or lane == 0 else -1
                previous = None if chord else (midis[0], lane, start)
                result.append((start, length, [lane, lane + 1] if chord else [lane], kind))
        return result

    def level(self, name):
        step, lane_count, chords, gap = {
            "Expert": (1, 5, True, 1), "Hard": (2, 5, True, 2),
            "Medium": (4, 4, False, 4), "Easy": (4, 3, False, 8),
        }[name]
        chosen = []
        for start, length, frets, kind in self.lanes():
            if start % step or chosen and start - chosen[-1][0] < gap:
                continue
            if lane_count < 5:
                frets = sorted({round(t * (lane_count - 1) / 4) for t in frets})
            if not chords:
                frets = frets[:1]
            chosen.append((start, length, frets, kind if name == "Expert" else kind.replace("t", "")))
        return chosen

    def chart(self):
        t = ["[Song]", "{", f'  Name = "{self.title}"', '  Artist = "Trastea"',
             '  Charter = "nonodev96"', "  Offset = 0", f"  Resolution = {RES}",
             '  MusicStream = "song.ogg"', '  GuitarStream = "guitar.ogg"', "}",
             "[SyncTrack]", "{", "  0 = TS 4", f"  0 = B {round(self.bpm * 1000)}", "}", "[Events]", "{"]
        t += [f'  {i * SIXTEENTH} = E "section {n}"' for i, n in self.sections] + ["}"]
        for level in ("Expert", "Hard", "Medium", "Easy"):
            lines = []
            for start, length, frets, kind in self.level(level):
                sustain_ticks = length * SIXTEENTH - SIXTEENTH // 2 if kind == "l" else 0
                lines += [(start * SIXTEENTH, 1, f"N {c} {sustain_ticks}") for c in frets]
                if kind == "t":
                    lines.append((start * SIXTEENTH, 2, "N 6 0"))
            lines += [(i * SIXTEENTH, 0, f"S 2 {d * SIXTEENTH}") for i, d in self.phrases]
            t += [f"[{level}Single]", "{"] + [f"  {a} = {c}" for a, _, c in sorted(lines)] + ["}"]
        return "\n".join(t) + "\n"

    def save(self):
        target = ROOT / self.folder
        target.mkdir(parents=True, exist_ok=True)
        g = band_filter(self.guitar_track, low=4200, high=110)
        echo = int(3 * self.sixteenth * SR)
        left, right = g.copy(), g.copy()
        left[echo:] += g[:-echo] * 0.22
        right[echo * 2 :] += g[: -echo * 2] * 0.15
        g2 = np.stack([left, right])
        b2 = np.tanh(self.base * 0.9)
        peak = np.abs(g2 + b2).max() / 0.89
        for name, x in (("song", b2 / peak), ("guitar", g2 / peak)):
            pcm = (np.clip(x, -1, 1).T * 32767).astype("<i2").tobytes()
            subprocess.run(
                ["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-",
                 "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", "3", str(target / f"{name}.ogg")],
                input=pcm, check=True)
        (target / "notes.chart").write_text(self.chart())
        (target / "song.ini").write_text(
            f"[song]\nname = {self.title}\nartist = Trastea\ncharter = nonodev96\n"
            f"diff_guitar = {self.difficulty}\ndelay = 0\n")
        print(self.title, {k: len(self.level(k)) for k in ("Easy", "Medium", "Hard", "Expert")})


def fifth(m):
    return [m, m + 7]


def first_rehearsal():
    """Laid-back rock in A minor: A-F-C-G."""
    c = Song("first-rehearsal", "Primer ensayo", 112, 34, 1)
    roots = [45, 41, 48, 43]
    triads = [[57, 60, 64], [53, 57, 60], [55, 60, 64], [55, 59, 62]]
    c.section(0, "Intro")
    for k in range(34):
        r = k % 4
        is_last = k >= 32
        if is_last:
            break
        if k >= 2:
            c.drums(k, [0, 8, 10] if k % 2 else [0, 6, 8], [4, 12] + ([14, 15] if k % 8 == 1 else []),
                      crash=k % 8 == 2)
            c.bass_line(k, roots[(k - 2) % 4] - 12, [(i, 2) for i in range(0, 16, 2)])
            c.pad(k, triads[(k - 2) % 4])
        else:
            for h in (0, 4, 8, 12):
                c.place(None, cymbal(0.09, 45), k * 16 + h, 0.7)
    # Verse: chords in quarter and eighth notes
    for k in range(8):
        r = roots[k % 4]
        c.play(2 + k, [(0, 4, fifth(r)), (4, 4, fifth(r)), (8, 2, fifth(r)), (10, 2, fifth(r)),
                        (12, 4, fifth(r + (2 if k % 2 else 0)))])
    c.section(2, "Verse")
    c.phrase(4), c.phrase(8)
    # Melody
    c.section(10, "Melody")
    melody = [[(0, 4, 69), (4, 4, 72), (8, 2, 76), (10, 2, 74), (12, 4, 72)],
           [(0, 4, 69), (4, 4, 72), (8, 8, 77, "l")],
           [(0, 4, 76), (4, 4, 74), (8, 2, 72), (10, 2, 74), (12, 4, 76)],
           [(0, 4, 74), (4, 4, 71), (8, 8, 67, "l")]]
    for k in range(8):
        c.play(10 + k, [(i, l, [m], *t) for i, l, m, *t in melody[k % 4]])
    c.phrase(11), c.phrase(15)
    # Chorus: long chords and an answer
    c.section(18, "Chorus")
    for k in range(8):
        r = roots[k % 4]
        if k % 2 == 0:
            c.play(18 + k, [(0, 8, fifth(r), "l"), (8, 4, fifth(r)), (12, 4, fifth(r))])
        else:
            t = triads[k % 4]
            c.play(18 + k, [(0, 4, fifth(r)), (4, 2, [t[0] + 12]), (6, 2, [t[1] + 12]), (8, 2, [t[2] + 12]),
                             (10, 2, [t[1] + 12]), (12, 4, [t[0] + 12])])
    c.phrase(20), c.phrase(24)
    # Simple solo and ending
    c.section(26, "Solo")
    scale = [69, 72, 74, 76, 79]
    shapes = [[0, 1, 2, 3, 4, 3, 2, 1], [4, 3, 2, 3, 2, 1, 0, 1], [0, 2, 1, 3, 2, 4, 3, 1], [4, 3, 4, 2, 3, 1, 2, 0]]
    for k in range(6):
        c.play(26 + k, [(i * 2, 2, [scale[g]]) for i, g in enumerate(shapes[k % 4])])
    c.phrase(28)
    c.play(32, [(0, 16, fifth(45), "l")])
    c.place(None, cymbal(2, 2), 32 * 16, 0.7)
    c.place(None, kick(), 32 * 16)
    c.place(None, bass(33, 16 * c.sixteenth), 32 * 16, 0.4)
    c.save()


def turbine():
    """Fast, in E minor, with HOPOs, taps and Star Power."""
    c = Song("turbine", "Turbina", 154, 60, 4)
    roots = [40, 43, 48, 47, 40, 43, 45, 47]
    triads = {40: [52, 55, 59], 43: [55, 59, 62], 48: [55, 60, 64], 47: [54, 59, 62], 45: [57, 60, 64]}
    for h in range(4):
        c.place(None, cymbal(0.09, 45), h * 4, 0.8)
    for k in range(1, 58):
        r = roots[((k - 1) // 1) % 8]
        calm = 25 <= k < 33
        if calm:
            c.drums(k, [0, 10], [8], 4, crash=k == 25)
            c.bass_line(k, r - 12 if r > 43 else r, [(0, 16)])
        else:
            c.drums(k, [0, 2, 6, 8, 10, 14] if k % 2 else [0, 4, 6, 8, 12],
                      [4, 12] + ([13, 14, 15] if k % 8 == 0 else []), crash=k % 8 == 1)
            c.bass_line(k, r - 12 if r > 43 else r, [(i, 2) for i in range(0, 16, 2)])
        c.pad(k, triads[r])
    chord = lambda k: roots[(k - 1) % 8]
    c.section(1, "Riff")
    def riff(k):
        r = chord(k)
        if k % 2:
            c.play(k, [(0, 2, fifth(r)), (2, 1, [r]), (3, 1, [r]), (4, 2, fifth(r + 3)), (6, 2, [r]),
                        (8, 2, fifth(r + 5)), (10, 1, [r]), (11, 1, [r]), (12, 2, fifth(r + 3)), (14, 2, [r])])
        else:
            c.play(k, [(0, 2, fifth(r)), (2, 1, [r]), (3, 1, [r]), (4, 2, [r + 3]), (6, 2, [r + 5]),
                        (8, 8, fifth(r), "l")])
    for k in range(1, 9):
        riff(k)
    c.phrase(3), c.phrase(7)
    c.section(9, "Verse")
    for k in range(9, 17):
        r = chord(k)
        if k % 4 == 0:
            t = [m + 12 for m in triads[r]]
            c.play(k, [(i, 1, [t[j % 3] + (12 if j % 6 > 2 else 0)]) for j, i in enumerate(range(0, 12))] + [(12, 4, [t[0]])])
        else:
            c.play(k, [(0, 3, fifth(r)), (3, 3, fifth(r)), (6, 2, fifth(r)), (8, 3, fifth(r + 2)),
                        (11, 3, fifth(r + 2)), (14, 2, fifth(r))])
    c.phrase(12), c.phrase(15)
    c.section(17, "Chorus")
    chorus_lines = [[(0, 6, 76, "l"), (6, 2, 74), (8, 2, 71), (10, 2, 74), (12, 4, 76)],
            [(0, 6, 79, "l"), (6, 2, 78), (8, 2, 76), (10, 2, 74), (12, 4, 71)],
            [(0, 2, 72), (2, 2, 76), (4, 2, 79), (6, 2, 76), (8, 8, 84, "l")],
            [(0, 2, 83), (2, 2, 81), (4, 2, 78), (6, 2, 76), (8, 8, 75, "l")]]
    def chorus(start):
        for j in range(8):
            c.play(start + j, [(i, l, [m], *t) for i, l, m, *t in chorus_lines[j % 4]])
    chorus(17)
    c.phrase(18), c.phrase(22)
    c.section(25, "Calm")
    for k in range(25, 33):
        t = [m + 12 for m in triads[chord(k)]]
        c.play(k, [(0, 4, [t[0]]), (4, 4, [t[1]]), (8, 4, [t[2]]), (12, 4, [t[1]])] if k % 2
                else [(0, 16, [t[2]], "l")])
    c.phrase(27, 2)
    c.section(33, "Solo")
    scale = [64, 67, 69, 71, 74, 76, 79, 81, 83, 86]
    for k in range(33, 49):
        b = (k - 33) % 8
        if b in (0, 4):
            idx = [0, 1, 2, 3, 2, 3, 4, 3, 4, 5, 4, 5, 6, 5, 6, 7]
        elif b in (1, 5):
            idx = [8, 7, 6, 7, 6, 5, 6, 5, 4, 5, 4, 3, 4, 3, 2, 1]
        elif b in (2, 3):
            idx = None
            t = triads[chord(k)]
            arpeggio = [t[0] + 12, t[1] + 12, t[2] + 12, t[1] + 12]
            c.play(k, [(i, 1, [arpeggio[i % 4]], "t") for i in range(16)])
        elif b == 6:
            idx = [4, 5, 4, 3, 4, 3, 2, 3, 2, 1, 2, 1, 0, 1, 2, 3]
        else:
            idx = None
            c.play(k, [(0, 2, [83]), (2, 2, [81]), (4, 2, [79]), (6, 2, [78]), (8, 8, [76], "l")])
        if idx:
            c.play(k, [(i, 1, [scale[g]]) for i, g in enumerate(idx)])
    c.phrase(35), c.phrase(40), c.phrase(45)
    c.section(49, "Ending")
    chorus(49)
    c.phrase(50), c.phrase(54)
    c.play(57, [(0, 2, fifth(40)), (2, 2, fifth(40)), (4, 2, fifth(43)), (6, 2, fifth(45)), (8, 4, fifth(46)), (12, 4, fifth(47))])
    c.play(58, [(0, 16, fifth(40), "l")])
    c.place(None, cymbal(2, 2), 58 * 16, 0.7)
    c.place(None, kick(), 58 * 16)
    c.place(None, bass(40, 16 * c.sixteenth), 58 * 16, 0.4)
    c.save()


def effects():
    """Muted thud of an overstrum, calibration click and Star Power."""
    n = int(0.09 * SR)
    t = np.arange(n) / SR
    sounds = {
        "miss": band_filter(rng.normal(0, 1, n), low=900, high=150) * np.exp(-t * 45) * 0.9,
        "click": np.sin(2 * np.pi * 1900 * t) * np.exp(-t * 90) * 0.6,
    }
    m = int(0.9 * SR)
    t = np.arange(m) / SR
    sounds["star_power"] = sum(
        np.sin(2 * np.pi * hz(k) * np.maximum(t - i * 0.06, 0)) * np.exp(-np.maximum(t - i * 0.06, 0) * 5) * (t > i * 0.06)
        for i, k in enumerate((76, 83, 88, 95))) * 0.16
    for name, x in sounds.items():
        subprocess.run(
            ["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", "1", "-i", "-", "-map_metadata",
             "-1", "-fflags", "+bitexact", str(ROOT.parent / "audio" / f"{name}.wav")],
            input=(np.clip(x, -1, 1) * 32767).astype("<i2").tobytes(), check=True)


if __name__ == "__main__":
    first_rehearsal()
    turbine()
    effects()
