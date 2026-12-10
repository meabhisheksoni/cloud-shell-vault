# Reanimated v4, Worklets & Gesture Handler v2/v3 Complete Reference

> Authoritative patterns for React Native `0.79–0.88+` (Fabric New Architecture mandatory), `react-native-reanimated@4.x`, `react-native-worklets`, and `react-native-gesture-handler@2.x | 3.x`.

## 1. Two-Runtime Model, Compiler-Safe APIs & Worklet Rules

Three JS runtimes exist:
1. **UI Runtime (1 per app)**: Runs Reanimated worklets, styles, frame callbacks, and RNGH callbacks at 60/120fps independent of React renders.
2. **RN Runtime (JS Thread, 1 per app)**: React tree, navigation, SQLite, haptics, NativeModules.
3. **Worker Runtime (`createWorkletRuntime`)**: Optional background threads triggered with `scheduleOnRuntime(rt, fn, ...args)`.

### Mandatory v4 Rules
- **Compiler-Safe Reads/Writes**: Use `sv.get()` and `sv.set(...)` (or `sv.modify(...)` for in-place structured buffers). Never destructure `{ value } = sv` and never read/write a shared value during React render.
- **No JS-Thread Blocking**: Reading `sv.get()` / `sv.value` on the RN runtime blocks until the UI thread synchronizes. Only read shared values inside UI worklets (`useAnimatedStyle`, `useDerivedValue`, `useAnimatedReaction`, `useFrameCallback`).
- **Thread Crossing Replacement Table (`react-native-worklets`)**:
  - `runOnJS(fn)(a, b)` -> **`scheduleOnRN(fn, a, b)`** (fire ONLY on discrete events like `onFinalize` or threshold `useAnimatedReaction` crossings, never every frame!).
  - `runOnUI(fn)(a)` -> **`scheduleOnUI(fn, a)`**
  - `executeOnUIRuntimeSync(fn)` -> **`runOnUISync(fn)`** or **`await runOnUIAsync(fn)`**
- **Worklets & Closures**:
  - Do NOT add `'worklet';` inside auto-workletized hooks (`useAnimatedStyle`, `useDerivedValue`, `useAnimatedProps`, `useAnimatedReaction`, `useFrameCallback`, gesture callbacks, `withTiming`/`withSpring` completion callbacks).
  - DO add `'worklet';` at top of standalone helpers called from worklets, and **declare them above callers** (worklets are not hoisted).
  - Extract primitives cleanly before capturing in closures (capturing whole `theme` objects serializes huge trees).
  - **Hermes V1 RAM Hazard (Expo SDK 56 / RN 0.85)**: Evaluate memoized callbacks (`useCallback(..., [])`, `useMemo`) or upgrade to Expo SDK 57+ / Bundle Mode to avoid per-eval worklet closure leaks.
- **Babel Plugin Trap**: `babel-preset-expo` (SDK 54+) injects `'react-native-worklets/plugin'` automatically; do not duplicate it manually in `babel.config.js`. Bare RN projects list `'react-native-worklets/plugin'` strictly **last**.

---

## 2. Reanimated 4 Springs, Easings, CSS Orbits & Layout Transitions

### A. Springs (`mass: 4` Default Merge Trap)
In Reanimated 4, `withSpring(to)` with no arguments is `GentleSpringConfig` (`mass: 4, damping: 120, stiffness: 900`, `dampingRatio: 1` — zero overshoot!). Any custom `{ damping, stiffness }` config merges over `mass: 4`, making springs run half as fast as Reanimated 3 unless you explicitly pass **`mass: 1`** or use **duration-based** mode:
```ts
withSpring(target, { velocity: v, damping: 20, stiffness: 200, mass: 1 }); // bouncy ratio ~0.71
withSpring(target, { duration: 380, dampingRatio: 0.8, velocity: v });     // perceptual designer duration
withSpring(target, { duration: 400, dampingRatio: 1, overshootClamping: true }); // clamped hard edge
```
Do not pass both `duration` and `damping`/`stiffness` in the same config — `duration` overrides physics mode.

### B. Reanimated 4 CSS Animations & Ambient Loops (Zero Shared Values!)
Ideal for continuous decorative orbits, background blobs, or hoverless press squish (`scale: 0.97` in `120ms`):
```tsx
import Animated, { cubicBezier } from 'react-native-reanimated';

// Ambient background orbit around off-center pivot — runs natively with 0 JS & 0 SharedValues
const ORBIT_KEYFRAMES = {
  from: { transform: [{ rotate: '0deg' }] },
  to: { transform: [{ rotate: '360deg' }] },
};

<Animated.View
  style={{
    transformOrigin: ['50%', blobCenterY, 0],
    animationName: ORBIT_KEYFRAMES,
    animationDuration: '20s',
    animationIterationCount: 'infinite',
    animationTimingFunction: 'linear',
  }}
/>

// Press button squish via Reanimated 4 CSS Transition (never raw 'cubic-bezier(...)' strings!)
<Animated.View
  style={{
    transform: [{ scale: pressed ? 0.97 : 1 }],
    transitionProperty: 'transform',
    transitionDuration: 120,
    transitionTimingFunction: cubicBezier(0.23, 1, 0.32, 1),
  }}
/>
```

### C. Keyframes & Sequence Ping-Pong Gotcha
- Inside `new Keyframe({ 0: {...}, 50: {..., easing: Easing.out(Easing.quad)}, 100: {...} })`, `transform` properties MUST appear in the exact same array order across all keyframes, and `easing` attaches to the *arrival* keyframe (never `0`).
- `withRepeat(anim, -1, true)` (or `0` in v4) ping-pongs a single `withTiming`/`withSpring`, **NOT** a `withSequence(...)`. Put forward + reverse steps inside `withSequence` manually when reversing multi-step motions.

---

## 3. Gesture Handler v2 vs v3 Patterns (`Follow`, `Commit`, `Deck`, `Sensors`)

Inspect `"react-native-gesture-handler"` in `package.json`:

| API | RNGH v2 (`^2.x`) | RNGH v3 (`~3.x`, React Compiler compatible) |
|---|---|---|
| Builder / Hook | `useMemo(() => Gesture.Pan()..., [])` | `usePanGesture({ ... })`, `useTapGesture({ ... })` |
| Composition | `Gesture.Simultaneous(a, b)`, `Gesture.Race(a, b)` | `useSimultaneousGestures(a, b)`, `useCompetingGestures(a, b)` |
| Lifecycle | `.onBegin()`, `.onStart()`, `.onUpdate()`, `.onEnd()`, `.onFinalize()` | `onBegin`, `onActivate`, `onUpdate` (`changeX`/`changeY`), `onDeactivate(e)` (`e.canceled`) |
| Root / Scrolling | `<GestureHandlerRootView style={{ flex: 1 }}>`, RNGH `FlatList`/`ScrollView`/`RectButton` | `<GestureHandlerRootView>`, RNGH `FlatList`/`ScrollView`/`Touchable` |

> Never mix RN core `PanResponder` / `Touchable*` inside RNGH gesture trees or depend on `.onEnd` alone (a tap triggers `onBegin -> onFinalize` without `.onEnd`, leaving cards frozen if release springs only run in `onEnd`!).

### Pattern 1: Dual-Version Gesture Cards & Guarded Velocity Commit
```tsx
// Check RNGH version: if ~3.x use usePanGesture; if ^2.x use useMemo + Gesture.Pan()
const commitSwipe = useCallback((dir: number) => {
  Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light);
  onDismissCard(dir);
}, [onDismissCard]);

// Guarded commit thresholds:
// - Low stakes (deck/carousel): Math.abs(vx) > 500 || Math.abs(tx) > CARD_W / 4
// - Destructive (delete/archive): Math.abs(tx) > CARD_W / 2 && vx * Math.sign(tx) > 100
```

### Pattern 2: Single-Float Interactive Stack Deck (Zero Extra Shared Values)
One float `index` poses an entire deck cleanly. Commit integer targets (`target.set(Math.min(target.get() + 1, N - 1))`) so quick consecutive swipes never strand `index` at `1.6`:
```tsx
const cardStyle = useAnimatedStyle(() => {
  const depth = i - index.get(); // 0 = front card, 1 = next, 2 = deep
  return {
    opacity: interpolate(depth, [0, 6], [1, 0], Extrapolation.CLAMP),
    transform: [
      { perspective: 1000 },
      // Deliberate EXTEND clamped only by floor scale 0.5 so card stack fans smoothly
      { translateY: interpolate(index.get(), [i - 1, i, i + 1], [-22, 0, SCREEN_H - 44]) },
      { scale: interpolate(depth, [0, 10], [1, 0.5], Extrapolation.CLAMP) },
    ],
  };
});
```

### Pattern 3: Scroll List Jelly Skew & Tilt Sensors (`1` Follower for `N` Rows)
Never call `withSpring` inside per-row `useAnimatedStyle`! Compute one list-level follower copy once and share it:
```tsx
// List parent (computed ONCE):
const lazyY = useDerivedValue(() => withSpring(scrollY.get(), { damping: 28, stiffness: 220, mass: 1 }));
const jellySkew = useDerivedValue(() =>
  interpolate(scrollY.get() - lazyY.get(), [-180, 0, 180], [8, 0, -8], Extrapolation.CLAMP),
);

// Inside memoized row:
const rowStyle = useAnimatedStyle(() => ({
  transform: [{ skewY: `${jellySkew.get()}deg` }],
}));

// Gyro tilt card (gated by active focus window [i - 1, i, i + 1]):
const { sensor } = useAnimatedSensor(SensorType.ROTATION, { interval: 20 });
const tiltStyle = useAnimatedStyle(() => {
  const focus = interpolate(activeFloat.get(), [i - 1, i, i + 1], [0, 1, 0], Extrapolation.CLAMP);
  const roll = clamp(sensor.value.roll, -Math.PI / 6, Math.PI / 6) * focus;
  return {
    transform: [{ perspective: 1000 }, { translateX: roll * 40 }, { rotateY: `${roll}rad` }],
  };
});
```

---

## 4. Android Fabric Flags & iOS 120Hz ProMotion

For complex lists on RN `0.80+` / Fabric experiencing flicker or dropped frames during scroll:
- Set early at app entry before Reanimated runs:
  - `USE_COMMIT_HOOK_ONLY_FOR_REACT_COMMITS` (smooths 120fps scroll commits)
  - `DISABLE_COMMIT_PAUSING_MECHANISM` (fixes sticky header flicker in `FlatList`)
  - `ANDROID_SYNCHRONOUSLY_UPDATE_UI_PROPS` (direct UI-thread transform updates; pair with RNGH `Touchable` / `Pressable` instead of RN `Pressable`)
- Practical native view ceiling: `~100` animated views on budget Android, `~500` on iOS; switch to `@shopify/react-native-skia` (`<Atlas>`) above that budget.
- iOS 120Hz ProMotion requires `<key>CADisableMinimumFrameDurationOnPhone</key><true/>` inside `Info.plist`.
