import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/entry_field.dart';
import '../../domain/entities/entities.dart';
import '../../domain/repositories/repositories.dart';
import '../app_scope.dart';
import 'common.dart';

IconData roleIcon(AppRole role) => switch (role) {
  AppRole.patient => Icons.favorite_rounded,
  AppRole.donor => Icons.water_drop_rounded,
  AppRole.driver => Icons.airport_shuttle_rounded,
  _ => Icons.local_hospital_rounded,
};
Color roleColor(AppRole role) => switch (role) {
  AppRole.patient => AppColors.red,
  AppRole.donor => AppColors.violet,
  AppRole.driver => AppColors.blue,
  _ => AppColors.teal,
};

enum _Step { tour, signIn, role, register, forgot, reset, phone, sms }

/// Everything before someone is signed in.
class AuthView extends StatefulWidget {
  const AuthView({this.startAtSignIn = false, this.onTourDone, super.key});
  final bool startAtSignIn;
  final VoidCallback? onTourDone;

  @override
  State<AuthView> createState() => _AuthViewState();
}

class _AuthViewState extends State<AuthView> {
  late _Step _step = widget.startAtSignIn ? _Step.signIn : _Step.tour;
  int _slide = 0;
  AppRole _role = AppRole.patient;
  String _smsId = '';
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController(text: '+92');
  final _password = TextEditingController();
  final _code = TextEditingController();

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _password, _code]) {
      c.dispose();
    }
    super.dispose();
  }

  void _go(_Step step) => setState(() {
    if (_step == _Step.tour) widget.onTourDone?.call();
    _password.clear();
    _code.clear();
    _step = step;
  });

  _Step? get _previous => switch (_step) {
    _Step.tour || _Step.signIn => null,
    _Step.role || _Step.forgot || _Step.phone => _Step.signIn,
    _Step.register => _Step.role,
    _Step.reset => _Step.forgot,
    _Step.sms => _Step.phone,
  };

  /// Runs [work] only when every field on the form is valid.
  Future<void> Function() _checked(Future<void> Function() work) => () async {
    if (_form.currentState!.validate()) await work();
  };

  Widget _field(
    String label,
    TextEditingController c, {
    IconData? icon,
    TextInputType keyboard = TextInputType.text,
    bool password = false,
    String? hint,
    Iterable<String>? autofill,
    String? Function(String)? check,
  }) => EntryField(
    key: ValueKey('$_step$label'),
    label: label,
    controller: c,
    icon: icon,
    keyboard: keyboard,
    password: password,
    hint: hint,
    autofill: autofill,
    check: check,
  );

  Widget get _emailField => _field(
    'Email address',
    _email,
    icon: Icons.mail_outline_rounded,
    keyboard: TextInputType.emailAddress,
    autofill: const [AutofillHints.email],
    check: checkEmail,
  );
  Widget get _phoneField => _field(
    'Phone number',
    _phone,
    icon: Icons.phone_outlined,
    keyboard: TextInputType.phone,
    hint: 'With country code, for example +923001234567',
    autofill: const [AutofillHints.telephoneNumber],
    check: checkPhone,
  );
  Widget get _codeField => _field(
    '6-digit code',
    _code,
    icon: Icons.pin_outlined,
    keyboard: TextInputType.number,
    autofill: const [AutofillHints.oneTimeCode],
    check: checkCode,
  );

  List<Widget> _content(BuildContext context) {
    final scope = AppScope.of(context);
    final session = scope.session;
    final firebase = scope.firebase;
    return switch (_step) {
      _Step.tour => _tour(context),
      _Step.signIn => [
        pageTitle('Welcome back', 'Sign in to continue.'),
        if (session.error.isNotEmpty) note(session.error, color: AppColors.red),
        _emailField,
        _field(
          'Password',
          _password,
          icon: Icons.lock_outline_rounded,
          password: true,
          autofill: const [AutofillHints.password],
        ),
        Align(alignment: Alignment.centerRight, child: textLink('Forgot password?', () => _go(_Step.forgot))),
        Act('Sign in', _checked(() => session.signIn(_email.text.trim(), _password.text))),
        if (firebase != null) ...[
          Act(
            'Continue with Google',
            () async {
              final role = await _askRole();
              if (role == null) return;
              final token = await firebase.google();
              if (token != null) await session.signInWithFirebase(token, role);
            },
            icon: Icons.account_circle_outlined,
            quiet: true,
            color: AppColors.ink,
          ),
          Act(
            'Continue with phone',
            () async => _go(_Step.phone),
            icon: Icons.sms_outlined,
            quiet: true,
            color: AppColors.ink,
          ),
        ],
        AppSpacing.space,
        Center(child: textLink('New here? Create an account', () => _go(_Step.role))),
      ],
      _Step.role => [
        pageTitle('How will you use ResQLink?', 'Each account has one role. It cannot be changed later.'),
        for (final role in AppRole.signUp)
          infoTile(roleIcon(role), roleColor(role), role.label, role.subtitle, () {
            _role = role;
            _go(_Step.register);
          }),
      ],
      _Step.register => [
        pageTitle('Create your account', '${_role.label} account'),
        _field('Full name', _name, icon: Icons.person_outline_rounded, autofill: const [AutofillHints.name]),
        _emailField,
        _phoneField,
        _field(
          'Password',
          _password,
          icon: Icons.lock_outline_rounded,
          password: true,
          hint: 'At least 8 characters',
          autofill: const [AutofillHints.newPassword],
          check: checkPassword,
        ),
        Act(
          'Create account',
          _checked(
            () => session.register({
              'name': _name.text.trim(),
              'email': _email.text.trim(),
              'phone': _phone.text.trim(),
              'password': _password.text,
              'role': _role.name,
            }),
          ),
        ),
      ],
      _Step.forgot => [
        pageTitle('Reset your password', 'We will email you a 6-digit code.'),
        _emailField,
        Act(
          'Send code',
          _checked(() async {
            await session.forgotPassword(_email.text.trim());
            if (!mounted) return;
            _go(_Step.reset);
            say(this.context, 'If an account uses that email, a code has been sent.');
          }),
        ),
      ],
      _Step.reset => [
        pageTitle('Choose a new password', 'Enter the code sent to ${_email.text.trim()}.'),
        _codeField,
        _field(
          'New password',
          _password,
          icon: Icons.lock_outline_rounded,
          password: true,
          hint: 'At least 8 characters',
          check: checkPassword,
        ),
        Act(
          'Change password',
          _checked(() async {
            await session.resetPassword(_email.text.trim(), _code.text.trim(), _password.text);
            if (!mounted) return;
            _go(_Step.signIn);
            say(this.context, 'Password changed. Sign in with it now.');
          }),
        ),
      ],
      _Step.phone => [
        pageTitle('Sign in with your phone', 'We will send a code by SMS.'),
        _phoneField,
        Act(
          'Send SMS',
          _checked(
            () => firebase!.sendSms(
              _phone.text.trim(),
              (id) {
                if (!mounted) return;
                _smsId = id;
                _go(_Step.sms);
              },
              (Failure e) {
                if (mounted) say(this.context, e.message, bad: true);
              },
            ),
          ),
        ),
      ],
      _Step.sms => [
        pageTitle('Enter the SMS code', 'Sent to ${_phone.text.trim()}.'),
        _codeField,
        Act(
          'Sign in',
          _checked(() async {
            final role = await _askRole();
            if (role == null) return;
            await session.signInWithFirebase(await firebase!.confirmSms(_smsId, _code.text.trim()), role);
          }),
        ),
      ],
    };
  }

  /// Used only when the account is new; an existing account keeps its role.
  Future<AppRole?> _askRole() => showModalBottomSheet<AppRole>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            txt('If you are new, what is your role?', 19, AppColors.ink, 8),
            AppSpacing.small,
            desc('An existing account keeps the role it already has.'),
            AppSpacing.space,
            for (final role in AppRole.signUp)
              infoTile(
                roleIcon(role),
                roleColor(role),
                role.label,
                role.subtitle,
                () => Navigator.pop(context, role),
              ),
          ],
        ),
      ),
    ),
  );

  List<Widget> _tour(BuildContext context) {
    const slides = [
      (
        'ambulance',
        'Ambulance support',
        'Ask for an ambulance and follow it on the map from pickup to hospital.',
      ),
      (
        'blood',
        'Find blood nearby',
        'Compare verified blood banks by stock, distance and fee, or ask nearby donors.',
      ),
      ('assistant', 'Ask for help', 'The assistant answers questions and takes you to the right screen.'),
    ];
    final (image, title, body) = slides[_slide];
    return [
      AppSpacing.space,
      panelCard([
        AppSpacing.space,
        appArt(image, MediaQuery.sizeOf(context).height < 630 ? 125 : 190),
        AppSpacing.space,
      ], color: AppColors.tourSurface),
      const SizedBox(height: 24),
      Semantics(
        label: 'Page ${_slide + 1} of 3',
        child: Row(
          children: [
            for (int i = 0; i < 3; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 240),
                margin: const EdgeInsets.only(right: 5),
                width: i == _slide ? 30 : 9,
                height: 8,
                decoration: BoxDecoration(
                  color: i == _slide ? AppColors.red : AppColors.line,
                  borderRadius: appRadius(),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      pageTitle(title, body),
      primaryAction(
        _slide == 2 ? 'Get started' : 'Next',
        () => _slide == 2 ? _go(_Step.signIn) : setState(() => _slide++),
      ),
      if (_slide < 2) textLink('Skip', () => _go(_Step.signIn)),
    ];
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _previous == null,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && _previous != null) _go(_previous!);
    },
    child: Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: _previous == null ? null : BackButton(onPressed: () => _go(_previous!)),
        title: FittedBox(fit: BoxFit.scaleDown, child: brandLogo()),
      ),
      body: Form(
        key: _form,
        child: AutofillGroup(
          key: ValueKey(_step),
          child: PageBody(key: ValueKey((_step, _slide)), children: _content(context)),
        ),
      ),
    ),
  );
}

/// The email check that follows registration.
class VerifyView extends StatefulWidget {
  const VerifyView({super.key});
  @override
  State<VerifyView> createState() => _VerifyViewState();
}

class _VerifyViewState extends State<VerifyView> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = AppScope.of(context).session;
    return Scaffold(
      appBar: AppBar(
        title: FittedBox(fit: BoxFit.scaleDown, child: brandLogo()),
      ),
      body: Form(
        key: _form,
        child: PageBody(
          children: [
            pageTitle(
              'Check your email',
              'Enter the 6-digit code sent to ${session.account?.email ?? 'you'}.',
            ),
            EntryField(
              label: '6-digit code',
              controller: _code,
              icon: Icons.pin_outlined,
              keyboard: TextInputType.number,
              autofill: const [AutofillHints.oneTimeCode],
              check: checkCode,
            ),
            Act('Verify email', () async {
              if (_form.currentState!.validate()) await session.verify(_code.text.trim());
            }),
            AppSpacing.small,
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                textLink(
                  'Send a new code',
                  () => attempt(context, session.resendCode, 'A new code has been sent.'),
                ),
                textLink('Use another account', session.signOut),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
