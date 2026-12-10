#!/usr/bin/env bash
set -euo pipefail

if (($# == 0)); then
  echo "usage: $0 APK [APK ...]" >&2
  exit 2
fi
AAPT="${ANDROID_SDK_ROOT:?ANDROID_SDK_ROOT is not set}/build-tools/35.0.1/aapt"
[[ -x "$AAPT" ]] || { echo "aapt not found: $AAPT" >&2; exit 2; }
for apk in "$@"; do
  [[ -f "$apk" ]] || { echo "APK not found: $apk" >&2; exit 1; }
  badging=$("$AAPT" dump badging "$apk")
  grep -Fq "package: name='com.agsrt.agritwin'" <<<"$badging" || {
    echo "$apk: expected package com.agsrt.agritwin" >&2; exit 1;
  }
  grep -Fq "application-label:'AgriTwin'" <<<"$badging" || {
    echo "$apk: expected application label AgriTwin" >&2; exit 1;
  }
done
echo "branding-ok"
