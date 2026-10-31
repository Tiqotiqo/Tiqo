#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uSize;
uniform float uKind;

out vec4 fragColor;

float hash(vec2 p) {
  return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
  float v = 0.0;
  float a = 0.5;
  for (int i = 0; i < 7; i++) {
    v += a * noise(p);
    p = p * 2.03 + vec2(1.7, 9.2);
    a *= 0.5;
  }
  return v;
}

vec3 launch(vec2 uv, float ar) {
  vec2 q = vec2(uv.x * ar, uv.y);
  vec3 sky = mix(vec3(0.20, 0.42, 0.78), vec3(0.72, 0.82, 0.92), smoothstep(0.0, 0.62, uv.y));
  float cirrus = fbm(vec2(q.x * 2.2 + q.y * 1.4, q.y * 9.0)) ;
  cirrus = smoothstep(0.52, 0.85, cirrus) * (1.0 - smoothstep(0.25, 0.6, uv.y));
  sky = mix(sky, vec3(0.95, 0.97, 1.0), cirrus * 0.75);
  float puffTop = fbm(q * 3.2 + vec2(4.0, 1.0));
  sky = mix(sky, vec3(0.97, 0.96, 0.94), smoothstep(0.62, 0.78, puffTop) * smoothstep(0.15, 0.4, uv.y) * (1.0 - smoothstep(0.45, 0.6, uv.y)) * 0.8);
  float side = pow(abs(uv.x - 0.5) * 2.0, 1.4);
  float base = fbm(q * 2.6 + vec2(0.0, 3.0));
  float detail = fbm(q * 7.0 + vec2(8.0, 2.0));
  float m = base + detail * 0.35 + (uv.y - 0.6) * 1.25 + side * 0.55 - 0.62;
  float cloud = smoothstep(0.0, 0.18, m);
  float light = clamp(fbm(q * 3.0 + vec2(-0.08, 0.06)) - base + 0.55 + (uv.x - 0.5) * 0.35, 0.0, 1.0);
  vec3 warm = mix(vec3(0.42, 0.36, 0.36), vec3(1.0, 0.80, 0.58), light);
  warm = mix(warm, vec3(1.0, 0.62, 0.32), smoothstep(0.55, 1.0, light) * smoothstep(0.55, 0.85, uv.y) * 0.6);
  vec3 col = mix(sky, warm, cloud);
  float ground = smoothstep(0.86, 0.9, uv.y + (fbm(vec2(q.x * 3.0, 1.0)) - 0.5) * 0.04);
  float water = smoothstep(0.5, 0.6, fbm(vec2(q.x * 5.0, uv.y * 24.0)));
  vec3 land = mix(vec3(0.27, 0.22, 0.18), vec3(0.58, 0.62, 0.66), water * 0.8);
  col = mix(col, land, ground);
  return col;
}

vec3 cosmos(vec2 uv, float ar) {
  vec2 q = vec2(uv.x * ar, uv.y);
  vec3 col = vec3(0.015, 0.015, 0.03);
  float st = step(0.996, hash(floor(q * 260.0))) * hash(floor(q * 260.0) + 3.1);
  col += vec3(st);
  float line = (uv.y - (0.95 - uv.x * 0.85)) + (fbm(q * 3.0) - 0.5) * 0.08;
  float t = line / 0.38;
  float band = exp(-t * t * 2.2);
  vec3 c1 = vec3(0.12, 0.38, 1.0);
  vec3 c2 = vec3(0.55, 0.85, 1.0);
  vec3 c3 = vec3(1.0, 0.62, 0.22);
  vec3 c4 = vec3(0.95, 0.12, 0.08);
  vec3 g = t < -0.2 ? mix(c1, c2, smoothstep(-1.2, -0.2, t)) : (t < 0.25 ? mix(c2, c3, smoothstep(-0.2, 0.25, t)) : mix(c3, c4, smoothstep(0.25, 0.9, t)));
  float turb = fbm(q * vec2(6.0, 2.0) + vec2(line * 4.0, 0.0));
  col += g * band * (0.55 + 0.8 * turb);
  col *= 1.0 - smoothstep(0.55, 1.4, length(uv - vec2(0.9, 0.1))) * 0.3;
  return col;
}

vec3 pastel(vec2 uv, float ar) {
  vec2 q = vec2(uv.x * ar, uv.y);
  vec3 sky = mix(vec3(0.55, 0.66, 0.70), vec3(0.70, 0.74, 0.70), smoothstep(0.0, 1.0, uv.y));
  float base = fbm(q * 2.2 + vec2(2.0, 5.0));
  float detail = fbm(q * 6.0 + vec2(1.0, 7.0));
  float side = pow(abs(uv.x - 0.52) * 2.0, 1.2);
  float m = base + detail * 0.3 + (uv.y - 0.5) * 1.0 + side * 0.4 - 0.55;
  float cloud = smoothstep(0.0, 0.12, m);
  float light = clamp(fbm(q * 2.2 + vec2(2.06, 4.94)) - base + 0.6 - (uv.y - 0.5) * 0.4, 0.0, 1.0);
  vec3 cream = mix(vec3(0.60, 0.60, 0.54), vec3(0.95, 0.88, 0.72), light);
  return mix(sky, cream, cloud);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 uv = p / uSize;
  float ar = uSize.x / uSize.y;
  int k = int(uKind + 0.5);
  vec3 col = k == 0 ? launch(uv, ar) : (k == 1 ? cosmos(uv, ar) : pastel(uv, ar));
  fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
