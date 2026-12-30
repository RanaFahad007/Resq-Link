import 'package:material_ui/material_ui.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../navigation/app_screen.dart';
import '../viewmodels/app_view_model.dart';
import 'auth_view.dart';
import 'dashboard_view.dart';
import 'onboarding_view.dart';
import 'profile_view.dart';
import 'services_view.dart';

class AppShell extends StatefulWidget {
  final AppViewModel viewModel;

  const AppShell({required this.viewModel, super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final ScrollController _scroll = ScrollController();
  final TextEditingController _chat = TextEditingController();
  int _lastScrollSignal = 0;

  AppViewModel get _vm => widget.viewModel;

  @override
  void initState() {
    super.initState();
    _vm.addListener(_onViewModelChanged);
    _vm.start();
  }

  @override
  void dispose() {
    _vm.removeListener(_onViewModelChanged);
    _vm.dispose();
    _scroll.dispose();
    _chat.dispose();
    super.dispose();
  }

  void _onViewModelChanged() {
    final message = _vm.takeMessage();
    if (message != null && mounted) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(message),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
    }
    if (_vm.scrollSignal != _lastScrollSignal) {
      _lastScrollSignal = _vm.scrollSignal;
      FocusManager.instance.primaryFocus?.unfocus();
      if (_scroll.hasClients) {
        _scroll.jumpTo(0);
      }
    }
  }

  Future<void> _confirm(
    String heading,
    String message,
    String label,
    VoidCallback onConfirm,
  ) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(heading),
        content: Text(message),
        actions: [
          textLink('Go back', () => Navigator.pop(dialogContext, false)),
          textLink(
            label,
            () => Navigator.pop(dialogContext, true),
            AppColors.red,
          ),
        ],
      ),
    );
    if (result == true && mounted) {
      onConfirm();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients && _vm.screen == AppScreen.assistant) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      }
    });
  }

  List<Widget> _buildContent(BuildContext context) => switch (_vm.screen) {
    AppScreen.splash => OnboardingView.splash(),
    AppScreen.tour => OnboardingView.tour(context, _vm),
    AppScreen.roles => OnboardingView.roles(_vm),
    AppScreen.login => AuthView.login(_vm),
    AppScreen.phoneSignIn || AppScreen.phoneCode => AuthView.phone(_vm),
    AppScreen.register => AuthView.register(_vm),
    AppScreen.forgot => AuthView.forgot(_vm),
    AppScreen.reset => AuthView.resetSent(_vm),
    AppScreen.basic || AppScreen.details => ProfileView.setupForm(context, _vm),
    AppScreen.done => ProfileView.setupDone(_vm),
    AppScreen.profile => ProfileView.profile(_vm),
    AppScreen.home => DashboardView.home(_vm),
    AppScreen.activity => DashboardView.activity(_vm),
    AppScreen.members => DashboardView.members(_vm),
    AppScreen.review => DashboardView.memberReview(_vm, _confirm),
    AppScreen.ride || AppScreen.blood => ServicesView.requestForm(_vm),
    AppScreen.request => ServicesView.tracking(_vm, _confirm),
    AppScreen.inventory => ServicesView.inventory(context, _vm),
    AppScreen.assistant => ServicesView.assistant(
      context,
      _vm,
      _chat,
      _scrollToBottom,
    ),
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _vm,
    builder: (context, _) {
      final navIndex = const [
        AppScreen.home,
        AppScreen.activity,
        AppScreen.profile,
      ].indexOf(_vm.screen);
      final isWelcome =
          _vm.screen == AppScreen.tour || _vm.screen == AppScreen.roles;
      final wide = MediaQuery.sizeOf(context).width > 600;
      final compact =
          MediaQuery.sizeOf(context).width < 340 ||
          MediaQuery.textScalerOf(context).scale(14) > 16;

      return PopScope(
        canPop:
            _vm.screen == AppScreen.splash || _vm.screen == AppScreen.tour,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _vm.back();
        },
        child: Scaffold(
          body: SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  children: [
                    if (_vm.screen != AppScreen.splash)
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          wide ? 28 : 16,
                          6,
                          12,
                          6,
                        ),
                        child: Row(
                          children: [
                            if (navIndex < 0 && !isWelcome)
                              IconButton(
                                tooltip: 'Back',
                                onPressed: _vm.back,
                                icon: const Icon(
                                  Icons.arrow_back_rounded,
                                  color: AppColors.ink,
                                ),
                              ),
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: brandLogo(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            if (_vm.screen == AppScreen.tour)
                              textLink('Skip', _vm.chooseRole)
                            else if (navIndex >= 0)
                              TextButton.icon(
                                onPressed: _vm.chooseRole,
                                icon: const Icon(Icons.swap_horiz_rounded),
                                label: txt(
                                  compact ? 'Roles' : 'Switch role',
                                  14,
                                  AppColors.red,
                                  7,
                                ),
                              )
                            else
                              statusBadge(
                                _vm.cloudConnected
                                    ? 'Firebase live'
                                    : 'Firebase ready',
                                _vm.cloudConnected
                                    ? AppColors.teal
                                    : AppColors.blue,
                              ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: SingleChildScrollView(
                        controller: _scroll,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: EdgeInsets.fromLTRB(
                          wide ? 32 : 18,
                          12,
                          wide ? 32 : 18,
                          32 + MediaQuery.paddingOf(context).bottom,
                        ),
                        child: TweenAnimationBuilder<double>(
                          key: ValueKey((_vm.screen, _vm.slide)),
                          tween: Tween(begin: 0, end: 1),
                          duration: const Duration(milliseconds: 230),
                          builder: (context, value, child) => Opacity(
                            opacity: value,
                            child: Transform.translate(
                              offset: Offset(0, 12 * (1 - value)),
                              child: child,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: _buildContent(context),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          bottomNavigationBar: navIndex < 0
              ? null
              : Material(
                  color: AppColors.white,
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
                                  onTap: () => _vm.openTab(i),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          const [
                                            Icons.home_rounded,
                                            Icons.history_rounded,
                                            Icons.person_rounded,
                                          ][i],
                                          color: i == navIndex
                                              ? AppColors.red
                                              : AppColors.muted,
                                          size: 25,
                                        ),
                                        txt(
                                          const [
                                            'Home',
                                            'Activity',
                                            'Profile',
                                          ][i],
                                          12,
                                          i == navIndex
                                              ? AppColors.red
                                              : AppColors.muted,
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
    },
  );
}
