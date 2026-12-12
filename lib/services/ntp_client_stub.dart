import 'package:openlogtool/services/ntp_client_types.dart';

bool get isNtpSupported => false;

Future<NtpSyncResult> syncNtpTime(
  String server, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  throw const NtpException(
    'NTP is not available in this build. The system clock is used instead.',
  );
}
