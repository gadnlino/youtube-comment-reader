import 'package:frontend/app/common/api/youtube_comment_viewer_api.dart';
import 'package:frontend/app/common/transcript/caption_models.dart';
import 'package:frontend/app/common/transcript/transcript_claim_orchestrator.dart';

class YoutubeTranscriptClaimApi implements TranscriptClaimApi {
  YoutubeTranscriptClaimApi(this._api);

  final YoutubeCommentViewerApi _api;

  @override
  Future<TranscriptStatusResponse> getStatus(String videoId) {
    return _api.getTranscriptStatus(videoId);
  }

  @override
  Future<ClaimResult> claim({
    required String videoId,
    required String claimantId,
    required double durationSec,
  }) {
    return _api.claimTranscript(
      videoId: videoId,
      claimantId: claimantId,
      durationSec: durationSec,
    );
  }

  @override
  Future<void> release({
    required String videoId,
    required String claimantId,
    required String errorCode,
  }) {
    return _api.releaseTranscript(
      videoId: videoId,
      claimantId: claimantId,
      errorCode: errorCode,
    );
  }

  @override
  Future<void> upload({
    required String videoId,
    required String claimantId,
    required List<CaptionSegment> segments,
    bool isGenerated = false,
  }) {
    return _api.uploadTranscript(
      videoId: videoId,
      claimantId: claimantId,
      segments: segments,
      isGenerated: isGenerated,
    );
  }
}
