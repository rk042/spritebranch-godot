# SpriteBranch

[![Preview v0.1.0](https://img.shields.io/badge/preview-v0.1.0-13766B)](https://github.com/rk042/spritebranch-godot/releases/tag/v0.1.0)
[![Godot 4.8](https://img.shields.io/badge/Godot-4.8-386C99)](#quick-start)
[![Code license MIT](https://img.shields.io/badge/license-MIT-526071)](addons/spritebranch/LICENSE)

**Generate 2D game art inside Godot and keep every attempt.** SpriteBranch lets you branch from a specific image, compare results, and use your favorite PNG as a native Godot texture.

**[Download addon ZIP](https://github.com/rk042/spritebranch-godot/releases/download/v0.1.0/spritebranch-addon-v0.1.0.zip)** · **[Download Sunseed Glade ZIP](https://github.com/rk042/spritebranch-godot/releases/download/v0.1.0/sunseed-glade-demo-v0.1.0.zip)** · [User guide](addons/spritebranch/README.md)

<picture>
  <source media="(max-width: 640px)" srcset="docs/images/thumbnail-shot.png">
  <img src="docs/images/workspace-shot.png" alt="SpriteBranch in Godot with a reward chest, a linked variation for darker brass, and a jungle clearing.">
</picture>

## Quick start

1. Extract the addon ZIP into your project root. Check for `res://addons/spritebranch/plugin.cfg`.
2. Enable **SpriteBranch** in **Project → Project Settings → Plugins**.
3. Open the **SpriteBranch** tab. Enter your OpenAI API key and press **Enter**. Right-click the canvas and choose **New Asset**.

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

[![SpriteBranch workspace showing the jungle clearing and its linked variations.](docs/images/sunseed-glade-workspace.png)](docs/images/sunseed-glade-workspace.png)

Weave around the rocks and collect seven sunseeds for 700 points. Godot handles movement, scoring and the burst of particles at each pickup.

[![Sunseed Glade at the start of a round, with seven glowing seeds scattered across the clearing.](docs/images/sunseed-glade-start.png)](docs/images/sunseed-glade-start.png)

Open `res://demo/sunseed_glade/jungle_clearing.tscn`. Move with **WASD** or the **arrow keys** and press **R** to restart.

### [Solar Rush](demo/solar_rush/README.md)

Play as Kairo against CPU-controlled Veska on the Sunset Heights rooftop. The fighter sheets and arena artwork were created with SpriteBranch. Godot plays the idle animations and sweeps a highlight across the title.

[![Solar Rush title screen with Kairo and Veska facing each other across the PLAY button on the Sunset Heights rooftop.](docs/images/solar-rush-home.png)](docs/images/solar-rush-home.png)

Godot moves Kairo through the air, checks for contact and draws the trail and impact sparks. Here a flying kick has just taken 25 HP from Veska.

[![Kairo lands a flying kick with a gold trail and sparks at the point of impact. The HUD shows Kairo at 100 HP and Veska at 75.](docs/images/solar-rush-gameplay.png)](docs/images/solar-rush-gameplay.png)

Open `res://demo/solar_rush/solar_rush.tscn` and select **PLAY**. Try **J** for a grounded kick and **K** for a flying kick.

## Compatibility, costs and privacy

- **Compatibility** — Tested on Windows x86_64 with Godot 4.8 stable Standard and the Compatibility renderer. Other configurations are unverified.
- **API costs** — SpriteBranch is free. Generating artwork requires an internet connection, your own OpenAI API key, model access and API billing. **Run** and **Retry** can incur charges for both prompt refinement and image generation.
- **What OpenAI receives** — Generation sends your prompt and image settings. Variations also send the selected source PNG. Only use content you can share. [API and privacy details](https://github.com/rk042/spritebranch-godot/blob/main/addons/spritebranch/README.md#api-costs-transmitted-data-and-limits)
- **Local storage** — SpriteBranch saves prompts, settings and images in `.spritebranch/`. Keep this folder out of Git and exports. Manually entered API keys stay in memory for the editor session.

AI assisted with code and documentation. Both games use AI-generated artwork.

[Documentation](addons/spritebranch/README.md) · [Changelog](https://github.com/rk042/spritebranch-godot/blob/main/addons/spritebranch/CHANGELOG.md) · [MIT license for code](addons/spritebranch/LICENSE) · [Report an issue](https://github.com/rk042/spritebranch-godot/issues)
