import 'package:material_ui/material_ui.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/entry_field.dart';
import '../../domain/entities/app_role.dart';
import '../navigation/app_screen.dart';
import '../viewmodels/app_view_model.dart';

class ProfileView {
  ProfileView._();

  static Widget _input(AppViewModel vm, String key) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: EntryField(
      key: ValueKey(key),
      label: key,
      initial: vm.draft[key] ?? '',
      password: false,
      onChanged: (value) => vm.draft[key] = value,
    ),
  );

  static Future<void> _pickBirthDate(
    BuildContext context,
    AppViewModel vm,
  ) async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime(2000, 3, 12),
      firstDate: DateTime(1920),
      lastDate: DateTime.now(),
    );
    if (date != null && context.mounted) {
      vm.updateDraft(
        'Date of birth',
        MaterialLocalizations.of(context).formatMediumDate(date),
      );
    }
  }

  static List<Widget> setupForm(BuildContext context, AppViewModel vm) {
    final isBasic = vm.screen == AppScreen.basic;
    return [
      statusBadge(isBasic ? 'STEP 1 OF 2' : 'STEP 2 OF 2', AppColors.blue),
      AppSpacing.space,
      LinearProgressIndicator(
        value: isBasic ? 0.5 : 1,
        minHeight: 5,
        borderRadius: appRadius(),
      ),
      AppSpacing.space,
      pageTitle(
        vm.editing ? 'Edit profile' : 'Set up your profile',
        isBasic ? 'Personal information' : '${vm.role.label} details',
      ),
      if (isBasic) ...[
        _input(vm, 'Full name'),
        if (vm.editing) ...[_input(vm, 'Email address'), _input(vm, 'Phone number')],
        infoTile(
          Icons.calendar_today_rounded,
          AppColors.blue,
          'Date of birth',
          vm.draft['Date of birth'] ?? 'Select a date',
          () => _pickBirthDate(context, vm),
        ),
        AppSpacing.small,
        txt('Gender', 15, AppColors.ink, 7),
        chipOptions(
          const ['Female', 'Male', 'Prefer not to say'],
          vm.draft['Gender'] ?? AppConstants.defaultGender,
          (value) => vm.updateDraft('Gender', value),
        ),
        AppSpacing.space,
        primaryAction('Next', () => vm.go(AppScreen.details)),
      ] else ...[
        _input(vm, 'City'),
        _input(vm, 'Address'),
        _input(vm, 'CNIC (optional)'),
        if (vm.role == AppRole.driver) _input(vm, 'Driver licence number'),
        if (vm.role == AppRole.bank) _input(vm, 'Blood bank name'),
        if (vm.role == AppRole.donor) ...[
          txt('Blood group', 15, AppColors.ink, 7),
          chipOptions(
            AppConstants.bloodGroups,
            vm.draft['Blood group'] ?? vm.profile['Blood group']!,
            (value) => vm.updateDraft('Blood group', value),
          ),
          AppSpacing.space,
        ],
        primaryAction(
          vm.editing ? 'Save changes' : 'Finish profile',
          vm.saveProfile,
          Icons.check_rounded,
        ),
      ],
    ];
  }

  static List<Widget> setupDone(AppViewModel vm) => [
    const SizedBox(height: 28),
    appArt('complete', 130),
    AppSpacing.space,
    pageTitle(
      'Profile setup complete!',
      'Your ${vm.role.label} profile is saved to Cloud Firestore.',
    ),
    infoTile(
      Icons.check_circle,
      AppColors.teal,
      'Account created',
      vm.profile['Full name']!,
    ),
    infoTile(
      Icons.check_circle,
      AppColors.teal,
      'Profile completed',
      vm.role.label,
    ),
    AppSpacing.space,
    primaryAction('Start using ResQLink', () => vm.goRoot(AppScreen.home)),
  ];

  static List<Widget> profile(AppViewModel vm) => [
    bannerCard(
      vm.role.label,
      vm.profile['Full name']!,
      vm.profile['Email address']!,
      vm.role.icon,
    ),
    sectionHeader('My details'),
    panelCard([
      for (final entry in vm.profile.entries)
        if (entry.value.isNotEmpty &&
            entry.key != 'Email address' &&
            entry.key != 'Full name')
          dataRow(entry.key, entry.value),
    ]),
    AppSpacing.space,
    primaryAction(
      'Edit profile',
      () {
        vm.draft = Map.of(vm.profile);
        vm.editing = true;
        vm.go(AppScreen.basic);
      },
      Icons.edit_rounded,
      AppColors.ink,
    ),
    AppSpacing.small,
    textLink('Switch role', vm.chooseRole),
    textLink('Sign out', vm.signOut, AppColors.red),
    sectionHeader('Data sync'),
    desc('Your profile and requests are synced with Cloud Firestore.'),
  ];
}
