# Worklets, Gestures, Physics & Haptics (`rn-anatomy`)

## 1. Two-Runtime & Worklet Laws (Reanimated `4.7+` + Worklets `0.13+`)
- **File-Level `'worklet';`:** Every helper called inside `useFrameCallback`, `useDerivedValue`, `useAnimatedStyle`, or a gesture callback MUST start with `'worklet';` (or live in a file starting with `'worklet';`). Calling a plain JS helper on the UI thread aborts the release app with `"Tried to synchronously call a Remote Function"` and no JS stack.
- **No `runOnJS`:** Replace deprecated `runOnJS` with **`scheduleOnRN(fn, ...args)`** from `'react-native-worklets'`. Never call `scheduleOnRN` every frame; emit only on quantized readout changes (`useReadout`) or detents (`useDetents`).
- **Compiler-Safe State:** Always read and write shared values using **`.get()`** and **`.set(...)`**. When mutating simulation pool arrays in place, read/locate slots first, write via `.modify(...)` or `.set([...])`, and never read shared values during React component render.

## 2. Touch, Hit-Testing & ScrollView Coexistence
An `rn-anatomy` figure usually lives inside a vertical `ScrollView`, `FlatList`, or `@gorhom/bottom-sheet`:
1. **Single Outer `GestureDetector`:** Wrap `<IsoStage>` (Tier 1) or `<Canvas>` (Tier 2) in ONE outer `GestureDetector`. Never put RN `Pressable` or `TouchableOpacity` inside a Skia `<Canvas>` or SVG `<Layer pointerEvents="none">`.
2. **Claim Only What the Machine Moves:**
   - Tap triggers -> `Gesture.Tap().maxDuration(400)` (zero scroll interference).
   - Part drags -> `Gesture.Pan().manualActivation(true)`:
     - In `onTouchesDown`: hit-test against `HitTarget` bounding circles/boxes (`>= 44x44pt` / `48dp` Android minimum touch target); call `manager.fail()` immediately if empty space was touched so parent scroll takes over!
     - In `onTouchesMove`: call **`manager.activate()`** ONLY in `onTouchesMove` (calling `activate()` inside `onTouchesDown` leaves the gesture finalized/dead on RNGH).
   - Horizontal cranks/dials -> Activate once `|dx| > 6` and `|dx| > |dy|`; `manager.fail()` once `|dy| > 10` upright.
3. **One Intent Per Gesture (`Canvas` Rule):** Update UI pointer `SharedValue` on `onUpdate` for 120Hz visual scrubbing, emit domain actions cleanly on `onEnd`, and reset preview/pointer flags inside `onFinalize` so interrupted gestures (calls, system back) never stick.
4. **RNGH v2 vs v3 Check:** If `package.json` upgrades `react-native-gesture-handler` past `3.x` hook API (`usePanGesture`), migrate the gesture module cleanly rather than mixing builders and hooks.

## 3. Pool Physics, Physical Speeds & Haptics
- **Pool Non-Cancellation:** When rapid taps spawn multiple tokens, requests, or sparks, keep a fixed-size pool array inside one `SharedValue` (e.g., `12` slots with `{ active, pos, vel, kind }`) instead of restarting one object.
- **Solid Contact & Queues:** Step positions with real acceleration (`dt` clamped to `<= 0.05s` inside `useFigureClock`), enforce minimum separation between queued items along a chute, and park backed-up items behind the entry slot until clear.
- **Causal Haptics:** Fire `tick()` (`selectionAsync`) or `knock()` (`ImpactFeedbackStyle.Medium`) via `scheduleOnRN` **once per detent/stop on the causal frame**, never per scroll/frame. Never rely on haptics alone since Android/system settings often mute vibration.

## 4. Accessibility & Reduced Motion
- Check `useReducedMotion()` (`useStillness()`): pause ambient auto-demonstration tours and jump states cleanly while preserving interactive user-triggered responses and live readouts.
- Wrap the root app in `GestureHandlerRootView` and expose `accessibilityLabel` + `accessibilityValue` on interactive figures.
