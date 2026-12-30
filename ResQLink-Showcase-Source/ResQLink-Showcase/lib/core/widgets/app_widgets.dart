import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';

Text txt(
  String text, [
  double size = 14,
  Color color = AppColors.ink,
  int weight = 5,
]) => Text(
  text,
  style: TextStyle(
    fontSize: size,
    fontWeight: FontWeight.values[weight - 1],
    height: 1.32,
    letterSpacing: size >= 24 ? -.8 : 0,
    color: color,
  ),
);

Widget desc(String text) => txt(text, 14, AppColors.muted, 4);

Widget pageTitle(String heading, String subtitle) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    txt(heading, 29, AppColors.ink, 8),
    AppSpacing.small,
    desc(subtitle),
    AppSpacing.space,
  ],
);

Widget sectionHeader(String label) => Padding(
  padding: const EdgeInsets.only(top: 22, bottom: 12),
  child: txt(label, 18, AppColors.ink, 8),
);

Widget statusBadge(String text, [Color color = AppColors.teal]) => Align(
  alignment: Alignment.centerLeft,
  child: Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: Color.alphaBlend(color.withValues(alpha: .09), AppColors.white),
      borderRadius: appRadius(30),
    ),
    child: txt(text, 12, color, 7),
  ),
);

Widget iconSymbol(IconData icon, Color color, [double size = 46]) => Container(
  width: size,
  height: size,
  decoration: BoxDecoration(
    borderRadius: appRadius(size * .34),
    color: Color.alphaBlend(color.withValues(alpha: .09), AppColors.white),
  ),
  child: Icon(icon, size: size * .55, color: color),
);

Widget panelCard(
  List<Widget> items, {
  Color color = AppColors.white,
  double pad = 16,
  VoidCallback? tap,
}) => Material(
  color: color,
  shape: RoundedRectangleBorder(
    borderRadius: appRadius(),
    side: BorderSide(color: color == AppColors.white ? AppColors.line : color),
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

Widget infoTile(
  IconData icon,
  Color color,
  String name,
  String subtitle, [
  VoidCallback? tap,
]) => Padding(
  padding: const EdgeInsets.only(bottom: 10),
  child: panelCard(
    [
      Row(
        children: [
          iconSymbol(icon, color),
          AppSpacing.gap,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                txt(name, 16, AppColors.ink, 7),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  txt(subtitle, 13, AppColors.muted, 4),
                ],
              ],
            ),
          ),
          if (tap != null)
            const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        ],
      ),
    ],
    tap: tap,
    pad: 14,
  ),
);

Widget primaryAction(
  String label,
  VoidCallback onPressed, [
  IconData icon = Icons.arrow_forward_rounded,
  Color color = AppColors.red,
]) => FilledButton(
  onPressed: onPressed,
  style: FilledButton.styleFrom(
    minimumSize: const Size(0, 53),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    backgroundColor: color,
    shape: RoundedRectangleBorder(borderRadius: appRadius(15)),
  ),
  child: Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Flexible(child: txt(label, 16, AppColors.white, 7)),
      AppSpacing.gap,
      Icon(icon, color: AppColors.white, size: 21),
    ],
  ),
);

Widget textLink(
  String label,
  VoidCallback onPressed, [
  Color color = AppColors.blue,
]) => TextButton(onPressed: onPressed, child: txt(label, 14, color, 7));

Widget dataRow(String label, String value) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 7),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(flex: 4, child: txt(label, 14, AppColors.muted, 4)),
      AppSpacing.gap,
      Expanded(
        flex: 6,
        child: Align(
          alignment: Alignment.centerRight,
          child: txt(value, 14, AppColors.ink, 7),
        ),
      ),
    ],
  ),
);

Widget chipOptions(
  List<String> list,
  String current,
  ValueChanged<String> onSelect,
) => Wrap(
  spacing: 8,
  runSpacing: 2,
  children: [
    for (final item in list)
      ChoiceChip(
        label: txt(
          item,
          14,
          item == current ? AppColors.white : AppColors.ink,
          7,
        ),
        showCheckmark: false,
        selected: item == current,
        onSelected: (_) => onSelect(item),
        selectedColor: AppColors.ink,
        backgroundColor: AppColors.white,
        side: BorderSide(color: item == current ? AppColors.ink : AppColors.line),
        shape: RoundedRectangleBorder(borderRadius: appRadius(13)),
      ),
  ],
);

Widget unitStepper(
  int value,
  ValueChanged<int> onChanged, {
  int min = 1,
  int max = 8,
}) => Row(
  children: [
    IconButton.filledTonal(
      tooltip: 'Decrease',
      onPressed: value > min ? () => onChanged(value - 1) : null,
      icon: const Icon(Icons.remove),
    ),
    Expanded(child: Center(child: txt('$value', 23, AppColors.ink, 8))),
    IconButton.filledTonal(
      tooltip: 'Increase',
      onPressed: value < max ? () => onChanged(value + 1) : null,
      icon: const Icon(Icons.add),
    ),
  ],
);

Widget appArt(String asset, double height) => Center(
  child: ClipRRect(
    borderRadius: appRadius(22),
    child: Image.asset('assets/$asset.png', height: height, fit: BoxFit.contain),
  ),
);

Widget brandLogo() => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(color: AppColors.red, borderRadius: appRadius(11)),
      child: const Icon(
        Icons.monitor_heart_rounded,
        color: AppColors.white,
        size: 23,
      ),
    ),
    const SizedBox(width: 8),
    txt('ResQ', 21, AppColors.ink, 9),
    txt('Link', 21, AppColors.red, 9),
  ],
);

Widget bannerCard(
  String label,
  String heading,
  String body,
  IconData icon, {
  Widget? button,
  Color color = AppColors.ink,
}) => Container(
  clipBehavior: Clip.hardEdge,
  decoration: BoxDecoration(
    borderRadius: appRadius(24),
    gradient: LinearGradient(
      colors: [color, Color.lerp(color, AppColors.blue, .28)!],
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
                Icon(icon, color: AppColors.white, size: 29),
              ],
            ),
            AppSpacing.small,
            txt(heading, 25, AppColors.white, 8),
            AppSpacing.small,
            txt(body, 14, const Color(0xffedf4ff), 4),
            if (button != null) ...[AppSpacing.space, button],
          ],
        ),
      ),
    ],
  ),
);
