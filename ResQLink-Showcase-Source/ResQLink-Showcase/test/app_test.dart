import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqlink/core/format.dart';
import 'package:resqlink/domain/entities/entities.dart';
import 'package:resqlink/domain/repositories/repositories.dart';
import 'package:resqlink/presentation/viewmodels/driver_view_model.dart';
import 'fakes.dart';

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

Future<void> tapText(WidgetTester t, String text) async {
  final target = find.text(text).last;
  await t.ensureVisible(target);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(target);
  await settle(t);
}

void main() {
  group('session (FR01)', () {
    testWidgets('a stored session opens the home screen without signing in', (t) async {
      await t.pumpWidget(TestApp(accountJson('patient')).widget);
      await settle(t);
      expect(find.text('Hello, Areeba'), findsOneWidget);
    });

    testWidgets('a suspended member is refused and told why', (t) async {
      final app = TestApp()
        ..auth.failure = const Failure(
          'This account is suspended. Contact ResQLink support.',
          code: 'suspended',
          status: 403,
        );
      await t.pumpWidget(app.widget);
      await settle(t);
      expect(find.text('Hello, Areeba'), findsNothing);
      await t.enterText(find.widgetWithText(TextFormField, 'Email address'), 'a@example.com');
      await t.enterText(find.widgetWithText(TextFormField, 'Password'), 'whatever1');
      await tapText(t, 'Sign in');
      expect(find.textContaining('This account is suspended'), findsWidgets);
    });

    testWidgets('a member suspended while using the app is signed out at once', (t) async {
      final app = TestApp(accountJson('patient'));
      await t.pumpWidget(app.widget);
      await settle(t);
      await tapText(t, 'Find blood');
      app.auth.failure = const Failure(
        'This account is suspended. Contact ResQLink support.',
        code: 'suspended',
        status: 403,
      );
      app.live.emit('disconnected', {'byServer': true});
      await settle(t);
      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.textContaining('This account is suspended'), findsOneWidget);
    });

    testWidgets('a lost connection keeps the member signed in', (t) async {
      final app = TestApp(accountJson('patient'));
      await t.pumpWidget(app.widget);
      await settle(t);
      app.auth.failure = const Failure('Cannot reach ResQLink.', code: 'offline');
      app.live.emit('disconnected', {'byServer': true});
      await settle(t);
      expect(find.text('Hello, Areeba'), findsOneWidget);
    });

    testWidgets('register, verify with the emailed code, then add details', (t) async {
      final app = TestApp()..auth.token = null;
      await t.pumpWidget(app.widget);
      await settle(t);
      await tapText(t, 'New here? Create an account');
      await tapText(t, 'Voluntary donor');
      await t.enterText(find.widgetWithText(TextFormField, 'Full name'), 'Areeba Khan');
      await t.enterText(find.widgetWithText(TextFormField, 'Email address'), 'areeba@example.com');
      await t.enterText(find.widgetWithText(TextFormField, 'Phone number'), '03001234567');
      await t.enterText(find.widgetWithText(TextFormField, 'Password'), 'longenough');
      app.auth.token = 'token';
      await tapText(t, 'Create account');
      expect(find.textContaining('Use international format'), findsOneWidget);
      expect(app.auth.saved, isNull);
      await t.enterText(find.widgetWithText(TextFormField, 'Phone number'), '+923001234567');
      await tapText(t, 'Create account');
      expect(app.auth.saved!['role'], 'donor');
      await t.enterText(find.widgetWithText(TextFormField, '6-digit code'), '000000');
      await tapText(t, 'Verify email');
      expect(find.textContaining('That code is wrong'), findsOneWidget);
      await t.enterText(find.widgetWithText(TextFormField, '6-digit code'), '123456');
      await tapText(t, 'Verify email');
      expect(find.text('Almost done'), findsOneWidget);
    });
  });

  group('patient', () {
    testWidgets('requests an ambulance and lands on the live trip (FR06)', (t) async {
      final app = TestApp(accountJson('patient'))..care.empty = true;
      await t.pumpWidget(app.widget);
      await settle(t);
      await tapText(t, 'Request ambulance');
      await tapText(t, 'Request ambulance');
      expect(find.text('Choose a hospital.'), findsOneWidget);
      await tapText(t, 'City General Hospital');
      await tapText(t, 'Request ambulance');
      expect(app.care.calls, contains('ambulance h1 31.48'));
      expect(find.text('Finding a driver'), findsOneWidget);
    });

    testWidgets('compares banks, then offers donors when none can supply (FR03)', (t) async {
      final app = TestApp(accountJson('patient'))..care.empty = true;
      await t.pumpWidget(app.widget);
      await settle(t);
      await tapText(t, 'Find blood');
      await tapText(t, 'AB−');
      await tapText(t, 'Compare blood banks');
      expect(app.care.calls.last, 'search AB- 1 false');
      expect(find.text('Lahore Blood Centre'), findsOneWidget);
      app.care.noBanks = true;
      await tapText(t, 'Search a wider area');
      expect(app.care.calls.last, 'search AB- 1 true');
      expect(find.text('Ask nearby donors'), findsOneWidget);
    });

    testWidgets('pays in the test gateway and sees a receipt (FR08)', (t) async {
      final app = TestApp(accountJson('patient'))..care.orderState = 'awaiting_payment';
      await t.pumpWidget(app.widget);
      await settle(t);
      await tapText(t, 'AB−, 2 units');
      await tapText(t, 'Pay Rs 13,600');
      expect(find.textContaining('TEST ONLY'), findsOneWidget);
      await tapText(t, 'Approve payment');
      expect(app.care.calls, contains('pay succeeded'));
      expect(find.text('RC-90001'), findsOneWidget);
    });

    testWidgets('an urgent question shows the emergency number and a request button (FR11)', (t) async {
      await t.pumpWidget(TestApp(accountJson('patient')).widget);
      await settle(t);
      await tapText(t, 'Assistant');
      await t.enterText(find.byType(TextField), 'he is unconscious');
      await t.tap(find.byTooltip('Send'));
      await settle(t);
      expect(find.text('Call 1122'), findsOneWidget);
      await tapText(t, 'Request an ambulance');
      expect(find.text('Where is the patient?'), findsOneWidget);
    });
  });

  testWidgets('a live alert with a button closes by itself', (t) async {
    final app = TestApp(accountJson('patient'));
    await t.pumpWidget(app.widget);
    await settle(t);
    app.live.emit('notification', {
      'id': 'n1',
      'title': 'Driver assigned',
      'body': 'LEA-1122',
      'entity': 'trip',
      'entityId': 'RQ-1001',
      'read': false,
      'createdAt': '2027-01-01T10:00:00.000Z',
    });
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Driver assigned. LEA-1122'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);
    for (var i = 0; i < 9; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    expect(find.text('Driver assigned. LEA-1122'), findsNothing);
  });

  testWidgets('a donor accepts a request (FR05)', (t) async {
    final app = TestApp(accountJson('donor'));
    await t.pumpWidget(app.widget);
    await settle(t);
    await tapText(t, 'Accept');
    expect(app.care.calls, contains('offer o-sent true'));
  });

  testWidgets('a driver accepts a trip, then shares location and records arrival (FR06-07)', (t) async {
    final app = TestApp(accountJson('driver'))..care.tripState = 'offered';
    await t.pumpWidget(app.widget);
    await settle(t);
    app.care.tripState = 'assigned';
    await tapText(t, 'Accept trip');
    expect(app.care.calls, contains('answerTrip true'));
    expect(app.driver.sharing, isTrue);
    app.location.fixes.add(LocationFix(31.49, 74.32, DateTime.now()));
    await settle(t);
    expect(app.care.sent, hasLength(1));
    await tapText(t, 'I am at the pickup');
    expect(app.care.calls, contains('advance at_pickup'));
    app.driver.stop();
  });

  test('positions recorded offline are sent in order on reconnection (N04)', () async {
    final app = TestApp();
    final vm = DriverViewModel(app.care, app.location, retryAfter: const Duration(milliseconds: 30));
    final start = DateTime.utc(2027);
    app.care.fixFailure = const Failure('offline', code: 'offline');
    vm.share('RQ-1001');
    for (var i = 0; i < 450; i++) {
      app.location.fixes.add(LocationFix(31.5 + i / 10000, 74.3, start.add(Duration(seconds: i))));
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(app.care.sent, isEmpty);
    expect(vm.waiting, 450);
    expect(vm.error, contains('will be sent'));
    app.care.fixFailure = null;
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(app.care.sent, hasLength(450));
    expect(
      [for (final f in app.care.sent) f.at],
      [for (var i = 0; i < 450; i++) start.add(Duration(seconds: i))],
    );
    expect(vm.error, isEmpty);
    vm.dispose();
  });

  test('sharing resumes by itself after the location is lost, and keeps unsent positions', () async {
    final app = TestApp();
    final vm = DriverViewModel(app.care, app.location, retryAfter: const Duration(milliseconds: 30));
    final start = DateTime.utc(2027);
    app.care.fixFailure = const Failure('offline', code: 'offline');
    vm.share('RQ-1001');
    app.location.fixes.add(LocationFix(31.5, 74.3, start));
    await Future<void>.delayed(const Duration(milliseconds: 5));
    app.location.fixes.addError(StateError('no satellites'));
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(vm.sharing, isFalse);
    expect(vm.waiting, 1);
    app.care.fixFailure = null;
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(vm.sharing, isTrue);
    app.location.fixes.add(LocationFix(31.6, 74.4, start.add(const Duration(seconds: 9))));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect([for (final f in app.care.sent) f.lat], [31.5, 31.6]);
    expect(vm.error, isEmpty);
    vm.dispose();
  });

  test('positions stop when the server says the trip is over', () async {
    final app = TestApp()
      ..care.fixFailure = const Failure('This trip is not active.', code: 'conflict', status: 409);
    app.driver.share('RQ-1001');
    app.location.fixes.add(LocationFix(31.5, 74.3, DateTime.now()));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(app.driver.sharing, isFalse);
    expect(app.driver.waiting, 0);
  });

  test('times are always sent with three decimals, because the API compares text', () {
    expect(
      LocationFix(1, 2, DateTime.utc(2027, 1, 1, 10, 0, 0, 5, 678)).toJson()['at'],
      '2027-01-01T10:00:00.005Z',
    );
  });

  test('formats', () {
    expect(money(13600), 'Rs 13,600');
    expect(money(1234567), 'Rs 1,234,567');
    expect(money(400), 'Rs 400');
    expect(showGroup('AB-'), 'AB−');
    expect(km(0.84), '840 m');
    expect(countdown(const Duration(minutes: 1, seconds: 5)), '1:05');
  });
}
