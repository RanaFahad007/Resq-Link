import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/entry_field.dart';
import '../../core/widgets/live_map.dart';
import '../../domain/entities/entities.dart';
import '../../domain/repositories/repositories.dart';
import '../app_scope.dart';
import 'common.dart';
import 'patient_view.dart';

List<String> tripSteps(bool delivery) => delivery
    ? const [
        'Requested',
        'Courier is going to the blood bank',
        'At the blood bank',
        'On the way to you',
        'Delivered',
      ]
    : const [
        'Requested',
        'Ambulance is coming',
        'Ambulance has arrived',
        'On the way to hospital',
        'At the hospital',
      ];

/// A trip's map, with the vehicle moving as positions arrive.
class TripMap extends StatefulWidget {
  const TripMap(this.trip, {super.key});
  final Trip trip;
  @override
  State<TripMap> createState() => _TripMapState();
}

class _TripMapState extends State<TripMap> {
  late final StreamSubscription<LiveEvent> _sub;
  late final Timer _clock;
  LocationFix? _fix;
  int? _eta;

  @override
  void initState() {
    super.initState();
    _sub = AppScope.of(context).live.events.listen((e) {
      if (e.name != 'trip:fix' || e.data['tripId'] != widget.trip.id || e.data['fix'] == null) return;
      final fix = LocationFix.fromJson(Json.from(e.data['fix'] as Map));
      if (_fix != null && !fix.at.isAfter(_fix!.at)) return;
      setState(() {
        _fix = fix;
        _eta = (e.data['etaMin'] as num?)?.round();
      });
    });
    _clock = Timer.periodic(const Duration(seconds: 15), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _sub.cancel();
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final stored = trip.lastFix;
    final fix = _fix != null && (stored == null || _fix!.at.isAfter(stored.at)) ? _fix : stored;
    final age = fix == null ? 0 : DateTime.now().difference(fix.at).inMinutes;
    final eta = _eta ?? trip.etaMin;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LiveMap(
          route: trip.route,
          pins: [
            MapPin(
              trip.pickup.lat,
              trip.pickup.lng,
              'Pickup: ${trip.pickup.address}',
              Icons.person_pin_circle_rounded,
            ),
            MapPin(
              trip.destination.lat,
              trip.destination.lng,
              'Destination: ${trip.destination.address}',
              Icons.flag_rounded,
              AppColors.teal,
            ),
            if (fix != null && trip.moving)
              MapPin(fix.lat, fix.lng, trip.plate ?? 'Vehicle', Icons.airport_shuttle_rounded, AppColors.red),
          ],
        ),
        if (trip.moving) ...[
          AppSpacing.small,
          panelCard([
            if (eta != null && trip.state != 'at_pickup')
              txt(
                trip.state == 'assigned' ? 'Pickup in about $eta min' : 'Arrives in about $eta min',
                18,
                AppColors.ink,
                8,
              ),
            desc(
              fix == null
                  ? 'Waiting for the driver’s first location.'
                  : 'Location at ${showTime(fix.at)}. ${trip.onRoad ? 'Time by road, without live traffic.' : 'Time is an estimate.'}',
            ),
            if (age >= 2)
              note(
                'This location is $age minutes old. The driver’s phone may have no signal.',
                color: const Color(0xffa76a00),
                icon: Icons.signal_wifi_off_rounded,
              ),
          ], pad: 14),
        ],
      ],
    );
  }
}

class TripView extends StatelessWidget {
  const TripView(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) => LivePage<TripDetails>(
    title: id,
    load: (care) => care.trip(id),
    watch: const {'trip'},
    builder: (context, data, reload) {
      final trip = data.trip;
      final care = AppScope.of(context).care;
      final canCancel =
          !trip.delivery &&
          const {'searching', 'offered', 'assigned', 'at_pickup', 'no_vehicle'}.contains(trip.state);
      return [
        pageTitle(trip.label, trip.delivery ? 'Blood delivery' : 'Ambulance for ${trip.patientName}'),
        if (trip.state == 'no_vehicle') ...[
          note(
            'Every nearby vehicle is busy or off duty. Call 1122, or try again.',
            color: AppColors.red,
            icon: Icons.warning_amber_rounded,
          ),
          if (!trip.delivery) emergencyCall(context),
          if (!trip.delivery)
            Act(
              'Try again',
              () async {
                await care.retryTrip(id);
                await reload();
              },
              icon: Icons.refresh_rounded,
              quiet: true,
            ),
          AppSpacing.space,
        ],
        if (const {'searching', 'offered'}.contains(trip.state)) ...[
          const LinearProgressIndicator(),
          AppSpacing.space,
        ],
        TripMap(trip),
        if (trip.driverName != null) ...[
          sectionHeader('Driver'),
          panelCard([
            dataRow('Name', trip.driverName!),
            dataRow('Vehicle', trip.plate ?? ''),
            if (trip.moving && (trip.driverPhone ?? '').isNotEmpty)
              callButton(context, 'the driver', trip.driverPhone!),
          ]),
        ],
        if (trip.state != 'cancelled') ...[
          sectionHeader('Progress'),
          progress(tripSteps(trip.delivery), trip.step),
        ],
        sectionHeader('Journey'),
        panelCard([dataRow('From', trip.pickup.address), dataRow('To', trip.destination.address)]),
        if (canCancel)
          Act(
            'Cancel request',
            () async {
              if (!await confirm(
                context,
                'Cancel this ambulance?',
                'The driver will be told not to come.',
                'Cancel request',
              )) {
                return;
              }
              await care.cancelTrip(id);
              await reload();
            },
            icon: Icons.close_rounded,
            quiet: true,
          ),
        history(data.events),
      ];
    },
  );
}

class OrderView extends StatelessWidget {
  const OrderView(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) => LivePage<OrderDetails>(
    title: id,
    load: (care) => care.order(id),
    watch: const {'order', 'payment'},
    builder: (context, data, reload) {
      final scope = AppScope.of(context);
      final order = data.order;
      final pay = data.payment;
      final isBank = scope.session.account?.role == AppRole.bank;
      final steps = order.delivery
          ? const ['Ordered', 'Paid', 'Approved by the bank', 'Out for delivery', 'Delivered']
          : const ['Ordered', 'Paid', 'Ready to collect', 'Collected'];
      final at = switch (order.state) {
        'awaiting_payment' => 1,
        'paid' => 2,
        'confirmed' => order.stage == 'out_for_delivery' ? 4 : 3,
        'fulfilled' => 5,
        _ => 0,
      };
      return [
        pageTitle(order.label, '${showGroup(order.group)}, ${units(order.units)} from ${order.bankName}'),
        if (order.remarks != null) note(order.remarks!),
        if (!isBank && order.state == 'awaiting_payment') ...[
          if (pay.status == 'pending') ...[
            note(
              'Pay before ${order.payBefore == null ? 'the hold ends' : showTime(order.payBefore!)} to keep these units.',
            ),
            Act('Pay ${money(order.amount)}', () async {
              await open<void>(context, TestPayment(pay));
              await reload();
            }, icon: Icons.lock_outline_rounded),
          ] else
            note(
              'The payment provider has not answered yet. Do not pay again. The blood bank is checking it.',
            ),
          Act(
            'Cancel order',
            () async {
              await scope.care.orderAction(id, 'cancel');
              await reload();
            },
            icon: Icons.close_rounded,
            quiet: true,
          ),
          AppSpacing.space,
        ],
        if (at > 0) progress(steps, at - 1 + (at == 5 ? 1 : 0)),
        if (isBank) BankActions(order, reload),
        if (order.tripId != null)
          Act(
            'Track the courier',
            () async {
              await open<void>(context, TripView(order.tripId!));
            },
            icon: Icons.map_outlined,
            color: AppColors.blue,
          ),
        sectionHeader(pay.receiptNo == null ? 'Payment' : 'Receipt'),
        panelCard([
          if (pay.receiptNo != null) dataRow('Receipt number', pay.receiptNo!),
          dataRow('Transaction', pay.txnId),
          dataRow('Date', showWhen(pay.createdAt)),
          dataRow('Paid to', order.bankName),
          dataRow('Blood', '${showGroup(order.group)}, ${units(order.units)}'),
          dataRow('Method', '${pay.methodLabel} (test)'),
          dataRow('Amount', money(pay.amount)),
          dataRow('Status', pay.label),
        ]),
        sectionHeader(order.delivery ? 'Delivery' : 'Collection'),
        panelCard([
          dataRow('Patient', order.patientName),
          if (order.delivery)
            dataRow('Deliver to', order.destination?.address ?? '')
          else
            dataRow('Collect from', order.bankName),
          if (order.receivedBy != null) dataRow('Received by', order.receivedBy!),
        ]),
        history(data.events),
      ];
    },
  );
}

/// What a blood bank can do with an order next.
class BankActions extends StatelessWidget {
  const BankActions(this.order, this.reload, {super.key});
  final BloodOrder order;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    final care = AppScope.of(context).care;
    Future<void> act(String action, [Json body = const {}]) async {
      await care.orderAction(order.id, action, body);
      await reload();
    }

    Future<void> refuse() async {
      final reason = await askText(context, 'Refund this order?', 'Reason the patient will see');
      if (reason != null) await act('refund', {'reason': reason, 'units': 'returned'});
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        sectionHeader('Prescription'),
        RequisitionImage(order.requisitionId),
        if (order.state == 'paid') ...[
          Act('Approve order', () => act('approve'), icon: Icons.check_rounded, color: AppColors.teal),
          Act('Reject and refund', refuse, icon: Icons.close_rounded, quiet: true),
        ],
        if (order.state == 'confirmed' && !order.delivery) ...[
          Act(
            'Record collection',
            () async {
              final name = await askText(context, 'Who collected it?', 'Name on their identity card');
              if (name != null) await act('handover', {'receivedBy': name});
            },
            icon: Icons.handshake_outlined,
            color: AppColors.teal,
          ),
          Act('Cannot hand over', refuse, icon: Icons.close_rounded, quiet: true),
        ],
        if (order.state == 'confirmed' && order.delivery && order.stage != 'out_for_delivery') ...[
          if (order.tripId == null)
            Act(
              'Find a courier',
              () => act('dispatch'),
              icon: Icons.local_shipping_outlined,
              color: AppColors.teal,
            ),
          Act('Cannot deliver', refuse, icon: Icons.close_rounded, quiet: true),
        ],
      ],
    );
  }
}

Future<String?> askText(BuildContext context, String title, String label) async {
  final form = GlobalKey<FormState>();
  final text = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(title),
      content: Form(
        key: form,
        child: EntryField(label: label, controller: text, maxLength: 120),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Go back')),
        TextButton(
          onPressed: () {
            if (form.currentState!.validate()) Navigator.pop(context, text.text.trim());
          },
          child: const Text('Continue'),
        ),
      ],
    ),
  );
}

class RequisitionImage extends StatefulWidget {
  const RequisitionImage(this.id, {super.key});
  final String id;
  @override
  State<RequisitionImage> createState() => _RequisitionImageState();
}

class _RequisitionImageState extends State<RequisitionImage> {
  late final Future<Uint8List?> _image = AppScope.of(context).care.requisitionImage(widget.id);

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _image,
    builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) return const LinearProgressIndicator();
      if (snap.hasError) return note('${snap.error}', color: AppColors.red);
      final bytes = snap.data;
      if (bytes == null) {
        return note('This prescription is a PDF. Open the order on the blood bank website to read it.');
      }
      return ClipRRect(
        borderRadius: appRadius(),
        child: InteractiveViewer(child: Image.memory(bytes, semanticLabel: 'Uploaded prescription')),
      );
    },
  );
}

class DonorRequestView extends StatefulWidget {
  const DonorRequestView(this.id, {super.key});
  final String id;
  @override
  State<DonorRequestView> createState() => _DonorRequestViewState();
}

class _DonorRequestViewState extends State<DonorRequestView> {
  final _gave = <String>{};

  @override
  Widget build(BuildContext context) => LivePage<RequestDetails>(
    title: widget.id,
    load: (care) => care.donorRequest(widget.id),
    watch: const {'donorRequest'},
    builder: (context, data, reload) {
      final r = data.request;
      final care = AppScope.of(context).care;
      Future<void> act(String action, [Json body = const {}]) async {
        await care.donorRequestAction(widget.id, action, body);
        await reload();
      }

      final accepted = data.replies.where((o) => o.state == 'accepted').toList();
      return [
        pageTitle(r.label, '${showGroup(r.group)}, ${units(r.units)} at ${r.place.address}'),
        panelCard([
          dataRow('Donors asked', '${data.replies.length}'),
          dataRow('Accepted', '${accepted.length}'),
          dataRow('Search distance', '${r.radiusKm.round()} km'),
          dataRow('Created', showWhen(r.createdAt)),
        ]),
        if (r.state == 'no_match') ...[
          note('No donor has accepted nearby. Search further away, or find blood at a bank.'),
          Act(
            'Search a wider area',
            () => act('widen'),
            icon: Icons.zoom_out_map_rounded,
            color: AppColors.violet,
          ),
          Act(
            'Find a blood bank',
            () async {
              await open<void>(context, const FindBlood());
            },
            icon: Icons.water_drop_rounded,
            quiet: true,
          ),
        ],
        sectionHeader('Donors who accepted'),
        if (accepted.isEmpty) desc('None yet. Names and phone numbers appear here when a donor accepts.'),
        for (final d in accepted)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: panelCard([
              txt(d.name ?? 'Donor', 17, AppColors.ink, 8),
              desc('${km(d.distanceKm)} from the hospital'),
              if (d.phone != null) callButton(context, d.name ?? 'donor', d.phone!),
              if (r.open)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _gave.contains(d.id),
                  onChanged: (v) => setState(() => v! ? _gave.add(d.id) : _gave.remove(d.id)),
                  title: txt('This person donated', 15),
                ),
            ]),
          ),
        if (r.open) ...[
          if (accepted.isNotEmpty)
            Act(
              'Mark as completed',
              () async {
                if (_gave.isEmpty) throw const Failure('Tick the donors who gave blood first.');
                await act('fulfil', {'donatedOfferIds': _gave.toList()});
              },
              icon: Icons.check_rounded,
              color: AppColors.teal,
            ),
          Act(
            'Cancel request',
            () async {
              if (await confirm(
                context,
                'Cancel this request?',
                'Donors who accepted will be told.',
                'Cancel request',
              )) {
                await act('cancel');
              }
            },
            icon: Icons.close_rounded,
            quiet: true,
          ),
        ],
        history(data.events),
      ];
    },
  );
}
