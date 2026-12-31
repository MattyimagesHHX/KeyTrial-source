# Acknowledgements

The author/project credits and actual usage are summarized in the bundled `ACKNOWLEDGEMENTS.md`. Original license notices below remain in effect.

# Integrated statistics projects

KeyTrial 1.3 combines the small menu-bar workflow and daily/hourly history model described by TypingCounter with optional mouse-click aggregation, copied-event filtering and compact number presentation from KeyStats.

## KeyStats — source reuse

Source: https://github.com/debugtheworldbot/keyStats
Commit: 9bf60b26f0a13a339dffec024c970c93d4c5d203 (retrieved 2026-11-14).

Reused/adapted files:
- `KeyStatsHelper/InputEventDeduplicator.swift` → `Sources/KeyTrail/Upstream/InputEventDeduplicator.swift`.
- `formatMenuBarCompactNumber` from `KeyStats/StatsModels.swift` → `Sources/KeyTrail/Upstream/CompactCounterFormatter.swift`.

Copyright (c) 2026 pipizhu. MIT License; the full, unmodified license is bundled as `KeyStats-LICENSE.txt` alongside this document.

KeyStats history-JSON interoperability is independently implemented. KeyTrial imports only aggregate daily/hourly keyboard and mouse-click counts, discarding per-key and per-application fields. Its sync worker, telemetry, update system and helper processes are not included.

## TypingCounter — workflow and data compatibility

Reference: https://github.com/Joe4NYC/TypingCounter
README identifies the project as MIT © Joe NG. The menu-bar today/all-time selector, today's hourly chart and local batching approach were consulted as functional references. No TypingCounter source is compiled into KeyTrial. Its `history.json` daily-record format is supported by an independently written importer. Dates already present in KeyTrial are preserved to prevent double counting.

# Mechvibes compatibility

KeyTrial's optional keyboard sounds support Mechvibes V1/V2 sound-pack formats. Implementation references:

- https://github.com/hainguyents13/mechvibes
- https://github.com/hainguyents13/mechvibes/blob/main/docs/soundpack-config-v2.md

KeyTrial uses its own native audio engine. It does not bundle or launch the Mechvibes application or include its telemetry. It bundles the four Cherry MX Black, Brown, Blue and Red ABS recordings made by Hải Nguyễn, under the MIT license below. The built-in “轻触” sound is synthesized by KeyTrial. Custom packs explicitly selected from a folder are copied into the user's own Application Support folder. Pack authors retain their rights; importing a pack does not grant redistribution rights.

OGG decoding, when needed during import, uses the user's existing FFmpeg installation at /opt/homebrew/bin/ffmpeg or /usr/local/bin/ffmpeg. FFmpeg is not bundled or run on each keystroke.

Bundled recording revision: dca17c1ced7764e3d8d940057c3f52984aaf1dc3.
Recording rights confirmed by the recording author: https://github.com/hainguyents13/mechvibes/issues/120 (2026-11-02).
The original recordings are excerpted by the upstream press/release timestamps, converted to 48 kHz mono WAV and level adjusted. Playback adds short edge fades. Sources and SHA-256 hashes are in Sounds/catalog.json; the unmodified license is also in Sounds/LICENSE.txt.
The bundled presets require no network, external app or runtime FFmpeg. FFmpeg is used only by the asset preparation script and optional custom OGG decoding; it is not redistributed.

Upstream Mechvibes license covering these recordings (retrieved 2026-11-15):

MIT License

Copyright (c) 2026 Hải Nguyễn

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
