# Solar Rush

Play as Kairo against CPU-controlled Veska in a silent, single-round fight on the Sunset Heights rooftop.

Open `res://demo/solar_rush/solar_rush.tscn` in Godot 4.8 stable Standard (Compatibility renderer). Press **F6** and select **PLAY**.

| Keys | Action |
| --- | --- |
| A / D | Walk left / right |
| W | Jump |
| S | Dodge |
| J | Normal kick |
| K | Flying kick |

Each fighter starts with 100 HP. A normal kick deals 10 damage and a flying kick deals 25. When either fighter reaches zero, the knockout animation plays and the result appears. The game returns home automatically. Select **PLAY** for a fresh match.

## Artwork and code

The fighter sheets and arena in `art/` are AI-generated artwork created with OpenAI through SpriteBranch. Native Godot SpriteFrames and AnimatedSprite2D play the animations. GDScript controls movement, combat and the CPU. Godot particles and shaders provide impact and title effects.

The game runs offline without the addon, an API key or generation history.

[MIT License for code](../../addons/spritebranch/LICENSE) · Copyright 2026 rk042. The code license does not assert rights in generated images beyond those held by the publisher.
