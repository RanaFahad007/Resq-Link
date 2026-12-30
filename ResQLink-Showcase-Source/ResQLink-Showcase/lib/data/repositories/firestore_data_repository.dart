import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/constants/app_constants.dart';
import '../../domain/entities/app_role.dart';
import '../../domain/entities/emergency_request.dart';
import '../../domain/entities/member_profile.dart';
import '../../domain/repositories/data_repository.dart';
import '../models/emergency_request_model.dart';
import '../models/member_profile_model.dart';

class FirestoreDataRepository implements DataRepository {
  final FirebaseFirestore _db;

  FirestoreDataRepository({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _users =>
      _db.collection('users');
  CollectionReference<Map<String, dynamic>> get _requests =>
      _db.collection('requests');
  CollectionReference<Map<String, dynamic>> get _inventory =>
      _db.collection('inventory');
  CollectionReference<Map<String, dynamic>> get _events =>
      _db.collection('events');
  DocumentReference<Map<String, dynamic>> get _counter =>
      _db.collection('meta').doc('counters');

  static String _stockDocId(String group) => group
      .replaceAll('+', '_pos')
      .replaceAll('−', '_neg')
      .replaceAll('-', '_neg');

  @override
  Future<void> seedDefaultsIfNeeded() async {
    final counterSnap = await _counter.get();
    final batch = _db.batch();
    var hasWrites = false;

    if (!counterSnap.exists) {
      batch.set(_counter, {'lastRequestNumber': 1024});
      hasWrites = true;
    }

    final invSnap = await _inventory.limit(1).get();
    if (invSnap.docs.isEmpty) {
      for (final entry in AppConstants.defaultStock.entries) {
        batch.set(_inventory.doc(_stockDocId(entry.key)), {
          'group': entry.key,
          'units': entry.value,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      hasWrites = true;
    }

    if (hasWrites) {
      await batch.commit();
    }
  }

  @override
  Stream<List<EmergencyRequest>> watchRequests() => _requests
      .orderBy('number', descending: true)
      .snapshots()
      .map((snap) => snap.docs.map(EmergencyRequestModel.fromDoc).toList());

  @override
  Stream<Map<String, int>> watchInventory() => _inventory.snapshots().map((
    snap,
  ) {
    final stock = Map<String, int>.from(AppConstants.defaultStock);
    for (final doc in snap.docs) {
      final data = doc.data();
      final group = data['group'] as String?;
      final units = (data['units'] as num?)?.toInt();
      if (group != null && units != null && stock.containsKey(group)) {
        stock[group] = units;
      }
    }
    return stock;
  });

  @override
  Stream<List<String>> watchEvents({int limit = 50}) => _events
      .orderBy('createdAt', descending: true)
      .limit(limit)
      .snapshots()
      .map(
        (snap) => snap.docs
            .map((doc) => doc.data()['text'] as String? ?? '')
            .where((text) => text.isNotEmpty)
            .toList(),
      );

  @override
  Stream<List<MemberProfile>> watchUsers() => _users
      .snapshots()
      .map((snap) => snap.docs.map(MemberProfileModel.fromDoc).toList());

  @override
  Future<MemberProfile?> fetchUser(String uid) async {
    final doc = await _users.doc(uid).get();
    if (!doc.exists) return null;
    return MemberProfileModel.fromDoc(doc);
  }

  @override
  Future<void> saveUserProfile({
    required String uid,
    required AppRole role,
    required Map<String, String> fields,
    bool? available,
    bool? suspended,
  }) => _users
      .doc(uid)
      .set(
        MemberProfileModel.toMap(
          uid: uid,
          role: role,
          fields: fields,
          available: available,
          suspended: suspended,
        ),
        SetOptions(merge: true),
      );

  @override
  Future<void> setAvailability({
    required String uid,
    required AppRole role,
    required bool available,
  }) async {
    await _users.doc(uid).set({
      'available': available,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await addEvent(
      '${role.label} is ${available ? "available" : "off duty"}',
      actorUid: uid,
      role: role.name,
    );
  }

  @override
  Future<void> setMemberSuspended({
    required String uid,
    required String displayName,
    required bool suspended,
    String? actorUid,
  }) async {
    await _users.doc(uid).set({
      'suspended': suspended,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await addEvent(
      '${suspended ? "Suspend member" : "Restore member"} • $displayName',
      actorUid: actorUid,
      role: AppRole.admin.name,
    );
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
    final created = await _db.runTransaction<EmergencyRequest>((tx) async {
      final counterSnap = await tx.get(_counter);
      final current =
          (counterSnap.data()?['lastRequestNumber'] as num?)?.toInt() ?? 1024;
      final req = EmergencyRequest(
        number: current + 1,
        name: patientName,
        place: place,
        facility: facility,
        group: group,
        units: units,
        createdBy: createdBy,
      );
      tx.set(_counter, {
        'lastRequestNumber': req.number,
      }, SetOptions(merge: true));
      tx.set(_requests.doc(req.id), EmergencyRequestModel.toCreateMap(req));
      return req;
    });

    await addEvent(
      '${created.title} requested • ${created.id}',
      actorUid: createdBy,
      role: actorRole,
    );
    return created;
  }

  @override
  Future<void> advanceRequest(
    EmergencyRequest req, {
    String? actorUid,
    String? actorRole,
  }) async {
    var newStatus = '';
    await _db.runTransaction((tx) async {
      final reqRef = _requests.doc(req.id);
      final reqSnap = await tx.get(reqRef);
      if (!reqSnap.exists) {
        throw StateError('Request ${req.id} no longer exists.');
      }
      final data = reqSnap.data()!;
      final stage = (data['stage'] as num?)?.toInt() ?? 0;
      final cancelled = data['cancelled'] as bool? ?? false;
      final group = data['group'] as String? ?? '';
      final units = (data['units'] as num?)?.toInt() ?? 0;
      final steps = group.isNotEmpty
          ? AppConstants.bloodSteps
          : AppConstants.tripSteps;
      if (cancelled || stage >= steps.length - 1) return;

      if (group.isNotEmpty && stage == 0) {
        final stockRef = _inventory.doc(_stockDocId(group));
        final stockSnap = await tx.get(stockRef);
        final available = (stockSnap.data()?['units'] as num?)?.toInt() ?? 0;
        if (available < units) {
          throw StateError('Insufficient $group stock ($available available).');
        }
        tx.set(stockRef, {
          'group': group,
          'units': available - units,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      final nextStage = stage + 1;
      newStatus = steps[nextStage];
      tx.update(reqRef, {
        'stage': nextStage,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });

    if (newStatus.isNotEmpty) {
      await addEvent(
        '$newStatus • ${req.id}',
        actorUid: actorUid,
        role: actorRole,
      );
    }
  }

  @override
  Future<void> cancelRequest(
    EmergencyRequest req, {
    String? actorUid,
    String? actorRole,
  }) async {
    await _db.runTransaction((tx) async {
      final reqRef = _requests.doc(req.id);
      final reqSnap = await tx.get(reqRef);
      if (!reqSnap.exists) return;
      final data = reqSnap.data()!;
      final stage = (data['stage'] as num?)?.toInt() ?? 0;
      final cancelled = data['cancelled'] as bool? ?? false;
      final group = data['group'] as String? ?? '';
      final units = (data['units'] as num?)?.toInt() ?? 0;
      if (cancelled) return;

      if (group.isNotEmpty && stage > 0) {
        final stockRef = _inventory.doc(_stockDocId(group));
        final stockSnap = await tx.get(stockRef);
        final available = (stockSnap.data()?['units'] as num?)?.toInt() ?? 0;
        tx.set(stockRef, {
          'group': group,
          'units': available + units,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      tx.update(reqRef, {
        'cancelled': true,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });

    await addEvent(
      'Cancelled • ${req.id}',
      actorUid: actorUid,
      role: actorRole,
    );
  }

  @override
  Future<void> togglePledge(
    EmergencyRequest req, {
    required bool pledged,
    String? donorUid,
    String? donorName,
  }) async {
    await _requests.doc(req.id).update({
      'pledged': pledged,
      'donorUid': pledged ? donorUid : null,
      'donorName': pledged ? donorName : null,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await addEvent(
      'Donor ${pledged ? "offered" : "withdrew"} • ${req.id}',
      actorUid: donorUid,
      role: AppRole.donor.name,
    );
  }

  @override
  Future<void> setStock(
    String group,
    int units, {
    String? actorUid,
    String? actorRole,
  }) async {
    await _inventory.doc(_stockDocId(group)).set({
      'group': group,
      'units': units,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await addEvent(
      '$group inventory updated • $units units',
      actorUid: actorUid,
      role: actorRole,
    );
  }

  @override
  Future<void> addEvent(String text, {String? actorUid, String? role}) =>
      _events.add({
        'text': text,
        'actorUid': actorUid,
        'role': role,
        'createdAt': FieldValue.serverTimestamp(),
      });
}
