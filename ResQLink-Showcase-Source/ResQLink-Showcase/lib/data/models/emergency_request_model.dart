import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/constants/app_constants.dart';
import '../../domain/entities/emergency_request.dart';

class EmergencyRequestModel {
  EmergencyRequestModel._();

  static EmergencyRequest fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const <String, dynamic>{};
    return EmergencyRequest(
      number: (data['number'] as num?)?.toInt() ?? 0,
      name: data['name'] as String? ?? 'Patient',
      place: data['place'] as String? ?? '',
      facility: data['facility'] as String? ?? AppConstants.hospitals.first,
      group: data['group'] as String? ?? '',
      units: (data['units'] as num?)?.toInt() ?? 0,
      stage: (data['stage'] as num?)?.toInt() ?? 0,
      cancelled: data['cancelled'] as bool? ?? false,
      pledged: data['pledged'] as bool? ?? false,
      createdBy: data['createdBy'] as String?,
      donorUid: data['donorUid'] as String?,
      donorName: data['donorName'] as String?,
    );
  }

  static Map<String, dynamic> toCreateMap(EmergencyRequest req) => {
    'number': req.number,
    'name': req.name,
    'place': req.place,
    'facility': req.facility,
    'group': req.group,
    'units': req.units,
    'stage': req.stage,
    'cancelled': req.cancelled,
    'pledged': req.pledged,
    'createdBy': req.createdBy,
    'donorUid': req.donorUid,
    'donorName': req.donorName,
    'createdAt': FieldValue.serverTimestamp(),
    'updatedAt': FieldValue.serverTimestamp(),
  };
}
