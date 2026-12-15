/** WebGL 1 shaders for the Forest scene. Premultiplied alpha throughout. */

/**
 * Every layer is a grid of points over the picture. `uT` turns picture space into screen space.
 * Bending layers move their points: the further a point is from where the layer is fixed, the
 * more it moves (a lever), with a faster, smaller second wobble for the leaves.
 */
export const VERT = `
attribute vec2 aUv;
uniform vec4 uT;
uniform vec2 uAnchor;
uniform float uReach;
uniform float uKind;     // 0 flat, 1 branch, 2 plant
uniform float uBend;     // main swing, in picture widths
uniform float uBend2;    // second, faster wobble
uniform float uTime;
varying vec2 vUv;
varying float vW;
const float ASPECT = __A__;
void main() {
  vec2 p = aUv;
  float w = 0.0;
  if (uKind > 0.5 && uKind < 1.5) {
    vec2 d = vec2((p.x - uAnchor.x) * ASPECT, p.y - uAnchor.y);
    w = clamp(length(d) / uReach, 0.0, 1.0);
  } else if (uKind > 1.5) {
    w = clamp((uAnchor.y - p.y) / uReach, 0.0, 1.0);
  }
  float lever = w * w;
  p.x += uBend * lever + uBend2 * sin(w * 5.5) * w;
  // A swinging tip also rises a little (it travels on an arc), a plant's tip dips.
  p.y += (uKind < 1.5 ? -1.0 : 0.6) * abs(uBend) * 0.35 * lever * ASPECT;
  vUv = aUv;
  vW = w;
  gl_Position = vec4(p.x * uT.x + uT.z, uT.w - p.y * uT.y, 0.0, 1.0);
}`;

const HEAD = `precision mediump float;
varying vec2 vUv;
varying float vW;
uniform sampler2D uTex;
uniform float uAlpha;
uniform float uTime;
`;

/** Plain layer, with optional mirrored scrolling (clouds, mist) and leaf flutter. */
export const FRAG_LAYER =
  HEAD +
  `uniform float uScroll;
uniform float uMirror;
uniform float uFlutter;
float tri(float x) { return abs(mod(x, 2.0) - 1.0); }
void main() {
  vec2 uv = vUv;
  if (uMirror > 0.5) uv.x = tri(uv.x + uScroll);
  float f = uFlutter * vW;
  uv += f * vec2(
    sin(uv.y * 61.0 + uTime * 5.3 + uv.x * 23.0) + 0.6 * sin(uv.x * 97.0 - uTime * 7.9),
    cos(uv.x * 53.0 + uTime * 4.7 - uv.y * 31.0) + 0.6 * cos(uv.y * 89.0 + uTime * 6.1));
  vec4 c = texture2D(uTex, uv);
  gl_FragColor = c * uAlpha;
}`;

/** Water: waves travelling towards the viewer, sparkles, and (dark) a waterfall. */
export const FRAG_WATER =
  HEAD +
  `uniform float uRipple;
uniform float uGlint;
uniform vec3 uTint;
uniform vec4 uFall;      // x0 y0 x1 y1, zero size when there is none
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
             mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void main() {
  vec2 uv = vUv;
  vec2 u = uv * vec2(__KX__, __KY__);   // pattern coordinates: the same size in pixels on every picture
  vec4 mask = texture2D(uTex, uv);
  if (mask.a < 0.01) { gl_FragColor = vec4(0.0); return; }
  float near = 0.35 + smoothstep(0.7, 1.0, uv.y);
  float t = uTime;
  vec2 d;
  d.x = (sin(u.y * 90.0 - t * 1.7 + sin(u.x * 14.0 + t * 0.4) * 1.5) * 0.0016
       + sin(u.y * 37.0 - t * 1.1 + u.x * 9.0) * 0.0012) * near * uRipple / __KX__;
  d.y = sin(u.x * 70.0 + t * 1.3 + u.y * 20.0) * 0.0007 * near * uRipple / __KY__;
  vec4 c0 = texture2D(uTex, uv + d);
  vec3 col = c0.rgb / max(c0.a, 0.02);
  // sparkles on the lit parts of the water
  // sparkles: short bright dashes that run towards the viewer
  float n = vnoise(vec2(u.x * 110.0 + t * 0.7, u.y * 380.0 - t * 1.8));
  float sp = smoothstep(0.8, 0.96, n) * (0.6 + 0.4 * vnoise(vec2(u.x * 30.0, t * 0.9)));
  float lit = clamp(dot(col, vec3(0.5, 0.35, 0.15)) * 1.6 - 0.12, 0.0, 1.0);
  col += uTint * sp * uGlint * lit;
  // waterfall: bright streaks sliding down, a pulse of spray at the foot
  float fw = uFall.z - uFall.x;
  if (fw > 0.0) {
    vec2 q = vec2((uv.x - uFall.x) / fw, (uv.y - uFall.y) / (uFall.w - uFall.y));
    float inside = smoothstep(0.0, 0.08, q.x) * smoothstep(1.0, 0.92, q.x)
                 * smoothstep(0.0, 0.12, q.y) * smoothstep(1.0, 0.7, q.y);
    float streak = vnoise(vec2(u.x * 380.0, u.y * 36.0 - t * 5.0)) * 0.6
                 + vnoise(vec2(u.x * 150.0 + 7.0, u.y * 22.0 - t * 3.2)) * 0.4;
    float body = clamp(q.y * 1.6, 0.0, 1.0) * (1.0 - smoothstep(0.7, 1.0, q.y));
    col += (streak - 0.45) * 0.55 * inside * body;
    float foot = smoothstep(0.62, 0.9, q.y) * inside;
    col += vec3(0.5, 0.52, 0.52) * foot * (0.12 + 0.1 * vnoise(vec2(u.x * 90.0 + t * 1.5, t * 1.2)));
  }
  gl_FragColor = vec4(clamp(col, 0.0, 1.0) * mask.a, mask.a);
}`;

/** A soft glow, added to the picture (the sun). */
export const FRAG_GLOW =
  HEAD +
  `uniform vec2 uAt;
uniform float uRadius;
uniform vec3 uColor;
void main() {
  vec2 d = vec2((vUv.x - uAt.x) * __A__, vUv.y - uAt.y);
  float r = length(d) / uRadius;
  float g = exp(-r * r * 2.2);
  gl_FragColor = vec4(uColor * g * uAlpha, 0.0);
}`;

/** Sun beams: the ray picture turned slowly about the sun. */
export const FRAG_RAYS =
  HEAD +
  `uniform vec2 uOrigin;
uniform float uAngle;
void main() {
  vec2 p = vec2((vUv.x - uOrigin.x) * __A__, vUv.y - uOrigin.y);
  float c = cos(uAngle), s = sin(uAngle);
  p = vec2(c * p.x - s * p.y, s * p.x + c * p.y);
  vec2 uv = vec2(p.x / __A__ + uOrigin.x, p.y + uOrigin.y);
  vec4 col = texture2D(uTex, uv);
  gl_FragColor = col * uAlpha;
}`;

/** Fireflies and pollen: round soft points. */
export const VERT_SPECK = `
attribute vec3 aP;  // x, y in the picture, brightness
uniform vec4 uT;
uniform float uSize;
varying float vB;
void main() {
  vB = aP.z;
  gl_PointSize = uSize * (0.6 + aP.z);
  gl_Position = vec4(aP.x * uT.x + uT.z, uT.w - aP.y * uT.y, 0.0, 1.0);
}`;
export const FRAG_SPECK = `precision mediump float;
varying float vB;
uniform vec3 uColor;
void main() {
  vec2 d = gl_PointCoord - 0.5;
  float r = length(d) * 2.0;
  float g = exp(-r * r * 3.0) * vB;
  gl_FragColor = vec4(uColor * g, 0.0);
}`;

/** Birds and butterflies: one pose of a four-pose strip on a small quad. */
export const VERT_SPRITE = `
attribute vec2 aC;
uniform vec4 uT;
uniform vec2 uPos;     // centre, in picture space
uniform float uH;      // height, in picture heights
uniform float uAspect; // cell width / cell height
uniform float uRot;
uniform float uFlip;
uniform float uFrame;
varying vec2 vUv;
void main() {
  vec2 c = (aC - 0.5) * vec2(uAspect * uH, uH);   // in picture-height units
  float cs = cos(uRot), sn = sin(uRot);
  c = vec2(cs * c.x - sn * c.y, sn * c.x + cs * c.y);
  vec2 p = uPos + vec2(c.x / __A__, c.y);
  float u = uFlip > 0.5 ? 1.0 - aC.x : aC.x;
  vUv = vec2((u + uFrame) / 4.0, aC.y);
  gl_Position = vec4(p.x * uT.x + uT.z, uT.w - p.y * uT.y, 0.0, 1.0);
}`;
export const FRAG_SPRITE = `precision mediump float;
varying vec2 vUv;
uniform sampler2D uTex;
uniform float uAlpha;
void main() { gl_FragColor = texture2D(uTex, vUv) * uAlpha; }`;

/**
 * The shaders are written for the phone picture. `tune` fills in the picture shape: its width over
 * height (`__A__`) and how much to scale pattern coordinates so that ripples, glints and streaks
 * are the same size in pixels on the wide picture too (`__KX__`, `__KY__`).
 */
export function tune(src: string, aspect: number): string {
  const kx = aspect / 0.5625;
  const ky = 0.5625 / aspect;
  return src
    .replaceAll("__A__", aspect.toFixed(4))
    .replaceAll("__KX__", kx.toFixed(4))
    .replaceAll("__KY__", ky.toFixed(4));
}
