const bloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
String _two(int n) => '$n'.padLeft(2, '0');

/// The API uses a plain hyphen; people read a true minus sign more easily.
String showGroup(String group) => group.replaceAll('-', '−');

String money(num amount) {
  final digits = amount.round().toString();
  final grouped = digits.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
  return 'Rs $grouped';
}

String units(int n) => n == 1 ? '1 unit' : '$n units';
String km(double distance) =>
    distance < 1 ? '${(distance * 1000).round()} m' : '${distance.toStringAsFixed(1)} km';
String isoDay(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';
String showDay(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';
String showTime(DateTime at) {
  final d = at.toLocal();
  return '${_two(d.hour)}:${_two(d.minute)}';
}

String showWhen(DateTime at) {
  final d = at.toLocal();
  return '${d.day} ${_months[d.month - 1]}, ${showTime(d)}';
}

String countdown(Duration left) {
  if (left.isNegative) return '0:00';
  return '${left.inMinutes}:${_two(left.inSeconds % 60)}';
}
