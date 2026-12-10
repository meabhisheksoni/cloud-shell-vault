# Web-Craft Conflict Arbitration & Engineering Guardrails

Co-installing multi-repo Web skills triggers rule substitution unless layer boundaries stay strict. Follow these overrides whenever combining modules inside `web-craft`.

## 1. Layout & Art Direction Precedence
- **Single Page Owner**: `library/taste-skill` owns page macrostructure, section height (1–2 screens at `1440x900`), colour tokens, copy rules (`60–80` words/screen), and `scripts/gate.mjs`.
- **Optional `hallmark` Audit Only**: Global `hallmark` overlaps `taste-skill` on layout dealing. Only invoke `hallmark/scripts/sloplint.mjs` as a read-only lint pass if explicitly desired; never run both page planners simultaneously.
- **No Unchecked 3D Over Non-Tech Pages**: Respect `taste-skill` `references/effects-usage.md` (`tech`, `software`, `gaming`, `AI`, hardware products get WebGL/3D worlds; hospitality/shops use photography + type moments unless the user explicitly overrides for a custom art piece).

## 2. Three.js `r186+` & WebGPU/TSL Ground Rules (`library/threejs-web`)
- **Modern APIs Only**: Prefer `THREE.Timer` (not deprecated `THREE.Clock`), `outputColorSpace = THREE.SRGBColorSpace` (not `sRGBEncoding`), `HDRLoader` (not `RGBELoader`), and WebGPU `three/webgpu` + `three/tsl` `Fn()` nodes when targeting WebGPU pipelines.
- **Strict GPU Hygiene**: Cap simultaneous live WebGL contexts at `<= 4` (`perf.mjs` limit). Always provide static fallback frames for `prefers-reduced-motion: reduce` and dispose geometries, materials, textures, and `EffectComposer` targets on unmount.
- **MengTo Strip Rule**: From `mengto-scroll-shaders/`, adopt camera chapter ledgers, scroll conductors, and GLSL/shader surface effects. Ignore any contradictory copy, Iconify/Aura stock rules that conflict with `taste-skill`.

## 3. Scroll Timelines (`gsap-skills`) vs UI Micro-Motion (`emil-web`)
- **Scope Separation**:
  - `gsap-skills` + `cinematic-gsap-lenis-motion-system.md` govern hero entrances, pinned chapters, scroll-scrubbed timelines, and Lenis RAF sync (`gsap.ticker.lagSmoothing(0)`, cleaned up via React `useGSAP()`).
  - `emil-web` (`animate`, `choreograph`, `gestures`, `mobile-native`) governs interactive product controls, drawers, tabs, popovers, and mobile-web touch hygiene (`@media (hover: hover) and (pointer: fine)`, `100dvh`/`100svh`, `-webkit-tap-highlight-color: transparent`, sub-300ms UI crispness).
- **Never Fight Over One Element**: Never attach both GSAP scroll-scrubbed transforms and Framer/CSS transitions to the same DOM node. Wrap the scrubbed group in an outer container and animate interactive hovers/presses on an inner child.

## 4. Interactive Mechanical Explainers (`library/anatomy`)
- When embedding a `wheresryan22/anatomy` machine inside a React/Next.js site, follow `library/anatomy/references/react.md`: static geometry lives in server-safe geometry modules (`draw.tsx`) with stable React keys, and only moving joints/readouts run client-side (`live.tsx`).
- Keep `anatomy` WebGL layers (`kit/gl.mjs`) counted inside the page's 4-context WebGL ceiling.

## 5. Blind Post-Build Verification Chain
1. Static build (`npm run build` / Next `output: 'export'`).
2. `taste-skill` automated checks (`copy-lint.mjs`, `consistency.mjs`, `perf.mjs`, `gate.mjs`).
3. If `anatomy` figure included: `node build.mjs --audit`, `scripts/lines.mjs`, and joint PNG inspection via `scripts/capture.mjs`.
4. Optional full blind evaluation via `library/qa-critics/jury/SKILL.md` (`1440` desktop + `390` throttled mobile + `axe-core` accessibility + `FPS`/`CLS`).
