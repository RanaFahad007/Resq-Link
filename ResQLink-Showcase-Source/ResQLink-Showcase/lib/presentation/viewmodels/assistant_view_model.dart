import 'package:flutter/foundation.dart';
import '../../domain/entities/entities.dart';
import '../../domain/repositories/repositories.dart';

class ChatLine {
  const ChatLine(this.text, {this.mine = false, this.reply});
  final String text;
  final bool mine;
  final AssistantReply? reply;
}

class AssistantViewModel extends ChangeNotifier {
  AssistantViewModel(this._care);
  final CareRepository _care;

  final List<ChatLine> lines = [
    const ChatLine(
      'Hello. Ask how to get an ambulance, find blood, donate, or track a request. I cannot diagnose an illness.',
    ),
  ];
  bool busy = false;
  bool _closed = false;

  Future<void> ask(String question) async {
    final text = question.trim();
    if (text.isEmpty || busy) return;
    lines.add(ChatLine(text, mine: true));
    busy = true;
    notifyListeners();
    try {
      final reply = await _care.ask(text);
      lines.add(ChatLine(reply.text, reply: reply));
    } on Failure catch (e) {
      lines.add(ChatLine('${e.message} If someone is in danger now, call 1122.'));
    }
    busy = false;
    if (!_closed) notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}
