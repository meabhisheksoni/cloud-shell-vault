# Three.js & `@react-three/fiber` in React Native / Expo

> Production blueprint for `three@r186+`, `@react-three/fiber@^9` (`@react-three/native` v10+), `expo-gl`, `react-native-webgpu`, and `react-native-filament` on React 19 + Expo SDK 53–58+ New Architecture.

## 1. Engine Choice Matrix & Hybrid Pattern

| Criterion | Reanimated 3D Transforms | `@shopify/react-native-skia` 2.5D + SkSL | `@react-three/fiber/native` + `expo-gl` | `react-native-webgpu` / `react-native-filament` |
|---|---|---|---|---|
| **Runtime Thread** | UI Runtime (`120fps`) | UI Worklet -> Metal/Vulkan GPU (`120fps`) | `GLView` (`TextureView`) + JS `useFrame` (`~60fps`) | Worklet GPU queue or C++ Bullet3 thread (`60–120fps`) |
| **Card Children** | Native `<Text>`, `<Image>`, `<Pressable>` | Skia primitives, Paragraph, Images | Textured 3D meshes only (HUD outside) | Textured/GLB meshes only (HUD outside) |
| **3D Z-Buffer / Raycast** | `zIndex` + `perspective` | Painter's order | Hardware depth buffer + 3D raycasting | Hardware depth buffer + Bullet3 physics (`filament`) |
| **WASM `@react-three/rapier`** | N/A | N/A | Avoid on Hermes mobile (no native WASM) | Use pure JS `useFrame` solver or `filament` Bullet3 |

**Hybrid Pattern for Mobile Hero Decks**: Mount a background 3D `<Canvas>` (floating wireframe polyhedra, particle halo, or Fresnel energy sphere) **before** your interactive Reanimated card stage in JSX sibling order with `pointerEvents="box-none"`. Never trap interactive React Native text/buttons inside WebGL HTML hacks or depend solely on Android `zIndex` over `<GLView>`.

---

## 2. Mandatory Native Setup (`React 19` + `Metro` + `Android R8`)

### A. Dependencies & Entrypoint Polyfills
1. Use custom Expo Development Builds (`npx expo prebuild` / `npx expo run:android`) — `expo-gl` with custom native setups and WebGPU/Filament do not run inside Expo Go.
2. React 19 requires **`@react-three/fiber@^9`** (or `@react-three/native` v10+) paired with `@react-three/drei@^10`.
3. Install **`fast-text-encoding`** and import it at the very top of `index.ts` so binary `.glb`/`.gltf` parsing never crashes with `ReferenceError: Property 'TextDecoder' doesn't exist` on Hermes.

### B. Hardened `metro.config.js` (Expo SDK 53–58+ Three.js Singleton & Subpaths)
Prevents duplicate `three` instance bugs, `Unable to resolve module stream` / Node-export resolution crashes, and missing `.glb`/`.mjs`/`.cjs` asset rules:

```js
// metro.config.js
const path = require('path');
const { getDefaultConfig } = require('expo/metro-config');

const config = getDefaultConfig(__dirname);

config.resolver.sourceExts = [...config.resolver.sourceExts, 'mjs', 'cjs'];
config.resolver.assetExts.push('glb', 'gltf', 'obj', 'mtl', 'bin');

// Force a single physical Three.js module instance across R3F, Drei, and app code
config.resolver.extraNodeModules = {
  ...config.resolver.extraNodeModules,
  three: path.resolve(__dirname, 'node_modules/three'),
};

// Scoped opt-out prevents Expo SDK 53+ unstable_enablePackageExports from pulling Node stdlib in Three/R3F
const originalResolveRequest = config.resolver.resolveRequest;
config.resolver.resolveRequest = (context, moduleName, platform) => {
  if (moduleName.includes('three') || moduleName.includes('@react-three')) {
    return context.resolveRequest(
      { ...context, unstable_enablePackageExports: false },
      moduleName,
      platform,
    );
  }
  return originalResolveRequest
    ? originalResolveRequest(context, moduleName, platform)
    : context.resolveRequest(context, moduleName, platform);
};

module.exports = config;
```
*(Run `npx expo start -c` after editing `metro.config.js`.)*

### C. Mandatory Android R8 Release Keep Rule (`app.json`)
`GLView.kt` in `expo-gl` extends Android `TextureView` and calls Java methods via C++ JNI (`libexpo-gl.so` `ensurePrototypes`). When `android.enableMinifyInReleaseBuilds=true` is enabled in Gradle release builds without keep rules, release APKs crash on startup with native `SIGSEGV`:
```json
[
  "expo-build-properties",
  {
    "android": {
      "compileSdkVersion": 36,
      "targetSdkVersion": 36,
      "minSdkVersion": 24,
      "extraProguardRules": "-keep class expo.modules.gl.** { *; }"
    }
  }
]
```

---

## 3. Complete Hardened `@react-three/fiber/native` Component

Incorporates every anti-fragile rule: `/native` imports, `AppState` loop suspension against Android background context destruction, `gl.pixelStorei` console spam filter, scratch-pooled `useFrame` math (zero allocations), JSX sibling overlay order, `r3f-native-orbitcontrols`, `dpr={[1, 2]}`, and full GPU scene disposal:

```tsx
import React, { useEffect, useRef, useState } from 'react';
import { AppState, Pressable, StyleSheet, Text, View } from 'react-native';
import { Canvas, useFrame, useThree } from '@react-three/fiber/native';
import * as THREE from 'three';

// Hoisted scratch objects outside render & useFrame — NEVER allocate Vector3/Quaternion per frame!
const _axis = new THREE.Vector3(0.28, 0.94, 0.19).normalize();
const _deltaQuat = new THREE.Quaternion();

interface HoloCoreProps {
  pausedRef: React.RefObject<boolean>;
  touchImpulseRef: React.RefObject<{ vx: number; vy: number }>;
}

function HoloCrystalCore({ pausedRef, touchImpulseRef }: HoloCoreProps) {
  const groupRef = useRef<THREE.Group>(null);
  const { gl, scene } = useThree();

  // Recursive GPU disposal on unmount prevents native VRAM leaks under React 19 StrictMode & tab switches
  useEffect(() => {
    return () => {
      scene.traverse((obj) => {
        if (obj instanceof THREE.Mesh) {
          obj.geometry?.dispose();
          const materials = Array.isArray(obj.material) ? obj.material : [obj.material];
          for (const mat of materials) {
            if (!mat) continue;
            Object.values(mat).forEach((val) => {
              if (val && typeof val === 'object' && 'isTexture' in val && val.isTexture) {
                (val as THREE.Texture).dispose();
              }
            });
            mat.dispose();
          }
        }
      });
      gl.dispose();
      THREE.Cache.clear();
    };
  }, [gl, scene]);

  useFrame((state, delta) => {
    if (pausedRef.current || !groupRef.current) return;
    // Always clamp delta against background resume spikes
    const dt = Math.min(delta, 0.05);

    // Apply decaying touch impulse + calm orbital tumble
    const imp = touchImpulseRef.current;
    _deltaQuat.setFromAxisAngle(_axis, dt * (0.7 + Math.abs(imp.vx) * 0.004));
    groupRef.current.quaternion.premultiply(_deltaQuat).normalize();
    groupRef.current.position.y = Math.sin(state.clock.elapsedTime * 1.4) * 0.14;

    imp.vx *= Math.exp(-4.5 * dt);
    imp.vy *= Math.exp(-4.5 * dt);
  });

  return (
    <group ref={groupRef}>
      <mesh>
        <icosahedronGeometry args={[1.05, 1]} />
        <meshStandardMaterial color="#10b981" roughness={0.22} metalness={0.82} />
      </mesh>
      <mesh scale={1.18}>
        <icosahedronGeometry args={[1.05, 1]} />
        <meshBasicMaterial color="#6ee7b7" wireframe transparent opacity={0.35} />
      </mesh>
    </group>
  );
}

export function SafeNativeThreeStage() {
  const [isActive, setIsActive] = useState(AppState.currentState === 'active');
  const pausedRef = useRef(false);
  // Keep pointer velocities strictly in JS refs — NEVER read Reanimated SharedValue in useFrame!
  const touchImpulseRef = useRef({ vx: 0, vy: 0 });

  useEffect(() => {
    const sub = AppState.addEventListener('change', (next) => {
      const active = next === 'active';
      pausedRef.current = !active;
      setIsActive(active);
    });
    return () => sub.remove();
  }, []);

  return (
    <View style={styles.stageContainer}>
      <Canvas
        dpr={[1, 2]}
        frameloop={isActive ? 'always' : 'never'}
        camera={{ position: [0, 0.3, 4.2], fov: 46 }}
        onCreated={({ gl }) => {
          // Suppress EXGL unsupported pixelStorei parameter log flood
          const rawCtx = gl.getContext() as WebGLRenderingContext & {
            pixelStorei: (pname: number, param: number) => void;
          };
          const origPixelStorei = rawCtx.pixelStorei.bind(rawCtx);
          rawCtx.pixelStorei = (pname: number, param: number) => {
            if (pname === rawCtx.UNPACK_FLIP_Y_WEBGL) {
              origPixelStorei(pname, param);
            }
          };
        }}
      >
        <ambientLight intensity={0.5} />
        <directionalLight position={[3, 4, 4]} intensity={2.4} />
        <pointLight position={[-3, -2, 2]} intensity={14} color="#34d399" />
        <HoloCrystalCore pausedRef={pausedRef} touchImpulseRef={touchImpulseRef} />
      </Canvas>

      {/* Mount React Native overlay AFTER <Canvas> cleanly instead of relying on Android zIndex */}
      <View pointerEvents="box-none" style={styles.overlayHud}>
        <Pressable
          onPress={() => {
            touchImpulseRef.current.vx = 650;
          }}
          style={styles.hudBtn}
        >
          <Text style={styles.hudBtnText}>Spin 3D Core</Text>
        </Pressable>
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  stageContainer: {
    flex: 1,
    borderRadius: 24,
    overflow: 'hidden',
    backgroundColor: '#050806',
  },
  overlayHud: {
    ...StyleSheet.absoluteFillObject,
    justifyContent: 'flex-end',
    padding: 16,
  },
  hudBtn: {
    alignSelf: 'center',
    paddingHorizontal: 18,
    paddingVertical: 10,
    borderRadius: 999,
    backgroundColor: 'rgba(16, 185, 129, 0.2)',
  },
  hudBtnText: {
    color: '#ffffff',
    fontWeight: '600',
  },
});
```

---

## 4. Bundled Assets, Textures & Touch Controls Without `expo-three`

1. **Texture Loading (Safe for Android Standalone APKs)**: Do not use `expo-three` (stale API calling removed `THREE.sRGBEncoding`). Resolve with `expo-asset`:
   ```ts
   import { Asset } from 'expo-asset';
   import * as THREE from 'three';

   export async function loadNativeColorTexture(modId: number): Promise<THREE.Texture> {
     const asset = Asset.fromModule(modId);
     if (!asset.localUri) await asset.downloadAsync();
     const tex = await new THREE.TextureLoader().loadAsync(asset.localUri || asset.uri);
     tex.colorSpace = THREE.SRGBColorSpace;
     tex.needsUpdate = true;
     return tex;
   }
   ```
2. **Orbit Controls in RN**: Wrap `<Canvas>` in `<View {...events}>` using `r3f-native-orbitcontrols` (`const [OrbitControls, events] = useControls()`) rather than `@react-three/drei`'s browser `OrbitControls`.
3. **Android `GLView` Border Clipping**: Hardware `TextureView` surfaces sometimes bypass `borderRadius` on older drivers. When rendering rounded-rect 3D cards or canvases, clip with rounded SDF alpha in background fragment shaders or blend outer edge fade smoothly into the parent card surface color.
4. **Raw `GLView` Fallback Cleanup**: When using raw `expo-gl` `<GLView onContextCreate={...} msaaSamples={0} />` without R3F, store the `requestAnimationFrame` ID, call `cancelAnimationFrame(rafId)` on unmount, always end ticks with `gl.flush(); gl.endFrameEXP();`, and call `GLView.destroyContextAsync(exgl)` for headless contexts.
