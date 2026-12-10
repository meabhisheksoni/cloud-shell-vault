# Geometry, Lathes, Tubes, and Clearance Audits for React Native

Use `kit/iso.ts` first for standard orthographic solids (`box`, `cylinder`, `prism`, `sphere`, `coil`, `ticks`, `ringFront`). Reach for procedural lathe surfaces, swept curved tubes, and geometric clearance audits only when building dense machinery such as engines, manifolds, turbo pumps, or braided hoses.

## 1. Existing Primitives in `kit/iso.ts`

Before writing custom 3D mesh loops, verify whether `kit/iso.ts` already covers the part:

| Export | Use Case | Output |
|---|---|---|
| `camera(spec)` / `fitView` / `aspectOf` | Deterministic orthographic projection calibrated to a bounding box | `Camera` transform (`project`, `dir`, `scale`) |
| `box`, `cylinder`, `prism`, `sphere` | Rigid housings, shafts, pistons, fasteners, valves | Faceted faces + outer silhouette path |
| `coil` | Helical springs and solenoids with front/back occlusion | Back/front polyline segments |
| `ticks`, `ringFront` | Dial graduations and front-facing collar rings | Tick segments and clipped front arc |
| `planeMatrix(P, plane)` + `OnPlane` | Decals, circuit traces, needle dials pinned onto a box face | 2D-in-3D affine matrix for Skia `concat` or SVG `matrix` |
| `silhouette`, `halo`, `lightOf` | Outer edge crispness and directional shading across planes | SVG/Skia path strings and normalized light vector |

**Viewport note:** `kit/iso.ts` uses pure TypeScript floating-point math with zero `document` or `window` references, so the exact same projection runs inside Reanimated worklets, Jest tests, and Node build scripts.

## 2. Porting Lathe Surfaces (`wheresryan22/anatomy` `lathe.mjs` Pattern)

For turned cylindrical parts (nozzles, bells, stepped spindles, turbine housings) where `cylinder()` is too blocky:

1. Define the axis orthonormal basis `(a, u, v)` using `frameAlong(origin, axis)`:
   - Pick `helper = Math.abs(axis[2]) > 0.9 ? [1, 0, 0] : [0, 0, 1]`.
   - Compute `u = unit3(cross3(helper, axis))` and `v = cross3(axis, u)`.
2. Sample surface points along arc length `s` and circumference angle `angle`:
   ```ts
   p(s, angle) = origin + a * s + r(s) * (cos(angle) * u + sin(angle) * v)
   ```
3. **Avoid tone-band staircases (`wobble`):** Never smooth a sparse knot array with generic splines that flatten or reverse `dr/ds`. Supply an analytic radius curve `r(s)` and derivative `dr/ds` so highlight/shadow contour bands stay smooth.
4. Compute lighting per facet via `dot3(unit3(normal), lightOf(P))` quantized into discrete bands (`[0, 0.2, 0.42, 0.62]`) to preserve crisp anodized/brushed illustrator cel-shading instead of muddy Gouraud gradients.
5. **Rendering rule on RN:**
   - Rigid turned part (`<= 30` bands total in screen): pre-compute SVG paths once at mount inside `useMemo` and wrap in `<Animated.View collapsable={false}>`.
   - Rotating or morphing lathe (`> 30` faceted bands): push band vertices into `Skia.PathBuilder.Make()` inside a `usePicture` worklet (`canvas.drawPath(path, kit.fill)`). Pre-allocate builders once outside `draw()` and call `builder.rewind()` or pre-bake static lathes into an `SkPicture` / offscreen image cache per camera angle.

## 3. Porting Swept Curved Tubes (`wheresryan22/anatomy` `tube.mjs` Pattern)

Use a swept 2D profile along screen-projected spine frames rather than expensive 3D cylinder strips when drawing fuel lines, hydraulic hoses, or ribbon harnesses:

1. Compute 3D spline centerline points (cubic Bezier or circular arc elbows) and project through `P.project(pt)` to obtain screen points `p` plus 2D unit edge normals `(nx, ny)` and projected radius `half`.
2. Build parallel offset boundaries for fill body, specular highlight strip (`+0.44 * towardLight`), and shadow strip (`-0.62 * towardLight`) using `sideOf(frames)`:
   - Always clamp tight turns so turn radius exceeds `half` (`radius >= 1.5 * half`). Tighter turns cause screen-space self-overlap cusps where the ribbon folds onto itself.
   - Start curved runs cleanly out of an elbow fitting or collar facing across the viewer, never straight toward the camera (`dot(tangent, viewOf(P))` close to `1`).
3. **Animation performance rule:**
   - Never animate `d` path strings at 60 FPS across the RN bridge on `react-native-svg`.
   - In Skia Tier 2, compute centerline control points inside a UI-thread worklet, rebuild the ribbon `SkPath` into a pre-allocated `SkPathBuilder`, or animate endpoints with `matrix` / `transform` when the tube itself stays rigid during an explode transition.

## 4. Many Repeating Fasteners or Vent Dots: `<Atlas>`

When an exploded diagram displays dozens or hundreds of bolts, rivets, cooling fins, or particle dots:
- Up to ~40 static bolts: SVG `Dots` or Skia `drawCircle` inside one `SkPicture`.
- More than ~40 animated rivets, particles, or instanced sprites: render the master bolt once into an offscreen `SkImage` (per theme) and draw all instances in a **single draw call** via `canvas.drawAtlas(sheet, srcs, xforms, kit.fill)` with pre-allocated `SkRSXform` instances (or declarative `<Atlas>` + `useRSXformBuffer`). Dispose cached offscreen images when theme changes.

## 5. Offline Node Geometric Clearance Audits

Before trusting a complex multi-pipe or multi-layer exploded diagram on a phone, run geometric sanity checks in Node (pure TS/ESM math using the exact same `iso.ts` + tube math files):

- **Tube clearance (`through` / `close`):** Verify non-adjacent tubes keep `>= 1.5 * radius` clearance both assembled (`explode = 0`) and separated (`explode = 1`), and at sampled stagger intermediate timestamps (`t = 0.05..0.95`).
- **Terminal seating (`loose ends`):** Confirm every tube endpoint lands on its boss center within tolerance along the boss normal and moves with the mounting assembly when exploded.
- **Line ends check:** No decorative rib, seam groove, or tick mark may terminate mid-face floating in space. Connect seam lines corner-to-corner using `planeMatrix`, or terminate ticks flush on a scale edge.
- **Painter's order check (`depth order`):** Validate layer `order` indices monotonically front-to-back relative to `viewOf(P)` across the entire explode range so rear pipes never punch in front of foreground housings mid-spring.
