import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlogtool/l10n/l10n.dart';
import 'package:openlogtool/models/log_entry.dart' as model;
import 'package:openlogtool/providers/collaboration_provider.dart';
import 'package:openlogtool/providers/dictionary_provider.dart';
import 'package:openlogtool/providers/log_provider.dart';
import 'package:openlogtool/providers/session_provider.dart';
import 'package:openlogtool/providers/settings_provider.dart';
import 'package:openlogtool/screens/home_screen.dart';
import 'package:openlogtool/src/bridge/models/log_entry.dart' as bridge;
import 'package:openlogtool/src/bridge/models/session.dart';
import 'package:openlogtool/widgets/callsign_history_field.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
      'workbench undoes and redoes deletions with buttons and shortcuts',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final sessions = _FixedSessionProvider();
    final rows = <bridge.LogEntry>[_bridgeLog('log-1')];
    final logs = LogProvider(
      sessionListLoader: () async => [_FixedSessionProvider.session],
      sessionLogPageLoader: (_, __, ___) async => List.of(rows),
      logDeleter: (syncId) async {
        rows.removeWhere((row) => row.syncId == syncId);
      },
      logRestorer: (syncId) async {
        final restored = _bridgeLog(syncId);
        rows.add(restored);
        return restored;
      },
    );
    addTearDown(sessions.dispose);
    addTearDown(logs.dispose);
    await logs.reloadForSession(_FixedSessionProvider.session.sessionId);

    await tester.pumpWidget(_app(sessions, logs));
    await tester.pumpAndSettle();

    await logs.deleteLogById('log-1');
    await tester.pumpAndSettle();
    expect(logs.logs, isEmpty);
    expect(logs.canUndo, isTrue);
    expect(find.byKey(const Key('undo-delete')), findsOneWidget);

    await tester.tap(find.byKey(const Key('undo-delete')));
    await tester.pumpAndSettle();
    expect(logs.logs.map((log) => log.id), ['log-1']);
    expect(logs.canRedo, isTrue);

    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await _sendCtrlShiftZ(tester);
    await tester.pumpAndSettle();
    expect(logs.logs, isEmpty);

    await _sendCtrlZ(tester);
    await tester.pumpAndSettle();
    expect(logs.logs.map((log) => log.id), ['log-1']);

    await tester.tap(find.byKey(const Key('redo-delete')));
    await tester.pumpAndSettle();
    expect(logs.logs, isEmpty);
  });

  testWidgets('workbench undoes and redoes record edits', (tester) async {
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final sessions = _FixedSessionProvider();
    var rows = <bridge.LogEntry>[_bridgeLog('log-edit', callsign: 'OLD')];
    final logs = LogProvider(
      sessionListLoader: () async => [_FixedSessionProvider.session],
      sessionLogPageLoader: (_, __, ___) async => List.of(rows),
      logUpdater: (syncId, original, replacement) async {
        final updated = _bridgeLog(syncId, callsign: replacement.callsign);
        rows = [updated];
        return updated;
      },
    );
    addTearDown(sessions.dispose);
    addTearDown(logs.dispose);
    await logs.reloadForSession(_FixedSessionProvider.session.sessionId);

    await tester.pumpWidget(_app(sessions, logs));
    await tester.pumpAndSettle();

    await logs.updateLogById('log-edit', _modelLog(callsign: 'NEW'));
    await tester.pumpAndSettle();
    expect(logs.logs.single.callsign, 'NEW');
    expect(logs.canUndo, isTrue);

    final undo = find.byKey(const Key('undo-delete'));
    await tester.ensureVisible(undo);
    await tester.tap(undo);
    await tester.pumpAndSettle();
    expect(logs.logs.single.callsign, 'OLD');
    expect(logs.canRedo, isTrue);

    final redo = find.byKey(const Key('redo-delete'));
    await tester.ensureVisible(redo);
    await tester.tap(redo);
    await tester.pumpAndSettle();
    expect(logs.logs.single.callsign, 'NEW');
  });

  testWidgets('record shortcuts do not override text field undo',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final sessions = _FixedSessionProvider();
    final rows = <bridge.LogEntry>[_bridgeLog('log-2')];
    final logs = LogProvider(
      sessionListLoader: () async => [_FixedSessionProvider.session],
      sessionLogPageLoader: (_, __, ___) async => List.of(rows),
      logDeleter: (syncId) async {
        rows.removeWhere((row) => row.syncId == syncId);
      },
      logRestorer: (syncId) async {
        final restored = _bridgeLog(syncId);
        rows.add(restored);
        return restored;
      },
    );
    addTearDown(sessions.dispose);
    addTearDown(logs.dispose);
    await logs.reloadForSession(_FixedSessionProvider.session.sessionId);

    await tester.pumpWidget(_app(sessions, logs));
    await tester.pumpAndSettle();

    await logs.deleteLogById('log-2');
    await tester.pumpAndSettle();
    final callsignField = find.descendant(
      of: find.byType(CallsignHistoryField),
      matching: find.byType(TextFormField),
    );
    await tester.ensureVisible(callsignField);
    await tester.tap(callsignField);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.context, isNotNull);

    await _sendCtrlZ(tester);
    await tester.pumpAndSettle();

    expect(logs.logs, isEmpty);
    expect(logs.canUndo, isTrue);
  });
}

Future<void> _sendCtrlZ(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
}

Future<void> _sendCtrlShiftZ(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
}

Widget _app(SessionProvider sessions, LogProvider logs) => MultiProvider(
      providers: [
        ChangeNotifierProvider<SessionProvider>.value(value: sessions),
        ChangeNotifierProvider<LogProvider>.value(value: logs),
        ChangeNotifierProvider(create: (_) => CollaborationProvider()),
        ChangeNotifierProvider(
            create: (_) => DictionaryProvider(autoload: false)),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
      ],
      child: const MaterialApp(
        locale: Locale('zh', 'CN'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: AddRecordPage()),
      ),
    );

model.LogEntry _modelLog({required String callsign}) => model.LogEntry(
      id: 'log-edit',
      sessionId: _FixedSessionProvider.session.sessionId,
      time: '2026-07-13T10:00:00Z',
      controller: 'BG5CRL',
      callsign: callsign,
      report: '59',
      rstRcvd: '59',
      qth: '',
      device: '',
      power: '',
      antenna: '',
      height: '',
      createdAt: '2026-07-13T10:00:00Z',
      updatedAt: '2026-07-13T10:00:00Z',
    );

bridge.LogEntry _bridgeLog(String id, {String callsign = 'BA4AAA'}) =>
    bridge.LogEntry(
      syncId: id,
      sessionId: _FixedSessionProvider.session.sessionId,
      time: '2026-07-13T10:00:00Z',
      controller: 'BG5CRL',
      callsign: callsign,
      rstSent: '59',
      rstRcvd: '59',
      createdAt: '2026-07-13T10:00:00Z',
      updatedAt: '2026-07-13T10:00:00Z',
    );

final class _FixedSessionProvider extends SessionProvider {
  static const session = Session(
    sessionId: 'undo-session',
    title: 'Undo workbench',
    status: 'active',
    createdAt: '2026-07-13T10:00:00Z',
    updatedAt: '2026-07-13T10:00:00Z',
  );

  @override
  Future<void> get ready => Future<void>.value();

  @override
  String get currentSessionId => session.sessionId;

  @override
  Session get currentSession => session;
}
