import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'firebase_options.dart';
import 'auth_service.dart';
import 'local_store.dart';
import 'ui.dart';
import 'demo.dart';
part 'accounts.dart';
part 'services.dart';
part 'dashboard.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  await AuthService.initializeGoogleSignIn();
  await LocalStore.instance.initialize();
  runApp(const ResQLink());
}

class ResQLink extends StatelessWidget {
  const ResQLink({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'ResQLink Showcase',
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: paper,
      colorScheme: ColorScheme.fromSeed(
        seedColor: red,
        primary: red,
        surface: white,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: white,
        border: OutlineInputBorder(borderRadius: round(15)),
        enabledBorder: OutlineInputBorder(
          borderRadius: round(15),
          borderSide: const BorderSide(color: line),
        ),
        labelStyle: const TextStyle(color: muted),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 17,
        ),
      ),
    ),
    home: const Showcase(),
  );
}

enum Screen {
  splash,
  tour,
  roles,
  login,
  phoneSignIn,
  phoneCode,
  forgot,
  reset,
  register,
  basic,
  details,
  done,
  home,
  activity,
  profile,
  ride,
  blood,
  request,
  inventory,
  members,
  review,
  assistant,
}

class Showcase extends StatefulWidget {
  const Showcase({super.key});
  @override
  State<Showcase> createState() => _ShowcaseState();
}

class _ShowcaseState extends State<Showcase> {
  Demo demo = Demo();
  Role role = Role.patient, review = Role.patient;
  final stack = <Screen>[Screen.splash];
  Screen get page => stack.last;
  final scroll = ScrollController();
  late Timer splash;
  int slide = 0, units = 1;
  bool editing = false;
  bool authBusy = false, phoneAutoCompleting = false;
  String authError = '', phoneVerificationId = '', activePhone = '';
  int? phoneResendToken;
  String group = 'B+',
      destination = hospitals[0],
      pickup = '',
      query = '',
      filter = 'All';
  Map<String, String> draft = {};
  Map<String, String> get profile => demo.members[role]!;
  Request? selected;
  final chat = TextEditingController();
  @override
  void initState() {
    super.initState();
    splash = Timer(const Duration(milliseconds: 1350), () => root(Screen.tour));
  }

  @override
  void dispose() {
    splash.cancel();
    scroll.dispose();
    chat.dispose();
    super.dispose();
  }

  void update(VoidCallback fn) => setState(fn);
  void change(VoidCallback fn) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (scroll.hasClients) {
      scroll.jumpTo(0);
    }
    update(fn);
  }

  void go(Screen s) => change(() => stack.add(s));
  void root(Screen s) => change(() {
    stack
      ..clear()
      ..add(s);
  });
  void back() {
    if (stack.length > 1) {
      change(() => stack.removeLast());
    } else if (page == Screen.home) {
      choose();
    } else if (page == Screen.roles) {
      slide = 0;
      root(Screen.tour);
    } else if (page == Screen.done) {
      root(Screen.home);
    } else if (page == Screen.reset) {
      login();
    } else {
      root(Screen.home);
    }
  }

  void choose() {
    query = '';
    filter = 'All';
    chat.clear();
    root(Screen.roles);
  }

  void login() {
    change(() {
      stack
        ..clear()
        ..addAll([Screen.roles, Screen.login]);
    });
  }

  void inspect(Request r) {
    selected = r;
    go(Screen.request);
  }

  void tab(int i) {
    filter = 'All';
    root([Screen.home, Screen.activity, Screen.profile][i]);
  }

  void notify(String text) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> confirm(
    String title,
    String message,
    String label,
    VoidCallback ok,
  ) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          link('Go back', () => Navigator.pop(c, false)),
          link(label, () => Navigator.pop(c, true), red),
        ],
      ),
    );
    if (result == true && mounted) {
      ok();
    }
  }

  List<Widget> content() => switch (page) {
    Screen.splash => [
      const SizedBox(height: 70),
      art('brand', 112),
      space,
      Center(child: txt('Ambulance & blood support', 16, ink, 7)),
      const SizedBox(height: 48),
      art('city', 160),
      const SizedBox(height: 36),
      const Center(child: CircularProgressIndicator(strokeWidth: 3)),
    ],
    Screen.tour => tour(),
    Screen.roles => roles(),
    Screen.login => signIn(),
    Screen.phoneSignIn || Screen.phoneCode => phoneAuthForm(),
    Screen.register ||
    Screen.forgot ||
    Screen.basic ||
    Screen.details ||
    Screen.done ||
    Screen.reset => accountForm(),
    Screen.profile => account(),
    Screen.home => home(),
    Screen.activity => activity(),
    Screen.members => members(),
    Screen.review => member(),
    Screen.ride || Screen.blood => requestForm(),
    Screen.request => tracking(selected!),
    Screen.inventory => inventory(),
    Screen.assistant => assistant(),
  };
  @override
  Widget build(BuildContext context) {
    final nav = [Screen.home, Screen.activity, Screen.profile].indexOf(page);
    final welcome = page == Screen.tour || page == Screen.roles;
    final wide = MediaQuery.sizeOf(context).width > 600;
    final compact =
        MediaQuery.sizeOf(context).width < 340 ||
        MediaQuery.textScalerOf(context).scale(14) > 16;
    return PopScope(
      canPop: page == Screen.splash || page == Screen.tour,
      onPopInvokedWithResult: (pop, result) {
        if (!pop) {
          back();
        }
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                children: [
                  if (page != Screen.splash)
                    Padding(
                      padding: EdgeInsets.fromLTRB(wide ? 28 : 16, 6, 12, 6),
                      child: Row(
                        children: [
                          if (nav < 0 && !welcome)
                            IconButton(
                              tooltip: 'Back',
                              onPressed: back,
                              icon: const Icon(
                                Icons.arrow_back_rounded,
                                color: ink,
                              ),
                            ),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: logo(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          if (page == Screen.tour)
                            link('Skip', choose)
                          else if (nav >= 0)
                            TextButton.icon(
                              onPressed: choose,
                              icon: const Icon(Icons.swap_horiz_rounded),
                              label: txt(
                                compact ? 'Roles' : 'Switch role',
                                14,
                                red,
                                7,
                              ),
                            )
                          else
                            badge('Offline demo', teal),
                        ],
                      ),
                    ),
                  Expanded(
                    child: SingleChildScrollView(
                      controller: scroll,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.fromLTRB(
                        wide ? 32 : 18,
                        12,
                        wide ? 32 : 18,
                        32 + MediaQuery.paddingOf(context).bottom,
                      ),
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey((page, slide)),
                        tween: Tween(begin: 0, end: 1),
                        duration: const Duration(milliseconds: 230),
                        builder: (c, v, child) => Opacity(
                          opacity: v,
                          child: Transform.translate(
                            offset: Offset(0, 12 * (1 - v)),
                            child: child,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: content(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: nav < 0
            ? null
            : Material(
                color: white,
                child: SafeArea(
                  top: false,
                  child: Center(
                    heightFactor: 1,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: Row(
                        children: [
                          for (int i = 0; i < 3; i++)
                            Expanded(
                              child: InkWell(
                                onTap: () => tab(i),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        [
                                          Icons.home_rounded,
                                          Icons.history_rounded,
                                          Icons.person_rounded,
                                        ][i],
                                        color: i == nav ? red : muted,
                                        size: 25,
                                      ),
                                      txt(
                                        ['Home', 'Activity', 'Profile'][i],
                                        12,
                                        i == nav ? red : muted,
                                        7,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
