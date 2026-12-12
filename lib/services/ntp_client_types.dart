/// The result of one successful SNTP exchange.
class NtpSyncResult {
  const NtpSyncResult({
    required this.offset,
    required this.roundTrip,
    required this.serverTimeUtc,
  });

  /// `server - device`. Positive means the device clock is behind.
  final Duration offset;

  /// Time spent between sending the request and receiving the response.
  final Duration roundTrip;

  /// Server transmit timestamp converted to UTC.
  final DateTime serverTimeUtc;
}

class NtpException implements Exception {
  const NtpException(this.message);

  final String message;

  @override
  String toString() => message;
}
