import 'package:flutter/material.dart';

/// Faded campus photo behind every page, with soft diagonal light above it.
class CampusBackground extends StatelessWidget {
  final Widget child;
  const CampusBackground({super.key, required this.child});

  static const photo = AssetImage('assets/campus.jpg');
  static const _mist = Color(0xFFF1F4F9);

  /// How strongly the photo shows, from 0 (hidden) to 1. Text sits on top, so keep it low.
  static const _strength = 0.2;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        const RepaintBoundary(child: CustomPaint(painter: _LightPainter())),
        Align(
          alignment: Alignment.bottomCenter,
          child: FractionallySizedBox(
            widthFactor: 1,
            heightFactor: 0.5,
            child: RepaintBoundary(
              // Fades the photo in from the top, so it has no visible edge.
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (rect) => LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: _strength),
                    Colors.black.withValues(alpha: _strength),
                  ],
                  stops: const [0, 0.5, 1],
                ).createShader(rect),
                // The building is right of centre in the photo.
                child: const Image(
                  image: photo,
                  fit: BoxFit.cover,
                  alignment: Alignment(0.45, 1),
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
        ),
        child,
      ]);
}

/// Gives each page its own campus background. Scaffolds are transparent, so
/// without this the previous page would show through while a page slides in.
class CampusTransitionsBuilder extends PageTransitionsBuilder {
  final PageTransitionsBuilder inner;
  const CampusTransitionsBuilder(this.inner);

  @override
  Duration get transitionDuration => inner.transitionDuration;

  @override
  Duration get reverseTransitionDuration => inner.reverseTransitionDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition => inner.delegatedTransition;

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
          Animation<double> secondaryAnimation, Widget child) =>
      inner.buildTransitions(route, context, animation, secondaryAnimation, CampusBackground(child: child));
}

class _LightPainter extends CustomPainter {
  const _LightPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = CampusBackground._mist);

    /// A wide diagonal band of light; positions are fractions of the width.
    void band(double a, double b, double c, double d, int alpha) => canvas.drawPath(
          Path()
            ..moveTo(size.width * a, 0)
            ..lineTo(size.width * b, 0)
            ..lineTo(size.width * c, size.height)
            ..lineTo(size.width * d, size.height)
            ..close(),
          Paint()..color = Colors.white.withAlpha(alpha),
        );
    band(-0.9, -0.1, 1.3, 0.3, 120);
    band(0.1, 0.45, 1.9, 1.4, 150);
    band(0.75, 1.0, 2.4, 2.0, 110);
  }

  @override
  bool shouldRepaint(_LightPainter oldDelegate) => false;
}
