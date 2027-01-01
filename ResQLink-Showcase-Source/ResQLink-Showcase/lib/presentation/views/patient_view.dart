import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../../domain/entities/entities.dart';
import '../../domain/repositories/repositories.dart';
import '../app_scope.dart';
import 'case_views.dart';
import 'common.dart';
import 'place_picker.dart';

/// Ask for an ambulance: pickup, hospital, confirm.
class AmbulanceForm extends StatefulWidget {
  const AmbulanceForm({super.key});
  @override
  State<AmbulanceForm> createState() => _AmbulanceFormState();
}

class _AmbulanceFormState extends State<AmbulanceForm> {
  late final PlaceController _pickup;
  final _who = TextEditingController();
  Hospital? _hospital;

  @override
  void initState() {
    super.initState();
    _pickup = PlaceController(AppScope.of(context).session.account?.home);
  }

  @override
  void dispose() {
    _pickup.dispose();
    _who.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LivePage<List<Hospital>>(
    title: 'Request an ambulance',
    load: (care) => care.hospitals(),
    watch: const {},
    builder: (context, hospitals, _) => [
      note(
        'If someone is in immediate danger, call 1122 first.',
        color: AppColors.red,
        icon: Icons.warning_amber_rounded,
      ),
      emergencyCall(context),
      sectionHeader('Where is the patient?'),
      PlacePicker(controller: _pickup, label: 'Pickup address'),
      sectionHeader('Which hospital?'),
      RadioGroup<String>(
        groupValue: _hospital?.id,
        onChanged: (id) => setState(() => _hospital = hospitals.firstWhere((h) => h.id == id)),
        child: Column(
          children: [
            for (final h in hospitals)
              RadioListTile(
                value: h.id,
                contentPadding: EdgeInsets.zero,
                title: txt(h.name, 16, AppColors.ink, 7),
                subtitle: desc(h.place.address),
              ),
          ],
        ),
      ),
      sectionHeader('Patient'),
      TextField(
        controller: _who,
        maxLength: 100,
        decoration: const InputDecoration(labelText: 'Patient name (if it is not you)', counterText: ''),
      ),
      AppSpacing.small,
      Act('Request ambulance', () async {
        final pickup = _pickup.value;
        if (pickup == null) throw const Failure('Add the pickup address and place the pin on the map.');
        final hospital = _hospital;
        if (hospital == null) throw const Failure('Choose a hospital.');
        final name = _who.text.trim();
        final trip = await AppScope.of(context).care.requestAmbulance(
          pickup,
          hospital.place,
          hospitalId: hospital.id,
          patientName: name.isEmpty ? null : name,
        );
        if (!context.mounted) return;
        await Navigator.of(
          context,
        ).pushReplacement(MaterialPageRoute<void>(builder: (_) => TripView(trip.id)));
      }, icon: Icons.airport_shuttle_rounded),
    ],
  );
}

/// Blood group and units, then the banks that have them.
class FindBlood extends StatefulWidget {
  const FindBlood({super.key});
  @override
  State<FindBlood> createState() => _FindBloodState();
}

enum _Sort { best, nearest, cheapest }

class _FindBloodState extends State<FindBlood> {
  late final PlaceController _place;
  final _results = GlobalKey();
  String _group = 'B+';
  int _units = 1;
  BankSearch? _found;
  _Sort _sort = _Sort.best;

  @override
  void initState() {
    super.initState();
    _place = PlaceController(AppScope.of(context).session.account?.home);
  }

  @override
  void dispose() {
    _place.dispose();
    super.dispose();
  }

  Future<void> _search({bool wider = false}) async {
    final at = _place.spot.value;
    if (at == null) throw const Failure('Choose where you need the blood.');
    final found = await AppScope.of(context).care.searchBanks(_group, _units, at.$1, at.$2, wider: wider);
    if (!mounted) return;
    setState(() => _found = found);
    // On a small phone the results start below the button, out of sight.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final at = _results.currentContext;
      if (at != null) Scrollable.ensureVisible(at, duration: const Duration(milliseconds: 350));
    });
  }

  void _change(VoidCallback change) => setState(() {
    change();
    _found = null;
  });

  @override
  Widget build(BuildContext context) {
    final found = _found;
    final results = [...?found?.results];
    if (_sort == _Sort.nearest) results.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    if (_sort == _Sort.cheapest) results.sort((a, b) => a.total.compareTo(b.total));
    return AppPage(
      title: 'Find blood',
      children: [
        sectionHeader('Blood group'),
        groupPicker(_group, (g) => _change(() => _group = g)),
        sectionHeader('Units'),
        unitStepper(_units, (n) => _change(() => _units = n), max: 10),
        sectionHeader('Near'),
        PlacePicker(controller: _place, label: 'Where you need it'),
        Act('Compare blood banks', _search, icon: Icons.search_rounded),
        if (found != null) ...[
          KeyedSubtree(
            key: _results,
            child: sectionHeader(
              results.isEmpty
                  ? 'No bank can supply this now'
                  : '${results.length} verified within ${found.radiusKm.round()} km',
            ),
          ),
          if (results.length > 1)
            chipOptions(
              const ['Best match', 'Nearest', 'Lowest cost'],
              const ['Best match', 'Nearest', 'Lowest cost'][_sort.index],
              (v) => setState(
                () => _sort = _Sort.values[const ['Best match', 'Nearest', 'Lowest cost'].indexOf(v)],
              ),
            ),
          for (final r in results)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: panelCard([
                txt(r.bank.name, 17, AppColors.ink, 8),
                desc(r.bank.place.address),
                AppSpacing.small,
                dataRow('Distance', km(r.distanceKm)),
                dataRow('Available', units(r.available)),
                dataRow('Earliest expiry', showDay(r.nextExpiry)),
                dataRow('Cost for ${units(_units)}', money(r.total)),
                Act('Choose this bank', () async {
                  await open<void>(
                    context,
                    Checkout(bank: r.bank, group: _group, units: _units, cost: r.total, place: _place.value),
                  );
                }, color: AppColors.ink),
              ]),
            ),
          if (results.isEmpty || found.canWiden) AppSpacing.small,
          if (found.canWiden)
            Act(
              'Search a wider area',
              () => _search(wider: true),
              icon: Icons.zoom_out_map_rounded,
              quiet: true,
              color: AppColors.blue,
            ),
          if (results.isEmpty)
            Act(
              'Ask nearby donors',
              () async {
                await open<void>(context, AskDonors(group: _group, units: _units));
              },
              icon: Icons.volunteer_activism_rounded,
              color: AppColors.violet,
            ),
        ],
      ],
    );
  }
}

class Checkout extends StatefulWidget {
  const Checkout({
    required this.bank,
    required this.group,
    required this.units,
    required this.cost,
    this.place,
    super.key,
  });
  final BloodBank bank;
  final String group;
  final int units;
  final int cost;
  final Place? place;

  @override
  State<Checkout> createState() => _CheckoutState();
}

class _CheckoutState extends State<Checkout> {
  static const _ways = {'JazzCash': 'jazzcash', 'Easypaisa': 'easypaisa', 'Card': 'card'};
  late final _to = PlaceController(widget.place);
  bool _delivery = false;
  String _way = 'JazzCash';
  ({String name, Uint8List bytes})? _file;
  String? _uploaded;

  @override
  void dispose() {
    _to.dispose();
    super.dispose();
  }

  Future<void> _choose() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
      withData: true,
    );
    final file = picked?.files.single;
    if (file == null || file.bytes == null) return;
    if (file.size > 5 * 1024 * 1024) throw const Failure('Choose a file smaller than 5 MB.');
    setState(() {
      _file = (name: file.name, bytes: file.bytes!);
      _uploaded = null;
    });
  }

  Future<void> _order() async {
    final care = AppScope.of(context).care;
    final file = _file;
    if (file == null) throw const Failure('Add the prescription from your doctor or hospital.');
    if (_delivery && _to.value == null) {
      throw const Failure('Add the delivery address and place the pin on the map.');
    }
    _uploaded ??= await care.uploadRequisition(file.name, file.bytes);
    final placed = await care.placeOrder({
      'bankId': widget.bank.id,
      'group': widget.group,
      'units': widget.units,
      'method': _delivery ? 'delivery' : 'pickup',
      if (_delivery) 'destination': _to.value!.toJson(),
      'requisitionId': _uploaded,
      'payWith': _ways[_way],
    });
    if (!mounted) return;
    final nav = Navigator.of(context);
    nav.popUntil((r) => r.isFirst);
    nav.push(MaterialPageRoute<void>(builder: (_) => OrderView(placed.order.id)));
    nav.push(MaterialPageRoute<void>(builder: (_) => TestPayment(placed.payment)));
  }

  @override
  Widget build(BuildContext context) {
    final fee = _delivery ? widget.bank.deliveryFee : 0;
    return AppPage(
      title: 'Order blood',
      children: [
        panelCard([
          txt(widget.bank.name, 17, AppColors.ink, 8),
          AppSpacing.small,
          dataRow('Blood', '${showGroup(widget.group)}, ${units(widget.units)}'),
          dataRow('Blood cost', money(widget.cost)),
          if (_delivery) dataRow('Delivery', money(fee)),
          dataRow('Total', money(widget.cost + fee)),
        ]),
        sectionHeader('Prescription'),
        desc(
          'A photo or PDF from your doctor or hospital, up to 5 MB. Only this blood bank and ResQLink administrators can open it.',
        ),
        if (_file != null) infoTile(Icons.description_outlined, AppColors.teal, _file!.name, 'Ready to send'),
        Act(
          _file == null ? 'Choose file' : 'Change file',
          _choose,
          icon: Icons.upload_file_rounded,
          quiet: true,
          color: AppColors.blue,
        ),
        sectionHeader('How will you receive it?'),
        chipOptions(
          const ['Collect it', 'Deliver it'],
          _delivery ? 'Deliver it' : 'Collect it',
          (v) => setState(() => _delivery = v == 'Deliver it'),
        ),
        if (_delivery) ...[AppSpacing.space, PlacePicker(controller: _to, label: 'Delivery address')],
        sectionHeader('Pay with'),
        chipOptions(_ways.keys.toList(), _way, (v) => setState(() => _way = v)),
        AppSpacing.small,
        desc('The units are held for you for 15 minutes while you pay.'),
        Act('Continue to payment', _order, icon: Icons.lock_outline_rounded),
      ],
    );
  }
}

/// Stands in for the payment provider's page until a real one is connected.
class TestPayment extends StatelessWidget {
  const TestPayment(this.payment, {super.key});
  final Payment payment;

  @override
  Widget build(BuildContext context) {
    Future<void> finish(String result) async {
      await AppScope.of(context).care.payInTestGateway(payment.ref, result);
      if (context.mounted) Navigator.pop(context);
    }

    return AppPage(
      title: 'Test payment',
      children: [
        note(
          'TEST ONLY. No money moves, and no card or wallet details are needed.',
          color: AppColors.violet,
          icon: Icons.science_outlined,
        ),
        panelCard([
          dataRow('Method', payment.methodLabel),
          dataRow('Amount', money(payment.amount)),
          dataRow('Transaction', payment.txnId),
        ]),
        Act('Approve payment', () => finish('succeeded'), icon: Icons.check_rounded, color: AppColors.teal),
        Act('Decline payment', () => finish('failed'), icon: Icons.close_rounded, quiet: true),
        Act(
          'No answer from provider',
          () => finish('uncertain'),
          icon: Icons.help_outline_rounded,
          quiet: true,
          color: AppColors.muted,
        ),
      ],
    );
  }
}

class AskDonors extends StatefulWidget {
  const AskDonors({this.group = 'B+', this.units = 1, super.key});
  final String group;
  final int units;
  @override
  State<AskDonors> createState() => _AskDonorsState();
}

class _AskDonorsState extends State<AskDonors> {
  late String _group = widget.group;
  late int _units = widget.units;
  bool _urgent = true;
  Hospital? _hospital;

  @override
  Widget build(BuildContext context) => LivePage<List<Hospital>>(
    title: 'Ask donors',
    load: (care) => care.hospitals(),
    watch: const {},
    builder: (context, hospitals, _) => [
      desc(
        'We ask donors with a compatible blood group near the hospital. You see their name and phone only after they accept.',
      ),
      sectionHeader('Patient’s blood group'),
      groupPicker(_group, (g) => setState(() => _group = g)),
      sectionHeader('Units'),
      unitStepper(_units, (n) => setState(() => _units = n), max: 10),
      sectionHeader('Where will they donate?'),
      RadioGroup<String>(
        groupValue: _hospital?.id,
        onChanged: (id) => setState(() => _hospital = hospitals.firstWhere((h) => h.id == id)),
        child: Column(
          children: [
            for (final h in hospitals)
              RadioListTile(
                value: h.id,
                contentPadding: EdgeInsets.zero,
                title: txt(h.name, 16, AppColors.ink, 7),
                subtitle: desc(h.place.address),
              ),
          ],
        ),
      ),
      SwitchListTile(
        value: _urgent,
        onChanged: (v) => setState(() => _urgent = v),
        contentPadding: EdgeInsets.zero,
        title: txt('Needed urgently', 16, AppColors.ink, 7),
      ),
      Act(
        'Ask donors',
        () async {
          final hospital = _hospital;
          if (hospital == null) throw const Failure('Choose the hospital where donors should go.');
          final made = await AppScope.of(context).care.askDonors({
            'group': _group,
            'units': _units,
            'urgent': _urgent,
            'place': hospital.place.toJson(),
          });
          if (!context.mounted) return;
          await Navigator.of(
            context,
          ).pushReplacement(MaterialPageRoute<void>(builder: (_) => DonorRequestView(made.request.id)));
        },
        icon: Icons.volunteer_activism_rounded,
        color: AppColors.violet,
      ),
    ],
  );
}
