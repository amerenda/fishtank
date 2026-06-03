# RimWorld Fish Tank — Quick Reference

## Files

| File | Purpose |
|------|---------|
| `~/projects/rimworld-fishtank/` | This directory — operational notes |
| GitHub `amerenda/fishtank` | Docker compose files, Dockerfile, entrypoint.sh (committed to main) |
| `/opt/RimWorld/` on host | RimWorld game install (bind-mounted into container) |
| `/mnt/storage/rimworld/data` | Game save data & configs (bind-mounted into container) |

## How to Start the Container

```bash
cd ~/projects/rimworld-fishtank && docker compose up -d --build
```

Check logs: `docker logs rimworld-fishtank --tail 50 -f`
Stop: `docker compose down`

## Current Startup Flow (entrypoint.sh)

1. Starts socat proxy on port 9876 → forwards to RIMAPI on `::1:8765`
2. Docker maps host `8765` → container `9876`
3. Starts Xvfb virtual display (:99, 1024x768x24) for headless rendering (llvmpipe software OpenGL)
4. Writes ModsConfig.xml with active mods: Harmony, HeadlessRimPatch, RIMAPI, Royalty, Biotech, Anomaly
5. Launches `./RimWorldLinux -force-opengl` (no `-quickstart`)
6. Polls RIMAPI every second for up to 120 seconds — tries work-tables endpoint first, falls back to colonists endpoint
7. If RIMAPI still not responding, runs xdotool UI automation to click New Game on main menu

## How to Reach the Main Menu (DONE ✓)

**Confirmed working:** After `docker compose up -d`, wait ~30-60 seconds and RimWorld boots to the main menu with all mods loaded. Verify with:
```bash
curl -s http://localhost:8765/api/v1/colonists
# Returns {"success":true,"data":[],...} when on main menu
```

## How to Start a New Game (TODO)

RIMAPI only responds with map data once an active game is loaded. Current blockers:

- **`-quickstart` flag**: RimWorld exits immediately (exit code 7) when launched with `-quickstart`. The game binary rejects this argument in rev1273 — likely because no save exists to quick-load from. Without it, the game loads fine to main menu but doesn't auto-start a map.
- **xdotool UI automation**: Fails because Xvfb/Xorg doesn't support `_NET_ACTIVE_WINDOW`. The RimWorld window can't be focused by xdotool, so clicks never reach the game. `xdo_activate_window` errors out: "Your windowmanager claims not to support _NET_ACTIVE_WINDOW".
- **Game version mismatch**: Local RimWorld runs fine on host (exit 0, loads main menu), but inside Docker with llvmpipe + Xvfb it only reaches ~8 lines of output before appearing idle. This is normal — Unity doesn't write much to stdout/stderr when running in a virtual display.

### Research Notes
- RimWorld 1.6.4633 rev1270 (installed), mods claim support for rev1273 — version string in ModsConfig.xml doesn't affect gameplay, just mod loading checks.
- BepInEx/Harmony are present and load (RIMAPI log line `[RIMAPI] Initializing Global API Server Process...` appears in Player.log)
- RIMAPI binds to IPv6 `::1:8765`, requires socat TCP proxy for Docker NAT compatibility
- Known Unity 2022.3.35f1 crashes exist on Linux but only during map transitions (not startup)

## RIMAPI Endpoints Tested

| Endpoint | Status | Notes |
|----------|--------|-------|
| `GET /api/v1/colonists` | Working | Returns empty array on main menu, populated in-game |
| `GET /api/v1/map/work-tables?map_id=0` | "Object reference not set" | Needs active map loaded |
| Other endpoints | 404 | Not documented, endpoint discovery needed |

## Ports

- **Host 8765** → Docker NAT → Container port 9876 (socat) → RIMAPI `::1:8765` inside container
