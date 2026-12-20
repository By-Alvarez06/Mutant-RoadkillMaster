#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_DIR="${ROOT_DIR}/src/mutant-roadkill-remaster"
BUILD_DIR="${ROOT_DIR}/builds"
MODE="${1:-debug}"

mkdir -p "${BUILD_DIR}"

if [[ "${MODE}" == "release" ]]; then
  OUT_APK="${BUILD_DIR}/mutant-roadkill-remastered-release.apk"
  echo "[export_android] Exporting Release arm64-v8a APK -> ${OUT_APK}"
  godot --headless --path "${PROJECT_DIR}" --export-release "Android" "../../builds/mutant-roadkill-remastered-release.apk"
else
  OUT_APK="${BUILD_DIR}/mutant-roadkill-remastered-debug.apk"
  echo "[export_android] Exporting Debug arm64-v8a APK -> ${OUT_APK}"
  godot --headless --path "${PROJECT_DIR}" --export-debug "Android" "../../builds/mutant-roadkill-remastered-debug.apk"
fi

if [[ ! -f "${OUT_APK}" ]]; then
  echo "[export_android] ERROR: APK not found at ${OUT_APK}" >&2
  exit 1
fi

echo "[export_android] APK generated: $(ls -lh "${OUT_APK}")"
echo "[export_android] Checking native ABIs inside APK:"
unzip -l "${OUT_APK}" | grep -E "lib/|AndroidManifest.xml" || true
if unzip -l "${OUT_APK}" | grep -q "armeabi-v7a"; then
  echo "[export_android] ERROR: unexpected 32-bit armeabi-v7a binary present!" >&2
  exit 1
fi
if ! unzip -l "${OUT_APK}" | grep -q "lib/arm64-v8a/libgodot_android.so"; then
  echo "[export_android] ERROR: missing lib/arm64-v8a/libgodot_android.so!" >&2
  exit 1
fi
echo "[export_android] OK — arm64-v8a APK ready for: adb install -r \"${OUT_APK}\""
