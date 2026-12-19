import 'dart:math' as math;

/// Damped spring state matching `stepSpring` in the liquid-glass reference
/// (`controls/glass/physics.ts` and `engine.ts`).
///
/// The integration is closed-form (not Euler), so behaviour does not depend on
/// frame rate and overshoot/damping match the WebGL kit frame for frame.
class GlassSpring {
  GlassSpring({this.x = 0, this.v = 0});

  double x;
  double v;

  /// Advances the spring toward [target] by [dt] seconds.
  ///
  /// [omega] is the undamped angular frequency (higher = faster) and [zeta]
  /// the damping ratio (1 = critical, < 1 = bouncy). Returns `true` while the
  /// spring is still moving, `false` once it has snapped to [target].
  bool step(double target, double omega, double zeta, double dt) {
    if (dt <= 0) return false;
    final double d = x - target;
    if (zeta > 0.9995) {
      final double b = v + omega * d;
      final double e = math.exp(-omega * dt);
      x = target + (d + b * dt) * e;
      v = (v - omega * b * dt) * e;
    } else {
      final double wd = omega * math.sqrt(1 - zeta * zeta);
      final double b = (v + zeta * omega * d) / wd;
      final double e = math.exp(-zeta * omega * dt);
      final double c = math.cos(wd * dt);
      final double s = math.sin(wd * dt);
      final double nx = (d * c + b * s) * e;
      x = target + nx;
      v = e * wd * (b * c - d * s) - zeta * omega * nx;
    }
    final bool settled =
        (x - target).abs() < 5e-4 * math.max(1, target.abs()) &&
            v.abs() < 0.005;
    if (settled) {
      x = target;
      v = 0;
      return false;
    }
    return true;
  }

  void reset(double value) {
    x = value;
    v = 0;
  }
}

double lerpDouble(double a, double b, double t) => a + (b - a) * t;

double saturate(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

/// Named springs from the liquid-glass kit (`SPRINGS` in `engine.ts` and
/// `controls/glass/physics.ts`).
abstract final class GlassSprings {
  static const double pressOmega = 16;
  static const double pressZeta = 0.6;
  static const double hoverOmegaX = 17;
  static const double hoverZetaX = 0.42;
  static const double hoverOmegaY = 12;
  static const double hoverZetaY = 0.34;
  static const double slideOmega = 14;
  static const double slideZeta = 0.75;
  static const double dragOmega = 40;
  static const double dragZeta = 0.999;
  static const double switchOmega = 15;
  static const double switchZeta = 0.7;

  /// Pointer-light rise/fade (`LIGHT` in `engine.ts`).
  static const double lightRise = 0.24;
  static const double lightFade = 0.42;
  static const double lightRiseBounce = 0.2;
}

/// Lens optics in logical pixels (the reference uses design units of a 120 px
/// tall lens; use [GlassOptics.scaled] to keep the same proportions at any
/// control size).
class GlassOptics {
  const GlassOptics({
    this.refraction = 37,
    this.restRefraction = 6,
    this.bevelWidth = 62,
    this.cornerRadius = 126,
    this.magnification = 0,
    this.dispersion = 0.12,
    this.blurCenter = 0.35,
    this.blurEdge = 2.2,
    this.frostBlur = 4,
    this.rimIntensity = 0.55,
    this.topReflection = 0.3,
    this.innerShading = 0.1,
    this.causticStrength = 0.08,
    this.shadowOpacity = 0.12,
    this.shadowSoftness = 34,
    this.shadowOffset = 22,
    this.rimWidth = 1.1,
  });

  /// Defaults of the hero slider / RangeSlider (`sliderOptics`).
  static const GlassOptics slider = GlassOptics();

  final double refraction;
  final double restRefraction;
  final double bevelWidth;
  final double cornerRadius;
  final double magnification;
  final double dispersion;
  final double blurCenter;
  final double blurEdge;
  final double frostBlur;
  final double rimIntensity;
  final double topReflection;
  final double innerShading;
  final double causticStrength;
  final double shadowOpacity;
  final double shadowSoftness;
  final double shadowOffset;
  final double rimWidth;

  /// Returns a copy whose spatial optics are multiplied by [k] (reference
  /// `scaleOptics`; also scales the corner radius so the whole lens shrinks
  /// coherently).
  GlassOptics scaled(double k) {
    return GlassOptics(
      refraction: refraction * k,
      restRefraction: restRefraction * k,
      bevelWidth: bevelWidth * k,
      cornerRadius: cornerRadius * k,
      magnification: magnification,
      dispersion: dispersion,
      blurCenter: blurCenter,
      blurEdge: blurEdge,
      frostBlur: frostBlur,
      rimIntensity: rimIntensity,
      topReflection: topReflection,
      innerShading: innerShading,
      causticStrength: causticStrength,
      shadowOpacity: shadowOpacity,
      shadowSoftness: shadowSoftness * k,
      shadowOffset: shadowOffset * k,
      rimWidth: rimWidth,
    );
  }

  GlassOptics copyWith({
    double? refraction,
    double? restRefraction,
    double? bevelWidth,
    double? cornerRadius,
    double? magnification,
    double? dispersion,
    double? blurCenter,
    double? blurEdge,
    double? frostBlur,
    double? rimIntensity,
    double? topReflection,
    double? innerShading,
    double? causticStrength,
    double? shadowOpacity,
    double? shadowSoftness,
    double? shadowOffset,
    double? rimWidth,
  }) {
    return GlassOptics(
      refraction: refraction ?? this.refraction,
      restRefraction: restRefraction ?? this.restRefraction,
      bevelWidth: bevelWidth ?? this.bevelWidth,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      magnification: magnification ?? this.magnification,
      dispersion: dispersion ?? this.dispersion,
      blurCenter: blurCenter ?? this.blurCenter,
      blurEdge: blurEdge ?? this.blurEdge,
      frostBlur: frostBlur ?? this.frostBlur,
      rimIntensity: rimIntensity ?? this.rimIntensity,
      topReflection: topReflection ?? this.topReflection,
      innerShading: innerShading ?? this.innerShading,
      causticStrength: causticStrength ?? this.causticStrength,
      shadowOpacity: shadowOpacity ?? this.shadowOpacity,
      shadowSoftness: shadowSoftness ?? this.shadowSoftness,
      shadowOffset: shadowOffset ?? this.shadowOffset,
      rimWidth: rimWidth ?? this.rimWidth,
    );
  }

  /// Scales the standard 120-design-unit lens optics to a lens of [height]
  /// logical pixels.
  static GlassOptics forHeight(
    double height, {
    double refractionScale = 1,
    double dispersion = 0.12,
    double rimIntensity = 0.55,
    double magnification = 0,
    double? cornerRadius,
  }) {
    final GlassOptics base = slider.scaled(height / 120);
    return base.copyWith(
      refraction: base.refraction * refractionScale,
      dispersion: dispersion,
      rimIntensity: rimIntensity,
      magnification: magnification,
      cornerRadius: cornerRadius,
    );
  }
}

/// The morphing lens state produced by [pressedLens], in logical pixels.
class GlassLensState {
  const GlassLensState({
    required this.hx,
    required this.hy,
    required this.radius,
    required this.bevel,
    required this.refract,
    required this.mag,
    required this.disp,
    required this.blurCenter,
    required this.blurEdge,
    required this.frost,
    required this.rim,
    required this.caustic,
    required this.inner,
    required this.topRefl,
    required this.shadowOpacity,
    required this.shadowSoftness,
    required this.shadowOffset,
  });

  final double hx;
  final double hy;
  final double radius;
  final double bevel;
  final double refract;
  final double mag;
  final double disp;
  final double blurCenter;
  final double blurEdge;
  final double frost;
  final double rim;
  final double caustic;
  final double inner;
  final double topRefl;
  final double shadowOpacity;
  final double shadowSoftness;
  final double shadowOffset;
}

/// Morph between a small resting pill and the big pressed lens (port of
/// `pressedLens` in `controls/glass/physics.ts`).
///
/// [rest] and [lens] are the resting and held lens sizes in logical pixels.
/// [press] may overshoot 0..1 with the spring; [frostAtRest] is the resting
/// frost amount (1 = flat frosted pill, 0 = clear glass).
GlassLensState pressedLens({
  required double press,
  required ({double w, double h}) rest,
  required ({double w, double h}) lens,
  required double frostAtRest,
  GlassOptics optics = GlassOptics.slider,
}) {
  final double p = press.clamp(-0.12, 1.15).toDouble();
  final double pc = saturate(press);
  final double hx = lerpDouble(rest.w / 2, lens.w / 2, p);
  final double hy = lerpDouble(rest.h / 2, lens.h / 2, p);
  final double frost = frostAtRest * (1 - pc);
  final double clear = 1 - frost;
  return GlassLensState(
    hx: hx,
    hy: hy,
    radius: math.min(
      lerpDouble(rest.h / 2, optics.cornerRadius, pc),
      math.min(hx, hy) - 1,
    ),
    bevel: math.max(lerpDouble(rest.h * 0.42, optics.bevelWidth, pc), 2),
    refract: lerpDouble(optics.restRefraction, optics.refraction, pc) *
        lerpDouble(0.06, 1, clear),
    mag: optics.magnification * pc,
    disp: optics.dispersion * clear,
    blurCenter: lerpDouble(optics.blurCenter, optics.frostBlur, frost),
    blurEdge: lerpDouble(optics.blurEdge, optics.frostBlur, frost),
    frost: frost,
    rim: optics.rimIntensity * lerpDouble(0.04, 1, clear),
    caustic: optics.causticStrength * clear,
    inner: optics.innerShading * clear,
    topRefl: optics.topReflection * clear,
    shadowOpacity: optics.shadowOpacity * lerpDouble(0.55, 1, pc) * clear,
    shadowSoftness: optics.shadowSoftness * lerpDouble(0.6, 1, pc),
    shadowOffset: optics.shadowOffset * lerpDouble(0.5, 1, pc),
  );
}
