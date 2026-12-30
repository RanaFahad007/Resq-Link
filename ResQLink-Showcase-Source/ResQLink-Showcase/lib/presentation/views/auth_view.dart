import 'package:material_ui/material_ui.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/entry_field.dart';
import '../navigation/app_screen.dart';
import '../viewmodels/app_view_model.dart';

class AuthView {
  AuthView._();

  static Widget _input(
    AppViewModel vm,
    String key, {
    String? initial,
    bool password = false,
    IconData? icon,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: EntryField(
      key: ValueKey(key),
      label: key,
      initial: initial ?? vm.draft[key] ?? '',
      password: password,
      icon: icon,
      onChanged: (value) => vm.draft[key] = value,
    ),
  );

  static Widget _errorBanner(String message) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: panelCard([
      txt(message, 13, AppColors.red, 6),
    ], color: AppColors.errorSurface),
  );

  static List<Widget> login(AppViewModel vm) => [
    Align(
      alignment: Alignment.centerLeft,
      child: iconSymbol(vm.role.icon, vm.role.color, 64),
    ),
    AppSpacing.space,
    txt(vm.role.label, 15, vm.role.color, 8),
    AppSpacing.small,
    pageTitle('Welcome back', 'Sign in to continue to your ResQLink account.'),
    _input(
      vm,
      'Email address',
      initial: '',
      icon: Icons.person_outline_rounded,
    ),
    _input(vm, 'Password', password: true, icon: Icons.lock_outline_rounded),
    Align(
      alignment: Alignment.centerRight,
      child: textLink('Forgot password?', () {
        vm.authError = '';
        vm.go(AppScreen.forgot);
      }),
    ),
    if (vm.authError.isNotEmpty) _errorBanner(vm.authError),
    if (vm.authBusy) const LinearProgressIndicator(minHeight: 3),
    primaryAction(vm.authBusy ? 'Signing in…' : 'Sign in', () {
      if (!vm.authBusy) vm.signInWithEmail();
    }, Icons.login_rounded),
    AppSpacing.small,
    OutlinedButton.icon(
      onPressed: vm.authBusy ? null : vm.signInWithGoogle,
      icon: txt('G', 17, AppColors.blue, 8),
      label: txt('Continue with Google', 15, AppColors.ink, 7),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 52),
        side: const BorderSide(color: AppColors.line),
        shape: RoundedRectangleBorder(borderRadius: appRadius(15)),
        backgroundColor: AppColors.white,
      ),
    ),
    AppSpacing.small,
    OutlinedButton.icon(
      onPressed: vm.authBusy
          ? null
          : () {
              vm.authError = '';
              vm.draft['Phone number'] = '';
              vm.go(AppScreen.phoneSignIn);
            },
      icon: const Icon(Icons.phone_android_rounded, color: AppColors.teal),
      label: txt('Continue with phone', 15, AppColors.ink, 7),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 52),
        side: const BorderSide(color: AppColors.line),
        shape: RoundedRectangleBorder(borderRadius: appRadius(15)),
        backgroundColor: AppColors.white,
      ),
    ),
    AppSpacing.small,
    textLink('Create an account', () {
      vm.editing = false;
      vm.draft = {};
      vm.authError = '';
      vm.go(AppScreen.register);
    }),
    AppSpacing.space,
    desc('Your password is handled by Firebase Authentication.'),
  ];

  static List<Widget> register(AppViewModel vm) => [
    pageTitle(
      'Create account',
      '${vm.role.label} registration · Email and password are required.',
    ),
    _input(vm, 'Full name'),
    _input(vm, 'Email address'),
    _input(vm, 'Phone number'),
    _input(vm, 'Password', password: true),
    _input(vm, 'Confirm password', password: true),
    if (vm.authError.isNotEmpty) _errorBanner(vm.authError),
    if (vm.authBusy) const LinearProgressIndicator(minHeight: 3),
    primaryAction(vm.authBusy ? 'Creating account…' : 'Register', () {
      if (!vm.authBusy) vm.createAccount();
    }, Icons.person_add_alt_rounded),
    textLink('Already registered? Sign in', vm.goLogin),
  ];

  static List<Widget> phone(AppViewModel vm) =>
      vm.screen == AppScreen.phoneCode
      ? [
          pageTitle(
            'Verify your phone',
            'Enter the code sent to ${vm.activePhone}.',
          ),
          _input(vm, 'SMS code', icon: Icons.sms_outlined),
          if (vm.authError.isNotEmpty) _errorBanner(vm.authError),
          if (vm.authBusy) const LinearProgressIndicator(minHeight: 3),
          primaryAction('Verify and continue', () {
            if (!vm.authBusy) vm.verifyPhoneCode();
          }, Icons.verified_user_rounded),
          textLink('Resend code', () => vm.sendPhoneCode(resend: true)),
          textLink('Use another number', () {
            vm.authError = '';
            vm.goRoot(AppScreen.phoneSignIn);
          }),
        ]
      : [
          pageTitle(
            'Continue with phone',
            'We’ll text a one-time code to verify your number.',
          ),
          _input(vm, 'Phone number', icon: Icons.phone_android_rounded),
          desc('Include the country code, for example +923001234567.'),
          AppSpacing.space,
          if (vm.authError.isNotEmpty) _errorBanner(vm.authError),
          if (vm.authBusy) const LinearProgressIndicator(minHeight: 3),
          primaryAction('Send verification code', () {
            if (!vm.authBusy) vm.sendPhoneCode();
          }, Icons.sms_outlined),
          textLink('Back to sign in', vm.goLogin),
        ];

  static List<Widget> forgot(AppViewModel vm) => [
    pageTitle(
      'Reset your password',
      'We’ll email you a secure password reset link.',
    ),
    _input(vm, 'Email address'),
    if (vm.authError.isNotEmpty) _errorBanner(vm.authError),
    if (vm.authBusy) const LinearProgressIndicator(minHeight: 3),
    primaryAction('Send reset link', () {
      if (!vm.authBusy) vm.sendPasswordReset();
    }, Icons.email_outlined),
  ];

  static List<Widget> resetSent(AppViewModel vm) => [
    const SizedBox(height: 28),
    appArt('complete', 130),
    AppSpacing.space,
    pageTitle(
      'Check your inbox',
      'If an account uses that email, Firebase sent a password reset link.',
    ),
    AppSpacing.space,
    primaryAction('Back to sign in', vm.goLogin),
  ];
}
