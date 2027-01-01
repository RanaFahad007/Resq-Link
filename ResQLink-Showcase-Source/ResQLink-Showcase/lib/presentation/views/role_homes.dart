import 'dart:async';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/entry_field.dart';
import '../../domain/entities/entities.dart';
import '../../domain/repositories/repositories.dart';
import '../app_scope.dart';
import 'assistant_view.dart';
import 'auth_view.dart';
import 'case_views.dart';
import 'common.dart';
import 'patient_view.dart';
import 'profile_view.dart';

Widget _greeting(BuildContext context) {
  final account = AppScope.of(context).session.account!;
  return Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        statusBadge(account.role.label, roleColor(account.role)),
        AppSpacing.small,
        txt('Hello, ${account.firstName}', 28, AppColors.ink, 8),
      ],
    ),
  );
}

Widget tripTile(BuildContext context, Trip t) => infoTile(
  t.delivery ? Icons.local_shipping_rounded : Icons.airport_shuttle_rounded,
  AppColors.blue,
  t.delivery ? 'Blood delivery' : 'Ambulance to ${t.destination.address.split(',').first}',
  '${t.label}\n${t.id}, ${showWhen(t.createdAt)}',
  () => open<void>(context, TripView(t.id)),
);
Widget orderTile(BuildContext context, BloodOrder o, {bool bank = false}) => infoTile(
  Icons.water_drop_rounded,
  AppColors.red,
  '${showGroup(o.group)}, ${units(o.units)}',
  '${o.label}\n${bank ? o.patientName : o.bankName}\n${o.id}, ${showWhen(o.createdAt)}',
  () => open<void>(context, OrderView(o.id)),
);
Widget donorTile(BuildContext context, DonorRequest r) => infoTile(
  Icons.volunteer_activism_rounded,
  AppColors.violet,
  'Donors for ${showGroup(r.group)}',
  '${r.label}, ${r.accepted} accepted\n${r.id}, ${showWhen(r.createdAt)}',
  () => open<void>(context, DonorRequestView(r.id)),
);

typedef PatientCases = ({List<Trip> trips, List<BloodOrder> orders, List<DonorRequest> requests});
Future<PatientCases> loadCases(CareRepository care) async {
  final (trips, orders, requests) = await (care.trips(), care.orders(), care.donorRequests()).wait
      .onError<ParallelWaitError>(
        (e, _) => throw [
          (e.errors as (AsyncError?, AsyncError?, AsyncError?)).$1,
          (e.errors as (AsyncError?, AsyncError?, AsyncError?)).$2,
          (e.errors as (AsyncError?, AsyncError?, AsyncError?)).$3,
        ].nonNulls.first.error,
      );
  return (trips: trips, orders: orders, requests: requests);
}

class PatientHome extends StatelessWidget {
  const PatientHome({super.key});

  @override
  Widget build(BuildContext context) => LivePage<PatientCases>(
    load: loadCases,
    watch: const {'trip', 'order', 'payment', 'donorRequest'},
    builder: (context, data, _) {
      final active = [
        for (final t in data.trips.where((t) => t.open && !t.delivery)) tripTile(context, t),
        for (final o in data.orders.where((o) => o.open)) orderTile(context, o),
        for (final r in data.requests.where((r) => r.open)) donorTile(context, r),
      ];
      return [
        _greeting(context),
        bannerCard(
          'Ambulance',
          'Need to reach a hospital?',
          'The nearest free ambulance is asked first, and you follow it on the map.',
          Icons.airport_shuttle_rounded,
          button: primaryAction('Request ambulance', () => open<void>(context, const AmbulanceForm())),
        ),
        if (active.isNotEmpty) ...[sectionHeader('In progress'), ...active],
        sectionHeader('More services'),
        infoTile(
          Icons.water_drop_rounded,
          AppColors.red,
          'Find blood',
          'Compare verified blood banks',
          () => open<void>(context, const FindBlood()),
        ),
        infoTile(
          Icons.volunteer_activism_rounded,
          AppColors.violet,
          'Ask donors',
          'Reach compatible donors near a hospital',
          () => open<void>(context, const AskDonors()),
        ),
        infoTile(
          Icons.smart_toy_rounded,
          AppColors.blue,
          'Assistant',
          'Ask how a service works',
          () => open<void>(context, const AssistantView()),
        ),
      ];
    },
  );
}

/// Counts down to [until], then calls [onDone] once.
class Countdown extends StatefulWidget {
  const Countdown(this.until, this.onDone, {super.key});
  final DateTime until;
  final VoidCallback onDone;
  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  late final Timer _timer;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_done && DateTime.now().isAfter(widget.until)) {
        _done = true;
        widget.onDone();
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      txt('Answer within ${countdown(widget.until.difference(DateTime.now()))}', 15, AppColors.red, 8);
}

class DonorHome extends StatelessWidget {
  const DonorHome({super.key});

  @override
  Widget build(BuildContext context) => LivePage<DonorBoard>(
    load: (care) => care.donorBoard(),
    watch: const {'donorRequest', 'user'},
    builder: (context, board, reload) {
      final scope = AppScope.of(context);
      final me = scope.session.account!;
      final on = me.profile['available'] != false;
      final waiting = board.offers.where((o) => o.waiting).toList();
      final active = board.offers.where((o) => o.active).toList();
      Future<void> answer(DonationOffer o, bool yes) async {
        await scope.care.answerOffer(o.id, yes);
        await reload();
      }

      return [
        _greeting(context),
        bannerCard(
          'Donor card',
          showGroup(me.text('bloodGroup')),
          board.issues.isEmpty
              ? (on ? 'You can receive donation requests.' : 'You are not receiving requests.')
              : 'You will not receive requests yet.',
          Icons.water_drop_rounded,
          color: AppColors.violet,
        ),
        AppSpacing.space,
        panelCard([
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            activeTrackColor: AppColors.teal,
            title: txt('Ready to donate', 16, AppColors.ink, 8),
            subtitle: desc('Turn off when you cannot donate.'),
            onChanged: (v) => attempt(context, () async {
              await scope.session.saveProfile({'available': v});
              await reload();
            }),
          ),
        ], pad: 12),
        if (board.issues.isNotEmpty) ...[
          AppSpacing.small,
          for (final issue in board.issues) note(issue, color: const Color(0xffa76a00)),
          textLink('Update my donor details', () async {
            await open<void>(context, const EditProfile());
            await reload();
          }),
        ],
        sectionHeader('Requests for you'),
        if (waiting.isEmpty)
          desc('No request is waiting. We alert you when someone nearby needs your blood group.'),
        for (final o in waiting)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: panelCard([
              Countdown(o.expiresAt, reload),
              AppSpacing.small,
              txt('${o.urgent ? 'Urgent: ' : ''}${showGroup(o.group)} blood needed', 18, AppColors.ink, 8),
              desc('${o.place.address}, ${km(o.distanceKm)} away'),
              AppSpacing.small,
              desc('If you accept, the person who asked will see your name and phone number.'),
              Act('Accept', () => answer(o, true), icon: Icons.check_rounded, color: AppColors.teal),
              Act(
                'Decline',
                () => answer(o, false),
                icon: Icons.close_rounded,
                quiet: true,
                color: AppColors.muted,
              ),
            ]),
          ),
        if (active.isNotEmpty) sectionHeader('You accepted'),
        for (final o in active)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: panelCard([
              txt('Donate at ${o.place.address.split(',').first}', 17, AppColors.ink, 8),
              desc('${o.place.address}\nRequest ${o.requestId}'),
              if (o.requesterPhone != null)
                callButton(context, o.requesterName ?? 'the requester', o.requesterPhone!),
              _directions(context, o.place),
            ]),
          ),
      ];
    },
  );
}

Widget _directions(BuildContext context, Place to) => Align(
  alignment: Alignment.centerLeft,
  child: TextButton.icon(
    icon: const Icon(Icons.directions_rounded),
    label: const Text('Directions'),
    onPressed: () async {
      final ok = await launchUrl(
        Uri.parse('geo:${to.lat},${to.lng}?q=${to.lat},${to.lng}'),
        mode: LaunchMode.externalApplication,
      ).catchError((_) => false);
      if (!ok && context.mounted) say(context, 'No maps app was found on this phone.', bad: true);
    },
  ),
);

typedef DriverBoard = ({Vehicle? vehicle, List<Trip> trips});

class DriverHome extends StatelessWidget {
  const DriverHome({super.key});

  @override
  Widget build(BuildContext context) => LivePage<DriverBoard>(
    load: (care) async {
      final vehicle = await care.vehicle();
      return (vehicle: vehicle, trips: await care.trips());
    },
    watch: const {'trip', 'vehicle'},
    builder: (context, board, reload) {
      final scope = AppScope.of(context);
      final vehicle = board.vehicle;
      final offers = board.trips.where((t) => t.state == 'offered').toList();
      final current = board.trips.where((t) => t.moving).firstOrNull;
      final busy = vehicle?.status == 'busy';
      final on = vehicle != null && vehicle.status != 'offline';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (current != null) {
          scope.driver.share(current.id);
        } else if (scope.driver.sharing) {
          scope.driver.stop();
        }
      });
      return [
        _greeting(context),
        if (vehicle == null)
          note(
            'An administrator must assign a vehicle to you before you can take trips.',
            color: const Color(0xffa76a00),
          )
        else ...[
          bannerCard(
            vehicle.courier ? 'Courier' : 'Ambulance',
            vehicle.plate,
            busy
                ? 'On a trip'
                : on
                ? 'On duty, waiting for a trip'
                : 'Off duty',
            Icons.airport_shuttle_rounded,
          ),
          AppSpacing.space,
          panelCard([
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: on,
              activeTrackColor: AppColors.teal,
              title: txt('On duty', 16, AppColors.ink, 8),
              subtitle: desc(
                busy ? 'Finish your trip first.' : 'Trips are offered to the nearest driver on duty.',
              ),
              onChanged: busy
                  ? null
                  : (v) => attempt(context, () async {
                      final at = v ? await scope.location.current() : null;
                      await scope.care.setDuty(v, lat: at?.lat, lng: at?.lng);
                      await reload();
                    }),
            ),
          ], pad: 12),
        ],
        for (final t in offers) ...[
          sectionHeader('New trip'),
          panelCard([
            if (t.offerExpires != null) Countdown(t.offerExpires!, reload),
            AppSpacing.small,
            dataRow('From', t.pickup.address),
            dataRow('To', t.destination.address),
            if (t.offerKm != null) dataRow('Distance to pickup', km(t.offerKm!)),
            Act(
              'Accept trip',
              () async {
                await scope.care.answerTrip(t.id, true);
                await reload();
              },
              icon: Icons.check_rounded,
              color: AppColors.teal,
            ),
            Act(
              'Decline',
              () async {
                await scope.care.answerTrip(t.id, false);
                await reload();
              },
              icon: Icons.close_rounded,
              quiet: true,
              color: AppColors.muted,
            ),
          ]),
        ],
        if (current != null) ...[sectionHeader('Your trip'), _CurrentTrip(current, reload)],
        if (vehicle != null && offers.isEmpty && current == null) ...[
          sectionHeader('Trips'),
          desc(on ? 'Waiting for a trip. Keep the app open.' : 'Go on duty to receive trips.'),
        ],
      ];
    },
  );
}

class _CurrentTrip extends StatelessWidget {
  const _CurrentTrip(this.trip, this.reload);
  final Trip trip;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final driver = scope.driver;
    final (to, label) = switch (trip.state) {
      'assigned' => ('at_pickup', 'I am at the pickup'),
      'at_pickup' => (
        'on_the_way',
        trip.delivery ? 'I have the blood, leaving now' : 'Patient is on board, leaving now',
      ),
      _ => ('completed', trip.delivery ? 'Delivered' : 'We have arrived'),
    };
    final next = trip.state == 'assigned' ? trip.pickup : trip.destination;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListenableBuilder(
          listenable: driver,
          builder: (context, _) => driver.error.isNotEmpty
              ? note(
                  '${driver.error}${driver.waiting > 0 ? ' (${driver.waiting} waiting)' : ''}',
                  color: AppColors.red,
                  icon: Icons.signal_wifi_off_rounded,
                )
              : note(
                  driver.last == null
                      ? 'Finding your location.'
                      : 'Sharing your location. Last sent ${showTime(driver.last!.at)}.',
                  color: AppColors.teal,
                  icon: Icons.my_location_rounded,
                ),
        ),
        ListenableBuilder(
          listenable: driver,
          builder: (context, _) => driver.error.isNotEmpty && !driver.sharing
              ? Act(
                  'Share my location',
                  () async => driver.share(trip.id),
                  icon: Icons.my_location_rounded,
                  quiet: true,
                  color: AppColors.blue,
                )
              : const SizedBox(),
        ),
        TripMap(trip),
        AppSpacing.small,
        panelCard([
          txt(trip.label, 18, AppColors.ink, 8),
          dataRow(trip.delivery ? 'For' : 'Patient', trip.patientName),
          dataRow('Pickup', trip.pickup.address),
          dataRow('Destination', trip.destination.address),
          _directions(context, next),
        ]),
        Act(
          label,
          () async {
            await driver.flush();
            await scope.care.advanceTrip(trip.id, to);
            await reload();
          },
          icon: Icons.check_rounded,
          color: AppColors.teal,
        ),
      ],
    );
  }
}

typedef BankBoard = ({BloodBank? bank, Stock? stock, List<BloodOrder> orders});

class BankHome extends StatelessWidget {
  const BankHome({super.key});

  @override
  Widget build(BuildContext context) => LivePage<BankBoard>(
    load: (care) async {
      final stock = await care.stock();
      return (
        bank: stock.bank,
        stock: stock,
        orders: stock.bank.status == 'verified' ? await care.orders() : <BloodOrder>[],
      );
    },
    watch: const {'stock', 'order', 'bank'},
    builder: (context, board, reload) {
      final bank = board.bank!;
      final stock = board.stock!;
      if (bank.status != 'verified') {
        return [
          _greeting(context),
          note(
            bank.status == 'pending'
                ? 'An administrator is checking the licence of ${bank.name}. You can add stock and take orders after that.'
                : '${bank.name} was not approved. ${bank.reason ?? ''}',
            color: const Color(0xffa76a00),
          ),
        ];
      }
      final total = stock.summary.fold<int>(0, (n, s) => n + s.available);
      final low = stock.summary.where((s) => s.status != 'ok').map((s) => showGroup(s.group)).join(', ');
      final todo = board.orders.where((o) => const {'paid', 'confirmed'}.contains(o.state)).toList();
      return [
        _greeting(context),
        bannerCard(
          bank.name,
          '${units(total)} available',
          low.isEmpty ? 'Every group has enough stock.' : 'Low or out: $low',
          Icons.local_hospital_rounded,
          color: AppColors.teal,
          button: primaryAction(
            'Add stock',
            () async {
              await open<void>(context, const AddStock());
              await reload();
            },
            Icons.add_rounded,
            AppColors.ink,
          ),
        ),
        sectionHeader('Orders to handle'),
        if (todo.isEmpty) desc('No paid order is waiting.'),
        for (final o in todo) orderTile(context, o, bank: true),
        sectionHeader('Stock'),
        panelCard([
          for (final s in stock.summary)
            dataRow(
              '${showGroup(s.group)}${s.nextExpiry == null ? '' : ', until ${showDay(s.nextExpiry!)}'}',
              s.available == 0 ? 'None' : units(s.available),
            ),
        ]),
        AppSpacing.small,
        desc('Payments, refunds, reports and the demand forecast are on the blood bank website.'),
      ];
    },
  );
}

class AddStock extends StatefulWidget {
  const AddStock({super.key});
  @override
  State<AddStock> createState() => _AddStockState();
}

class _AddStockState extends State<AddStock> {
  final _form = GlobalKey<FormState>();
  final _units = TextEditingController();
  final _fee = TextEditingController();
  String _group = 'A+';
  DateTime? _expiry;

  @override
  void dispose() {
    _units.dispose();
    _fee.dispose();
    super.dispose();
  }

  static String? _whole(String v, int least, int most) {
    final n = int.tryParse(v);
    return n == null || n < least || n > most ? 'Enter a number from $least to $most.' : null;
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: AppPage(
      title: 'Add stock',
      children: [
        sectionHeader('Blood group'),
        groupPicker(_group, (g) => setState(() => _group = g)),
        AppSpacing.space,
        EntryField(
          label: 'Units',
          controller: _units,
          keyboard: TextInputType.number,
          check: (v) => _whole(v, 1, 999),
        ),
        EntryField(
          label: 'Fee per unit (Rs)',
          controller: _fee,
          keyboard: TextInputType.number,
          check: (v) => _whole(v, 0, 100000),
        ),
        infoTile(
          Icons.event_rounded,
          AppColors.teal,
          _expiry == null ? 'Choose expiry date' : 'Expires ${showDay(_expiry!)}',
          '',
          () async {
            final now = DateTime.now();
            final picked = await showDatePicker(
              context: context,
              firstDate: now.add(const Duration(days: 1)),
              lastDate: now.add(const Duration(days: 730)),
              initialDate: _expiry ?? now.add(const Duration(days: 35)),
            );
            if (picked != null) setState(() => _expiry = picked);
          },
        ),
        Act(
          'Add to stock',
          () async {
            if (!_form.currentState!.validate()) return;
            if (_expiry == null) throw const Failure('Choose the expiry date.');
            await AppScope.of(context).care.addLot(
              _group,
              int.parse(_units.text.trim()),
              isoDay(_expiry!),
              int.parse(_fee.text.trim()),
            );
            if (!context.mounted) return;
            say(context, 'Stock added.');
            Navigator.pop(context);
          },
          icon: Icons.add_rounded,
          color: AppColors.teal,
        ),
      ],
    ),
  );
}

/// Past and current cases for whoever is signed in.
class ActivityTab extends StatelessWidget {
  const ActivityTab({super.key});

  @override
  Widget build(BuildContext context) {
    final role = AppScope.of(context).session.account!.role;
    List<Widget> page(List<Widget> items) => [
      pageTitle('Activity', 'Newest first.'),
      if (items.isEmpty) desc('Nothing here yet.'),
      ...items,
    ];
    return switch (role) {
      AppRole.patient => LivePage<PatientCases>(
        load: loadCases,
        watch: const {'trip', 'order', 'payment', 'donorRequest'},
        builder: (context, d, _) {
          final all = [
            for (final t in d.trips.where((t) => !t.delivery)) (t.createdAt, tripTile(context, t)),
            for (final o in d.orders) (o.createdAt, orderTile(context, o)),
            for (final r in d.requests) (r.createdAt, donorTile(context, r)),
          ]..sort((a, b) => b.$1.compareTo(a.$1));
          return page([for (final (_, tile) in all) tile]);
        },
      ),
      AppRole.donor => LivePage<DonorBoard>(
        load: (care) => care.donorBoard(),
        watch: const {'donorRequest'},
        builder: (context, d, _) => page([
          for (final o in d.offers)
            infoTile(
              Icons.water_drop_rounded,
              AppColors.violet,
              '${showGroup(o.group)} at ${o.place.address.split(',').first}',
              '${o.label}\n${o.requestId}, ${showWhen(o.createdAt)}',
            ),
        ]),
      ),
      AppRole.driver => LivePage<List<Trip>>(
        load: (care) => care.trips(),
        watch: const {'trip'},
        builder: (context, d, _) => page([for (final t in d) tripTile(context, t)]),
      ),
      _ => LivePage<List<BloodOrder>>(
        load: (care) => care.orders(),
        watch: const {'order'},
        builder: (context, d, _) => page([for (final o in d) orderTile(context, o, bank: true)]),
      ),
    };
  }
}
