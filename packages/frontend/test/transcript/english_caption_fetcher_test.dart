import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/app/common/transcript/caption_models.dart';
import 'package:frontend/app/common/transcript/english_caption_fetcher.dart';

void main() {
  group('EnglishCaptionFetcher', () {
    test('prefers manual EN over auto EN', () async {
      var calls = 0;
      final fetcher = EnglishCaptionFetcher(
        httpExchange: ({
          required method,
          required uri,
          headers,
          body,
        }) async {
          calls++;
          if (method == 'POST') {
            return '''
{
  "captions": {
    "playerCaptionsTracklistRenderer": {
      "captionTracks": [
        {"languageCode": "en", "baseUrl": "https://example.com/auto", "kind": "asr"},
        {"languageCode": "en", "baseUrl": "https://example.com/manual"}
      ]
    }
  }
}''';
          }
          expect(uri.toString(), contains('example.com/manual'));
          return '''
{
  "events": [
    {"tStartMs": 1000, "dDurationMs": 2000, "segs": [{"utf8": "hello"}]}
  ]
}''';
        },
      );

      final segs = await fetcher.fetch('vid');
      expect(segs, hasLength(1));
      expect(segs.first.text, 'hello');
      expect(segs.first.start, 1.0);
      expect(segs.first.isGenerated, isFalse);
      expect(calls, 2);
    });

    test('throws NO_CAPTIONS_EN when no EN track', () async {
      final fetcher = EnglishCaptionFetcher(
        httpExchange: ({
          required method,
          required uri,
          headers,
          body,
        }) async {
          return '''
{
  "captions": {
    "playerCaptionsTracklistRenderer": {
      "captionTracks": [
        {"languageCode": "es", "baseUrl": "https://example.com/es"}
      ]
    }
  }
}''';
        },
      );

      expect(
        () => fetcher.fetch('vid'),
        throwsA(isA<CaptionFetchException>().having(
          (e) => e.code,
          'code',
          CaptionErrorCode.noCaptionsEn,
        )),
      );
    });

    test('maps blocked errors', () async {
      final fetcher = EnglishCaptionFetcher(
        httpExchange: ({
          required method,
          required uri,
          headers,
          body,
        }) async {
          throw Exception('blocked 403');
        },
      );

      expect(
        () => fetcher.fetch('vid'),
        throwsA(isA<CaptionFetchException>().having(
          (e) => e.code,
          'code',
          CaptionErrorCode.blocked,
        )),
      );
    });

    test('parseJson3 fails on empty events', () {
      expect(
        () => EnglishCaptionFetcher.parseJson3('{"events":[]}',
            isGenerated: false),
        throwsA(isA<CaptionFetchException>().having(
          (e) => e.code,
          'code',
          CaptionErrorCode.parseError,
        )),
      );
    });
  });
}
