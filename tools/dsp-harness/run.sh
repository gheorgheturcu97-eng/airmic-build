#!/bin/bash
# Builds the unchanged app sources SignalAnalyzer.swift + AudioSettings.swift on Linux
# against a small Accelerate shim, then runs synthetic-signal tests.
set -euo pipefail
cd "$(dirname "$0")"
OUT=$(mktemp -d)
swiftc -O -emit-module -emit-library -static -module-name Accelerate -parse-as-library AccelerateShim.swift -o "$OUT/libAccelerate.a" -emit-module-path "$OUT/Accelerate.swiftmodule"
swiftc -O -I "$OUT" -L "$OUT" -lAccelerate ../../AirMic/Audio/SignalAnalyzer.swift ../../AirMic/Audio/AudioSettings.swift main.swift -o "$OUT/harness"
"$OUT/harness"
