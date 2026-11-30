#!/bin/bash
# Feeds the Lahore DHA GPX route to the Android emulator via adb.
# Run this while your app is open in the emulator.
# Usage: bash scripts/simulate_gps.sh

GPX="$(dirname "$0")/../ios/Runner/triprank_test_drive.gpx"

if ! command -v adb &>/dev/null; then
  echo "❌ adb not found. Make sure Android SDK platform-tools is in your PATH."
  echo "   Usually at: ~/Library/Android/sdk/platform-tools/adb"
  export PATH="$PATH:$HOME/Library/Android/sdk/platform-tools"
fi

if ! adb devices | grep -q "emulator"; then
  echo "❌ No Android emulator detected. Start your emulator first."
  exit 1
fi

echo "✅ Emulator found. Parsing GPX..."

# Extract lat/lon pairs from the GPX file (one per line: lat lon)
POINTS=$(python3 - "$GPX" << 'PYEOF'
import sys, re

with open(sys.argv[1]) as f:
    content = f.read()

# Match all trkpt lat/lon attributes
matches = re.findall(r'<trkpt\s+lat="([^"]+)"\s+lon="([^"]+)"', content)
for lat, lon in matches:
    print(lat, lon)
PYEOF
)

TOTAL=$(echo "$POINTS" | wc -l | tr -d ' ')
echo "✅ Found $TOTAL GPS points (~${TOTAL}s drive)"
echo "🚗 Starting GPS simulation... (press Ctrl+C to stop)"
echo ""

COUNT=0
while IFS=' ' read -r LAT LON; do
  COUNT=$((COUNT + 1))
  adb emu geo fix "$LON" "$LAT" > /dev/null 2>&1
  MINS=$(( (COUNT-1) / 60 ))
  SECS=$(( (COUNT-1) % 60 ))
  printf "\r   Point %d/%d  —  %02d:%02d  —  lat=%.5f lon=%.5f" \
    "$COUNT" "$TOTAL" "$MINS" "$SECS" "$LAT" "$LON"
  sleep 1
done <<< "$POINTS"

echo ""
echo ""
echo "✅ Route complete! Trip should be saving now."
