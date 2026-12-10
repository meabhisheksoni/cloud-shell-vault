---
name: rn-3d-motion-architect
description: >-
  Ultra-robust React Native Reanimated v4, Worklets, Gesture Handler, Skia, WebGPU/TSL,
  and Three.js / React Three Fiber 3D animation architecture skill. Use whenever creating,
  designing, or debugging any React Native, Expo, or Three.js motion: 3D orbital card
  choreography, rigid-body physics and elastic card-to-card collisions, gesture-driven
  flings, custom GLSL/WGSL/SkSL shaders, WebGL/WebGPU 3D scenes, scroll parallax,
  layout choreography, or 120fps Android New Architecture motion optimization.
license: MIT
---

# RN & 3D Motion Architect

Anti-fragile motion engineering spine synthesizing maintainer standards across React Native Reanimated `4.x` (`react-native-worklets`), Gesture Handler `2.x`/`3.x`, Skia (`@shopify/react-native-skia`), `react-native-wgpu` / TypeGPU, Three.js `r186+`, `@react-three/fiber` `v9+` (`@react-three/native`), and deterministic 2D/3D rigid-body physics.

## 1. Mandatory Pre-Flight Gate (Inspect Target Repo First)

Never assume dependency majors or runtime config. Read `package.json` and `babel.config.js` before coding:

1. **`react-native-reanimated`**:
   - `4.x` drops Paper completely (requires Fabric New Architecture + matching `react-native-worklets`).
   - Install mobile motion deps with `npx expo install <pkg>` in Expo repos so native JSI versions align cleanly with the SDK.
2. **`react-native-gesture-handler`**:
   - `2.x` uses chainable builders (`useMemo(() => Gesture.Pan()..., [])`).
   - `3.x` uses React Compiler-compatible hooks (`usePanGesture`, `useSimultaneousGestures`, `onActivate`, `onDeactivate`, `Touchable`).
3. **`react` & `@react-three/fiber`**:
   - `react@19+` REQUIRES `@react-three/fiber@^9` (or `@react-three/native` v10+) with `@react-three/drei@^10`. Never pair `@react-three/fiber@8` with React 19 (`ReactCurrentOwner` crash).
   - Mobile builds MUST import from `'@react-three/fiber/native'` and `'@react-three/drei/native'`, never root DOM entrypoints.
4. **Babel Plugin Duplication Trap**:
   - Modern `babel-preset-expo` (Expo SDK 54–58+) auto-injects `'react-native-worklets/plugin'`. Do NOT add `'react-native-worklets/plugin'` or `'react-native-reanimated/plugin'` manually alongside `babel-preset-expo`.
   - Only bare React Native projects without `babel-preset-expo` list `'react-native-worklets/plugin'` strictly **last** in `babel.config.js`.
5. **No Expo Go for Custom JSI Engines**: `expo-gl`, `react-native-webgpu`, `react-native-filament`, and custom native modules require an Expo Development Build (`npx expo prebuild` / `npx expo run:android`).

---

## 2. Engine Selection Decision Matrix

Choose the cheapest rendering engine that achieves the true geometric and interactive requirement:

| Target Effect | Primary Engine | Thread Model | When to Avoid |
|---|---|---|---|
| **Interactive 3D cards, circular dancing decks, OBB elastic collisions with sharp RN text/buttons** | **Reanimated 4 (`useFrameCallback`) + 3D Matrix** (`perspective: 1000` first + `rotateX/Y/Z`) | `120fps` UI Worklet Runtime | Avoid when >100 overlapping native Android views animate simultaneously. |
| **Discrete state toggles, press squish (`0.97`), shimmer loops, ambient SVG orbits** | **Reanimated 4 CSS Transitions / Keyframe Animations** (`cubicBezier`) | Native Animation Engine | Avoid for continuous drag-velocity handoffs. |
| **Glow fields, holographic foil, `100–2,000` batched rotating tiles/particles, liquid paths** | **`@shopify/react-native-skia`** + Reanimated `SharedValue` + `<Atlas>` / SkSL `RuntimeShader` | UI Worklet -> Metal/Vulkan GPU | Avoid when cards must host native clickable RN `TextInput` / `Pressable` trees inside meshes. |
| **True 3D PBR `.glb` models, intersecting meshes, volumetric lighting, GLSL shaders** | **`@react-three/fiber/native` (`expo-gl`)** or **`react-native-filament`** | JS `useFrame` (`~60fps`) or C++ Bullet3 thread (`filament`) | Avoid reading Reanimated `SharedValue` inside R3F `useFrame`! |
| **WebGPU compute particles / `three/webgpu` TSL shaders** | **`react-native-wgpu` + TypeGPU** or Web **`WebGPURenderer`** | Worklet UI / GPU Queue (`context.present()`) | Requires custom dev build (`RN >= 0.81`). |

**Anti-Fragile Hybrid Pattern**: For hero onboarding/showcase cards that need native RN crisp UI + physics collisions *plus* 3D depth shaders behind them, mount a lightweight SkSL `<Canvas>` or R3F Three.js ambient orb `<Canvas>` **before** the Reanimated card stage in JSX sibling order (never depend on Android `zIndex` over hardware `TextureView` surfaces).

---

## 3. Core Rules, Timing & Spring Presets (Zero Guessed Numbers)

### Non-Negotiable Thread & Property Laws
1. **Two-Runtime Discipline**: Keep all continuous motion on the UI runtime. NEVER call React `setState` inside `onUpdate`, `onScroll`, or `useFrameCallback`. Cross back to the RN JS thread strictly on discrete state thresholds via `useAnimatedReaction` + `scheduleOnRN(fn, ...args)` from `react-native-worklets` (`runOnJS` is deprecated in v4).
2. **Compiler-Safe Access**: Prefer `sv.get()` / `sv.set(...)` (or `.modify(...)` for structured simulation arrays); never destructure `{ value } = sv`; never read/write a shared value during React component render.
3. **Never Read UI `SharedValue` Inside R3F `useFrame`**: `useFrame` runs on the JS thread while `SharedValue`s live on the UI runtime. Reading `sv.value`/`sv.get()` 60×/s in `useFrame` stalls both threads. Keep 3D simulation buffers in JS `useRef`/`Float32Array`s.
4. **GPU Compositor Fast Path Only**: Animate `transform` and `opacity` (and leaf `backgroundColor`). Never animate `width`, `height`, `top`, `left`, `margin`, `padding`, `fontSize`, or Android `elevation` per frame. Wrap measured views or child exiting trees with `collapsable={false}` on Android Fabric.
5. **Strict Transform Array Order**: Always place `{ perspective: 1000 }` **first** before `rotateX`/`rotateY`/`rotateZ`, and place `{ translateX }`/`{ translateY }` before `{ scale }` unless multiplied translation is intentional. For Android `rotateY` card flips with `backfaceVisibility: 'hidden'`, keep an explicit non-transparent `backgroundColor`.
6. **iOS 120Hz Opt-In**: Add `<key>CADisableMinimumFrameDurationOnPhone</key><true/>` to `Info.plist`, otherwise ProMotion caps Reanimated at 60fps.

### Verified Reanimated 4 Easing & Spring Calibration Table

```ts
import { cubicBezier, Easing, WigglySpringConfig, SnappySpringConfig } from 'react-native-reanimated';

// 1. Reanimated 4.1+ CSS transitions/animations REJECT raw 'cubic-bezier(...)' strings:
export const CSS_EASE_OUT = cubicBezier(0.23, 1, 0.32, 1);

// 2. withTiming / Keyframe easings (avoid sluggish Easing.in on responsive UI):
export const TIMING_EASE_OUT = Easing.bezier(0.23, 1, 0.32, 1);
export const TIMING_IN_OUT = Easing.bezier(0.77, 0, 0.175, 1);
export const TIMING_SHEET = Easing.bezier(0.32, 0.72, 0, 1);
```

> **CRITICAL REANIMATED 4 `mass: 4` TRAP**: Bare `withSpring(to)` uses `GentleSpringConfig` (`mass: 4, damping: 120, stiffness: 900`, `dampingRatio: 1.0`, zero bounce). Custom physics configs (`{ damping, stiffness }`) merge over **`mass: 4`**, running 2× slower/mushier than v3 unless you explicitly pass **`mass: 1`** or use duration-based `{ duration, dampingRatio }`! Never pass both `duration` and `stiffness`/`damping` together.

| Scenario | Exact Config | Behavior |
|---|---|---|
| Tactile press / discrete toggle | CSS `transitionDuration: 120`, `CSS_EASE_OUT`, `scale: 0.97` | Zero JS overhead, crisp 100–150ms feedback |
| Clean settle without overshoot | `{ duration: 380, dampingRatio: 1 }` | Critically damped glide |
| Finger release / thrown card snap | `{ velocity: v, damping: 20, stiffness: 200, mass: 1 }` | Ratio `~0.71`, carries throw momentum cleanly |
| Hard-edge clamp (no boundary pass) | `{ duration: 320, dampingRatio: 0.85, overshootClamping: true }` | Fast spring without edge bleed |
| Overdamped card promotion | `{ damping: 45, stiffness: 200, mass: 1 }` (or `WigglySpringConfig` for bounce) | Ratio `~1.6` smooth back-to-front swap |

---

## 4. Core Runnable Architecture Templates

### Template A: Single-Driver Fan-Out (Multi-Property UI Synchronization)
Never fire 4 separate `withTiming` calls for one interaction. Drive one semantic progress value (`0 -> 1` or index float) and derive everything synchronously:

```tsx
import Animated, {
  Extrapolation,
  interpolate,
  interpolateColor,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';

// Toggle from JS intent state — NEVER read progress.get() in JS press handler!
const progress = useSharedValue(0);
const [expanded, setExpanded] = useState(false);

const cardStyle = useAnimatedStyle(() => {
  const p = progress.get();
  return {
    opacity: interpolate(p, [0, 0.4, 1], [0.75, 0.95, 1], Extrapolation.CLAMP),
    backgroundColor: interpolateColor(p, [0, 1], ['#0F172A', '#134E4A']),
    transform: [
      { perspective: 1000 },
      { translateY: interpolate(p, [0, 1], [16, 0], Extrapolation.CLAMP) },
      { rotateX: `${interpolate(p, [0, 1], [12, 0], Extrapolation.CLAMP)}deg` },
      { scale: interpolate(p, [0, 1], [0.92, 1], Extrapolation.CLAMP) }, // never start at scale(0)
    ],
  };
});

const onToggle = () => {
  const next = !expanded;
  setExpanded(next);
  progress.set(withTiming(next ? 1 : 0, { duration: 350, easing: TIMING_EASE_OUT }));
};
```

### Template B: Fixed-Timestep UI-Thread Physics + AppState + ReduceMotion
Mandatory skeleton for any orbital, dancing, or rigid-body colliding Reanimated simulation (`60Hz` and `120Hz` parity, zero resume teleportation, accessibility compliant):

```tsx
const FIXED_DT = 1 / 120;
const MAX_FRAME_DT = 0.05; // 50ms ceiling prevents background resume explosions
const MAX_SUBSTEPS = 4;

const reduceMotion = useReducedMotion();
const simTime = useSharedValue(0);
const accumulator = useSharedValue(0);

const frameCb = useFrameCallback((frameInfo) => {
  if (reduceMotion) return; // ReducedMotionConfig alone does NOT pause useFrameCallback!
  const rawMs = frameInfo.timeSincePreviousFrame;
  if (rawMs === null || rawMs <= 0) return;

  const frameDt = Math.min(rawMs / 1000, MAX_FRAME_DT);
  let acc = accumulator.get() + frameDt;
  let steps = 0;

  while (acc >= FIXED_DT && steps < MAX_SUBSTEPS) {
    stepWorldWorklet(FIXED_DT, simTime.get());
    simTime.set(simTime.get() + FIXED_DT);
    acc -= FIXED_DT;
    steps += 1;
  }
  accumulator.set(acc);
}, true);

useEffect(() => {
  const sub = AppState.addEventListener('change', (state) => {
    if (state === 'active' && !reduceMotion) {
      accumulator.set(0);
      frameCb.setActive(true);
    } else {
      frameCb.setActive(false);
    }
  });
  return () => sub.remove();
}, [accumulator, frameCb, reduceMotion]);
```

### Template C: Interruptible Gesture Follow + `onFinalize` Release
Capture active mid-flight positions in `onBegin` (`cancelAnimation`) and settle strictly in `onFinalize` (taps hit `onBegin` -> `onFinalize` cleanly without reaching `onEnd`):

```tsx
// RNGH v2 builder shown; for RNGH v3 (~3.x), use usePanGesture({ onBegin, onActivate, onUpdate, onDeactivate })
const pan = useMemo(
  () =>
    Gesture.Pan()
      .onBegin(() => {
        cancelAnimation(offsetX);
        startX.set(offsetX.get());
      })
      .onUpdate((e) => {
        offsetX.set(startX.get() + e.translationX);
      })
      .onFinalize((e) => {
        offsetX.set(
          withSpring(0, { velocity: e.velocityX, damping: 20, stiffness: 200, mass: 1 }),
        );
      }),
  [],
);
```

### Template D: React Native Three.js / R3F v9 Safe Shell (`expo-gl`)

```tsx
// Mandatory entrypoint fixes in index.ts / App root: import 'fast-text-encoding';
import { Canvas, useFrame } from '@react-three/fiber/native';
import * as THREE from 'three';

// ALWAYS hoist scratch objects OUTSIDE useFrame (never `new THREE.Vector3()` per frame!)
const _axis = new THREE.Vector3(0.3, 1.0, 0.2).normalize();
const _deltaQuat = new THREE.Quaternion();

function OrbitingHoloCore({ pausedRef }: { pausedRef: React.RefObject<boolean> }) {
  const meshRef = useRef<THREE.Mesh>(null);
  useFrame((_, delta) => {
    if (pausedRef.current || !meshRef.current) return;
    const dt = Math.min(delta, 0.05); // clamp resume spike
    _deltaQuat.setFromAxisAngle(_axis, dt * 0.9);
    meshRef.current.quaternion.premultiply(_deltaQuat).normalize();
  });
  return (
    <mesh ref={meshRef}>
      <icosahedronGeometry args={[1.1, 1]} />
      <meshStandardMaterial color="#22c55e" roughness={0.25} metalness={0.8} wireframe />
    </mesh>
  );
}
```
> **Android Release `expo-gl` Survival Check**: Include `"-keep class expo.modules.gl.** { *; }"` in `expo-build-properties` `extraProguardRules` (`app.json`), mount `<Canvas frameloop={isAppActive ? 'always' : 'never'} dpr={[1, 2]}>` before UI overlays in JSX, never read Reanimated `SharedValue` inside `useFrame`, load textures via `expo-asset` (`THREE.SRGBColorSpace`), and traverse/dispose geometries, materials, textures, and `gl.forceContextLoss()` on unmount!

---

## 5. Mandatory Reference Routing (Read Full Manual Before Specialized Coding)

Read the relevant one-hop reference file(s) below **before** implementing any non-trivial feature:

| Feature Domain | Must Read Manual | What It Provides |
|---|---|---|
| **Orbital Dancing Cards & Physics Collisions** | [physics-collision-orbits.md](./references/physics-collision-orbits.md) | Complete copy-paste `'worklet'` 2D OBB SAT collision + Chris Hecker `invInertia` spin impulse + Baumgarte separation + circular spring motor + finger grab/throw code |
| **Reanimated 4, Worklets & RNGH v2/v3** | [reanimated4-worklets-gestures.md](./references/reanimated4-worklets-gestures.md) | Reanimated 4 APIs, `.modify()`, RNGH v3 `usePanGesture`/`useSimultaneousGestures`, stacked card decks, scroll parallax, `useAnimatedSensor`, Fabric performance flags |
| **Three.js / R3F in Expo & Android** | [threejs-r3f-react-native.md](./references/threejs-r3f-react-native.md) | Hardened `metro.config.js`, R8 keep rules, `expo-gl` `TextureView` Z-order/borderRadius rules, `Asset` texture loading, complete GPU cleanup |
| **Three.js r186 Core, Shaders & WebGPU/TSL** | [threejs-core-shaders-tsl.md](./references/threejs-core-shaders-tsl.md) | `THREE.Timer`, quaternion banking/tumble, `InstancedMesh` batching, `AnimationMixer`, GLSL ES 3.00 Fresnel/foil shaders, TSL `Fn()` node materials |
| **Three.js PBR Materials, Lighting & Post-FX** | [threejs-scene-lighting-post.md](./references/threejs-scene-lighting-post.md) | `MeshPhysicalMaterial`, ORM UV channels, candela lights, shadow bias, `EffectComposer` + `OutputPass`, selective bloom, `renderer.info` mobile budgets |
| **Skia 2.5D, `<Atlas>`, SkSL & `react-native-wgpu`** | [skia-25d-webgpu-native.md](./references/skia-25d-webgpu-native.md) | `<Atlas>` batched transforms, `Picture` immediate trails, `processTransform3d`, SkSL `RuntimeShader` + PixelRatio supersampling, TypeGPU compute |
| **Pre-Mortem Audit, Jest Mocks & Blueprints** | [antifragile-verification-cookbook.md](./references/antifragile-verification-cookbook.md) | 12-item pre-mortem matrix, Reanimated 4 + Worklets + `expo-gl` Jest setup, fake-timer step tests, hybrid Onboarding showcase blueprint |

---

## 6. Mandatory Post-Implementation Verification

Never mark animation work complete on "it compiles":
1. **Static Motion Hygiene Scan**:
   ```bash
   node "<skill-dir>/scripts/audit-motion-hygiene.mjs" <src-dir>
   ```
   Fix all `[ERROR]` findings and audit every `[WARN]` (`PanResponder`, un-clamped `timeSincePreviousFrame`, per-frame `useFrame` allocations, missing `perspective` ordering, `mass: 1` omissions).
2. **Types & Unit/Worklet Tests**:
   - Run `npm run typecheck`.
   - Unit-test pure physics collision / OBB impulse conservation + boundary clamping directly in TypeScript before UI integration, plus test `useReducedMotion = true` static fallback and fake-timer `useFrameCallback` ticks.
3. **Android Release Behavior**: Profile smoothness (`120fps`/`60fps`), `AppState` background -> foreground resume recovery, gesture mid-flight interruption, and release ProGuard (`expo-gl`) on a physical device or release APK build.
