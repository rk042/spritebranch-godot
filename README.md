# SpriteBranch

[![Preview v0.1.0](https://img.shields.io/badge/preview-v0.1.0-13766B)](https://github.com/rk042/spritebranch-godot/releases/tag/v0.1.0)
[![Godot 4.8](https://img.shields.io/badge/Godot-4.8-386C99)](#quick-start)
[![Code license MIT](https://img.shields.io/badge/license-MIT-526071)](LICENSE)

**Generate 2D game art inside Godot and keep every attempt.** SpriteBranch lets you branch from a specific image, compare results, and use your favorite PNG as a native Godot texture.

**[Download addon ZIP](https://github.com/rk042/spritebranch-godot/releases/download/v0.1.0/spritebranch-addon-v0.1.0.zip)** · **[Download offline demo ZIP](https://github.com/rk042/spritebranch-godot/releases/download/v0.1.0/sunseed-glade-demo-v0.1.0.zip)** · [User guide](addons/spritebranch/README.md)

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

## Sunseed Glade

**From the workspace to the game.** Follow the branches from the jungle clearing to the explorer, sunseed, fern and rock. Each line connects a variation to its source image. [View full size](docs/images/sunseed-glade-workspace.png)

![Sunseed Glade in SpriteBranch at 23% zoom, with the clearing linked to character, collectible, scenery and interface art.](docs/images/sunseed-glade-workspace.png)

Collect seven sunseeds for 700 points. This [standalone demo](demo/README.md) runs offline without SpriteBranch or an API key.

[![Sunseed Glade at the start of a round, with seven glowing seeds scattered across a jungle clearing.](docs/images/sunseed-glade-start.png)](demo/README.md)

Extract the demo ZIP, import `project.godot`, and press **F5**. Move with **WASD** or the **arrow keys**. Press **R** to restart.

## Compatibility, costs and privacy

- **Tested on** Godot 4.8 stable Standard, Windows x86_64, Compatibility renderer. Other configurations are unverified.
- **Generation** requires internet access, your own OpenAI API key, model access and API billing. The addon is free. **Run** and **Retry** can incur charges for both prompt refinement and image generation.
- **Data sent to OpenAI** includes prompts and image settings. Variations also send the source PNG. Only use content you can share. [API and privacy details](addons/spritebranch/README.md#api-costs-transmitted-data-and-limits)
- **Local data** includes prompts, settings and images in `.spritebranch/`. Exclude this folder from Git and exports. Manually entered keys stay in memory for the editor session.

AI assisted with code and documentation. Sunseed Glade uses AI-generated artwork.

[Documentation](addons/spritebranch/README.md) · [Changelog](addons/spritebranch/CHANGELOG.md) · [MIT license for code](LICENSE) · [Report an issue](https://github.com/rk042/spritebranch-godot/issues)

Remove keys, private prompts, artwork and local paths from reports.
