/**
 * Tier 2 Skia bridge for rn-anatomy (`@shopify/react-native-skia`).
 * Converts `iso.ts` geometry & `wheresryan22/anatomy` `GLSL_ISO` projection
 * uniforms to Skia PathBuilder / PictureRecorder / SkSL RuntimeShader primitives.
 */
import type { Camera } from './iso';

export interface SkiaIsoUniforms {
  uOrigin: [number, number];
  uK: number;
  uCam: [number, number, number, number];
}

const RAD = Math.PI / 180;

/** Computes camera uniforms compatible with SkSL isometric shader fragments. */
export function skslCameraUniforms(cam: Camera, origin: [number, number], scale: number): SkiaIsoUniforms {
  const a = cam.azimuth * RAD;
  const e = cam.elevation * RAD;
  return {
    uOrigin: [origin[0], origin[1]],
    uK: scale * Math.sqrt(1.6),
    uCam: [Math.sin(a), Math.cos(a), Math.sin(e), Math.cos(e)],
  };
}

/**
 * Reusable SkSL isometric projection & FBM noise header (adapted from
 * wheresryan22/anatomy `GLSL_ISO` for Shopify Skia `Skia.RuntimeEffect.Make`).
 */
export const SKSL_ISO_PRELUDE = `
uniform vec2 uOrigin;
uniform float uK;
uniform vec4 uCam;
uniform float uTime;

vec2 isoProject(vec3 p) {
  return uOrigin + uK * vec2(
    p.x * uCam.x - p.y * uCam.y,
    (p.x * uCam.y + p.y * uCam.x) * uCam.z - p.z * uCam.w
  );
}

vec3 onIsoFloor(vec2 pt, float h) {
  vec2 q = (pt - uOrigin) / max(uK, 1e-5);
  float b = (q.y + h * uCam.w) / max(abs(uCam.z), 1e-5);
  return vec3(q.x * uCam.x + b * uCam.y, -q.x * uCam.y + b * uCam.x, h);
}

float hash12(vec2 p) {
  vec3 q = fract(vec3(p.xyx) * 0.1031);
  q += dot(q, q.yzx + 33.33);
  return fract((q.x + q.y) * q.z);
}

float noise2(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
    mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x),
    f.y
  );
}

float fbm2(vec2 p) {
  float s = 0.0;
  float a = 0.5;
  for (int i = 0; i < 4; i++) {
    s += a * noise2(p);
    p = p * 2.07 + vec2(17.1, 9.2);
    a *= 0.5;
  }
  return s / 0.9375;
}
`;
