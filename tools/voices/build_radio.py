"""Makes the voices of the radio messages: French speech synthesis (Piper),
then the sound of a radio (ffmpeg).

    uv venv /tmp/piper && uv pip install -p /tmp/piper/bin/python piper-tts soundfile
    /tmp/piper/bin/python tools/voices/build_radio.py MODEL.onnx [OUT [VOICE]]

MODEL.onnx (and its .onnx.json next to it): the voice fr_FR-upmc-medium, from
https://huggingface.co/rhasspy/piper-voices/tree/main/fr/fr_FR/upmc/medium

Writes assets/sfx/radio/<voice>_<message>[_<place>].ogg. The messages are those of
RADIO in scripts/main.gd, the places those of _place_name() there.
"""
import os
import subprocess
import sys
import tempfile
import wave

import soundfile
from piper import PiperVoice, SynthesisConfig

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
VOICES = {"pierre": 1, "jessica": 0}  # speakers of the model
SITES = {"a": "site A", "b": "site B"}
BASES = {"ours": "notre base", "theirs": "leur base"}
LINES = {"clear": "Zone dégagée !", "nice": "Bien joué !", "roger": "Bien reçu !",
         "enemy": "Un ennemi repéré !", "help": "Besoin de renfort !", "cover": "Je suis touché, couvrez-moi !",
         "planting": "Je pose la bombe, couvrez-moi !", "defusing": "Je désamorce, couvrez-moi !",
         "flag": "J'ai le drapeau, couvrez-moi !"}
for _key, _place in SITES.items():
    LINES["planting_" + _key] = "Je pose la bombe sur le %s, couvrez-moi !" % _place
    LINES["defusing_" + _key] = "Je désamorce sur le %s, couvrez-moi !" % _place
for _key, _place in (SITES | BASES).items():
    _there = ("sur le " if _key in SITES else "dans ") + _place
    LINES["enemy_" + _key] = "Un ennemi repéré %s !" % _there
    LINES["help_" + _key] = "Besoin de renfort %s !" % _there
    LINES["cover_" + _key] = "Je suis touché %s, couvrez-moi !" % _there
for _key, _place in BASES.items():
    LINES["flag_" + _key] = "J'ai le drapeau dans %s, couvrez-moi !" % _place

# Said more slowly than the others, or words get lost in the radio.
SLOW = ("clear", "enemy", "flag")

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


def main():
    voice = PiperVoice.load(sys.argv[1])
    out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "assets", "sfx", "radio")
    os.makedirs(out, exist_ok=True)
    with tempfile.TemporaryDirectory() as work:
        said, heard = os.path.join(work, "said.wav"), os.path.join(work, "heard.wav")
        for name, speaker in VOICES.items():
            if name not in (sys.argv[3:] or VOICES):
                continue
            for key, text in LINES.items():
                if name == "jessica":
                    text = text.replace("touché", "touchée")
                with wave.open(said, "wb") as file:
                    voice.synthesize_wav(text, file, SynthesisConfig(
                        speaker_id=speaker, length_scale=1.1 if key.startswith(SLOW) else 0.92, noise_scale=0.5, noise_w_scale=0.333))
                subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", said, "-af", RADIO, "-ac", "1", heard], check=True)
                mean, peak = measured(heard)
                gain = min(-17.0 - mean, -1.0 - peak)  # all as loud
                sound, rate = soundfile.read(heard)
                soundfile.write(os.path.join(out, "%s_%s.ogg" % (name, key)), sound * 10 ** (gain / 20), rate,
                                format="OGG", subtype="VORBIS")


main()
