# Tier 2 Skia Engine & SkSL Shaders (`rn-anatomy`)

Use Tier 2 (`@shopify/react-native-skia`) whenever a figure exceeds ~35 parts, needs dynamic flexing cables/tubes, rotating curved lathe parts, or requires fire/water/caustic/glow shaders (`kit/skia-iso.ts`).

## 1. Expo SDK Version Pinning & Compatibility (Verified)
- **Expo SDK 58 (`rently-vantage-emerald`):** `npx expo install @shopify/react-native-skia` resolves **`2.14.x`** (the final Ganesh OpenGL ES / Metal v2 release compatible with **`minSdkVersion: 24`**, `react-native-reanimated 4.7.1`, and `react-native-worklets 0.13.0`).
- **Skia v3 Warning:** Newer unscoped `react-native-skia` v3 switches to Graphite/Vulkan/Dawn and raises Android `minSdkVersion` to **`26`**. Do not jump to v3 without bumping `app.json` and validating all worklet versions.
- **Custom Dev Build Required:** `@shopify/react-native-skia` uses C++/JSI native code; Expo Go cannot run it. Rebuild dev clients (`npx expo prebuild` / EAS / Codespaces APK).

## 2. Single-Canvas UI-Thread `SkPicture` Architecture
Instead of mounting 100 React `<Path>` components through Fabric's shadow tree:
1. **One `<Canvas>` per figure** (`onSize={sizeSV}`, NEVER deprecated `<Canvas onLayout>` which logs errors on Fabric).
2. **Pre-record static chassis ONCE** via `Skia.PictureRecorder()` (`SkPicture` rendered with `<Picture picture={staticPic} />`) or pre-allocate reusable `Skia.Paint()` instances outside frame loops.
3. **Use `Skia.PathBuilder`**, NOT deprecated `Skia.Path.Make()` (`Skia 2.6+` warns natively and in CanvasKit):
   ```ts
   const path = Skia.PathBuilder.Make()
     .moveTo(ax, ay).lineTo(bx, by).lineTo(cx, cy).close()
     .build();
   // Reusable path copy with matrix transform:
   const moved = Skia.PathBuilder.MakeFromPath(path).transform(mat).build();
   ```
4. **Animate Dynamic Parts in One Derived `SkPicture` Worklet:** Keep `drawFrame(canvas, state)` inside a `'worklet'` module allocating zero `Skia.Paint` objects per frame, capping total canvas calls at `<= 1,000` on the busiest frame.
5. **100+ Batched Micro-Particles / Rivets:** Use `<Atlas image={spriteTex} sprites={rects} transforms={xforms} />` with `useRSXformBuffer` rather than 100 individual draw calls.

## 3. Critical Reanimated 4 + Android Skia Pitfalls
- **Clock Sentinel (`timeSinceFirstFrame` Trap):** Reanimated `4.5+` resets `frame.timeSinceFirstFrame` to `0` on re-activation, freezing resumed animations. Drive animations from `frame.timestamp` (`info.timestamp`) paired with a `startAt = NOT_STARTED` sentinel, or step `dt` clamped at `0.05s` via `useFigureClock`. **Never** leave Skia's `useClock()` or `withRepeat(..., -1)` running on hidden or idle screens.
- **`isOpaque={false}` for Rounded Cards / Blending:** On Android, an opaque `<Canvas>` uses `SurfaceView`, which ignores parent `borderRadius` clipping and renders untouched pixels pure black. Always pass literal `isOpaque={false}` when blending over card backgrounds or inside rounded borders, OR start `draw()` with `canvas.drawColor(cardBg)`.
- **Skia Colors Differ from Reanimated:** Always use `interpolateColors` from `'@shopify/react-native-skia'`, NEVER `interpolateColor` from `'react-native-reanimated'`.
- **Android APK Font Trap:** Skia's Android `SkFontMgr` only reads system fonts, ignoring `expo-font` plugin assets. When drawing canvas text (only if non-card gauges need it), load the TTF with Skia `useFonts` explicitly; prefer placing text labels in native RN `<Text>` inside `ApparatusFrame`.
- **Accessibility:** On React Native `0.86+`, `accessible` defaults to `false`. Always pass `accessible accessibilityRole="image" accessibilityLabel={summary}` on `<Canvas>` so TalkBack/VoiceOver does not skip the figure.

## 4. Porting `wheresryan22/anatomy` WebGL (`gl.mjs`) to SkSL `RuntimeShader`
Convert `GLSL_ISO` projection math directly to SkSL using `SKSL_ISO_PRELUDE` from `kit/skia-iso.ts`:
```tsx
const glowEffect = Skia.RuntimeEffect.Make(`
  ${SKSL_ISO_PRELUDE}
  uniform float uHeat;
  half4 main(vec2 xy) {
    vec3 world = onIsoFloor(xy, 0.0);
    float n = fbm2(world.xy * 0.08 - vec2(0.0, uTime * 1.8));
    float radial = exp(-dot(world.xy, world.xy) * 0.0008) * uHeat;
    return half4(1.0, 0.42 * n, 0.12, clamp(radial * n, 0.0, 0.85));
  }
`)!;
```
Sandwich `<Fill><Shader source={glowEffect} uniforms={derivedUniforms} /></Fill>` inside the same `<Canvas>` between the rear machine `Picture` and front cutaway `Picture` — zero Z-order `TextureView` tears and 60–120 FPS native GPU glow.
