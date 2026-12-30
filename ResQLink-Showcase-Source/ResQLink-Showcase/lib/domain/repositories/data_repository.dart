import '../entities/app_role.dart';
import '../entities/emergency_request.dart';
import '../entities/member_profile.dart';

abstract interface class DataRepository {
  Future<void> seedDefaultsIfNeeded();

  Stream<List<EmergencyRequest>> watchRequests();

  Stream<Map<String, int>> watchInventory();

  Stream<List<String>> watchEvents({int limit = 50});

  Stream<List<MemberProfile>> watchUsers();

  Future<MemberProfile?> fetchUser(String uid);

  Future<void> saveUserProfile({
    required String uid,
    required AppRole role,
    required Map<String, String> fields,
    bool? available,
    bool? suspended,
  });

  Future<void> setAvailability({
    required String uid,
    required AppRole role,
    required bool available,
  });

  Future<void> setMemberSuspended({
    required String uid,
    required String displayName,
    required bool suspended,
    String? actorUid,
  });

  Future<EmergencyRequest> createRequest({
    required String patientName,
    required String place,
    required String facility,
    String group = '',
    int units = 0,
    String? createdBy,
    String? actorRole,
  });

  Future<void> advanceRequest(
    EmergencyRequest req, {
    String? actorUid,
    String? actorRole,
  });

  Future<void> cancelRequest(
    EmergencyRequest req, {
    String? actorUid,
    String? actorRole,
  });

  Future<void> togglePledge(
    EmergencyRequest req, {
    required bool pledged,
    String? donorUid,
    String? donorName,
  });

  Future<void> setStock(
    String group,
    int units, {
    String? actorUid,
    String? actorRole,
  });

  Future<void> addEvent(String text, {String? actorUid, String? role});
}
