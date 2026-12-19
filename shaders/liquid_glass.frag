#version 320 es

// Liquid glass refraction pass for Flutter (Impeller runtime effect).
//
// Port of the liquid-glass UI engine's lens shader
// (github.com/bilalgursen/liquid-glass, MIT):
//   - src/components/liquid-glass/controls/glass/runtime.ts (FRAGMENT)
//   - src/components/liquid-glass/engine.ts (bevel / refraction optics)
//
// Used as an ImageFilter.shader inside a BackdropFilter.
//
// IMPORTANT Impeller semantics (verified against the engine sources):
//   * uSize (first vec2 uniform) and uBack (first sampler) are filled by the
//     engine. Under ImageFilter.shader they refer to the WHOLE parent pass
//     texture (physical pixels), not to the widget bounds.
//   * FlutterFragCoord() is in that same parent-pass physical pixel space.
//   * The backdrop sampler is nearest-neighbour and has no mipmaps, so
//     refracted samples use a manual bilinear filter below.
//   * Output is premultiplied alpha; outside the glass mask the original
//     backdrop texel is returned unchanged.
//
// The widget rectangle in pass space is passed in uRect. All optics and
// geometry are in design units (the reference hero lens is 120 design units
// tall); uUnit converts design units to physical pixels.

precision highp float;
precision highp int;

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize; // 0..1   (ImageFilter: parent pass size, physical px)
uniform sampler2D uBack; //       (ImageFilter: parent pass backdrop)
uniform vec4 uRect; // 2..5   widget rect in pass space: center.xy, half.zw (px)
uniform float uUnit; // 6      physical px per design unit
uniform float uRadius; // 7    corner radius (design units); < 0 = pill
uniform float uBevel; // 8
uniform float uRefract; // 9
uniform float uMag; // 10
uniform float uDisp; // 11
uniform float uFrost; // 12
uniform vec4 uFrostCenter; // 13..16
uniform vec4 uFrostEdge; // 17..20
uniform vec4 uSurface; // 21..24
uniform vec4 uTint; // 25..28
uniform float uTopRefl; // 29
uniform float uInner; // 30
uniform float uRim; // 31
uniform float uCaustic; // 32
uniform vec2 uLightDir; // 33..34
uniform float uLightMix; // 35
uniform float uDevicePx; // 36  physical pixels -> design units (1 / uUnit)
uniform vec4 uLight; // 37..40  xy offset, radius (design), amount
uniform vec4 uGlow; // 41..44   xy offset, radius (design), amount
uniform float uLensOn; // 45
uniform float uRimWidth; // 46
uniform float uSpecular; // 47
uniform vec2 uStretch; // 48..49
uniform vec2 uShift; // 50..51
uniform float uShapeScale; // 52  rest < 1, press -> 1 (press swell)

out vec4 fragColor;

float sdRound(vec2 l, vec2 halfSize, float radius) {
  vec2 q = abs(l) - halfSize + vec2(radius);
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

float bevelHeight(vec2 l, vec2 halfSize, float radius) {
  float d = sdRound(l, halfSize, radius);
  float t = clamp((-d) / max(uBevel, 1e-3), 0.0, 1.0);
  return sqrt(max(1.0 - pow(1.0 - pow(t, 0.7142857142857143), 2.0), 0.0));
}

vec4 backdropTexel(vec2 uv) {
  return texture(uBack, clamp(uv, vec2(0.0005), vec2(0.9995)));
}

vec3 overSurface(vec4 c) {
  return c.rgb + (1.0 - c.a) * uSurface.rgb;
}

// Bilinear backdrop sample at a design-space point in pass coordinates.
vec3 backAt(vec2 pDesign) {
  vec2 texSize = max(uSize, vec2(1.0));
  vec2 fp = pDesign * uUnit;
  vec2 pos = fp - 0.5;
  vec2 base = floor(pos);
  vec2 f = clamp(pos - base, vec2(0.0), vec2(1.0));
  vec2 t = 1.0 / texSize;
  vec4 c00 = backdropTexel((base + vec2(0.5, 0.5)) * t);
  vec4 c10 = backdropTexel((base + vec2(1.5, 0.5)) * t);
  vec4 c01 = backdropTexel((base + vec2(0.5, 1.5)) * t);
  vec4 c11 = backdropTexel((base + vec2(1.5, 1.5)) * t);
  vec4 c = mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
  return overSurface(c);
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 texSize = max(uSize, vec2(1.0));
  float unit = max(uUnit, 1e-4);

  // Widget rect in design space, read from uRect (pass-space physical px).
  vec2 centerPx = uRect.xy;
  vec2 halfPx = max(uRect.zw, vec2(0.5));
  vec2 center = centerPx / unit;
  float shapeScale = clamp(uShapeScale, 0.5, 1.0);
  vec2 halfSize = max(halfPx / unit * shapeScale, vec2(0.5));
  float radius = uRadius < 0.0
    ? min(halfSize.x, halfSize.y) - 0.5
    : clamp(uRadius * shapeScale, 0.0, min(halfSize.x, halfSize.y) - 0.5);

  vec2 p = frag / unit;
  vec2 uvBase = frag / texSize;
  vec4 baseTex = backdropTexel(uvBase);
  vec3 baseRgb = overSurface(baseTex);

  vec2 local = (p - center) / max(uStretch, vec2(1e-3));
  float dist = sdRound(local, halfSize, radius);

  // Surface normal from the bevel height field.
  float h0 = bevelHeight(local, halfSize, radius);
  float hx = bevelHeight(local + vec2(1.25, 0.0), halfSize, radius);
  float hy = bevelHeight(local + vec2(0.0, 1.25), halfSize, radius);
  vec3 normal = normalize(vec3(-((vec2(hx, hy) - vec2(h0)) / 1.25) * 42.0, 1.0));

  float depth = clamp(1.0 - h0, 0.0, 1.0);
  float edge = smoothstep(uBevel * 0.35, 0.0, -dist);

  float dX = sdRound(local + vec2(1.25, 0.0), halfSize, radius) - dist;
  float dY = sdRound(local + vec2(0.0, 1.25), halfSize, radius) - dist;
  vec2 slope = vec2(dX, dY);
  vec2 sdfDir = dot(slope, slope) > 0.0 ? normalize(slope) : vec2(0.0);

  // Refraction toward the centre near the rim, with chromatic dispersion.
  vec2 refr = -(sdfDir * uRefract * pow(edge, 1.6));
  vec2 origin = center + uShift;
  vec2 magnified = local / (uMag * h0 + 1.0);
  float disp = uDisp * 0.35;

  vec3 glass = vec3(
    backAt(origin + magnified + refr * (1.0 + disp)).r,
    backAt(origin + magnified + refr).g,
    backAt(origin + magnified + refr * (1.0 - disp)).b
  );

  // Top reflection.
  float nx = local.x / halfSize.x;
  glass *= pow(
    clamp(
      vec3(1.0) - vec3(1.0, 1.0, 0.72) * vec3(
        ((smoothstep(0.75, -0.05, local.y / halfSize.y) * (nx * -0.12 + 1.0)) * uTopRefl) * 0.6 + 0.02
      ),
      vec3(0.0),
      vec3(1.0)
    ),
    vec3(0.45454545454545453)
  );

  // Frosted resting state.
  glass = mix(glass, mix(uFrostCenter.rgb, uFrostEdge.rgb, pow(depth, 1.6)), clamp(uFrost, 0.0, 1.0));

  // Tint layer (tinted buttons/chips, selected pills).
  glass = mix(glass, uTint.rgb, clamp(uTint.a, 0.0, 1.0));

  // Inner shading.
  float up = clamp(-sdfDir.y, 0.0, 1.0);
  float left = clamp(-sdfDir.x, 0.0, 1.0);
  float right = clamp(sdfDir.x, 0.0, 1.0);
  float down = clamp(sdfDir.y, 0.0, 1.0);
  glass *= vec3(pow(clamp(1.0 - ((smoothstep(uBevel * -0.19, uBevel * -0.024, dist) * ((up + left * 0.6) + right * 0.3 + down * 0.15)) * uInner) * 2.2, 0.0, 1.0), 0.45454545454545453));
  glass *= vec3(pow(clamp(1.0 - ((smoothstep(uBevel * -0.73, uBevel * -0.13, dist) * left) * uInner) * 2.0, 0.0, 1.0), 0.45454545454545453));
  glass *= vec3(pow(clamp(1.0 - ((exp(-pow(abs((dist + uBevel * 0.45) / (uBevel * 0.26)), 2.0)) * (right * 0.9 + up * 0.5 + left * 0.4 + down * 0.3)) * uInner) * 1.5, 0.0, 1.0), 0.45454545454545453));

  // Rim light + fresnel.
  float lightCos = dot(sdfDir, uLightDir);
  float facing = clamp(lightCos, 0.0, 1.0);
  vec3 rimCol = mix(vec3(1.0, 1.0, 1.0), mix(vec3(0.82, 0.9, 1.08), vec3(1.2, 0.95, 0.78), smoothstep(0.1, -0.5, nx)), down * 0.6);
  float away = clamp(-lightCos, 0.0, 1.0);
  float lean = uLightMix * 0.4;
  rimCol = mix(rimCol, vec3(0.12, 0.6, 1.2), mix(left, away, lean) * 0.85);
  float rimW = max(uDevicePx * uRimWidth, 1.0);
  glass += rimCol * vec3(
    (smoothstep(rimW * 1.6, 0.0, abs(dist + rimW * 1.8)) * mix(
      (pow(right, 2.0) * exp(-pow(abs(local.y / 30.0), 2.0)) * 0.9 + pow(down, 2.0) * 0.2 + pow(left, 2.0) * 0.55),
      (pow(facing, 2.0) * 0.9 + pow(away, 2.0) * 0.55),
      lean
    ) * uRim)
    + (pow(clamp(1.0 - normal.z, 0.0, 1.0), 6.0) * mix(right, facing, lean) * 0.02 * uSpecular)
  );

  // Caustic.
  glass += vec3(1.0, 0.92, 0.86) * (smoothstep(0.72, 0.98, depth) * down * uCaustic);

  // Pointer light (LIGHT).
  float lightFall = max(1.0 - length((p - center) - uLight.xy) / max(uLight.z, 0.001), 0.0);
  glass = mix(glass, vec3(1.0), clamp(uLight.w * lightFall, 0.0, 1.0));

  // Press glow (GLOW): brightens luminance without shifting hue.
  float glowFall = max(1.0 - length((p - center) - uGlow.xy) / max(uGlow.z, 0.001), 0.0);
  glowFall = glowFall * glowFall * (3.0 - 2.0 * glowFall);
  float glowAmount = max(uGlow.w * glowFall, 0.0);
  if (glowAmount > 0.001) {
    glass = pow(clamp(glass, vec3(0.0), vec3(1.0)), vec3(1.0 / (1.0 + glowAmount)));
  }

  // Antialiased lens mask (about one physical pixel).
  float aa = max(uDevicePx, 0.0001);
  float mask = clamp(smoothstep(aa, -aa, dist) * uLensOn, 0.0, 1.0);

  // Premultiplied output: outside the shape the original backdrop texel is
  // preserved exactly; inside it the opaque glass colour replaces it.
  vec4 glassPremul = vec4(clamp(glass, vec3(0.0), vec3(1.0)), 1.0);
  fragColor = mix(baseTex, glassPremul, mask);
}
