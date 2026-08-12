import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/app/common/transcript/caption_models.dart';
import 'package:frontend/app/common/transcript/transcript_claim_orchestrator.dart';

class FakeTranscriptApi implements TranscriptClaimApi {
  TranscriptPublicStatus status;
  bool claimWins;
  int fetchStatusCalls = 0;
  int claimCalls = 0;
  int uploadCalls = 0;
  int releaseCalls = 0;
  String? lastReleaseCode;

  FakeTranscriptApi({
    this.status = TranscriptPublicStatus.claimable,
    this.claimWins = true,
  });

  @override
  Future<TranscriptStatusResponse> getStatus(String videoId) async {
    fetchStatusCalls++;
    return TranscriptStatusResponse(videoId: videoId, status: status);
  }

  @override
  Future<ClaimResult> claim({
    required String videoId,
    required String claimantId,
    required double durationSec,
  }) async {
    claimCalls++;
    if (!claimWins) {
      return const ClaimResult(result: 'pending');
    }
    status = TranscriptPublicStatus.pending;
    return const ClaimResult(result: 'claimed', ttlSec: 60);
  }

  @override
  Future<void> release({
    required String videoId,
    required String claimantId,
    required String errorCode,
  }) async {
    releaseCalls++;
    lastReleaseCode = errorCode;
    status = TranscriptPublicStatus.cooldown;
  }

  @override
  Future<void> upload({
    required String videoId,
    required String claimantId,
    required List<CaptionSegment> segments,
    bool isGenerated = false,
  }) async {
    uploadCalls++;
    status = TranscriptPublicStatus.ready;
  }
}

void main() {
  group('TranscriptClaimOrchestrator', () {
    test('ready skips fetch', () async {
      var fetches = 0;
      final api = FakeTranscriptApi(status: TranscriptPublicStatus.ready);
      final orch = TranscriptClaimOrchestrator(
        api: api,
        fetchCaptions: (_) async {
          fetches++;
          return [];
        },
      );
      final res = await orch.ensureTranscript(
        videoId: 'v',
        claimantId: 'c',
        durationSec: 100,
      );
      expect(res.outcome, OrchestrationOutcome.ready);
      expect(res.momentMatchingEnabled, isTrue);
      expect(fetches, 0);
      expect(api.claimCalls, 0);
    });

    test('pending does not fetch', () async {
      var fetches = 0;
      final api = FakeTranscriptApi(status: TranscriptPublicStatus.pending);
      final orch = TranscriptClaimOrchestrator(
        api: api,
        fetchCaptions: (_) async {
          fetches++;
          return [];
        },
      );
      final res = await orch.ensureTranscript(
        videoId: 'v',
        claimantId: 'c',
        durationSec: 100,
      );
      expect(res.outcome, OrchestrationOutcome.pending);
      expect(fetches, 0);
      expect(api.claimCalls, 0);
    });

    test('claim win uploads segments', () async {
      final api = FakeTranscriptApi();
      final orch = TranscriptClaimOrchestrator(
        api: api,
        fetchCaptions: (_) async => [
          const CaptionSegment(text: 'hi', start: 0, duration: 1),
        ],
      );
      final res = await orch.ensureTranscript(
        videoId: 'v',
        claimantId: 'c',
        durationSec: 100,
      );
      expect(res.outcome, OrchestrationOutcome.uploaded);
      expect(api.uploadCalls, 1);
      expect(api.releaseCalls, 0);
      expect(res.momentMatchingEnabled, isTrue);
    });

    test('fetch failure releases claim', () async {
      final api = FakeTranscriptApi();
      final orch = TranscriptClaimOrchestrator(
        api: api,
        fetchCaptions: (_) async {
          throw CaptionFetchException(
            CaptionErrorCode.noCaptionsEn,
            'none',
          );
        },
      );
      final res = await orch.ensureTranscript(
        videoId: 'v',
        claimantId: 'c',
        durationSec: 100,
      );
      expect(res.outcome, OrchestrationOutcome.released);
      expect(api.releaseCalls, 1);
      expect(api.lastReleaseCode, 'NO_CAPTIONS_EN');
      expect(api.uploadCalls, 0);
      expect(res.momentMatchingEnabled, isFalse);
    });

    test('cooldown skips fetch', () async {
      var fetches = 0;
      final api = FakeTranscriptApi(status: TranscriptPublicStatus.cooldown);
      final orch = TranscriptClaimOrchestrator(
        api: api,
        fetchCaptions: (_) async {
          fetches++;
          return [];
        },
      );
      final res = await orch.ensureTranscript(
        videoId: 'v',
        claimantId: 'c',
        durationSec: 100,
      );
      expect(res.outcome, OrchestrationOutcome.cooldown);
      expect(fetches, 0);
      expect(res.momentMatchingEnabled, isFalse);
    });
  });
}
