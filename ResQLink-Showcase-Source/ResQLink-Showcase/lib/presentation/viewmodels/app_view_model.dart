import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../core/constants/app_constants.dart';
import '../../domain/entities/app_role.dart';
import '../../domain/entities/emergency_request.dart';
import '../../domain/entities/member_profile.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/repositories/data_repository.dart';
import '../navigation/app_screen.dart';

typedef ProfileCacheWriter =
    Future<void> Function({
      required String uid,
      required String role,
      required Map<String, String> fields,
    });

typedef ProfileCacheRemover = Future<void> Function(String uid);

class AppViewModel extends ChangeNotifier {
  final AuthRepository _authRepo;
  final DataRepository _dataRepo;
  final ProfileCacheWriter? _cacheProfile;
  final ProfileCacheRemover? _removeCachedProfile;

  AppViewModel({
    required AuthRepository authRepository,
    required DataRepository dataRepository,
    ProfileCacheWriter? cacheProfile,
    ProfileCacheRemover? removeCachedProfile,
  }) : _authRepo = authRepository,
       _dataRepo = dataRepository,
       _cacheProfile = cacheProfile,
       _removeCachedProfile = removeCachedProfile;

  // Navigation & UI state
  final List<AppScreen> _stack = [AppScreen.splash];
  AppScreen get screen => _stack.last;
  Timer? _splashTimer;
  String? _pendingMessage;
  int _scrollSignal = 0;
  int get scrollSignal => _scrollSignal;

  // Role & profile state
  AppRole role = AppRole.patient;
  AppRole reviewRole = AppRole.patient;
  final Map<AppRole, Map<String, String>> _profiles = {
    for (final r in AppRole.values) r: r.defaultProfileFields(),
  };
  Map<String, String> get profile => _profiles[role]!;
  Map<String, String> profileFor(AppRole r) => _profiles[r]!;
  Map<String, String> draft = {};
  bool editing = false;

  // Auth state
  bool authBusy = false;
  bool phoneAutoCompleting = false;
  String authError = '';
  String phoneVerificationId = '';
  String activePhone = '';
  int? phoneResendToken;

  // Onboarding & filters
  int slide = 0;
  int units = 1;
  String group = 'B+';
  String destination = AppConstants.hospitals.first;
  String pickup = '';
  String query = '';
  String filter = 'All';

  // Cloud / domain data state
  List<EmergencyRequest> requests = [];
  Map<String, int> stock = Map<String, int>.from(AppConstants.defaultStock);
  List<String> events = [];
  List<MemberProfile> members = [];
  final Map<AppRole, bool> available = {
    AppRole.driver: true,
    AppRole.donor: true,
  };
  EmergencyRequest? selectedRequest;
  MemberProfile? selectedMember;
  bool cloudConnected = false;
  bool syncBusy = false;
  final List<StreamSubscription<Object?>> _cloudSubs = [];

  // Health assistant state
  final List<({bool user, String text})> messages = [
    (
      user: false,
      text:
          'Hello! I can show you how to use ResQLink. Choose a topic or type a question below.',
    ),
  ];

  // -------------------- Lifecycle --------------------

  void start() {
    _splashTimer = Timer(
      const Duration(milliseconds: 1350),
      () => goRoot(AppScreen.tour),
    );
    if (_authRepo.currentUser != null) {
      startCloudSync();
    }
  }

  @override
  void dispose() {
    _splashTimer?.cancel();
    stopCloudSync();
    super.dispose();
  }

  // -------------------- Messages --------------------

  String? takeMessage() {
    final msg = _pendingMessage;
    _pendingMessage = null;
    return msg;
  }

  void _emitMessage(String message) {
    _pendingMessage = message;
    notifyListeners();
  }

  // -------------------- Navigation --------------------

  void _navigate(VoidCallback fn) {
    _scrollSignal++;
    fn();
    notifyListeners();
  }

  void go(AppScreen target) => _navigate(() => _stack.add(target));

  void goRoot(AppScreen target) => _navigate(() {
    _stack
      ..clear()
      ..add(target);
  });

  void replaceTop(AppScreen target) => _navigate(() => _stack.last = target);

  void back() {
    if (_stack.length > 1) {
      _navigate(_stack.removeLast);
    } else if (screen == AppScreen.home) {
      chooseRole();
    } else if (screen == AppScreen.roles) {
      slide = 0;
      goRoot(AppScreen.tour);
    } else if (screen == AppScreen.done) {
      goRoot(AppScreen.home);
    } else if (screen == AppScreen.reset) {
      goLogin();
    } else {
      goRoot(AppScreen.home);
    }
  }

  void chooseRole() {
    query = '';
    filter = 'All';
    goRoot(AppScreen.roles);
  }

  void selectRole(AppRole target) {
    role = target;
    goLogin();
  }

  void goLogin() {
    _navigate(() {
      _stack
        ..clear()
        ..addAll([AppScreen.roles, AppScreen.login]);
    });
  }

  void openTab(int index) {
    filter = 'All';
    goRoot([AppScreen.home, AppScreen.activity, AppScreen.profile][index]);
  }

  void inspectRequest(EmergencyRequest request) {
    selectedRequest = request;
    go(AppScreen.request);
  }

  void openMemberReview(MemberProfile member) {
    selectedMember = member;
    reviewRole = member.role;
    go(AppScreen.review);
  }

  void setSlide(int value) {
    slide = value;
    notifyListeners();
  }

  void setFilter(String value) {
    filter = value;
    notifyListeners();
  }

  void setQuery(String value) {
    query = value;
    notifyListeners();
  }

  void setGroup(String value) {
    group = value;
    notifyListeners();
  }

  void setUnits(int value) {
    units = value;
    notifyListeners();
  }

  void setDestination(String value) {
    destination = value;
    notifyListeners();
  }

  void updateDraft(String key, String value) {
    draft[key] = value;
    notifyListeners();
  }

  // -------------------- Cloud Sync --------------------

  void stopCloudSync() {
    for (final sub in _cloudSubs) {
      sub.cancel();
    }
    _cloudSubs.clear();
    cloudConnected = false;
  }

  Future<void> startCloudSync() async {
    stopCloudSync();
    try {
      await _dataRepo.seedDefaultsIfNeeded();
    } catch (error) {
      _emitMessage('Firestore init warning: $error');
    }
    _cloudSubs.addAll([
      _dataRepo.watchRequests().listen(
        (items) {
          cloudConnected = true;
          requests = items;
          if (selectedRequest != null) {
            for (final item in items) {
              if (item.id == selectedRequest!.id) {
                selectedRequest = item;
                break;
              }
            }
          }
          notifyListeners();
        },
        onError: (Object error) {
          cloudConnected = false;
          _emitMessage('Could not sync requests: $error');
        },
      ),
      _dataRepo.watchInventory().listen(
        (items) {
          cloudConnected = true;
          stock = items;
          notifyListeners();
        },
        onError: (Object error) =>
            _emitMessage('Could not sync inventory: $error'),
      ),
      _dataRepo.watchEvents().listen(
        (items) {
          events = items;
          notifyListeners();
        },
        onError: (Object error) =>
            _emitMessage('Could not sync activity log: $error'),
      ),
      _dataRepo.watchUsers().listen(
        (items) {
          members = items;
          if (selectedMember != null) {
            for (final item in items) {
              if (item.uid == selectedMember!.uid) {
                selectedMember = item;
                break;
              }
            }
          }
          notifyListeners();
        },
        onError: (Object error) =>
            _emitMessage('Could not sync members: $error'),
      ),
    ]);
  }

  // -------------------- Auth Actions --------------------

  Future<void> _onAuthenticated(AuthUser? user) async {
    if (user == null) return;
    MemberProfile? saved;
    try {
      saved = await _dataRepo.fetchUser(user.uid);
    } catch (_) {
      saved = null;
    }
    if (saved != null) {
      role = saved.role;
      for (final entry in saved.fields.entries) {
        if (entry.value.isNotEmpty || entry.key == 'CNIC (optional)') {
          profile[entry.key] = entry.value;
        }
      }
      available[role] = saved.available;
    }
    profile['Email address'] = user.email ?? profile['Email address']!;
    profile['Full name'] = user.displayName?.trim().isNotEmpty == true
        ? user.displayName!.trim()
        : profile['Full name']!;
    profile['Phone number'] = user.phoneNumber ?? profile['Phone number']!;
    draft
      ..remove('Password')
      ..remove('Confirm password')
      ..remove('Confirm new password');

    try {
      final snapshot = Map<String, String>.of(profile);
      await _dataRepo.saveUserProfile(
        uid: user.uid,
        role: role,
        fields: snapshot,
        available: available[role] ?? true,
      );
      await _cacheProfile?.call(
        uid: user.uid,
        role: role.name,
        fields: snapshot,
      );
      await _dataRepo.addEvent(
        '${role.label} signed in',
        actorUid: user.uid,
        role: role.name,
      );
    } catch (error) {
      _emitMessage('Profile sync warning: $error');
    }

    await startCloudSync();
    goRoot(AppScreen.home);
  }

  Future<void> signInWithEmail() async {
    final email = (draft['Email address'] ?? '').trim();
    final password = draft['Password'] ?? '';
    if (email.isEmpty || password.isEmpty) {
      authError = 'Enter your email address and password.';
      notifyListeners();
      return;
    }
    authBusy = true;
    authError = '';
    notifyListeners();
    try {
      final user = await _authRepo.signInWithEmail(email, password);
      await _onAuthenticated(user);
    } on AuthFailure catch (error) {
      authError = error.message;
    } finally {
      authBusy = false;
      notifyListeners();
    }
  }

  Future<void> signInWithGoogle() async {
    authBusy = true;
    authError = '';
    notifyListeners();
    try {
      final user = await _authRepo.signInWithGoogle();
      await _onAuthenticated(user);
    } on AuthFailure catch (error) {
      authError = error.message;
    } finally {
      authBusy = false;
      notifyListeners();
    }
  }

  Future<void> createAccount() async {
    final name = (draft['Full name'] ?? '').trim();
    final email = (draft['Email address'] ?? '').trim();
    final password = draft['Password'] ?? '';
    final confirmPassword = draft['Confirm password'] ?? '';
    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      authError = 'Enter your name, email and password.';
      notifyListeners();
      return;
    }
    if (password != confirmPassword) {
      authError = 'The passwords do not match.';
      notifyListeners();
      return;
    }
    authBusy = true;
    authError = '';
    notifyListeners();
    try {
      await _authRepo.createAccount(email, password, name);
      draft
        ..remove('Password')
        ..remove('Confirm password');
      go(AppScreen.basic);
    } on AuthFailure catch (error) {
      authError = error.message;
    } finally {
      authBusy = false;
      notifyListeners();
    }
  }

  Future<void> sendPhoneCode({bool resend = false}) async {
    final phone = (draft['Phone number'] ?? '').trim();
    if (!RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(phone)) {
      authError = 'Use international format, for example +923001234567.';
      notifyListeners();
      return;
    }
    authBusy = true;
    authError = '';
    activePhone = phone;
    phoneAutoCompleting = false;
    notifyListeners();
    try {
      await _authRepo.verifyPhoneNumber(
        phoneNumber: phone,
        forceResendingToken: resend ? phoneResendToken : null,
        onAutoCompleted: (user) async {
          phoneAutoCompleting = true;
          authBusy = false;
          notifyListeners();
          await _onAuthenticated(user);
        },
        onFailed: (message) {
          authBusy = false;
          authError = message;
          notifyListeners();
        },
        onCodeSent: (verificationId, resendToken) {
          if (phoneAutoCompleting) return;
          authBusy = false;
          phoneVerificationId = verificationId;
          phoneResendToken = resendToken;
          authError = '';
          if (screen != AppScreen.phoneCode) {
            _stack.add(AppScreen.phoneCode);
          }
          notifyListeners();
        },
        onTimeout: (verificationId) => phoneVerificationId = verificationId,
      );
    } on AuthFailure catch (error) {
      authBusy = false;
      authError = error.message;
      notifyListeners();
    }
  }

  Future<void> verifyPhoneCode() async {
    final code = (draft['SMS code'] ?? '').trim();
    if (code.length < 6) {
      authError = 'Enter the 6-digit code from your SMS.';
      notifyListeners();
      return;
    }
    authBusy = true;
    authError = '';
    notifyListeners();
    try {
      final user = await _authRepo.signInWithPhoneCode(
        phoneVerificationId,
        code,
      );
      await _onAuthenticated(user);
    } on AuthFailure catch (error) {
      authError = error.message;
    } finally {
      authBusy = false;
      notifyListeners();
    }
  }

  Future<void> sendPasswordReset() async {
    final email = (draft['Email address'] ?? '').trim();
    if (email.isEmpty) {
      authError = 'Enter your account email address.';
      notifyListeners();
      return;
    }
    authBusy = true;
    authError = '';
    notifyListeners();
    try {
      await _authRepo.sendPasswordReset(email);
      goRoot(AppScreen.reset);
    } on AuthFailure catch (error) {
      authError = error.message;
    } finally {
      authBusy = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    try {
      final uid = _authRepo.currentUser?.uid;
      stopCloudSync();
      if (uid != null) {
        await _removeCachedProfile?.call(uid);
      }
      await _authRepo.signOut();
      draft.clear();
      authError = '';
      requests = [];
      events = [];
      members = [];
      selectedRequest = null;
      selectedMember = null;
      goLogin();
    } catch (_) {
      _emitMessage('Could not sign out. Try again.');
    }
  }

  // -------------------- Profile Actions --------------------

  Future<void> saveProfile() async {
    for (final key in profile.keys.toList()) {
      final value = draft[key]?.trim() ?? '';
      if (value.isNotEmpty || key == 'CNIC (optional)') {
        profile[key] = value;
      }
    }
    final user = _authRepo.currentUser;
    if (user == null) {
      _emitMessage('Sign in first to save your profile.');
      return;
    }
    try {
      final name = draft['Full name']?.trim() ?? '';
      if (name.isNotEmpty) {
        await _authRepo.updateDisplayName(name);
      }
      final snapshot = Map<String, String>.of(profile);
      await _dataRepo.saveUserProfile(
        uid: user.uid,
        role: role,
        fields: snapshot,
        available: available[role] ?? true,
      );
      await _cacheProfile?.call(
        uid: user.uid,
        role: role.name,
        fields: snapshot,
      );
      await _dataRepo.addEvent(
        '${role.label} profile ${editing ? "updated" : "created"}',
        actorUid: user.uid,
        role: role.name,
      );
      if (!cloudConnected) {
        await startCloudSync();
      }
    } catch (error) {
      _emitMessage('Could not save profile: $error');
      return;
    }
    if (editing) {
      goRoot(AppScreen.profile);
      _emitMessage('Profile saved to Firestore');
    } else {
      goRoot(AppScreen.done);
    }
  }

  // -------------------- Dashboard / Data Actions --------------------

  List<EmergencyRequest> get relevantRequests => requests
      .where(
        (r) => switch (role) {
          AppRole.driver => !r.isBlood,
          AppRole.bank || AppRole.donor => r.isBlood,
          _ => true,
        },
      )
      .toList();

  String get bloodBankCentre =>
      _profiles[AppRole.bank]!['Blood bank name'] ??
      AppConstants.defaultBloodBankName;

  Future<void> setAvailability(bool value) async {
    available[role] = value;
    notifyListeners();
    final user = _authRepo.currentUser;
    if (user == null) return;
    try {
      await _dataRepo.setAvailability(
        uid: user.uid,
        role: role,
        available: value,
      );
    } catch (error) {
      _emitMessage('Could not save availability: $error');
    }
  }

  Future<void> setMemberSuspended(MemberProfile member, bool suspended) async {
    try {
      await _dataRepo.setMemberSuspended(
        uid: member.uid,
        displayName: member.name,
        suspended: suspended,
        actorUid: _authRepo.currentUser?.uid,
      );
    } catch (error) {
      _emitMessage('Could not update member: $error');
    }
  }

  Future<void> submitRequest({required bool isBlood}) async {
    if (syncBusy) return;
    final user = _authRepo.currentUser;
    if (user == null) {
      _emitMessage('Sign in first to submit a request.');
      return;
    }
    final patientPlace = isBlood || pickup.trim().isEmpty
        ? profile['Address']!
        : pickup.trim();
    syncBusy = true;
    notifyListeners();
    try {
      final created = await _dataRepo.createRequest(
        patientName: profile['Full name']!,
        place: patientPlace,
        facility: destination,
        group: isBlood ? group : '',
        units: isBlood ? units : 0,
        createdBy: user.uid,
        actorRole: role.name,
      );
      selectedRequest = created;
      replaceTop(AppScreen.request);
    } catch (error) {
      _emitMessage('Could not submit request: $error');
    } finally {
      syncBusy = false;
      notifyListeners();
    }
  }

  Future<void> advanceRequest(EmergencyRequest request) async {
    final user = _authRepo.currentUser;
    if (user == null) return;
    try {
      await _dataRepo.advanceRequest(
        request,
        actorUid: user.uid,
        actorRole: role.name,
      );
    } catch (error) {
      _emitMessage('Could not update request: $error');
    }
  }

  Future<void> togglePledge(EmergencyRequest request) async {
    final user = _authRepo.currentUser;
    if (user == null) return;
    try {
      await _dataRepo.togglePledge(
        request,
        pledged: !request.pledged,
        donorUid: user.uid,
        donorName: profile['Full name'],
      );
    } catch (error) {
      _emitMessage('Could not update offer: $error');
    }
  }

  Future<void> cancelRequest(EmergencyRequest request) async {
    final user = _authRepo.currentUser;
    if (user == null) return;
    try {
      await _dataRepo.cancelRequest(
        request,
        actorUid: user.uid,
        actorRole: role.name,
      );
    } catch (error) {
      _emitMessage('Could not cancel request: $error');
    }
  }

  Future<void> updateStock(String bloodGroup, int newUnits) async {
    final user = _authRepo.currentUser;
    if (user == null) return;
    try {
      await _dataRepo.setStock(
        bloodGroup,
        newUnits,
        actorUid: user.uid,
        actorRole: role.name,
      );
      _emitMessage('$bloodGroup stock saved to Firestore');
    } catch (error) {
      _emitMessage('Could not update stock: $error');
    }
  }

  // -------------------- Assistant Actions --------------------

  void askAssistant(String rawQuery) {
    final question = rawQuery.trim();
    if (question.isEmpty) return;
    final lower = question.toLowerCase();
    final answer = lower.contains('ambulance') || lower.contains('trip')
        ? 'On Patient Home, choose Request ambulance and confirm a pickup. Switch to Ambulance Driver to accept the same request.'
        : lower.contains('don')
        ? 'Open Voluntary Donor, turn on availability and select a request. Tap Offer to donate to show your response.'
        : lower.contains('blood')
        ? 'On Patient Home, open Find blood, choose a group, set the units and select a hospital. The Blood Bank role can reserve the units.'
        : lower.contains('profile')
        ? 'Open Profile and tap Edit profile. Save your changes on the second screen.'
        : 'I can explain ambulance requests, blood orders, donations and profile settings. I can’t provide medical advice or contact emergency services.';
    messages.add((user: true, text: question));
    messages.add((user: false, text: answer));
    notifyListeners();
  }

  void clearChat() {
    if (messages.length <= 1) return;
    messages.removeRange(1, messages.length);
    notifyListeners();
  }
}
