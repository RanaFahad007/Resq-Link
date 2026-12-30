import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'core/theme/app_theme.dart';
import 'data/datasources/firebase_auth_service.dart';
import 'data/datasources/local_profile_store.dart';
import 'data/repositories/firebase_auth_repository.dart';
import 'data/repositories/firestore_data_repository.dart';
import 'firebase_options.dart';
import 'presentation/viewmodels/app_view_model.dart';
import 'presentation/views/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await FirebaseAuthService.initializeGoogleSignIn();
  await LocalProfileStore.instance.initialize();
  runApp(const ResQLink());
}

class ResQLink extends StatelessWidget {
  const ResQLink({super.key});

  @override
  Widget build(BuildContext context) {
    final viewModel = AppViewModel(
      authRepository: FirebaseAuthRepository(),
      dataRepository: FirestoreDataRepository(),
      cacheProfile: LocalProfileStore.instance.saveProfile,
      removeCachedProfile: LocalProfileStore.instance.removeProfile,
    );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'ResQLink',
      theme: AppTheme.light(),
      home: AppShell(viewModel: viewModel),
    );
  }
}
