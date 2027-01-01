import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqlink/presentation/views/assistant_view.dart';
import 'package:resqlink/presentation/views/case_views.dart';
import 'package:resqlink/presentation/views/patient_view.dart';
import 'package:resqlink/presentation/views/profile_view.dart';
import 'package:resqlink/presentation/views/role_homes.dart';
import 'app_test.dart' show settle;
import 'fakes.dart';

/// N06: every screen fits a small phone, also with enlarged text. A layout
/// overflow is an exception, so it fails the test.
void main() {
  const sizes = {'360 px': (360.0, 1.0), '360 px, text at 200%': (360.0, 2.0), '412 px': (412.0, 1.0)};

  Future<void> show(WidgetTester t, TestApp app, (double, double) size, [Widget? page]) async {
    t.view.physicalSize = Size(size.$1, 740);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = size.$2;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(app.widget);
    await settle(t);
    if (page != null) {
      Navigator.of(
        t.element(find.byType(Scaffold).first),
      ).push(MaterialPageRoute<void>(builder: (_) => page));
      await settle(t);
    }
    app.driver.stop();
  }

  for (final MapEntry(key: name, value: size) in sizes.entries) {
    group(name, () {
      for (final role in ['patient', 'donor', 'driver', 'bank']) {
        testWidgets('$role: home, activity, alerts and profile', (t) async {
          await show(t, TestApp(accountJson(role)), size);
          for (final tab in ['Activity', 'Alerts', 'Profile']) {
            await t.tap(find.text(tab).last);
            await settle(t);
          }
        });
        testWidgets(
          '$role: first details',
          (t) => show(t, TestApp(accountJson(role, complete: false)), size),
        );
      }
      testWidgets('signed out', (t) => show(t, TestApp(), size));
      testWidgets('email check', (t) => show(t, TestApp(accountJson('patient', verified: false)), size));
      testWidgets(
        'hospital staff are sent to the website',
        (t) => show(t, TestApp(accountJson('hospital')), size),
      );
      testWidgets(
        'driver offer',
        (t) => show(t, TestApp(accountJson('driver'))..care.tripState = 'offered', size),
      );
      testWidgets(
        'bank waiting for a check',
        (t) => show(t, TestApp(accountJson('bank'))..care.bankStatus = 'pending', size),
      );
      final pages = <String, Widget>{
        'ambulance form': const AmbulanceForm(),
        'find blood': const FindBlood(),
        'ask donors': const AskDonors(),
        'assistant': const AssistantView(),
        'edit profile': const EditProfile(),
        'donor request': const DonorRequestView('DR-1001'),
        'add stock': const AddStock(),
      };
      for (final MapEntry(:key, :value) in pages.entries) {
        testWidgets(
          key,
          (t) => show(t, TestApp(accountJson(key == 'add stock' ? 'bank' : 'patient')), size, value),
        );
      }
      testWidgets('trip, in every state', (t) async {
        for (final state in [
          'searching',
          'assigned',
          'at_pickup',
          'on_the_way',
          'completed',
          'cancelled',
          'no_vehicle',
        ]) {
          await show(
            t,
            TestApp(accountJson('patient'))..care.tripState = state,
            size,
            const TripView('RQ-1001'),
          );
          await t.pumpWidget(const SizedBox());
        }
      });
      testWidgets('order, in every state, for patient and bank', (t) async {
        for (final role in ['patient', 'bank']) {
          for (final state in [
            'awaiting_payment',
            'paid',
            'confirmed',
            'fulfilled',
            'refund_pending',
            'refunded',
            'closed_unpaid',
          ]) {
            await show(
              t,
              TestApp(accountJson(role))..care.orderState = state,
              size,
              const OrderView('OR-1001'),
            );
            await t.pumpWidget(const SizedBox());
          }
        }
      });
    });
  }
}
