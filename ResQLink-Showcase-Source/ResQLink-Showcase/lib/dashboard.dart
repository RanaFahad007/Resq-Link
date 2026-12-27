part of 'main.dart';

extension _Dashboard on _ShowcaseState {
  List<Request> get relevant => demo.requests
      .where(
        (r) => switch (role) {
          Role.driver => !r.blood,
          Role.bank || Role.donor => r.blood,
          _ => true,
        },
      )
      .toList();
  Widget item(Request r) => tile(
    r.blood ? Icons.water_drop_rounded : Icons.airport_shuttle_rounded,
    r.blood ? red : blue,
    r.title,
    '${r.status}  â€¢  ${r.id}\n${r.blood ? r.facility : r.place}${r.pledged ? '  â€¢  Donor offered' : ''}',
    () => inspect(r),
  );
  Widget availability() {
    final on = demo.available[role]!;
    return panel([
      Row(
        children: [
          Expanded(
            child: txt(on ? 'Available' : 'Off duty', 16, on ? teal : muted, 8),
          ),
          Switch(
            value: on,
            activeTrackColor: teal,
            onChanged: (v) => update(() {
              demo.available[role] = v;
              demo.events.insert(
                0,
                '${role.label} is ${v ? "available" : "off duty"}',
              );
            }),
          ),
        ],
      ),
      desc(
        role == Role.driver
            ? 'Turn on to accept new trips.'
            : 'Turn on to offer a donation.',
      ),
    ], pad: 12);
  }

  List<Widget> home() {
    final active = relevant.where((r) => r.active).toList();
    final name = profile['Full name']!.split(' ').first;
    return [
      badge('${role.label}   â€¢   Demo', role.color),
      small,
      txt('Hello, $name', 28, ink, 8),
      space,
      if (role == Role.patient) ...[
        bannerCard(
          'Ambulance service',
          'Plan a pickup',
          'Choose a pickup point and follow the simulated trip.',
          Icons.airport_shuttle_rounded,
          button: action('Request ambulance', () {
            pickup = profile['Address']!;
            destination = hospitals.first;
            go(Screen.ride);
          }, Icons.arrow_forward_rounded),
        ),
        section('More services'),
        tile(
          Icons.water_drop_rounded,
          red,
          'Find blood',
          'Check stock and request units',
          () {
            group = 'B+';
            units = 1;
            destination = hospitals.first;
            go(Screen.blood);
          },
        ),
        tile(
          Icons.smart_toy_rounded,
          blue,
          'Health assistant',
          'Ask how the services work',
          () => go(Screen.assistant),
        ),
      ],
      if (role == Role.driver) ...[
        bannerCard(
          'Vehicle  â€¢  RQ 07',
          '${active.length} active ${active.length == 1 ? "trip" : "trips"}',
          '${profile["City"]}  â€¢  Ambulance dispatch',
          role.icon,
        ),
        space,
        availability(),
      ],
      if (role == Role.donor) ...[
        bannerCard(
          'Donor card',
          '${profile["Blood group"]}   â€¢   ${profile["City"]}',
          '${active.where((r) => r.pledged).length} current offers  â€¢  ${active.length} open requests',
          role.icon,
          color: violet,
        ),
        space,
        availability(),
      ],
      if (role == Role.bank) ...[
        bannerCard(
          demo.centre,
          '${demo.stock.values.reduce((a, b) => a + b)} units in stock',
          '${demo.stock.values.where((v) => v < 5).length} groups below 5 units',
          role.icon,
          button: action(
            'Manage inventory',
            () => go(Screen.inventory),
            Icons.inventory_2_rounded,
            teal,
          ),
        ),
        space,
        desc('Reserve units from a request to update inventory.'),
      ],
      if (role == Role.admin) ...[
        bannerCard(
          'Platform overview',
          '${Role.values.length - demo.suspended.length} active members',
          '${active.length} active requests  •  ${demo.suspended.length} suspended',
          role.icon,
          button: action('Manage members', () {
            query = '';
            go(Screen.members);
          }, Icons.people_rounded),
        ),
        section('Recent activity'),
        panel([
          for (final e in demo.events.take(3))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: txt(e, 14, ink, 6),
            ),
        ]),
      ],
      section(switch (role) {
        Role.driver => 'Dispatch queue',
        Role.bank => 'Incoming orders',
        Role.donor => 'Donation requests',
        _ => 'Active requests',
      }),
      if (active.isEmpty)
        tile(
          Icons.done_all_rounded,
          teal,
          'All caught up',
          'No active requests at the moment.',
        ),
      ...active.map(item),
      link('View all activity', () => tab(1)),
      desc('Offline demo only. No calls, dispatches or real orders.'),
    ];
  }

  List<Widget> activity() {
    final shown = relevant.where(
      (r) => filter == 'All' || (filter == 'Active' ? r.active : !r.active),
    );
    return [
      title('Activity', '${role.label}  â€¢  Demo session'),
      options(
        ['All', 'Active', 'Closed'],
        filter,
        (v) => update(() => filter = v),
      ),
      space,
      if (shown.isEmpty) desc('No requests in this view.'),
      ...shown.map(item),
      if (role == Role.admin) ...[
        section('Activity log'),
        for (final e in demo.events)
          tile(Icons.bolt_rounded, blue, e, 'Session event'),
      ],
    ];
  }

  List<Widget> members() {
    final found = Role.values.where(
      (r) => '${r.label} ${demo.name(r)} ${demo.members[r]!["Email address"]}'
          .toLowerCase()
          .contains(query.toLowerCase().trim()),
    );
    return [
      title('Members', 'Search by name, email or role.'),
      input(
        'Search members',
        icon: Icons.search,
        initial: query,
        onChange: (v) => update(() => query = v),
      ),
      if (found.isEmpty) desc('No matching members.'),
      for (final r in found)
        tile(
          r.icon,
          r.color,
          demo.name(r),
          '${r.label}  â€¢  ${demo.suspended.contains(r) ? "Suspended" : "Active"}',
          () {
            review = r;
            go(Screen.review);
          },
        ),
    ];
  }

  List<Widget> member() {
    final disabled = demo.suspended.contains(review);
    final label = disabled ? 'Restore member' : 'Suspend member';
    return [
      title(demo.name(review), review.label),
      badge(disabled ? 'Suspended' : 'Active', disabled ? red : teal),
      space,
      panel([
        for (final e in demo.members[review]!.entries)
          if (e.value.isNotEmpty) data(e.key, e.value),
      ]),
      space,
      if (review != Role.admin) ...[
        action(
          label,
          () => confirm(
            '$label?',
            'Only the demo member list changes. Role previews remain accessible.',
            disabled ? 'Restore' : 'Suspend',
            () => update(() {
              if (disabled) {
                demo.suspended.remove(review);
              } else {
                demo.suspended.add(review);
              }
              demo.events.insert(0, '$label â€¢ ${demo.name(review)}');
            }),
          ),
          disabled ? Icons.check_circle : Icons.person_off_rounded,
          disabled ? teal : red,
        ),
        space,
        desc('This sample status does not block the role preview.'),
      ],
    ];
  }
}
