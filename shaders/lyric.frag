#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

// Where the pictures go, with their sizes, as they round to whole pixels.
uniform vec2 uOrigin;
uniform vec2 uFromSize;
uniform vec2 uToSize;
uniform float uMix;
uniform float uLight;
uniform float uHeight;
// The words not sung yet have a light of their own.
// They start in the row between uRow.x and uRow.y, where the light goes from one to the other between uEdge.x and uEdge.y, and end at uUnsungEnd.
uniform float uUnsungLight;
uniform vec2 uEdge;
uniform vec2 uRow;
uniform float uUnsungEnd;
uniform sampler2D uFrom;
uniform sampler2D uTo;

out vec4 fragColor;

void main() {
  vec2 at = FlutterFragCoord().xy;
  vec4 color = mix(
      texture(uFrom, (at - uOrigin) / uFromSize),
      texture(uTo, (at - uOrigin) / uToSize),
      uMix);
  float y = at.y / uHeight;
  float edge = clamp(min(y / 0.12, (1.0 - y) / 0.18), 0.0, 1.0);
  float light = uLight;
  if (uUnsungLight < uLight && at.y >= uRow.x && at.y < uUnsungEnd) {
    float unsung = at.y < uRow.y
        ? clamp((at.x - uEdge.x) / (uEdge.y - uEdge.x), 0.0, 1.0)
        : 1.0;
    light = mix(uLight, uUnsungLight, unsung);
  }
  fragColor = color * light * edge;
}
