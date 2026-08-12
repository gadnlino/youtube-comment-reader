import 'dart:convert';
import 'dart:math';
import 'package:frontend/app/common/api/youtube_comment_viewer_api.dart';
import 'package:frontend/app/common/exceptions/comments_disabled_exception.dart';
import 'package:frontend/app/common/models/models.dart';
import 'package:frontend/app/common/transcript/caption_http.dart';
import 'package:frontend/app/common/transcript/transcript_claim_orchestrator.dart';
import 'package:frontend/app/common/transcript/youtube_transcript_claim_api.dart';
import 'package:get/get.dart';

class CommentMomentMatch {
  final String? timestamp;
  final double? start;
  final double? confidence;
  final String method;
  final bool reliable;

  const CommentMomentMatch({
    this.timestamp,
    this.start,
    this.confidence,
    required this.method,
    required this.reliable,
  });

  factory CommentMomentMatch.fromJson(Map<String, dynamic> json) {
    final match = json['match'] as Map<String, dynamic>?;
    final method = json['method'] as String? ?? 'no_reliable_match';
    final reliable = method != 'no_reliable_match' && match != null;
    return CommentMomentMatch(
      timestamp: match?['timestamp'] as String?,
      start: (match?['start'] as num?)?.toDouble(),
      confidence: (json['final_confidence'] as num?)?.toDouble() ??
          (match?['confidence'] as num?)?.toDouble(),
      method: method,
      reliable: reliable,
    );
  }
}

class VideoCommentsPageController extends GetxController {
  final __ycvApi = YoutubeCommentViewerApi();

  Rx<bool> loading = Rx(false);
  Rx<bool> loadingComments = Rx(false);
  Rxn<YouTubeSearchItem> selectedVideo = Rxn();

  Rxn<YouTubeCommentThreadsResponse> videoCommentsLastResponse = Rxn();

  RxList<YouTubeCommentThread> commentsThreadList = RxList();
  Rx<bool> commentsDisabledForVideo = Rx(false);

  Rx<bool> videoDescriptionExpanded = Rx(false);

  final Rxn<YouTubeCommentThreadsParams> __searchParams = Rxn();

  Rx<FilterOptions> currentFilterOptions =
      Rx(FilterOptions(showPositives: true, showNegatives: true));

  /// Soft-disable moment matching when transcript is unavailable / cooldown.
  RxBool momentMatchingEnabled = false.obs;
  RxMap<String, CommentMomentMatch> commentMomentMatches =
      <String, CommentMomentMatch>{}.obs;

  late final String _claimantId =
      'flutter-${DateTime.now().millisecondsSinceEpoch}-${Random().nextInt(1 << 32)}';

  @override
  void onInit() {
    currentFilterOptions.value = FilterOptions();

    (() async {
      try {
        loading.value = true;

        selectedVideo.value =
            YouTubeSearchItem.fromJson(jsonDecode(Get.parameters['video']!));

        if (selectedVideo.value != null && selectedVideo.value!.id.isNotEmpty) {
          // Comments load remains non-blocking relative to transcript claim.
          final commentsFuture =
              __ycvApi.fetchComments(__getDefaultSearchParams());
          final transcriptFuture = _ensureTranscript();

          videoCommentsLastResponse.value = await commentsFuture;
          await transcriptFuture;

          if (videoCommentsLastResponse.value != null &&
              videoCommentsLastResponse.value!.items.isNotEmpty) {
            commentsThreadList.value = videoCommentsLastResponse.value!.items;
          }

          if (momentMatchingEnabled.value) {
            await _matchVisibleComments();
          }
        }
      } on CommentsDisabledException {
        commentsDisabledForVideo.value = true;
      } finally {
        loading.value = false;
      }
    })();

    ever(currentFilterOptions, (callback) {
      var newSearchParams = __getDefaultSearchParams();

      newSearchParams.searchTerms = callback.keywords;
      newSearchParams.order = callback.order;
      newSearchParams.pageToken = null;
      newSearchParams.showPositives = callback.showPositives;
      newSearchParams.showNegatives = callback.showNegatives;

      __searchParams.value = newSearchParams;
    });

    super.onInit();
  }

  Future<void> _ensureTranscript() async {
    try {
      final orchestrator = TranscriptClaimOrchestrator(
        api: YoutubeTranscriptClaimApi(__ycvApi),
        fetchCaptions: (videoId) =>
            createDefaultEnglishCaptionFetcher().fetch(videoId),
        maxPolls: 3,
        pollDelay: const Duration(seconds: 2),
      );
      final result = await orchestrator.ensureTranscript(
        videoId: selectedVideo.value!.id,
        claimantId: _claimantId,
        durationSec: 600,
      );
      momentMatchingEnabled.value = result.momentMatchingEnabled;
    } catch (e) {
      momentMatchingEnabled.value = false;
    }
  }

  Future<void> _matchVisibleComments() async {
    if (!momentMatchingEnabled.value || selectedVideo.value == null) return;
    final comments = commentsThreadList
        .take(20)
        .map((t) => {
              'id': t.id,
              'text': t.snippet.topLevelComment.snippet.textOriginal,
            })
        .toList();
    if (comments.isEmpty) return;
    try {
      final res = await __ycvApi.matchMoments(
        videoId: selectedVideo.value!.id,
        comments: comments,
      );
      if (res == null || res['enabled'] != true) return;
      final matches = res['matches'] as List<dynamic>? ?? [];
      for (final raw in matches) {
        final m = Map<String, dynamic>.from(raw as Map);
        final id = m['comment_id'] as String?;
        if (id == null) continue;
        final parsed = CommentMomentMatch.fromJson(m);
        if (parsed.reliable) {
          commentMomentMatches[id] = parsed;
        }
      }
      commentMomentMatches.refresh();
    } catch (_) {
      // Soft-fail: matching is best-effort.
    }
  }

  loadMoreComments() async {
    try {
      loadingComments.value = true;

      var searchResponse = await __ycvApi.fetchComments(__searchParams.value!);

      if (searchResponse != null) {
        commentsThreadList.addAll(searchResponse.items);
      }

      videoCommentsLastResponse.value = searchResponse;
      if (momentMatchingEnabled.value) {
        await _matchVisibleComments();
      }
    } finally {
      loadingComments.value = false;
    }
  }

  reloadComments() async {
    if (!loadingComments.value) {
      commentsThreadList.value = [];

      try {
        loadingComments.value = true;
        await loadMoreComments();
      } finally {
        loadingComments.value = false;
      }
    }
  }

  clearFilters() {
    currentFilterOptions.value = FilterOptions();
  }

  YouTubeCommentThreadsParams __getDefaultSearchParams() {
    return YouTubeCommentThreadsParams(
        videoId: selectedVideo.value!.id,
        pageToken: videoCommentsLastResponse.value?.nextPageToken,
        part: 'snippet,replies');
  }
}
