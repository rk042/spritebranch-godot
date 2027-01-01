# SpriteBranch 0.2.0 RC2 · Local candidate

SpriteBranch provides a native asset workspace for drafting 2D game art with the OpenAI API or Local Codex in Godot 4.8 stable Standard. Each asset node has a multiline prompt, background setting, Run action, image preview, status and attempt picker.

## Install and open

1. Copy `addons/spritebranch/` to the `addons/` folder of a Godot 4.8 project. You can also open this repository's `project.godot` directly.
2. In Godot, open **Project → Project Settings → Plugins** and enable **SpriteBranch**.
3. Select the **SpriteBranch** main-screen tab. Right-click the canvas and choose **New Asset**. Drag the node by its title, middle-drag the canvas to pan, and use the mouse wheel or zoom buttons to zoom.

To uninstall, disable SpriteBranch in **Plugins**, then remove `addons/spritebranch/`.

## Toolbar and generation

**Settings** chooses the active provider. Check the provider in the toolbar before Run or Retry. **Connection**, **Generation** and the save indicator open individual status panels. Click again, click outside or press Escape to dismiss. **Save** writes the workspace immediately. **Refresh** checks saved images. Enable **Reduce motion** in Settings to stop status pulses.

Right-click the canvas and choose **New Asset**. The **Generation** tab holds the prompt, output settings and Run. **Node** holds the optional asset name, source and imported texture actions. Pan or zoom out for large nodes.

## Local Codex on Windows

Choose **Settings → Local Codex**. Sign in to the installed desktop CLI with ChatGPT outside Godot. Use **Refresh Codex** after signing in. Select an available agent model and its reasoning effort. These select the agent that requests the artwork. Image generation uses the built-in tool. A visible model does not guarantee image access.

This candidate expects the Windows desktop CLI at `%LOCALAPPDATA%/Programs/OpenAI/Codex/bin/codex.exe`. It uses the [local app server](https://developers.openai.com/codex/app-server/) and an ephemeral, read-only thread. It sends the art prompt and any fixed reference to Codex. Generation uses [plan allowance](https://developers.openai.com/codex/pricing/) and can consume more than a text request. Only supported personal plans with reported included allowance, no extra credits and at most 90% used in reported windows pass the candidate check. This snapshot cannot reserve allowance. Do not run if billing is uncertain.

Size, quality and background are prompt requests for Codex. Only inline PNG results are accepted. File-only responses, unsupported models or unavailable access stop the run. No automatic API fallback or retry. Use **Generation → Stop locally** to request cancellation. Check usage before trying again. Selecting Local Codex on reopening rechecks access without generating.

## Sprite sheets

Choose **Sprite Sheet**, then an animation and frame count. The suggested grid can be edited. Use a count from 2 to 128, enough cells and equal integer frame dimensions. Unused cells come last. Set facing, loop and background. Create a variation from a saved attempt for a fixed reference. A retry captures the current settings. Each attempt keeps its own layout, prompts and provider.

## Export sizes and sheet recovery

**Request** sets the provider size. Only 1024 × 1024, 1536 × 1024 and 1024 × 1536 go into provider settings. Codex can return other dimensions. Export settings affect only the selected saved attempt’s preview and output copy. Changing them never sends another generation request. Reopening starts from the original.

- **Apply original PNG** keeps the original bytes. Use **Export resized PNG…** on a single image or **Review sheet / Apply SpriteFrames** on a sheet for separate output.
- **Pad cells** is available for uneven grids. It splits the source at rounded proportional boundaries and adds transparent pixels to equalize cell sizes without resampling. A 1254 × 1254 image in two columns and four rows becomes 1254 × 1256 with 627 × 314 frames. This preserves pixels but cannot detect misplaced artwork.
- **Fit · nearest** preserves hard pixel edges. **Fit · smooth** uses Lanczos filtering. Both resize cells independently and center them with transparent margins to preserve aspect ratio. Select the requested size, a preset, custom output or custom per-frame dimensions. Presets describe the whole export. The maximum is 4096 px per axis and 8,388,608 pixels total. The final output must divide evenly across the grid.
- Check alignment, clipping and frame order using **Grid**. Confirm the displayed geometry for changed sheets before playback or export. Use Previous, Play, Next, FPS and Loop. If a pose crosses a boundary, stop and review the source artwork. No automatic pose correction is performed.
- **Export PNG copy** saves the corrected pixels under `res://spritebranch_art/exports/`. **Apply SpriteFrames** imports the selected PNG and saves a new native resource. If import is pending, press it again when import finishes. Assign the .tres to **AnimatedSprite2D → Sprite Frames**. Keep its PNG. Identical derived PNGs are reused after hash verification. Repeated SpriteFrames exports get distinct filenames. Source attempts and reference links remain unchanged.

## Connect to the OpenAI API

1. Choose **Settings → OpenAI API**. Enter your own API key in the masked **OpenAI API key** field. Press Enter to set it for the session, or select **Check Connection** to set it and check access. The field clears after accepting the key and the source label shows **session key**.
2. **Check Connection** looks up `gpt-6-luna` and `gpt-image-2.6-flare` using your active credential. A lookup confirms that OpenAI returned the model record. Verify endpoint permissions and billing separately before a paid trial.
3. **Clear Session Key** removes the manual key. If Godot inherited `OPENAI_API_KEY` when it launched, the source label shows that the environment fallback is still active. To remove that fallback, remove it from the launch environment and restart Godot. Entering a manual key takes precedence.

SpriteBranch keeps a manual key in editor process memory until you clear it, disable the plugin, or close the editor. The addon does not write credentials to files or settings. Masking hides the key on screen. Anyone with access to editor process memory or the parent process environment may still be able to read it. The addon cannot clear the operating system clipboard if you pasted a key.

Requests go to `https://api.openai.com`. Run sends your original prompt to `gpt-6-luna` for review, then sends the refined prompt to `gpt-image-2.6-flare` through Images Generate or Images Edit. A variation run uploads the fixed source PNG to Images Edit. Both operations may incur [OpenAI API charges](https://developers.openai.com/api/docs/pricing) under your account. Review OpenAI's [API data controls](https://developers.openai.com/api/docs/guides/your-data) before using private materials.

The connection check starts only when you select **Check Connection**. The service allows one request at a time, validates TLS, and blocks redirects. It reports missing or rejected credentials, unavailable models, quota or rate limits, and connection failures. Requests time out and require a manual retry. If a paid response is lost, check your OpenAI usage before retrying because the request may have completed.

## Generate an API draft

1. Enter a **Prompt** and optionally an **Asset name**. The name is a local label saved with the node. The prompt describes the image sent to OpenAI.
2. Choose the background, pixel dimensions, and rendering quality. Both new nodes and older records without these fields default to 1024 × 1024 and **Low quality**. The existing background choice is preserved.
3. Select **Run**. If the key field contains text, Run accepts it as the session key before checking credentials. One successful run makes one short review request and one non-streaming request for a PNG. Prompt review preserves explicit instructions and uses stylized 2D jungle adventure art where it fits.
4. At **Completed**, select an attempt and open **Details** to compare the original and refined prompts and see the PNG path and request settings. PNG bytes remain as supplied by OpenAI. Single-image API mismatches fail with a message. Sheet and Codex mismatches retain the returned PNG for review.

| Artwork | Starting settings |
| --- | --- |
| Environment | 1536 × 1024, Opaque, Low for composition drafts. Try Medium when the chosen layout needs more detail. |
| Character | 1024 × 1536, Transparent, Low. Try Medium if facial or clothing details matter at display size. |
| Collectible | 1024 × 1024, Transparent, Low. Judge the silhouette at gameplay size. |
| UI art | 1024 × 1024, Transparent, Low for icons. Use 1536 × 1024 for wide button faces and leave room for a crop. |

Low, Medium, and High are explicit rendering-quality choices. Higher quality can increase cost and latency. The three size presets determine both dimensions and aspect. Describe framing and composition in the prompt. Exact in-game dimensions are prepared separately from the generated PNG. [OpenAI image prompting guide](https://developers.openai.com/api/docs/guides/image-prompting)

Run and connection checks share the OpenAI service. Closing the workspace stops an active request locally. OpenAI may still complete and charge for a request it received. Any subsequent run requires a fresh click.

## Retry and create variations

- **Retry** uses the node’s current prompt, background, size, and quality. It appends an attempt with its own settings and preserves prior PNGs. Select any attempt in the picker and open **Details** for its prompts, settings and outcome.
- Select a completed attempt and click **Create Variation**. The new node displays its fixed source, starts with that attempt’s available image settings, and has its own prompt and attempt history. Change the new node’s output settings before running if needed. Changing the parent’s selected attempt has no effect on the source of an existing variation. You can branch from a historical result or from a variation’s result.
- If a PNG is missing, unreadable or changed, see **Details** for the stored path. Restore the original file to that path, then click **Refresh**. SpriteBranch verifies the stored fingerprint before previewing or using the file as a source. A missing or changed source stops a variation before a request is made.

## Workspace storage

The project’s private `.spritebranch/` directory holds all workspace history. Keep it out of version control, addon packages and game distributions.

- `workspace.json` uses schema version 1. It holds node IDs, positions, draft prompts, the shared style preset, generation settings, attempt IDs and metadata, selected attempts, and the canvas pan and zoom. Source node and attempt IDs also restore the graph connections.
- `attempts/<attempt-id>/<attempt-id>.png` holds the original bytes from each successful image response. The JSON stores the project-relative path and SHA-256 for that PNG.
- Changes autosave. Disabling the plugin or closing the editor flushes the latest changes. Opening the workspace restores saved state. An interrupted attempt stays in history with its last saved information and requires a manual run.
- A save stages `workspace.json.tmp` and retains the previous readable workspace as `workspace.json.bak`. When the primary is absent and the backup is readable, SpriteBranch restores the backup. If the primary is unreadable or the schema is unsupported, SpriteBranch blocks workspace saves and runs. Keep copies of the files, restore a known valid JSON to `workspace.json`, and reopen the editor.

Use one editor instance per workspace. SB-04 stored PNGs without persistent attempt records. Existing PNGs without metadata remain on disk and do not appear as attempts.

### Remove and recover nodes

Select one asset on the canvas and press **Delete**. Empty nodes are removed directly. Confirm removal for a node with a prompt or attempt history. For a node with unsaved changes, **Save & Remove** keeps the current node record, **Remove Without Saving** keeps the last saved node record plus metadata for any newly written PNGs, and **Cancel** leaves the node on the canvas. Removal waits for generation to finish and requires a successful workspace save. Delete in a text field edits the text.

Removing an asset leaves its PNGs and any applied project copies on disk. A surviving variation can still read a removed parent's pinned attempt. To recover a removed node, close Godot, back up `.spritebranch/`, and remove the `"removed": true` field from that node's record in `workspace.json`, keeping the JSON valid. Reopen Godot to restore the node with the same ID, attempts, and source links.

## Use accepted artwork

1. Select a completed attempt. Check the saved PNG’s actual pixel dimensions and transparency against the requested settings shown below the preview.
2. Click **Apply original PNG**. SpriteBranch copies the original PNG bytes into `res://spritebranch_art/` and waits for Godot to import the file. A name like **Mossy Rock** produces `mossy-rock-attempt-01-<attempt-id>.png`. Filenames use lowercase ASCII letters, digits, and hyphens. Unusable or blank names use `asset` for new copies. The attempt ID suffix distinguishes duplicate names and lets Apply reuse the original named copy after a node rename.
3. In **Node**, use **Reveal in FileSystem** to select the imported PNG. Assign that texture to a native property such as **TextureRect → Texture** or **TextureButton → Textures → Normal**.
4. With a compatible 2D scene open, click **Create Sprite2D** to add a sprite at the scene root’s local origin. Save the scene to keep it. Undo removes the sprite and Redo restores it with the same texture. The PNG remains in the project.

Keep the applied PNGs with the scenes that use them. Those scenes use ordinary Godot textures and work with SpriteBranch disabled. The private attempt history stays under `.spritebranch/`.

To give a previously applied ID-only texture a named copy, enter an **Asset name**, select the existing attempt, and click **Apply original PNG**. **Reveal in FileSystem** will point to the named copy once imported. The old PNG stays at its original path for existing scenes. This uses the stored attempt locally and needs no OpenAI request.
