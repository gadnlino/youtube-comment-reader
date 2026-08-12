import 'package:frontend/app/common/transcript/caption_models.dart';

enum TranscriptPublicStatus { ready, pending, claimable, cooldown }

class TranscriptStatusResponse {
  final String videoId;
  final TranscriptPublicStatus status;
  final int? retryAfter;
  final String? embeddingStatus;
  final String? s3Key;

  const TranscriptStatusResponse({
    required this.videoId,
    required this.status,
    this.retryAfter,
    this.embeddingStatus,
    this.s3Key,
  });

  factory TranscriptStatusResponse.fromJson(Map<String, dynamic> json) {
    return TranscriptStatusResponse(
      videoId: json['videoId'] as String? ?? '',
      status: _parseStatus(json['status'] as String?),
      retryAfter: (json['retryAfter'] as num?)?.toInt(),
      embeddingStatus: json['embeddingStatus'] as String?,
      s3Key: json['s3Key'] as String?,
    );
  }

  static TranscriptPublicStatus _parseStatus(String? raw) {
    switch (raw) {
      case 'ready':
        return TranscriptPublicStatus.ready;
      case 'pending':
        return TranscriptPublicStatus.pending;
      case 'cooldown':
        return TranscriptPublicStatus.cooldown;
      default:
        return TranscriptPublicStatus.claimable;
    }
  }
}

class ClaimResult {
  final String result; // claimed | pending | ready | cooldown
  final int? claimExpiresAt;
  final int? ttlSec;
  final int? retryAfter;
  final String? claimedBy;

  const ClaimResult({
    required this.result,
    this.claimExpiresAt,
    this.ttlSec,
    this.retryAfter,
    this.claimedBy,
  });

  factory ClaimResult.fromJson(Map<String, dynamic> json) {
    return ClaimResult(
      result: json['result'] as String? ?? 'pending',
      claimExpiresAt: (json['claimExpiresAt'] as num?)?.toInt(),
      ttlSec: (json['ttlSec'] as num?)?.toInt(),
      retryAfter: (json['retryAfter'] as num?)?.toInt(),
      claimedBy: json['claimedBy'] as String?,
    );
  }

  bool get won => result == 'claimed';
}

abstract class TranscriptClaimApi {
  Future<TranscriptStatusResponse> getStatus(String videoId);
  Future<ClaimResult> claim({
    required String videoId,
    required String claimantId,
    required double durationSec,
  });
  Future<void> release({
    required String videoId,
    required String claimantId,
    required String errorCode,
  });
  Future<void> upload({
    required String videoId,
    required String claimantId,
    required List<CaptionSegment> segments,
    bool isGenerated = false,
  });
}

enum OrchestrationOutcome {
  ready,
  pending,
  uploaded,
  cooldown,
  released,
  skipped,
}

class OrchestrationResult {
  final OrchestrationOutcome outcome;
  final bool momentMatchingEnabled;
  final String? detail;

  const OrchestrationResult({
    required this.outcome,
    required this.momentMatchingEnabled,
    this.detail,
  });
}

typedef CaptionFetchFn = Future<List<CaptionSegment>> Function(String videoId);

/// Single-flight claim orchestration for transcript acquisition.
class TranscriptClaimOrchestrator {
  TranscriptClaimOrchestrator({
    required this.api,
    required this.fetchCaptions,
    this.maxPolls = 0,
    this.pollDelay = Duration.zero,
  });

  final TranscriptClaimApi api;
  final CaptionFetchFn fetchCaptions;
  final int maxPolls;
  final Duration pollDelay;

  Future<OrchestrationResult> ensureTranscript({
    required String videoId,
    required String claimantId,
    required double durationSec,
  }) async {
    final status = await api.getStatus(videoId);

    if (status.status == TranscriptPublicStatus.ready) {
      return const OrchestrationResult(
        outcome: OrchestrationOutcome.ready,
        momentMatchingEnabled: true,
      );
    }

    if (status.status == TranscriptPublicStatus.cooldown) {
      return OrchestrationResult(
        outcome: OrchestrationOutcome.cooldown,
        momentMatchingEnabled: false,
        detail: 'retryAfter=${status.retryAfter}',
      );
    }

    if (status.status == TranscriptPublicStatus.pending) {
      for (var i = 0; i < maxPolls; i++) {
        if (pollDelay > Duration.zero) {
          await Future<void>.delayed(pollDelay);
        }
        final again = await api.getStatus(videoId);
        if (again.status == TranscriptPublicStatus.ready) {
          return const OrchestrationResult(
            outcome: OrchestrationOutcome.ready,
            momentMatchingEnabled: true,
          );
        }
        if (again.status == TranscriptPublicStatus.claimable) break;
        if (again.status == TranscriptPublicStatus.cooldown) {
          return OrchestrationResult(
            outcome: OrchestrationOutcome.cooldown,
            momentMatchingEnabled: false,
            detail: 'retryAfter=${again.retryAfter}',
          );
        }
      }
      return const OrchestrationResult(
        outcome: OrchestrationOutcome.pending,
        momentMatchingEnabled: false,
        detail: 'waiting for other claimant',
      );
    }

    // claimable
    final claim = await api.claim(
      videoId: videoId,
      claimantId: claimantId,
      durationSec: durationSec,
    );

    if (claim.result == 'ready') {
      return const OrchestrationResult(
        outcome: OrchestrationOutcome.ready,
        momentMatchingEnabled: true,
      );
    }
    if (claim.result == 'pending' || claim.result == 'cooldown') {
      return OrchestrationResult(
        outcome: claim.result == 'cooldown'
            ? OrchestrationOutcome.cooldown
            : OrchestrationOutcome.pending,
        momentMatchingEnabled: false,
        detail: claim.result,
      );
    }
    if (!claim.won) {
      return const OrchestrationResult(
        outcome: OrchestrationOutcome.pending,
        momentMatchingEnabled: false,
      );
    }

    try {
      final segments = await fetchCaptions(videoId);
      final isGenerated =
          segments.isNotEmpty ? segments.first.isGenerated : false;
      await api.upload(
        videoId: videoId,
        claimantId: claimantId,
        segments: segments,
        isGenerated: isGenerated,
      );
      return const OrchestrationResult(
        outcome: OrchestrationOutcome.uploaded,
        momentMatchingEnabled: true,
      );
    } on CaptionFetchException catch (e) {
      await api.release(
        videoId: videoId,
        claimantId: claimantId,
        errorCode: e.apiErrorCode,
      );
      return OrchestrationResult(
        outcome: OrchestrationOutcome.released,
        momentMatchingEnabled: false,
        detail: e.apiErrorCode,
      );
    } catch (e) {
      await api.release(
        videoId: videoId,
        claimantId: claimantId,
        errorCode: 'UNKNOWN',
      );
      return OrchestrationResult(
        outcome: OrchestrationOutcome.released,
        momentMatchingEnabled: false,
        detail: e.toString(),
      );
    }
  }
}
