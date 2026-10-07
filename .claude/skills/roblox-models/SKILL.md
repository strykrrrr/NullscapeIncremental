---
name: roblox-models
description: Design and build 3D models and props for this game (tiles, pillars, gifts, beacon, bounce pads, mines, rails, spires, altars, 3D enemies) in the game's art style, built by code from parts or imported as meshes. Use this whenever creating or improving any model, prop or placeholder, or when the user says something looks like a placeholder, Toolbox model, or default Roblox part.
---

# Models

Read `docs/style-guide.md` first (palette, shapes, materials, scale chart, budgets). Every asset must look like it belongs to one game.

## Workflow (in this order, never skip)
1. **Brief** (3–6 lines): purpose, primary shape, size from the scale chart, palette roles (base / secondary / focal), ≤3 materials, the one focal point, part/triangle budget, collision.
2. **Silhouette** first: block out the primary shape only. Check it as a solid black shape. If it doesn't read, change the shape before adding anything.
3. **Proportions**: compare to a 5-stud character at `player_height`.
4. **Major forms**, then **secondary forms** (≈25% of the visual), then **materials** from the approved list, then **small details** only near the focal point.
5. **Verify** at close, gameplay (30–60 studs) and icon distance via `roblox-visual-verify`.
6. **Optimise**: within budget, decoration non-collidable, `CastShadow` off on small props.

## Building in this style
- The look is chunky and soft-edged: bevelled slabs, rounded gifts. Plain rectangular Parts read as placeholders.
- Bevels from parts: build a slab as a core block plus edge wedges/strips at 45°, or use a single MeshPart with built-in bevels when a mesh pipeline exists. Keep each tile piece ≤ 6 parts.
- Lighter edge trim (Stone Light) on top edges, darker sides (Stone Shadow) — value contrast replaces outlines.
- Rounded shapes: cylinders and spheres combined, or MeshParts. Gifts: rounded cube body + ribbon bands + a chunky two-loop bow (the bow is what makes it read as a gift at 60 studs).
- Templates live in `ReplicatedStorage/Assets/<Category>`, named `Type_Variant` (`Tile_Plain`, `Gift_Golden`), parts named by role (`Body`, `Bow`, `Core`, `Hitbox`). Code clones templates; it doesn't rebuild geometry every time.
- Colours only from `VisualStyle`; materials only from the approved list.

## Optional mesh pipeline (when set up)
Claude Code can run Blender headless to build or clean meshes: model low-poly with bevels, keep ≤ 6k triangles for props, bake detail to a texture if decimating, export FBX/OBJ, upload with Roblox Open Cloud (API key from an environment variable, never printed or committed), record asset ids in config. If using an image-to-3D model, check its licence permits commercial use in your country first.

## Lessons (append here when something goes wrong, with the reason)

- Studio's `generate_material` failed twice (an internal assert, then a timeout) and created nothing. Rule: fall back to drawing the texture set in code (`tools/art/texlib.py`), uploading it with `upload_image` from a local `python -m http.server` (stop the server afterwards), and declaring the MaterialVariant in `default.project.json`.
- `MaterialService` base-material overrides (`SetBaseMaterialOverride`) are not a serializable property, so Rojo cannot declare them. Rule: name the variant in `VisualStyle.MaterialVariants` and set materials through `PartUtil.SetMaterial`.
- A MaterialVariant's colour map is multiplied by the part's Color. Rule: keep colour maps near-white and low-contrast so the palette colour still decides the look.
- Band-tinted ambient light recoloured the gifts (cream turned pink in the plum band). Rule: keep Ambient nearly neutral (saturation <= 0.12) and carry a band's hue in fog, void and sky.
