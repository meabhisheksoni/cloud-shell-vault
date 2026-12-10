# Three.js Materials, Physical Lighting, Post-Processing & Mobile GPU Budgets

> Targets Three.js `r186+` (`WebGLRenderer`, `@react-three/fiber/native`, and `WebGPURenderer` equivalents). Covers PBR materials, ORM channel mapping, physical lights, shadow bias fixing, `EffectComposer` pass chains, and mobile fill-rate budgets.

## 1. Choosing PBR Materials & Mobile GPU Cost

| Material | Lighting Model | Use Case | Mobile GPU Cost |
|---|---|---|---|
| `MeshBasicMaterial` | Unlit | Wireframes, glow halos, particles, baked UI sprites | Lowest (`1x`) |
| `MeshMatcapMaterial` | Baked sphere lookup | Metallic/glass look with **zero scene lights** | Very Low (`1.2x`) |
| `MeshStandardMaterial` | PBR metal/rough | Standard cards, architectural objects, tokens | Medium (`2x`) |
| `MeshPhysicalMaterial` | PBR + clearcoat, iridescence, sheen, transmission | Premium glass/metallic foil cards | High (avoid `transmission > 0` on budget mobile!) |

### Mandatory Texture Color-Space & ORM Packing Rules
- **Color data textures** (`map`, `emissiveMap`, `specularMap`, `sheenColorMap`, LDR `matcap`): MUST set `tex.colorSpace = THREE.SRGBColorSpace` (without it, albedo renders milky/washed out!).
- **Scalar / linear data textures** (`normalMap`, `roughnessMap`, `metalnessMap`, `aoMap`, `displacementMap`, `alphaMap`): Keep default `NoColorSpace`.
- **glTF Packed ORM Texture**: Three.js samples `aoMap` (Red), `roughnessMap` (Green), and `metalnessMap` (Blue) from the same texture. When pairing `metalnessMap` or `roughnessMap`, keep scalar `metalness = 1.0` and `roughness = 1.0` because Three multiplies the scalar by the sampled channel (`0` scalar zeroes out the entire map!).
- **Transmission & DoubleSide Draw-Call Trap**:
  - Any `transparent: true` material with `side: THREE.DoubleSide` issues **2 draw calls** per mesh (backfaces then frontfaces) unless you pass `forceSinglePass: true`.
  - Any `MeshPhysicalMaterial` with `transmission > 0` renders **every opaque object in the scene a second time** into an offscreen transmission buffer. On Android/iOS, fake glossy glass using high `metalness`/`clearcoat` + low `opacity` instead of real refractive `transmission` unless budgeted explicitly!

### Foil & Iridescence Setup Without Transmission Cost
```ts
const premiumFoilMat = new THREE.MeshPhysicalMaterial({
  color: 0x064e3b,
  metalness: 0.72,
  roughness: 0.24,
  clearcoat: 0.85,
  clearcoatRoughness: 0.14,
  iridescence: 0.45,
  iridescenceIOR: 1.38,
});
```

---

## 2. Physical Light Units, Shadows & Procedural Environment Lighting

In Three r155+, `PointLight` and `SpotLight` use **physical candela** with inverse-square falloff (`decay = 2`), so small values like `intensity = 1.5` look black at 4 units (`1.5 / 16`!).

| Light | Units & Typical Values | Shadow Support | Key Rule |
|---|---|---|---|
| `HemisphereLight(sky, ground, int)` | Multiplier (`0.5–1.2`) | No | Cheap outdoor ambient gradient fill |
| `DirectionalLight(color, int)` | Multiplier (`1.5–4.0`) | Yes | Shines from `position` toward `target.position`; add `light.target` to `scene` if moving target! |
| `PointLight(color, int, dist, decay=2)` | Candela (`50–800`) or `.power` lumens | Yes (6 cube faces — expensive!) | Set `distance` cutoff; avoid `castShadow` on mobile point lights |
| `SpotLight(color, int, dist, angle, penumbra, decay=2)` | Candela (`120–1000`) | Yes | `angle <= Math.PI / 2`; `penumbra` `0.3..0.6` softens edge |
| `RectAreaLight` | Nits | No | Needs `RectAreaLightUniformsLib.init()` once on `WebGLRenderer`; lights `Standard`/`Physical` only |

### Clean Directional Shadows Without Acne or Clipping
```ts
const sun = new THREE.DirectionalLight(0xfff8f0, 2.8);
sun.position.set(4, 8, 5);
sun.castShadow = true;
// Keep shadow frustum tight around active cards so 1024px texels stay sharp!
sun.shadow.mapSize.set(1024, 1024);
sun.shadow.camera.near = 1;
sun.shadow.camera.far = 25;
sun.shadow.camera.left = -4;
sun.shadow.camera.right = 4;
sun.shadow.camera.top = 4;
sun.shadow.camera.bottom = -4;
sun.shadow.bias = -0.0005;      // Eliminates surface stripe acne
sun.shadow.normalBias = 0.02;   // Offsets thin geometry cleanly
```

### Procedural Zero-Network Studio Reflections (`PMREMGenerator` / Drei `Lightformer`)
Avoid shipping heavy 10MB `.hdr` files inside mobile APKs when crisp specular reflections are needed on metallic cards:
- In **R3F**, render `<Environment resolution={128}>` containing `<Lightformer>` strips (bakes reflections once into an env cube map!).
- In **Vanilla Three.js**, bake `RoomEnvironment` (`three/addons/environments/RoomEnvironment.js`) once:
  ```ts
  import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
  const pmrem = new THREE.PMREMGenerator(renderer);
  const envTarget = pmrem.fromScene(new RoomEnvironment(), 0.04);
  scene.environment = envTarget.texture;
  pmrem.dispose();
  ```

---

## 3. Post-Processing Pass Order & Selective Bloom

Composer internal buffers operate in **linear color space**. `OutputPass` applies `renderer.toneMapping` + sRGB conversion once at the end!

### Correct Linear-to-sRGB Pass Chain (`WebGLRenderer`)
1. `RenderPass(scene, camera)`
2. Linear effects (`UnrealBloomPass`, `SSAOPass`, outline passes)
3. `SMAAPass()` (antialias before tonemapping if needed)
4. **`OutputPass()`** (applies toneMapping + `SRGBColorSpace`)
5. (`FXAAPass()` only *after* `OutputPass`, if used instead of SMAA)

```ts
import { EffectComposer } from 'three/addons/postprocessing/EffectComposer.js';
import { RenderPass } from 'three/addons/postprocessing/RenderPass.js';
import { UnrealBloomPass } from 'three/addons/postprocessing/UnrealBloomPass.js';
import { OutputPass } from 'three/addons/postprocessing/OutputPass.js';

// Always configure pixelRatio & HalfFloat MSAA renderTarget cleanly
renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
const rt = new THREE.WebGLRenderTarget(width, height, {
  type: THREE.HalfFloatType,
  samples: 2, // Keep samples <= 2 on mobile GPUs
});
const composer = new EffectComposer(renderer, rt);
composer.setSize(width, height);
composer.addPass(new RenderPass(scene, camera));
composer.addPass(new UnrealBloomPass(new THREE.Vector2(width, height), 0.75, 0.35, 0.88));
composer.addPass(new OutputPass());
```
> **Composer Resize Rule**: On resize, call `camera.aspect = w / h; camera.updateProjectionMatrix(); renderer.setSize(w, h); composer.setSize(w, h);` — never manually resize individual passes.

### Mobile GPU Budget Checklist (`renderer.info`)
Log after `render()` during development:
- **`renderer.info.render.calls`**: Keep `<= 40–60` on mobile (`<= 150` desktop). Batch static parts with `BufferGeometryUtils.mergeGeometries`, batch dynamic repeats with `InstancedMesh` / `BatchedMesh`.
- **`renderer.info.memory.geometries` & `.textures`**: Watch across mount/unmount cycles — climbing counts prove missed `.dispose()` leaks!
- **Pixel Fill-Rate Budget**: Capping DPR at `1.5–2.0` (`dpr={[1, 2]}`) avoids catastrophic fragment fill drops on `450+ PPI` Android screens.
