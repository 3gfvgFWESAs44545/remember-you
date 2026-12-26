part of 'home_page.dart';

/// Moving around the app: opening sections, the bottom bar, the + button
/// and the settings pages.
extension _HomeNavigation on _HomePageState {
  void _notificationSettings() {
    _sectionNavigator.currentState!.push<void>(
      MaterialPageRoute(
        builder: (_) => NotificationSettingsPage(
          database: _notifications.settingsDatabase,
          notifications: _notifications,
        ),
      ),
    );
  }

  Future<void> _open(
    Area area, {
    int? recordId,
    bool add = false,
    bool replaceStack = false,
  }) async {
    final navigator = _sectionNavigator.currentState!;
    final settings = RouteSettings(arguments: recordId == null ? area : null);
    _update(() => _activeArea = area);
    Widget buildArea(BuildContext context) => switch (area) {
      Area.shopping => ShoppingPage(
        database: widget.database,
        title: _household ? 'Household shopping' : 'Shopping List',
        onSync: _household ? _syncHousehold : null,
        addOnOpen: add,
        showAddButton: false,
        showAppBar: false,
      ),
      Area.recommendations => RecommendationsPage(
        database: widget.database,
        addOnOpen: add,
      ),
      Area.tasks || Area.wishes => OptionalListPage(
        database: widget.database,
        list: area.list!,
        addOnOpen: add,
        highlightRecordId: recordId,
        onChanged: _refreshNotifications,
      ),
      Area.people => PeoplePage(
        database: widget.database,
        addOnOpen: add,
        embedded: true,
        openBirthdayId: recordId,
        reminderPreferences: _notifications.settingsDatabase,
        onRecordsChanged: _refreshNotifications,
      ),
      Area.more => ListsPage(
        database: widget.database,
        openList: (list) => _open(Area.forAppList(list)),
        openListSettings: _openListSettings,
        offTheBar: [
          for (final (destination, area, colour) in [
            (DockDestination.occasions, Area.occasions, AreaColour.occasions),
            (DockDestination.people, Area.people, AreaColour.birthdays),
            (DockDestination.gifts, Area.gifts, AreaColour.birthdays),
          ])
            if (!_dock.contains(destination))
              (
                label: destination.label,
                icon: destination.icon,
                colour: colour,
                open: () => _open(area),
              ),
        ],
      ),
      _ => PlanningPage(
        database: widget.database,
        kind: switch (area) {
          Area.occasions => RecordKind.occasions,
          Area.gifts => RecordKind.gifts,
          Area.admin => RecordKind.renewals,
          Area.people ||
          Area.shopping ||
          Area.recommendations ||
          Area.tasks ||
          Area.wishes ||
          Area.more => throw StateError('This area opens its own page'),
        },
        title: area.title,
        icon: area.icon,
        tint: area.tint,
        addOnOpen: add,
        showAddButton: false,
        showAppBar: recordId != null,
        openOccasionId: area == Area.occasions ? recordId : null,
        openRenewalId: area == Area.admin ? recordId : null,
        onRecordsChanged: _refreshNotifications,
        reminderPreferences: _notifications.settingsDatabase,
      ),
    };
    final route = replaceStack
        ? navigator.pushAndRemoveUntil<void>(
            PageRouteBuilder<void>(
              settings: settings,
              pageBuilder: (context, _, _) => buildArea(context),
              transitionDuration: Duration.zero,
              reverseTransitionDuration: Duration.zero,
            ),
            (route) => route.isFirst,
          )
        : navigator.push<void>(
            MaterialPageRoute(builder: buildArea, settings: settings),
          );
    await route;
    if (mounted) {
      _refreshHome(() {
        if (!navigator.canPop()) _activeArea = null;
        _upcoming = _loadUpcoming();
      });
    }
  }

  void _select(Area? area) {
    if (area == null) {
      _sectionNavigator.currentState!.popUntil((route) => route.isFirst);
    } else {
      unawaited(_open(area, replaceStack: true));
    }
  }

  Future<void> _refreshDock() async {
    try {
      final layout = await loadDock(
        widget.database,
        enabledLists: await widget.database.readEnabledLists(),
      );
      if (mounted) _update(() => _dock = layout);
    } catch (error, stack) {
      logError(error, stack);
      // Keep the available dock when local preference storage is unavailable.
    }
  }

  Future<void> _editDock() async {
    try {
      final enabled = await widget.database.readEnabledLists();
      if (!mounted) return;
      final layout = await _sectionNavigator.currentState!
          .push<List<DockDestination>>(
            MaterialPageRoute(
              builder: (_) =>
                  DockEditorPage(layout: _dock, enabledLists: enabled),
            ),
          );
      if (!mounted || layout == null) return;
      await saveDock(widget.database, layout);
      if (mounted) _update(() => _dock = layout);
    } catch (error, stack) {
      logError(error, stack);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not change bottom navigation.')),
        );
      }
    }
  }

  DockDestination get _dockSelection {
    final active = switch (_activeArea) {
      null => DockDestination.home,
      Area.occasions => DockDestination.occasions,
      Area.shopping => DockDestination.shopping,
      Area.more => DockDestination.more,
      Area.people => DockDestination.people,
      Area.gifts => DockDestination.gifts,
      Area.admin => DockDestination.lifeAdmin,
      Area.recommendations => DockDestination.recommendations,
      Area.tasks => DockDestination.tasks,
      Area.wishes => DockDestination.wishes,
    };
    return _dock.contains(active) ? active : DockDestination.more;
  }

  void _selectDock(DockDestination destination) {
    if (destination == DockDestination.add) {
      unawaited(_showQuickAdd());
      return;
    }
    _select(switch (destination) {
      DockDestination.home => null,
      DockDestination.occasions => Area.occasions,
      DockDestination.shopping => Area.shopping,
      DockDestination.more => Area.more,
      DockDestination.people => Area.people,
      DockDestination.gifts => Area.gifts,
      DockDestination.lifeAdmin => Area.admin,
      DockDestination.recommendations => Area.recommendations,
      DockDestination.tasks => Area.tasks,
      DockDestination.wishes => Area.wishes,
      DockDestination.add => throw StateError('Quick add opens a menu'),
    });
  }

  Future<void> _showQuickAdd() async {
    ScaffoldMessenger.of(context).clearSnackBars();
    Set<AppList> enabled = {AppList.shopping, AppList.lifeAdmin};
    try {
      enabled = await widget.database.readEnabledLists();
    } catch (error, stack) {
      logError(error, stack);
      // Core destinations remain available if the setting cannot load.
    }
    if (!mounted) return;
    final options = [
      (Area.occasions, 'Occasion'),
      (Area.gifts, 'Gift idea'),
      if (enabled.contains(AppList.shopping)) (Area.shopping, 'Shopping item'),
      if (enabled.contains(AppList.tasks)) (Area.tasks, 'Task'),
      if (enabled.contains(AppList.lifeAdmin)) (Area.admin, 'Life Admin item'),
      if (enabled.contains(AppList.wishes)) (Area.wishes, 'Wish'),
      if (enabled.contains(AppList.recommendations))
        (Area.recommendations, 'Recommendation'),
    ];
    // The screen you're on gets its own big button at the bottom, and a
    // screen such as an occasion plan or a person can change what the gift
    // and task buttons add.
    final target = QuickAdd.current;
    final here = options
        .where(
          (option) =>
              option.$1 == _sectionObserver.area &&
              option.$1 != Area.gifts &&
              option.$1 != Area.tasks,
        )
        .firstOrNull;
    final AddOption? primary = target?.onPrimary != null
        ? (
            key: 'here',
            label: target!.primaryLabel!,
            leading:
                target.primaryLeading ??
                (here == null
                    ? const Icon(Icons.add_rounded)
                    : _AreaIcon(area: here.$1)),
          )
        : here == null || target?.onGift != null || target?.onTask != null
        ? null
        : (
            key: here.$1.name,
            label: _addLabel(here.$1, here.$2),
            leading: _AreaIcon(area: here.$1),
          );
    final choice = await showAddChooser(
      context,
      forName: target?.forName,
      showTask: enabled.contains(AppList.tasks) || target?.onTask != null,
      primary: primary,
      others: [
        if (primary?.label != 'Add a person')
          (
            key: 'person',
            label: 'Person',
            leading: const RyIconTile('section-people', size: 36),
          ),
        for (final option in options)
          if (option.$1 != Area.gifts &&
              option.$1 != Area.tasks &&
              !(primary != null && option == here))
            (
              key: option.$1.name,
              label: option.$2,
              leading: _AreaIcon(area: option.$1),
            ),
      ],
    );
    if (choice == null || !mounted) return;
    final onHere = switch (choice) {
      'here' => target?.onPrimary,
      'gift' => target?.onGift,
      'task' => target?.onTask,
      _ => null,
    };
    if (onHere != null) {
      await onHere();
      if (mounted) {
        _refreshHome(() => _upcoming = _loadUpcoming());
        await _refreshNotifications();
      }
      return;
    }
    _sectionNavigator.currentState!.popUntil((route) => route.isFirst);
    switch (choice) {
      case 'gift':
        await _open(Area.gifts, add: true);
      case 'task':
        if (await editTask(context, widget.database) && mounted) {
          await _refreshNotifications();
        }
      case 'person':
        await _open(Area.people, add: true);
      default:
        await _open(Area.values.byName(choice), add: true);
    }
  }

  String _addLabel(Area area, String label) => switch (area) {
    Area.occasions => 'Add an occasion',
    Area.people => 'Add a person',
    Area.admin => 'Add a Life Admin item',
    Area.recommendations => 'Add a recommendation',
    _ => 'Add a ${label.toLowerCase()}',
  };

  Future<void> _showBackups({bool startBackup = false}) async {
    final restored = await _sectionNavigator.currentState!.push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            BackupPage(database: widget.database, startBackup: startBackup),
      ),
    );
    if (restored == true && mounted) {
      _refreshHome(() {
        _upcoming = _loadUpcoming();
      });
      widget.onRestored?.call();
      unawaited(_refreshDock());
      unawaited(_refreshNotifications());
      _sectionNavigator.currentState!.popUntil((route) => route.isFirst);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Your backup is restored.')));
    }
  }

  void _showDebug() {
    final navigator = _sectionNavigator.currentState!;
    navigator.push<void>(
      MaterialPageRoute(
        builder: (_) => DebugPage(
          database: widget.database,
          notifications: _notifications,
          onDataChanged: () {
            if (!mounted) return;
            _refreshHome(() => _upcoming = _loadUpcoming());
            unawaited(_refreshNotifications());
          },
        ),
      ),
    );
  }

  void _openListSettings(AppList list) {
    final navigator = _sectionNavigator.currentState!;
    switch (list) {
      case AppList.shopping:
        navigator.push<void>(
          MaterialPageRoute(
            builder: (_) => ShoppingSettingsPage(database: widget.database),
          ),
        );
      case AppList.lifeAdmin:
        navigator.push<void>(
          MaterialPageRoute(
            builder: (_) => LifeAdminSettingsPage(
              database: widget.database,
              reminderPreferences: _notifications.settingsDatabase,
              onChanged: () async {
                if (!mounted) return;
                _refreshHome(() => _upcoming = _loadUpcoming());
                await _refreshNotifications();
              },
            ),
          ),
        );
      case AppList.tasks:
        navigator.push<void>(
          MaterialPageRoute(
            builder: (_) => TaskSettingsPage(database: widget.database),
          ),
        );
      case AppList.wishes:
        navigator.push<void>(
          MaterialPageRoute(
            builder: (_) => WishSettingsPage(database: widget.database),
          ),
        );
      default:
        unawaited(_open(Area.forAppList(list)));
    }
  }

  void _pushSettings(Widget page) => _sectionNavigator.currentState!.push<void>(
    MaterialPageRoute(builder: (_) => page),
  );

  void _showAppSettings() => _sectionNavigator.currentState!.push<void>(
    MaterialPageRoute(
      builder: (_) => AppSettingsPage(
        household: _household,
        openSync: _showSyncSettings,
        openWorkspace: _showWorkspaceSettings,
        openNotifications: _notificationSettings,
        editDock: _editDock,
        openOccasionSettings: () => _pushSettings(
          OccasionSettingsPage(
            reminderPreferences: _notifications.settingsDatabase,
            onChanged: _refreshNotifications,
          ),
        ),
        openBirthdaySettings: () => _pushSettings(
          PeopleSettingsPage(
            database: widget.database,
            reminderPreferences: _notifications.settingsDatabase,
            onChanged: _refreshNotifications,
          ),
        ),
        openListsSettings: () => _pushSettings(
          ListsSettingsPage(
            database: widget.database,
            openListSettings: _openListSettings,
          ),
        ),
        openLook: () => _pushSettings(
          LookSettingsPage(database: _notifications.settingsDatabase),
        ),
        openUpdates: AppUpdater.supported
            ? () => _pushSettings(
                UpdatesPage(settings: _notifications.settingsDatabase),
              )
            : null,
        openAbout: () => _pushSettings(
          AboutRememberYouPage(household: _household ? widget.database : null),
        ),
        openDebug: _household || !debugToolsEnabled ? null : _showDebug,
      ),
    ),
  );

  void _showSyncSettings() => _sectionNavigator.currentState!.push<void>(
    MaterialPageRoute(
      builder: (_) => SyncSettingsPage(
        database: widget.database,
        backupNow: () => _showBackups(startBackup: true),
        openBackups: _showBackups,
        repository: widget.householdRepository,
        syncStatus: widget.syncStatus,
        onSync: _household ? _syncHousehold : null,
        stopAutomaticSync: widget.onStopAutomaticSync,
        forgetToken: widget.onForgetToken,
      ),
    ),
  );

  Future<void> _showWorkspaceSettings() async {
    if (_household) {
      final leave = await _sectionNavigator.currentState!.push<bool>(
        MaterialPageRoute(
          builder: (_) => HouseholdSettingsPage(
            repository: widget.householdRepository!,
            status: widget.syncStatus!,
            onSync: _syncHousehold,
            onStopAutomaticSync: widget.onStopAutomaticSync!,
            onForgetToken: widget.onForgetToken,
            onPersonalLists: _personalListsLeft
                ? () => unawaited(_openPersonalLists())
                : null,
          ),
        ),
      );
      if (leave != true || !mounted) return;
      if (widget.onLeaveHousehold case final onLeave?) {
        try {
          await onLeave();
        } catch (error, stack) {
          logError(error, stack);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Could not leave. Try again.')),
            );
          }
        }
      } else {
        Navigator.pop(context);
      }
      return;
    }
    await _showModes(
      context,
      open: widget.onOpenHousehold,
      personal: widget.database,
    );
  }

  Future<void> _openPersonalLists() async {
    final personal = _personal;
    if (personal == null) return;
    final navigator = _sectionNavigator.currentState;
    if (navigator == null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(_openPersonalLists()),
      );
      return;
    }
    final done = await navigator.push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            PersonalListsPage(personal: personal, household: widget.database),
      ),
    );
    if (done != true || !mounted) return;
    _refreshHome(() => _upcoming = _loadUpcoming());
    unawaited(_refreshNotifications());
  }

  Future<void> _openPerson(int id) async {
    await _sectionNavigator.currentState!.push<void>(
      MaterialPageRoute(
        builder: (_) => PersonPage(
          database: widget.database,
          personId: id,
          reminderPreferences: _notifications.settingsDatabase,
          onRecordsChanged: _refreshNotifications,
        ),
      ),
    );
    if (mounted) _refreshHome(() => _upcoming = _loadUpcoming());
  }
}
