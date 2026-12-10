# Anti-Fragile Pre-Mortem Matrix, Jest Mocks & 3D Onboarding Card Blueprint

> Failure-first verification playbook ensuring complex physics, 3D transforms, and shaders survive Android release builds, backgrounding, gesture interruptions, accessibility Reduce Motion, and deterministic Jest/E2E suites.

## 1. Pre-Mortem Failure Matrix (Audit Before Marking Done)

| # | Catastrophic Failure Mode | Exact Root Cause | Hardened Counter-Architecture |
|---|---|---|---|
| 1 | Cards shoot off-screen after switching Android apps | `frameInfo.timeSincePreviousFrame` or R3F `delta` includes full background sleep interval (`> 10s`). | Guard `rawMs === null`, clamp `dt = Math.min(rawMs / 1000, 0.05)`, step fixed `1 / 120` accumulator (`MAX_SUBSTEPS = 4`), AND pause loop on `AppState` `'background' \| 'inactive'`. |
| 2 | `60Hz` and `120Hz` phones run at different speeds | Per-frame constant stepping (`x += 2`) instead of elapsed-seconds time integration. | Integrate purely over clamped fixed timestep `FIXED_DT = 1 / 120` (and add `CADisableMinimumFrameDurationOnPhone` on iOS). |
| 3 | Cards stack, overlap, or vibrate continuously | Unclamped single-pass separation or missing contact velocity guard. | Check `velAlongNormal >= 0` early return, run 2–3 velocity passes, apply Baumgarte correction only past `SLOP = 0.5px` at `PERCENT = 0.65`. |
| 4 | Corner impacts bounce sideways or fail to spin | Circle-circle collider approximated rotated rectangular cards. | Use exact 4-axis 2D OBB SAT minimum overlap normal + support vertex contact point + Chris Hecker `invInertia` torque impulse. |
| 5 | Card tilts look flat in 3D | `{ perspective: 1000 }` omitted or placed after `rotateX`/`rotateY`. | Always place `{ perspective: 1000 }` at `transform[0]` before any rotation matrix. |
| 6 | R3F `useFrame` stutters or locks UI | Reading Reanimated `SharedValue.value`/`get()` inside JS-thread `useFrame`. | Keep R3F math inside JS `useRef` / `Float32Array` buffers; pass gestures via `usePanGesture({ runOnJS: true })` into refs. |
| 7 | Android release APK crashes with `SIGSEGV` on `expo-gl` | R8 obfuscation strips `GLView` (`TextureView`) Java reflection hooks called from `libexpo-gl.so`. | Include `"-keep class expo.modules.gl.** { *; }"` in `expo-build-properties` `extraProguardRules`. |
| 8 | Transparent corners leak black squares on Android GL | GPU driver ignores ViewGroup clipping over `TextureView` or `zIndex` ordering. | Place RN HUD overlays *after* `<Canvas>` in JSX order; clip fragment alpha or blend edge gradient into container color. |
| 9 | Reanimated 4 springs feel lifeless / half-speed | Bare `withSpring` defaults to `GentleSpringConfig` (`mass: 4`, ratio `1.0`), and partial configs inherit `mass: 4`. | Explicitly pass `mass: 1` (`{ damping: 20, stiffness: 200, mass: 1 }`) or `{ duration: 380, dampingRatio: 0.78 }`. |
| 10 | Worklets crash with Babel transform mismatch on Expo | Manual `'react-native-worklets/plugin'` added alongside modern `babel-preset-expo`. | Keep Expo's `babel.config.js` free of duplicate worklet plugin declarations; list last only on bare RN. |
| 11 | Animation still spins with Reduce Motion enabled | `ReduceMotion.System` in `ReducedMotionConfig` skips `withTiming`/`withSpring`, **not** `useFrameCallback` or `useFrame`. | Read `useReducedMotion()`, exit custom frame loops immediately, and render composed static rest poses. |
| 12 | `TextDecoder` or `BufferGeometry` memory crash on Android | Hermes lacks `TextDecoder` for binary `.glb`, and tab unmounts leak GPU textures/buffers. | Import `'fast-text-encoding'` in root entry + recursively `.dispose()` geometries/materials/textures + `gl.dispose()` + `THREE.Cache.clear()`. |

---

## 2. Deterministic Jest & E2E Testing Playbook

### A. Official Reanimated 4 / Worklets Jest Config
1. **`jest.config.js`**:
   ```js
   module.exports = {
     preset: 'jest-expo',
     resolver: 'react-native-worklets/jest/resolver',
     transformIgnorePatterns: [
       'node_modules/(?!(.pnpm|react-native|@react-native|expo|@expo|react-native-reanimated|react-native-worklets|react-native-gesture-handler|@shopify/react-native-skia|three|@react-three))',
     ],
   };
   ```
2. **`jest.setup.js`**:
   ```js
   import 'react-native-gesture-handler/jestSetup';
   const Reanimated = require('react-native-reanimated');
   Reanimated.setUpTests({ fps: 60 });
   ```
3. **`__mocks__/expo-gl.js`** (prevents native `View config not found` in UI component tests):
   ```js
   const React = require('react');
   const { View } = require('react-native');
   const GLView = React.forwardRef((props, ref) => React.createElement(View, { ...props, ref }));
   GLView.createContextAsync = jest.fn(async () => ({
     viewport: jest.fn(),
     clearColor: jest.fn(),
     clear: jest.fn(),
     enable: jest.fn(),
     flush: jest.fn(),
     endFrameEXP: jest.fn(),
   }));
   GLView.destroyContextAsync = jest.fn(async () => true);
   module.exports = { GLView };
   ```

### B. Testing Physics Math & Frame Stepping Deterministically
Always test pure `'worklet'` math first (fast, 100% deterministic), then step UI frames with fake timers:

```ts
// 1. Pure physics unit test (runs in < 10ms)
test('OBB elastic collision separates overlapping cards and imparts rotational spin', () => {
  const buf = createOrbitalCardBodies(2, 360, 400, 90, 60);
  // Force head-on offset corner collision
  buf[0] = 180; buf[1] = 200; buf[2] = 240; buf[4] = 0.25;
  buf[12] = 240; buf[13] = 215; buf[14] = -240; buf[16] = 0;

  const impulse = stepOrbitalPhysicsWorklet(buf, {
    count: 2, stageW: 360, stageH: 400, cardW: 110, cardH: 72,
    restitution: 0.85, friction: 0.2, grabbedIndex: -1, grabTargetX: 0, grabTargetY: 0,
    timeSec: 0, dt: 1 / 120,
  });

  expect(impulse).toBeGreaterThan(0);
  expect(Math.abs(buf[5]) + Math.abs(buf[17])).toBeGreaterThan(0); // corner impact generated angular velocity!
});

// 2. UI Timer & ReduceMotion Verification
jest.useFakeTimers();
// Advance 5 frames (16ms each) cleanly after mount -> assert non-NaN finite transforms
act(() => { jest.advanceTimersByTime(80); });
// Also assert static fallback composition when useReducedMotion() returns true!
```

---

## 3. Target Integration Blueprint: Onboarding 3D Colliding Orbital Card Stage

When upgrading a multi-card Onboarding screen (such as interactive credit/portfolio cards dancing in circular orbit and colliding with physics):

1. **Preserve Project Invariants**: Keep existing theme tokens (`THEME`), `VantageBackground`, copy layout, `testID="onboarding-screen"`, and `testID="onboarding-connect-cta"` untouched.
2. **Stage Architecture**:
   - **Optional Ambient Layer (Mounted First in JSX)**: Either a Reanimated CSS rotating radial emerald halo / SkSL holographic glow `<Canvas>` OR a lightweight `@react-three/fiber/native` 3D crystal/particle orbit `<Canvas>` positioned strictly behind the cards (`StyleSheet.absoluteFillObject`) without blocking pointer touches.
   - **UI-Thread Rigid-Body Card Deck Stage**: Wrap a fixed-height `cardsStage` container with `onLayout` capturing `(stageW, stageH)` into shared values + RNGH pan/tap `<GestureDetector>`.
   - **2–4 Dancing Interactive Cards**: Render card UI with crisp native `<Text>`, SVG marks, and gradient borders (`VantageGradientBox`), driven strictly by `useFrameCallback` + `stepOrbitalPhysicsWorklet` (`physics-collision-orbits.md`), mapping `[x, y, rotZ, rotX, rotY, depthScale]` through `[{ perspective: 1000 }, ...]` inside each card's `useAnimatedStyle`.
   - **Grab, Bat, Spin & Snap**: Dragging one card applies the coupled grab spring so you can bat colliding cards cleanly around the circular stage (`Haptics.impactAsync(Light)` throttled with `>= 90ms` cooldown via `scheduleOnRN`); releasing flings momentum back into circular orbital harmony.
   - **ReduceMotion Rest**: If `useReducedMotion()` is `true`, skip `useFrameCallback` and compose cards into their clean layered fanned resting angles.
