# Verification, Pixel Goldens, and Screen-Reader Accessibility

A mobile mechanical figure is not done when Metro bundles cleanly. Verify three concrete axes: type/worklet static safety, rendered pixel accuracy on Skia or Android hardware, and VoiceOver/TalkBack operability.

## 1. Static & Worklet Hygiene Audit

Run the bundled skill audit script against your app directory before launching Metro or Cloud builds:

```sh
node "$HOME/.gemini/config/skills/rn-anatomy/scripts/audit-rn-anatomy.mjs" --target "<app-root>"
```

Ensure zero violations on these Android and Reanimated 4 failure modes:
- No `runOnJS` imports from `react-native-reanimated` (use `scheduleOnRN` from `react-native-worklets`).
- No shared-value `.value` mutations inside React render bodies; read/write via `.get()` / `.set()` inside worklets and gestures cleanly.
- Worklet callbacks referenced by Reanimated or `Gesture` builders carry `'worklet';` or reside in a `'worklet';` file.
- No `<Animated.View>` wrapping `react-native-svg` without `collapsable={false}` (prevents Android view-flattening vanishing glitches).
- No `Skia.Path.Make()` (deprecated) or `useClock()` from old Skia versions; use `Skia.PathBuilder.Make()` and Reanimated `useFrameCallback` with `frame.timestamp` + start sentinel.
- No `<Canvas onLayout={...}>`; use `<Canvas onSize={canvasSize}>`.
- Translucent/rounded Skia canvases declare explicit `isOpaque={false}` (default opaque `SurfaceView` on Android renders untouched pixels solid black and ignores parent `borderRadius` clipping).
- Skia color interpolation inside draw worklets uses `interpolateColors` from `@shopify/react-native-skia`, never `interpolateColor` from `react-native-reanimated`.
- No `feGaussianBlur` SVG filter elements inside `react-native-svg` (unsupported on Android `react-native-svg`; use Skia `<Blur>` or `MaskFilter`).
- Run `npx tsc --noEmit` inside the target app so React Native, Reanimated 4, and Skia types compile strictly cleanly.

## 2. Deterministic Pixel Goldens in Jest + CanvasKit

When using Skia Tier 2 `draw(canvas, frame)` pure worklet functions (which accept plain `{ x, y, width, height }` rects and pre-built `kit` paints):

1. Keep `draw(canvas, frame)` completely pure: accept deterministic inputs (`explode`, `turn`, `palette`, `layout`, `kit`) with zero `Date.now()` or `Math.random()`.
2. Render the exact same `draw(canvas, frame)` function inside Jest using `@shopify/react-native-skia` CanvasKit (Node):
   - CanvasKit ships zero system fonts, and Skia's Jest stub mocks `useFonts`. In `test/` helpers only, load your TTF bytes once via `Skia.Typeface.MakeFreeTypeFaceFromData(Skia.Data.fromBytes(new Uint8Array(readFileSync(ttfPath))))` and pass that typeface directly to your draw kit or register it on `Skia.TypefaceFontProvider.Make()`.
   - Remember Android runtime nuance: `expo-font` config plugins embed fonts that iOS CoreText sees cleanly, while Android Skia `SkFontMgr` reads system config only. Always load bundled canvas fonts through Skia `useFonts` at runtime rather than relying on system font fallback.
3. Capture keyframes across the transition (`t = 0` rest, `t = 0.5` mid-stagger, `t = 1.0` exploded, light + dark themes) and diff RGBA buffers against checked-in PNG baselines at `<= 0.1%` pixel tolerance (`pixelmatch`). Never accept baselines blindly; inspect every generated PNG visually for clipped captions, reversed depth order, or z-fighting seams.

## 3. On-Device Android Visual & Frame Capture Checklist

Because headless desktop CanvasKit renders offscreen alpha buffers, it cannot catch Android `SurfaceView` black-corner bugs or Expo Go / Hermes UI-thread drops. Verify on a physical device or emulator via ADB:

1. **Both themes & font scale:** Inspect dark mode and light mode, plus elevated font scale (`fontSize` captions wrap cleanly without overlapping the diagram).
2. **Translucent backdrop test (Tier 2 Skia):** Confirm rounded corners (`borderRadius` + `overflow: 'hidden'`) clip cleanly against non-uniform card backgrounds on Android (`isOpaque={false}`).
3. **Slow-motion frame sheet:** Record interaction video on device (`adb shell screenrecord /sdcard/fig.mp4`), pull, and slice frames at 6 fps (`ffmpeg -i fig.mp4 -vf fps=6 sheet_%03d.png`) or tile into a contact sheet:
   - Check spring settle frames for micro-jitter (`roundTo(..., 0.5)` prevents subpixel swim).
   - Check staggered explode frames so foreground cowls pull out ahead of internal shafts.
   - Check reduced-motion mode (`useReducedMotion()`): states jump cleanly to rest poses with zero damped overshoot, zero particle bursts, and zero continuous ambient oscillation.
   - Confirm touch targets on interactive knobs or levers cover `>= 44x44` pt hit radii centered cleanly over the projected feature (`canvasPoint`).

## 4. Accessibility (`VoiceOver` and `TalkBack`)

Skia canvases and SVG assemblies contain visual geometry invisible to screen readers:

1. Wrap the figure container (or `<Canvas>`) as **one** accessible element rather than labeling individual rivets, gears, or paths:
   - Set `accessible={true}` explicitly (RN 0.86+ defaults `accessible` to `false`; iOS VoiceOver skips `<Canvas>` without an explicit `accessible` prop even when `accessibilityLabel` is set).
   - Pick `accessibilityRole`: `"adjustable"` when the figure acts as a continuous dial/explode slider, `"button"` when tap triggers an inspect/fire state, or `"image"` when purely illustrative.
   - Bind `accessibilityLabel` to the figure title (for example, `"Torque clutch assembly"`).
   - Bind `accessibilityValue={{ text }}` dynamically to the **exact** readout string rendered in the figure plate, updated only on committed value changes (never 60 Hz bridge traffic).
   - Provide `accessibilityHint` describing what gestures do in one concise sentence.
   - Wire `accessibilityActions` (`increment`, `decrement`, `activate`, plus named custom actions) with `onAccessibilityAction` so screen-reader users control every interactive degree of freedom without needing direct touch drag.
2. Decorative overlays (background blur/glow canvases) must explicitly declare `accessible={false}` and `importantForAccessibility="no-hide-descendants"`.
3. Keep external UI controls (zoom buttons, part selector pills) as siblings outside `<GestureDetector>`, never nested inside `<Canvas>` or gesture wrappers.
