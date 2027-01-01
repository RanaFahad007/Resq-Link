import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_config.dart';
import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../../domain/entities/entities.dart';
import '../../domain/repositories/repositories.dart';
import '../app_scope.dart';
import '../viewmodels/live_data.dart';

void say(BuildContext context, String message, {bool bad = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: bad ? const Color(0xff8c1529) : AppColors.ink,
        duration: Duration(seconds: bad ? 6 : 3),
      ),
    );
}

/// Runs [work] and shows the reason when it fails. Returns whether it worked.
Future<bool> attempt(BuildContext context, Future<void> Function() work, [String? done]) async {
  try {
    await work();
    if (done != null && context.mounted) say(context, done);
    return true;
  } on Failure catch (e) {
    if (context.mounted) say(context, e.message, bad: true);
    return false;
  }
}

Future<bool> confirm(BuildContext context, String title, String body, String action) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Go back')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
        ],
      ),
    ) ??
    false;

Future<void> dial(BuildContext context, String number) async {
  final ok = await launchUrl(Uri(scheme: 'tel', path: number)).catchError((_) => false);
  if (!ok && context.mounted) say(context, 'Call $number from your phone.', bad: true);
}

/// The large button. It shows progress, ignores second taps while working,
/// and keeps the reason below it when something goes wrong.
class Act extends StatefulWidget {
  const Act(
    this.label,
    this.onPressed, {
    this.icon = Icons.arrow_forward_rounded,
    this.color = AppColors.red,
    this.quiet = false,
    super.key,
  });

  final String label;
  final Future<void> Function()? onPressed;
  final IconData icon;
  final Color color;

  /// An outlined button for the less common choice.
  final bool quiet;

  @override
  State<Act> createState() => _ActState();
}

class _ActState extends State<Act> {
  bool _busy = false;
  String _error = '';

  Future<void> _press() async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await widget.onPressed!();
    } on Failure catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final press = _busy || widget.onPressed == null ? null : _press;
    final ink = widget.quiet ? widget.color : AppColors.white;
    final shape = RoundedRectangleBorder(borderRadius: appRadius(15));
    const size = Size(0, 53);
    const pad = EdgeInsets.symmetric(horizontal: 16, vertical: 12);
    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: Text(
            widget.label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: press == null && !_busy ? AppColors.muted : ink,
            ),
          ),
        ),
        AppSpacing.gap,
        _busy
            ? SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: ink))
            : Icon(widget.icon, size: 21, color: press == null ? AppColors.muted : ink),
      ],
    );
    final button = widget.quiet
        ? OutlinedButton(
            onPressed: press,
            style: OutlinedButton.styleFrom(
              minimumSize: size,
              padding: pad,
              shape: shape,
              side: BorderSide(color: widget.color.withValues(alpha: .45)),
            ),
            child: child,
          )
        : FilledButton(
            onPressed: press,
            style: FilledButton.styleFrom(
              minimumSize: size,
              padding: pad,
              shape: shape,
              backgroundColor: widget.color,
              disabledBackgroundColor: _busy ? widget.color : null,
            ),
            child: child,
          );
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          button,
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Semantics(liveRegion: true, child: txt(_error, 14, const Color(0xffb3152f), 7)),
            ),
        ],
      ),
    );
  }
}

/// A scrolling page with the app's margins and largest width.
class PageBody extends StatelessWidget {
  const PageBody({required this.children, this.onRefresh, super.key});
  final List<Widget> children;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 600;
    final list = SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(
        wide ? 32 : 18,
        12,
        wide ? 32 : 18,
        32 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, child: list),
      ),
    );
  }
}

class AppPage extends StatelessWidget {
  const AppPage({required this.title, required this.children, this.onRefresh, super.key});
  final String title;
  final List<Widget> children;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: PageBody(onRefresh: onRefresh, children: children),
  );
}

Future<T?> open<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

typedef LiveBuilder<T> = List<Widget> Function(BuildContext context, T data, Future<void> Function() reload);

/// A page, or a tab without a title, that loads [load] and stays up to date.
class LivePage<T> extends StatefulWidget {
  const LivePage({required this.load, required this.watch, required this.builder, this.title, super.key});
  final String? title;
  final Future<T> Function(CareRepository care) load;
  final Set<String> watch;
  final LiveBuilder<T> builder;

  @override
  State<LivePage<T>> createState() => _LivePageState<T>();
}

class _LivePageState<T> extends State<LivePage<T>> {
  late final LiveData<T> _live;

  @override
  void initState() {
    super.initState();
    final scope = AppScope.of(context);
    _live = LiveData(() => widget.load(scope.care), scope.live, widget.watch);
  }

  @override
  void dispose() {
    _live.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _live,
    builder: (context, _) {
      final data = _live.data;
      final failure = _live.failure;
      final children = [
        if (failure != null)
          Padding(padding: const EdgeInsets.only(bottom: 12), child: Problem(failure.message, _live.reload)),
        if (data != null)
          ...widget.builder(context, data, _live.reload)
        else if (failure == null)
          const Padding(
            padding: EdgeInsets.all(48),
            child: Center(child: CircularProgressIndicator(strokeWidth: 3, semanticsLabel: 'Loading')),
          ),
      ];
      return widget.title == null
          ? PageBody(onRefresh: _live.reload, children: children)
          : AppPage(title: widget.title!, onRefresh: _live.reload, children: children);
    },
  );
}

class Problem extends StatelessWidget {
  const Problem(this.message, this.retry, {super.key});
  final String message;
  final Future<void> Function() retry;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: panelCard([
      txt(message, 15, AppColors.ink, 6),
      Align(alignment: Alignment.centerLeft, child: textLink('Try again', retry)),
    ], color: AppColors.errorSurface),
  );
}

Widget note(String text, {Color color = AppColors.blue, IconData icon = Icons.info_outline_rounded}) =>
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: panelCard(
        [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 22),
              AppSpacing.gap,
              Expanded(child: txt(text, 14, AppColors.ink, 5)),
            ],
          ),
        ],
        pad: 14,
        color: Color.alphaBlend(color.withValues(alpha: .08), AppColors.white),
      ),
    );

Widget emergencyCall(BuildContext context) => Act(
  'Call ${AppConfig.emergencyNumber}',
  () => dial(context, AppConfig.emergencyNumber),
  icon: Icons.call_rounded,
  color: AppColors.ink,
);

Widget callButton(BuildContext context, String who, String number) => Align(
  alignment: Alignment.centerLeft,
  child: TextButton.icon(
    onPressed: () => dial(context, number),
    icon: const Icon(Icons.call_rounded),
    label: Text('Call $who'),
  ),
);

/// A case's history, oldest first.
Widget history(List<CaseEvent> events) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    sectionHeader('History'),
    panelCard([
      for (final e in events)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [txt(e.text, 14, AppColors.ink, 6), txt(showWhen(e.at), 13, AppColors.muted, 4)],
          ),
        ),
    ]),
  ],
);

/// Numbered steps, read out with their state.
Widget progress(List<String> steps, int at) => panelCard([
  for (final (i, name) in steps.indexed)
    Semantics(
      label:
          '$name, ${i < at
              ? 'done'
              : i == at
              ? 'now'
              : 'not yet'}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Icon(
              i < at
                  ? Icons.check_circle_rounded
                  : i == at
                  ? Icons.radio_button_checked_rounded
                  : Icons.circle_outlined,
              color: i < at
                  ? AppColors.teal
                  : i == at
                  ? AppColors.blue
                  : AppColors.muted,
            ),
            AppSpacing.gap,
            Expanded(child: txt(name, 15, i <= at ? AppColors.ink : AppColors.muted, i == at ? 8 : 5)),
          ],
        ),
      ),
    ),
]);

Widget groupPicker(String current, ValueChanged<String> pick) => chipOptions(
  [for (final g in bloodGroups) showGroup(g)],
  showGroup(current),
  (v) => pick(v.replaceAll('−', '-')),
);
