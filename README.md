# Offline Strike

A fast, fully offline tactical FPS for Android, made with **Godot 4.7** and the
**Mobile (Vulkan)** renderer. No internet connection is required at any point.

Everything is generated at runtime: the arena, the PBR materials, the weapon
models and all sound effects. The repository therefore contains only scripts,
one shader and two tiny scenes.

## Features

- PBR materials, dynamic sun shadows, glow/bloom, fog, ACES tonemapping,
  FXAA/MSAA and quality presets (Low / Balanced / High / Ultra).
- Colored live FPS counter (green / amber / red against the selected cap).
- In-game settings: quality, 30–144 FPS cap or unlimited, FOV, render scale,
  touch and mouse sensitivity, aim assist, volumes, HUD options.
- Smooth multitouch controls: floating joystick, drag-to-aim, hold-to-fire,
  reload, jump, crouch, weapon swap and pause.
- 8 offline bots with patrol / chase / attack states, line-of-sight, burst
  fire, headshots and automatic respawning.
- Rifle and pistol with procedural view models, recoil, spread, reload,
  muzzle flash, tracers, impact sparks and bullet holes.
- Kill feed, hitmarkers, damage vignette, health / armor bars and a respawn
  overlay.
- Desktop fallback: WASD + mouse, `R` reload, `Q` swap, `Ctrl` crouch,
  `Space` jump, `Esc` pause.

## Project layout

```
offline-strike/
├── project.godot
├── export_presets.cfg
├── icon.svg
├── scenes/
│   ├── main.tscn          # game bootstrap (builds the world in code)
│   └── player.tscn        # CharacterBody3D + head/camera/capsule
├── scripts/
│   ├── main.gd            # environment, game flow, bots, UI wiring
│   ├── player.gd          # FPS controller, weapons, view model
│   ├── bot.gd             # bot model + AI + respawn
│   ├── level_builder.gd   # procedural arena and PBR materials
│   ├── effects.gd         # tracers, sparks, bullet holes
│   ├── hud.gd             # FPS counter, vitals, kill feed, vignette
│   ├── touch_controls.gd  # multitouch joystick / buttons
│   ├── menu.gd            # main menu, pause menu, settings
│   ├── crosshair.gd       # dynamic crosshair + hitmarker
│   ├── settings_manager.gd# autoload: config, buses, quality profiles
│   └── audio_factory.gd   # autoload: procedural PCM audio
└── shaders/
    └── vignette.gdshader
```

## Run on desktop

1. Install **Godot 4.7** (standard build).
2. Open the project folder (`project.godot`).
3. Press **F5**. Click the window once to capture the mouse.

## Build the APK automatically (GitHub Actions)

1. Create a GitHub repository and upload this folder (see the Arabic guide in
   the chat / below).
2. The workflow `.github/workflows/build_android.yml` runs on every push to
   `main`/`master` or manually from the **Actions** tab.
3. When the job finishes, open the run and download the artifact
   **offline-strike-debug-apk**. Extract `OfflineStrike.apk` from the ZIP.
4. Transfer the APK to the phone and install it (allow “Install unknown apps”).

The workflow uses the `barichello/godot-ci:4.7.2` Docker image, imports the
project headlessly, installs recent Android build-tools and exports a signed
debug APK with the standard Android debug keystore.

## Build locally (optional)

Requirements: Godot 4.7 export templates, JDK 17, Android SDK with
`build-tools` and `platform-tools`, and a debug keystore.

```bash
godot --headless --import
godot --headless --export-debug "Android" build/OfflineStrike.apk
```

## Notes

- The Mobile renderer intentionally avoids SSAO, SSR, volumetric fog and SDFGI
  (unsupported or too expensive on mobile). It uses PBR, dynamic shadows, glow,
  fog and tonemapping instead.
- Bots are intentionally lightweight so mid-range phones keep a stable frame
  rate. Lower the quality preset or the render scale on older devices.
- The app targets Android 7.0+ (Vulkan) / API 24+ and is exported for
  `arm64-v8a`.
