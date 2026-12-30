import 'package:material_ui/material_ui.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../../domain/entities/app_role.dart';
import '../navigation/app_screen.dart';
import '../viewmodels/app_view_model.dart';

class OnboardingView {
  OnboardingView._();

  static List<Widget> splash() => [
    const SizedBox(height: 70),
    appArt('brand', 112),
    AppSpacing.space,
    Center(child: txt('Ambulance & blood support', 16, AppColors.ink, 7)),
    const SizedBox(height: 48),
    appArt('city', 160),
    const SizedBox(height: 36),
    const Center(child: CircularProgressIndicator(strokeWidth: 3)),
  ];

  static List<Widget> tour(BuildContext context, AppViewModel vm) {
    const images = ['ambulance', 'blood', 'assistant'];
    const names = [
      'Ambulance support',
      'Find blood nearby',
      'Meet your assistant',
    ];
    const bodies = [
      'Follow a request from pickup to hospital, with trip updates at every step.',
      'Explore local stock, request blood and see how volunteers respond.',
      'Learn how to use each service with a guided conversation.',
    ];
    final slide = vm.slide;
    return [
      const SizedBox(height: 18),
      panelCard([
        const SizedBox(height: 22),
        appArt(
          images[slide],
          MediaQuery.sizeOf(context).height < 630 ? 125 : 190,
        ),
        const SizedBox(height: 22),
      ], color: AppColors.tourSurface),
      const SizedBox(height: 28),
      Row(
        children: [
          for (int i = 0; i < 3; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              margin: const EdgeInsets.only(right: 5),
              width: i == slide ? 30 : 9,
              height: 8,
              decoration: BoxDecoration(
                color: i == slide ? AppColors.red : AppColors.line,
                borderRadius: appRadius(),
              ),
            ),
        ],
      ),
      const SizedBox(height: 22),
      pageTitle(names[slide], bodies[slide]),
      AppSpacing.space,
      primaryAction(
        slide == 2 ? 'Get started' : 'Next',
        () => slide == 2 ? vm.chooseRole() : vm.setSlide(slide + 1),
      ),
      if (slide > 0) textLink('Previous', () => vm.setSlide(slide - 1)),
      AppSpacing.space,
      desc('Connected to Firebase Authentication and Cloud Firestore.'),
    ];
  }

  static List<Widget> roles(AppViewModel vm) => [
    pageTitle(
      'Choose your role',
      'Select how you want to use ResQLink. You can switch roles at any time.',
    ),
    for (final role in AppRole.values.where((r) => r != AppRole.admin))
      infoTile(
        role.icon,
        role.color,
        role.label,
        role.subtitle,
        () => vm.selectRole(role),
      ),
    textLink('View introduction', () {
      vm.slide = 0;
      vm.goRoot(AppScreen.tour);
    }),
  ];
}
