import '../../core/constants/app_constants.dart';

class EmergencyRequest {
  final int number;
  final String name;
  final String place;
  final String facility;
  final String group;
  final int units;
  final int stage;
  final bool cancelled;
  final bool pledged;
  final String? createdBy;
  final String? donorUid;
  final String? donorName;

  const EmergencyRequest({
    required this.number,
    required this.name,
    required this.place,
    required this.facility,
    this.group = '',
    this.units = 0,
    this.stage = 0,
    this.cancelled = false,
    this.pledged = false,
    this.createdBy,
    this.donorUid,
    this.donorName,
  });

  bool get isBlood => group.isNotEmpty;
  List<String> get steps =>
      isBlood ? AppConstants.bloodSteps : AppConstants.tripSteps;
  bool get isActive => !cancelled && stage < steps.length - 1;
  String get status => cancelled ? 'Cancelled' : steps[stage];
  String get id => 'RQ-$number';
  String get title => isBlood
      ? '$group  •  $units ${units == 1 ? "unit" : "units"}'
      : 'Ambulance';

  EmergencyRequest copyWith({
    int? stage,
    bool? cancelled,
    bool? pledged,
    String? donorUid,
    String? donorName,
  }) => EmergencyRequest(
    number: number,
    name: name,
    place: place,
    facility: facility,
    group: group,
    units: units,
    stage: stage ?? this.stage,
    cancelled: cancelled ?? this.cancelled,
    pledged: pledged ?? this.pledged,
    createdBy: createdBy,
    donorUid: donorUid ?? this.donorUid,
    donorName: donorName ?? this.donorName,
  );
}
