import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/live_map.dart';
import '../../domain/entities/entities.dart';
import '../app_scope.dart';
import 'common.dart';

/// Holds a place while a form is being filled in.
class PlaceController {
  PlaceController([Place? start])
    : address = TextEditingController(text: start?.address),
      spot = ValueNotifier(start == null ? null : (start.lat, start.lng));

  final TextEditingController address;
  final ValueNotifier<(double, double)?> spot;

  Place? get value {
    final at = spot.value;
    final text = address.text.trim();
    return at == null || text.isEmpty ? null : Place(text, at.$1, at.$2);
  }

  void dispose() {
    address.dispose();
    spot.dispose();
  }
}

/// An address in words, and a point from GPS or a tap on the map.
class PlacePicker extends StatelessWidget {
  const PlacePicker({required this.controller, required this.label, super.key});
  final PlaceController controller;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: controller.address,
        maxLength: 300,
        decoration: InputDecoration(
          labelText: label,
          helperText: 'House, street or a landmark the driver will know',
          helperMaxLines: 2,
          counterText: '',
          prefixIcon: const Icon(Icons.place_outlined, color: AppColors.muted),
        ),
      ),
      AppSpacing.small,
      ValueListenableBuilder(
        valueListenable: controller.spot,
        builder: (context, at, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LiveMap(
              key: ValueKey(at),
              height: 200,
              pins: [if (at != null) MapPin(at.$1, at.$2, label, Icons.place_rounded, AppColors.red)],
              onTap: (lat, lng) => controller.spot.value = (lat, lng),
            ),
            AppSpacing.small,
            desc(
              at == null
                  ? 'Use your location, or tap the map to place the pin.'
                  : 'Tap the map to move the pin.',
            ),
          ],
        ),
      ),
      Act(
        'Use my location',
        () async {
          final fix = await AppScope.of(context).location.current();
          controller.spot.value = (fix.lat, fix.lng);
        },
        icon: Icons.my_location_rounded,
        quiet: true,
        color: AppColors.blue,
      ),
    ],
  );
}
