import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/ui/glass/glass_physics.dart';

void main() {
  group('GlassSpring', () {
    test('closed-form underdamped step matches the reference recurrence', () {
      final GlassSpring spring = GlassSpring();
      const double omega = 16;
      const double zeta = 0.6;
      const double dt = 1 / 60;
      bool moving = true;
      for (int i = 0; i < 3; i++) {
        moving = spring.step(1, omega, zeta, dt);
      }
      // Independent evaluation of the reference formula in physics.ts.
      double x = 0;
      double v = 0;
      for (int i = 0; i < 3; i++) {
        final double d = x - 1;
        final double wd = omega * math.sqrt(1 - zeta * zeta);
        final double b = (v + zeta * omega * d) / wd;
        final double e = math.exp(-zeta * omega * dt);
        final double c = math.cos(wd * dt);
        final double s = math.sin(wd * dt);
        final double nx = (d * c + b * s) * e;
        x = 1 + nx;
        v = e * wd * (b * c - d * s) - zeta * omega * nx;
      }
      expect(moving, isTrue);
      expect(spring.x, closeTo(x, 1e-12));
      expect(spring.v, closeTo(v, 1e-12));
    });

    test('underdamped spring overshoots then settles and snaps', () {
      final GlassSpring spring = GlassSpring();
      double peak = 0;
      bool moving = true;
      int steps = 0;
      while (moving && steps < 600) {
        moving = spring.step(1, 16, 0.6, 1 / 60);
        if (spring.x > peak) peak = spring.x;
        steps++;
      }
      expect(peak, greaterThan(1.0));
      expect(moving, isFalse);
      expect(spring.x, 1);
      expect(spring.v, 0);
    });

    test('critically damped spring approaches without overshoot', () {
      final GlassSpring spring = GlassSpring();
      for (int i = 0; i < 120; i++) {
        spring.step(1, 10, 1, 1 / 60);
        expect(spring.x, lessThanOrEqualTo(1.0000001));
      }
      expect(spring.x, closeTo(1, 1e-4));
    });

    test('non-positive dt does not change state', () {
      final GlassSpring spring = GlassSpring(x: 0.25, v: 0.5);
      expect(spring.step(1, 16, 0.6, 0), isFalse);
      expect(spring.x, 0.25);
      expect(spring.v, 0.5);
    });
  });

  group('pressedLens', () {
    const ({double w, double h}) rest = (w: 132, h: 68);
    const ({double w, double h}) held = (w: 245, h: 120);

    test('resting lens matches the reference RangeSlider state', () {
      final GlassLensState lens = pressedLens(
        press: 0,
        rest: rest,
        lens: held,
        frostAtRest: 0.88,
      );
      expect(lens.hx, 66);
      expect(lens.hy, 34);
      expect(lens.radius, 33);
      expect(lens.bevel, closeTo(28.56, 1e-9));
      expect(lens.frost, closeTo(0.88, 1e-9));
      expect(lens.refract, closeTo(1.0368, 1e-9));
      expect(lens.mag, 0);
      expect(lens.disp, closeTo(0.0144, 1e-9));
      expect(lens.rim, closeTo(0.08536, 1e-9));
      expect(lens.caustic, closeTo(0.0096, 1e-9));
      expect(lens.inner, closeTo(0.012, 1e-9));
      expect(lens.topRefl, closeTo(0.036, 1e-9));
      expect(lens.shadowOpacity, closeTo(0.00792, 1e-9));
      expect(lens.shadowSoftness, closeTo(20.4, 1e-9));
      expect(lens.shadowOffset, closeTo(11.0, 1e-9));
    });

    test('fully pressed lens is clear glass with full optics', () {
      final GlassLensState lens = pressedLens(
        press: 1,
        rest: rest,
        lens: held,
        frostAtRest: 0.88,
      );
      expect(lens.hx, 122.5);
      expect(lens.hy, 60);
      expect(lens.radius, 59);
      expect(lens.bevel, 62);
      expect(lens.frost, 0);
      expect(lens.refract, 37);
      expect(lens.disp, 0.12);
      expect(lens.rim, 0.55);
      expect(lens.caustic, 0.08);
      expect(lens.inner, 0.1);
      expect(lens.topRefl, 0.3);
      expect(lens.shadowOpacity, 0.12);
      expect(lens.shadowSoftness, 34);
      expect(lens.shadowOffset, 22);
    });

    test('press is clamped to the reference overshoot range', () {
      final GlassLensState high = pressedLens(
        press: 3,
        rest: rest,
        lens: held,
        frostAtRest: 0.5,
      );
      final GlassLensState clamped = pressedLens(
        press: 1.15,
        rest: rest,
        lens: held,
        frostAtRest: 0.5,
      );
      expect(high.hx, closeTo(clamped.hx, 1e-9));
      expect(high.bevel, closeTo(clamped.bevel, 1e-9));
      expect(high.frost, 0);
    });
  });

  group('GlassOptics', () {
    test('scaled keeps dimensionless terms and scales spatial optics', () {
      final GlassOptics scaled = GlassOptics.slider.scaled(0.5);
      expect(scaled.refraction, 18.5);
      expect(scaled.restRefraction, 3);
      expect(scaled.bevelWidth, 31);
      expect(scaled.shadowSoftness, 17);
      expect(scaled.shadowOffset, 11);
      expect(scaled.dispersion, 0.12);
      expect(scaled.rimIntensity, 0.55);
      expect(scaled.innerShading, 0.1);
    });

    test('forHeight scales the reference 120-unit lens to control height', () {
      final GlassOptics o = GlassOptics.forHeight(
        64,
        refractionScale: 0.9,
        dispersion: 0.08,
        rimIntensity: 0.7,
        magnification: 0.2,
      );
      expect(o.refraction, closeTo(37 * (64 / 120) * 0.9, 1e-9));
      expect(o.bevelWidth, closeTo(62 * (64 / 120), 1e-9));
      expect(o.dispersion, 0.08);
      expect(o.rimIntensity, 0.7);
      expect(o.magnification, 0.2);
    });
  });
}
