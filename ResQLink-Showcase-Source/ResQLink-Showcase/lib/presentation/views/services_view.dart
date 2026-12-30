import 'package:material_ui/material_ui.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/entry_field.dart';
import '../../core/widgets/route_map.dart';
import '../../domain/entities/app_role.dart';
import '../navigation/app_screen.dart';
import '../viewmodels/app_view_model.dart';
import 'dashboard_view.dart';

class ServicesView {
  ServicesView._();

  static List<Widget> requestForm(AppViewModel vm) {
    final isBlood = vm.screen == AppScreen.blood;
    final count = vm.stock[vm.group] ?? 0;
    return [
      pageTitle(
        isBlood ? 'Find blood' : 'Ambulance pickup',
        isBlood
            ? '${vm.bloodBankCentre}  •  Live inventory'
            : 'Request an ambulance and track its status live.',
      ),
      if (isBlood) ...[
        txt('Blood group', 16, AppColors.ink, 7),
        AppSpacing.small,
        chipOptions(AppConstants.bloodGroups, vm.group, vm.setGroup),
        AppSpacing.space,
        panelCard([
          statusBadge(
            '$count available',
            count >= vm.units ? AppColors.teal : AppColors.red,
          ),
          AppSpacing.space,
          txt('Units needed', 15, AppColors.ink, 7),
          unitStepper(vm.units, vm.setUnits),
          if (vm.units > count)
            desc(
              'The bank will need more stock before it can reserve these units.',
            ),
        ]),
      ] else ...[
        const RouteMap(0),
        AppSpacing.space,
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: EntryField(
            key: const ValueKey('Pickup location'),
            label: 'Pickup location',
            initial: vm.pickup,
            password: false,
            icon: Icons.place_rounded,
            onChanged: (value) => vm.pickup = value,
          ),
        ),
      ],
      sectionHeader(isBlood ? 'Receiving hospital' : 'Destination'),
      for (final hospital in AppConstants.hospitals)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: panelCard(
            [
              Row(
                children: [
                  Icon(
                    vm.destination == hospital
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    color: vm.destination == hospital
                        ? AppColors.blue
                        : AppColors.muted,
                  ),
                  AppSpacing.gap,
                  Expanded(child: txt(hospital, 15, AppColors.ink, 6)),
                ],
              ),
            ],
            pad: 12,
            tap: () => vm.setDestination(hospital),
          ),
        ),
      AppSpacing.space,
      primaryAction(
        vm.syncBusy
            ? 'Saving…'
            : (isBlood ? 'Request blood' : 'Confirm pickup'),
        () => vm.submitRequest(isBlood: isBlood),
        Icons.check_circle_outline_rounded,
      ),
      AppSpacing.small,
      desc('Requests are stored in Cloud Firestore and update in real time.'),
    ];
  }

  static List<Widget> tracking(
    AppViewModel vm,
    ConfirmCallback confirm,
  ) {
    final req = vm.selectedRequest;
    if (req == null) {
      return [
        pageTitle('Request', 'No request selected.'),
        primaryAction('Back to home', () => vm.openTab(0)),
      ];
    }
    final isManager = vm.role == (req.isBlood ? AppRole.bank : AppRole.driver);
    final canAdvance = isManager || vm.role == AppRole.patient;
    final needsStock =
        req.isBlood && req.stage == 0 && req.units > (vm.stock[req.group] ?? 0);
    final unavailable =
        vm.role == AppRole.driver &&
        !(vm.available[AppRole.driver] ?? true) &&
        req.stage == 0;
    final nextLabel = req.isActive
        ? (req.isBlood
              ? const ['Reserve units', 'Mark ready', 'Confirm collection']
              : const [
                  'Accept trip',
                  'Arrive at pickup',
                  'Start trip',
                  'Complete trip',
                ])[req.stage]
        : '';

    return [
      statusBadge(
        '${req.id}   •   ${req.status}',
        req.cancelled ? AppColors.red : AppColors.teal,
      ),
      AppSpacing.small,
      txt(req.title, 27, AppColors.ink, 8),
      AppSpacing.space,
      if (!req.isBlood && !req.cancelled) ...[
        RouteMap(req.stage),
        AppSpacing.small,
        txt(
          const [
            'Waiting for a driver',
            'Estimated pickup in 4 min',
            'Driver at pickup',
            'Hospital in 6 min',
            'Arrived at hospital',
          ][req.stage],
          15,
          AppColors.blue,
          7,
        ),
        AppSpacing.small,
      ],
      if (req.isActive) ...[
        if (canAdvance) ...[
          if (needsStock) ...[
            desc(
              'Insufficient stock. Add units in the Blood Bank inventory to continue.',
            ),
            if (vm.role == AppRole.bank)
              textLink('Manage inventory', () => vm.go(AppScreen.inventory)),
          ] else if (unavailable)
            desc('Turn on availability on Home to accept this trip.')
          else
            primaryAction(
              vm.role == AppRole.patient ? 'Advance step' : nextLabel,
              () => vm.advanceRequest(req),
              Icons.arrow_forward_rounded,
              vm.role == AppRole.patient ? AppColors.blue : AppColors.teal,
            ),
          if (vm.role == AppRole.patient) ...[
            AppSpacing.small,
            desc(
              'You can also switch to ${req.isBlood ? "Blood Bank" : "Ambulance Driver"} to update this request.',
            ),
          ],
        ],
        if (vm.role == AppRole.donor) ...[
          if ((vm.available[AppRole.donor] ?? true) || req.pledged)
            primaryAction(
              req.pledged ? 'Withdraw offer' : 'Offer to donate',
              () => vm.togglePledge(req),
              Icons.favorite_rounded,
              req.pledged ? AppColors.ink : AppColors.red,
            )
          else
            desc('Turn on availability on Home to offer a donation.'),
        ],
      ],
      if (!req.isActive)
        panelCard([
          txt(
            req.cancelled ? 'Request cancelled' : 'Request complete',
            17,
            req.cancelled ? AppColors.red : AppColors.teal,
            8,
          ),
          AppSpacing.small,
          desc('No further action needed.'),
        ]),
      AppSpacing.space,
      panelCard([
        dataRow('Patient', req.name),
        if (!req.isBlood) ...[
          dataRow('Pickup', req.place),
          if (req.stage > 0)
            dataRow('Driver', vm.profileFor(AppRole.driver)['Full name']!),
        ] else ...[
          dataRow('Blood bank', vm.bloodBankCentre),
          dataRow(
            'Donor',
            req.pledged
                ? (req.donorName ?? vm.profileFor(AppRole.donor)['Full name']!)
                : 'No offer',
          ),
        ],
        dataRow('Hospital', req.facility),
      ]),
      sectionHeader('Progress'),
      panelCard([
        for (int i = 0; i < req.steps.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Icon(
                  i <= req.stage
                      ? Icons.check_circle_rounded
                      : Icons.circle_outlined,
                  color: i <= req.stage ? AppColors.teal : AppColors.line,
                ),
                AppSpacing.gap,
                Expanded(
                  child: txt(
                    req.steps[i],
                    15,
                    i <= req.stage ? AppColors.ink : AppColors.muted,
                    6,
                  ),
                ),
              ],
            ),
          ),
        if (req.cancelled) txt('Cancelled', 15, AppColors.red, 7),
      ]),
      AppSpacing.space,
      if (req.isActive &&
          vm.role == AppRole.patient &&
          (req.isBlood || req.stage < 3))
        textLink(
          'Cancel request',
          () => confirm(
            'Cancel ${req.id}?',
            'This closes the request.',
            'Cancel request',
            () => vm.cancelRequest(req),
          ),
          AppColors.red,
        ),
      textLink('Back to home', () => vm.openTab(0)),
    ];
  }

  static Future<void> _editStock(
    BuildContext context,
    AppViewModel vm,
    String bloodGroup,
  ) async {
    int units = vm.stock[bloodGroup] ?? 0;
    final result = await showDialog<int>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, redraw) => AlertDialog(
          title: Text('Stock  •  $bloodGroup'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              desc('Available units'),
              AppSpacing.small,
              unitStepper(
                units,
                (value) => redraw(() => units = value),
                min: 0,
                max: 999,
              ),
            ],
          ),
          actions: [
            textLink('Cancel', () => Navigator.pop(dialogContext)),
            textLink(
              'Save stock',
              () => Navigator.pop(dialogContext, units),
              AppColors.teal,
            ),
          ],
        ),
      ),
    );
    if (result != null) {
      await vm.updateStock(bloodGroup, result);
    }
  }

  static List<Widget> inventory(BuildContext context, AppViewModel vm) => [
    pageTitle('Blood inventory', vm.bloodBankCentre),
    desc('Tap a blood group to change the available units.'),
    AppSpacing.space,
    for (final bloodGroup in AppConstants.bloodGroups)
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: panelCard([
          Row(
            children: [
              SizedBox(width: 54, child: txt(bloodGroup, 20, AppColors.red, 8)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    txt(
                      '${vm.stock[bloodGroup] ?? 0} units',
                      15,
                      AppColors.ink,
                      7,
                    ),
                    AppSpacing.small,
                    LinearProgressIndicator(
                      minHeight: 6,
                      value: ((vm.stock[bloodGroup] ?? 0) / 25)
                          .clamp(0, 1)
                          .toDouble(),
                      color: (vm.stock[bloodGroup] ?? 0) < 5
                          ? AppColors.red
                          : AppColors.teal,
                      backgroundColor: AppColors.line,
                      borderRadius: appRadius(),
                    ),
                    if ((vm.stock[bloodGroup] ?? 0) < 5) ...[
                      AppSpacing.small,
                      txt('Low stock', 12, AppColors.red, 7),
                    ],
                  ],
                ),
              ),
              AppSpacing.gap,
              const Icon(Icons.edit_outlined, color: AppColors.muted),
            ],
          ),
        ], tap: () => _editStock(context, vm, bloodGroup)),
      ),
  ];

  static List<Widget> assistant(
    BuildContext context,
    AppViewModel vm,
    TextEditingController controller,
    VoidCallback onAsked,
  ) {
    void submit(String text) {
      vm.askAssistant(text);
      controller.clear();
      FocusScope.of(context).unfocus();
      onAsked();
    }

    return [
      Row(
        children: [
          appArt('assistant', 65),
          AppSpacing.gap,
          Expanded(child: txt('Health assistant', 23, AppColors.ink, 8)),
        ],
      ),
      AppSpacing.space,
      desc('App guide with preset replies. No medical advice or live support.'),
      AppSpacing.space,
      for (final message in vm.messages)
        Padding(
          padding: EdgeInsets.only(
            bottom: 10,
            left: message.user ? 30 : 0,
            right: message.user ? 0 : 30,
          ),
          child: panelCard([
            txt(
              message.text,
              15,
              message.user ? AppColors.white : AppColors.ink,
              5,
            ),
          ], color: message.user ? AppColors.blue : AppColors.white),
        ),
      Wrap(
        spacing: 7,
        runSpacing: 5,
        children: [
          for (final prompt in const [
            'Ambulance',
            'Find blood',
            'Donate',
            'Profile',
          ])
            ActionChip(label: Text(prompt), onPressed: () => submit(prompt)),
        ],
      ),
      AppSpacing.space,
      TextField(
        controller: controller,
        textInputAction: TextInputAction.send,
        onSubmitted: submit,
        decoration: InputDecoration(
          hintText: 'Ask about the app',
          suffixIcon: IconButton(
            tooltip: 'Send',
            icon: const Icon(Icons.send_rounded),
            onPressed: () => submit(controller.text),
          ),
        ),
      ),
      if (vm.messages.length > 1) textLink('Clear chat', vm.clearChat),
    ];
  }
}
