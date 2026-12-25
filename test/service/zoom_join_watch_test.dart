import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/service/zoom_service.dart';

void main() {
  bool refused(List<String> statuses) {
    final watch = ZoomJoinWatch();
    return statuses
        .map((s) => watch.isRefused('MEETING_STATUS_$s'))
        .toList()
        .contains(true);
  }

  test('turned away before getting in', () {
    // What Zoom sent on 24/12/2026 for a room of another account (error 63).
    expect(refused(['CONNECTING', 'DISCONNECTING', 'FAILED', 'ENDED', 'IDLE']),
        isTrue);
    expect(refused(['CONNECTING', 'IN_WAITING_ROOM', 'FAILED']), isTrue);
  });

  test('leaving, or being cut off inside, is not a refusal', () {
    expect(refused(['CONNECTING', 'INMEETING', 'DISCONNECTING', 'IDLE']),
        isFalse);
    expect(refused(['CONNECTING', 'DISCONNECTING', 'ENDED', 'IDLE']), isFalse);
    expect(refused(['CONNECTING', 'INMEETING', 'RECONNECTING', 'FAILED']),
        isFalse);
  });
}
