#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uSize;
uniform sampler2D uBackdrop;

out vec4 fragColor;

void main() {
  vec3 color = texture(uBackdrop, FlutterFragCoord().xy / uSize).rgb;
  // Hides banding in slow dark gradients.
  float noise = fract(52.9829189 * fract(dot(floor(FlutterFragCoord().xy), vec2(0.06711056, 0.00583715))));
  fragColor = vec4(color * color + (noise - 0.5) / 255.0, 1.0);
}
