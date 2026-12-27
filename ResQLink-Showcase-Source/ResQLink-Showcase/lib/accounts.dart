part of 'main.dart';

extension _Accounts on _ShowcaseState {
  List<Widget> tour() {
    final images = ['ambulance', 'blood', 'assistant'];
    final names = [
      'Ambulance support',
      'Find blood nearby',
      'Meet your assistant',
    ];
    final body = [
      'Follow a request from pickup to hospital, with trip updates at every step.',
      'Explore local stock, request blood and see how volunteers respond.',
      'Learn how to use each service with a guided conversation.',
    ];
    return [
      const SizedBox(height: 18),
      panel([
        const SizedBox(height: 22),
        art(images[slide], MediaQuery.sizeOf(context).height < 630 ? 125 : 190),
        const SizedBox(height: 22),
      ], color: const Color(0xffe9f1fc)),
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
                color: i == slide ? red : line,
                borderRadius: round(),
              ),
            ),
        ],
      ),
      const SizedBox(height: 22),
      title(names[slide], body[slide]),
      space,
      action(
        slide == 2 ? 'Get started' : 'Next',
        () => slide == 2 ? choose() : change(() => slide++),
      ),
      if (slide > 0) link('Previous', () => change(() => slide--)),
      space,
      desc('Offline demonstration only. No emergency services are contacted.'),
    ];
  }

  List<Widget> roles() => [
    title(
      'Choose your role',
      'Explore ResQLink with sample data. You can switch roles at any time.',
    ),
    for (final r in Role.values.where((r) => r != Role.admin))
      tile(r.icon, r.color, r.label, r.subtitle, () {
        role = r;
        login();
      }),
    link('View introduction', () {
      slide = 0;
      root(Screen.tour);
    }),
  ];
  Widget input(
    String key, {
    String? initial,
    ValueChanged<String>? onChange,
    bool password = false,
    IconData? icon,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Entry(
      key: ValueKey(key),
      label: key,
      initial: initial ?? draft[key] ?? '',
      password: password,
      icon: icon,
      onChange:
          onChange ??
          (v) {
            draft[key] = v;
          },
    ),
  );
  List<Widget> signIn() => [
    Align(
      alignment: Alignment.centerLeft,
      child: symbol(role.icon, role.color, 64),
    ),
    space,
    txt(role.label, 15, role.color, 8),
    small,
    title('Welcome back', 'Sign in to continue to your ResQLink account.'),
    input(
      'Email address',
      initial: '',
      icon: Icons.person_outline_rounded,
    ),
    input('Password', password: true, icon: Icons.lock_outline_rounded),
    Align(
      alignment: Alignment.centerRight,
      child: link('Forgot password?', () {
        authError = '';
        go(Screen.forgot);
      }),
    ),
    if (authError.isNotEmpty) _authErrorPanel(),
    if (authBusy) const LinearProgressIndicator(minHeight: 3),
    action(authBusy ? 'Signing in…' : 'Sign in', () {
      if (!authBusy) signInWithEmail();
    }, Icons.login_rounded),
    small,
    OutlinedButton.icon(
      onPressed: authBusy ? null : signInWithGoogle,
      icon: txt('G', 17, blue, 8),
      label: txt('Continue with Google', 15, ink, 7),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 52),
        side: const BorderSide(color: line),
        shape: RoundedRectangleBorder(borderRadius: round(15)),
        backgroundColor: white,
      ),
    ),
    small,
    OutlinedButton.icon(
      onPressed: authBusy
          ? null
          : () {
              authError = '';
              draft['Phone number'] = '';
              go(Screen.phoneSignIn);
            },
      icon: const Icon(Icons.phone_android_rounded, color: teal),
      label: txt('Continue with phone', 15, ink, 7),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 52),
        side: const BorderSide(color: line),
        shape: RoundedRectangleBorder(borderRadius: round(15)),
        backgroundColor: white,
      ),
    ),
    small,
    link('Create an account', () {
      editing = false;
      draft = {};
      go(Screen.register);
    }),
    space,
    desc('Your password is handled by Firebase Authentication.'),
  ];

  Widget _authErrorPanel() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: panel([txt(authError, 13, red, 6)], color: const Color(0xfffff0f2)),
  );

  Future<void> _authenticated(User? user) async {
    if (user == null || !mounted) return;
    profile['Email address'] = user.email ?? profile['Email address']!;
    profile['Full name'] = user.displayName?.trim().isNotEmpty == true
        ? user.displayName!.trim()
        : profile['Full name']!;
    profile['Phone number'] = user.phoneNumber ?? profile['Phone number']!;
    draft.remove('Password');
    draft.remove('Confirm password');
    draft.remove('Confirm new password');
    demo.events.insert(0, '${role.label} signed in');
    root(Screen.home);
  }

  Future<void> signInWithEmail() async {
    final email = (draft['Email address'] ?? '').trim();
    final password = draft['Password'] ?? '';
    if (email.isEmpty || password.isEmpty) {
      update(() => authError = 'Enter your email address and password.');
      return;
    }
    update(() {
      authBusy = true;
      authError = '';
    });
    try {
      final credential = await AuthService.instance.signInWithEmail(
        email,
        password,
      );
      await _authenticated(credential.user);
    } on FirebaseAuthException catch (error) {
      if (mounted) update(() => authError = authErrorMessage(error));
    } catch (_) {
      if (mounted) update(() => authError = 'Could not sign in. Try again.');
    } finally {
      if (mounted) update(() => authBusy = false);
    }
  }

  Future<void> signInWithGoogle() async {
    update(() {
      authBusy = true;
      authError = '';
    });
    try {
      final credential = await AuthService.instance.signInWithGoogle();
      await _authenticated(credential.user);
    } on FirebaseAuthException catch (error) {
      if (mounted) update(() => authError = authErrorMessage(error));
    } catch (error) {
      final message = error.toString().toLowerCase();
      if (mounted) {
        update(
          () => authError = message.contains('cancel')
              ? 'Google sign-in was cancelled.'
              : 'Google sign-in failed. Check the Firebase Google provider setup.',
        );
      }
    } finally {
      if (mounted) update(() => authBusy = false);
    }
  }

  Future<void> createAccount() async {
    final name = (draft['Full name'] ?? '').trim();
    final email = (draft['Email address'] ?? '').trim();
    final password = draft['Password'] ?? '';
    final confirm = draft['Confirm password'] ?? '';
    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      update(() => authError = 'Enter your name, email and password.');
      return;
    }
    if (password != confirm) {
      update(() => authError = 'The passwords do not match.');
      return;
    }
    update(() {
      authBusy = true;
      authError = '';
    });
    try {
      final credential = await AuthService.instance.createAccount(
        email,
        password,
      );
      await credential.user?.updateDisplayName(name);
      draft.remove('Password');
      draft.remove('Confirm password');
      if (mounted) go(Screen.basic);
    } on FirebaseAuthException catch (error) {
      if (mounted) update(() => authError = authErrorMessage(error));
    } catch (_) {
      if (mounted) update(() => authError = 'Could not create your account.');
    } finally {
      if (mounted) update(() => authBusy = false);
    }
  }

  Future<void> sendPhoneCode({bool resend = false}) async {
    final phone = (draft['Phone number'] ?? '').trim();
    if (!RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(phone)) {
      update(
        () => authError = 'Use international format, for example +923001234567.',
      );
      return;
    }
    update(() {
      authBusy = true;
      authError = '';
      activePhone = phone;
      phoneAutoCompleting = false;
    });
    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: phone,
        forceResendingToken: resend ? phoneResendToken : null,
        verificationCompleted: (credential) async {
          if (!mounted) return;
          phoneAutoCompleting = true;
          try {
            final result = await FirebaseAuth.instance.signInWithCredential(
              credential,
            );
            if (!mounted) return;
            update(() => authBusy = false);
            await _authenticated(result.user);
          } on FirebaseAuthException catch (error) {
            if (mounted) {
              update(() {
                authBusy = false;
                authError = authErrorMessage(error);
              });
            }
          }
        },
        verificationFailed: (error) {
          if (mounted) {
            update(() {
              authBusy = false;
              authError = authErrorMessage(error);
            });
          }
        },
        codeSent: (verificationId, resendToken) {
          if (!mounted || phoneAutoCompleting) return;
          update(() {
            authBusy = false;
            phoneVerificationId = verificationId;
            phoneResendToken = resendToken;
            authError = '';
            if (page != Screen.phoneCode) stack.add(Screen.phoneCode);
          });
        },
        codeAutoRetrievalTimeout: (verificationId) {
          phoneVerificationId = verificationId;
        },
      );
    } on FirebaseAuthException catch (error) {
      if (mounted) {
        update(() {
          authBusy = false;
          authError = authErrorMessage(error);
        });
      }
    }
  }

  Future<void> verifyPhoneCode() async {
    final code = (draft['SMS code'] ?? '').trim();
    if (code.length < 6) {
      update(() => authError = 'Enter the 6-digit code from your SMS.');
      return;
    }
    update(() {
      authBusy = true;
      authError = '';
    });
    try {
      final credential = await AuthService.instance.signInWithPhoneCode(
        phoneVerificationId,
        code,
      );
      await _authenticated(credential.user);
    } on FirebaseAuthException catch (error) {
      if (mounted) update(() => authError = authErrorMessage(error));
    } finally {
      if (mounted) update(() => authBusy = false);
    }
  }

  Future<void> sendPasswordReset() async {
    final email = (draft['Email address'] ?? '').trim();
    if (email.isEmpty) {
      update(() => authError = 'Enter your account email address.');
      return;
    }
    update(() {
      authBusy = true;
      authError = '';
    });
    try {
      await AuthService.instance.sendPasswordReset(email);
      root(Screen.reset);
    } on FirebaseAuthException catch (error) {
      if (mounted) update(() => authError = authErrorMessage(error));
    } finally {
      if (mounted) update(() => authBusy = false);
    }
  }

  Future<void> signOutAccount() async {
    try {
      await AuthService.instance.signOut();
      draft.clear();
      authError = '';
      login();
    } catch (_) {
      notify('Could not sign out. Try again.');
    }
  }

  List<Widget> phoneAuthForm() => page == Screen.phoneCode
      ? [
          title('Verify your phone', 'Enter the code sent to $activePhone.'),
          input('SMS code', icon: Icons.sms_outlined),
          if (authError.isNotEmpty) _authErrorPanel(),
          if (authBusy) const LinearProgressIndicator(minHeight: 3),
          action('Verify and continue', () {
            if (!authBusy) verifyPhoneCode();
          }, Icons.verified_user_rounded),
          link('Resend code', () => sendPhoneCode(resend: true)),
          link('Use another number', () {
            authError = '';
            root(Screen.phoneSignIn);
          }),
        ]
      : [
          title('Continue with phone', 'We’ll text a one-time code to verify your number.'),
          input('Phone number', icon: Icons.phone_android_rounded),
          desc('Include the country code, for example +923001234567.'),
          space,
          if (authError.isNotEmpty) _authErrorPanel(),
          if (authBusy) const LinearProgressIndicator(minHeight: 3),
          action('Send verification code', () {
            if (!authBusy) sendPhoneCode();
          }, Icons.sms_outlined),
          link('Back to sign in', login),
        ];
  void save() {
    for (final key in profile.keys.toList()) {
      final value = draft[key]?.trim() ?? '';
      if (value.isNotEmpty || key == 'CNIC (optional)') {
        profile[key] = value;
      }
    }
    demo.events.insert(
      0,
      '${role.label} profile ${editing ? "updated" : "created"}',
    );
    final user = AuthService.instance.currentUser;
    if (user != null && (draft['Full name']?.trim().isNotEmpty ?? false)) {
      user.updateDisplayName(draft['Full name']!.trim());
    }
    if (editing) {
      root(Screen.profile);
      notify('Demo profile saved');
    } else {
      root(Screen.done);
    }
  }

  Future<void> birth() async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime(2000, 3, 12),
      firstDate: DateTime(1920),
      lastDate: DateTime.now(),
    );
    if (date != null && mounted) {
      update(
        () => draft['Date of birth'] = MaterialLocalizations.of(
          context,
        ).formatMediumDate(date),
      );
    }
  }

  List<Widget> accountForm() {
    if (page == Screen.done || page == Screen.reset) {
      final done = page == Screen.done;
      return [
        const SizedBox(height: 28),
        art('complete', 130),
        space,
        title(
          done ? 'Profile setup complete!' : 'Check your inbox',
          done
              ? 'Your ${role.label} profile is ready for this demo.'
              : 'If an account uses that email, Firebase sent a password reset link.',
        ),
        if (done) ...[
          tile(
            Icons.check_circle,
            teal,
            'Account created',
            profile['Full name']!,
          ),
          tile(Icons.check_circle, teal, 'Profile completed', role.label),
        ],
        space,
        action(
          done ? 'Start using ResQLink' : 'Back to login',
          done ? () => root(Screen.home) : login,
        ),
      ];
    }
    if (page == Screen.forgot) {
      return [
        title(
          'Reset your password',
          'We’ll email you a secure password reset link.',
        ),
        input('Email address'),
        if (authError.isNotEmpty) _authErrorPanel(),
        if (authBusy) const LinearProgressIndicator(minHeight: 3),
        action('Send reset link', () {
          if (!authBusy) sendPasswordReset();
        }, Icons.email_outlined),
      ];
    }
    if (page == Screen.register) {
      return [
        title(
          'Create account',
          '${role.label} registration · Email and password are required.',
        ),
        input('Full name'),
        input('Email address'),
        input('Phone number'),
        input('Password', password: true),
        input('Confirm password', password: true),
        if (authError.isNotEmpty) _authErrorPanel(),
        if (authBusy) const LinearProgressIndicator(minHeight: 3),
        action(authBusy ? 'Creating account…' : 'Register', () {
          if (!authBusy) createAccount();
        }, Icons.person_add_alt_rounded),
        link('Already registered? Login', login),
      ];
    }
    final basic = page == Screen.basic;
    return [
      badge(basic ? 'STEP 1 OF 2' : 'STEP 2 OF 2', blue),
      space,
      LinearProgressIndicator(
        value: basic ? 0.5 : 1,
        minHeight: 5,
        borderRadius: round(),
      ),
      space,
      title(
        editing ? 'Edit profile' : 'Set up your profile',
        basic ? 'Personal information' : '${role.label} details',
      ),
      if (basic) ...[
        input('Full name'),
        if (editing) ...[input('Email address'), input('Phone number')],
        tile(
          Icons.calendar_today_rounded,
          blue,
          'Date of birth',
          draft['Date of birth'] ?? 'Select a date',
          birth,
        ),
        small,
        txt('Gender', 15, ink, 7),
        options(
          ['Female', 'Male', 'Prefer not to say'],
          draft['Gender'] ?? 'Prefer not to say',
          (v) => update(() => draft['Gender'] = v),
        ),
        space,
        action('Next', () => go(Screen.details)),
      ] else ...[
        input('City'),
        input('Address'),
        input('CNIC (optional)'),
        if (role == Role.driver) input('Driver licence number'),
        if (role == Role.bank) input('Blood bank name'),
        if (role == Role.donor) ...[
          txt('Blood group', 15, ink, 7),
          options(
            groups,
            draft['Blood group'] ?? profile['Blood group']!,
            (v) => update(() => draft['Blood group'] = v),
          ),
          space,
        ],
        action(
          editing ? 'Save changes' : 'Finish profile',
          save,
          Icons.check_rounded,
        ),
      ],
    ];
  }

  List<Widget> account() => [
    bannerCard(
      role.label,
      profile['Full name']!,
      profile['Email address']!,
      role.icon,
    ),
    section('My details'),
    panel([
      for (final entry in profile.entries)
        if (entry.value.isNotEmpty &&
            entry.key != 'Email address' &&
            entry.key != 'Full name')
          data(entry.key, entry.value),
    ]),
    space,
    action(
      'Edit profile',
      () {
        draft = Map.of(profile);
        editing = true;
        go(Screen.basic);
      },
      Icons.edit_rounded,
      ink,
    ),
    small,
    link('Switch role', choose),
    link('Sign out', signOutAccount, red),
    section('Showcase mode'),
    desc(
      'Changes stay in this session. Resetting the demo restores the original profiles, requests and stock.',
    ),
    link(
      'Reset demo',
      () => confirm(
        'Reset sample data?',
        'This clears all changes made in this demo.',
        'Reset',
        () {
          demo = Demo();
          choose();
        },
      ),
      red,
    ),
  ];
}

class Entry extends StatefulWidget {
  final String label, initial;
  final bool password;
  final ValueChanged<String> onChange;
  final IconData? icon;
  const Entry({
    required this.label,
    required this.initial,
    required this.password,
    required this.onChange,
    this.icon,
    super.key,
  });
  @override
  State<Entry> createState() => _EntryState();
}

class _EntryState extends State<Entry> {
  bool visible = false;
  @override
  Widget build(BuildContext context) => TextFormField(
    initialValue: widget.initial,
    obscureText: widget.password && !visible,
    enableSuggestions: !widget.password,
    autocorrect: false,
    onChanged: widget.onChange,
    keyboardType: widget.label == 'Phone number'
        ? TextInputType.phone
        : TextInputType.text,
    decoration: InputDecoration(
      labelText: widget.label,
      prefixIcon: widget.icon == null ? null : Icon(widget.icon, color: muted),
      suffixIcon: widget.password
          ? IconButton(
              tooltip: visible ? 'Hide password' : 'Show password',
              icon: Icon(
                visible
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
              onPressed: () => setState(() => visible = !visible),
            )
          : null,
    ),
  );
}
