import 'package:flutter/material.dart';
import 'core/app_config.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/api_auth_repository.dart';
import 'data/repositories/api_care_repository.dart';
import 'data/services/api_client.dart';
import 'data/services/firebase_service.dart';
import 'data/services/location_service.dart';
import 'data/services/session_store.dart';
import 'data/services/socket_realtime.dart';
import 'presentation/app_scope.dart';
import 'presentation/viewmodels/driver_view_model.dart';
import 'presentation/viewmodels/session_view_model.dart';
import 'presentation/views/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const store = SecureSessionStore();
  final api = ApiClient(AppConfig.apiUrl);
  final live = SocketRealtime(AppConfig.apiUrl);
  final care = ApiCareRepository(api);
  const location = DeviceLocation();
  final firebase = AppConfig.useFirebase ? await FirebaseService.start() : null;
  final seenTour = await store.read('tour') != null;
  final session = SessionViewModel(ApiAuthRepository(api, store), live);
  runApp(
    ResQLink(
      session: session,
      scope: (child) => AppScope(
        session: session,
        care: care,
        live: live,
        location: location,
        driver: DriverViewModel(care, location),
        firebase: firebase,
        child: child,
      ),
      seenTour: seenTour,
      onTourDone: () => store.write('tour', 'seen'),
    ),
  );
}

class ResQLink extends StatefulWidget {
  const ResQLink({
    required this.session,
    required this.scope,
    this.seenTour = false,
    this.onTourDone,
    super.key,
  });
  final SessionViewModel session;
  final AppScope Function(Widget child) scope;
  final bool seenTour;
  final VoidCallback? onTourDone;

  @override
  State<ResQLink> createState() => _ResQLinkState();
}

class _ResQLinkState extends State<ResQLink> {
  // Built once, so the shared view models live as long as the app.
  late final Widget _app = widget.scope(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'ResQLink',
      theme: AppTheme.light(),
      home: AppShell(startAtSignIn: widget.seenTour, onTourDone: widget.onTourDone),
    ),
  );

  @override
  void initState() {
    super.initState();
    widget.session.start();
  }

  @override
  Widget build(BuildContext context) => _app;
}
