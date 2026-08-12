import 'dart:convert';

import 'package:frontend/app/common/transcript/caption_models.dart';

typedef HttpExchange = Future<String> Function({
  required String method,
  required Uri uri,
  Map<String, String>? headers,
  String? body,
});

/// Fetches English YouTube captions via InnerTube player + timedtext.
/// HTTP is injected so unit tests never hit the network.
class EnglishCaptionFetcher {
  EnglishCaptionFetcher({required this.httpExchange});

  final HttpExchange httpExchange;

  Future<List<CaptionSegment>> fetch(String videoId) async {
    final tracks = await _listTracks(videoId);
    final enManual =
        tracks.where((t) => t.languageCode.startsWith('en') && !t.isGenerated);
    final enAuto =
        tracks.where((t) => t.languageCode.startsWith('en') && t.isGenerated);
    final CaptionTrack track;
    if (enManual.isNotEmpty) {
      track = enManual.first;
    } else if (enAuto.isNotEmpty) {
      track = enAuto.first;
    } else {
      throw CaptionFetchException(
        CaptionErrorCode.noCaptionsEn,
        'No English caption track for $videoId',
      );
    }

    try {
      final timedUri = Uri.parse(
        track.baseUrl.contains('fmt=')
            ? track.baseUrl
            : '${track.baseUrl}${track.baseUrl.contains('?') ? '&' : '?'}fmt=json3',
      );
      final body = await httpExchange(method: 'GET', uri: timedUri);
      return parseJson3(body, isGenerated: track.isGenerated);
    } on CaptionFetchException {
      rethrow;
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('block') || msg.contains('403')) {
        throw CaptionFetchException(CaptionErrorCode.blocked, e.toString());
      }
      throw CaptionFetchException(CaptionErrorCode.parseError, e.toString());
    }
  }

  Future<List<CaptionTrack>> _listTracks(String videoId) async {
    final uri = Uri.parse('https://www.youtube.com/youtubei/v1/player');
    try {
      final body = await httpExchange(
        method: 'POST',
        uri: uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'context': {
            'client': {'clientName': 'WEB', 'clientVersion': '2.20240101.00.00'}
          },
          'videoId': videoId,
        }),
      );
      return parseCaptionTracks(body);
    } on CaptionFetchException {
      rethrow;
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('block') || msg.contains('403')) {
        throw CaptionFetchException(CaptionErrorCode.blocked, e.toString());
      }
      throw CaptionFetchException(CaptionErrorCode.network, e.toString());
    }
  }

  static List<CaptionTrack> parseCaptionTracks(String playerJson) {
    final decoded = jsonDecode(playerJson) as Map<String, dynamic>;
    final captions = decoded['captions'] as Map<String, dynamic>?;
    final renderer =
        captions?['playerCaptionsTracklistRenderer'] as Map<String, dynamic>?;
    final tracks = renderer?['captionTracks'] as List<dynamic>?;
    if (tracks == null || tracks.isEmpty) {
      throw CaptionFetchException(
        CaptionErrorCode.noCaptionsEn,
        'No captionTracks in player response',
      );
    }
    return tracks.map((raw) {
      final m = raw as Map<String, dynamic>;
      final lang = (m['languageCode'] as String?) ?? '';
      final baseUrl = (m['baseUrl'] as String?) ?? '';
      final kind = m['kind'] as String?;
      return CaptionTrack(
        languageCode: lang,
        baseUrl: baseUrl,
        isGenerated: kind == 'asr',
      );
    }).toList();
  }

  static List<CaptionSegment> parseJson3(String body,
      {required bool isGenerated}) {
    final decoded = jsonDecode(body) as Map<String, dynamic>;
    final events = decoded['events'] as List<dynamic>?;
    if (events == null || events.isEmpty) {
      throw CaptionFetchException(
          CaptionErrorCode.parseError, 'Empty timedtext');
    }
    final out = <CaptionSegment>[];
    for (final event in events) {
      final m = event as Map<String, dynamic>;
      final segs = m['segs'] as List<dynamic>?;
      if (segs == null) continue;
      final text = segs
          .map((s) => (s as Map<String, dynamic>)['utf8'] as String? ?? '')
          .join()
          .trim();
      if (text.isEmpty) continue;
      final startMs = (m['tStartMs'] as num?)?.toDouble() ?? 0;
      final durMs = (m['dDurationMs'] as num?)?.toDouble() ?? 0;
      out.add(CaptionSegment(
        text: text,
        start: startMs / 1000.0,
        duration: durMs / 1000.0,
        isGenerated: isGenerated,
      ));
    }
    if (out.isEmpty) {
      throw CaptionFetchException(CaptionErrorCode.parseError, 'No cue text');
    }
    return out;
  }
}
