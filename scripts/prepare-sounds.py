#!/usr/bin/env python3
"""Reproducibly vendor the four MIT-licensed Cherry MX recordings as native WAV.

Build-time only. The shipped app needs neither a network nor FFmpeg.
Recording rights: https://github.com/hainguyents13/mechvibes/issues/120
"""
import array
import concurrent.futures
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import urllib.request
import wave

ROOT = Path(__file__).resolve().parents[1]
REV = "dca17c1ced7764e3d8d940057c3f52984aaf1dc3"
BASE = f"https://raw.githubusercontent.com/hainguyents13/mechvibes/{REV}"
VENDOR = ROOT / ".build/vendor-audio"
DEST = ROOT / "Resources/Sounds"
PACKS = [("black", "黑轴", "沉稳扎实"), ("brown", "茶轴", "轻巧段落"),
         ("blue", "青轴", "清脆有声"), ("red", "红轴", "柔和顺滑")]


def download(path):
    target = VENDOR / path
    target.parent.mkdir(parents=True, exist_ok=True)
    if not target.exists():
        with urllib.request.urlopen(f"{BASE}/{path}", timeout=90) as response:
            target.write_bytes(response.read())
    return target


def prepare(pack):
    key, name, detail = pack
    source = f"soundpacks/keyboard/cherrymx-{key}-abs"
    config_file = download(f"{source}/config.json")
    config = json.loads(config_file.read_text())
    recording = download(f"{source}/{config['audio_file']}")
    pcm = array.array("h", subprocess.check_output([
        shutil.which("ffmpeg"), "-v", "error", "-nostdin", "-i", str(recording),
        "-f", "s16le", "-ac", "1", "-ar", "48000", "-"
    ]))
    assembled = array.array("h")
    timings = {}
    definitions = {}
    for key_name, definition in config["definitions"].items():
        result = []
        for start, end in definition["timing"]:
            bounds = (round(start * 48), round(end * 48))
            if bounds not in timings:
                clip = pcm[bounds[0]:bounds[1]]
                assert len(clip) > 100 and max(map(abs, clip)) > 100
                begin = len(assembled)
                assembled.extend(clip)
                timings[bounds] = [begin / 48, len(assembled) / 48]
            result.append(timings[bounds])
        definitions[key_name] = {"timing": result}
    # Japanese/ISO/function keys absent from the recording still receive feedback.
    definitions["Default"] = definitions["KeyA"]
    peak = max(map(abs, assembled))
    gain = min(4, 24576 / peak)
    normalized = array.array("h", (round(value * gain) for value in assembled))
    folder = DEST / key
    folder.mkdir(parents=True, exist_ok=True)
    with wave.open(str(folder / "keys.wav"), "wb") as output:
        output.setnchannels(1)
        output.setsampwidth(2)
        output.setframerate(48000)
        output.writeframes(normalized.tobytes())
    bundled = {"name": name, "author": "Hải Nguyễn", "config_version": "2",
               "audio_file": "keys.wav", "definition_method": "single", "definitions": definitions}
    (folder / "config.json").write_text(json.dumps(bundled, ensure_ascii=False, indent=2) + "\n")
    return {"id": key, "name": name, "detail": detail,
            "source": f"https://github.com/hainguyents13/mechvibes/tree/{REV}/{source}",
            "originalSHA256": hashlib.sha256(recording.read_bytes()).hexdigest(),
            "wavSHA256": hashlib.sha256((folder / "keys.wav").read_bytes()).hexdigest()}


if __name__ == "__main__":
    assert shutil.which("ffmpeg"), "Build-time FFmpeg is required to regenerate WAV assets"
    DEST.mkdir(parents=True, exist_ok=True)
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as executor:
        packs = list(executor.map(prepare, PACKS))
    shutil.copyfile(download("LICENSE"), DEST / "LICENSE.txt")
    (DEST / "catalog.json").write_text(json.dumps({"revision": REV, "packs": packs}, ensure_ascii=False, indent=2) + "\n")
    print("Prepared:", ", ".join(pack["name"] for pack in packs))
