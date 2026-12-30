import 'package:material_ui/material_ui.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';

enum AppRole {
  patient(
    'Patient',
    'Request an ambulance or find blood.',
    Icons.favorite_rounded,
    AppColors.red,
    'Areeba Khan',
  ),
  driver(
    'Ambulance Driver',
    'Manage dispatches and trips.',
    Icons.airport_shuttle_rounded,
    AppColors.blue,
    'Usman Ali',
  ),
  donor(
    'Voluntary Donor',
    'Respond to blood requests.',
    Icons.water_drop_rounded,
    AppColors.violet,
    'Sana Malik',
  ),
  bank(
    'Blood Bank',
    'Update stock and fulfil orders.',
    Icons.local_hospital_rounded,
    AppColors.teal,
    'Hasan Raza',
  ),
  admin(
    'Admin',
    'Review members and activity.',
    Icons.admin_panel_settings_rounded,
    AppColors.ink,
    'Fahad',
  );

  final String label;
  final String subtitle;
  final IconData icon;
  final Color color;
  final String defaultName;

  const AppRole(
    this.label,
    this.subtitle,
    this.icon,
    this.color,
    this.defaultName,
  );

  Map<String, String> defaultProfileFields() => {
    'Full name': defaultName,
    'Email address': '$name@example.com',
    'Phone number': '+92 300 000 000$index',
    'City': AppConstants.defaultCity,
    'Address': AppConstants.defaultAddress,
    'Date of birth': AppConstants.defaultDob,
    'Gender': AppConstants.defaultGender,
    'CNIC (optional)': '',
    if (this == AppRole.donor) 'Blood group': 'B+',
    if (this == AppRole.driver) 'Driver licence number': 'DEMO-275',
    if (this == AppRole.bank)
      'Blood bank name': AppConstants.defaultBloodBankName,
  };

  static AppRole fromName(String? value) => AppRole.values.firstWhere(
    (role) => role.name == value,
    orElse: () => AppRole.patient,
  );
}
