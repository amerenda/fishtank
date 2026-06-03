#!/usr/bin/env bash

echo "=== RimWorld Fish Tank Starting ===" >&2

# ─── Start TCP proxy: bridge from 0.0.0.0:9876 → ::1:8765 (RIMAPI) ──
echo "[0/4] Starting socat TCP proxy..." >&2
socat TCP-LISTEN:9876,fork,reuseaddr TCP:[::1]:8765 &
SOCAT_PID=$!
echo "    socat PID: $SOCAT_PID" >&2

# Fix HOME to point to rimworld user's home dir (Docker inherits host HOME)
export HOME=/home/rimworld

# Clean up stale Xvfb processes from previous runs
pkill -f "Xvfb :99" 2>/dev/null || true
rm -f /tmp/.X99-lock /tmp/.X11-unix/X99 2>/dev/null || true

# ─── Start virtual display (Xvfb) on :99 ──────────────
echo "[0/4] Starting Xvfb..." >&2
export DISPLAY=:99
mkdir -p /tmp/.X11-unix
chmod 1777 /tmp/.X11-unix

Xvfb "$DISPLAY" -screen 0 1024x768x24 &
XVFB_PID=$!

echo "    Xvfb PID: $XVFB_PID" >&2

# Wait for X server to be ready (up to 15 seconds)
for i in $(seq 1 60); do
    if ! kill -0 "$XVFB_PID" 2>/dev/null; then
        echo "ERROR: Xvfb died immediately" >&2
        exit 1
    fi
    if xdpyinfo >/dev/null 2>&1; then
        echo "    X server ready on $DISPLAY" >&2
        break
    fi
    sleep 0.25
done

# ─── Ensure mods are enabled before RimWorld starts ──────────
echo "[0/3] Ensuring mods config..." >&2

MODS_DIR="$HOME/.config/unity3d/Ludeon Studios/RimWorld by Ludeon Studios/Config"
mkdir -p "$MODS_DIR"

if ! grep -q "RedEyeDev.RIMAPI" "$MODS_DIR/ModsConfig.xml" 2>/dev/null; then
    cat > "$MODS_DIR/ModsConfig.xml" << 'XMLEOF'
<?xml version="1.0" encoding="utf-8"?>
<ModsConfigData>
  <version>1.6.4633 rev1273</version>
  <activeMods>
    <li>brrainz.harmony</li>
    <li>Ludeon.RimWorld</li>
    <li>RedEyeDev.HeadlessRim</li>
    <li>RedEyeDev.RIMAPI</li>
    <li>Ludeon.RimWorld.Royalty</li>
    <li>Ludeon.RimWorld.Biotech</li>
    <li>Ludeon.RimWorld.Anomaly</li>
  </activeMods>
  <knownExpansions>
    <li>Ludeon.RimWorld.Royalty</li>
    <li>Ludeon.RimWorld.Biotech</li>
    <li>Ludeon.RimWorld.Anomaly</li>
  </knownExpansions>
</ModsConfigData>
XMLEOF
    echo "    Mods config written." >&2
else
    echo "    Mods already enabled." >&2
fi

# ─── Launch RimWorld headless with auto-new-game ──────
echo "[1/4] Starting RimWorld..." >&2

cd /opt/RimWorld

export SDL_AUDIODRIVER=dummy
export AUDIODEV=null
export HOME=/home/rimworld

./RimWorldLinux \
  -force-opengl &
RIMWORLD_PID=$!

echo "[1/4] RimWorld PID: $RIMWORLD_PID" >&2

# Wait for game to load and RIMAPI to be ready
echo "[2/4] Waiting for game startup..." >&2
MAX_WAIT=60
for i in $(seq 1 $MAX_WAIT); do
    RESP=$(curl -sf http://localhost:9876/api/v1/map/work-tables?map_id=0 2>/dev/null)
    if [ -n "$RESP" ]; then
        echo "[2/4] Game loaded successfully!" >&2
        break
    fi
    sleep 1
done

if [ -z "${RESP:-}" ]; then
    echo "[2/4] RIMAPI not responding via game API, trying UI automation..." >&2
    
    # Wait for game window to appear
    sleep 5
    
    # Try xdotool to click through menu
    XDOID=$(xdotool search --name "" --onlyvisible 2>/dev/null | head -1)
    if [ -n "${XDOID:-}" ]; then
        echo "[3/4] Found window $XDOID, clicking New Game..." >&2
        
        # Activate window and click
        xdotool windowactivate "$XDOID"
        sleep 1
        
        # Click on the menu (try multiple positions)
        for pos in "600 400" "550 350" "650 450"; do
            read mx my <<< "$pos"
            xdotool mousemove "$mx" "$my" click 1
            sleep 2
            
            # Check if game loaded
            RESP=$(curl -sf http://localhost:9876/api/v1/map/work-tables?map_id=0 2>/dev/null)
            if [ -n "$RESP" ]; then
                echo "Successfully started a new game via UI!" >&2
                break
            fi
            
            # Press Enter for any dialogs
            xdotool key Return
            sleep 1
        done
    fi
    
    # Give it a final chance to load
    sleep 5
fi

# Stream the log to stdout (visible via `docker logs`)
tail -f /home/rimworld/.local/share/RimWorld/output.log 2>&1 | while IFS= read -r line; do
    echo "[$(date +%H:%M:%S)] $line" >&2
done &

# Wait for RimWorld to exit (or crash)
wait $RIMWORLD_PID
