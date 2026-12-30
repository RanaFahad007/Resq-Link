import 'app_role.dart';

class MemberProfile {
  final String uid;
  final AppRole role;
  final Map<String, String> fields;
  final bool available;
  final bool suspended;

  const MemberProfile({
    required this.uid,
    required this.role,
    required this.fields,
    this.available = true,
    this.suspended = false,
  });

  String get name => fields['Full name']?.trim().isNotEmpty == true
      ? fields['Full name']!.trim()
      : role.defaultName;

  String get email => fields['Email address'] ?? '';
}
