"""Makes the voices of the radio messages: shouted lines of Kenney's Voiceover Pack
(CC0), then the sound of a radio (ffmpeg), and its static.

    uv venv /tmp/radio && uv pip install -p /tmp/radio/bin/python numpy soundfile
    /tmp/radio/bin/python tools/voices/build_radio.py PACK [OUT]

PACK: the folder where "Voiceover Pack.zip" was extracted, from
https://opengameart.org/content/voiceover-pack-40-lines

Writes assets/sfx/radio/<voice>_<message>.ogg. The messages are those of RADIO in
scripts/main.gd.
"""
import os
import subprocess
import sys
import tempfile

import numpy
import soundfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
VOICES = {"man": "Male", "woman": "Female"}  # folders of the pack
LINES = {"enemy": "war_target_engaged", "help": "war_call_for_backup", "clear": "war_target_destroyed",
         "nice": "congratulations", "cover": "war_cover_me", "planting": "war_watch_my_back",
         "defusing": "war_watch_my_back", "flag": "war_cover_me", "roger": "war_go_go_go"}
LOUDNESS = -14.0  # dB, on average: shouted

# No silence at either end, the narrow band of a small loudspeaker, squashed
# and a little saturated; then the time for the radio to open (see Sfx.speak).
TRIM = "silenceremove=start_periods=1:start_threshold=-45dB,areverse,silenceremove=start_periods=1:start_threshold=-45dB,areverse"
RADIO = (TRIM + ",highpass=f=320:p=2,lowpass=f=3600:p=2,equalizer=f=1700:t=q:w=1:g=4,"
         "acompressor=threshold=-24dB:ratio=6:attack=3:release=80:makeup=4,"
         "volume=6dB,asoftclip=type=tanh,adelay=160,apad=pad_dur=0.05,aresample=22050")


def measured(path):
    out = subprocess.run(["ffmpeg", "-hide_banner", "-i", path, "-af", "volumedetect", "-f", "null", "-"],
                         capture_output=True, text=True, check=True).stderr
    return [float(out.split(key + ": ")[1].split()[0]) for key in ("mean_volume", "max_volume")]


def noise_band(count, rate, low, high, rng):
    """Noise between two frequencies, of volume (rms) 1."""
    spectrum = numpy.fft.rfft(rng.standard_normal(count))
    pitch = numpy.fft.rfftfreq(count, 1.0 / rate)
    spectrum[(pitch < low) | (pitch > high)] = 0
    noise = numpy.fft.irfft(spectrum, count)
    return noise / numpy.sqrt((noise ** 2).mean())


def add_static(sound, rate, seed):
    """Hiss that comes and goes and crackles under the voice, which trembles a
    little with it; then the "kshht" of the radio closing."""
    rng = numpy.random.default_rng(seed)
    closing = int(0.17 * rate)
    count = len(sound) + closing
    voice = numpy.concatenate([sound, numpy.zeros(closing)])
    time = numpy.arange(count) / rate
    wobble = noise_band(count, rate, 1, 9, rng)
    hiss = noise_band(count, rate, 700, 5200, rng) * 0.032 * numpy.clip(1 + 0.35 * wobble, 0.3, 2)
    for _ in range(rng.poisson(9 * count / rate)):  # crackles
        at = rng.integers(0, count)
        hiss += 0.22 * rng.uniform(0.3, 1) * noise_band(count, rate, 1200, 6000, rng) \
            * numpy.exp(-numpy.maximum(time - time[at], 0) * 450) * (time >= time[at]) * 0.6
    burst = noise_band(count, rate, 600, 6500, rng) * 0.15
    end = len(sound) / rate
    burst *= (time >= end) * numpy.clip((time[-1] - time) / 0.012, 0, 1) * numpy.exp(-numpy.maximum(time - end, 0) * 5)
    mixed = voice * (1 - 0.10 * numpy.abs(wobble)) + hiss * numpy.clip(time / 0.01, 0, 1) + burst
    return mixed * min(1, 0.89 / numpy.abs(mixed).max())


def main():
    pack = sys.argv[1]
    out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "assets", "sfx", "radio")
    os.makedirs(out, exist_ok=True)
    with tempfile.TemporaryDirectory() as work:
        heard = os.path.join(work, "heard.wav")
        for name, folder in VOICES.items():
            for key, line in LINES.items():
                said = os.path.join(pack, folder, line + ".ogg")
                subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", said, "-af", RADIO, "-ac", "1", heard], check=True)
                mean, peak = measured(heard)
                gain = min(LOUDNESS - mean, -1.0 - peak)  # all as loud
                sound, rate = soundfile.read(heard)
                sound = add_static(sound * 10 ** (gain / 20), rate, len(key) * 7 + len(name))
                soundfile.write(os.path.join(out, "%s_%s.ogg" % (name, key)), sound, rate,
                                format="OGG", subtype="VORBIS")


if __name__ == "__main__":
    main()
