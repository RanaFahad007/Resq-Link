import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../data/services/location_service.dart';
import '../../domain/entities/entities.dart';
import '../../domain/repositories/repositories.dart';

/// Shares the driver's location during a trip. Positions recorded without a
/// connection wait here and are sent in order when it returns (N04).
class DriverViewModel extends ChangeNotifier {
  DriverViewModel(this._care, this._location, {this.retryAfter = const Duration(seconds: 5)});

  final CareRepository _care;
  final LocationService _location;
  final Duration retryAfter;

  static const _searching = 'Your location was lost. Trying again.';
  static const _batch = 200;
  static const _limit = 2000;

  String? tripId;
  String error = '';
  LocationFix? last;
  final List<LocationFix> _waiting = [];
  StreamSubscription<LocationFix>? _sub;
  Timer? _retry;
  Timer? _again;
  bool _sending = false;

  int get waiting => _waiting.length;
  bool get sharing => tripId != null && _sub != null;

  void share(String id) {
    if (tripId == id && _sub != null) return;
    if (tripId != id) stop(); // the same trip keeps its unsent positions
    _again?.cancel();
    tripId = id;
    error = '';
    _watch(id);
    notifyListeners();
  }

  void _watch(String id) {
    _sub = _location.watch().listen(
      (fix) {
        if (error == _searching) error = '';
        last = fix;
        _waiting.add(fix);
        if (_waiting.length > _limit) _waiting.removeAt(0);
        notifyListeners();
        unawaited(_send());
      },
      onError: (Object e) {
        _sub?.cancel();
        _sub = null;
        if (e is Failure) {
          error = e.message; // the driver has to change something first
        } else {
          error = _searching;
          _again = Timer(retryAfter, () {
            if (tripId == id && _sub == null) _watch(id);
          });
        }
        notifyListeners();
      },
    );
  }

  Future<void> _send() async {
    if (_sending || tripId == null) return;
    _sending = true;
    _retry?.cancel();
    while (_waiting.isNotEmpty && tripId != null) {
      final id = tripId!;
      final batch = _waiting.take(_batch).toList();
      try {
        await _care.sendFixes(id, batch);
        if (tripId == id) _waiting.removeRange(0, batch.length.clamp(0, _waiting.length));
        error = '';
      } on Failure catch (e) {
        if (e.offline || e.status >= 500) {
          error = 'No connection. Your route is saved and will be sent.';
          _retry = Timer(retryAfter, _send);
        } else {
          // The trip ended or was given to someone else.
          error = e.message;
          stop(keepMessage: true);
        }
        break;
      }
    }
    _sending = false;
    notifyListeners();
  }

  /// Sends what is waiting before a step such as "arrived" is recorded.
  Future<void> flush() => _send();

  void stop({bool keepMessage = false}) {
    _sub?.cancel();
    _sub = null;
    _retry?.cancel();
    _again?.cancel();
    _waiting.clear();
    tripId = null;
    if (!keepMessage) error = '';
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _retry?.cancel();
    _again?.cancel();
    super.dispose();
  }
}
