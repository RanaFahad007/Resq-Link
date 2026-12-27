import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resqlink/main.dart';
import 'package:resqlink/demo.dart';

extension Steps on WidgetTester {
  Future<void> start(Size size, {bool skip = true}) async {
    view.devicePixelRatio = 1;
    view.physicalSize = size;
    addTearDown(view.resetPhysicalSize);
    addTearDown(view.resetDevicePixelRatio);
    await pumpWidget(const ResQLink());
    await pump(const Duration(seconds: 2));
    await pumpAndSettle();
    if (skip) {
      await hitLabel('Skip');
    }
  }

  Future<void> hitLabel(String text, {bool contains = false}) async {
    final target =
        (contains ? find.textContaining(text) : find.text(text)).last;
    expect(target, findsOneWidget, reason: 'Expected $text');
    await ensureVisible(target);
    await pumpAndSettle();
    await tap(target);
    await pumpAndSettle();
    expect(takeException(), isNull, reason: 'After $text');
  }

  Future<void> login(Role role) async {
    await hitLabel(role.label);
    await hitLabel('Login');
    expect(find.text('Home'), findsOneWidget);
  }

  Future<void> swap() async => hitLabel(
    find.text('Switch role').evaluate().isEmpty ? 'Roles' : 'Switch role',
  );
}

void main() {
  for (final size in const [
    Size(320, 568),
    Size(393, 852),
    Size(800, 360),
    Size(840, 1180),
  ]) {
    testWidgets('All roles with empty login and registration at $size', (
      t,
    ) async {
      await t.start(size, skip: false);
      await t.hitLabel('Next');
      await t.hitLabel('Previous');
      await t.hitLabel('Next');
      await t.hitLabel('Next');
      await t.hitLabel('Get started');
      for (final r in Role.values) {
        await t.login(r);
        await t.hitLabel('Activity');
        await t.hitLabel('Closed');
        await t.hitLabel('Profile');
        await t.hitLabel('Edit profile');
        await t.hitLabel('Next');
        await t.hitLabel('Save changes');
        await t.pumpAndSettle(const Duration(seconds: 3));
        await t.hitLabel('Sign out');
        await t.hitLabel('Create an account');
        await t.hitLabel('Register');
        await t.hitLabel('Next');
        await t.hitLabel('Finish profile');
        await t.hitLabel('Start using ResQLink');
        await t.swap();
      }
    });
  }
  testWidgets('Ambulance from patient to driver to patient', (t) async {
    await t.start(const Size(360, 740));
    await t.login(Role.patient);
    await t.hitLabel('Request ambulance');
    await t.hitLabel('Confirm pickup');
    await t.hitLabel('Back to home');
    await t.swap();
    await t.login(Role.driver);
    await t.hitLabel('RQ-1025', contains: true);
    await t.hitLabel('Accept trip');
    await t.hitLabel('Arrive at pickup');
    await t.hitLabel('Start trip');
    await t.hitLabel('Complete trip');
    await t.hitLabel('Back to home');
    await t.swap();
    await t.login(Role.patient);
    await t.hitLabel('Activity');
    await t.hitLabel('Closed');
    expect(find.textContaining('Trip complete  •  RQ-1025'), findsOneWidget);
  });
  testWidgets('Blood request, donor offer, inventory and cancellation', (
    t,
  ) async {
    await t.start(const Size(320, 568));
    await t.login(Role.patient);
    await t.hitLabel('Find blood');
    await t.hitLabel('Request blood');
    await t.hitLabel('Back to home');
    await t.swap();
    await t.login(Role.donor);
    await t.hitLabel('RQ-1025', contains: true);
    await t.hitLabel('Offer to donate');
    await t.hitLabel('Back to home');
    await t.swap();
    await t.login(Role.bank);
    await t.hitLabel('RQ-1025', contains: true);
    expect(find.text('Sana Malik'), findsOneWidget);
    await t.hitLabel('Reserve units');
    await t.hitLabel('Mark ready');
    await t.hitLabel('Back to home');
    await t.hitLabel('Manage inventory');
    expect(find.text('17 units'), findsOneWidget);
    await t.hitLabel('B+');
    await t.tap(find.byTooltip('Increase'));
    await t.pumpAndSettle();
    await t.hitLabel('Save stock');
    expect(find.text('18 units'), findsOneWidget);
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();
    await t.swap();
    await t.login(Role.patient);
    await t.hitLabel('RQ-1025', contains: true);
    await t.hitLabel('Cancel request');
    await t.hitLabel('Cancel request');
    expect(find.text('Request cancelled'), findsOneWidget);
  });
  testWidgets('Password preview, chat and admin member review', (t) async {
    await t.start(const Size(360, 640));
    await t.hitLabel('Patient');
    await t.hitLabel('Forgot password?');
    await t.hitLabel('Reset password');
    await t.hitLabel('Back to login');
    await t.hitLabel('Login');
    await t.hitLabel('Health assistant');
    await t.hitLabel('Donate');
    expect(find.textContaining('Open Voluntary Donor'), findsOneWidget);
    await t.hitLabel('Clear chat');
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();
    await t.swap();
    await t.login(Role.admin);
    await t.hitLabel('Manage members');
    await t.enterText(find.byType(TextField), 'Sana');
    await t.pumpAndSettle();
    await t.hitLabel('Sana Malik');
    await t.hitLabel('Suspend member');
    await t.hitLabel('Suspend');
    await t.hitLabel('Restore member');
    await t.hitLabel('Restore');
    expect(find.text('Active'), findsOneWidget);
  });
  testWidgets('Sample registration is visible to admin and resettable', (
    t,
  ) async {
    await t.start(const Size(360, 720));
    await t.hitLabel('Voluntary Donor');
    await t.hitLabel('Create an account');
    await t.enterText(find.byType(TextField).first, 'Test Donor');
    await t.hitLabel('Register');
    await t.hitLabel('Next');
    await t.hitLabel('A+');
    await t.hitLabel('Finish profile');
    await t.hitLabel('Start using ResQLink');
    expect(find.text('Hello, Test'), findsOneWidget);
    await t.swap();
    await t.login(Role.admin);
    await t.hitLabel('Manage members');
    await t.hitLabel('Test Donor');
    expect(find.text('A+'), findsOneWidget);
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();
    await t.hitLabel('Profile');
    await t.hitLabel('Reset demo');
    await t.hitLabel('Reset');
    await t.login(Role.donor);
    expect(find.text('Hello, Sana'), findsOneWidget);
  });
}
