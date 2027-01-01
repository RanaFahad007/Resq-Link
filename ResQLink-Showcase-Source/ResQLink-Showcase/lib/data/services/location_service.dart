import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import '../../domain/entities/entities.dart';
import '../../domain/repositories/repositories.dart';

abstract interface class LocationService {
  Future<LocationFix> current();
  Stream<LocationFix> watch();
}

class DeviceLocation implements LocationService {
  const DeviceLocation();

  Future<void> _allow() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const Failure('Turn on location on your phone, then try again.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw const Failure('Location is blocked. Allow it for ResQLink in phone settings.');
    }
    if (permission == LocationPermission.denied) {
      throw const Failure('Location was not allowed. You can choose the place on the map.');
    }
  }

  LocationFix _fix(Position p) => LocationFix(p.latitude, p.longitude, p.timestamp);

  @override
  Future<LocationFix> current() async {
    await _allow();
    try {
      return _fix(
        await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(timeLimit: Duration(seconds: 15)),
        ),
      );
    } catch (_) {
      final last = kIsWeb ? null : await Geolocator.getLastKnownPosition();
      if (last != null && DateTime.now().difference(last.timestamp).inMinutes < 5) return _fix(last);
      throw const Failure('Your location was not found. Choose the place on the map.');
    }
  }

  /// Keeps reporting with the screen off, with a visible notification while it does.
  @override
  Stream<LocationFix> watch() async* {
    await _allow();
    yield* Geolocator.getPositionStream(
      locationSettings: AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
        intervalDuration: const Duration(seconds: 5),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'ResQLink trip in progress',
          notificationText: 'Your location is shared with the patient until the trip ends.',
          enableWakeLock: true,
        ),
      ),
    ).map(_fix);
  }
}
