import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../../domain/entities/entities.dart';
import '../app_scope.dart';
import '../viewmodels/session_view_model.dart';
import 'auth_view.dart';
import 'case_views.dart';
import 'common.dart';
import 'profile_view.dart';
import 'role_homes.dart';

/// Shows the part of the app that fits the current session.
class AppShell extends StatefulWidget {
  const AppShell({this.startAtSignIn = false, this.onTourDone, super.key});
  final bool startAtSignIn;
  final VoidCallback? onTourDone;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late final SessionViewModel _session = AppScope.of(context).session;
  late final StreamSubscription<Notice> _alerts;
  late Stage _stage = _session.stage;
  bool _pushReady = false;

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSession);
    _alerts = _session.alerts.listen((n) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.ink,
            duration: const Duration(seconds: 6),
            persist: false, // otherwise a message with a button stays and covers the page
            content: Text('${n.title}. ${n.body}'),
            action: _caseOf(n) == null
                ? null
                : SnackBarAction(label: 'Open', onPressed: () => open<void>(context, _caseOf(n)!)),
          ),
        );
    });
  }

  @override
  void dispose() {
    _session.removeListener(_onSession);
    _alerts.cancel();
    super.dispose();
  }

  void _onSession() {
    final next = _session.stage;
    if (next == _stage) return;
    setState(() => _stage = next);
    // Signing out, or being suspended, closes every open screen.
    if (next != Stage.ready) {
      AppScope.of(context).driver.stop();
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
    if (next == Stage.ready && !_pushReady) unawaited(_startPush());
  }

  Future<void> _startPush() async {
    final firebase = AppScope.of(context).firebase;
    if (firebase == null) return;
    _pushReady = true;
    try {
      final token = await firebase.pushToken();
      if (token != null) await _session.savePushToken(token);
    } catch (e) {
      // Alerts still arrive while the app is open.
      debugPrint('Push messages are off: $e');
    }
  }

  @override
  Widget build(BuildContext context) => switch (_stage) {
    Stage.starting => Scaffold(
      body: PageBody(
        children: [
          const SizedBox(height: 70),
          appArt('brand', 112),
          AppSpacing.space,
          Center(child: txt('Ambulance and blood support', 16, AppColors.ink, 7)),
          const SizedBox(height: 48),
          const Center(child: CircularProgressIndicator(strokeWidth: 3, semanticsLabel: 'Starting')),
        ],
      ),
    ),
    Stage.unreachable => AppPage(
      title: 'ResQLink',
      children: [
        note(_session.error, color: AppColors.red, icon: Icons.cloud_off_rounded),
        Act('Try again', _session.start, icon: Icons.refresh_rounded),
        desc('If someone is in danger now, do not wait for the app.'),
        emergencyCall(context),
      ],
    ),
    Stage.signedOut => AuthView(
      startAtSignIn: widget.startAtSignIn || _session.error.isNotEmpty,
      onTourDone: widget.onTourDone,
    ),
    Stage.verify => const VerifyView(),
    Stage.profile => const EditProfile(first: true),
    Stage.wrongApp => AppPage(
      title: 'ResQLink',
      children: [
        pageTitle(
          'Use the website',
          '${_session.account?.role.label} accounts work in a browser, not in this app.',
        ),
        Act('Sign out', _session.signOut, icon: Icons.logout_rounded),
      ],
    ),
    Stage.ready => const HomeTabs(),
  };
}

/// The screen an alert is about, if the person can open one.
Widget? _caseOf(Notice n) {
  final id = n.entityId ?? '';
  if (id.startsWith('RQ-') && n.entity == 'trip') return TripView(id);
  if (id.startsWith('OR-')) return OrderView(id);
  if (id.startsWith('DR-') && n.entity == 'donorRequest') return DonorRequestView(id);
  return null;
}

class HomeTabs extends StatefulWidget {
  const HomeTabs({super.key});
  @override
  State<HomeTabs> createState() => _HomeTabsState();
}

class _HomeTabsState extends State<HomeTabs> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final session = AppScope.of(context).session;
    final home = switch (session.account?.role) {
      AppRole.donor => const DonorHome(),
      AppRole.driver => const DriverHome(),
      AppRole.bank => const BankHome(),
      _ => const PatientHome(),
    };
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _tab = 0);
      },
      child: ListenableBuilder(
        listenable: session,
        builder: (context, child) => Scaffold(
          appBar: AppBar(
            title: FittedBox(fit: BoxFit.scaleDown, child: brandLogo()),
            actions: [
              if (!session.online)
                const Padding(
                  padding: EdgeInsets.only(right: 12),
                  child: Tooltip(
                    message: 'Reconnecting',
                    child: Icon(
                      Icons.cloud_off_rounded,
                      color: AppColors.muted,
                      semanticLabel: 'Reconnecting',
                    ),
                  ),
                ),
            ],
          ),
          body: child,
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            backgroundColor: AppColors.white,
            onDestinationSelected: (i) {
              setState(() => _tab = i);
              if (i == 2) attempt(context, session.markRead);
            },
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Home',
              ),
              const NavigationDestination(icon: Icon(Icons.history_rounded), label: 'Activity'),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: session.unread > 0,
                  label: Text('${session.unread}'),
                  child: const Icon(Icons.notifications_outlined),
                ),
                label: 'Alerts',
              ),
              const NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: 'Profile',
              ),
            ],
          ),
        ),
        child: IndexedStack(
          index: _tab,
          children: [home, const ActivityTab(), const AlertsTab(), const ProfileTab()],
        ),
      ),
    );
  }
}

class AlertsTab extends StatelessWidget {
  const AlertsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final session = AppScope.of(context).session;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => PageBody(
        onRefresh: session.loadNotices,
        children: [
          pageTitle('Alerts', 'Newest first.'),
          if (session.notices.isEmpty) desc('No alerts yet.'),
          for (final n in session.notices)
            infoTile(
              n.read ? Icons.notifications_none_rounded : Icons.notifications_active_rounded,
              n.read ? AppColors.muted : AppColors.red,
              n.title,
              '${n.body}\n${showWhen(n.createdAt)}',
              _caseOf(n) == null ? null : () => open<void>(context, _caseOf(n)!),
            ),
        ],
      ),
    );
  }
}
