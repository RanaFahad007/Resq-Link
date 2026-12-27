import 'package:material_ui/material_ui.dart';

const red = Color(0xffdc2647),
    ink = Color(0xff122743),
    muted = Color(0xff566981),
    teal = Color(0xff00796f),
    blue = Color(0xff305fc6),
    violet = Color(0xff6a4ab3),
    line = Color(0xffdfe6ef),
    paper = Color(0xfff6f8fc),
    white = Colors.white;
const space = SizedBox(height: 16),
    small = SizedBox(height: 8),
    gap = SizedBox(width: 12);
BorderRadius round([double n = 20]) => BorderRadius.circular(n);
Text txt(String t, [double size = 14, Color c = ink, int weight = 5]) => Text(
  t,
  style: TextStyle(
    fontSize: size,
    fontWeight: FontWeight.values[weight - 1],
    height: 1.32,
    letterSpacing: size >= 24 ? -.8 : 0,
    color: c,
  ),
);
Widget desc(String t) => txt(t, 14, muted, 4);
Widget title(String t, String sub) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [txt(t, 29, ink, 8), small, desc(sub), space],
);
Widget section(String s) => Padding(
  padding: const EdgeInsets.only(top: 22, bottom: 12),
  child: txt(s, 18, ink, 8),
);
Widget badge(String text, [Color c = teal]) => Align(
  alignment: Alignment.centerLeft,
  child: Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: Color.alphaBlend(c.withValues(alpha: .09), white),
      borderRadius: round(30),
    ),
    child: txt(text, 12, c, 7),
  ),
);
Widget symbol(IconData icon, Color c, [double size = 46]) => Container(
  width: size,
  height: size,
  decoration: BoxDecoration(
    borderRadius: round(size * .34),
    color: Color.alphaBlend(c.withValues(alpha: .09), white),
  ),
  child: Icon(icon, size: size * .55, color: c),
);
Widget panel(
  List<Widget> items, {
  Color color = white,
  double pad = 16,
  VoidCallback? tap,
}) => Material(
  color: color,
  shape: RoundedRectangleBorder(
    borderRadius: round(),
    side: BorderSide(color: color == white ? line : color),
  ),
  clipBehavior: Clip.antiAlias,
  child: InkWell(
    onTap: tap,
    child: Padding(
      padding: EdgeInsets.all(pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: items,
      ),
    ),
  ),
);
Widget tile(
  IconData i,
  Color c,
  String name,
  String sub, [
  VoidCallback? tap,
]) => Padding(
  padding: const EdgeInsets.only(bottom: 10),
  child: panel(
    [
      Row(
        children: [
          symbol(i, c),
          gap,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                txt(name, 16, ink, 7),
                if (sub.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  txt(sub, 13, muted, 4),
                ],
              ],
            ),
          ),
          if (tap != null)
            const Icon(Icons.chevron_right_rounded, color: muted),
        ],
      ),
    ],
    tap: tap,
    pad: 14,
  ),
);
Widget action(
  String s,
  VoidCallback f, [
  IconData i = Icons.arrow_forward_rounded,
  Color c = red,
]) => FilledButton(
  onPressed: f,
  style: FilledButton.styleFrom(
    minimumSize: const Size(0, 53),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    backgroundColor: c,
    shape: RoundedRectangleBorder(borderRadius: round(15)),
  ),
  child: Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Flexible(child: txt(s, 16, white, 7)),
      gap,
      Icon(i, color: white, size: 21),
    ],
  ),
);
Widget link(String s, VoidCallback f, [Color c = blue]) =>
    TextButton(onPressed: f, child: txt(s, 14, c, 7));
Widget data(String label, String value) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 7),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(flex: 4, child: txt(label, 14, muted, 4)),
      gap,
      Expanded(
        flex: 6,
        child: Align(
          alignment: Alignment.centerRight,
          child: txt(value, 14, ink, 7),
        ),
      ),
    ],
  ),
);
Widget options(
  List<String> list,
  String current,
  ValueChanged<String> select,
) => Wrap(
  spacing: 8,
  runSpacing: 2,
  children: [
    for (final x in list)
      ChoiceChip(
        label: txt(x, 14, x == current ? white : ink, 7),
        showCheckmark: false,
        selected: x == current,
        onSelected: (_) => select(x),
        selectedColor: ink,
        backgroundColor: white,
        side: BorderSide(color: x == current ? ink : line),
        shape: RoundedRectangleBorder(borderRadius: round(13)),
      ),
  ],
);
Widget stepper(
  int value,
  ValueChanged<int> change, {
  int min = 1,
  int max = 8,
}) => Row(
  children: [
    IconButton.filledTonal(
      tooltip: 'Decrease',
      onPressed: value > min ? () => change(value - 1) : null,
      icon: const Icon(Icons.remove),
    ),
    Expanded(child: Center(child: txt('$value', 23, ink, 8))),
    IconButton.filledTonal(
      tooltip: 'Increase',
      onPressed: value < max ? () => change(value + 1) : null,
      icon: const Icon(Icons.add),
    ),
  ],
);
Widget art(String asset, double h) => Center(
  child: ClipRRect(
    borderRadius: round(22),
    child: Image.asset('assets/$asset.png', height: h, fit: BoxFit.contain),
  ),
);
Widget logo() => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(color: red, borderRadius: round(11)),
      child: const Icon(Icons.monitor_heart_rounded, color: white, size: 23),
    ),
    const SizedBox(width: 8),
    txt('ResQ', 21, ink, 9),
    txt('Link', 21, red, 9),
  ],
);
Widget bannerCard(
  String label,
  String name,
  String body,
  IconData icon, {
  Widget? button,
  Color color = ink,
}) => Container(
  clipBehavior: Clip.hardEdge,
  decoration: BoxDecoration(
    borderRadius: round(24),
    gradient: LinearGradient(
      colors: [color, Color.lerp(color, blue, .28)!],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
  ),
  child: Stack(
    children: [
      Positioned(
        top: -52,
        right: -36,
        child: Container(
          height: 200,
          width: 200,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: .055),
              width: 35,
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: txt(
                    label.toUpperCase(),
                    12,
                    const Color(0xffddedff),
                    7,
                  ),
                ),
                Icon(icon, color: white, size: 29),
              ],
            ),
            small,
            txt(name, 25, white, 8),
            small,
            txt(body, 14, const Color(0xffedf4ff), 4),
            if (button != null) ...[space, button],
          ],
        ),
      ),
    ],
  ),
);

class RouteMap extends StatelessWidget {
  final int stage;
  const RouteMap(this.stage, {super.key});
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: round(),
    child: SizedBox(
      height: 195,
      child: LayoutBuilder(
        builder: (context, b) {
          final w = b.maxWidth;
          return Stack(
            children: [
              const Positioned.fill(child: CustomPaint(painter: Streets())),
              Positioned(
                left: w * .10 - 15,
                top: 120,
                child: const Icon(
                  Icons.location_on_rounded,
                  color: red,
                  size: 33,
                ),
              ),
              Positioned(
                left: w * .86 - 16,
                top: 20,
                child: symbol(Icons.local_hospital_rounded, red, 32),
              ),
              AnimatedPositioned(
                duration: const Duration(milliseconds: 500),
                left: w * [.30, .30, .1, .61, .86][stage] - 18,
                top: [122.0, 122.0, 131.0, 68.0, 33.0][stage],
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: ink,
                    borderRadius: round(),
                    border: Border.all(color: white, width: 2),
                  ),
                  child: const Icon(
                    Icons.airport_shuttle_rounded,
                    color: white,
                    size: 21,
                  ),
                ),
              ),
              Positioned(
                left: 10,
                top: 10,
                child: badge('Simulated route', blue),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class Streets extends CustomPainter {
  const Streets();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawColor(const Color(0xffe0e8f1), BlendMode.srcOver);
    final p = Paint()..color = const Color(0xffbfdfd4);
    for (final pos in [Offset(w * .27, 45), Offset(w * .82, 138)]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: pos, width: w * .22, height: 49),
          const Radius.circular(12),
        ),
        p,
      );
    }
    p
      ..color = white
      ..strokeWidth = 6;
    for (double x = -40; x < w + 50; x += 49) {
      canvas.drawLine(Offset(x, 0), Offset(x + 44, h), p);
    }
    for (double y = 10; y < h + 50; y += 38) {
      canvas.drawLine(Offset(0, y), Offset(w, y - 41), p);
    }
    final path = Path()
      ..moveTo(w * .1, 150)
      ..lineTo(w * .42, 137)
      ..lineTo(w * .40, 94)
      ..lineTo(w * .88, 78)
      ..lineTo(w * .86, 49);
    p
      ..strokeWidth = 10
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, p);
    canvas.drawPath(
      path,
      p
        ..color = blue
        ..strokeWidth = 5,
    );
  }

  @override
  bool shouldRepaint(Streets oldDelegate) => false;
}
