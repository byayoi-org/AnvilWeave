"""Rebuild the demo's short two-note UI cue with Python's standard library."""
import argparse
import math
import struct
import wave
from pathlib import Path

RATE = 22050
EXAMPLES = Path(__file__).resolve().parents[1] / "examples"
DEST = EXAMPLES / "anvilweave-demo/scripts_modinstalled/sounds/chime.wav"
LUNA = EXAMPLES / "luna-chimes/scripts_modinstalled/sounds/luna.wav"


def bell(t, pitch):
    if t <= 0:
        return 0.0
    phase = 2 * math.pi * pitch * t
    attack = 1 - math.exp(-t * 220)
    return attack * (math.sin(phase) * math.exp(-t * 11)
                     + 0.18 * math.sin(phase * 2.01) * math.exp(-t * 23))


def main(luna=False):
    dest = LUNA if luna else DEST
    pitches = (523.251, 783.991) if luna else (659.255, 987.767)
    length = 0.75 if luna else 0.5
    frames = bytearray()
    for i in range(round(RATE * length)):
        t = i / RATE
        value = bell(t, pitches[0]) + 0.8 * bell(t - (0.21 if luna else 0.085), pitches[1])
        fade = min(1.0, (length - t) / 0.05)
        frames.extend(struct.pack("<h", round((8000 if luna else 10500) * value * fade)))
    dest.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(dest), "wb") as f:
        f.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        f.writeframes(frames)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--luna", action="store_true", help="build the optional Luna Chimes cue")
    main(parser.parse_args().luna)
