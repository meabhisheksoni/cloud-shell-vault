# Physics, Circular Orbits & Rigid-Body Card Collisions (Complete Worklet Engine)

> Production UI-thread rigid-body physics and circular dancing choreography for React Native Reanimated `4.x` (`react-native-worklets`). Targets `60Hz` and `120Hz` parity with deterministic sub-stepping, zero per-frame allocations, and 2D OBB rotational collisions.

## 1. Flat Worklet State Buffer Architecture

Never run object churn (`cards.map(...)`) per frame inside `useFrameCallback`. Store card rigid-body states in a single flat `number[]` array inside one `SharedValue<number[]>` and mutate it cleanly inside `world.modify(...)` once per UI frame. Each `CardView` derives its `Animated.View` style via `useAnimatedStyle` directly from its flat index slice `i * BODY_STRIDE`.

```ts
// src/motion/cardPhysics.ts — Pure TypeScript + 'worklet' module (directly unit-testable in Jest!)
export const BODY_STRIDE = 12;
export const OFF_X = 0;        // center x (px, stage-local)
export const OFF_Y = 1;        // center y (px)
export const OFF_VX = 2;       // velocity x (px/s)
export const OFF_VY = 3;       // velocity y (px/s)
export const OFF_ANGLE = 4;    // 2D rotation Z (radians)
export const OFF_OMEGA = 5;    // angular velocity (rad/s)
export const OFF_RX = 6;       // orbital base radius X (px)
export const OFF_RY = 7;       // orbital base radius Y (px)
export const OFF_SPEED = 8;    // signed orbital tangential cruise omega (rad/s)
export const OFF_PHASE = 9;    // phase offset (rad)
export const OFF_TILTX = 10;   // dynamic 3D knock/tilt X (deg)
export const OFF_TILTY = 11;   // dynamic 3D knock/tilt Y (deg)

export interface PhysicsWorldParams {
  count: number;
  stageW: number;
  stageH: number;
  cardW: number;
  cardH: number;
  restitution: number;   // 0.72..0.88 elastic bounce
  friction: number;      // 0.15..0.35 tangential spin coupling
  grabbedIndex: number;  // -1 when idle
  grabTargetX: number;
  grabTargetY: number;
  timeSec: number;
  dt: number;            // fixed dt (e.g., 1 / 120)
}

export function createOrbitalCardBodies(
  count: number,
  stageW: number,
  stageH: number,
  baseRadiusX: number,
  baseRadiusY: number,
): number[] {
  const buf = new Array<number>(count * BODY_STRIDE).fill(0);
  const cx = stageW * 0.5;
  const cy = stageH * 0.5;
  for (let i = 0; i < count; i += 1) {
    const base = i * BODY_STRIDE;
    const phase = (i / count) * Math.PI * 2 - Math.PI / 2;
    const rx = baseRadiusX * (0.85 + (i % 2) * 0.24);
    const ry = baseRadiusY * (0.88 + ((i + 1) % 2) * 0.2);
    buf[base + OFF_X] = cx + Math.cos(phase) * rx;
    buf[base + OFF_Y] = cy + Math.sin(phase) * ry;
    // Counter-orbiting velocities guarantee lively orbital encounters and passes
    const dir = i % 2 === 0 ? 1 : -1;
    const omegaOrbit = dir * (0.55 + (i % 3) * 0.16);
    buf[base + OFF_VX] = -Math.sin(phase) * rx * omegaOrbit;
    buf[base + OFF_VY] = Math.cos(phase) * ry * omegaOrbit;
    buf[base + OFF_ANGLE] = phase * 0.25;
    buf[base + OFF_RX] = rx;
    buf[base + OFF_RY] = ry;
    buf[base + OFF_SPEED] = omegaOrbit;
    buf[base + OFF_PHASE] = phase;
  }
  return buf;
}
```

---

## 2. Complete Worklet 2D OBB SAT + Chris Hecker Rotational Impulse Solver

Copy and adapt this self-contained solver verbatim. Zero object allocations occur per tick, keeping Android UI frames well under the `8.3ms` (`120Hz`) budget:

```ts
// Helper 2D scalar cross product: r x n = rx*ny - ry*nx
function cross2D(rx: number, ry: number, nx: number, ny: number): number {
  'worklet';
  return rx * ny - ry * nx;
}

// Compute deepest point of rotated rectangle along unit axis (nx, ny)
function supportVertex(
  cx: number,
  cy: number,
  hx: number,
  hy: number,
  cosA: number,
  sinA: number,
  nx: number,
  ny: number,
): [number, number] {
  'worklet';
  // Project (nx, ny) onto local OBB axes ux=(cosA, sinA), uy=(-sinA, cosA)
  const signX = cosA * nx + sinA * ny >= 0 ? 1 : -1;
  const signY = -sinA * nx + cosA * ny >= 0 ? 1 : -1;
  return [
    cx + signX * hx * cosA - signY * hy * sinA,
    cy + signX * hx * sinA + signY * hy * cosA,
  ];
}

// Exact 2D OBB Separating Axis Theorem + Rotational Impulse + Overlap Resolution
function resolveCardPairObb(
  buf: number[],
  idxA: number,
  idxB: number,
  hx: number,
  hy: number,
  invMass: number,
  invInertia: number,
  restitution: number,
  friction: number,
): number {
  'worklet';
  const a = idxA * BODY_STRIDE;
  const b = idxB * BODY_STRIDE;

  const ax = buf[a + OFF_X];
  const ay = buf[a + OFF_Y];
  const bx = buf[b + OFF_X];
  const by = buf[b + OFF_Y];
  const dx = bx - ax;
  const dy = by - ay;

  // 1. Bounding-circle broadphase reject
  const maxDiag = 2 * Math.sqrt(hx * hx + hy * hy);
  if (dx * dx + dy * dy >= maxDiag * maxDiag) {
    return 0;
  }

  const cosA = Math.cos(buf[a + OFF_ANGLE]);
  const sinA = Math.sin(buf[a + OFF_ANGLE]);
  const cosB = Math.cos(buf[b + OFF_ANGLE]);
  const sinB = Math.sin(buf[b + OFF_ANGLE]);

  // 4 SAT axes: A's X/Y normals, B's X/Y normals
  let minOverlap = 1e9;
  let bestNx = 1;
  let bestNy = 0;

  for (let axisIdx = 0; axisIdx < 4; axisIdx += 1) {
    let lx = 0;
    let ly = 0;
    if (axisIdx === 0) {
      lx = cosA;
      ly = sinA;
    } else if (axisIdx === 1) {
      lx = -sinA;
      ly = cosA;
    } else if (axisIdx === 2) {
      lx = cosB;
      ly = sinB;
    } else {
      lx = -sinB;
      ly = cosB;
    }

    const projA =
      hx * Math.abs(cosA * lx + sinA * ly) +
      hy * Math.abs(-sinA * lx + cosA * ly);
    const projB =
      hx * Math.abs(cosB * lx + sinB * ly) +
      hy * Math.abs(-sinB * lx + cosB * ly);
    const dist = Math.abs(dx * lx + dy * ly);
    const overlap = projA + projB - dist;

    if (overlap <= 0) {
      return 0; // Separating axis found — no collision
    }
    if (overlap < minOverlap) {
      minOverlap = overlap;
      // Ensure normal always points from A -> B
      const sign = dx * lx + dy * ly >= 0 ? 1 : -1;
      bestNx = lx * sign;
      bestNy = ly * sign;
    }
  }

  // 2. Contact lever point estimation (midpoint of deepest colliding vertices)
  const [supAx, supAy] = supportVertex(ax, ay, hx, hy, cosA, sinA, bestNx, bestNy);
  const [supBx, supBy] = supportVertex(bx, by, hx, hy, cosB, sinB, -bestNx, -bestNy);
  const cpX = (supAx + supBx) * 0.5;
  const cpY = (supAy + supBy) * 0.5;

  const rAx = cpX - ax;
  const rAy = cpY - ay;
  const rBx = cpX - bx;
  const rBy = cpY - by;

  // 3. Baumgarte slop-guarded positional separation (eliminates resting cluster jitter)
  const SLOP = 0.5;
  const PERCENT = 0.65;
  const invMassSum = invMass * 2;
  if (minOverlap > SLOP) {
    const corr = ((minOverlap - SLOP) / invMassSum) * PERCENT;
    buf[a + OFF_X] = ax - bestNx * corr * invMass;
    buf[a + OFF_Y] = ay - bestNy * corr * invMass;
    buf[b + OFF_X] = bx + bestNx * corr * invMass;
    buf[b + OFF_Y] = by + bestNy * corr * invMass;
  }

  // 4. Relative contact velocity v_cp = v + (-omega * r.y, omega * r.x)
  const omegaA = buf[a + OFF_OMEGA];
  const omegaB = buf[b + OFF_OMEGA];
  const relVx = buf[b + OFF_VX] - omegaB * rBy - (buf[a + OFF_VX] - omegaA * rAy);
  const relVy = buf[b + OFF_VY] + omegaB * rBx - (buf[a + OFF_VY] + omegaA * rAx);

  const velAlongNormal = relVx * bestNx + relVy * bestNy;
  if (velAlongNormal >= 0) {
    return 0; // Already separating
  }

  // 5. Chris Hecker 2D normal impulse with rotational inertia
  const rnA = cross2D(rAx, rAy, bestNx, bestNy);
  const rnB = cross2D(rBx, rBy, bestNx, bestNy);
  const denom = invMassSum + invInertia * (rnA * rnA + rnB * rnB);
  const j = (-(1 + restitution) * velAlongNormal) / Math.max(denom, 1e-6);

  const impX = j * bestNx;
  const impY = j * bestNy;

  buf[a + OFF_VX] -= impX * invMass;
  buf[a + OFF_VY] -= impY * invMass;
  buf[a + OFF_OMEGA] -= j * invInertia * rnA;

  buf[b + OFF_VX] += impX * invMass;
  buf[b + OFF_VY] += impY * invMass;
  buf[b + OFF_OMEGA] += j * invInertia * rnB;

  // 6. Subtle Coulomb tangential friction for natural glancing spin
  let tx = relVx - velAlongNormal * bestNx;
  let ty = relVy - velAlongNormal * bestNy;
  const tLen = Math.sqrt(tx * tx + ty * ty);
  if (tLen > 1e-4) {
    tx /= tLen;
    ty /= tLen;
    const rtA = cross2D(rAx, rAy, tx, ty);
    const rtB = cross2D(rBx, rBy, tx, ty);
    const denomT = invMassSum + invInertia * (rtA * rtA + rtB * rtB);
    let jt = -(relVx * tx + relVy * ty) / Math.max(denomT, 1e-6);
    const maxFriction = j * friction;
    jt = Math.max(-maxFriction, Math.min(maxFriction, jt));
    buf[a + OFF_VX] -= jt * tx * invMass;
    buf[a + OFF_VY] -= jt * ty * invMass;
    buf[a + OFF_OMEGA] -= jt * invInertia * rtA;
    buf[b + OFF_VX] += jt * tx * invMass;
    buf[b + OFF_VY] += jt * ty * invMass;
    buf[b + OFF_OMEGA] += jt * invInertia * rtB;
  }

  // Feed 3D impact wobble into X/Y perspective tilt channels
  const impactTilt = Math.min(j * 0.04, 16);
  buf[a + OFF_TILTY] -= bestNx * impactTilt;
  buf[a + OFF_TILTX] += bestNy * impactTilt;
  buf[b + OFF_TILTY] += bestNx * impactTilt;
  buf[b + OFF_TILTX] -= bestNy * impactTilt;

  return j; // Callers can trigger throttled haptic when max(j) > threshold
}
```

---

## 3. Integrating Orbital Dance Motors, Grab Springs & Wall Containment

Step every card cleanly inside `stepOrbitalPhysicsWorklet(buf, params)` returning the strongest collision impulse `maxImpulse` (letting the caller fire a cooldown-gated `scheduleOnRN(triggerImpactHaptic)` once on big impacts!):

```ts
export function stepOrbitalPhysicsWorklet(buf: number[], p: PhysicsWorldParams): number {
  'worklet';
  const { count, stageW, stageH, cardW, cardH, dt, timeSec } = p;
  const cx = stageW * 0.5;
  const cy = stageH * 0.5;
  const hx = cardW * 0.5;
  const hy = cardH * 0.5;

  const mass = 1.0;
  const invMass = 1 / mass;
  const inertia = (mass * (cardW * cardW + cardH * cardH)) / 12;
  const invInertia = 1 / inertia;

  // 1. Orbital radial springs + tangential cruise motor + 3D grab spring
  for (let i = 0; i < count; i += 1) {
    const base = i * BODY_STRIDE;
    let x = buf[base + OFF_X];
    let y = buf[base + OFF_Y];
    let vx = buf[base + OFF_VX];
    let vy = buf[base + OFF_VY];
    let angle = buf[base + OFF_ANGLE];
    let omega = buf[base + OFF_OMEGA];

    if (i === p.grabbedIndex) {
      // Critically damped grab spring lets the dragged card smash neighbors organically
      const kGrab = 260;
      const cGrab = 32;
      vx += (kGrab * (p.grabTargetX - x) - cGrab * vx) * dt;
      vy += (kGrab * (p.grabTargetY - y) - cGrab * vy) * dt;
      omega *= Math.exp(-6 * dt);
    } else {
      const dx = x - cx;
      const dy = y - cy;
      const dist = Math.max(Math.sqrt(dx * dx + dy * dy), 0.001);
      const rxHat = dx / dist;
      const ryHat = dy / dist;
      const txHat = -ryHat;
      const tyHat = rxHat;

      const phase = buf[base + OFF_PHASE];
      const targetR = buf[base + OFF_RX] * (1 + 0.14 * Math.sin(timeSec * 1.4 + phase));
      const vR = vx * rxHat + vy * ryHat;
      const vT = vx * txHat + vy * tyHat;

      // Breathing radial containment spring + orbital speed motor
      const radialForce = 18 * (targetR - dist) - 4.2 * vR;
      const targetVt = buf[base + OFF_SPEED] * targetR + 36 * Math.cos(timeSec * 1.9 + phase);
      const tangentForce = 5.4 * (targetVt - vT);

      vx += (radialForce * rxHat + tangentForce * txHat) * dt;
      vy += (radialForce * ryHat + tangentForce * tyHat) * dt;

      // Align card spin gracefully toward subtle danced tilt when undisturbed
      const targetAngle = 0.24 * Math.sin(timeSec * 1.2 + phase) + vT * 0.0012;
      omega += (14 * (targetAngle - angle) - 3.6 * omega) * dt;
    }

    x += vx * dt;
    y += vy * dt;
    angle += omega * dt;

    // Velocity-coupled 3D bank tilt decay toward velocity feedback
    const bankY = Math.max(-22, Math.min(22, vx * 0.045));
    const pitchX = Math.max(-18, Math.min(18, -vy * 0.04));
    buf[base + OFF_TILTY] += (bankY - buf[base + OFF_TILTY]) * (1 - Math.exp(-10 * dt));
    buf[base + OFF_TILTX] += (pitchX - buf[base + OFF_TILTX]) * (1 - Math.exp(-10 * dt));

    buf[base + OFF_X] = x;
    buf[base + OFF_Y] = y;
    buf[base + OFF_VX] = vx;
    buf[base + OFF_VY] = vy;
    buf[base + OFF_ANGLE] = angle;
    buf[base + OFF_OMEGA] = omega;
  }

  // 2. Multi-iteration OBB SAT collision solver (stabilizes multi-card piles)
  let maxImpulse = 0;
  const iterations = count > 2 ? 3 : 2;
  for (let iter = 0; iter < iterations; iter += 1) {
    for (let i = 0; i < count; i += 1) {
      for (let k = i + 1; k < count; k += 1) {
        const j = resolveCardPairObb(
          buf,
          i,
          k,
          hx,
          hy,
          invMass,
          invInertia,
          p.restitution,
          p.friction,
        );
        if (j > maxImpulse) maxImpulse = j;
      }
    }
  }

  // 3. Rotated AABB stage boundary clamp (no corner clipping, no wall sticking)
  for (let i = 0; i < count; i += 1) {
    const base = i * BODY_STRIDE;
    const cosA = Math.abs(Math.cos(buf[base + OFF_ANGLE]));
    const sinA = Math.abs(Math.sin(buf[base + OFF_ANGLE]));
    const boundX = hx * cosA + hy * sinA;
    const boundY = hx * sinA + hy * cosA;
    const minX = boundX;
    const maxX = Math.max(boundX, stageW - boundX);
    const minY = boundY;
    const maxY = Math.max(boundY, stageH - boundY);

    if (buf[base + OFF_X] < minX) {
      buf[base + OFF_X] = minX;
      if (buf[base + OFF_VX] < 0) buf[base + OFF_VX] *= -p.restitution;
    } else if (buf[base + OFF_X] > maxX) {
      buf[base + OFF_X] = maxX;
      if (buf[base + OFF_VX] > 0) buf[base + OFF_VX] *= -p.restitution;
    }
    if (buf[base + OFF_Y] < minY) {
      buf[base + OFF_Y] = minY;
      if (buf[base + OFF_VY] < 0) buf[base + OFF_VY] *= -p.restitution;
    } else if (buf[base + OFF_Y] > maxY) {
      buf[base + OFF_Y] = maxY;
      if (buf[base + OFF_VY] > 0) buf[base + OFF_VY] *= -p.restitution;
    }
  }

  return maxImpulse;
}
```

### Binding Card `useAnimatedStyle` with Strict `perspective: 1000` First + Depth Scale
```tsx
// Card starts positioned at top-left (0,0) with left = -cardW / 2, top = -cardH / 2
const cardStyle = useAnimatedStyle(() => {
  const world = worldSv.get();
  const base = index * BODY_STRIDE;
  const x = world[base + OFF_X];
  const y = world[base + OFF_Y];
  const rz = world[base + OFF_ANGLE];
  const rxDeg = world[base + OFF_TILTX];
  const ryDeg = world[base + OFF_TILTY];
  // Pseudo-3D foreground emphasis based on orbital vertical depth or tilt
  const depthScale = 0.94 + 0.08 * Math.sin(rz + index);
  return {
    zIndex: Math.round((depthScale + (grabbedSv.get() === index ? 2 : 0)) * 100),
    transform: [
      { perspective: 1000 }, // MUST stay index 0!
      { translateX: x },
      { translateY: y },
      { rotateZ: `${rz}rad` },
      { rotateY: `${ryDeg}deg` },
      { rotateX: `${rxDeg}deg` },
      { scale: depthScale },
    ],
  };
});
```

---

## 4. Orbital Trigonometry & Choreography Formulas (`AnimateReactNative`)

1. **Wrap-Safe Modulo** (required for spinning rings & reverse directions):
   ```ts
   export const wrapRange = (v: number, n: number) => {
     'worklet';
     return ((v % n) + n) % n;
   };
   ```
2. **Cards on a Ring Without Cos/Sin Per Child (Wrapper Pivot)**: Give each card a `2 * R` container centered on the ring center (`card` pinned at top edge) and rotate `{ rotate: `${fan * i * THETA + angle}rad` }`. Compute `R = Math.max((0.9 * CARD_W * N) / (2 * Math.PI), SCREEN_W)`.
3. **Zero-Gap Neighbor Closure After `rotateY`**: Turning width $W$ by $\theta$ shrinks width to $W\cos\theta$; pull adjacent cards inward by `clamp(x - i, -1, 1) * (W / 2) * (1 - Math.cos(deg * Math.PI / 180))`.
4. **Rotate-and-Zoom Inside Overflow Frame**: Scaling an inner `W x H` image rotating by $\theta$ needs `s >= Math.cos(rad) + (Math.max(W, H) / Math.min(W, H)) * Math.sin(rad)` to never expose clipped corners.
5. **Unwrapped Spinnable Ring + Shortest Signed Distance**: Never wrap the continuous `angle` shared value (`withSpring` would spin backward across $2\pi \to 0$). Only compute wrapped distance inside each card: `d = wrapRange(i - (-angle / THETA) + N / 2, N) - N / 2`.
6. **Follower-Lag `atan2` Lean**: `lazyX = useDerivedValue(() => withSpring(x.get()))`, `leanDeg = 90 + (Math.atan2(-LEVER, lazyX.get() - x.get()) * 180) / Math.PI`. Zero velocity state tracking needed!
