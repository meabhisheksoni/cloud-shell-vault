# Three.js r186 Core, Quaternions, Shaders & WebGPU/TSL Reference

> Targets `three@r186+` across WebGL (`WebGLRenderer` / `expo-gl`) and WebGPU (`three/webgpu` + `three/tsl`). Eliminates deprecated API hallucinations while supplying scratch-pooled 3D math, `InstancedMesh` swarming, clip blending, GLSL ES 3.00 shaders, and TSL nodes.

## 1. Modern r186 API Migration Table (Strictly Enforced)

| Deprecated / Banned | Required Modern `r186+` Pattern | Reason |
|---|---|---|
| `THREE.sRGBEncoding` / `renderer.outputEncoding` | `THREE.SRGBColorSpace` / `renderer.outputColorSpace` | Removed in r152+. Apply `SRGBColorSpace` to color textures (`map`, `emissiveMap`, LDR `matcap`), leave scalar maps (`normalMap`, `roughnessMap`, `aoMap`) as default `NoColorSpace`. |
| `new THREE.Clock()` | `new THREE.Timer()` (browser: `timer.connect(document)`) or R3F clamped `delta` | `THREE.Clock` is deprecated in r186 (`timer.update()` freezes elapsed deltas when tab is hidden). |
| `RGBELoader` | `HDRLoader` (`three/addons/loaders/HDRLoader.js`) | Current HDR environment loader. |
| `three/examples/js/...` | `three/addons/...` | Mandatory ESM addon import subpath. |
| `scene.clone()` on rigged `.glb` | `SkeletonUtils.clone(gltf.scene)` (`three/addons/utils/SkeletonUtils.js`) | `scene.clone()` binds multiple clones to a single original skeleton! |
| Per-frame `new THREE.Vector3()` inside loop | Module/ref scratch instances (`_v1`, `_q1`, `_m1`) | Eliminates GC frame hitches on mobile Hermes and desktop browsers. |

---

## 2. Gimbal-Lock-Free 3D Quaternions, Orbits & `InstancedMesh` Swarms

### A. Pre-Allocated Quaternion Tumble, Orbital Banking & Chase Slerp
Never accumulate Euler `.rotation.x/.y/.z += ...` independently for chaotic 3D rebounds — Euler axes lock near $\pm 90^\circ$ pitch:
```ts
import * as THREE from 'three';

const _axis = new THREE.Vector3();
const _deltaQ = new THREE.Quaternion();
const _euler = new THREE.Euler(0, 0, 0, 'YXZ'); // Yaw -> Pitch -> Roll for natural card banking
const _targetQ = new THREE.Quaternion();
const _cardMat = new THREE.Matrix4();
const _cardPos = new THREE.Vector3();
const _cardScale = new THREE.Vector3(1, 1, 1);

export function stepQuaternionTumble(
  obj: THREE.Object3D,
  angVel: THREE.Vector3,
  dt: number,
): void {
  const speed = angVel.length();
  if (speed <= 1e-5) return;
  _axis.copy(angVel).divideScalar(speed);
  _deltaQ.setFromAxisAngle(_axis, speed * dt);
  obj.quaternion.premultiply(_deltaQ).normalize();
}

export function stepOrbitalBankSlerp(
  obj: THREE.Object3D,
  pitchRad: number,
  yawRad: number,
  rollRad: number,
  stiffness: number,
  dt: number,
): void {
  _euler.set(pitchRad, yawRad, rollRad, 'YXZ');
  _targetQ.setFromEuler(_euler);
  obj.quaternion.slerp(_targetQ, 1 - Math.exp(-stiffness * dt));
}
```

### B. Rendering 500 Orbiting 3D Cards or Particles in **1 Draw Call** (`InstancedMesh`)
```tsx
function OrbitingInstancedSwarm({ count = 180 }: { count?: number }) {
  const instRef = useRef<THREE.InstancedMesh>(null);
  const phases = useMemo(
    () => Float32Array.from({ length: count }, (_, i) => (i / count) * Math.PI * 2),
    [count],
  );

  useEffect(() => {
    const mesh = instRef.current;
    if (!mesh) return;
    const c = new THREE.Color();
    for (let i = 0; i < count; i += 1) {
      c.setHSL(0.38 + (i % 7) * 0.02, 0.72, 0.56);
      mesh.setColorAt(i, c);
    }
    if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true;
  }, [count]);

  useFrame((state) => {
    const mesh = instRef.current;
    if (!mesh) return;
    const t = state.clock.elapsedTime;
    for (let i = 0; i < count; i += 1) {
      const a = phases[i] + t * (0.45 + (i % 4) * 0.08);
      const r = 2.0 + Math.sin(t * 1.5 + phases[i]) * 0.35;
      _cardPos.set(Math.cos(a) * r, Math.sin(t * 2 + phases[i]) * 0.65, Math.sin(a) * r);
      _euler.set(0.2 * Math.sin(t + i), -a, 0.15 * Math.cos(t + i), 'YXZ');
      _targetQ.setFromEuler(_euler);
      _cardScale.setScalar(0.85 + 0.2 * Math.sin(t + phases[i]));
      _cardMat.compose(_cardPos, _targetQ, _cardScale);
      mesh.setMatrixAt(i, _cardMat);
    }
    mesh.instanceMatrix.needsUpdate = true;
  });

  return (
    <instancedMesh ref={instRef} args={[undefined, undefined, count]} frustumCulled={false}>
      <boxGeometry args={[0.24, 0.34, 0.02]} />
      <meshStandardMaterial roughness={0.3} metalness={0.4} />
    </instancedMesh>
  );
}
```
> Set `frustumCulled={false}` (or update `computeBoundingSphere()`) whenever moving instances leave the origin box, otherwise Three.js frustum culling hides the entire swarm if the origin leaves view!

---

## 3. Custom GLSL ES 3.00 Shaders (`ShaderMaterial` vs `RawShaderMaterial`)

### GLSL `ShaderMaterial` Rules
1. Three.js `ShaderMaterial` always prepends `#version 300 es`, precision, and default attributes (`position`, `normal`, `uv`, `instanceMatrix`) — do NOT write `#extension` lines or set `glslVersion` (setting `glslVersion: THREE.GLSL3` removes `gl_FragColor` alias and breaks built-in includes).
2. Always include tonemapping and output color-space chunks at the end of `ShaderMaterial` fragment shaders:
   ```glsl
   gl_FragColor = vec4(colorOut, alpha);
   #include <tonemapping_fragment>
   #include <colorspace_fragment>
   ```
3. On `RawShaderMaterial` (zero auto-headers), ALWAYS set `glslVersion: THREE.GLSL3`, write `precision highp float;`, use `in`/`out`, declare matrices explicitly (`uniform mat4 modelViewMatrix, projectionMatrix;`), and **never** pass built-in matrix keys inside `uniforms` (Three overwrites/clobbers them).

### Holographic Iridescent Card Foil + Fresnel Shader (`ShaderMaterial`)
```ts
export function createHoloCardShaderMaterial(accentHex = 0x10b981): THREE.ShaderMaterial {
  return new THREE.ShaderMaterial({
    transparent: true,
    uniforms: {
      uTime: { value: 0 },
      uAccent: { value: new THREE.Color(accentHex) },
      uSheenWidth: { value: 0.28 },
    },
    vertexShader: /* glsl */ `
      varying vec2 vUv;
      varying vec3 vNormalView;
      varying vec3 vViewDir;

      void main() {
        vUv = uv;
        vec4 mvPos = modelViewMatrix * vec4(position, 1.0);
        vViewDir = normalize(-mvPos.xyz);
        vNormalView = normalize(normalMatrix * normal);
        gl_Position = projectionMatrix * mvPos;
      }
    `,
    fragmentShader: /* glsl */ `
      uniform float uTime;
      uniform vec3 uAccent;
      uniform float uSheenWidth;
      varying vec2 vUv;
      varying vec3 vNormalView;
      varying vec3 vViewDir;

      void main() {
        vec3 n = normalize(vNormalView);
        vec3 v = normalize(vViewDir);
        float ndotv = max(dot(n, v), 0.0);
        float fresnel = pow(1.0 - ndotv, 2.6);

        // Diagonal holographic shimmer wave
        float band = fract(vUv.x * 0.7 + vUv.y * 0.5 - uTime * 0.35);
        float sheen = smoothstep(0.0, uSheenWidth, band) * (1.0 - smoothstep(uSheenWidth, uSheenWidth * 2.0, band));

        // Base dark obsidian card glass tinted cleanly by view-angle rim + foil sweep
        vec3 base = mix(vec3(0.03, 0.05, 0.04), uAccent * 0.55, fresnel);
        vec3 holoShift = 0.5 + 0.5 * cos(vec3(0.0, 2.1, 4.2) + ndotv * 5.0 + vUv.x * 3.0);
        vec3 finalCol = base + uAccent * fresnel * 0.85 + holoShift * sheen * 0.32;

        gl_FragColor = vec4(finalCol, 0.94);
        #include <tonemapping_fragment>
        #include <colorspace_fragment>
      }
    `,
  });
}
```

---

## 4. `AnimationMixer` Clip Blending & Morph Targets

```ts
const mixer = new THREE.AnimationMixer(gltf.scene);
const idleAction = mixer.clipAction(gltf.animations[0]);
const spinAction = mixer.clipAction(gltf.animations[1]);
idleAction.setLoop(THREE.LoopRepeat, Infinity).play();

// Smooth transition on interaction
export function triggerSpinClip() {
  spinAction.reset().setLoop(THREE.LoopOnce, 1);
  spinAction.clampWhenFinished = true;
  spinAction.play();
  idleAction.crossFadeTo(spinAction, 0.22, true);
}

// Per-frame (never forget clamped delta!)
mixer.update(Math.min(delta, 0.05));
```

---

## 5. WebGPU (`WebGPURenderer`) & Three.js Shading Language (TSL)

When targeting `WebGPURenderer` (modern Chrome/Edge/Safari browsers or React Native `react-native-webgpu` via Metro `three/webgpu` alias):

```ts
import * as THREE from 'three/webgpu';
import {
  Fn,
  color,
  float,
  normalView,
  positionViewDirection,
  time,
  oscSine,
  uv,
  mix,
} from 'three/tsl';

const renderer = new THREE.WebGPURenderer({ antialias: true });
await renderer.init(); // Mandatory async init on WebGPU!

// Reusable TSL shader function (compiles to WGSL on WebGPU and GLSL fallback automatically)
const fresnelTerm = Fn(([power = 2.5]: [number]) => {
  const ndotv = normalView.dot(positionViewDirection).saturate();
  return float(1.0).sub(ndotv).pow(power);
});

const nodeMat = new THREE.MeshPhysicalNodeMaterial({
  roughness: 0.2,
  metalness: 0.75,
});

const shimmer = oscSine(uv().x.mul(3.0).add(time.mul(1.8))).mul(0.5).add(0.5);
nodeMat.colorNode = mix(color(0x064e3b), color(0x10b981), shimmer);
nodeMat.emissiveNode = color(0x34d399).mul(fresnelTerm(2.5)).mul(0.8);
```
> Always use `renderer.setAnimationLoop(animate)` rather than manual nested `requestAnimationFrame` recursion with `WebGPURenderer`, and await `renderer.init()` cleanly before the first `render()` call!
