import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';
import 'app_widgets.dart';

class RouteMap extends StatelessWidget {
  final int stage;

  const RouteMap(this.stage, {super.key});

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: appRadius(),
    child: SizedBox(
      height: 195,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final clamped = stage.clamp(0, 4);
          return Stack(
            children: [
              const Positioned.fill(child: CustomPaint(painter: _StreetsPainter())),
              Positioned(
                left: w * .10 - 15,
                top: 120,
                child: const Icon(
                  Icons.location_on_rounded,
                  color: AppColors.red,
                  size: 33,
                ),
              ),
              Positioned(
                left: w * .86 - 16,
                top: 20,
                child: iconSymbol(
                  Icons.local_hospital_rounded,
                  AppColors.red,
                  32,
                ),
              ),
              AnimatedPositioned(
                duration: const Duration(milliseconds: 500),
                left: w * [.30, .30, .1, .61, .86][clamped] - 18,
                top: [122.0, 122.0, 131.0, 68.0, 33.0][clamped],
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: AppColors.ink,
                    borderRadius: appRadius(),
                    border: Border.all(color: AppColors.white, width: 2),
                  ),
                  child: const Icon(
                    Icons.airport_shuttle_rounded,
                    color: AppColors.white,
                    size: 21,
                  ),
                ),
              ),
              Positioned(
                left: 10,
                top: 10,
                child: statusBadge('Route preview', AppColors.blue),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _StreetsPainter extends CustomPainter {
  const _StreetsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawColor(const Color(0xffe0e8f1), BlendMode.srcOver);
    final paint = Paint()..color = const Color(0xffbfdfd4);
    for (final pos in [Offset(w * .27, 45), Offset(w * .82, 138)]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: pos, width: w * .22, height: 49),
          const Radius.circular(12),
        ),
        paint,
      );
    }
    paint
      ..color = AppColors.white
      ..strokeWidth = 6;
    for (double x = -40; x < w + 50; x += 49) {
      canvas.drawLine(Offset(x, 0), Offset(x + 44, h), paint);
    }
    for (double y = 10; y < h + 50; y += 38) {
      canvas.drawLine(Offset(0, y), Offset(w, y - 41), paint);
    }
    final path = Path()
      ..moveTo(w * .1, 150)
      ..lineTo(w * .42, 137)
      ..lineTo(w * .40, 94)
      ..lineTo(w * .88, 78)
      ..lineTo(w * .86, 49);
    paint
      ..strokeWidth = 10
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, paint);
    canvas.drawPath(
      path,
      paint
        ..color = AppColors.blue
        ..strokeWidth = 5,
    );
  }

  @override
  bool shouldRepaint(_StreetsPainter oldDelegate) => false;
}
