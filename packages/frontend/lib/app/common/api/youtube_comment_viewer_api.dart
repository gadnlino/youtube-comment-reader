import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:frontend/app/common/exceptions/comments_disabled_exception.dart';
import 'package:frontend/app/common/models/models.dart';
import 'package:frontend/app/common/packages/client_http_package.dart';
import 'package:frontend/app/common/transcript/caption_models.dart';
import 'package:frontend/app/common/transcript/transcript_claim_orchestrator.dart';
import 'package:frontend/app/common/values/constants.dart';

class YoutubeCommentViewerApi {
  final ClientHttpPackage _clientHttp = ClientHttpPackage();

  Future<YouTubeSearchResponse?> searchVideos(
      YouTubeSearchParams params) async {
    Response? response;

    debugPrint('search videos with the following parameters:');
    debugPrint(jsonEncode(params.toJson()));

    try {
      response = await _clientHttp.get(
          url: "${Constants.apiUrl}/search", queryParameters: params.toJson());

      if (response.statusCode! >= 200 &&
          response.statusCode! <= 299 &&
          response.data != null) {
        return YouTubeSearchResponse.fromJson(response.data);
      }

      return null;
    } catch (e) {
      if (response != null) {
        debugPrint('Response:');
        debugPrint(response.data as String);
      }
      debugPrint(e.toString());
      rethrow;
    }
  }

  Future<YouTubeSearchResponse?> listVideos(YouTubeSearchParams params) async {
    Response? response;

    debugPrint('search videos with the following parameters:');
    debugPrint(jsonEncode(params.toJson()));

    try {
      response = await _clientHttp.get(
          url: "${Constants.apiUrl}/search", queryParameters: params.toJson());

      if (response.statusCode! >= 200 &&
          response.statusCode! <= 299 &&
          response.data != null) {
        return YouTubeSearchResponse.fromJson(response.data);
      }

      return null;
    } catch (e) {
      if (response != null) {
        debugPrint('Response:');
        debugPrint(response.data as String);
      }
      debugPrint(e.toString());
      rethrow;
    }
  }

  Future<YouTubeCommentThreadsResponse?> fetchComments(
      YouTubeCommentThreadsParams params) async {
    Response? response;

    if (params.searchTerms != null &&
        params.searchTerms!.isNotEmpty &&
        params.order == 'relevance') {
      params.order = null;
    }

    final url = "${Constants.apiUrl}/video/comments";
    final queryParams = params.toJson();

    queryParams.removeWhere((key, value) => value == null);

    debugPrint(
        'fetch comments with the following parameters:${jsonEncode(queryParams)}');

    try {
      response = await _clientHttp.get(
          url: url,
          queryParameters: queryParams,
          options: Options(
              validateStatus: (status) =>
                  status != null &&
                  ((status >= 200 && status <= 299) || status == 403)));

      if (response.statusCode! >= 200 &&
          response.statusCode! <= 299 &&
          response.data != null) {
        final responseData =
            YouTubeCommentThreadsResponse.fromJson(response.data);

        for (var element in responseData.items) {
          debugPrint(
              'COMMENT: ${element.snippet.topLevelComment.snippet.textDisplay}');
        }

        return responseData;
      }

      if (response.statusCode == 403 &&
          response.data != null &&
          (response.data as String).contains("commentsDisabled")) {
        throw CommentsDisabledException(
            "Comments are disable for this video/live");
      }

      return null;
    } catch (e) {
      if (response != null) {
        debugPrint('Response:');
        debugPrint(response.data as String);
      }
      debugPrint(e.toString());
      rethrow;
    }
  }

  Future<CommentsListResponse?> fetchCommentReplies(
      CommentsListParams params) async {
    Response? response;

    try {
      response = await _clientHttp.get(
          url: "${Constants.apiUrl}/video/comments",
          queryParameters: params.toJson());

      if (response.statusCode! >= 200 &&
          response.statusCode! <= 299 &&
          response.data != null) {
        return CommentsListResponse.fromJson(response.data);
      }

      return null;
    } catch (e) {
      if (response != null) {
        debugPrint('Response:');
        debugPrint(response.data as String);
      }
      debugPrint(e.toString());
      rethrow;
    }
  }

  Future<TranscriptStatusResponse> getTranscriptStatus(String videoId) async {
    final response = await _clientHttp.get(
      url: "${Constants.apiUrl}/transcripts/$videoId",
    );
    if (response.statusCode != null &&
        response.statusCode! >= 200 &&
        response.statusCode! <= 299 &&
        response.data != null) {
      final data = response.data is String
          ? jsonDecode(response.data as String)
          : response.data;
      return TranscriptStatusResponse.fromJson(
          Map<String, dynamic>.from(data as Map));
    }
    throw Exception('Failed to get transcript status');
  }

  Future<ClaimResult> claimTranscript({
    required String videoId,
    required String claimantId,
    required double durationSec,
  }) async {
    final response = await _clientHttp.post(
      url: "${Constants.apiUrl}/transcripts/$videoId/claim",
      data: {
        'claimantId': claimantId,
        'durationSec': durationSec,
      },
    );
    final data = response.data is String
        ? jsonDecode(response.data as String)
        : response.data;
    return ClaimResult.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<void> releaseTranscript({
    required String videoId,
    required String claimantId,
    required String errorCode,
  }) async {
    await _clientHttp.post(
      url: "${Constants.apiUrl}/transcripts/$videoId/release",
      data: {
        'claimantId': claimantId,
        'errorCode': errorCode,
      },
    );
  }

  Future<void> uploadTranscript({
    required String videoId,
    required String claimantId,
    required List<CaptionSegment> segments,
    bool isGenerated = false,
  }) async {
    await _clientHttp.put(
      url: "${Constants.apiUrl}/transcripts/$videoId",
      data: {
        'claimantId': claimantId,
        'isGenerated': isGenerated,
        'segments': segments.map((s) => s.toJson()).toList(),
      },
    );
  }

  Future<Map<String, dynamic>?> matchMoments({
    required String videoId,
    required List<Map<String, String?>> comments,
  }) async {
    final response = await _clientHttp.post(
      url: "${Constants.apiUrl}/video/match-moments",
      data: {
        'videoId': videoId,
        'comments': comments,
      },
    );
    if (response.statusCode != null &&
        response.statusCode! >= 200 &&
        response.statusCode! <= 299 &&
        response.data != null) {
      final data = response.data is String
          ? jsonDecode(response.data as String)
          : response.data;
      return Map<String, dynamic>.from(data as Map);
    }
    return null;
  }
}
