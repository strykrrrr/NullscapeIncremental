---
name: roblox-ui
description: Build and polish Roblox UI for this game from a spec — panels, buttons, HUD, shops, menus, popups, icons — with a consistent professional "depth stack" look and automated layout checks. Use this whenever creating or changing any ScreenGui, HUD element, menu, shop, popup, icon, or button, or when the user says the UI looks flat, amateur, overlapping, or broken on mobile.
---

# Roblox UI

Read `docs/style-guide.md` (UI and icon style section) first. UI is built from a spec, never ad-hoc.

## Workflow
1. **Spec first.** Write a short spec per screen: purpose, elements, hierarchy (what's biggest), sizes as scale + min/max, colours by palette name, states (normal/hover/pressed/disabled), and what data it reads from `ClientState`.
2. **Build from shared components.** All panels and buttons come from one component module (e.g. `src/client/UI/Components.luau`): `Panel`, `Button`, `IconButton`, `CurrencyLabel`, `Card`, `ProgressBar`, `Popup`. Never hand-build a one-off button. If a component is missing, add it to the module.
3. **Verify** with the layout checks below and `roblox-visual-verify` (`ui_full`).

## The depth stack (every panel and button)
This is most of the difference between flat AI UI and professional UI:
- **Shadow:** a copy of the shape offset ~4 px down, darker and shifted slightly blue, ~40% transparency.
- **Face gradient:** `UIGradient` top-to-bottom, ~8–12% lighter at the top.
- **Top lift:** a thin lighter strip or inner highlight along the top edge.
- **Outline:** `UIStroke` with **the same thickness everywhere in the game** (pick one value, store it in `VisualStyle`). Mixed outline thickness is the biggest tell of amateur or AI UI.
- `UICorner` radius from `VisualStyle` (panels 12, buttons 10).
- Press feedback: scale to 0.94 and back over ~0.1 s.

## Layout checks (run at 4 screen sizes: small phone 667×375, large phone 932×430, tablet 1024×768, desktop 1920×1080)
- Nothing inside `GuiService:GetGuiInset()` top bar area or under the Roblox menu buttons.
- No two visible elements overlap unless one is intentionally layered (popup over HUD).
- Touch targets ≥ 44×44 px on phone sizes.
- Centred elements centred within 1.5 px.
- Text never below 14 px rendered; use `TextScaled` with `UITextSizeConstraint`.
- No stray frames drawing boxes around buttons (a frequent AI mistake).
- One popup at a time; offers queue.
Implement these as a Studio-only checker that walks visible GuiObjects and reports violations, then fix all of them.

## Icons
- Never use emojis or random Roblox decals as icons.
- Generate icons with an image-generation API (if configured) from a fixed prompt template that encodes the style guide: rounded-square badge, two-tone bold symbol, rim in the category colour, light from top left, transparent background, readable at 32 px.
- Upload with Roblox Open Cloud using the API key from an environment variable (never print or commit it). Store returned asset ids in one `Icons` config module.
- If no image pipeline is configured, build icons as layered ImageLabels/Frames from simple shapes rather than emojis, and tell the user the pipeline is missing.

## Lessons (append here when something goes wrong, with the reason)
- (empty)
