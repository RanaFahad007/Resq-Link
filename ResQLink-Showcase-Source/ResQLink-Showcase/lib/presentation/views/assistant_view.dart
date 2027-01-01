import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../app_scope.dart';
import '../viewmodels/assistant_view_model.dart';
import 'common.dart';
import 'patient_view.dart';
import 'profile_view.dart';
import 'role_homes.dart';

class AssistantView extends StatefulWidget {
  const AssistantView({super.key});
  @override
  State<AssistantView> createState() => _AssistantViewState();
}

class _AssistantViewState extends State<AssistantView> {
  late final _vm = AssistantViewModel(AppScope.of(context).care);
  final _text = TextEditingController();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _vm.addListener(_toEnd);
  }

  @override
  void dispose() {
    _vm.dispose();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  });

  void _ask(String question) {
    _text.clear();
    _vm.ask(question);
  }

  void _go(String screen) => open<void>(context, switch (screen) {
    'ambulance' => const AmbulanceForm(),
    'blood' => const FindBlood(),
    'donors' => const AskDonors(),
    'profile' => const EditProfile(),
    'offers' => Scaffold(
      appBar: AppBar(title: const Text('Requests for you')),
      body: const DonorHome(),
    ),
    _ => Scaffold(
      appBar: AppBar(title: const Text('Activity')),
      body: const ActivityTab(),
    ),
  });

  Widget _line(ChatLine line) {
    final reply = line.reply;
    return Align(
      alignment: line.mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 520),
        margin: EdgeInsets.only(bottom: 12, left: line.mine ? 44 : 0, right: line.mine ? 0 : 24),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: line.mine
              ? AppColors.ink
              : (reply?.urgent ?? false)
              ? AppColors.errorSurface
              : AppColors.white,
          borderRadius: appRadius(18),
          border: line.mine ? null : Border.all(color: AppColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            txt(line.text, 15, line.mine ? AppColors.white : AppColors.ink, 5),
            if (reply != null) ...[
              if (reply.urgent) emergencyCall(context),
              for (final a in reply.actions)
                Act(a.label, () async => _go(a.screen), quiet: true, color: AppColors.blue),
              if (reply.choices.isNotEmpty) ...[
                AppSpacing.small,
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final c in reply.choices) ActionChip(label: Text(c), onPressed: () => _ask(c)),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Assistant')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListenableBuilder(
            listenable: _vm,
            builder: (context, _) => Column(
              children: [
                Expanded(
                  child: ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.all(18),
                    children: [
                      for (final line in _vm.lines) _line(line),
                      if (_vm.busy) const LinearProgressIndicator(),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 6, 10, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _text,
                          maxLength: 500,
                          textInputAction: TextInputAction.send,
                          onSubmitted: _ask,
                          decoration: const InputDecoration(hintText: 'Ask a question', counterText: ''),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Send',
                        onPressed: _vm.busy ? null : () => _ask(_text.text),
                        icon: const Icon(Icons.send_rounded, color: AppColors.red),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
