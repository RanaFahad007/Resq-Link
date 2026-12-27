import 'package:material_ui/material_ui.dart';
import 'ui.dart';

enum Role {
  patient(
    'Patient',
    'Request an ambulance or find blood.',
    Icons.favorite_rounded,
    red,
    'Areeba Khan',
  ),
  driver(
    'Ambulance Driver',
    'Manage dispatches and trips.',
    Icons.airport_shuttle_rounded,
    blue,
    'Usman Ali',
  ),
  donor(
    'Voluntary Donor',
    'Respond to blood requests.',
    Icons.water_drop_rounded,
    violet,
    'Sana Malik',
  ),
  bank(
    'Blood Bank',
    'Update stock and fulfil orders.',
    Icons.local_hospital_rounded,
    teal,
    'Hasan Raza',
  ),
  admin(
    'Admin',
    'Review members and activity.',
    Icons.admin_panel_settings_rounded,
    ink,
    'Fahad',
  );

  final String label, subtitle, sample;
  final IconData icon;
  final Color color;
  const Role(this.label, this.subtitle, this.icon, this.color, this.sample);
}

const groups = ['A+', 'A−', 'B+', 'B−', 'AB+', 'AB−', 'O+', 'O−'];
const hospitals = [
  'City Hospital',
  'Central Medical Centre',
  'Model Town Clinic',
];
const tripSteps = [
  'Requested',
  'Driver assigned',
  'At pickup',
  'On the way',
  'Trip complete',
];
const bloodSteps = [
  'Requested',
  'Units reserved',
  'Ready for collection',
  'Collected',
];

class Request {
  final String name, place, facility, group;
  final int number, units;
  int stage = 0;
  bool cancelled = false, pledged = false;
  Request(
    this.number,
    this.name,
    this.place,
    this.facility, {
    this.group = '',
    this.units = 0,
  });
  bool get blood => group.isNotEmpty;
  List<String> get steps => blood ? bloodSteps : tripSteps;
  bool get active => !cancelled && stage < steps.length - 1;
  String get status => cancelled ? 'Cancelled' : steps[stage];
  String get id => 'RQ-$number';
  String get title => blood
      ? '$group  •  $units ${units == 1 ? "unit" : "units"}'
      : 'Ambulance';
}

class Demo {
  final members = {
    for (final r in Role.values)
      r: <String, String>{
        'Full name': r.sample,
        'Email address': '${r.name}@example.com',
        'Phone number': '+92 300 000 000${r.index}',
        'City': 'Lahore',
        'Address': 'Block C, Model Town',
        'Date of birth': '12 Mar 2000',
        'Gender': 'Prefer not to say',
        'CNIC (optional)': '',
        if (r == Role.donor) 'Blood group': 'B+',
        if (r == Role.driver) 'Driver licence number': 'DEMO-275',
        if (r == Role.bank) 'Blood bank name': 'Lahore Blood Centre',
      },
  };
  final available = {Role.driver: true, Role.donor: true};
  final suspended = <Role>{};
  final stock = Map.fromIterables(groups, [12, 4, 18, 3, 7, 2, 16, 5]);
  final requests = [
    Request(
      1024,
      'Areeba Khan',
      'Block C, Model Town',
      hospitals.first,
      group: 'B+',
      units: 2,
    ),
    Request(1023, 'Areeba Khan', 'Liberty Market', hospitals[1]),
    Request(
      1022,
      'Areeba Khan',
      'Model Town',
      hospitals[2],
      group: 'O+',
      units: 1,
    )..stage = 3,
  ];
  final events = [
    'Blood request RQ-1024 created',
    'Ambulance requested • RQ-1023',
    'Blood collected • RQ-1022',
  ];
  final messages = <({bool user, String text})>[
    (
      user: false,
      text:
          'Hello! I can show you how to use ResQLink. Choose a topic or type a question below.',
    ),
  ];
  String name(Role r) => members[r]!['Full name']!;
  String get centre => members[Role.bank]!['Blood bank name']!;
  void add(Request req) {
    requests.insert(0, req);
    events.insert(0, '${req.title} requested • ${req.id}');
  }

  void advance(Request req) {
    if (req.blood && req.stage == 0) {
      stock[req.group] = stock[req.group]! - req.units;
    }
    req.stage++;
    events.insert(0, '${req.status} • ${req.id}');
  }

  void cancel(Request req) {
    if (req.blood && req.stage > 0) {
      stock[req.group] = stock[req.group]! + req.units;
    }
    req.cancelled = true;
    events.insert(0, 'Cancelled • ${req.id}');
  }
}
