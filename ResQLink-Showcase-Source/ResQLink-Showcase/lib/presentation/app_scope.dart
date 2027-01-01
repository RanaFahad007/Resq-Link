import 'package:flutter/widgets.dart';
import '../data/services/firebase_service.dart';
import '../data/services/location_service.dart';
import '../domain/repositories/repositories.dart';
import 'viewmodels/driver_view_model.dart';
import 'viewmodels/session_view_model.dart';

/// Gives every screen the same repositories and shared view models.
class AppScope extends InheritedWidget {
  const AppScope({
    required this.session,
    required this.care,
    required this.live,
    required this.location,
    required this.driver,
    required super.child,
    this.firebase,
    super.key,
  });

  final SessionViewModel session;
  final CareRepository care;
  final Realtime live;
  final LocationService location;
  final DriverViewModel driver;
  final FirebaseService? firebase;

  static AppScope of(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!;

  @override
  bool updateShouldNotify(AppScope oldWidget) => false;
}
