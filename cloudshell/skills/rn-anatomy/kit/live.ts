/**
 * Reanimated 4 + Worklets UI-thread motion primitives for rn-anatomy.
 * Uses `scheduleOnRN` from `react-native-worklets` (never deprecated `runOnJS`)
 * and compiler-safe `.get()`/`.set()` accessors on shared values.
 */
import { useEffect, useState } from 'react';
import { AppState, Platform } from 'react-native';
import {
  useAnimatedReaction,
  useFrameCallback,
  useReducedMotion,
  type SharedValue,
} from 'react-native-reanimated';
import { scheduleOnRN } from 'react-native-worklets';
import type { Projector } from './iso';

export type Affine = [number, number, number, number, number, number];

export const IDENTITY: Affine = [1, 0, 0, 1, 0, 0];

export function compose(m: Affine, n: Affine): Affine {
  'worklet';
  return [
    m[0] * n[0] + m[2] * n[1],
    m[1] * n[0] + m[3] * n[1],
    m[0] * n[2] + m[2] * n[3],
    m[1] * n[2] + m[3] * n[3],
    m[0] * n[4] + m[2] * n[5] + m[4],
    m[1] * n[4] + m[3] * n[5] + m[5],
  ];
}

export function invert(m: Affine): Affine {
  'worklet';
  const det = m[0] * m[3] - m[1] * m[2] || 1e-9;
  const a = m[3] / det;
  const b = -m[1] / det;
  const c = -m[2] / det;
  const d = m[0] / det;
  return [a, b, c, d, -(a * m[4] + c * m[5]), -(b * m[4] + d * m[5])];
}

export function rotateInPlane(plane: Affine, angle: number, s = 0, t = 0): Affine {
  'worklet';
  const cos = Math.cos(angle);
  const sin = Math.sin(angle);
  const local: Affine = [cos, sin, -sin, cos, s - cos * s + sin * t, t - sin * s - cos * t];
  return compose(compose(plane, local), invert(plane));
}

export function stretchInPlane(plane: Affine, k: number, s = 0): Affine {
  'worklet';
  const local: Affine = [k, 0, 0, 1, s - k * s, 0];
  return compose(compose(plane, local), invert(plane));
}

export function matrixStyle(m: Affine) {
  'worklet';
  return {
    transform: [{ matrix: [m[0], m[1], 0, 0, m[2], m[3], 0, 0, 0, 0, 1, 0, m[4], m[5], 0, 1] }],
  };
}

export function slideStyle(dx: number, dy: number) {
  'worklet';
  return { transform: [{ translateX: dx }, { translateY: dy }] };
}

export function follow(current: number, target: number, rate: number, dt: number): number {
  'worklet';
  return target + (current - target) * Math.exp(-rate * dt);
}

export interface SpringState {
  x: number;
  v: number;
}

export function springStep(
  state: SpringState,
  target: number,
  params: { stiffness: number; damping: number; mass: number },
  dt: number
): SpringState {
  'worklet';
  const steps = Math.max(1, Math.ceil(dt / 0.002));
  const h = dt / steps;
  let x = state.x;
  let v = state.v;
  for (let i = 0; i < steps; i += 1) {
    const force = -params.stiffness * (x - target) - params.damping * v;
    v += (force / params.mass) * h;
    x += v * h;
  }
  return { x, v };
}

/**
 * UI-thread figure loop capped at 1/20s per tick to prevent background jumps.
 * Uses `frame.timestamp` deltas cleanly on Reanimated 4.5+.
 */
export function useFigureClock(step: (dt: number, now: number) => void, active = true) {
  const foreground = useForeground();
  const callback = useFrameCallback((frame) => {
    'worklet';
    const dt = Math.min((frame.timeSincePreviousFrame ?? 16) / 1000, 0.05);
    step(dt, frame.timestamp);
  }, false);
  useEffect(() => {
    callback.setActive(active && foreground);
  }, [active, foreground, callback]);
}

function useForeground() {
  const [foreground, setForeground] = useState(AppState.currentState !== 'background');
  useEffect(() => {
    const subscription = AppState.addEventListener('change', (state) => {
      setForeground(state === 'active');
    });
    return () => subscription.remove();
  }, []);
  return foreground;
}

export function useStillness(): boolean {
  return useReducedMotion();
}

function roundTo(value: number, quantum: number) {
  'worklet';
  return Math.round(value / quantum) * quantum;
}

export function useReadout(value: SharedValue<number>, quantum = 1): number {
  const [shown, setShown] = useState(() => roundTo(value.get(), quantum));
  useAnimatedReaction(
    () => Math.round(value.get() / quantum) * quantum,
    (next, previous) => {
      if (next !== previous) scheduleOnRN(setShown, next);
    }
  );
  return shown;
}

interface HapticsModule {
  selectionAsync: () => Promise<void>;
  impactAsync: (style?: unknown) => Promise<void>;
  ImpactFeedbackStyle?: Record<string, unknown>;
}

let haptics: HapticsModule | null | undefined;

function loadHaptics(): HapticsModule | null {
  if (haptics !== undefined) return haptics;
  if (Platform.OS === 'web') return (haptics = null);
  try {
    // eslint-disable-next-line @typescript-eslint/no-require-imports
    haptics = require('expo-haptics') as HapticsModule;
  } catch {
    haptics = null;
  }
  return haptics;
}

export function tick() {
  loadHaptics()?.selectionAsync().catch(() => {});
}

export function knock() {
  const module = loadHaptics();
  module?.impactAsync(module.ImpactFeedbackStyle?.Medium).catch(() => {});
}

export function useDetents(value: SharedValue<number>, step: number, enabled = true) {
  useAnimatedReaction(
    () => Math.floor(value.get() / step),
    (next, previous) => {
      if (enabled && previous !== null && next !== previous) scheduleOnRN(tick);
    }
  );
}

export function projectWith(p: Projector, x: number, y: number, z: number): [number, number] {
  'worklet';
  return [p[0] * x + p[2] * y + p[4] * z + p[6], p[1] * x + p[3] * y + p[5] * z + p[7]];
}
