#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uSize;
uniform vec2 uOrigin;
uniform vec2 uScreen;
uniform vec2 uImg;
uniform float uCell;
uniform float uDot;
uniform float uMix;
uniform float uDim;
uniform float uMode;
uniform sampler2D uImage;

out vec4 fragColor;

vec2 cover(vec2 p) {
  vec2 uv = p / uScreen;
  // Si la ventana sale de la pantalla, el fondo se refleja en vez de estirar el borde en rayas.
  uv = 1.0 - abs(mod(uv, 2.0) - 1.0);
  float sa = uScreen.x / uScreen.y;
  float ia = uImg.x / uImg.y;
  if (sa > ia) {
    float s = ia / sa;
    uv.y = uv.y * s + (1.0 - s) * 0.5;
  } else {
    float s = sa / ia;
    uv.x = uv.x * s + (1.0 - s) * 0.5;
  }
  return uv;
}

float bayer2(vec2 a) {
  a = floor(a);
  return fract(a.x / 2.0 + a.y * a.y * 0.75);
}

float bayer(vec2 a) {
  return bayer2(0.5 * a) * 0.25 + bayer2(a);
}

float glyph(float level) {
  if (level < 1.0) return 0.0;
  if (level < 2.0) return 2.0;
  if (level < 3.0) return 1040.0;
  if (level < 4.0) return 448.0;
  if (level < 5.0) return 3640.0;
  if (level < 6.0) return 1488.0;
  if (level < 7.0) return 22101.0;
  if (level < 8.0) return 21157.0;
  if (level < 9.0) return 24557.0;
  return 31719.0;
}

float lumOf(vec3 c) {
  return dot(c, vec3(0.299, 0.587, 0.114));
}

void main() {
  vec2 p = FlutterFragCoord().xy + uOrigin;
  vec3 orig = texture(uImage, cover(p)).rgb;
  vec3 col = orig;
  int mode = int(uMode + 0.5);

  if (mode == 0) {
    vec2 cs = vec2(uCell, uCell * 1.6);
    vec2 id = floor(p / cs);
    vec3 c = texture(uImage, cover(id * cs + cs * 0.5)).rgb;
    float l = clamp(lumOf(c) * 1.15 + (bayer(id) - 0.5) * 0.12, 0.0, 0.999);
    float g = glyph(floor(l * 10.0));
    vec2 local = (p - id * cs) / cs;
    vec2 q = (local - vec2(0.12, 0.08)) / vec2(0.76, 0.84);
    float on = 0.0;
    if (q.x >= 0.0 && q.x < 1.0 && q.y >= 0.0 && q.y < 1.0) {
      float gx = floor(q.x * 3.0);
      float gy = floor(q.y * 5.0);
      float bit = (4.0 - gy) * 3.0 + (2.0 - gx);
      on = mod(floor(g / exp2(bit)), 2.0);
    }
    vec3 ink = c / max(max(c.r, max(c.g, c.b)), 0.18) * mix(0.55, 1.0, uDot);
    col = mix(c * 0.08, ink, on);
  } else if (mode == 1) {
    vec2 id = floor(p / uCell);
    vec3 c = texture(uImage, cover(id * uCell + uCell * 0.5)).rgb;
    float l = lumOf(c);
    vec2 local = (p - id * uCell) / uCell;
    float inDot = step(max(local.x, local.y), uDot * 0.85);
    float lit = step(bayer(id), l * 1.25);
    vec3 ink = c / max(max(c.r, max(c.g, c.b)), 0.2);
    col = mix(c * 0.06, ink * (0.55 + 0.45 * l), lit * inDot);
  } else if (mode == 3) {
    vec2 id = floor(p / uCell);
    vec2 center = id * uCell + uCell * 0.5;
    float r = length(p - center) / uCell;
    float inside = 1.0 - smoothstep(uDot * 0.42, uDot * 0.42 + 1.2 / uCell, r);
    col = orig * mix(0.5, 1.12, inside);
  } else {
    vec2 id = floor(p / uCell);
    vec2 center = id * uCell + uCell * 0.5;
    vec3 c = texture(uImage, cover(center)).rgb;
    float l = lumOf(c);
    float size = clamp(uDot * (0.5 + 0.55 * l + (bayer(id) - 0.5) * 0.2), 0.15, 0.98);
    vec2 local = abs(p - center) / uCell;
    float d = max(local.x, local.y) * 2.0;
    float edge = 1.0 / uCell;
    float inside = 1.0 - smoothstep(size - edge, size + edge, d);
    col = mix(c * 0.62, c * 1.06, inside);
  }

  if (uSize.x < 0.0) col = vec3(0.0);
  vec3 outc = mix(orig, col, uMix);
  fragColor = vec4(outc * (1.0 - uDim), 1.0);
}
