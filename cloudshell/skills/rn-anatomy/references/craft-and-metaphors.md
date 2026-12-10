# Craft & Physical Metaphors (`rn-anatomy`)

An `rn-anatomy` figure explains an abstract software, hardware, or mathematical concept by building a **working physical machine** inside a mobile card, letting the user drive it directly by touch.

## 1. The Core Law
**The machine is the explanation.** Zero text labels inside the drawing (`react-native-svg` `<Text>` ignores font scaling and TalkBack). Put titles, readouts, hints, and captions in native RN `<Text>` inside `ApparatusFrame` (`kit/figure.tsx`).

| Software / App Idea | Physical Isometric Metaphor |
|---|---|
| Value easing / spring | Carriage pulled by a coil spring through an oil dashpot |
| Rate limiter / token bucket | Glass magazine feeding balls through a timed mechanical gate |
| Fling / scroll momentum | Heavy flywheel with an adjustable brake pad |
| Virtualized list recycling | Belt of trays passing a window, re-indexed behind the casing |
| Cache hit vs miss | Pigeonhole sorter checked before walking back to the deep archive |
| Electrical / utility relay | Solenoid breaker with copper busbars, dial meter, and plunger lock |

## 2. Four-Grey + Single-Accent Tone System (`kit/tones.ts`)
Never hardcode flat hex pastels. Mix four tonal steps between `palette.card` and `palette.ink`, reserving `palette.accent` strictly for **one focal mechanism** (`lit`):

| Tone | Structural Purpose |
|---|---|
| `ground` | Cast shadow and floor halo |
| `lo` | Base plates, rubber feet, trays, deep recesses |
| `mid` | Static housings, frames, pillars, brackets |
| `hi` | Moving mechanical fittings: rods, knobs, carriages, rollers |
| `lit` | **One focal subject only** — the active piston, dial needle, or ball/plasma |

Light always shines from upper-left (`lightOf(cam, normal)` in `kit/iso.ts`), keeping top planes brightest, left sides medium, and right faces darkest. Keep every part seated on a host face (screws on plates, knobs on bosses, posts on feet) so nothing floats in mid-air at `4x` zoom.

## 3. Complexity Budgets for Mobile Screens
Phone screens execute on an `8.3ms` (`120Hz`) or `16.6ms` (`60Hz`) budget. Name the tier before designing:

- **Sketch (`15–35` parts, `<= 250` paths):** Best for onboarding cards or inline settings badges (`Tier 1 SVG` or `Tier 2 Skia`).
- **Figure (`40–80` parts, `8–14` depth layers):** Default interactive explainer card. Use `Tier 1` ONLY if all moving parts translate/rotate rigidly in `Animated.View` layers; use `Tier 2 Skia` if `> 30` parts animate or cables deform.
- **Showpiece (`80–150+` parts, cutaways, lathe vessels, tubes, shaders):** **Mandates `Tier 2 Skia` (`SkPicture` + `RuntimeShader`)**. Never drive 150 SVG `<Path>` mutations in `react-native-svg` on Android.

## 4. Cutaways & Painter's Order
- **Painter's Order (`No Hardware Z-Buffer` in SVG/2D Skia):** Sort back-to-front cleanly: floor halo -> rear housing -> moving element inside cavity -> front casing / glass rim.
- **Depth Splitting:** If a token moves from inside a gate onto an outer chute, render it in two layers (clipped/masked behind casing while inside, drawn over the chute once past the slot) so nothing passes through a solid wall.
- **Camera Framing:** Fit `fitView(CAMERA, EXTENT, w, h)` to **`EXTENT`** (the widest pose across all exploded/animated bounds) so moving rods never clip outside the canvas.
