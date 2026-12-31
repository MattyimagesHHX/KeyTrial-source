#!/usr/bin/env python3
"""Build a binary-only, Universal macOS DMG without changing the installed app.

Run with .build/dmg-venv/bin/python after installing dmgbuild==1.6.5.
Requires the previously validated arm64 app and a release x86_64 SwiftPM build.
"""
import hashlib
import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess

import dmgbuild

ROOT = Path(__file__).resolve().parents[1]
INFO = plistlib.loads((ROOT / "Info.plist").read_bytes())
VERSION = INFO["CFBundleShortVersionString"]
STAGE = ROOT / ".build/dmg-stage"
APP = STAGE / "KeyTrial.app"
INTEL = ROOT / ".build/intel-dist/x86_64-apple-macosx/release/KeyTrial"
OUTPUT = ROOT / "dist/分发" / f"KeyTrial-{VERSION}-macOS.dmg"


def run(*args):
    subprocess.run([str(arg) for arg in args], check=True)


def text_section(binary, arch):
    # Symbol stripping must not alter the validated machine instructions.
    output = subprocess.check_output(["otool", "-arch", arch, "-s", "__TEXT", "__text", str(binary)])
    return hashlib.sha256(b"\n".join(output.splitlines()[2:])).hexdigest()


def audit_bundle():
    forbidden_suffixes = {".swift", ".swiftmodule", ".swiftinterface", ".o", ".a", ".py", ".sh", ".map", ".pdb"}
    for path in APP.rglob("*"):
        assert not path.is_symlink(), f"Unexpected app symlink: {path}"
        assert path.suffix not in forbidden_suffixes, f"Development file in distribution: {path}"
        assert not any(part.endswith((".dSYM", ".xcodeproj", ".xcworkspace")) for part in path.parts)
    assert len(list((APP / "Contents/Resources/Sounds").glob("*/keys.wav"))) == 4
    assert (APP / "Contents/Resources/Sounds/LICENSE.txt").is_file()
    assert (APP / "Contents/Resources/KeyStats-LICENSE.txt").is_file()


def verify_image(image):
    mount = ROOT / ".build/dmg-verification-mount"
    mount.mkdir(parents=True, exist_ok=True)
    run("hdiutil", "attach", "-nobrowse", "-readonly", "-mountpoint", mount, image)
    try:
        mounted_app = mount / "KeyTrial.app"
        assert (mount / "Applications").is_symlink()
        assert os.readlink(mount / "Applications") == "/Applications"
        assert (mount / "安装与测试说明.txt").is_file()
        run("codesign", "--verify", "--deep", "--strict", mounted_app)
        copied = ROOT / ".build/installer-copy-check/KeyTrial.app"
        if copied.exists():
            shutil.rmtree(copied)
        copied.parent.mkdir(parents=True, exist_ok=True)
        run("ditto", mounted_app, copied)
        run("codesign", "--verify", "--deep", "--strict", copied)
        attributes = subprocess.check_output(["xattr", "-r", str(copied)], text=True)
        assert "com.apple.FinderInfo" not in attributes
        assert "com.apple.ResourceFork" not in attributes
    finally:
        run("hdiutil", "detach", mount)


if __name__ == "__main__":
    assert INTEL.is_file(), "Build the x86_64 release slice first"
    STAGE.mkdir(parents=True, exist_ok=True)
    if APP.exists():
        shutil.rmtree(APP)
    run("ditto", ROOT / "dist/KeyTrial.app", APP)
    shutil.copy2(ROOT / "LICENSE", APP / "Contents/Resources/KeyTrial-LICENSE.txt")
    binary = APP / "Contents/MacOS/KeyTrial"
    original_arm = ROOT / "dist/KeyTrial.app/Contents/MacOS/KeyTrial"
    expected = {"arm64": text_section(original_arm, "arm64"), "x86_64": text_section(INTEL, "x86_64")}
    run("lipo", "-create", original_arm, INTEL, "-output", binary)
    # Keep an internal symbolication artifact; it is never copied into the DMG.
    symbols = ROOT / ".build/internal-symbols" / f"KeyTrial-{VERSION}-universal.dSYM"
    symbols.parent.mkdir(parents=True, exist_ok=True)
    if symbols.exists():
        shutil.rmtree(symbols)
    run("dsymutil", binary, "-o", symbols)
    run("strip", "-S", "-x", binary)
    run("codesign", "--force", "--sign", "-", "--identifier", INFO["CFBundleIdentifier"], APP)
    run("codesign", "--verify", "--deep", "--strict", APP)
    architectures = set(subprocess.check_output(["lipo", "-archs", str(binary)]).split())
    assert architectures == {b"arm64", b"x86_64"}, architectures
    assert all(text_section(binary, arch) == checksum for arch, checksum in expected.items())
    audit_bundle()

    background = STAGE / "artwork"
    run("swift", "-sdk", "/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk",
        ROOT / "scripts/make-installer-background.swift", background)
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    candidate = STAGE / f"KeyTrial-{VERSION}.candidate.dmg"
    if candidate.exists():
        candidate.unlink()
    dmgbuild.build_dmg(str(candidate), f"KeyTrial {VERSION}", settings={
        "format": "UDZO", "filesystem": "HFS+", "compression_level": 9,
        "files": [str(APP), str(ROOT / "Resources/Installer/安装与测试说明.txt")],
        "symlinks": {"Applications": "/Applications"},
        "badge_icon": str(APP / "Contents/Resources/KeyTrial.icns"),
        "background": str(background / "background.png"),
        "window_rect": ((200, 120), (640, 420)),
        "icon_size": 72, "text_size": 12,
        "icon_locations": {"KeyTrial.app": (175, 155), "Applications": (465, 155), "安装与测试说明.txt": (320, 300)},
        # Finder already treats .app as an application. SetFile's hide-extension
        # flag on the bundle adds FinderInfo and breaks strict code verification.
        "hide_extensions": ["安装与测试说明.txt"],
        "show_status_bar": False, "show_toolbar": False, "show_sidebar": False,
        "default_view": "icon-view", "arrange_by": None,
    })
    verify_image(candidate)
    os.replace(candidate, OUTPUT)
    checksum = hashlib.sha256(OUTPUT.read_bytes()).hexdigest()
    OUTPUT.with_suffix(".dmg.sha256").write_text(f"{checksum}  {OUTPUT.name}\n")
    (ROOT / ".build/dmg-manifest.json").write_text(json.dumps({
        "version": VERSION, "architectures": ["arm64", "x86_64"], "minimumMacOS": "14.0",
        "dmgSHA256": checksum, "machineCodeSHA256": expected,
        "containsSource": False, "notarized": False, "copiedAppSignatureVerified": True,
        "dmgbuildVersion": "1.6.5", "byteSize": OUTPUT.stat().st_size,
    }, indent=2))
    print(OUTPUT)
