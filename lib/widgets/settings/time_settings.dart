import 'package:flutter/material.dart';
import 'package:openlogtool/l10n/l10n.dart';
import 'package:openlogtool/providers/settings_provider.dart';
import 'package:openlogtool/theme/app_theme.dart';
import 'package:openlogtool/utils/app_clock.dart';
import 'package:openlogtool/utils/log_time.dart';
import 'package:openlogtool/widgets/settings/settings_ui.dart';
import 'package:provider/provider.dart';

/// Time zone and time-source preferences.
class TimeSettings extends StatefulWidget {
  const TimeSettings({
    super.key,
    required this.cardPadding,
  });

  final double cardPadding;

  @override
  State<TimeSettings> createState() => _TimeSettingsState();
}

class _TimeSettingsState extends State<TimeSettings> {
  late final TextEditingController _serverController;
  final FocusNode _serverFocus = FocusNode();
  String? _serverError;

  @override
  void initState() {
    super.initState();
    _serverController = TextEditingController(
      text: context.read<SettingsProvider>().ntpServer,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_serverFocus.hasFocus) return;
    final server = context.read<SettingsProvider>().ntpServer;
    if (_serverController.text != server) {
      _serverController.text = server;
    }
  }

  @override
  void dispose() {
    _serverController.dispose();
    _serverFocus.dispose();
    super.dispose();
  }

  Future<void> _saveServer() async {
    final value = _serverController.text.trim();
    if (value.isEmpty) {
      setState(() => _serverError = context.l10n.ntpServerRequired);
      return;
    }
    setState(() => _serverError = null);
    await context.read<SettingsProvider>().setNtpServer(value);
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final l10n = context.l10n;
    final theme = Theme.of(context);

    return SettingsSectionCard(
      icon: Icons.schedule_outlined,
      title: l10n.timeSettingsTitle,
      description: l10n.timeSettingsHint,
      padding: widget.cardPadding,
      contentSpacing: AppSpace.md,
      child: SettingsTileGroup(
        children: [
          SettingsActionTile(
            key: const Key('timezone-follow-system-tile'),
            icon: Icons.public_outlined,
            title: l10n.timeZoneSetting,
            subtitle: settings.followSystemTimeZone
                ? l10n.timeZoneFollowSystemHint(
                    settings.systemTimeZoneOffsetLabel,
                  )
                : l10n.timeZoneFixedHint(settings.effectiveTimeZoneLabel),
            trailing: Switch(
              key: const Key('timezone-follow-system-switch'),
              value: settings.followSystemTimeZone,
              onChanged: settings.setFollowSystemTimeZone,
            ),
          ),
          if (!settings.followSystemTimeZone)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpace.sm,
                AppSpace.xs,
                AppSpace.sm,
                AppSpace.sm,
              ),
              child: DropdownButtonFormField<int>(
                key: const Key('timezone-offset-select'),
                initialValue: settings.fixedUtcOffsetMinutes,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: l10n.timeZoneOffsetLabel,
                  border: const OutlineInputBorder(),
                  isDense: true,
                  prefixIcon: const Icon(Icons.language_outlined, size: 20),
                ),
                items: SettingsProvider.utcOffsetOptions
                    .map(
                      (minutes) => DropdownMenuItem(
                        value: minutes,
                        child: Text(formatUtcOffset(minutes)),
                      ),
                    )
                    .toList(growable: false),
                onChanged: (minutes) {
                  if (minutes != null) {
                    settings.setFixedUtcOffsetMinutes(minutes);
                  }
                },
              ),
            ),
          SettingsActionTile(
            key: const Key('time-source-ntp-tile'),
            icon: Icons.network_check_outlined,
            title: l10n.timeSourceNtp,
            subtitle: !settings.ntpSupported
                ? l10n.timeSourceNtpUnsupported
                : l10n.timeSourceNtpHint,
            trailing: Switch(
              key: const Key('time-source-ntp-switch'),
              value: settings.useNtpTime,
              onChanged: settings.ntpSupported ? settings.setUseNtpTime : null,
            ),
          ),
          if (settings.ntpSupported)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpace.sm,
                AppSpace.xs,
                AppSpace.sm,
                AppSpace.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const Key('ntp-server-field'),
                    controller: _serverController,
                    focusNode: _serverFocus,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                      labelText: l10n.ntpServerLabel,
                      hintText: l10n.ntpServerHint,
                      border: const OutlineInputBorder(),
                      isDense: true,
                      errorText: _serverError,
                      prefixIcon: const Icon(Icons.dns_outlined, size: 20),
                      suffixIcon: IconButton(
                        key: const Key('ntp-server-save'),
                        tooltip: l10n.save,
                        onPressed: _saveServer,
                        icon: const Icon(Icons.check, size: 20),
                      ),
                    ),
                    onSubmitted: (_) => _saveServer(),
                    onChanged: (value) {
                      if (_serverError != null &&
                          value.trim().isNotEmpty &&
                          mounted) {
                        setState(() => _serverError = null);
                      }
                    },
                    onTapOutside: (_) {
                      _serverFocus.unfocus();
                      _saveServer();
                    },
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Wrap(
                    spacing: AppSpace.sm,
                    runSpacing: AppSpace.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        key: const Key('ntp-sync-button'),
                        onPressed:
                            settings.ntpSyncing ? null : settings.syncNtpTime,
                        icon: settings.ntpSyncing
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.sync, size: 18),
                        label: Text(
                          settings.ntpSyncing
                              ? l10n.ntpSyncing
                              : l10n.ntpSyncNow,
                        ),
                      ),
                      Text(
                        _ntpStatusText(context, settings),
                        key: const Key('ntp-sync-status'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: settings.ntpError == null
                              ? theme.colorScheme.onSurfaceVariant
                              : theme.colorScheme.error,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _ntpStatusText(BuildContext context, SettingsProvider settings) {
    final l10n = context.l10n;
    final error = settings.ntpError;
    if (error != null) return l10n.ntpSyncFailed(error);
    final last = settings.ntpLastSyncAt;
    if (last == null) {
      return settings.useNtpTime ? l10n.ntpNotSynced : l10n.ntpUsingSystemTime;
    }
    final formatted = formatLogTimeForDisplay(
      last.toUtc().toIso8601String(),
      includeDate: true,
    );
    final seconds =
        (settings.ntpOffset.inMilliseconds / 1000).toStringAsFixed(3);
    return l10n.ntpLastSynced(formatted, seconds);
  }
}
