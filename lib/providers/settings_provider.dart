import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:openlogtool/config/app_config.dart';
import 'package:openlogtool/models/controller_display.dart';
import 'package:openlogtool/models/export_settings.dart';
import 'package:openlogtool/services/key_value_store.dart';
import 'package:openlogtool/services/ntp_client.dart' as ntp;
import 'package:openlogtool/utils/app_clock.dart';
import 'package:openlogtool/utils/session_name_template.dart';

enum AppLocalePreference { system, simplifiedChinese, english }

class SettingsProvider with ChangeNotifier {
  static const String _themeColorKey = 'themeColor';
  static const String _isDarkModeKey = 'isDarkMode';
  static const String _fontFamilyKey = 'fontFamily';
  static const String _exportSettingsKey = 'exportSettings';
  static const String _sessionTitleExportDefaultsV1Key =
      'sessionTitleExportDefaultsV1';
  static const String _callSignQthLinkKey = 'callSignQthLinkEnabled';
  static const String _paginationEnabledKey = 'paginationEnabled';
  static const String _duplicateCallsignWarningKey =
      'duplicateCallsignWarningEnabled';
  static const String _controllerDeviceModeEnabledKey =
      'controllerDeviceModeEnabled';
  static const String _autoAppendPowerWKey = 'autoAppendPowerW';
  static const String _primarySidebarExpandedKey = 'primarySidebarExpanded';
  static const String _limitWorkbenchWidthKey = 'limitWorkbenchWidth';
  static const String _recordEditorDialogEnabledKey =
      'recordEditorDialogEnabled';
  static const String _appLocalePreferenceKey = 'appLocalePreference';
  static const String _tablePageSizeKey = 'tablePageSize';
  static const String _interfaceScaleKey = 'interfaceScalePercent';
  static const String _sessionNameTemplateKey = 'sessionNameTemplate';
  static const String _timeZoneModeKey = 'timeZoneMode';
  static const String _fixedUtcOffsetMinutesKey = 'fixedUtcOffsetMinutes';
  static const String _timeSourceModeKey = 'timeSourceMode';
  static const String _ntpServerKey = 'ntpServer';
  static const int minInterfaceScale = 80;
  static const int maxInterfaceScale = 150;
  static const int minUtcOffsetMinutes = -12 * 60;
  static const int maxUtcOffsetMinutes = 14 * 60;
  static const int utcOffsetStepMinutes = 15;
  static const String defaultNtpServer = 'ntp.aliyun.com';

  static const List<int> tablePageSizeOptions = [5, 10, 15, 20, 25];
  static final List<int> utcOffsetOptions = List<int>.unmodifiable([
    for (var minutes = minUtcOffsetMinutes;
        minutes <= maxUtcOffsetMinutes;
        minutes += utcOffsetStepMinutes)
      minutes,
  ]);

  Color _themeColor = const Color(0xFF2196F3);
  bool _isDarkMode = false;
  String _fontFamily = '';
  List<String> _availableFonts = [];
  ExportSettings _exportSettings = ExportSettings();
  String _sessionNameTemplate = defaultSessionNameTemplate;
  bool _callSignQthLinkEnabled = true;
  bool _paginationEnabled = true;
  bool _duplicateCallsignWarningEnabled = true;
  bool _controllerDeviceModeEnabled = false;
  bool _autoAppendPowerW = true;
  bool _primarySidebarExpanded = true;
  bool _limitWorkbenchWidth = true;
  bool _recordEditorDialogEnabled = true;
  AppLocalePreference _appLocalePreference = AppLocalePreference.system;
  int _tablePageSize = 10;
  int _interfaceScalePercent = 100;
  TimeZoneMode _timeZoneMode = TimeZoneMode.system;
  int _fixedUtcOffsetMinutes = 0;
  TimeSourceMode _timeSourceMode = TimeSourceMode.system;
  String _ntpServer = defaultNtpServer;
  bool _ntpSyncing = false;
  String? _ntpError;
  DateTime? _ntpLastSyncAt;
  Duration _ntpOffset = Duration.zero;
  Timer? _ntpTimer;
  var _timeSettingsRevision = 0;
  int _scaleRevision = 0;
  Future<void> _scaleSave = Future<void>.value();
  ControllerDisplayPreferences _controllerDisplayPreferences =
      const ControllerDisplayPreferences();
  final Future<KeyValueStore> Function() _preferencesLoader;
  final Future<List<String>> Function() _systemFontsLoader;
  final Future<ntp.NtpSyncResult> Function(String server)? _ntpSyncLoader;
  var _localePreferenceRevision = 0;
  var _disposed = false;

  Color get themeColor => _themeColor;
  bool get isDarkMode => _isDarkMode;
  String? get fontFamily => _fontFamily.isEmpty ? null : _fontFamily;
  List<String> get availableFonts => _availableFonts;
  ExportSettings get exportSettings => _exportSettings;
  String get sessionNameTemplate => _sessionNameTemplate;
  bool get callSignQthLinkEnabled => _callSignQthLinkEnabled;
  bool get paginationEnabled => _paginationEnabled;
  bool get duplicateCallsignWarningEnabled => _duplicateCallsignWarningEnabled;
  bool get autoAppendPowerW => _autoAppendPowerW;
  bool get controllerDeviceModeEnabled => _controllerDeviceModeEnabled;
  bool get primarySidebarExpanded => _primarySidebarExpanded;
  bool get limitWorkbenchWidth => _limitWorkbenchWidth;
  bool get recordEditorDialogEnabled => _recordEditorDialogEnabled;
  AppLocalePreference get appLocalePreference => _appLocalePreference;
  int get tablePageSize => _tablePageSize;
  int get interfaceScalePercent => _interfaceScalePercent;
  double get interfaceScale => _interfaceScalePercent / 100;
  TimeZoneMode get timeZoneMode => _timeZoneMode;
  bool get followSystemTimeZone => _timeZoneMode == TimeZoneMode.system;
  int get fixedUtcOffsetMinutes => _fixedUtcOffsetMinutes;
  String get effectiveTimeZoneLabel => AppClock.instance.displayZoneLabel;
  String get systemTimeZoneOffsetLabel => AppClock.instance.systemZoneLabel;
  int get systemUtcOffsetMinutes => _roundUtcOffset(
        DateTime.now().timeZoneOffset.inMinutes,
      );
  TimeSourceMode get timeSourceMode => _timeSourceMode;
  bool get useNtpTime => _timeSourceMode == TimeSourceMode.ntp;
  bool get ntpSupported => ntp.isNtpSupported;
  String get ntpServer => _ntpServer;
  bool get ntpSyncing => _ntpSyncing;
  String? get ntpError => _ntpError;
  DateTime? get ntpLastSyncAt => _ntpLastSyncAt;
  Duration get ntpOffset => _ntpOffset;
  Locale? get locale => switch (_appLocalePreference) {
        AppLocalePreference.system => null,
        AppLocalePreference.simplifiedChinese => const Locale('zh', 'CN'),
        AppLocalePreference.english => const Locale('en', 'US'),
      };
  ControllerDisplayPreferences get controllerDisplayPreferences =>
      _controllerDisplayPreferences;

  SettingsProvider({
    Future<KeyValueStore> Function()? preferencesLoader,
    Future<List<String>> Function()? systemFontsLoader,
    Future<ntp.NtpSyncResult> Function(String server)? ntpSyncLoader,
  })  : _preferencesLoader = preferencesLoader ?? openKeyValueStore,
        _systemFontsLoader = systemFontsLoader ?? AppConfig.getSystemFonts,
        _ntpSyncLoader = ntpSyncLoader {
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final localePreferenceRevision = _localePreferenceRevision;
    final scaleRevision = _scaleRevision;
    final timeSettingsRevision = _timeSettingsRevision;
    final prefs = await _preferencesLoader();
    if (_disposed) return;
    final storedScale = await prefs.get(_interfaceScaleKey);
    if (_disposed) return;
    if (_scaleRevision == scaleRevision &&
        storedScale is num &&
        storedScale.isFinite) {
      _interfaceScalePercent =
          storedScale.round().clamp(minInterfaceScale, maxInterfaceScale);
    }

    _isDarkMode = await prefs.getBool(_isDarkModeKey);
    _fontFamily = await prefs.getString(_fontFamilyKey) ?? '';

    final colorValue = await prefs.getInt(_themeColorKey);
    if (colorValue != null) {
      _themeColor = Color(colorValue);
    }

    final exportSettingsJson = await prefs.getString(_exportSettingsKey);
    if (exportSettingsJson != null) {
      try {
        _exportSettings =
            ExportSettings.fromJson(json.decode(exportSettingsJson));
      } catch (_) {
        _exportSettings = ExportSettings();
      }
    }
    if (!await prefs.getBool(_sessionTitleExportDefaultsV1Key)) {
      // Earlier releases persisted both switches as false by default. Apply
      // the new default once to existing installations; later explicit
      // opt-outs remain untouched because the migration marker is retained.
      _exportSettings = _exportSettings.copyWith(
        useSessionTitleAsHeader: true,
        useSessionTitleAsFileName: true,
      );
      await prefs.setString(
        _exportSettingsKey,
        json.encode(_exportSettings.toJson()),
      );
      await prefs.setBool(_sessionTitleExportDefaultsV1Key, true);
    }

    final storedSessionNameTemplate =
        await prefs.getString(_sessionNameTemplateKey);
    _sessionNameTemplate =
        (storedSessionNameTemplate?.trim().isNotEmpty ?? false)
            ? storedSessionNameTemplate!
            : defaultSessionNameTemplate;
    _callSignQthLinkEnabled =
        await prefs.getBool(_callSignQthLinkKey, defaultValue: true);
    _paginationEnabled =
        await prefs.getBool(_paginationEnabledKey, defaultValue: true);
    _duplicateCallsignWarningEnabled = await prefs.getBool(
      _duplicateCallsignWarningKey,
      defaultValue: true,
    );
    _autoAppendPowerW =
        await prefs.getBool(_autoAppendPowerWKey, defaultValue: true);
    _controllerDeviceModeEnabled =
        await prefs.getBool(_controllerDeviceModeEnabledKey);
    _primarySidebarExpanded =
        await prefs.getBool(_primarySidebarExpandedKey, defaultValue: true);
    _limitWorkbenchWidth =
        await prefs.getBool(_limitWorkbenchWidthKey, defaultValue: true);
    _recordEditorDialogEnabled =
        await prefs.getBool(_recordEditorDialogEnabledKey, defaultValue: true);
    if (_localePreferenceRevision == localePreferenceRevision) {
      final storedLocalePreference =
          await prefs.getString(_appLocalePreferenceKey);
      _appLocalePreference = AppLocalePreference.values.firstWhere(
        (preference) => preference.name == storedLocalePreference,
        orElse: () => AppLocalePreference.system,
      );
    }
    final storedTablePageSize = await prefs.getInt(_tablePageSizeKey);
    if (storedTablePageSize != null &&
        tablePageSizeOptions.contains(storedTablePageSize)) {
      _tablePageSize = storedTablePageSize;
    }

    final storedTimeZoneMode = await prefs.getString(_timeZoneModeKey);
    final storedUtcOffset = await prefs.getInt(_fixedUtcOffsetMinutesKey);
    final storedTimeSourceMode = await prefs.getString(_timeSourceModeKey);
    final storedNtpServer = await prefs.getString(_ntpServerKey);
    if (_timeSettingsRevision == timeSettingsRevision) {
      _timeZoneMode = TimeZoneMode.values.firstWhere(
        (mode) => mode.name == storedTimeZoneMode,
        orElse: () => TimeZoneMode.system,
      );
      if (storedUtcOffset != null) {
        _fixedUtcOffsetMinutes = _roundUtcOffset(storedUtcOffset);
      }
      _timeSourceMode = TimeSourceMode.values.firstWhere(
        (mode) => mode.name == storedTimeSourceMode,
        orElse: () => TimeSourceMode.system,
      );
      if (_timeSourceMode == TimeSourceMode.ntp && !ntp.isNtpSupported) {
        _timeSourceMode = TimeSourceMode.system;
      }
      if (storedNtpServer != null && storedNtpServer.trim().isNotEmpty) {
        _ntpServer = storedNtpServer.trim();
      }
      _applyClockSettings();
    }
    final controllerPreferencesJson =
        await prefs.getString(controllerDisplayPreferencesStorageKey);
    if (controllerPreferencesJson != null) {
      try {
        _controllerDisplayPreferences = ControllerDisplayPreferences.fromJson(
          json.decode(controllerPreferencesJson),
        );
      } catch (_) {
        _controllerDisplayPreferences = const ControllerDisplayPreferences();
      }
    }

    notifyListeners();

    if (!_disposed &&
        _timeSourceMode == TimeSourceMode.ntp &&
        ntp.isNtpSupported) {
      _startNtpTimer();
      unawaited(syncNtpTime());
    }

    final availableFonts = await _systemFontsLoader();
    if (_disposed) return;
    _availableFonts = availableFonts;
    notifyListeners();
  }

  Future<void> setThemeColor(Color color) async {
    _themeColor = color;
    await _saveSetting(_themeColorKey, color.toARGB32());
    notifyListeners();
  }

  Future<void> toggleDarkMode() async {
    _isDarkMode = !_isDarkMode;
    await _saveSetting(_isDarkModeKey, _isDarkMode);
    notifyListeners();
  }

  Future<void> setDarkMode(bool isDark) async {
    _isDarkMode = isDark;
    await _saveSetting(_isDarkModeKey, isDark);
    notifyListeners();
  }

  Future<void> setFontFamily(String? fontFamily) async {
    final normalized = fontFamily?.trim() ?? '';
    if (_fontFamily == normalized) return;
    _fontFamily = normalized;
    // Apply the selected font immediately. Persisting first made the picker
    // feel unresponsive, especially on slower desktop storage.
    notifyListeners();
    await _saveSetting(_fontFamilyKey, _fontFamily);
  }

  Future<void> setCallSignQthLink(bool enabled) async {
    _callSignQthLinkEnabled = enabled;
    await _saveSetting(_callSignQthLinkKey, enabled);
    notifyListeners();
  }

  Future<void> setPaginationEnabled(bool enabled) async {
    _paginationEnabled = enabled;
    await _saveSetting(_paginationEnabledKey, enabled);
    notifyListeners();
  }

  Future<void> setDuplicateCallsignWarningEnabled(bool enabled) async {
    _duplicateCallsignWarningEnabled = enabled;
    await _saveSetting(_duplicateCallsignWarningKey, enabled);
    notifyListeners();
  }

  Future<void> setAutoAppendPowerW(bool enabled) async {
    _autoAppendPowerW = enabled;
    await _saveSetting(_autoAppendPowerWKey, enabled);
    notifyListeners();
  }

  Future<void> setControllerDeviceModeEnabled(bool enabled) async {
    _controllerDeviceModeEnabled = enabled;
    await _saveSetting(_controllerDeviceModeEnabledKey, enabled);
    notifyListeners();
  }

  Future<void> setPrimarySidebarExpanded(bool expanded) async {
    if (_primarySidebarExpanded == expanded) return;
    _primarySidebarExpanded = expanded;
    notifyListeners();
    await _saveSetting(_primarySidebarExpandedKey, expanded);
  }

  Future<void> setLimitWorkbenchWidth(bool enabled) async {
    if (_limitWorkbenchWidth == enabled) return;
    _limitWorkbenchWidth = enabled;
    notifyListeners();
    await _saveSetting(_limitWorkbenchWidthKey, enabled);
  }

  Future<void> setRecordEditorDialogEnabled(bool enabled) async {
    if (_recordEditorDialogEnabled == enabled) return;
    _recordEditorDialogEnabled = enabled;
    notifyListeners();
    await _saveSetting(_recordEditorDialogEnabledKey, enabled);
  }

  Future<void> setAppLocalePreference(
    AppLocalePreference preference,
  ) async {
    _localePreferenceRevision += 1;
    _appLocalePreference = preference;
    notifyListeners();
    await _saveSetting(_appLocalePreferenceKey, preference.name);
  }

  Future<void> setTablePageSize(int value) async {
    if (!tablePageSizeOptions.contains(value)) return;
    _tablePageSize = value;
    notifyListeners();
    await _saveSetting(_tablePageSizeKey, value);
  }

  Future<void> setInterfaceScalePercent(int value) async {
    _scaleRevision++;
    final next = value.clamp(minInterfaceScale, maxInterfaceScale);
    _interfaceScalePercent = next;
    notifyListeners();
    // Fast +/- clicks must not let a slower old storage write win.
    _scaleSave = _scaleSave
        .catchError((Object _) {})
        .then((_) => _saveSetting(_interfaceScaleKey, next));
    await _scaleSave;
  }

  Future<void> setFollowSystemTimeZone(bool follow) async {
    final mode = follow ? TimeZoneMode.system : TimeZoneMode.fixed;
    if (_timeZoneMode == mode) return;
    _timeSettingsRevision++;
    _timeZoneMode = mode;
    if (!follow && _fixedUtcOffsetMinutes == 0) {
      _fixedUtcOffsetMinutes = systemUtcOffsetMinutes;
    }
    _applyClockSettings();
    notifyListeners();
    await _saveSetting(_timeZoneModeKey, mode.name);
    if (!follow) {
      await _saveSetting(_fixedUtcOffsetMinutesKey, _fixedUtcOffsetMinutes);
    }
  }

  Future<void> setFixedUtcOffsetMinutes(int minutes) async {
    final next = _roundUtcOffset(minutes);
    if (_fixedUtcOffsetMinutes == next && _timeZoneMode == TimeZoneMode.fixed) {
      return;
    }
    _timeSettingsRevision++;
    _timeZoneMode = TimeZoneMode.fixed;
    _fixedUtcOffsetMinutes = next;
    _applyClockSettings();
    notifyListeners();
    await _saveSetting(_timeZoneModeKey, TimeZoneMode.fixed.name);
    await _saveSetting(_fixedUtcOffsetMinutesKey, next);
  }

  Future<void> setUseNtpTime(bool enabled) async {
    if (enabled && !ntp.isNtpSupported) return;
    final mode = enabled ? TimeSourceMode.ntp : TimeSourceMode.system;
    if (_timeSourceMode == mode) return;
    _timeSettingsRevision++;
    _timeSourceMode = mode;
    if (enabled) {
      _startNtpTimer();
      unawaited(syncNtpTime());
    } else {
      _stopNtpTimer();
    }
    _applyClockSettings();
    notifyListeners();
    await _saveSetting(_timeSourceModeKey, mode.name);
  }

  Future<void> setNtpServer(String server) async {
    final normalized = server.trim();
    if (normalized.isEmpty || normalized == _ntpServer) return;
    _timeSettingsRevision++;
    _ntpServer = normalized;
    _ntpError = null;
    notifyListeners();
    await _saveSetting(_ntpServerKey, normalized);
    if (_timeSourceMode == TimeSourceMode.ntp) {
      unawaited(syncNtpTime());
    }
  }

  Future<void> syncNtpTime() async {
    if (_ntpSyncing || _disposed) return;
    _ntpSyncing = true;
    _ntpError = null;
    notifyListeners();
    try {
      final loader = _ntpSyncLoader ?? ntp.syncNtpTime;
      final result = await loader(_ntpServer);
      if (_disposed) return;
      _ntpOffset = result.offset;
      _ntpLastSyncAt = DateTime.now().toUtc();
    } catch (error) {
      if (_disposed) return;
      _ntpError = '$error';
    } finally {
      if (!_disposed) {
        _ntpSyncing = false;
        _applyClockSettings();
        notifyListeners();
      }
    }
  }

  void _startNtpTimer() {
    _ntpTimer?.cancel();
    _ntpTimer = Timer.periodic(const Duration(minutes: 30), (_) {
      if (!_disposed && _timeSourceMode == TimeSourceMode.ntp) {
        unawaited(syncNtpTime());
      }
    });
  }

  void _stopNtpTimer() {
    _ntpTimer?.cancel();
    _ntpTimer = null;
  }

  void _applyClockSettings() {
    final clock = AppClock.instance;
    clock.followSystemTimeZone = _timeZoneMode == TimeZoneMode.system;
    clock.fixedUtcOffsetMinutes = _fixedUtcOffsetMinutes;
    clock.useNtpTime = _timeSourceMode == TimeSourceMode.ntp;
    clock.ntpOffset = _ntpOffset;
  }

  static int _roundUtcOffset(int minutes) {
    final clamped =
        minutes.clamp(minUtcOffsetMinutes, maxUtcOffsetMinutes).toInt();
    final rounded =
        (clamped / utcOffsetStepMinutes).round() * utcOffsetStepMinutes;
    return rounded.clamp(minUtcOffsetMinutes, maxUtcOffsetMinutes).toInt();
  }

  Future<void> setControllerDisplayPreferences(
    ControllerDisplayPreferences preferences,
  ) async {
    _controllerDisplayPreferences = preferences;
    notifyListeners();
    await _saveSetting(
      controllerDisplayPreferencesStorageKey,
      json.encode(preferences.toJson()),
    );
  }

  Future<void> updateExportSettings(ExportSettings settings) async {
    _exportSettings = settings;
    await _saveSetting(_exportSettingsKey, json.encode(settings.toJson()));
    notifyListeners();
  }

  Future<void> setSessionNameTemplate(String template) async {
    final normalized =
        template.trim().isEmpty ? defaultSessionNameTemplate : template.trim();
    _sessionNameTemplate = normalized;
    notifyListeners();
    await _saveSetting(_sessionNameTemplateKey, normalized);
  }

  Future<void> _saveSetting(String key, dynamic value) async {
    final prefs = await _preferencesLoader();

    if (value is bool) {
      await prefs.setBool(key, value);
    } else if (value is String) {
      await prefs.setString(key, value);
    } else if (value is int) {
      await prefs.setInt(key, value);
    } else if (value is double) {
      await prefs.setDouble(key, value);
    }
  }

  Future<void> resetToDefaults() async {
    _localePreferenceRevision += 1;
    _timeSettingsRevision += 1;
    _stopNtpTimer();
    await setInterfaceScalePercent(100);
    _themeColor = const Color(0xFF2196F3);
    _isDarkMode = false;
    _fontFamily = '';
    _exportSettings = ExportSettings();
    _sessionNameTemplate = defaultSessionNameTemplate;
    _callSignQthLinkEnabled = true;
    _paginationEnabled = true;
    _autoAppendPowerW = true;
    _controllerDeviceModeEnabled = false;
    _primarySidebarExpanded = true;
    _limitWorkbenchWidth = true;
    _appLocalePreference = AppLocalePreference.system;
    _tablePageSize = 10;
    _duplicateCallsignWarningEnabled = true;
    _controllerDisplayPreferences = const ControllerDisplayPreferences();
    _timeZoneMode = TimeZoneMode.system;
    _fixedUtcOffsetMinutes = 0;
    _timeSourceMode = TimeSourceMode.system;
    _ntpServer = defaultNtpServer;
    _ntpSyncing = false;
    _ntpError = null;
    _ntpLastSyncAt = null;
    _ntpOffset = Duration.zero;
    AppClock.instance.reset();

    final prefs = await _preferencesLoader();
    await prefs.remove(_themeColorKey);
    await prefs.remove(_isDarkModeKey);
    await prefs.remove(_fontFamilyKey);
    await prefs.remove(_exportSettingsKey);
    await prefs.remove(_sessionNameTemplateKey);
    await prefs.setBool(_sessionTitleExportDefaultsV1Key, true);
    await prefs.remove(_callSignQthLinkKey);
    await prefs.remove(_paginationEnabledKey);
    await prefs.remove(_controllerDeviceModeEnabledKey);
    await prefs.remove(_primarySidebarExpandedKey);
    await prefs.remove(_limitWorkbenchWidthKey);
    await prefs.remove(_appLocalePreferenceKey);
    await prefs.remove(_tablePageSizeKey);
    await prefs.remove(_duplicateCallsignWarningKey);
    await prefs.remove(_autoAppendPowerWKey);
    await prefs.remove(controllerDisplayPreferencesStorageKey);
    await prefs.remove(_timeZoneModeKey);
    await prefs.remove(_fixedUtcOffsetMinutesKey);
    await prefs.remove(_timeSourceModeKey);
    await prefs.remove(_ntpServerKey);

    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopNtpTimer();
    super.dispose();
  }
}
