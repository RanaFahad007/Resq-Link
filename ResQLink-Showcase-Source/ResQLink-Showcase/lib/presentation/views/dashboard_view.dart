import 'package:material_ui/material_ui.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/entry_field.dart';
import '../../domain/entities/app_role.dart';
import '../../domain/entities/emergency_request.dart';
import '../navigation/app_screen.dart';
import '../viewmodels/app_view_model.dart';

typedef ConfirmCallback =
    Future<void> Function(
      String title,
      String message,
      String confirmLabel,
      VoidCallback onConfirm,
    );

class DashboardView {
  DashboardView._();

  static Widget _requestTile(AppViewModel vm, EmergencyRequest req) => infoTile(
    req.isBlood ? Icons.water_drop_rounded : Icons.airport_shuttle_rounded,
    req.isBlood ? AppColors.red : AppColors.blue,
    req.title,
    '${req.status}  •  ${req.id}\n${req.isBlood ? req.facility : req.place}${req.pledged ? '  •  Donor offered' : ''}',
    () => vm.inspectRequest(req),
  );

  static Widget _availabilityCard(AppViewModel vm) {
    final isOn = vm.available[vm.role] ?? true;
    return panelCard([
      Row(
        children: [
          Expanded(
            child: txt(
              isOn ? 'Available' : 'Off duty',
              16,
              isOn ? AppColors.teal : AppColors.muted,
              8,
            ),
          ),
          Switch(
            value: isOn,
            activeTrackColor: AppColors.teal,
            onChanged: vm.setAvailability,
          ),
        ],
      ),
      desc(
        vm.role == AppRole.driver
            ? 'Turn on to accept new trips.'
            : 'Turn on to offer a donation.',
      ),
    ], pad: 12);
  }

  static List<Widget> home(AppViewModel vm) {
    final active = vm.relevantRequests.where((r) => r.isActive).toList();
    final firstName = vm.profile['Full name']!.split(' ').first;
    final totalStock = vm.stock.values.fold<int>(0, (a, b) => a + b);
    final lowStockCount = vm.stock.values.where((v) => v < 5).length;

    return [
      statusBadge(
        '${vm.role.label}   •   ${vm.cloudConnected ? "Live" : "Syncing"}',
        vm.role.color,
      ),
      AppSpacing.small,
      txt('Hello, $firstName', 28, AppColors.ink, 8),
      AppSpacing.space,
      if (vm.role == AppRole.patient) ...[
        bannerCard(
          'Ambulance service',
          'Plan a pickup',
          'Choose a pickup point and follow the live trip.',
          Icons.airport_shuttle_rounded,
          button: primaryAction('Request ambulance', () {
            vm.pickup = vm.profile['Address']!;
            vm.destination = AppConstants.hospitals.first;
            vm.go(AppScreen.ride);
          }, Icons.arrow_forward_rounded),
        ),
        sectionHeader('More services'),
        infoTile(
          Icons.water_drop_rounded,
          AppColors.red,
          'Find blood',
          'Check stock and request units',
          () {
            vm.group = 'B+';
            vm.units = 1;
            vm.destination = AppConstants.hospitals.first;
            vm.go(AppScreen.blood);
          },
        ),
        infoTile(
          Icons.smart_toy_rounded,
          AppColors.blue,
          'Health assistant',
          'Ask how the services work',
          () => vm.go(AppScreen.assistant),
        ),
      ],
      if (vm.role == AppRole.driver) ...[
        bannerCard(
          'Vehicle  •  RQ 07',
          '${active.length} active ${active.length == 1 ? "trip" : "trips"}',
          '${vm.profile["City"]}  •  Ambulance dispatch',
          vm.role.icon,
        ),
        AppSpacing.space,
        _availabilityCard(vm),
      ],
      if (vm.role == AppRole.donor) ...[
        bannerCard(
          'Donor card',
          '${vm.profile["Blood group"]}   •   ${vm.profile["City"]}',
          '${active.where((r) => r.pledged).length} current offers  •  ${active.length} open requests',
          vm.role.icon,
          color: AppColors.violet,
        ),
        AppSpacing.space,
        _availabilityCard(vm),
      ],
      if (vm.role == AppRole.bank) ...[
        bannerCard(
          vm.bloodBankCentre,
          '$totalStock units in stock',
          '$lowStockCount groups below 5 units',
          vm.role.icon,
          button: primaryAction(
            'Manage inventory',
            () => vm.go(AppScreen.inventory),
            Icons.inventory_2_rounded,
            AppColors.teal,
          ),
        ),
        AppSpacing.space,
        desc('Reserve units from a request to update inventory.'),
      ],
      if (vm.role == AppRole.admin) ...[
        bannerCard(
          'Platform overview',
          '${vm.members.where((u) => !u.suspended).length} active members',
          '${active.length} active requests  •  ${vm.members.where((u) => u.suspended).length} suspended',
          vm.role.icon,
          button: primaryAction('Manage members', () {
            vm.query = '';
            vm.go(AppScreen.members);
          }, Icons.people_rounded),
        ),
        sectionHeader('Recent activity'),
        panelCard([
          if (vm.events.isEmpty) desc('No events yet.'),
          for (final event in vm.events.take(3))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: txt(event, 14, AppColors.ink, 6),
            ),
        ]),
      ],
      sectionHeader(switch (vm.role) {
        AppRole.driver => 'Dispatch queue',
        AppRole.bank => 'Incoming orders',
        AppRole.donor => 'Donation requests',
        _ => 'Active requests',
      }),
      if (active.isEmpty)
        infoTile(
          Icons.done_all_rounded,
          AppColors.teal,
          'All caught up',
          'No active requests at the moment.',
        ),
      ...active.map((req) => _requestTile(vm, req)),
      textLink('View all activity', () => vm.openTab(1)),
      desc('Live updates synced through Cloud Firestore.'),
    ];
  }

  static List<Widget> activity(AppViewModel vm) {
    final shown = vm.relevantRequests.where(
      (r) => vm.filter == 'All' || (vm.filter == 'Active' ? r.isActive : !r.isActive),
    );
    return [
      pageTitle(
        'Activity',
        '${vm.role.label}  •  ${vm.cloudConnected ? "Firestore live" : "Syncing"}',
      ),
      chipOptions(const ['All', 'Active', 'Closed'], vm.filter, vm.setFilter),
      AppSpacing.space,
      if (shown.isEmpty) desc('No requests in this view.'),
      ...shown.map((req) => _requestTile(vm, req)),
      if (vm.role == AppRole.admin) ...[
        sectionHeader('Activity log'),
        for (final event in vm.events)
          infoTile(Icons.bolt_rounded, AppColors.blue, event, 'Cloud event'),
      ],
    ];
  }

  static List<Widget> members(AppViewModel vm) {
    final needle = vm.query.toLowerCase().trim();
    final found = vm.members.where(
      (m) => '${m.role.label} ${m.name} ${m.email}'
          .toLowerCase()
          .contains(needle),
    );
    return [
      pageTitle('Members', 'Search by name, email or role.'),
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: EntryField(
          key: const ValueKey('Search members'),
          label: 'Search members',
          initial: vm.query,
          password: false,
          icon: Icons.search,
          onChanged: vm.setQuery,
        ),
      ),
      if (found.isEmpty) desc('No matching members.'),
      for (final member in found)
        infoTile(
          member.role.icon,
          member.role.color,
          member.name,
          '${member.role.label}  •  ${member.suspended ? "Suspended" : "Active"}',
          () => vm.openMemberReview(member),
        ),
    ];
  }

  static List<Widget> memberReview(
    AppViewModel vm,
    ConfirmCallback confirm,
  ) {
    final member = vm.selectedMember;
    if (member == null) {
      return [
        pageTitle('Member', 'No member selected.'),
        primaryAction('Back to members', vm.back),
      ];
    }
    final disabled = member.suspended;
    final label = disabled ? 'Restore member' : 'Suspend member';
    return [
      pageTitle(member.name, member.role.label),
      statusBadge(
        disabled ? 'Suspended' : 'Active',
        disabled ? AppColors.red : AppColors.teal,
      ),
      AppSpacing.space,
      panelCard([
        for (final entry in member.fields.entries)
          if (entry.value.isNotEmpty) dataRow(entry.key, entry.value),
      ]),
      AppSpacing.space,
      if (member.role != AppRole.admin) ...[
        primaryAction(
          label,
          () => confirm(
            '$label?',
            'Updates this member status in Cloud Firestore.',
            disabled ? 'Restore' : 'Suspend',
            () => vm.setMemberSuspended(member, !disabled),
          ),
          disabled ? Icons.check_circle : Icons.person_off_rounded,
          disabled ? AppColors.teal : AppColors.red,
        ),
        AppSpacing.space,
        desc('Changes are persisted in Cloud Firestore.'),
      ],
    ];
  }
}
