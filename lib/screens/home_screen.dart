import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:provider/provider.dart';
import 'package:openlogtool/l10n/l10n.dart';
import 'package:openlogtool/models/controller_display.dart';
import 'package:openlogtool/providers/collaboration_provider.dart';
import 'package:openlogtool/providers/account_share_provider.dart';
import 'package:openlogtool/screens/social_screen.dart';
import 'package:openlogtool/providers/log_provider.dart';
import 'package:openlogtool/providers/personal_cloud_provider.dart';
import 'package:openlogtool/providers/session_provider.dart';
import 'package:openlogtool/providers/server_provider.dart';
import 'package:openlogtool/providers/settings_provider.dart';
import 'package:openlogtool/screens/collaboration_screen.dart';
import 'package:openlogtool/screens/data_workspace_page.dart';
import 'package:openlogtool/screens/session_hub_page.dart';
import 'package:openlogtool/services/controller_window_service.dart';
import 'package:openlogtool/services/collaboration_sync.dart';
import 'package:openlogtool/services/url_sync.dart';
import 'package:openlogtool/theme/app_theme.dart';
import 'package:openlogtool/widgets/log_form.dart';
import 'package:openlogtool/widgets/log_table.dart';
import 'package:openlogtool/widgets/settings_panel.dart';
import 'package:openlogtool/widgets/primary_navigation_rail.dart';
import 'package:openlogtool/utils/app_snack_bar.dart';
import 'package:openlogtool/widgets/invitation_notice.dart';
import 'package:openlogtool/widgets/share_invitations_panel.dart';
import 'package:openlogtool/widgets/session_sharing_dialog.dart';
import 'package:openlogtool/models/account_share_dto.dart';
import 'package:openlogtool/providers/shared_workbench_provider.dart';
import 'package:openlogtool/src/bridge/models/session.dart';
import 'package:openlogtool/utils/server_url.dart';
import 'package:openlogtool/utils/text_input_probe.dart';
import 'package:openlogtool/widgets/settings/server_account_settings.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  int _openDataConflictsRequest = 0;
  final _settingsPanelKey = GlobalKey<SettingsPanelState>();
  late final VoidCallback _disposeUrlSync;
  ServerProvider? _serverProvider;
  SessionProvider? _sessionsProvider;
  String? _observedLocalSession;
  String? _handledConnectionLink;
  int _observedAuthenticationNoticeRevision = 0;

  /// 启动时 URL 已指定页面：优先恢复 URL，而不是跳转 sessions。
  bool _restoredFromUrl = false;

  /// 首帧完成前路由回调只改字段，不调用 setState。
  bool _syncReady = false;
  Future<void>? _urlSessionRestore;

  static const _destinations = <_AppDestination>[
    _AppDestination(_AppSection.workbench, Icons.radio_outlined, Icons.radio),
    _AppDestination(_AppSection.sessions, Icons.groups_outlined, Icons.groups),
    _AppDestination(_AppSection.data, Icons.storage_outlined, Icons.storage),
    _AppDestination(
        _AppSection.settings, Icons.settings_outlined, Icons.settings),
  ];

  @override
  void initState() {
    super.initState();
    _disposeUrlSync = UrlSync.init(
      onRouteChanged: _onRouteChanged,
      onBackWithinPage: () =>
          mounted &&
          _selectedIndex == 3 &&
          (_settingsPanelKey.currentState?.popCategory() ?? false),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncReady = true;
      _initSession();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final sessions = context.read<SessionProvider>();
    if (!identical(sessions, _sessionsProvider)) {
      _sessionsProvider?.removeListener(_handleLocalSessionChanged);
      _sessionsProvider = sessions..addListener(_handleLocalSessionChanged);
      _observedLocalSession = sessions.currentSessionId;
    }
    final server = context.read<ServerProvider>();
    if (identical(server, _serverProvider)) return;
    _serverProvider?.removeListener(_handleServerStateChanged);
    _serverProvider = server..addListener(_handleServerStateChanged);
    _handleServerStateChanged();
  }

  void _handleLocalSessionChanged() {
    final next = _sessionsProvider?.currentSessionId;
    if (next == _observedLocalSession) return;
    _observedLocalSession = next;
    context.read<AccountShareProvider?>()?.closeSharedSession();
  }

  void _handleServerStateChanged() {
    final server = _serverProvider;
    if (server == null) return;
    final revision = server.authenticationNoticeRevision;
    final code = server.authenticationNoticeCode;
    if (revision <= _observedAuthenticationNoticeRevision || code == null) {
      return;
    }
    _observedAuthenticationNoticeRevision = revision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _serverProvider?.authenticationNoticeRevision != revision ||
          _serverProvider?.authenticationNoticeCode != code) {
        return;
      }
      final message = code == 'TOKEN_STORAGE_UNAVAILABLE'
          ? context.l10n.authStorageUnavailableNotice
          : context.l10n.authSessionExpiredNotice;
      context.showLoggedSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 6),
          action: SnackBarAction(
            label: context.l10n.navSettings,
            onPressed: () => _onItemTapped(3),
          ),
        ),
        source: 'Authentication',
        type: 'error',
      );
    });
  }

  void _onRouteChanged(SyncRoute route) {
    if (!mounted) return;
    final serverLink = validatedServerConnectionInput(route.server ?? '');
    if (serverLink != null && serverLink != _handledConnectionLink) {
      _handledConnectionLink = serverLink;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.push<void>(
            context,
            MaterialPageRoute(
                builder: (context) => Scaffold(
                      appBar:
                          AppBar(title: Text(context.l10n.serverSettingsTitle)),
                      body: SingleChildScrollView(
                          padding: const EdgeInsets.all(16),
                          child: ServerAccountSettings(
                              cardPadding: 16,
                              initialConnectionInput: serverLink)),
                    )));
      });
    }
    if (route.page != null) _restoredFromUrl = true;
    final index = homeIndexForPage(route.page);
    final currentSessionId = context.read<SessionProvider>().currentSessionId;
    if (route.session != null) {
      context.read<AccountShareProvider?>()?.closeSharedSession();
    }
    if (route.session != null && route.session != currentSessionId) {
      _urlSessionRestore = _restoreSessionFromUrl(route.session!);
    }
    if (index == _selectedIndex && route.session == null) return;
    if (_syncReady) {
      setState(() => _selectedIndex = index);
    } else {
      _selectedIndex = index;
    }
  }

  /// 浏览器后退/分享链接带 session 参数时，切换回对应会话。
  Future<void> _restoreSessionFromUrl(String sessionId) async {
    final sessions = context.read<SessionProvider>();
    final logs = context.read<LogProvider>();
    try {
      await sessions.ready;
      if (!mounted) return;
      await logs.reloadForSession(sessionId, propagateErrors: true);
      if (!mounted) return;
      await sessions.switchToSession(sessionId);
    } catch (e) {
      debugPrint('[HomeScreen] URL session restore failed: $e');
    }
  }

  @override
  void dispose() {
    _disposeUrlSync();
    _serverProvider?.removeListener(_handleServerStateChanged);
    _sessionsProvider?.removeListener(_handleLocalSessionChanged);
    ControllerWindowService.closeAll().catchError((Object error) {
      debugPrint('[ControllerWindow] close failed: $error');
    });
    super.dispose();
  }

  Future<void> _initSession() async {
    final sp = context.read<SessionProvider>();
    final lp = context.read<LogProvider>();
    await sp.ready;
    // Initial query links survive bootstrap now. Do not reload the previously
    // selected session over the session being restored from the link.
    await _urlSessionRestore;
    if (!mounted) return;
    if (!_restoredFromUrl && sp.currentSessionId == null) {
      setState(() => _selectedIndex = 1);
      return;
    }
    await lp.reloadForSession(sp.currentSessionId);
  }

  void _onItemTapped(int index) {
    FocusManager.instance.primaryFocus?.unfocus();
    final sessionProvider = context.read<SessionProvider>();
    final blockedWorkbench = index == 0 &&
        sessionProvider.currentSessionId == null &&
        context.read<AccountShareProvider?>()?.openedSharedSession == null;
    final destination = blockedWorkbench ? 1 : index;
    if (blockedWorkbench) {
      ScaffoldMessenger.of(context).showLoggedSnackBar(
        SnackBar(content: Text(context.l10n.createOrJoinSessionFirst)),
      );
    }
    if (destination != _selectedIndex) {
      setState(() => _selectedIndex = destination);
    }
    UrlSync.push(
      pageForHomeIndex(destination),
      destination == 0 &&
              context.read<AccountShareProvider?>()?.openedSharedSession == null
          ? sessionProvider.currentSessionId
          : null,
    );
  }

  Future<bool> _handleSystemBack() async {
    if (_selectedIndex == 3 &&
        (_settingsPanelKey.currentState?.popCategory() ?? false)) {
      return true;
    }
    if (FocusManager.instance.primaryFocus?.hasFocus ?? false) {
      FocusManager.instance.primaryFocus?.unfocus();
      return true;
    }
    if (_selectedIndex != 0) {
      setState(() => _selectedIndex = 0);
      return true;
    }
    return false;
  }

  void _openInvitations() {
    final sharing = context.read<AccountShareProvider>();
    if (sharing.pendingShareCount > 0 && sharing.supportsBatchSharing) {
      showSessionSharingDialog(context);
    } else if (sharing.supportsFriends && sharing.pendingShareCount == 0) {
      Navigator.push<void>(
          context,
          MaterialPageRoute(
            builder: (_) => SocialScreen(
                initialTab: 1,
                onSessionOpened: () {
                  if (mounted) _onItemTapped(0);
                }),
          ));
    } else {
      showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
                title: Text(c.l10n.socialMessages),
                content: const SizedBox(
                    width: 520,
                    child:
                        SingleChildScrollView(child: ShareInvitationsPanel())),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: Text(c.l10n.close))
                ],
              ));
    }
  }

  void _openSocialRequests() => Navigator.push<void>(
      context,
      MaterialPageRoute(
          builder: (_) => SocialScreen(
              initialTab: 1,
              onSessionOpened: () {
                if (mounted) _onItemTapped(0);
              })));

  void _openConflicts() => Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => const CollaborationScreen(focusConflicts: true),
        ),
      );

  void _openPersonalCloudConflicts() {
    _onItemTapped(2);
    setState(() => _openDataConflictsRequest += 1);
  }

  @override
  Widget build(BuildContext context) {
    final primarySidebarExpanded = context.select<SettingsProvider, bool>(
      (settings) => settings.primarySidebarExpanded,
    );
    final pages = <Widget>[
      _WorkbenchPage(
        onOpenSessions: () => _onItemTapped(1),
        saveShortcutEnabled: _selectedIndex == 0,
      ),
      SessionHubPage(
        onSessionOpened: () {
          if (mounted) setState(() => _selectedIndex = 0);
          UrlSync.push(
            pageForHomeIndex(0),
            context.read<AccountShareProvider?>()?.openedSharedSession == null
                ? context.read<SessionProvider>().currentSessionId
                : null,
          );
        },
      ),
      DataWorkspacePage(openConflictsRequest: _openDataConflictsRequest),
      SettingsPage(panelKey: _settingsPanelKey, handlesSystemBack: false),
    ];
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _handleSystemBack();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _destinations[_selectedIndex].selectedIcon,
                size: 21,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Text(_destinations[_selectedIndex].label(context.l10n)),
            ],
          ),
          centerTitle: false,
          actions: [
            if (context.watch<AccountShareProvider?>()?.supportsFriends ==
                    true ||
                context.watch<AccountShareProvider?>()?.supportsLegacySharing ==
                    true)
              IconButton(
                key: const Key('global-invitations'),
                tooltip: context.l10n.socialMessages,
                icon: Badge(
                  backgroundColor: Colors.red.shade700,
                  textColor: Colors.white,
                  isLabelVisible: context
                          .watch<AccountShareProvider>()
                          .pendingInboundCount >
                      0,
                  label: Text(
                      '${context.watch<AccountShareProvider>().pendingInboundCount}'),
                  child: const Icon(Icons.notifications_outlined),
                ),
                onPressed: _openInvitations,
              ),
            _AppBarSyncStatus(
              onPressed: () {
                if (context.read<CollaborationProvider>().conflictCount > 0) {
                  _openConflicts();
                } else {
                  _onItemTapped(1);
                }
              },
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: Column(children: [
          InvitationNotice(
            onOpen: _openInvitations,
            onOpenRequests: _openSocialRequests,
            keyboardVisible: MediaQuery.viewInsetsOf(context).bottom > 0,
          ),
          _ConflictNotice(onOpen: _openConflicts),
          _PersonalCloudConflictNotice(onOpen: _openPersonalCloudConflicts),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final content = IndexedStack(
                  index: _selectedIndex,
                  children: pages,
                );
                final showSidebar = constraints.maxWidth >= 720;
                final isDesktop = constraints.maxWidth >= 1200;
                // Keep the page stack at a stable element position when crossing the
                // mobile/sidebar breakpoint. Reparenting the focused TextField while
                // Windows is dispatching WM_SIZE can tear down its native IME
                // connection in the middle of that callback.
                return Row(
                  children: [
                    if (showSidebar)
                      PrimaryNavigationRail(
                        isDesktop: isDesktop,
                        expanded: primarySidebarExpanded,
                        selectedIndex: _selectedIndex,
                        onDestinationSelected: _onItemTapped,
                        onExpandedChanged: context
                            .read<SettingsProvider>()
                            .setPrimarySidebarExpanded,
                        destinations: [
                          for (final destination in _destinations)
                            NavigationRailDestination(
                              icon: Icon(destination.icon),
                              selectedIcon: Icon(destination.selectedIcon),
                              label: Text(destination.label(context.l10n)),
                            ),
                        ],
                      )
                    else
                      const SizedBox.shrink(),
                    Expanded(
                      key: const ValueKey('home-page-stack'),
                      child: content,
                    ),
                  ],
                );
              },
            ),
          )
        ]),
        bottomNavigationBar: MediaQuery.sizeOf(context).width < 720
            ? NavigationBar(
                key: const Key('mobile-navigation'),
                selectedIndex: _selectedIndex,
                onDestinationSelected: _onItemTapped,
                destinations: [
                  for (final destination in _destinations)
                    NavigationDestination(
                      icon: Icon(destination.icon),
                      selectedIcon: Icon(destination.selectedIcon),
                      label: destination.label(context.l10n),
                    ),
                ],
              )
            : null,
      ),
    );
  }
}

enum _AppSection { workbench, sessions, data, settings }

class _AppDestination {
  const _AppDestination(this.section, this.icon, this.selectedIcon);

  final _AppSection section;
  final IconData icon;
  final IconData selectedIcon;

  String label(AppLocalizations l10n) => switch (section) {
        _AppSection.workbench => l10n.navWorkbench,
        _AppSection.sessions => l10n.navSessions,
        _AppSection.data => l10n.navData,
        _AppSection.settings => l10n.navSettings,
      };
}

class _WorkbenchPage extends StatelessWidget {
  const _WorkbenchPage({
    required this.onOpenSessions,
    required this.saveShortcutEnabled,
  });

  final VoidCallback onOpenSessions;
  final bool saveShortcutEnabled;

  @override
  Widget build(BuildContext context) {
    final sharing = context.watch<AccountShareProvider?>();
    final shared = sharing?.openedSharedSession;
    if (shared != null) {
      return SharedSessionWorkbench(
        key: ValueKey('${sharing!.accountScope}:${shared.identity}'),
        session: shared,
        onOpenSessions: onOpenSessions,
        saveShortcutEnabled: saveShortcutEnabled,
      );
    }
    return AddRecordPage(
      onOpenSessions: onOpenSessions,
      saveShortcutEnabled: saveShortcutEnabled,
    );
  }
}

class SharedSessionWorkbench extends StatelessWidget {
  const SharedSessionWorkbench(
      {super.key,
      required this.session,
      required this.onOpenSessions,
      required this.saveShortcutEnabled});
  final SharedSessionDto session;
  final VoidCallback onOpenSessions;
  final bool saveShortcutEnabled;
  @override
  Widget build(BuildContext context) => MultiProvider(
        providers: [
          ChangeNotifierProvider<LogProvider>(
              create: (context) => SharedWorkbenchProvider(
                  context.read<AccountShareProvider>(), session)),
          // No local membership, live draft, offline queue, or management API is
          // inherited by a record-only grant, even if the session IDs coincide.
          ChangeNotifierProvider(create: (_) => CollaborationProvider()),
        ],
        child: Builder(builder: (context) {
          final logs = context.watch<LogProvider>() as SharedWorkbenchProvider;
          final current = logs.session;
          return AddRecordPage(
            sessionOverride: Session(
                sessionId: current.sessionId,
                title: current.title,
                status: current.status,
                createdAt: current.createdAt,
                updatedAt: current.updatedAt),
            statusHeader: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                      child: ListTile(
                    leading: const Icon(Icons.folder_shared_outlined),
                    title: Text(current.title),
                    subtitle: Text(
                        '${context.l10n.sharedSessionFrom(current.grantorUsername)} · '
                        '${logs.currentSessionReadOnly ? context.l10n.roleViewer : context.l10n.shareEditLogs}'),
                    trailing: Wrap(children: [
                      IconButton(
                          onPressed: logs.loading || logs.writing
                              ? null
                              : logs.refresh,
                          icon: const Icon(Icons.refresh),
                          tooltip: context.l10n.refresh),
                      IconButton(
                          onPressed: () => context
                              .read<AccountShareProvider>()
                              .closeSharedSession(),
                          icon: const Icon(Icons.close),
                          tooltip: context.l10n.close),
                    ]),
                  )),
                  if (logs.loading) const LinearProgressIndicator(),
                  if (logs.error != null)
                    Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(sharingErrorText(context, logs.error!),
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error))),
                ]),
            onOpenSessions: onOpenSessions,
            saveShortcutEnabled: saveShortcutEnabled,
            allowUndo: true,
          );
        }),
      );
}

class _WorkbenchStatusBar extends StatelessWidget {
  const _WorkbenchStatusBar();

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionProvider>().currentSession;
    if (session == null) return const SizedBox.shrink();
    final collaboration = context.watch<CollaborationProvider>();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SizedBox(
      key: const Key('workbench-status-bar'),
      width: double.infinity,
      child: Container(
        key: const Key('workbench-session-header'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(10),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final introduction = Row(
              key: const Key('workbench-session-summary'),
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    Icons.radio_outlined,
                    size: 18,
                    color: colors.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        session.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        session.status == 'active'
                            ? context.l10n.sessionActive
                            : context.l10n.sessionClosed,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
            final statusWidgets = <Widget>[
              _StatusLabel(
                icon: collaboration.binding == null
                    ? Icons.person_outline
                    : Icons.groups_outlined,
                text: collaboration.binding == null
                    ? context.l10n.collaborationLocalOnly
                    : collaborationStateLabel(
                        context.l10n,
                        collaboration.state.name,
                      ),
              ),
              if (collaboration.binding != null) ...[
                _StatusLabel(
                  icon: Icons.sync,
                  text:
                      context.l10n.pendingSyncCount(collaboration.pendingCount),
                ),
                _StatusLabel(
                  icon: Icons.warning_amber,
                  text: context.l10n.conflictCount(collaboration.conflictCount),
                  danger: collaboration.conflictCount > 0,
                ),
              ],
            ];
            final statuses = Wrap(
              key: const Key('workbench-session-statuses'),
              spacing: 6,
              runSpacing: 6,
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: statusWidgets,
            );
            final stackStatuses =
                constraints.maxWidth < 640 && collaboration.binding != null;
            if (stackStatuses) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  introduction,
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: statuses,
                  ),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: introduction),
                const SizedBox(width: 12),
                statuses,
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PersonalCloudConflictNotice extends StatelessWidget {
  const _PersonalCloudConflictNotice({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final cloud = context.watch<PersonalCloudProvider?>();
    final count = cloud?.conflicts.length ?? 0;
    if (count <= 0) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final l = context.l10n;
    return Material(
      key: const Key('personal-cloud-conflict-notice'),
      color: colors.errorContainer,
      child: SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Icon(
                Icons.sync_problem_outlined,
                color: colors.onErrorContainer,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l.personalCloudConflictNotice(count),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: colors.onErrorContainer,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    Text(
                      l.personalCloudConflictNoticeHint,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colors.onErrorContainer,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                key: const Key('open-personal-cloud-conflicts'),
                onPressed: onOpen,
                child: Text(l.personalCloudConflictNoticeAction),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConflictNotice extends StatefulWidget {
  const _ConflictNotice({required this.onOpen});

  final VoidCallback onOpen;

  @override
  State<_ConflictNotice> createState() => _ConflictNoticeState();
}

class _ConflictNoticeState extends State<_ConflictNotice> {
  int _seenConflictCount = 0;
  String? _seenScope;

  @override
  Widget build(BuildContext context) {
    final collaboration = context.watch<CollaborationProvider>();
    final count = collaboration.conflictCount;
    final scope = collaboration.binding?.sessionId;
    if (scope != _seenScope) {
      _seenScope = scope;
      _seenConflictCount = 0;
    }
    if (count > _seenConflictCount) {
      _seenConflictCount = count;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || count <= 0) return;
        final messenger = ScaffoldMessenger.maybeOf(context);
        if (messenger == null) return;
        messenger.showSnackBar(
          SnackBar(
            content: Text(context.l10n.collaborationConflictNotice(count)),
            duration: const Duration(seconds: 8),
            action: SnackBarAction(
              label: context.l10n.collaborationConflictNoticeAction,
              onPressed: widget.onOpen,
            ),
          ),
        );
      });
    } else if (count < _seenConflictCount) {
      _seenConflictCount = count;
    }
    if (collaboration.binding == null || count <= 0) {
      return const SizedBox.shrink();
    }
    final colors = Theme.of(context).colorScheme;
    final l = context.l10n;
    return Material(
      key: const Key('collaboration-conflict-notice'),
      color: colors.errorContainer,
      child: SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                color: colors.onErrorContainer,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l.collaborationConflictNotice(count),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: colors.onErrorContainer,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    Text(
                      l.collaborationConflictNoticeHint,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colors.onErrorContainer,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                key: const Key('open-collaboration-conflicts'),
                onPressed: widget.onOpen,
                child: Text(l.collaborationConflictNoticeAction),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppBarSyncStatus extends StatelessWidget {
  const _AppBarSyncStatus({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final hasSession = context.select<SessionProvider, bool>(
      (sessions) => sessions.currentSession != null,
    );
    final collaboration = context.watch<CollaborationProvider>();
    final local = collaboration.binding == null;
    if (!hasSession || local) return const SizedBox.shrink();
    final conflictCount = collaboration.conflictCount;
    final online =
        collaboration.transportPhase == CollaborationTransportPhase.online;
    final reconnecting = collaboration.transportPhase ==
            CollaborationTransportPhase.connecting ||
        collaboration.transportPhase == CollaborationTransportPhase.backingOff;
    final statusLabel = collaboration.state == CollaborationState.ready
        ? online
            ? context.l10n.connectionConnected
            : reconnecting
                ? context.l10n.connectionReconnecting
                : context.l10n.connectionOffline
        : collaborationStateLabel(
            context.l10n,
            collaboration.state.name,
          );
    return IconButton(
      key: const Key('open-sync-status'),
      tooltip: [
        context.l10n.collaborationStatusTooltip(
          statusLabel,
          collaboration.pendingCount,
        ),
        if (conflictCount > 0)
          context.l10n.collaborationConflictNotice(conflictCount),
      ].join('\n'),
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      icon: Icon(
        conflictCount > 0
            ? Icons.warning_amber_rounded
            : online
                ? Icons.cloud_done_outlined
                : reconnecting
                    ? Icons.sync
                    : Icons.cloud_off,
        color: conflictCount > 0
            ? Theme.of(context).colorScheme.error
            : online
                ? Colors.green
                : reconnecting
                    ? Colors.orange
                    : Theme.of(context).colorScheme.error,
        size: 20,
      ),
    );
  }
}

class _StatusLabel extends StatelessWidget {
  const _StatusLabel({
    required this.icon,
    required this.text,
    this.danger = false,
  });

  final IconData icon;
  final String text;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = danger ? colors.error : colors.onSurfaceVariant;
    final background = danger
        ? colors.errorContainer.withValues(alpha: 0.6)
        : colors.surfaceContainerHighest;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: foreground),
          const SizedBox(width: 5),
          Text(
            text,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}

class _WorkbenchSectionCard extends StatelessWidget {
  const _WorkbenchSectionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.child,
    this.trailing,
    this.keepTrailingInlineOnCompact = false,
  });

  final IconData icon;
  final Widget title;
  final Widget child;
  final Widget? trailing;
  final bool keepTrailingInlineOnCompact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final heading = Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: colors.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 20, color: colors.primary),
        ),
        const SizedBox(width: 12),
        Expanded(child: title),
      ],
    );
    return LayoutBuilder(
      builder: (context, cardConstraints) {
        final compact = cardConstraints.maxWidth < 600;
        return Card(
          margin: EdgeInsets.zero,
          color: colors.surfaceContainerLow,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: colors.outlineVariant),
          ),
          child: Padding(
            padding: EdgeInsets.all(compact ? 14 : 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final action = trailing;
                    if (action == null) return heading;
                    if (constraints.maxWidth < 720 &&
                        !keepTrailingInlineOnCompact) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          heading,
                          const SizedBox(height: 12),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: action,
                          ),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: heading),
                        const SizedBox(width: 16),
                        action,
                      ],
                    );
                  },
                ),
                SizedBox(height: compact ? 12 : 16),
                child,
              ],
            ),
          ),
        );
      },
    );
  }
}

class AddRecordPage extends StatelessWidget {
  const AddRecordPage({
    super.key,
    this.onOpenSessions,
    this.saveShortcutEnabled = true,
    this.sessionOverride,
    this.statusHeader,
    this.allowUndo = true,
  });

  final VoidCallback? onOpenSessions;
  final bool saveShortcutEnabled;
  final Session? sessionOverride;
  final Widget? statusHeader;
  final bool allowUndo;

  @override
  Widget build(BuildContext context) {
    final logProvider = context.read<LogProvider>();
    return ListenableBuilder(
      listenable: logProvider,
      builder: (context, _) => _buildWorkbench(context, logProvider),
    );
  }

  Widget _buildWorkbench(
    BuildContext context,
    LogProvider logProvider,
  ) {
    final currentSession =
        sessionOverride ?? context.watch<SessionProvider>().currentSession;
    if (currentSession == null) return _buildNoSessionState(context);

    final sessionClosed = currentSession.status != 'active';
    final readOnly = logProvider.currentSessionReadOnly || sessionClosed;
    final conflictedLogIds =
        context.watch<CollaborationProvider>().conflictedLogIds;
    final content = _buildStackedLayout(
      context,
      logProvider,
      conflictedLogIds,
      readOnly,
      currentSession.sessionId,
    );
    return content;
  }

  Widget _buildNoSessionState(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Card(
            margin: EdgeInsets.zero,
            color: colors.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Icon(
                      Icons.event_note_outlined,
                      size: 32,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    context.l10n.noCurrentSession,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    context.l10n.workbenchNoSessionHint,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.4,
                        ),
                  ),
                  if (onOpenSessions != null) ...[
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      key: const Key('open-sessions-from-empty-workbench'),
                      onPressed: onOpenSessions,
                      icon: const Icon(Icons.groups_outlined),
                      label: Text(context.l10n.goCreateSession),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStackedLayout(
    BuildContext context,
    LogProvider logProvider,
    Set<String> conflictedLogIds,
    bool readOnly,
    String currentSessionId,
  ) {
    final stackedContent = _WorkbenchUndoShortcuts(
      enabled: allowUndo,
      readOnly: readOnly,
      provider: logProvider,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          statusHeader ?? const _WorkbenchStatusBar(),
          if (readOnly) ...[
            const SizedBox(height: 8),
            Container(
              key: const Key('workbench-read-only-banner'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(Icons.lock_outline, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      (sessionOverride ??
                                      context
                                          .watch<SessionProvider>()
                                          .currentSession)
                                  ?.status !=
                              'active'
                          ? context.l10n.historySessionReadOnly
                          : context.l10n.sharedDraftReadOnly,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          _WorkbenchSectionCard(
            key: const Key('current-record-section'),
            icon: Icons.edit_note_outlined,
            title: Text(
              context.l10n.currentRecord,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            trailing: _currentOrdinalBadge(context, logProvider.logCount),
            keepTrailingInlineOnCompact: true,
            child: LogForm(
              key: ValueKey('log-form-$currentSessionId'),
              sessionId: currentSessionId,
              readOnly: readOnly,
              saveShortcutEnabled: saveShortcutEnabled,
            ),
          ),
          const SizedBox(height: 16),
          _WorkbenchSectionCard(
            key: const Key('saved-records-section'),
            icon: Icons.format_list_numbered_outlined,
            title: Consumer<LogProvider>(
              builder: (_, lp, __) => Row(
                children: [
                  Flexible(
                    child: Text(
                      context.l10n.savedRecords,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      context.l10n.recordCount(lp.logCount),
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSecondaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                ],
              ),
            ),
            trailing: allowUndo ? _buildLogActions(context, readOnly) : null,
            child: LogTable(
              readOnly: readOnly,
              conflictedLogIds: conflictedLogIds,
            ),
          ),
        ],
      ),
    );
    final limitWidth = context.select<SettingsProvider, bool>(
      (settings) => settings.limitWorkbenchWidth,
    );
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
        padding: EdgeInsets.fromLTRB(
          constraints.maxWidth < 600 ? 12 : 20,
          12,
          constraints.maxWidth < 600 ? 12 : 20,
          24,
        ),
        child: limitWidth
            ? Center(
                child: ConstrainedBox(
                  key: const Key('workbench-width-limit'),
                  constraints: const BoxConstraints(
                    maxWidth: AppDimensions.wideContentWidth,
                  ),
                  child: stackedContent,
                ),
              )
            : stackedContent,
      ),
    );
  }

  Widget _currentOrdinalBadge(BuildContext context, int savedCount) {
    final colors = Theme.of(context).colorScheme;
    final ordinal = resolveVisibleRecordOrdinal(
      snapshotOrdinal: context
          .watch<CollaborationProvider>()
          .liveDraftSnapshot
          ?.currentOrdinal,
      savedCount: savedCount,
    );
    return Container(
      key: const Key('current-ordinal-badge'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        context.l10n.currentOrdinal(ordinal),
        style: TextStyle(
          color: colors.onPrimaryContainer,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _buildLogActions(
    BuildContext context,
    bool readOnly,
  ) {
    return Consumer<LogProvider>(
      builder: (context, lp, _) => Wrap(
        key: const Key('workbench-log-actions'),
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          Tooltip(
            message: context.l10n.undoHint(
              _undoShortcutLabel(context),
            ),
            child: OutlinedButton.icon(
              key: const Key('undo-delete'),
              onPressed: !readOnly && lp.canUndo
                  ? () => _undoDelete(context, lp)
                  : null,
              icon: const Icon(Icons.undo),
              label: Text(context.l10n.undo),
            ),
          ),
          Tooltip(
            message: context.l10n.redoHint(
              _redoShortcutLabel(context),
            ),
            child: OutlinedButton.icon(
              key: const Key('redo-delete'),
              onPressed: !readOnly && lp.canRedo
                  ? () => _redoDelete(context, lp)
                  : null,
              icon: const Icon(Icons.redo),
              label: Text(context.l10n.redo),
            ),
          ),
        ],
      ),
    );
  }
}

String _undoShortcutLabel(BuildContext context) =>
    Theme.of(context).platform == TargetPlatform.macOS ? '⌘Z' : 'Ctrl+Z';

String _redoShortcutLabel(BuildContext context) =>
    Theme.of(context).platform == TargetPlatform.macOS
        ? '⌘⇧Z'
        : 'Ctrl+Shift+Z / Ctrl+Y';

Future<void> _undoDelete(BuildContext context, LogProvider provider) async {
  try {
    await provider.undoLastLog();
    if (!context.mounted) return;
    context.showLoggedSnackBar(
      SnackBar(content: Text(context.l10n.recordUndone)),
    );
  } catch (error) {
    if (!context.mounted) return;
    context.showLoggedSnackBar(
      SnackBar(content: Text(context.l10n.operationFailed('$error'))),
    );
  }
}

Future<void> _redoDelete(BuildContext context, LogProvider provider) async {
  try {
    await provider.redoLastLog();
    if (!context.mounted) return;
    context.showLoggedSnackBar(
      SnackBar(content: Text(context.l10n.recordRedone)),
    );
  } catch (error) {
    if (!context.mounted) return;
    context.showLoggedSnackBar(
      SnackBar(content: Text(context.l10n.operationFailed('$error'))),
    );
  }
}

class _WorkbenchUndoShortcuts extends StatefulWidget {
  const _WorkbenchUndoShortcuts({
    required this.enabled,
    required this.readOnly,
    required this.provider,
    required this.child,
  });

  final bool enabled;
  final bool readOnly;
  final LogProvider provider;
  final Widget child;

  @override
  State<_WorkbenchUndoShortcuts> createState() =>
      _WorkbenchUndoShortcutsState();
}

class _WorkbenchUndoShortcutsState extends State<_WorkbenchUndoShortcuts> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKey);
    super.dispose();
  }

  bool _handleKey(KeyEvent event) {
    if (!widget.enabled || widget.readOnly) return false;
    if (event is! KeyDownEvent) return false;
    final keyboard = HardwareKeyboard.instance;
    final primaryModifier = keyboard.isControlPressed || keyboard.isMetaPressed;
    if (!primaryModifier || keyboard.isAltPressed) return false;

    final key = event.logicalKey;
    final isUndo = key == LogicalKeyboardKey.keyZ && !keyboard.isShiftPressed;
    final isRedo =
        (key == LogicalKeyboardKey.keyZ && keyboard.isShiftPressed) ||
            key == LogicalKeyboardKey.keyY;
    if (!isUndo && !isRedo) return false;

    final focusedContext = FocusManager.instance.primaryFocus?.context;
    if (_isEditingText()) {
      if (focusedContext == null || !focusedContext.mounted) return false;
      Actions.maybeInvoke(
        focusedContext,
        isUndo
            ? const UndoTextIntent(SelectionChangedCause.keyboard)
            : const RedoTextIntent(SelectionChangedCause.keyboard),
      );
      return true;
    }
    if (ModalRoute.of(context)?.isCurrent != true) return false;

    final provider = widget.provider;
    if (isUndo && !provider.canUndo) return false;
    if (isRedo && !provider.canRedo) return false;
    unawaited(
      isUndo ? _undoDelete(context, provider) : _redoDelete(context, provider),
    );
    return true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

bool _isEditingText() {
  if (isPlatformTextInputFocused) return true;
  final focusContext = FocusManager.instance.primaryFocus?.context;
  if (focusContext == null || !focusContext.mounted) return false;
  if (focusContext.widget is EditableText) return true;
  return focusContext.findAncestorWidgetOfExactType<EditableText>() != null;
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, this.panelKey, this.handlesSystemBack = true});

  final GlobalKey<SettingsPanelState>? panelKey;
  final bool handlesSystemBack;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 600;
        return Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isNarrow ? 8 : 24,
            vertical: isNarrow ? 12 : 24,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: SettingsPanel(
                key: panelKey,
                handlesSystemBack: handlesSystemBack,
              ),
            ),
          ),
        );
      },
    );
  }
}
