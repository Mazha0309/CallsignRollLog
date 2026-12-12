import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlogtool/l10n/l10n.dart';
import 'package:openlogtool/models/log_entry.dart';
import 'package:openlogtool/providers/collaboration_provider.dart';
import 'package:openlogtool/providers/dictionary_provider.dart';
import 'package:openlogtool/providers/log_provider.dart';
import 'package:openlogtool/providers/session_provider.dart';
import 'package:openlogtool/providers/settings_provider.dart';
import 'package:openlogtool/utils/app_clock.dart';
import 'package:openlogtool/widgets/log_form.dart';
import 'package:openlogtool/widgets/record_editor_dialog.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AppClock.instance.reset();
  });

  tearDown(AppClock.instance.reset);

  testWidgets('home time field has a date picker that fills the date',
      (tester) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_logFormApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('log-time-date-picker')));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);

    final dialogContext = tester.element(find.byType(DatePickerDialog));
    final okLabel = MaterialLocalizations.of(dialogContext).okButtonLabel;
    await tester.tap(find.text(okLabel));
    await tester.pumpAndSettle();

    final field =
        tester.widget<TextFormField>(find.byKey(const Key('log-time-field')));
    expect(
      field.controller?.text,
      matches(RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$')),
    );
  });

  testWidgets('record editor shows a complete date and time', (tester) async {
    AppClock.instance.followSystemTimeZone = false;
    AppClock.instance.fixedUtcOffsetMinutes = 8 * 60;

    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => DictionaryProvider(autoload: false),
      child: _dialogApp(
        RecordEditorDialog(
          log: LogEntry(
            id: 'log-one',
            sessionId: 'session-one',
            time: '2026-01-01T12:30:00.000Z',
            controller: 'BG5CRL',
            callsign: 'BA1ABC',
            report: '59',
            qth: 'Local QTH',
            device: '',
            power: '',
            antenna: '',
            height: '',
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final timeField = find.byKey(const Key('record-editor-field-time'));
    final editable = find.descendant(
      of: timeField,
      matching: find.byType(EditableText),
    );
    expect(
      tester.widget<EditableText>(editable).controller.text,
      '2026-01-01 20:30',
    );
  });
}

Widget _logFormApp() => MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => CollaborationProvider()),
        ChangeNotifierProvider(create: (_) => LogProvider()),
        ChangeNotifierProvider(
          create: (_) => DictionaryProvider(autoload: false),
        ),
        ChangeNotifierProvider(create: (_) => SessionProvider()),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
      ],
      child: _dialogApp(
        const Scaffold(
          body: SingleChildScrollView(child: LogForm()),
        ),
      ),
    );

Widget _dialogApp(Widget child) => MaterialApp(
      locale: const Locale('zh', 'CN'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    );
