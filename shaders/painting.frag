#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec4 uBox;
uniform float uTime;
uniform vec2 uMapSize;
uniform sampler2D uArt;
uniform sampler2D uMove;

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

vec3 mapAt(vec2 uv, float low) {
  float edge = 1.0 / uMapSize.y;
  float y = clamp(uv.y * 0.5, edge, 0.5 - edge) + low;
  return texture(uMove, vec2(clamp(uv.x, 0.002, 0.998), y)).rgb;
}

void main() {
  vec2 uv = (FlutterFragCoord().xy - uBox.xy) / uBox.zw;
  float ar = uBox.z / uBox.w;
  vec2 flow = (mapAt(uv, 0.0).rg - 128.0 / 255.0) * 2.0;
  vec3 kind = mapAt(uv, 0.5);
  float wake = smoothstep(0.0, 3.0, uTime);
  vec2 q = vec2(uv.x * ar, uv.y);

  float near = mix(1.9, 0.75, uv.y);
  float w1 = sin(q.y * 118.0 * near + uTime * 1.15 + noise(q * 5.0) * 5.0);
  float w2 = sin(q.y * 61.0 * near - uTime * 0.8 + q.x * 9.0 + noise(q * 3.0 + 7.0) * 6.0);
  vec2 off = vec2((w1 * 0.0013 + w2 * 0.0021) / ar, w2 * 0.0009) * kind.r;

  float gust = 0.55 + 0.45 * sin(q.x * 3.2 - uTime * 0.45 + noise(q * 2.0) * 2.0);
  float bend = sin(q.x * 13.0 - uTime * 1.1 + noise(q * 9.0) * 4.0) * gust;
  off += vec2(bend * 0.0030 / ar, bend * 0.0007) * kind.g;
  off *= wake;

  float beat = uTime / 15.0 + noise(q * 2.4 + 3.0) * 0.55 * wake;
  float a = fract(beat);
  float b = fract(beat + 0.5);
  vec2 go = vec2(flow.x / ar, flow.y) * 0.034;
  vec3 ca = texture(uArt, uv + off - go * (a - 0.5)).rgb;
  vec3 cb = texture(uArt, uv + off - go * (b - 0.5)).rgb;
  vec3 col = mix(ca, cb, smoothstep(0.0, 1.0, abs(a * 2.0 - 1.0)));

  float breath = 0.045 * (0.5 - 0.5 * cos(uTime * 0.21 + uv.x * 1.6));
  float glint = kind.r * 0.09 * (0.5 - 0.5 * w1 * w2);
  float ember = kind.b * 0.30 * (0.5 - 0.5 * sin(uTime * 2.3 + sin(uTime * 3.7) * 1.3)) ;
  col *= 1.0 - (breath + glint + ember) * wake;
  fragColor = vec4(col, 1.0);
}
