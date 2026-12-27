part of 'main.dart';

extension _Services on _ShowcaseState {
  List<Widget> requestForm() {
    final blood = page == Screen.blood;
    final count = demo.stock[group]!;
    return [
      title(
        blood ? 'Find blood' : 'Ambulance pickup',
        blood
            ? '${demo.centre}  •  Demo inventory'
            : 'Preview a trip without contacting an ambulance.',
      ),
      if (blood) ...[
        txt('Blood group', 16, ink, 7),
        small,
        options(groups, group, (v) => update(() => group = v)),
        space,
        panel([
          badge('$count available', count >= units ? teal : red),
          space,
          txt('Units needed', 15, ink, 7),
          stepper(units, (n) => update(() => units = n)),
          if (units > count)
            desc(
              'The bank will need more stock before it can reserve these units.',
            ),
        ]),
      ] else ...[
        const RouteMap(0),
        space,
        input(
          'Pickup location',
          initial: pickup,
          onChange: (v) => pickup = v,
          icon: Icons.place_rounded,
        ),
      ],
      section(blood ? 'Receiving hospital' : 'Destination'),
      for (final h in hospitals)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: panel(
            [
              Row(
                children: [
                  Icon(
                    destination == h
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    color: destination == h ? blue : muted,
                  ),
                  gap,
                  Expanded(child: txt(h, 15, ink, 6)),
                ],
              ),
            ],
            pad: 12,
            tap: () => update(() => destination = h),
          ),
        ),
      space,
      action(blood ? 'Request blood' : 'Confirm pickup', () {
        final r = Request(
          demo.requests.first.number + 1,
          profile['Full name']!,
          blood || pickup.trim().isEmpty ? profile['Address']! : pickup.trim(),
          destination,
          group: blood ? group : '',
          units: blood ? units : 0,
        );
        demo.add(r);
        selected = r;
        change(() => stack.last = Screen.request);
      }, Icons.check_circle_outline_rounded),
      small,
      desc('This request is only visible in this offline demo.'),
    ];
  }

  List<Widget> tracking(Request r) {
    final manager = role == (r.blood ? Role.bank : Role.driver);
    final canAdvance = manager || role == Role.patient;
    final needsStock =
        r.blood && r.stage == 0 && r.units > demo.stock[r.group]!;
    final unavailable =
        role == Role.driver && !demo.available[Role.driver]! && r.stage == 0;
    final next = r.active
        ? (r.blood
              ? ['Reserve units', 'Mark ready', 'Confirm collection']
              : [
                  'Accept trip',
                  'Arrive at pickup',
                  'Start trip',
                  'Complete trip',
                ])[r.stage]
        : '';
    return [
      badge('${r.id}   •   ${r.status}', r.cancelled ? red : teal),
      small,
      txt(r.title, 27, ink, 8),
      space,
      if (!r.blood && !r.cancelled) ...[
        RouteMap(r.stage),
        small,
        txt(
          [
            'Waiting for a driver',
            'Estimated pickup in 4 min',
            'Driver at pickup',
            'Hospital in 6 min',
            'Arrived at hospital',
          ][r.stage],
          15,
          blue,
          7,
        ),
        small,
      ],
      if (r.active) ...[
        if (canAdvance) ...[
          if (needsStock) ...[
            desc(
              'Insufficient stock. Add units in the Blood Bank inventory to continue.',
            ),
            if (role == Role.bank)
              link('Manage inventory', () => go(Screen.inventory)),
          ] else if (unavailable)
            desc('Turn on availability on Home to accept this trip.')
          else
            action(
              role == Role.patient ? 'Simulate next step' : next,
              () => update(() => demo.advance(r)),
              Icons.arrow_forward_rounded,
              role == Role.patient ? blue : teal,
            ),
          if (role == Role.patient) ...[
            small,
            desc(
              'You can also switch to ${r.blood ? "Blood Bank" : "Ambulance Driver"} to update this request.',
            ),
          ],
        ],
        if (role == Role.donor) ...[
          if (demo.available[Role.donor]! || r.pledged)
            action(
              r.pledged ? 'Withdraw offer' : 'Offer to donate',
              () => update(() {
                r.pledged = !r.pledged;
                demo.events.insert(
                  0,
                  'Donor ${r.pledged ? "offered" : "withdrew"} • ${r.id}',
                );
              }),
              Icons.favorite_rounded,
              r.pledged ? ink : red,
            )
          else
            desc('Turn on availability on Home to offer a donation.'),
          small,
          desc('Sample offer only. No real donor matching or medical checks.'),
        ],
      ],
      if (!r.active)
        panel([
          txt(
            r.cancelled ? 'Request cancelled' : 'Request complete',
            17,
            r.cancelled ? red : teal,
            8,
          ),
          small,
          desc('No further action needed.'),
        ]),
      space,
      panel([
        data('Patient', r.name),
        if (!r.blood) ...[
          data('Pickup', r.place),
          if (r.stage > 0) data('Driver', demo.name(Role.driver)),
        ] else ...[
          data('Blood bank', demo.centre),
          data('Donor', r.pledged ? demo.name(Role.donor) : 'No offer'),
        ],
        data('Hospital', r.facility),
      ]),
      section('Progress'),
      panel([
        for (int i = 0; i < r.steps.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Icon(
                  i <= r.stage
                      ? Icons.check_circle_rounded
                      : Icons.circle_outlined,
                  color: i <= r.stage ? teal : line,
                ),
                gap,
                Expanded(
                  child: txt(r.steps[i], 15, i <= r.stage ? ink : muted, 6),
                ),
              ],
            ),
          ),
        if (r.cancelled) txt('Cancelled', 15, red, 7),
      ]),
      space,
      if (r.active && role == Role.patient && (r.blood || r.stage < 3))
        link(
          'Cancel request',
          () => confirm(
            'Cancel ${r.id}?',
            'This closes the demo request.',
            'Cancel request',
            () => update(() => demo.cancel(r)),
          ),
          red,
        ),
      link('Back to home', () => tab(0)),
    ];
  }

  Future<void> stockEditor(String g) async {
    int n = demo.stock[g]!;
    final result = await showDialog<int>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (ctx, redraw) => AlertDialog(
          title: Text('Stock  •  $g'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              desc('Available units'),
              small,
              stepper(n, (v) => redraw(() => n = v), min: 0, max: 999),
            ],
          ),
          actions: [
            link('Cancel', () => Navigator.pop(c)),
            link('Save stock', () => Navigator.pop(c, n), teal),
          ],
        ),
      ),
    );
    if (result != null && mounted) {
      update(() {
        demo.stock[g] = result;
        demo.events.insert(0, '$g inventory updated • $result units');
      });
    }
  }

  List<Widget> inventory() => [
    title('Blood inventory', demo.centre),
    desc('Tap a blood group to change the available units.'),
    space,
    for (final g in groups)
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: panel([
          Row(
            children: [
              SizedBox(width: 54, child: txt(g, 20, red, 8)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    txt('${demo.stock[g]} units', 15, ink, 7),
                    small,
                    LinearProgressIndicator(
                      minHeight: 6,
                      value: (demo.stock[g]! / 25).clamp(0, 1).toDouble(),
                      color: demo.stock[g]! < 5 ? red : teal,
                      backgroundColor: line,
                      borderRadius: round(),
                    ),
                    if (demo.stock[g]! < 5) ...[
                      small,
                      txt('Low stock', 12, red, 7),
                    ],
                  ],
                ),
              ),
              gap,
              const Icon(Icons.edit_outlined, color: muted),
            ],
          ),
        ], tap: () => stockEditor(g)),
      ),
  ];
  void ask(String q) {
    q = q.trim();
    if (q.isEmpty) {
      return;
    }
    final s = q.toLowerCase();
    final answer = s.contains('ambulance') || s.contains('trip')
        ? 'On Patient Home, choose Request ambulance and confirm a pickup. Switch to Ambulance Driver to accept the same request.'
        : s.contains('don')
        ? 'Open Voluntary Donor, turn on availability and select a request. Tap Offer to donate to show your response.'
        : s.contains('blood')
        ? 'On Patient Home, open Find blood, choose a group, set the units and select a hospital. The Blood Bank role can reserve the units.'
        : s.contains('profile')
        ? 'Open Profile and tap Edit profile. Save your changes on the second screen.'
        : 'I can explain ambulance requests, blood orders, donations and profile settings. I can’t provide medical advice or contact emergency services.';
    update(() {
      chat.clear();
      demo.messages.add((user: true, text: q));
      demo.messages.add((user: false, text: answer));
    });
    FocusScope.of(context).unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients && page == Screen.assistant) {
        scroll.animateTo(
          scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      }
    });
  }

  List<Widget> assistant() => [
    Row(
      children: [
        art('assistant', 65),
        gap,
        Expanded(child: txt('Health assistant', 23, ink, 8)),
      ],
    ),
    space,
    desc(
      'Offline app guide with preset replies. No medical advice or live support.',
    ),
    space,
    for (final m in demo.messages)
      Padding(
        padding: EdgeInsets.only(
          bottom: 10,
          left: m.user ? 30 : 0,
          right: m.user ? 0 : 30,
        ),
        child: panel([
          txt(m.text, 15, m.user ? white : ink, 5),
        ], color: m.user ? blue : white),
      ),
    Wrap(
      spacing: 7,
      runSpacing: 5,
      children: [
        for (final q in ['Ambulance', 'Find blood', 'Donate', 'Profile'])
          ActionChip(label: Text(q), onPressed: () => ask(q)),
      ],
    ),
    space,
    TextField(
      controller: chat,
      textInputAction: TextInputAction.send,
      onSubmitted: ask,
      decoration: InputDecoration(
        hintText: 'Ask about the app',
        suffixIcon: IconButton(
          tooltip: 'Send',
          icon: const Icon(Icons.send_rounded),
          onPressed: () => ask(chat.text),
        ),
      ),
    ),
    if (demo.messages.length > 1)
      link(
        'Clear chat',
        () => update(() => demo.messages.removeRange(1, demo.messages.length)),
      ),
  ];
}
