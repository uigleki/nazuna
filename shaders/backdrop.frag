#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

// The size of the surface this is stretched over, and of the picture drawn.
uniform vec2 uSize;
uniform vec2 uPixels;
uniform float uTime;
uniform float uMix;
// 1 in the light player, 0 in the dark one.
uniform float uLight;
uniform sampler2D uFrom;
uniform sampler2D uTo;

out vec4 fragColor;

// The brightest background that still leaves dimmed white text readable.
const float kCeiling = 0.36;
// The darkest background that still leaves dimmed dark text readable.
const float kFloor = 0.7;

// Mirrored, so that no edge ever drifts into view.
vec2 mirror(vec2 uv) {
  return abs(mod(uv - 1.0, 2.0) - 1.0);
}

void main() {
  vec2 at = FlutterFragCoord().xy / uPixels;
  vec2 c = (at - 0.5) * uSize / max(uSize.x, uSize.y);

  float t = uTime * 0.11;
  float angle = 0.5 * sin(t) + 0.35;
  c = mat2(cos(angle), -sin(angle), sin(angle), cos(angle)) * c;
  c += 0.09 * vec2(sin(c.y * 4.6 + t * 2.3), cos(c.x * 4.1 - t * 1.9));
  c += 0.05 * vec2(sin(c.y * 7.1 - t * 1.4), cos(c.x * 6.3 + t * 1.7));
  vec2 uv = mirror(0.5 + c * (0.86 + 0.1 * sin(t * 0.8)));

  vec3 color = mix(texture(uFrom, uv).rgb, texture(uTo, uv).rgb, uMix);
  float light = dot(color, vec3(0.299, 0.587, 0.114));
  color = max(mix(vec3(light), color, 1.45), 0.0) * 0.62;
  light = dot(color, vec3(0.299, 0.587, 0.114));
  // Rolls off instead of clamping, so bright covers keep their shapes.
  color *= kCeiling * (1.0 - exp(-light / kCeiling)) / max(light, 0.001);
  // Lowers the bottom of the dark player, where the controls are.
  color *= 1.0 - 0.28 * (1.0 - uLight) * smoothstep(0.35, 1.0, at.y);
  // Lifts the same soft range above the floor, so a dark cover turns pale rather than dark, and stays tinted.
  color = mix(color, kFloor + color * 0.8, uLight);
  // Gives the dark tones more of the 8 bits.
  // The fill shader squares it again.
  fragColor = vec4(sqrt(color), 1.0);
}
