import 'package:flutter/material.dart';
import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/entry_field.dart';
import '../../domain/entities/entities.dart';
import '../../domain/repositories/repositories.dart';
import '../app_scope.dart';
import 'auth_view.dart';
import 'common.dart';
import 'place_picker.dart';

/// Profile details. [first] is the step right after registration.
class EditProfile extends StatefulWidget {
  const EditProfile({this.first = false, super.key});
  final bool first;
  @override
  State<EditProfile> createState() => _EditProfileState();
}

class _EditProfileState extends State<EditProfile> {
  static const _genders = ['Female', 'Male', 'Prefer not to say'];
  final _form = GlobalKey<FormState>();
  late final Account _me = AppScope.of(context).session.account!;
  late final _name = TextEditingController(text: _me.name);
  late final _phone = TextEditingController(text: _me.phone);
  late final _city = TextEditingController(text: _me.text('city'));
  late final _cnic = TextEditingController(text: _me.text('cnic'));
  late final _licence = TextEditingController(text: _me.text('licence'));
  final _bankName = TextEditingController();
  final _bankLicence = TextEditingController();
  late final _place = PlaceController(_me.home);
  late String _gender = _me.text('gender');
  late String _group = _me.text('bloodGroup').isEmpty ? 'B+' : _me.text('bloodGroup');
  late DateTime? _dob = DateTime.tryParse(_me.text('dob'));
  late DateTime? _donated = DateTime.tryParse(_me.text('lastDonation'));
  late bool _healthy = _me.profile['healthConfirmed'] == true;

  bool get _donor => _me.role == AppRole.donor;
  bool get _newBank => _me.role == AppRole.bank && _me.bankId == null;

  @override
  void initState() {
    super.initState();
    if (_me.home == null) _place.address.text = _me.text('address');
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _city, _cnic, _licence, _bankName, _bankLicence]) {
      c.dispose();
    }
    _place.dispose();
    super.dispose();
  }

  Future<DateTime?> _date(DateTime? now, DateTime first) => showDatePicker(
    context: context,
    firstDate: first,
    lastDate: DateTime.now(),
    initialDate: now ?? DateTime(2000),
  );

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final address = _place.address.text.trim();
    final at = _place.spot.value;
    if (address.isEmpty) throw const Failure('Enter your address.');
    if (at == null && (_donor || _newBank)) throw const Failure('Place the pin on the map.');
    if (_donor && _dob == null) throw const Failure('Add your date of birth.');
    final session = AppScope.of(context).session;
    await session.saveProfile({
      'name': _name.text.trim(),
      'phone': _phone.text.trim(),
      'city': _city.text.trim(),
      'address': address,
      if (at != null) ...{'lat': at.$1, 'lng': at.$2},
      if (_gender.isNotEmpty) 'gender': _gender,
      'cnic': _cnic.text.trim(),
      if (_dob != null) 'dob': isoDay(_dob!),
      if (_donor) ...{
        'bloodGroup': _group,
        'healthConfirmed': _healthy,
        'lastDonation': _donated == null ? null : isoDay(_donated!),
      },
      if (_me.role == AppRole.driver) 'licence': _licence.text.trim(),
      if (_newBank) ...{'bankName': _bankName.text.trim(), 'bankLicence': _bankLicence.text.trim()},
    });
    if (!mounted || widget.first) return;
    say(context, 'Profile saved.');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Scaffold(
      appBar: AppBar(
        title: Text(widget.first ? 'Your details' : 'Edit profile'),
        actions: [
          if (widget.first)
            TextButton(onPressed: AppScope.of(context).session.signOut, child: const Text('Sign out')),
        ],
      ),
      body: PageBody(
        children: [
          if (widget.first)
            pageTitle('Almost done', 'These details help drivers, banks and hospitals serve you.'),
          EntryField(label: 'Full name', controller: _name, icon: Icons.person_outline_rounded),
          EntryField(
            label: 'Phone number',
            controller: _phone,
            icon: Icons.phone_outlined,
            keyboard: TextInputType.phone,
            check: checkPhone,
          ),
          if (_me.role == AppRole.driver)
            EntryField(label: 'Driving licence number', controller: _licence, icon: Icons.badge_outlined),
          if (_newBank) ...[
            EntryField(label: 'Blood bank name', controller: _bankName, icon: Icons.local_hospital_outlined),
            EntryField(
              label: 'Blood bank licence number',
              controller: _bankLicence,
              icon: Icons.verified_outlined,
              hint: 'An administrator checks this before patients see your stock.',
            ),
          ],
          if (_donor) ...[
            sectionHeader('Your blood group'),
            groupPicker(_group, (g) => setState(() => _group = g)),
            AppSpacing.small,
            infoTile(
              Icons.history_rounded,
              AppColors.violet,
              _donated == null ? 'Last donation: none' : 'Last donation: ${showDay(_donated!)}',
              'Tap to change',
              () async {
                final d = await _date(_donated ?? DateTime.now(), DateTime(2000));
                if (d != null) setState(() => _donated = d);
              },
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _healthy,
              onChanged: (v) => setState(() => _healthy = v!),
              title: txt('I am in good health today and take no medicine that prevents donation.', 15),
              subtitle: desc('Clinic staff make the final check.'),
            ),
          ],
          if (_me.role != AppRole.bank) ...[
            infoTile(
              Icons.cake_outlined,
              AppColors.blue,
              _dob == null ? 'Date of birth${_donor ? '' : ' (optional)'}' : 'Born ${showDay(_dob!)}',
              'Tap to change',
              () async {
                final d = await _date(_dob, DateTime(1920));
                if (d != null) setState(() => _dob = d);
              },
            ),
            sectionHeader('Gender'),
            chipOptions(_genders, _gender, (v) => setState(() => _gender = v)),
            AppSpacing.space,
            EntryField(
              label: 'CNIC',
              controller: _cnic,
              icon: Icons.credit_card_rounded,
              optional: true,
              keyboard: TextInputType.number,
              check: (v) =>
                  RegExp(r'^\d{5}-?\d{7}-?\d$').hasMatch(v) ? null : 'Use the format 12345-1234567-1.',
            ),
          ],
          sectionHeader(_newBank ? 'Where is the blood bank?' : 'Where do you live?'),
          EntryField(label: 'City', controller: _city, icon: Icons.location_city_rounded),
          PlacePicker(controller: _place, label: 'Address'),
          AppSpacing.small,
          Act('Save', _save, icon: Icons.check_rounded),
        ],
      ),
    ),
  );
}

class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final session = scope.session;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final me = session.account;
        if (me == null) return const SizedBox();
        return PageBody(
          children: [
            pageTitle(me.name, me.role.label),
            panelCard([
              dataRow('Email', me.email),
              dataRow('Phone', me.phone),
              if (me.text('city').isNotEmpty) dataRow('City', me.text('city')),
              if (me.text('address').isNotEmpty) dataRow('Address', me.text('address')),
              if (me.text('bloodGroup').isNotEmpty) dataRow('Blood group', showGroup(me.text('bloodGroup'))),
              if (me.text('licence').isNotEmpty) dataRow('Licence', me.text('licence')),
            ]),
            AppSpacing.small,
            infoTile(
              Icons.edit_outlined,
              roleColor(me.role),
              'Edit profile',
              '',
              () => open<void>(context, const EditProfile()),
            ),
            infoTile(
              Icons.info_outline_rounded,
              AppColors.blue,
              'About ResQLink',
              'Map data © OpenStreetMap contributors',
              () => showLicensePage(context: context, applicationName: 'ResQLink'),
            ),
            Act(
              'Sign out',
              () async {
                scope.driver.stop();
                await session.signOut();
                await scope.firebase?.signOut();
              },
              icon: Icons.logout_rounded,
              quiet: true,
            ),
          ],
        );
      },
    );
  }
}
