#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

uniform vec2 uSize;
uniform vec2 uHeart;    // Where the record sits; the background blooms from here.
uniform float uPresence; // 0 when the music stops, 1 while it plays.
uniform float uBeat;    // 1 on the beat, falling away after it.
uniform float uDrop;    // 1 when the music drops, falling away slowly.
uniform float uTime;
uniform vec3 uFirst;
uniform vec3 uSecond;

out vec4 fragColor;

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 middle = uSize * 0.5;
  vec2 from = p - middle;

  // Distance in from the edge of the screen, with rounded corners.
  float corner = 40.0;
  vec2 q = abs(from) - middle + corner;
  float inset = corner - length(max(q, 0.0)) - min(max(q.x, q.y), 0.0);
  inset = max(inset, 0.0);

  // The light licks inwards unevenly, and drifts around the frame.
  float angle = atan(from.y, from.x);
  float lick = 0.6 * sin(angle * 3.0 + uTime * 0.8) + 0.4 * sin(angle * 5.0 - uTime * 1.3);
  float reach = (14.0 + 56.0 * uBeat + 90.0 * uDrop) * (1.0 + 0.28 * lick);
  float border = exp(-inset / reach) * (0.3 + 0.7 * max(uBeat, uDrop));
  float rim = exp(-inset / 6.0) * max(uBeat, uDrop) * 0.85;

  // A softer bloom opening up behind the record.
  float span = min(uSize.x, uSize.y) * (0.42 + 0.16 * uBeat + 0.4 * uDrop);
  float bloom = exp(-pow(length(p - uHeart) / span, 2.0)) * (0.42 * uBeat + 0.5 * uDrop);

  float blend = 0.5 + 0.5 * sin(angle * 2.0 + uTime * 0.6);
  vec3 color = mix(uFirst, uSecond, blend);
  color = mix(color, vec3(1.0), clamp(rim, 0.0, 0.8));
  float alpha = clamp(border + rim + bloom, 0.0, 0.95) * uPresence;

  // The edges dim between beats, so the light has something to break through.
  float gloom = 0.34 * exp(-inset / 42.0) * (1.0 - max(uBeat, uDrop)) * uPresence;
  fragColor = vec4(color * alpha, alpha + gloom * (1.0 - alpha));
}
