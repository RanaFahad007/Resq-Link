import 'package:flutter_test/flutter_test.dart';
import 'package:resqlink/core/constants/app_constants.dart';
import 'package:resqlink/domain/entities/app_role.dart';
import 'package:resqlink/domain/entities/emergency_request.dart';
import 'package:resqlink/domain/entities/member_profile.dart';
import 'package:resqlink/domain/repositories/auth_repository.dart';
import 'package:resqlink/domain/repositories/data_repository.dart';
import 'package:resqlink/presentation/navigation/app_screen.dart';
import 'package:resqlink/presentation/viewmodels/app_view_model.dart';

class _FakeAuthRepository implements AuthRepository {
  AuthUser? user;

  @override
  AuthUser? get currentUser => user;

  @override
  Future<AuthUser?> createAccount(
    String email,
    String password,
    String name,
  ) async {
    user = AuthUser(uid: 'u1', email: email, displayName: name);
    return user;
  }

  @override
  Future<void> sendPasswordReset(String email) async {}

  @override
  Future<AuthUser?> signInWithEmail(String email, String password) async {
    user = AuthUser(uid: 'u1', email: email, displayName: 'Areeba Khan');
    return user;
  }

  @override
  Future<AuthUser?> signInWithGoogle() async {
    user = const AuthUser(
      uid: 'u1',
      email: 'google@example.com',
      displayName: 'Google User',
    );
    return user;
  }

  @override
  Future<AuthUser?> signInWithPhoneCode(
    String verificationId,
    String smsCode,
  ) async {
    user = const AuthUser(uid: 'u1', phoneNumber: '+923001234567');
    return user;
  }

  @override
  Future<void> signOut() async => user = null;

  @override
  Future<void> updateDisplayName(String displayName) async {}

  @override
  Future<void> verifyPhoneNumber({
    required String phoneNumber,
    int? forceResendingToken,
    required void Function(AuthUser user) onAutoCompleted,
    required void Function(String message) onFailed,
    required void Function(String verificationId, int? resendToken) onCodeSent,
    required void Function(String verificationId) onTimeout,
  }) async {}
}

class _FakeDataRepository implements DataRepository {
  final List<EmergencyRequest> items = [];
  final Map<String, int> inventory = Map.of(AppConstants.defaultStock);
  final List<String> log = [];
  final Map<String, MemberProfile> profiles = {};

  @override
  Future<void> addEvent(String text, {String? actorUid, String? role}) async {
    log.insert(0, text);
  }

  @override
  Future<void> advanceRequest(
    EmergencyRequest req, {
    String? actorUid,
    String? actorRole,
  }) async {
    final idx = items.indexWhere((r) => r.id == req.id);
    if (idx < 0) return;
    final current = items[idx];
    if (current.isBlood && current.stage == 0) {
      inventory[current.group] = (inventory[current.group] ?? 0) - current.units;
    }
    items[idx] = current.copyWith(stage: current.stage + 1);
  }

  @override
  Future<void> cancelRequest(
    EmergencyRequest req, {
    String? actorUid,
    String? actorRole,
  }) async {
    final idx = items.indexWhere((r) => r.id == req.id);
    if (idx < 0) return;
    items[idx] = items[idx].copyWith(cancelled: true);
  }

  @override
  Future<EmergencyRequest> createRequest({
    required String patientName,
    required String place,
    required String facility,
    String group = '',
    int units = 0,
    String? createdBy,
    String? actorRole,
  }) async {
    final req = EmergencyRequest(
      number: 1025 + items.length,
      name: patientName,
      place: place,
      facility: facility,
      group: group,
      units: units,
      createdBy: createdBy,
    );
    items.insert(0, req);
    return req;
  }

  @override
  Future<MemberProfile?> fetchUser(String uid) async => profiles[uid];

  @override
  Future<void> saveUserProfile({
    required String uid,
    required AppRole role,
    required Map<String, String> fields,
    bool? available,
    bool? suspended,
  }) async {
    profiles[uid] = MemberProfile(
      uid: uid,
      role: role,
      fields: Map.of(fields),
      available: available ?? true,
      suspended: suspended ?? false,
    );
  }

  @override
  Future<void> seedDefaultsIfNeeded() async {}

  @override
  Future<void> setAvailability({
    required String uid,
    required AppRole role,
    required bool available,
  }) async {}

  @override
  Future<void> setMemberSuspended({
    required String uid,
    required String displayName,
    required bool suspended,
    String? actorUid,
  }) async {}

  @override
  Future<void> setStock(
    String group,
    int units, {
    String? actorUid,
    String? actorRole,
  }) async {
    inventory[group] = units;
  }

  @override
  Future<void> togglePledge(
    EmergencyRequest req, {
    required bool pledged,
    String? donorUid,
    String? donorName,
  }) async {}

  @override
  Stream<List<String>> watchEvents({int limit = 50}) => Stream.value(log);

  @override
  Stream<Map<String, int>> watchInventory() => Stream.value(inventory);

  @override
  Stream<List<EmergencyRequest>> watchRequests() => Stream.value(items);

  @override
  Stream<List<MemberProfile>> watchUsers() =>
      Stream.value(profiles.values.toList());
}

void main() {
  test('AppViewModel signs in, creates and advances a blood request', () async {
    final auth = _FakeAuthRepository();
    final data = _FakeDataRepository();
    final vm = AppViewModel(authRepository: auth, dataRepository: data);

    vm.selectRole(AppRole.patient);
    expect(vm.screen, AppScreen.login);

    vm.draft['Email address'] = 'areeba@example.com';
    vm.draft['Password'] = 'secret123';
    await vm.signInWithEmail();
    await Future<void>.delayed(Duration.zero);
    expect(vm.screen, AppScreen.home);
    expect(vm.cloudConnected, isTrue);

    vm.setGroup('B+');
    vm.setUnits(2);
    await vm.submitRequest(isBlood: true);
    expect(vm.screen, AppScreen.request);
    expect(vm.selectedRequest?.id, 'RQ-1025');

    await vm.advanceRequest(vm.selectedRequest!);
    expect(data.items.first.stage, 1);
    expect(data.inventory['B+'], 16);

    await vm.signOut();
    expect(vm.screen, AppScreen.login);
    vm.dispose();
  });

  test('AppViewModel validates empty sign-in credentials', () async {
    final vm = AppViewModel(
      authRepository: _FakeAuthRepository(),
      dataRepository: _FakeDataRepository(),
    );
    await vm.signInWithEmail();
    expect(vm.authError, isNotEmpty);
    vm.dispose();
  });
}
