# SpriteBranch

<p align="center">
  <a href="docs/images/spritebranch-signature.mp4">
    <img src="docs/images/spritebranch-signature.gif" alt="SpriteBranch animated node logo" width="960" />
  </a>
</p>

[![Preview v0.1.0](https://img.shields.io/badge/preview-v0.1.0-13766B)](https://github.com/rk042/spritebranch-godot/releases/tag/v0.1.0)
[![Godot 4.8](https://img.shields.io/badge/Godot-4.8-386C99)](#quick-start)
[![Code license MIT](https://img.shields.io/badge/license-MIT-526071)](addons/spritebranch/LICENSE)

**Generate 2D game art inside Godot and keep every attempt.** SpriteBranch lets you branch from a specific image, compare results, and use your favorite PNG as a native Godot texture.

**[Download addon ZIP](https://github.com/rk042/spritebranch-godot/releases/download/v0.1.0/spritebranch-addon-v0.1.0.zip)** · **[Download Sunseed Glade ZIP](https://github.com/rk042/spritebranch-godot/releases/download/v0.1.0/sunseed-glade-demo-v0.1.0.zip)** · [User guide](addons/spritebranch/README.md)

## Node-based asset workflow

SpriteBranch is a native visual workspace, not just an image generator. Create independent asset nodes, keep each attempt, branch from an exact saved source image, then apply the selected result to Godot.

```text
Source asset node
├── Saved attempt 1 → Variation A → Apply PNG / SpriteFrames
└── Saved attempt 2 → Variation B → Apply PNG / SpriteFrames
```

**Choose your provider in Settings** — OpenAI API (your own session key and API billing) or Local Codex (signed-in supported Windows CLI and eligible ChatGPT allowance). They use the same node workflow; there is no automatic paid API fallback. The images below are actual RC2 settings captures, with no API key exposed.

| OpenAI API | Local Codex |
| --- | --- |
| ![OpenAI API setup, without a key](docs/images/rc2-openai-api.png) | ![Local Codex provider and model settings](docs/images/rc2-local-codex.png) |

**RC2 candidate: v0.2.0-rc2** adds sprite-sheet generation, frame review and native SpriteFrames export, plus provider selection and compact status panels. See the [changelog](addons/spritebranch/CHANGELOG.md). The v0.1.0 download links above remain the previous public release until the new release is published.

## Quick start

1. Extract the addon ZIP into your project root. Check for `res://addons/spritebranch/plugin.cfg`.
2. Enable **SpriteBranch** in **Project → Project Settings → Plugins**.
3. Open the **SpriteBranch** tab. For v0.1.0, enter your OpenAI API key. In RC2, choose OpenAI API or Local Codex in **Settings**. Right-click the canvas and choose **New Asset**.

## Generate → Compare → Vary → Apply

1. **Generate** a reward chest. Enter “A brass reward chest”, choose a transparent background, and select **Run**.
2. **Compare** saved attempts with the picker. **Details** shows the original and refined prompts. **Retry** adds a new attempt.
3. **Vary** the chest by selecting **Create Variation** and asking for a brighter clasp. The variation stays tied to that exact PNG even if you retry the parent.
4. **Apply** copies the chosen PNG to `res://spritebranch_art/`. Use it in a scene or choose **Create Sprite2D**. The texture works with the addon disabled.

## Made with SpriteBranch

Explore a jungle clearing or fight on a rooftop. Both games use artwork generated with SpriteBranch and run offline without the addon or an API key.

**Play from source.** Import this repository’s `project.godot` in Godot 4.8 stable Standard. Press **F5** for Sunseed Glade, or open either [demo scene](demo/README.md) and press **F6**.

The **v0.1.0 demo ZIP** contains Sunseed Glade only. To play Solar Rush, use the repository source.

### [Sunseed Glade](demo/sunseed_glade/README.md)

Follow the branches from the clearing to the explorer, ferns and sunseeds. Each line connects a variation to its source image.

Weave around the rocks and collect seven sunseeds for 700 points. Godot handles movement, scoring and the burst of particles at each pickup.

Open `res://demo/sunseed_glade/jungle_clearing.tscn`. Move with **WASD** or the **arrow keys** and press **R** to restart.

### [Solar Rush](demo/solar_rush/README.md)

Play as Kairo against CPU-controlled Veska on the Sunset Heights rooftop. The fighter sheets and arena artwork were created with SpriteBranch. Godot plays the idle animations and sweeps a highlight across the title.

Godot moves Kairo through the air, checks for contact and draws the trail and impact sparks. Here a flying kick has just taken 25 HP from Veska.

[![Kairo lands a flying kick with a gold trail and sparks at the point of impact. The HUD shows Kairo at 100 HP and Veska at 75.](docs/images/solar-rush-gameplay.png)](docs/images/solar-rush-gameplay.png)

Open `res://demo/solar_rush/solar_rush.tscn` and select **PLAY**. Try **J** for a grounded kick and **K** for a flying kick.

[![Rainline, a playable cyberpunk street with neon lighting and reflections.](docs/images/rainline-gameplay.png)](docs/images/rainline-gameplay.png)

## Compatibility, costs and privacy

- **Compatibility** — Tested on Windows x86_64 with Godot 4.8 stable Standard and the Compatibility renderer. Other configurations are unverified.
- **API costs** — SpriteBranch is free. The OpenAI API requires internet access, your own key, model access and API billing. **Run** and **Retry** can incur charges for prompt refinement and generation. RC2 Local Codex instead uses eligible ChatGPT plan allowance; check the provider settings and published limitations.
- **What OpenAI receives** — Generation sends your prompt and image settings. Variations also send the selected source PNG. Only use content you can share. [API and privacy details](https://github.com/rk042/spritebranch-godot/blob/main/addons/spritebranch/README.md#api-costs-transmitted-data-and-limits)
- **Local storage** — SpriteBranch saves prompts, settings and images in `.spritebranch/`. Keep this folder out of Git and exports. Manually entered API keys stay in memory for the editor session.

AI assisted with code and documentation. Both games use AI-generated artwork.

[Documentation](addons/spritebranch/README.md) · [Changelog](https://github.com/rk042/spritebranch-godot/blob/main/addons/spritebranch/CHANGELOG.md) · [MIT license for code](addons/spritebranch/LICENSE) · [Report an issue](https://github.com/rk042/spritebranch-godot/issues)
