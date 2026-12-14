# SpriteBranch v0.1.0

Draft 2D images in Godot, compare earlier results, and create variations tied to the exact saved source image. Each asset node has its own prompt, settings, preview, and attempt history.

## Install

1. Extract the ZIP into the root of a Godot project so that the plugin descriptor is at `res://addons/spritebranch/plugin.cfg`. When installing from the Godot Asset Store, select the addon folder and its contents.
2. In Godot, open **Project → Project Settings → Plugins** and enable **SpriteBranch**.
3. Open the **SpriteBranch** editor tab. Right-click the canvas and choose **New Asset**. Drag a node by its title, middle-drag to pan, and scroll to zoom.

This functional preview was mechanically checked on Godot 4.8 stable Standard for Windows x86_64 with the Compatibility renderer. Other versions, platforms, and renderers are unverified.

## Connect to OpenAI

Enter your own key in **OpenAI API key** and press Enter. **Check Connection** checks that the active key can look up the two models. Model lookup alone does not verify endpoint access or billing. SpriteBranch uses the manually entered key for the editor session. If you launch Godot with `OPENAI_API_KEY` set, it can use that value as a fallback.

**Clear Session Key** clears the manually entered key. To clear an inherited key, remove the environment variable from Godot's launch environment and restart Godot. The addon keeps the manually entered key in process memory and does not save it to project files. Keep keys out of source files, logs, screenshots, and support reports.

## Generate, compare, and branch

1. Enter a **Prompt** and optionally an **Asset name**. Choose the background, size, and quality. The default image size is 1024 × 1024 at low quality. The shared style preset is **Stylized 2D jungle adventure**. Explicit prompt instructions take precedence during refinement.
2. Select **Run**. On success, select the saved result and open **Details** to see the original and refined prompts, settings, and stored PNG path. Check actual size, transparency, and readability at the intended game scale.
3. Use **Retry** to append another attempt with the node's current settings. Use the attempt picker to compare results. Earlier PNGs remain available.
4. Select a completed attempt and click **Create Variation**. The child stays tied to that source even if you retry the parent, select a different parent image, or reopen the project. If the original image is missing or changed, restore it to the stored path and click **Refresh Images**.

## Use and keep your art

Click **Apply** on a completed attempt to copy its PNG into `res://spritebranch_art/`. Select **Reveal in FileSystem** to find the imported file and assign it to a native texture property such as **TextureRect → Texture**. With a compatible 2D scene open, **Create Sprite2D** adds a sprite that supports editor Undo and Redo. Save the scene and keep the PNGs it references.

SpriteBranch autosaves graph layout, prompts, settings, attempt records, and original PNGs in the project-local `.spritebranch/` folder. Back up that folder to keep your workspace. Exclude it from source distributions and exports, and use one editor instance per workspace. The applied textures remain ordinary project assets and work with the addon disabled.

## API costs, transmitted data, and limits

The addon is free. **Run** and **Retry** send the current original prompt to OpenAI's Responses API for refinement with `gpt-6-luna`. The refined prompt and image settings go to the Images API with `gpt-image-2.6-flare`. For variations, the edit request also includes the exact stored source PNG. Requests go directly to `api.openai.com` and may incur charges to your OpenAI account. Use only prompts and source images you are entitled to share with OpenAI. Review [API pricing](https://developers.openai.com/api/docs/pricing), [API data controls](https://developers.openai.com/api/docs/guides/your-data), and [key safety guidance](https://help.openai.com/en/articles/5112595-best-practices-for-api-key-safety).

Generation requires internet and supported model access. SpriteBranch handles one run at a time and requests one PNG per run. It does not retry paid requests automatically. If a request times out or you close the workspace mid-run, check your OpenAI usage before retrying. v0.1.0 supports OpenAI only and does not generate animations.

## Uninstall

Disable **SpriteBranch** in **Project → Project Settings → Plugins**, then remove `addons/spritebranch/`. Keep `spritebranch_art/` and any other applied PNGs referenced by your scenes. Keep or back up `.spritebranch/` if you want to restore the workspace later.

## License and disclosure

SpriteBranch code is distributed under the [MIT License](LICENSE), copyright 2026 rk042. AI assisted the code and documentation. The separate Sunseed Glade demo uses AI-generated artwork, with some images cropped, resized, or cleaned for in-game use.
