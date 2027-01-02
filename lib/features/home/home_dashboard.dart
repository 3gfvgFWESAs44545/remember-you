part of 'home_page.dart';

/// The cards on Home: Next up or what's happening today, Heads up, Keep in
/// touch, Your lists and Coming up.
extension _HomeDashboard on _HomePageState {
  int _daysUntil(DateTime due) {
    final today = DateUtils.dateOnly(DateTime.now());
    return DateTime.utc(
      due.year,
      due.month,
      due.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  }

  String _kindLabel(_Upcoming item) => switch (item.area) {
    Area.people => 'Birthday',
    Area.admin => 'Life Admin',
    _ when item.art.isMilestoneArt => 'Milestone',
    _ => 'Occasion',
  };

  String? _tickedOff(OccasionProgress? progress) =>
      progress == null || progress.total == 0
      ? null
      : '${progress.total - progress.left} of ${progress.total} ticked off';

  String? _giftStatus(OccasionProgress? progress) {
    if (progress == null || progress.gifts == 0) return null;
    if (progress.bought == progress.gifts) {
      return progress.gifts == 1 ? 'Gift bought' : 'All gifts bought';
    }
    if (progress.gifts == 1) return 'Gift not bought yet';
    return '${progress.bought} of ${progress.gifts} gifts bought';
  }

  Widget _artFor(_Upcoming item, double size, {bool plain = false}) =>
      item.area == Area.admin
      ? LifeAdminArtwork(title: item.title, size: size)
      : OccasionArtwork(art: item.art, size: size, plain: plain || item.gentle);

  /// Whether the title or date on the top card reaches the corner its
  /// decoration is in, so the decoration should fade back.
  bool _wordsReachCorner(String title, String? date, double cardWidth) {
    // The words start after the padding, the icon and its gap, and stop
    // before the chevron.
    const before = 16.0 + 52 + 14;
    final text = TextPainter(
      text: TextSpan(
        children: [
          TextSpan(text: title, style: _topTitleStyle),
          if (date != null) TextSpan(text: '\n$date', style: _topDateStyle),
        ],
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: math.max(0, cardWidth - before - 24 - 16));
    final end = before + text.width;
    text.dispose();
    final corner = cardWidth - 92 * FestiveDecoration.scaleFor(cardWidth);
    return end > corner;
  }

  static const _topTitleStyle = TextStyle(
    fontFamily: appFont,
    fontSize: 22,
    height: 1.15,
    fontWeight: FontWeight.w800,
  );

  static const _topDateStyle = TextStyle(
    fontFamily: appFont,
    fontSize: 15,
    fontWeight: FontWeight.w600,
  );

  /// A big card at the top: the next thing to plan for, or something that's
  /// happening today. Occasions and birthdays fill with colour on the day.
  /// Life Admin and remembering someone stay quiet, and the rest are dressed
  /// up for the occasion.
  Widget _topCard(_Upcoming item, int index) {
    final days = _daysUntil(item.due);
    final when = switch (days) {
      < 0 => '${-days} ${days == -1 ? 'DAY' : 'DAYS'} OVERDUE',
      0 when item.area == Area.admin => 'DUE TODAY',
      0 => 'TODAY',
      1 => 'TOMORROW',
      _ => 'IN $days DAYS',
    };
    // Today's date is already at the top of Home.
    final date = days == 0
        ? null
        : datedFrom(item.due, DateUtils.dateOnly(DateTime.now()));
    final colour = switch (item.area) {
      Area.admin => AreaColour.admin,
      Area.occasions => AreaColour.occasions,
      _ => AreaColour.birthdays,
    };
    final lit = days == 0 && item.area != Area.admin && !item.gentle;
    final quiet = lit ? colour.onFill : muted;
    final festive =
        !festiveCards.value ||
            days < 0 ||
            item.area == Area.admin ||
            item.gentle
        ? null
        : FestiveLook.of(item.art.iconKey, age: item.age);
    final progress = item.progress;
    final ticked = _tickedOff(progress);
    final gifts = _giftStatus(progress);
    final open = _syncing ? null : () => _openUpcoming(item);
    return Container(
      key: ValueKey(index == 0 ? 'home-next-up' : 'home-next-up-$index'),
      decoration: BoxDecoration(
        color: lit ? colour.fill : porcelain,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: lit ? colour.fill : rule),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0f1e2433),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: open,
          child: _dressed(
            festive,
            title: item.title,
            date: date,
            lit: lit,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (festive?.icon case final icon?)
                      FestiveIconTile(
                        icon,
                        tint: lit
                            ? Color.lerp(
                                colour.fill,
                                const Color(0xffffffff),
                                .86,
                              )!
                            : festive!.tint,
                      )
                    else if (lit)
                      RyIconTile.plain(
                        item.art.iconKey,
                        size: 52,
                        ink: colour.onFill,
                        tint: colour.onFill.withValues(alpha: .16),
                      )
                    else
                      _artFor(item, 52),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lit
                                ? 'It’s happening right now!'
                                : days == 0
                                ? when
                                : 'NEXT UP · $when',
                            style: lit
                                ? TextStyle(
                                    color: colour.onFill,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  )
                                : TextStyle(
                                    color: days < 0
                                        ? coral
                                        : festive?.ink ?? colour.foreground,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.6,
                                  ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.title,
                            style: _topTitleStyle.copyWith(
                              color: lit ? colour.onFill : null,
                            ),
                          ),
                          if (date != null) ...[
                            const SizedBox(height: 3),
                            Text(
                              date,
                              style: _topDateStyle.copyWith(color: muted),
                            ),
                          ],
                        ],
                      ),
                    ),
                    // The whole card opens the plan; the chevron says so.
                    Icon(Icons.chevron_right_rounded, color: quiet),
                  ],
                ),
                if (item.area == Area.admin && item.nextStep != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    'Next: ${item.nextStep}',
                    style: TextStyle(color: muted),
                  ),
                ],
                if (ticked != null) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text(ticked, style: TextStyle(color: quiet)),
                      ),
                      if (gifts != null)
                        Text(gifts, style: TextStyle(color: quiet)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Stack(
                    children: [
                      LinearProgressIndicator(
                        value: progress!.completedFraction,
                        semanticsLabel:
                            'Plan progress, ${progress.total - progress.left} of ${progress.total} done',
                        borderRadius: BorderRadius.circular(8),
                        minHeight: 7,
                        color: lit ? colour.onFill : festive?.ink,
                        backgroundColor: lit
                            ? colour.onFill.withValues(alpha: .22)
                            : track,
                      ),
                      if (festive != null && festive.stripedBar && !lit)
                        Positioned.fill(
                          child: CandyStripes(
                            value: progress.completedFraction,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Puts the occasion's decoration behind what's on the top card.
  Widget _dressed(
    FestiveLook? festive, {
    required String title,
    required String? date,
    required bool lit,
    required Widget child,
  }) {
    final words = Padding(padding: const EdgeInsets.all(16), child: child);
    if (festive == null) return words;
    return Stack(
      children: [
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, card) => FestiveDecoration(
              festive,
              lit: lit,
              crowded: _wordsReachCorner(title, date, card.maxWidth),
            ),
          ),
        ),
        words,
      ],
    );
  }

  /// One row under Coming up: a date block, what it is, and its icon.
  Widget _comingUpRow(_Upcoming item) {
    final days = _daysUntil(item.due);
    const weekdays = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
    final weekday = weekdays[item.due.weekday - 1];
    const months = [
      'JAN',
      'FEB',
      'MAR',
      'APR',
      'MAY',
      'JUN',
      'JUL',
      'AUG',
      'SEP',
      'OCT',
      'NOV',
      'DEC',
    ];
    final now = DateTime.now();
    // The month shows once a date leaves this month, and the year once it
    // leaves this year, such as "JAN ’27".
    final short = (item.due.year % 100).toString().padLeft(2, '0');
    final month = item.due.year == now.year && item.due.month == now.month
        ? null
        : item.due.year != now.year
        ? '${months[item.due.month - 1]} ’$short'
        : months[item.due.month - 1];
    final progress = item.progress;
    final detail = [
      if (days < 0)
        '${-days} ${days == -1 ? 'day' : 'days'} overdue'
      else
        _kindLabel(item),
      if (item.area == Area.admin && item.nextStep != null)
        'Next: ${item.nextStep}'
      else
        ?_tickedOff(progress),
    ].join(' · ');
    return InkWell(
      onTap: _syncing ? null : () => _openUpcoming(item),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          children: [
            SizedBox(
              width: 52,
              child: Column(
                key: ValueKey('date-block-${item.recordId}'),
                children: [
                  Text(
                    weekday,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: muted,
                    ),
                  ),
                  Text(
                    '${item.due.day}',
                    style: TextStyle(
                      fontSize: 24,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                      color: days < 0 ? coral : ink,
                    ),
                  ),
                  if (month != null)
                    Text(
                      month,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.visible,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: days < 0 ? coral : muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            _artFor(item, 36),
          ],
        ),
      ),
    );
  }

  /// Faces of the people due a catch-up, with a nudge for the first.
  Widget? _keepInTouch(DateTime today) {
    if (_catchUps.isEmpty) return null;
    final first = _catchUps.first;
    final firstName = (first.person.fields['title'] ?? '').split(' ').first;
    final last = first.keep.lastEntry;
    final nudge = last == null
        ? 'Time to catch up with $firstName.'
        : 'It’s been ${agoLabel(last.date, today).replaceFirst(' ago', '')} '
              'since you ${switch (last.how) {
                CatchUpWay.saw => 'saw',
                CatchUpWay.called => 'called',
                CatchUpWay.messaged => 'messaged',
                CatchUpWay.video => 'video called',
              }} $firstName.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _HomeHeading(
          'Keep in touch',
          action: 'See all',
          onAction: _syncing ? null : () => _open(Area.people),
        ),
        Container(
          key: const ValueKey('home-keep-in-touch'),
          padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
          decoration: BoxDecoration(
            color: porcelain,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: rule),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  for (final item in _catchUps.take(4))
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: _syncing
                            ? null
                            : () => _openPerson(item.person.id),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(
                            children: [
                              KeepInTouchAvatar(
                                item.person.fields['title'] ?? '',
                                size: 52,
                                ring: keepInTouchColour(item.keep, today),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                (item.person.fields['title'] ?? '')
                                    .split(' ')
                                    .first,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                keepInTouchStatus(item.keep, today),
                                maxLines: 1,
                                style: TextStyle(
                                  color: keepInTouchColour(item.keep, today),
                                  fontWeight: FontWeight.w600,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              Divider(height: 24, color: rule),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  children: [
                    Icon(
                      Icons.local_cafe_outlined,
                      size: 18,
                      color: AreaColour.lists.foreground,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        nudge,
                        style: TextStyle(color: muted, fontSize: 13.5),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Shopping and Tasks, shown only when there's something on them to do.
  Widget? _yourLists() {
    final lists = _listsToDo;
    final cards = [
      if (lists.shopping case final count? when count > 0)
        _ListCard(
          key: const ValueKey('home-list-shopping'),
          art: 'section-shopping',
          title: 'Shopping',
          detail: '$count to get',
          onTap: _syncing ? null : () => _open(Area.shopping),
        ),
      if (lists.tasks case final count? when count > 0)
        _ListCard(
          key: const ValueKey('home-list-tasks'),
          art: 'tasks',
          title: 'Tasks',
          detail: lists.tasksDue > 0
              ? '${lists.tasksDue} due today'
              : '$count to do',
          onTap: _syncing ? null : () => _open(Area.tasks),
        ),
    ];
    if (cards.isEmpty) return null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _HomeHeading(
          'Your lists',
          action: 'All lists',
          onAction: _syncing ? null : () => _open(Area.more),
        ),
        Row(
          children: [
            for (final (index, card) in cards.indexed) ...[
              if (index > 0) const SizedBox(width: 10),
              Expanded(child: card),
            ],
          ],
        ),
      ],
    );
  }

  /// Asks about lists left on this phone from before the household.
  /// Your own birthday opens your page, as there's no plan to show you.
  Future<void> _openUpcoming(_Upcoming item) =>
      item.area == Area.people && item.recordId == _me
      ? _openPerson(item.recordId)
      : _open(item.area, recordId: item.recordId);

  Widget _aboutYouCard() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        key: const ValueKey('home-about-you'),
        leading: Icon(Icons.cake_outlined, color: coral),
        title: const Text('Add yourself to your household'),
        subtitle: const Text(
          'So they know when your birthday is and what you’d like.',
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: _syncing
            ? null
            : () => unawaited(showAboutYou(context, widget.database)),
      ),
    ),
  );

  Widget _personalListsCard() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        key: const ValueKey('home-personal-lists'),
        leading: Icon(Icons.inventory_2_outlined, color: coral),
        title: const Text('You still have old lists on this phone'),
        subtitle: const Text(
          'They’re from before the household. Choose what to bring in and '
          'clear the rest.',
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: _syncing ? null : () => unawaited(_openPersonalLists()),
      ),
    ),
  );

  /// Warns about the nearest Life Admin item and says what to do about it.
  Widget? _headsUp(List<_Upcoming> upcoming, {_Upcoming? except}) {
    final today = DateUtils.dateOnly(DateTime.now());
    final soon = DateTime(today.year, today.month, today.day + 14);
    final item = upcoming
        .where((item) => item.area == Area.admin && !item.due.isAfter(soon))
        .firstOrNull;
    if (item == null || item == except) return null;
    final overdue = item.due.isBefore(today);
    final days = _daysUntil(item.due);
    final when = overdue
        ? 'is overdue'
        : switch (days) {
            0 => 'is due today',
            1 => 'is due tomorrow',
            _ => 'is due in $days days',
          };
    final tint = palette.dark
        ? const Color(0xffffb59a)
        : const Color(0xff8a2f1c);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: palette.dark ? const Color(0xff3d2a20) : const Color(0xffFBE4DC),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          key: const ValueKey('home-heads-up'),
          borderRadius: BorderRadius.circular(18),
          onTap: _syncing
              ? null
              : () => _open(Area.admin, recordId: item.recordId),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Row(
              children: [
                Icon(Icons.notifications_none_rounded, color: tint),
                const SizedBox(width: 12),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(
                          text: 'Heads up: ',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        TextSpan(
                          text:
                              '${item.title} $when.'
                              '${item.nextStep == null ? '' : ' Next: ${item.nextStep}.'}',
                        ),
                      ],
                    ),
                    style: TextStyle(color: tint, height: 1.35),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: tint),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _homeHeader() => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: PageHeader(
      subtitle: MaterialLocalizations.of(
        context,
      ).formatFullDate(DateTime.now()),
      title: _household ? 'Our page' : 'Today’s page',
      actions: [
        if (_household && widget.syncStatus != null) _syncButton(),
        CircleIconButton(
          icon: Icons.settings_outlined,
          tooltip: 'Settings',
          onPressed: _syncing ? null : _showAppSettings,
        ),
      ],
    ),
  );

  /// A cloud by the gear that shows whether the household is syncing. Tap it
  /// to sync now and see how it went.
  Widget _syncButton() => ValueListenableBuilder(
    valueListenable: widget.syncStatus!,
    builder: (context, status, _) {
      final (icon, colour, label) = _syncLook(status);
      return IconButton(
        key: const ValueKey('home-sync'),
        tooltip: label,
        onPressed: _showSyncSheet,
        style: IconButton.styleFrom(
          backgroundColor: porcelain,
          foregroundColor: colour,
          fixedSize: const Size.square(44),
          side: BorderSide(color: status.failed ? colour : rule),
        ),
        icon: status.syncing
            ? SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: colour),
              )
            : Icon(icon, size: 20),
      );
    },
  );

  (IconData, Color, String) _syncLook(HouseholdSyncStatus status) {
    if (status.syncing) return (Icons.sync_rounded, ink, 'Syncing');
    if (status.failed) return (Icons.cloud_off_rounded, coral, 'Sync problem');
    if (status.lastSynced != null) {
      return (Icons.cloud_done_outlined, pine, 'Household synced');
    }
    return (Icons.cloud_outlined, muted, 'Not synced yet');
  }

  String _syncedAgo(DateTime when) {
    final minutes = DateTime.now().difference(when).inMinutes;
    if (minutes < 1) return 'just now';
    if (minutes < 60) return '$minutes min ago';
    final local = MaterialLocalizations.of(context);
    final time = local.formatTimeOfDay(TimeOfDay.fromDateTime(when));
    return DateUtils.isSameDay(when, DateTime.now())
        ? 'at $time'
        : '${local.formatShortDate(when)} at $time';
  }

  Future<void> _showSyncSheet() async {
    final status = widget.syncStatus!;
    final sheet = showSheet<void>(
      context,
      isScrollControlled: false,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
          child: ValueListenableBuilder(
            valueListenable: status,
            builder: (context, current, _) {
              final (icon, colour, _) = _syncLook(current);
              final last = current.lastSynced;
              final (title, detail) = current.syncing
                  ? (
                      'Checking your household…',
                      'Sending your changes and fetching everyone else’s.',
                    )
                  : current.failed
                  ? (
                      'Couldn’t sync',
                      '${current.problem ?? 'Something went wrong.'} '
                          'Your changes are safe on this phone.',
                    )
                  : last != null
                  ? (
                      'Connected and up to date',
                      'Last synced ${_syncedAgo(last)}.'
                          '${current.automatic ? ' It keeps syncing while the app is open.' : ''}',
                    )
                  : ('Not synced yet', 'Tap Sync now to connect.');
              return Column(
                key: const ValueKey('sync-sheet'),
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(icon, color: colour, size: 30),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(detail, style: const TextStyle(height: 1.4)),
                  const SizedBox(height: 10),
                  Text(
                    'Household: ${widget.householdRepository}',
                    style: TextStyle(color: muted, fontSize: 13),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: current.syncing ? null : _syncHousehold,
                    icon: const Icon(Icons.sync_rounded),
                    label: Text(current.failed ? 'Try again' : 'Sync now'),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
    if (!status.value.syncing) unawaited(_syncHousehold());
    await sheet;
  }
}
