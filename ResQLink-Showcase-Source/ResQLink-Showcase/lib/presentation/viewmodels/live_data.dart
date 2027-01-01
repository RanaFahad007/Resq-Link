import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../domain/repositories/repositories.dart';

/// Loads something, and loads it again when the server says it changed.
class LiveData<T> extends ChangeNotifier {
  LiveData(this._load, Realtime live, this._entities) {
    _sub = live.events.listen((e) {
      if (e.name == 'connected' || (e.name == 'changed' && _entities.contains(e.data['entity']))) {
        _later?.cancel();
        _later = Timer(const Duration(milliseconds: 250), reload);
      }
    });
    reload();
  }

  final Future<T> Function() _load;
  final Set<String> _entities;
  late final StreamSubscription<LiveEvent> _sub;
  Timer? _later;
  int _turn = 0;
  bool _closed = false;

  T? data;
  Failure? failure;

  Future<void> reload() async {
    final turn = ++_turn;
    try {
      final next = await _load();
      if (_closed || turn != _turn) return;
      data = next;
      failure = null;
    } on Failure catch (e) {
      if (_closed || turn != _turn) return;
      failure = e;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    _later?.cancel();
    _sub.cancel();
    super.dispose();
  }
}
