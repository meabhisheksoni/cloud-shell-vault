---
name: web-craft
description: >-
  Unified futuristic Web domain router for landing pages, agency sites, Next.js/React/HTML UI,
  Three.js/WebGPU 3D scroll worlds, interactive isometric mechanical explainers, GSAP ScrollTrigger
  choreography, 2D motion, and Playwright/Chrome QA audits. Web only; never use for React Native
  or Expo mobile apps (use rn-3d-motion-architect or rn-anatomy instead).
license: MIT
---

# Web-Craft: Futuristic Website & 3D Web Domain

Single entry-point (`/web-craft`) orchestrating curated Web specialists stored inside `library/`. Keeps heavy Web packs isolated from mobile app contexts and avoids multi-skill rule conflicts.

## 1. Mandatory Pre-Flight & Isolation Gates

1. **Web Platform Only**: Inspect `package.json` or the user's request before loading modules. If targeting React Native, Expo, or Android/iOS native views, **STOP** and hand off to `rn-3d-motion-architect` or `rn-anatomy`.
2. **Closed Specialist Pool**: Use ONLY the modules inside `library/` (and existing global `hallmark` strictly for its optional `sloplint.mjs` check if requested). Never pull unrelated external 2D design packs into this workflow.
3. **Chunked Read Mandate**: Both `library/taste-skill/SKILL.md` (`~31 KB`) and `library/anatomy/SKILL.md` (`~34 KB`) exceed Antigravity's `24,000`-byte preload boundary. Always read large specialist files in chunked `StartLine`/`EndLine` slices (`<= 200` lines per read) so zero craft rules or verification gates are missed.
4. **Conflict & Budget Guard**: Read [architecture-conflict-rules.md](references/architecture-conflict-rules.md) whenever combining layout, scroll timelines, WebGL, and UI micro-interactions on the same page.

---

## 2. Intent-to-Specialist Dispatch Table

Identify the user's primary need (or multi-layer needs) and load ONLY the matching modules:

| User Goal / Layer | Read Next (Relative to `web-craft/`) | Primary Role & Scope |
|---|---|---|
| **Full Futuristic Website / Landing Page** (`x.ai`, `figma.com` tier layout, copy, palettes, dark/light tokens) | `library/taste-skill/SKILL.md` + `library/taste-skill/references/effects-usage.md` | **Primary Art Director & Page Architect**. Controls section sizing, dials (`DESIGN_VARIANCE`, `MOTION_INTENSITY`, `VISUAL_DENSITY`), anti-slop rules, and Chrome finish gate (`scripts/gate.mjs`). |
| **3D WebGL / WebGPU / Scroll Worlds** (`three/webgpu`, TSL `Fn()` shaders, bloom, R3F v9, scroll camera journeys) | `library/threejs-web/cloudai-threejs/threejs-fundamentals.md`, `threejs-shaders.md`, `threejs-postprocessing.md`, `threejs-react-three-fiber.md`, `library/threejs-web/webgpu-threejs-tsl/SKILL.md`, `library/threejs-web/mengto-scroll-shaders/build-threejs-scroll-worlds.md` | **Modern `r186+` / WebGPU 3D Engine**. Prevents deprecated APIs (`Clock`, `sRGBEncoding`, `RGBELoader`), handles post-processing (`EffectComposer`), and isolates 3D `<canvas>` worlds cleanly inside `taste-skill` slots. |
| **Shader & Futuristic FX Accents** (liquid metal borders, particle dissolve, wireframe scan reveals, shader cursor trails) | `library/threejs-web/mengto-scroll-shaders/` (`liquid-metal-border.md`, `hover-particle-dissolve.md`, `build-wireframe-scan-reveal.md`, `webgl-landing-steering.md`, `add-shader-cursor-trail.md`) | **Targeted FX Cookbooks**. Apply selectively within `taste-skill`'s 4-WebGL-context budget; strip any generic icon/image rules that clash with `taste-skill`. |
| **Interactive Isometric Mechanical Explainers** (cutaway machines, pin-tumbler locks, firing engines, physics diagrams) | `library/anatomy/SKILL.md` + `library/anatomy/references/` (`craft.md`, `kit.md`, `webgl.md`, `motion.md`, `react.md`) | **Physical Metaphor Engine**. Builds 40–150+ part 4-tone isometric SVG + `gl.mjs` shader rigs with `kit/audit.mjs` clearance checks. |
| **Cinematic Scroll Storytelling** (Lenis smooth scroll, pinned chapters, scrubbed sections, React `useGSAP`) | `library/gsap-skills/` (`gsap-core`, `gsap-scrolltrigger`, `gsap-timeline`, `gsap-react`, `gsap-performance`) + `library/threejs-web/mengto-scroll-shaders/cinematic-gsap-lenis-motion-system.md` | **Scroll & Timeline Conductor**. Enforces `gsap.ticker.lagSmoothing(0)`, Lenis RAF sync, and `useGSAP()` cleanup. |
| **2D UI Controls, Springs & Choreography** (buttons, drawers, staggered cards, Anime.js v4, Next.js view transitions) | `library/emil-web/` (`animate`, `choreograph`, `gestures`, `mobile-native`, `review-animations`) + `library/freshtech-web/animejs.md` + `library/qa-critics/vercel-web/react-view-transitions.md` | **Tactile UI Micro-Interactions**. Enforces sub-300ms restraint on frequent UI chrome, interruption safety, and mobile web viewport/touch fixes. |
| **Interactive Rive / Spline / Page Transitions** | `library/freshtech-web/` (`rive-interactive.md`, `spline-interactive.md`, `barba-js.md`) | **External Runtime Embeds**. Use when embedding `.riv` state machines, Spline scenes, or Barba transitions. |
| **Visual QA, Layout Stress, Accessibility & FPS Testing** | `library/qa-critics/jury/SKILL.md` + `library/qa-critics/vercel-web/web-design-guidelines.md` + `library/taste-skill/scripts/` (`consistency.mjs`, `perf.mjs`, `gate.mjs`) + `library/anatomy/scripts/` (`capture.mjs`, `lines.mjs`) | **Blind Verification Gates**. Measures `1440`/`1024`/`768`/`390` responsive screenshots, LCP/CLS/FPS, axe-core contrast, reduced motion, and geometry alignment. |

---

## 3. Execution Sequence

1. **Classify Brief & Tech Stack**: Confirm static HTML, Vite/React, Next.js (`output: 'export'`), or Astro.
2. **Pick Single Page Owner**: Let `library/taste-skill` own layout, typography scale, spacing, and colour tokens. Never mix competing full-page layout generators in the same build.
3. **Mount Specialist Layers**: Inject `threejs-web`, `anatomy`, `gsap-skills`, or `emil-web` inside their designated sections without violating WebGL limits (`<= 4` active contexts) or React cleanup rules (`useGSAP`, GPU `dispose()`).
4. **Verify Over Real Local HTTP + Headless Browser**:
   - Serve built output (`dist/` / `out/`) locally.
   - Run `taste-skill` scripts (`copy-lint.mjs`, `consistency.mjs`, `perf.mjs`, `gate.mjs`), `anatomy/scripts/lines.mjs` (if an Anatomy figure exists), and/or `qa-critics/jury` on desktop `1440` and throttled mobile `390`.
   - Fix reported layout, contrast, shader, or FPS failures before declaring done.
