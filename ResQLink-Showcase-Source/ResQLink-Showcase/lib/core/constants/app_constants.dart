class AppConstants {
  AppConstants._();

  static const List<String> bloodGroups = [
    'A+',
    'A−',
    'B+',
    'B−',
    'AB+',
    'AB−',
    'O+',
    'O−',
  ];

  static const List<String> hospitals = [
    'City Hospital',
    'Central Medical Centre',
    'Model Town Clinic',
  ];

  static const List<String> tripSteps = [
    'Requested',
    'Driver assigned',
    'At pickup',
    'On the way',
    'Trip complete',
  ];

  static const List<String> bloodSteps = [
    'Requested',
    'Units reserved',
    'Ready for collection',
    'Collected',
  ];

  static const Map<String, int> defaultStock = {
    'A+': 12,
    'A−': 4,
    'B+': 18,
    'B−': 3,
    'AB+': 7,
    'AB−': 2,
    'O+': 16,
    'O−': 5,
  };

  static const String defaultBloodBankName = 'Lahore Blood Centre';
  static const String defaultCity = 'Lahore';
  static const String defaultAddress = 'Block C, Model Town';
  static const String defaultDob = '12 Mar 2000';
  static const String defaultGender = 'Prefer not to say';
}
