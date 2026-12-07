import 'package:bloodbank/services/call_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('audio plan mirrors the mute / speaker choice', () {
    expect(CallAudioPlan.of(muted: false, speaker: false),
        const CallAudioPlan(muteLocalAudio: false, speakerphone: false));
    expect(CallAudioPlan.of(muted: true, speaker: true),
        const CallAudioPlan(muteLocalAudio: true, speakerphone: true));
  });

  test('mute / speaker chosen before the engine joins are kept (B1)', () async {
    final e = CallEngine(callId: 'c1');
    expect(e.joined, isFalse);
    await e.toggleMute();
    await e.toggleSpeaker();
    // No engine yet: the flags are what join() applies before and after
    // joinChannel, so the microphone is never published while "muted".
    expect(e.audioPlan,
        const CallAudioPlan(muteLocalAudio: true, speakerphone: true));
    await e.toggleMute();
    expect(e.audioPlan.muteLocalAudio, isFalse);
    expect(e.audioPlan.speakerphone, isTrue);
    e.dispose();
  });
}
