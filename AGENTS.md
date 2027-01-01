# AGENTS.md — Godot Vector

Guide for AI agents working on **godot-vector** (Turn-Based Vector Racing in Godot 4.8).

---

## 1. Engine, Build & Export

- **Engine**: Godot `4.8.stable` (`C:\Program Files\Godot\Godot_v4.8-stable_win64_console.exe`), GL Compatibility renderer.
- **Main scene**: `res://scenes/main_menu.tscn` (Tournament + Practice modes).
- **Android APK Export**:
  ```powershell
  & "C:\Program Files\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path D:\docs\godot\vector\godot-vector --export-debug "Android" D:\docs\godot\vector\godot-vector\build\vector.apk
  ```
  - Output APK is copied to `G:\My Drive\android\vector.apk` for sideloading.
  - Bump `version/code` and `version/name` in `export_presets.cfg` and stamp `BUILD_DATE` in `scripts/game.gd` on each build.
  - Keep all `res://` file references strictly lowercase/case-matched (Android PCK is case-sensitive).
  - Godot 4.8 treats Variant type-inference warnings on `:=` as parse errors; always annotate ternary or Variant expressions explicitly (e.g. `var s: String = ...`).
  - **Git workflow**: Commit and push to `origin/master` after every significant change.

---

## 2. Art Source Files (Google Drive)

All original vector art source files live in Google Drive at:

**`G:\My Drive\dev\svg\vector\`**

Key files:
- `terrain.af` — **Current Affinity 3 master tileset** (includes the 4-way cross intersection at atlas slot `(3, 2)`). Exports to `assets/tex/terrain.png` (`2560×2560`).
- `terrain.afdesign` — Original 2023 Affinity Designer v2 tileset backup (before `(3, 2)` cross intersection was added).
- `tire.afdesign` → `assets/tex/tire.png` (`128×128`)
- `finishline.afdesign` → `assets/tex/finishline.png`
- `checkerboard.afdesign` → `assets/tex/checkerboard.png`
- `bg-radial.afdesign` → `assets/tex/bg-radial.png`
- `selection.afdesign` → selection glow asset
- `gear.af` → `assets/tex/ui/gear.png` (`128×128`, Pause/Menu gear button)
- `cam.afdesign`, `cam-center.afdesign`, `cam-fixed.afdesign`, `cam-follow.afdesign`, `cam-follow-all.afdesign`, `arrow.afdesign`, `zoom.afdesign` → `assets/tex/ui/*.png` (`128×128`)
- `cover.afdesign` → promotional cover art

---

## 3. Visual Style Reference (Match Existing Game Art)

### Terrain Tileset (`terrain.af` → `assets/tex/terrain.png`)
- **Canvas**: `2560 × 2560 px`, 4×4 grid of **`640 × 640 px`** tiles (`10 × 10` gameplay grid cells per tile, `cell_size = 64 px`).
- **Grass Fill**: `#018836` (`rgb(1, 136, 54)`), `noise = 0.0517` (`SolidFill`).
- **Road Fill**: `#545445` (`rgb(84, 84, 69)`), `noise = 0.0494` (`SolidFill`).
- **Road Geometry**:
  - Road width is **`512 px`** inside each `640 × 640` tile (`64 px` visual grass border on closed sides; `32 px` grass collision polygons in `res/tileset.tres`).
  - **Seamless tiling trick**: Every tile is a `640 × 640` transparent clipping `ShapeNode` (`Rectangle`) with a child `"road"` `PolyCurveNode` (or `ShapeNode`) whose open road ends extend **`320 px` outside** the `640 × 640` tile bounds. This prevents `InnerShadow` and `BevelEmboss` from casting unwanted seam shadows along open tile edges.
  - Corners are sharp 90° cusps (`OnCurve, Cusp`); the soft rounded curb shading comes entirely from QuickFX.
- **Road QuickFX (exact parameters)**:
  1. `BevelEmbossLayerEffect`: `radius = 15`, `depth = 25`, `soften = 5`, `azimuth = -45°` (`-0.7854 rad`), `elevation = 45°` (`0.7854 rad`), `shadowOpacity = 0.75`, `opacity = 0.6`, `scaleWithObject = false`.
  2. `InnerShadowLayerEffect`: `radius = 125`, `offset = 0`, `angle = 45°` (`0.7854 rad`), `intensity = 0.10`, `opacity = 0.5`, `scaleWithObject = false`.
- **Atlas Slot Map (`res/tileset.tres`, source `1`)**:
  - `(0, 0)` Horizontal straight | `(1, 0)` Top-left `┌` | `(2, 0)` Top-right `┐` | `(3, 0)` Embedded tire reference
  - `(0, 1)` Vertical straight   | `(1, 1)` Bottom-left `└` | `(2, 1)` Bottom-right `┘` | `(3, 1)` *Free slot*
  - `(0, 2)` Left dead-end       | `(1, 2)` Right dead-end  | `(2, 2)` Top dead-end     | **`(3, 2)` 4-Way Cross Intersection `+`**
  - `(0, 3)` Full grass          | `(1, 3)` Full road       | `(2, 3)` Bottom dead-end  | `(3, 3)` *Free slot*

### UI Icons (`assets/tex/ui/*.png`)
- **Canvas**: `128 × 128 px`, transparent background, ~12–14 px margin.
- **Metallic Blue-Silver Fill**: `#AAC1F0` (`rgb(170, 193, 240)`).
- **QuickFX**: `PhongBevelLayerEffect` (`radius = 8, depth = 14`), `BevelEmbossLayerEffect` (`radius = 5`), `OuterShadowLayerEffect` (`radius = 7, opacity = 0.75`).

---

## 4. Using Affinity MCP & JS SDK to Create Matching Art

Affinity 3.3+ (`Canva.Affinity`) is installed on this machine with its built-in MCP server enabled (`C:\Users\vibru\.affinity\Affinity\3.0\Settings\MCPPreferences.xml`, `<EnableMCPServer>True</EnableMCPServer>`).

### Launching & Connecting
1. Start Affinity if not running:
   ```powershell
   Start-Process "shell:AppsFolder\Canva.Affinity_8a0j1tnjnt4a4!Canva.Affinity"
   ```
2. Affinity listens on IPv6 loopback **`http://[::1]:6767/sse`** within ~2 seconds.
3. Call MCP tools either directly through your MCP connector (`affinity` in `mcp_config.json`) or from PowerShell via the stdlib Python client:
   ```powershell
   python D:\docs\assets\generator\outputs\gata-de-feltro\build\affinity_mcp.py js my_script.js
   python D:\docs\assets\generator\outputs\gata-de-feltro\build\affinity_mcp.py render <doc_uuid> 0 preview.jpg
   ```
   The local JS SDK reference lives at `C:\Program Files\WindowsApps\Canva.Affinity_*\App\Resources\JSLib\`.

### Essential Affinity SDK Rules & Gotchas
- **Preamble required**: Every new MCP connection must call `read_sdk_documentation_topic` with `{"filename": "preamble"}` before `execute_script` (`affinity_mcp.py` does this automatically).
- **Desktop-only filesystem sandbox**: `Document.load()`, `doc.saveAs()`, and `doc.export()` are restricted to `Application.userDesktopPath` (`%USERPROFILE%\Desktop`) — accessing other paths returns `PERMISSION_DENIED`. Workflow:
  1. Copy source `.af` / `.afdesign` to `%USERPROFILE%\Desktop\_tmp_*.af`.
  2. Open with `Document.load(Application.userDesktopPath + "\\_tmp_*.af")`, modify, export PNG with `FileExportOptions.createWithPresetName("PNG")`, and `doc.saveAs(...)` to Desktop.
  3. Call `doc.close()`.
  4. `Move-Item` the exported PNG into `assets/tex/` and the saved `.af` master back to `G:\My Drive\dev\svg\vector\`, then delete temporary Desktop files.
- **Match existing art by duplicating nodes**: To create a new terrain tile (e.g. a T-junction in free slot `(3, 1)` or `(3, 3)`), duplicate an existing corner `Rectangle` container (`kids[6].duplicate()`), translate it with `DocumentCommand.createTransform(..., Transform.createTranslate(dx, dy))`, add a `640×640` grass backing rectangle using `kids[0].brushFillDescriptor`, and replace the duplicated `"road"` child's shape via `DocumentCommand.createSetCurves(roadNode.curvesInterface, polyCurve)`. This guarantees 100% identical fill colors, noise, and QuickFX.
- **Coordinate transforms for curves**: Use **`roadNode.spreadToBaseTransform`** (NOT `localToSpreadTransform.inverted`) to convert spread pixel coordinates into a `PolyCurveNode`'s base space before calling `createSetCurves`.
- **Command builders**: `AddChildNodesCommandBuilder.create()` methods (`addShapeNode`, `setInsertionTarget`, `setInsertionMode`) are non-fluent (call on separate lines) and finalize with `builder.createCommand()`.
- **Line styles**: Never create a `LineStyle` with `resIndependent: true`.
- **Privacy rule**: Never call `search_sdk_hints`, `add_sdk_hint`, or `report_sdk_issue` on the Affinity MCP server (use the local JSLib docs and `list_sdk_documentation` / `read_sdk_documentation_topic` instead).
- **Always visually verify**: Use `render_spread` and inspect the exported PNG before updating `res/tileset.tres`.

---

## 5. Adding New Tracks & Crossing Anti-Cheat

- Register new tracks in `LEVELS` inside `scripts/game.gd` (ordered easiest → hardest; used by both Tournament and Practice Level Select). The race minimap (`scenes/minimap.gd`) draws the road from `preview_points` and `finish_tile`, so they must match the real corner tiles.
- `scenes/map.gd` dynamically swaps the `Track` node in `_enter_tree()`, positions the 4 cars relative to `track.start_grid_pos`, and assigns bot difficulties.
- **Single-loop tracks (topological FinishLine sensor)**: Customize `sensor_up_cells` and `sensor_down_cells` on `FinishLine` (`scenes/finish_line.gd`) so its invisible vertical sensor reaches from the top `OutOfBounds` border straight through the road into the solid infield barrier below (stopping above the bottom return straight). `Car._check_finish_line_crossing()` uses exact signed centerline crossing (`left -> right = +1`, `right -> left = -1`), making shortcut loops around the finish line mathematically impossible without needing checkpoints.
- **Crossings / Figure-8 tracks**: Add ordered `Checkpoint` (`scenes/checkpoint.tscn`) children under a `Checkpoints` node on the `Track`. Each checkpoint defines `order_index`, `required_direction`, `gate_size`, and `curve_offset` along `Path2D`. Cars must cross every checkpoint in order and in the required direction before `FinishLine` increments `laps`, `Car._check_swept_gates()` runs deterministic segment-vs-AABB crossing checks every turn (preventing high-speed or fast-forward tunneling), and `Track.get_car_lap_offset()` restricts curve search to the car's active checkpoint segment so neither AI bots nor race standings get confused at self-intersections.

---

## 6. Pilot Names

- Car node names (`Car`..`Car4`, player is `Car4`) are ids used for points and colors. Never show them; use `car.pilot_name` or `Game.get_pilot_name(id)`.
- AI names come from the mathematicians in `scripts/pilot_names.gd`. Tournament rivals are saved in `progress.cfg` and stay the same for all races; Practice picks new ones each time a level is selected.
- The player's name is typed in the main menu and saved by `Config` in `user://config.cfg`. Until they type one, it is a random mathematician, saved as `default_name`.
- `Iceland-Regular.ttf` lacks some letters (e.g. `ő`), check new names against it.

---

## 7. Mobile Frame Rate

- Mobile is capped by `Config.mobile_max_fps` (default 60; options in `MOBILE_FPS_OPTIONS`, 0 is unlimited), saved in `user://config.cfg`. Desktop is never capped.
- `scenes/fps_button.gd` is the setting button (main menu and pause menu). It hides itself on desktop; set `Config.is_mobile = true` before loading the scene to test it there.

---

## 8. TV Map (Vector TV App)

- During a race a TV on the same home network can show the whole track. The TV runs its own small app, "Vector TV", and the phone (or PC) sends it the race. Nothing is played on the TV and it needs no buttons.
- Phone side: the `TvLink` autoload (`scripts/tv_link.gd`). It asks every address of the local network over UDP, then sends the state from `TvLink.get_state` over TCP (both port 45871). Raise `TvLink.PROTOCOL` when that state changes, so old versions say so instead of drawing it wrong.
- TV side: `scenes/tv_map.tscn` (`TvMap`). It uses the game's own tracks and cars, so a new track needs a new Vector TV build too.
- The race sounds play on the TV and the phone is muted while it's connected. A `Car` reports each sound to `TvLink`, so a new race sound must do that too (see `Car.play_replay_crash_audio`). The phone only goes silent if the TV says it can play sounds, so an older Vector TV still works.
- `TV MAP` (`scenes/tv_button.gd`, main menu and pause menu) turns it on and shows the status. It is off by default.
- Without the TV app: when Android gives the phone a second display (a cast like Smart View, or a cable), `TvScreen` (`scripts/tv_screen.gd`) draws the same `TvMap` there during a race and stops `TvLink`. The phone's screen is not affected, and between races the TV goes back to mirroring. The sound stays on the phone, which casts send to the TV by themselves.
- `scripts/android_second_display.gd` opens that window with Android's Presentation API through `JavaClassWrapper`, so no plugin is needed. It only works with the Compatibility renderer and reads private fields of Godot's `GLSurfaceView` (checked with 4.8): test it again after a Godot upgrade. `adb shell settings put global overlay_display_devices 1920x1080/160` simulates a second display, `none` removes it.
- To test without a TV, run `res://scenes/tv_map.tscn` on a PC and the game on a phone, or both on the same PC.
- The "Android TV" export preset builds the TV app. It has the feature `vectortv`, which picks the main scene in `project.godot`, and it is 32-bit ARM like many TVs. Only a Gradle build can add the app to the TV's home screen, so install the Android build template first (Project > Install Android Build Template). The normal "Android" preset doesn't need it.
- Before raising the Android target SDK to 37, both apps must ask for the `ACCESS_LOCAL_NETWORK` permission at runtime, or they can't find each other on Android 17 and newer.

---

## 9. Controllers

- The `Gamepad` autoload (`scripts/gamepad.gd`) knows which controller is in use and whether the player is using it. `RacePad` (`scenes/race_pad.gd`) drives with it: left stick or D-pad aims, A / X (PlayStation) moves, right stick pans, L1/R1 zoom, Y / Triangle centers the camera, Start / Options pauses, B / Circle goes back in menus.
- Never react to a released `ui_*` direction from a stick. A stick at rest keeps sending small motion events, and Godot reports each one as that action, not pressed. That used to drive the car by itself.
- Menus need a focused button. A scene gives its first one in `get_pad_focus()`, and calls `Gamepad.focus()` when a menu opens. HUD buttons used during a race have focus off, so they never take the controller's input.

---

## 10. Online Races

- Players race each other on a server that decides everything. The server is this same game without a window: `vector-server.cmd` runs `res://scenes/server.tscn` on Vandré's PC. Players only send which move they want, and get back what happened.
- **Address**: the server only listens on `127.0.0.1:45872`. `tailscale funnel --bg --https=8443 45872` gives it the public address `<pc>.<tailnet>.ts.net:8443`, so players need no Tailscale and never see the PC's real IP. It stays on after a restart, `tailscale funnel --https=8443 off` turns it off. Don't use port 443, it already serves something else privately on that PC and Funnel would make it public. Don't use `tailscale funnel reset` either, it removes that too. Funnel only carries TLS over TCP, which is why this uses WebSockets and not ENet. `--bind=*` after `--` lets other devices of the home network connect without it.
- Players type the address in ONLINE once. `vector/online/server` in `project.godot` sets one for everybody, so they don't have to. The repository is public, so set it only while building an APK and don't commit it.
- `Online` (`scripts/online.gd`) is the player's side of the connection, `OnlineServer` (`scripts/online_server.gd`) the lobby and the race. The server runs the normal `Map` and `RaceGame`. On a player's device `OnlineRace` (`scenes/online_race.gd`) plays the server's messages on the `RaceGame`, where `online_race` is set and nothing is decided. The player's own move is shown right away: `OnlineRace` predicts it, crashes included, and goes back if the server decides something else. There, what a `Car` hits only predicts a crash (`is_server_driven`).
- Raise `Online.PROTOCOL` when the messages, the tracks or the levels change. Update the PC and the players' apps together.
- One lobby and one race at a time, 4 racers and 8 players. The first player is the host. A turn takes up to 30 seconds, then the autopilot moves. A lost player gets 90 seconds to come back (same car, `Config.online_token`), then a bot has the car.
- Anyone can reach the server, so never trust a message: `OnlineServer` checks type, size, amount and whose turn it is. Players send JSON, never Godot's binary format.
- To test on one PC: start the server and run two copies of the game with address `127.0.0.1`. They need different user data folders, otherwise the server takes them for the same player.
