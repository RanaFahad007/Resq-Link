import 'package:cloud_firestore/cloud_firestore.dart';
import '../../domain/entities/app_role.dart';
import '../../domain/entities/member_profile.dart';

class MemberProfileModel {
  MemberProfileModel._();

  static MemberProfile fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const <String, dynamic>{};
    final rawFields = data['fields'] as Map<String, dynamic>? ?? const {};
    final fields = <String, String>{
      for (final entry in rawFields.entries)
        entry.key: entry.value?.toString() ?? '',
    };
    return MemberProfile(
      uid: doc.id,
      role: AppRole.fromName(data['role'] as String?),
      fields: fields,
      available: data['available'] as bool? ?? true,
      suspended: data['suspended'] as bool? ?? false,
    );
  }

  static Map<String, dynamic> toMap({
    required String uid,
    required AppRole role,
    required Map<String, String> fields,
    bool? available,
    bool? suspended,
  }) => {
    'uid': uid,
    'role': role.name,
    'fields': fields,
    'updatedAt': FieldValue.serverTimestamp(),
    'available': ?available,
    'suspended': ?suspended,
  };
}
