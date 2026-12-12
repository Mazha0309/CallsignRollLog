import 'package:openlogtool/services/ntp_client_types.dart';
import 'package:openlogtool/services/ntp_client_stub.dart'
    if (dart.library.io) 'package:openlogtool/services/ntp_client_io.dart'
    as implementation;

export 'package:openlogtool/services/ntp_client_types.dart';

/// Whether this build can perform a UDP SNTP request.
bool get isNtpSupported => implementation.isNtpSupported;

/// Queries [server] (optionally `host:port`) and returns the measured offset.
Future<NtpSyncResult> syncNtpTime(
  String server, {
  Duration timeout = const Duration(seconds: 5),
}) =>
    implementation.syncNtpTime(server, timeout: timeout);
