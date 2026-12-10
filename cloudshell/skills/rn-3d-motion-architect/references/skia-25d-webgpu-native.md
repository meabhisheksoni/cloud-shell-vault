# Skia 2.5D, Batched `<Atlas>`, SkSL `RuntimeShader` & `react-native-wgpu` Reference

> Use `@shopify/react-native-skia` when a scene renders 50–2,000 shapes, glowing trails, morphing paths, or SkSL fragment shaders at 120fps on one Metal/Vulkan GPU canvas. Use `react-native-wgpu` + TypeGPU when executing WGSL compute particles or `three/webgpu` inside UI worklets.

## 1. Core Skia + Reanimated v4 Rules

1. **Direct SharedValue Binding**: Pass Reanimated `SharedValue` / `DerivedValue` directly into Skia props (`<Circle cx={cx} r={r} />`). Never wrap Skia elements in `Animated.createAnimatedComponent` or `useAnimatedProps`.
2. **Use Skia `interpolateColors`, NOT Reanimated `interpolateColor`**: Skia expects Float32 RGBA channels (`import { interpolateColors } from '@shopify/react-native-skia'`).
3. **Transform Origin Is `(0, 0)` Top-Left**: Unlike RN `View` (which pivots around center), Skia `<Group transform={...}>` pivots around `(0, 0)` unless you pass `origin={vec(cx, cy)}`. All angles in Skia are in **radians**.
4. **Live Worklet Dimensions**: Pass `onSize={canvasSizeSV}` to `<Canvas>` instead of triggering JS layout reads inside render loops.
5. **Fallback Safety**: `Skia.RuntimeEffect.Make(...)` returns `null` if compilation fails (e.g., Jest stubs or unsupported driver syntax) — always guard cleanly before rendering `<Shader>` / `<RuntimeShader>`.

---

## 2. Three High-Performance Skia Patterns

### Pattern A: 2.5D Card Perspective Projection (`processTransform3d` + Gesture)
Supports true depth perspective tilt on custom drawn paths/cards inside Skia `<Canvas>` at 120fps:

```tsx
import { Canvas, Group, RoundedRect, processTransform3d, rect } from '@shopify/react-native-skia';
import { useDerivedValue, useSharedValue, withSpring } from 'react-native-reanimated';
import { Gesture, GestureDetector } from 'react-native-gesture-handler';

export function SkiaTiltCard({ w = 240, h = 150 }: { w?: number; h?: number }) {
  const rotY = useSharedValue(0);
  const rotX = useSharedValue(0);

  const pan = Gesture.Pan()
    .onChange((e) => {
      rotY.set((v) => Math.max(-0.45, Math.min(0.45, v + e.changeX / 240)));
      rotX.set((v) => Math.max(-0.35, Math.min(0.35, v - e.changeY / 240)));
    })
    .onFinalize(() => {
      rotY.set(withSpring(0, { damping: 20, stiffness: 200, mass: 1 }));
      rotX.set(withSpring(0, { damping: 20, stiffness: 200, mass: 1 }));
    });

  const matrix = useDerivedValue(() =>
    processTransform3d([
      { translate: [w / 2, h / 2] },
      { perspective: 360 },
      { rotateY: rotY.get() },
      { rotateX: rotX.get() },
      { translate: [-w / 2, -h / 2] },
    ]),
  );

  return (
    <GestureDetector gesture={pan}>
      <Canvas style={{ width: w, height: h }}>
        <Group matrix={matrix}>
          <RoundedRect rect={rect(0, 0, w, h)} r={20} color="#10b981" />
        </Group>
      </Canvas>
    </GestureDetector>
  );
}
```

### Pattern B: Single-Draw-Call Swarm (`<Atlas>` + `useRSXformBuffer`)
Animate `150–2,000` sprites/cards in a single GPU draw call using compressed transforms `[s * cos(r), s * sin(r), tx, ty]`:

```tsx
import { Atlas, Canvas, Group, Rect, rect, useRSXformBuffer, useTexture } from '@shopify/react-native-skia';
import { useSharedValue } from 'react-native-reanimated';

export function AtlasOrbitalParticles({ count = 200 }: { count?: number }) {
  const timeSv = useSharedValue(0); // advance inside useFrameCallback
  const size = { width: 16, height: 10 };

  const spriteTex = useTexture(
    <Group>
      <Rect rect={rect(0, 0, size.width, size.height)} color="#34d399" />
    </Group>,
    size,
  );

  const sprites = new Array(count).fill(0).map(() => rect(0, 0, size.width, size.height));

  const transforms = useRSXformBuffer(count, (val, i) => {
    'worklet';
    const angle = (i / count) * Math.PI * 2 + timeSv.get() * (0.4 + (i % 5) * 0.1);
    const radius = 60 + (i % 7) * 18;
    const cx = 180 + Math.cos(angle) * radius;
    const cy = 220 + Math.sin(angle) * radius;
    val.set(Math.cos(angle), Math.sin(angle), cx, cy);
  });

  return (
    <Canvas style={{ flex: 1 }}>
      <Atlas image={spriteTex} sprites={sprites} transforms={transforms} />
    </Canvas>
  );
}
```

### Pattern C: SkSL Procedural Glow + Safe PixelRatio Supersampling
Use SkSL shaders behind card stacks for interactive radial aura rings, liquid glow, or foil highlights:

```tsx
import { Canvas, Fill, Shader, Skia } from '@shopify/react-native-skia';
import { useDerivedValue, useFrameCallback, useSharedValue } from 'react-native-reanimated';

const HOLO_RING_EFFECT = Skia.RuntimeEffect.Make(`
  uniform vec2 uSize;
  uniform float uTime;
  uniform vec2 uFocus;

  half4 main(vec2 fragCoord) {
    vec2 uv = (fragCoord - uFocus) / max(min(uSize.x, uSize.y), 1.0);
    float d = length(uv);
    float theta = atan(uv.y, uv.x);
    float ring = exp(-abs(d - 0.38) * 26.0) * (0.6 + 0.4 * sin(theta * 4.0 - uTime * 2.2));
    float halo = exp(-d * 3.0) * 0.4;
    vec3 col = vec3(0.06, 0.72, 0.45) * halo + vec3(0.55, 0.96, 0.72) * ring;
    return half4(col, clamp(halo + ring, 0.0, 1.0));
  }
`);

export function HoloOrbBackdrop() {
  const size = useSharedValue({ width: 320, height: 320 });
  const t = useSharedValue(0);

  useFrameCallback((f) => {
    if (f.timeSincePreviousFrame !== null) {
      t.set((prev) => prev + Math.min(f.timeSincePreviousFrame / 1000, 0.05));
    }
  });

  const uniforms = useDerivedValue(() => {
    const s = size.get();
    return { uSize: [s.width, s.height], uTime: t.get(), uFocus: [s.width * 0.5, s.height * 0.5] };
  });

  if (!HOLO_RING_EFFECT) return null;
  return (
    <Canvas style={{ flex: 1 }} onSize={size}>
      <Fill>
        <Shader source={HOLO_RING_EFFECT} uniforms={uniforms} />
      </Fill>
    </Canvas>
  );
}
```
> When applying `<RuntimeShader>` as an image filter, Skia does not auto-multiply pixel density; scale drawings up by `PixelRatio.get()` before filtering and inverse-scale down cleanly if sharp Retina detail is required.
> For Immediate Mode `Picture` trails, instantiate `Skia.PictureRecorder()` and `Skia.Paint()` outside worklets and wrap `<Picture>` effects in a parent `<Group layer={...}>` (`Picture` ignores normal `Group` paint props).

---

## 3. `react-native-wgpu` & `TypeGPU` Worklet Compute

Requires RN `>= 0.81`, New Architecture, `react-native-reanimated >= 4.2.1`, `react-native-worklets >= 0.7.2`, and custom Dev Build (`npx expo prebuild`).
- **Manual `context.present()`**: Always call `context.present()` after `device.queue.submit([...])` — RN WebGPU never auto-presents!
- **Android Canvas Alpha**: Android ignores `context.configure({ alphaMode: 'premultiplied' })`; pass `<Canvas transparent />` directly.
- **Scale Canvas Resolution**: Set backing resolution via `canvas.width = canvas.clientWidth * PixelRatio.get()`.
- **UI-Thread Worklet GPU Submission**: `GPUDevice` and `GPUCanvasContext` serialize into `scheduleOnUI` / `useFrameCallback` worklets directly, enabling zero-JS-overhead compute particles (`THREE.WebGPURenderer` via `three/webgpu` Metro alias or `typegpu` `'use gpu'` kernels; call `root.destroy()` on unmount and clear Metro cache `npx expo start -c` after configuring `'unplugin-typegpu/babel'`).
