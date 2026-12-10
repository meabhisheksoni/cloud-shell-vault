---
name: rn-anatomy
description: Isometric mechanical explainers, exploded hardware diagrams, cross-sections, dials, and interactive technical figures for React Native (Expo 57+ / RN 0.86+ / Reanimated 4). Combines pure-TS isometric projection and tonal ramp shading (Tier 1 react-native-svg + Reanimated 4 for <=30 rigid parts with +0 MB APK cost) with @shopify/react-native-skia (Tier 2 single-Canvas SkPicture, Skia.PathBuilder, SkSL isometric shaders, hit-testing, and CanvasKit pixel goldens for 40-150+ parts). Completely separate from rn-3d-motion-architect and web-craft. Do NOT use for web DOM/Three.js sites or general card deck choreography.
---

# RN Anatomy: Isometric Mechanical Explainers & Skia Technical Figures

Build tactile, interactive engineering illustrations on React Native that let the user touch, explode, probe, and read a working machine natively on Android and iOS at 60 to 120 FPS.

Read `references/craft-and-metaphors.md` first before designing any diagram, then pick the rendering tier matching your part count and APK constraints.

## Architecture Tiers: Choose One Up Front

| Tier | Runtime Stack | Best For | APK Overhead | Core Constraint |
|---|---|---|---|---|
| **Tier 1: Rigid Kit** (`<= 30` animated layers) | `react-native-svg` + `react-native-reanimated` 4 + `react-native-gesture-handler` + `kit/` | Exploded switches, clutches, locks, gauges, pistons, schematic boxes | `+0 MB` (runs directly on existing Expo SVG + Reanimated stacks) | Animate transforms/matrices on `<Animated.View collapsable={false}>`, never per-frame SVG `d` strings |
| **Tier 2: Dense Skia Engine** (`40 to 150+` parts) | `@shopify/react-native-skia` (>= 2.14.x) `SkPicture` + `Skia.PathBuilder` + `kit/skia-iso.ts` + `Atlas` | Complex engines, manifolds, morphing hoses/coils, glow effects, >40 instanced bolts | Native Skia binary (~3-5 MB Android ABI slice) | Single `draw(canvas, frame)` `'worklet'` zero-alloc loop; explicit `isOpaque={false}` if translucent |

Never mix browser DOM (`document`, `window`, `requestAnimationFrame`), `react-native-webview` wrappers, or `react-native-filament` with Reanimated 4 worklets here.

## Bundled Drop-In Kit (`kit/`)

All six modules are clean React Native TypeScript with zero `uniwind` or `panelui-native` dependencies:

1. [kit/iso.ts](kit/iso.ts): Pure-TS orthographic isometric projection (`camera`, `fitView`, `aspectOf`, `box`, `cylinder`, `prism`, `sphere`, `coil`, `ticks`, `ringFront`, `silhouette`, `halo`, `planeMatrix`, `projector`, `lightOf`). Runs identically in UI worklets, Metro, and Node audits.
2. [kit/tones.ts](kit/tones.ts): Deterministic material palette lighting helper (`Palette`, `mix`, `luminance`, `isDark`, `shade`, `strokes`) computing calibrated top/side/front face shades and crease contrast.
3. [kit/draw.tsx](kit/draw.tsx): Hardened Tier 1 SVG renderer (`IsoStage`, `Layer`, `Solid`, `Stroke`, `Fill`, `Halo`, `Dots`, `OnPlane`, `FigureCanvas`, `DEFAULT_LIGHT_PALETTE`, `DEFAULT_DARK_PALETTE`, `useDefaultPalette`) with `useColorScheme()` theming and Android `collapsable={false}` protection on every `<Animated.View>`.
4. [kit/live.ts](kit/live.ts): Reanimated 4 + Worklets animation & haptics bridge (`IDENTITY`, `compose`, `invert`, `rotateInPlane`, `stretchInPlane`, `matrixStyle`, `slideStyle`, `follow`, `springStep`, `useFigureClock`, `useStillness`, `useReadout`, `tick`, `knock`, `useDetents`, `projectWith`). Uses `.get()` reads, explicit `'worklet';` directives, and `scheduleOnRN` from `'react-native-worklets'`.
5. [kit/figure.tsx](kit/figure.tsx): Pure React Native `ApparatusFrame` container card with title, subtitle, `tabular-nums` live readout, interactive pill toggles, and caption slot using `StyleSheet` only.
6. [kit/skia-iso.ts](kit/skia-iso.ts): Tier 2 Skia shader helper (`SkiaIsoUniforms`, `skslCameraUniforms`, `SKSL_ISO_PRELUDE`) porting 3D orthographic projection and procedural grain (`noise2`, `fbm2`) to SkSL `RuntimeEffect` uniforms.

## Reference Routing Table (Read On Demand)

| Problem Domain | Reference Document | When to Read |
|---|---|---|
| Visual craft, lighting planes, exploded metaphors, readout discipline | [references/craft-and-metaphors.md](references/craft-and-metaphors.md) | Always before designing geometry or palette tones |
| Reanimated 4 worklets, Pan/Pinch hit-testing, detents, reduced motion | [references/worklets-gestures-haptics.md](references/worklets-gestures-haptics.md) | Whenever wiring sliders, rotatable knobs, drag-to-explode, or haptic feedback |
| `SkPicture` zero-alloc draws, `Skia.PathBuilder`, Android `isOpaque={false}`, SkSL | [references/skia-picture-and-shaders.md](references/skia-picture-and-shaders.md) | Any Tier 2 scene (`>30` parts, path morphing, glow shaders, custom TTF fonts) |
| Custom lathes, swept curved hoses/tubes, `<Atlas>`, clearance checks | [references/geometry-lathe-tubes-audit.md](references/geometry-lathe-tubes-audit.md) | Turned nozzles, curved pipes/wiring harnesses, repeating rivet arrays |
| Static hygiene script, Jest CanvasKit `0.1%` goldens, ADB capture, a11y | [references/verification-and-goldens.md](references/verification-and-goldens.md) | Before finishing any component or shipping to Android hardware |

## Non-Negotiable Execution Workflow

1. **Model the mechanism and palette first.** Choose Tier 1 (`kit/draw.tsx`) or Tier 2 (`Skia` `usePicture`) based on animated layer count. Define your numeric state model (`explode`, `angle`, `pressure`) and `Palette` before writing JSX.
2. **Enforce Reanimated 4 & Skia 2.14+ rules strictly:**
   - Use `scheduleOnRN` from `'react-native-worklets'`, never deprecated `runOnJS`.
   - Read shared values with `.get()` inside worklets and derived values.
   - Use `Skia.PathBuilder.Make()`, never `Skia.Path.Make()`.
   - Use `frame.timestamp` + start sentinel inside `useFrameCallback` (`timeSinceFirstFrame` resets across pauses on Reanimated 4.5+).
   - Use `<Canvas onSize={canvasSize}>`, never `<Canvas onLayout>`.
   - Set explicit `isOpaque={false}` on any translucent or `borderRadius`-clipped Skia `<Canvas>` on Android.
   - Import `interpolateColors` from `@shopify/react-native-skia` for Skia color blends.
   - Set `accessible={true}` explicitly (RN 0.86+ defaults `accessible` to `false`), plus `accessibilityRole`, `accessibilityLabel`, `accessibilityValue={{ text }}`, and `accessibilityActions`.
3. **Verify before reporting done:**
   - Run the skill hygiene audit against your target RN app directory:
     ```sh
     node "$HOME/.gemini/config/skills/rn-anatomy/scripts/audit-rn-anatomy.mjs" --target "<app-root>"
     ```
   - Run `npx tsc --noEmit` in the app root to verify strict React Native + Reanimated + Skia typing.
   - Visually inspect dark mode, light mode, reduced motion, and mid-explosion states on emulator or physical Android device (check corner clipping, painter depth order, and `>= 44 pt` hit targets).
