part of 'assistant_flow.dart';

/// Steps 2 and 3: a test trip, and a change to it
extension on _AssistantFlowState {
  /// The name the test trip gets, which no trip had before
  String? _testName() => _trip?.nameFor(ref.watch(testTripsAskedProvider), [
        for (final trip in ref.watch(userTripsProvider).value ?? <Trip>[])
          trip.title,
      ]);

  Widget _askForTrip(AssistantInfo who, AssistantProgress progress) {
    final name = _testName();
    final request =
        _trip?.request(ref.read(currentTimeProvider), name: name) ??
            _own.text.trim();
    if (progress.sent) {
      return _frame(
        2,
        title: 'Copied. Now switch to ${who.called}',
        footer: _copiedFooter(who, request),
        _copied(who, 'the request', 'and watch the trip appear',
            'the first plan'),
      );
    }
    return _frame(
      2,
      title: 'Ask ${who.called} for a test trip',
      footer: [
        ValueListenableBuilder(
          valueListenable: _own,
          builder: (_, own, _) => FilledButton.icon(
            key: const ValueKey('assistant_copy_trip'),
            onPressed: _trip == null && own.text.trim().isEmpty
                ? null
                : () async {
                    final trips = ref.read(userTripsProvider).value ?? [];
                    await _copy(request);
                    if (_trip != null) {
                      final asked = ref.read(testTripsAskedProvider.notifier);
                      // The copied name is never asked for again
                      final number =
                          int.tryParse(name!.split(' ').last) ?? 1;
                      await asked.choose(number);
                    }
                    await _flow.go(AssistantStage.trip,
                        known: {for (final trip in trips) trip.id});
                    await _flow.sent();
                  },
            icon: const Icon(Icons.copy_rounded, size: 20),
            label: const Text('Copy the request'),
          ),
        ),
      ],
      [
        _muted('Trippy wrote the request. You paste it in ${who.called}.'),
        _carry(who, 'the request', 'and watch the trip appear'),
        Wrap(spacing: TideSpace.s2, runSpacing: TideSpace.s2, children: [
          for (final trip in TestTrip.values)
            TideChip(trip.label,
                selected: _trip == trip,
                onTap: () => _choose(() => _trip = trip)),
          TideChip('My own',
              selected: _trip == null, onTap: () => _choose(() => _trip = null)),
        ]),
        if (_trip == null)
          TextField(
            key: const ValueKey('assistant_own_request'),
            controller: _own,
            minLines: 3,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Your request',
              hintText: 'Use Trippy to plan a week in …',
              alignLabelWithHint: true,
            ),
          )
        else
          RequestText(request),
        Text('A test trip is yours alone. You can delete it at the end.',
            style: TideText.detail.copyWith(color: context.tide.inkMuted)),
      ],
    );
  }

  // Extensions cannot call setState directly
  void _choose(VoidCallback change) {
    change();
    _show(_aside);
  }

  Widget _watch(AssistantInfo who, AssistantProgress progress) {
    final tripId = progress.tripId!;
    final trip = (ref.watch(userTripsProvider).value ?? const <Trip>[])
        .where((t) => t.id == tripId)
        .firstOrNull;
    if (trip == null) {
      return _frame(2, title: 'The trip is gone', footer: [
        FilledButton(
          onPressed: () => _flow.go(AssistantStage.trip),
          child: const Text('Ask again'),
        ),
      ], [
        _muted('It was deleted, or you lost access to it.'),
      ]);
    }
    final plans = ref.watch(plansOfTripProvider(tripId));
    final count = plans.activities.length + plans.stays.length +
        plans.flights.length;
    if (count != _arrived) {
      _arrived = count;
      _waitFrom(DateTime.now());
    } else {
      _waitFrom(_waitingSince ?? DateTime.now());
    }
    final days = DateUtils.dateOnly(trip.endDate)
            .difference(DateUtils.dateOnly(trip.startDate))
            .inHours ~/
        24 +
        1;
    final planned = {
      for (final a in plans.activities) DateUtils.dateOnly(a.date),
    };
    final complete = planned.length >= days;
    final sorted = [...plans.activities]..sort((a, b) {
        final byDay = a.date.compareTo(b.date);
        return byDay != 0 ? byDay : a.startTime.compareTo(b.startTime);
      });
    final done = Icon(Icons.check_rounded,
        size: 22, color: context.tide.primary, semanticLabel: 'Added');
    Widget mark(PlanKind kind) => Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
              color: kind.tint(context.tide),
              borderRadius: BorderRadius.circular(TideRadius.small)),
          child: Icon(kind.icon, size: 20, color: kind.on(context.tide)),
        );
    String amount(int n, String one) => n == 1 ? '1 $one' : '$n ${one}s';
    final stays = amount(plans.stays.length, 'stay');

    return _frame(
      2,
      subtitle: complete
          ? 'Step 2 of 3 done'
          : '${who.name} is planning',
      footer: [
        FilledButton(
          key: const ValueKey('assistant_open_trip'),
          onPressed: sorted.isEmpty
              ? null
              : () {
                  // The second day is the first full one
                  final second = DateUtils.dateOnly(trip.startDate)
                      .add(const Duration(hours: 36));
                  final day = DateUtils.dateOnly(second);
                  _flow.go(AssistantStage.planned);
                  _openTrip(tripId,
                      planned.contains(day) ? day : sorted.first.date);
                },
          child: const Text('Open my trip'),
        ),
      ],
      [
        SurfaceBlock(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: 120, child: TripPicture.of(trip)),
              Padding(
                padding: const EdgeInsets.all(TideSpace.s4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(trip.title, style: TideText.heading),
                    Text(
                        DateFormatters.formatTripDateRange(
                            trip.startDate, trip.endDate),
                        style: TideText.detail
                            .copyWith(color: context.tide.inkMuted)),
                    const SizedBox(height: TideSpace.s3),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                          [
                            amount(days, 'day'),
                            plans.activities.length == 1
                                ? '1 activity'
                                : '${plans.activities.length} activities',
                            stays,
                          ].join(' · '),
                          style: TideText.bodyStrong),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (count > 0) ...[
          const GroupTitle('Just added'),
          RowBlock(children: [
            for (final stay in plans.stays)
              RowEntry(
                leading: mark(PlanKind.stay),
                title: stay.name,
                subtitle:
                    '${DateFormatters.shortDate.format(stay.checkInDate)} – '
                    '${DateFormatters.shortDate.format(stay.checkOutDate)}',
                end: done,
              ),
            for (final flight in plans.flights)
              RowEntry(
                  leading: mark(PlanKind.flight),
                  title: flightName(flight),
                  end: done),
            for (final a in sorted)
              RowEntry(
                leading: mark(PlanKind.of(a.category)),
                title: a.title,
                subtitle: '${DateFormatters.shortDate.format(a.date)}, '
                    '${activityTime(a)}',
                end: done,
              ),
          ]),
        ],
        if (!complete && _isLate)
          NoteBanner(
            key: const ValueKey('assistant_unfinished'),
            icon: Icons.help_outline_rounded,
            tone: NoteTone.warn,
            title: '${who.name} may have stopped',
            text: 'Some days have no plans yet. Ask it to go on, or open the '
                'trip as it is.',
            action: TextButton.icon(
              onPressed: () => copyText(
                  context,
                  'Please finish my Trippy trip “${trip.title}”: some days '
                  'have no plans yet.',
                  message: 'Copied. Now paste it in ${who.called}.'),
              icon: const Icon(Icons.copy_rounded, size: 20),
              label: const Text('Copy a reminder'),
            ),
          )
        else if (!complete)
          const WaitingLine('More plans appear here as they are added.'),
      ],
    );
  }

  Widget _askForChange(AssistantInfo who, AssistantProgress progress) {
    final tripId = progress.tripId;
    final trip = (ref.watch(userTripsProvider).value ?? const <Trip>[])
        .where((t) => t.id == tripId)
        .firstOrNull;
    if (tripId == null || trip == null) return _finish(who, progress);
    // Keeps the plans there, to compare the changed ones with
    final plans = ref.watch(plansOfTripProvider(tripId)).activities;
    final request = testChanges[_change].$3(trip.title);
    if (progress.sent && progress.stage == AssistantStage.change) {
      return _frame(
        3,
        title: 'Copied. Now switch to ${who.called}',
        footer: _copiedFooter(who, request),
        _copied(who, 'the request', 'and see what changed', 'the change'),
      );
    }
    return _frame(
      3,
      title: 'Ask ${who.called} to change it',
      footer: [
        FilledButton.icon(
          key: const ValueKey('assistant_copy_change'),
          onPressed: () async {
            await _copy(request);
            await _flow.go(AssistantStage.change,
                plans: PlanChanges.describe(plans));
            await _flow.sent();
          },
          icon: const Icon(Icons.copy_rounded, size: 20),
          label: const Text('Copy the request'),
        ),
      ],
      [
        _muted('Same as before: copy here, paste in ${who.called}, come '
            'back.'),
        _carry(who, 'the request', 'and see what changed'),
        RowBlock(children: [
          for (final (i, (title, text, _)) in testChanges.indexed)
            RowEntry(
              icon: const [
                Icons.schedule_rounded,
                Icons.umbrella_outlined,
                Icons.restaurant_rounded
              ][i],
              title: title,
              subtitle: text,
              selected: _change == i,
              onTap: () => _choose(() => _change = i),
            ),
        ]),
        RequestText(request),
      ],
    );
  }

  Widget _finish(AssistantInfo who, AssistantProgress progress) {
    final tripId = progress.tripId;
    final trip = (ref.watch(userTripsProvider).value ?? const <Trip>[])
        .where((t) => t.id == tripId)
        .firstOrNull;
    return PopScope(
      onPopInvokedWithResult: (popped, _) {
        if (popped) _flow.end();
      },
      child: _frame(
        3,
        subtitle: 'All 3 steps done',
        leaves: false,
        footer: [
          FilledButton(
            key: const ValueKey('assistant_own_trip'),
            onPressed: () {
              _flow.end();
              final navigator = Navigator.of(context)
                ..popUntil((route) => route.isFirst);
              ref.read(navigationProvider.notifier).openTrips();
              openTripEditor(navigator.context);
            },
            child: const Text('Plan my own trip'),
          ),
        ],
        [
          DoneMark('You and ${who.called} are ready',
              'Ask in ${who.called}, see it in Trippy. On all your devices.'),
          const GroupTitle('Try next'),
          RowBlock(children: [
            for (final (title, text) in thingsToAsk.take(2))
              RowEntry(
                title: title,
                subtitle: '“$text”',
                end: Icon(Icons.copy_rounded,
                    size: 20, color: context.tide.inkMuted),
                onTap: () => copyText(context, text,
                    message: 'Copied. Now paste it in ${who.called}.'),
              ),
          ]),
          if (trip != null && _keepsTrip != true) ...[
            const GroupTitle('The test trip'),
            ButtonRow(children: [
              OutlinedButton(
                key: const ValueKey('assistant_keep_trip'),
                onPressed: () => _choose(() => _keepsTrip = true),
                child: const Text('Keep it'),
              ),
              TextButton.icon(
                key: const ValueKey('assistant_delete_trip'),
                style: dangerTextButton(context),
                onPressed: () => _deleteTrip(trip),
                icon: const Icon(Icons.delete_outline_rounded, size: 20),
                label: const Text('Delete it'),
              ),
            ]),
          ],
        ],
      ),
    );
  }

  Future<void> _deleteTrip(Trip trip) async {
    final agreed = await confirmDelete(context, trip.title,
        text: 'The test trip and its plans are deleted for good.');
    if (!agreed || !mounted) return;
    await attempt(
      context,
      () => ref.read(tripRepositoryProvider).deleteTrip(trip.id),
      failed: 'The test trip could not be deleted',
      done: 'Test trip deleted',
    );
  }
}
