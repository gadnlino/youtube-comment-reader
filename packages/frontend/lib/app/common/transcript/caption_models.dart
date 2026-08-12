enum CaptionErrorCode {
  noCaptionsEn,
  blocked,
  timeout,
  parseError,
  network,
  unknown,
}

class CaptionFetchException implements Exception {
  final CaptionErrorCode code;
  final String message;

  CaptionFetchException(this.code, this.message);

  @override
  String toString() => 'CaptionFetchException($code): $message';

  String get apiErrorCode {
    switch (code) {
      case CaptionErrorCode.noCaptionsEn:
        return 'NO_CAPTIONS_EN';
      case CaptionErrorCode.blocked:
        return 'BLOCKED';
      case CaptionErrorCode.timeout:
        return 'TIMEOUT';
      case CaptionErrorCode.parseError:
        return 'PARSE_ERROR';
      case CaptionErrorCode.network:
        return 'NETWORK';
      case CaptionErrorCode.unknown:
        return 'UNKNOWN';
    }
  }
}

class CaptionSegment {
  final String text;
  final double start;
  final double duration;
  final bool isGenerated;

  const CaptionSegment({
    required this.text,
    required this.start,
    required this.duration,
    this.isGenerated = false,
  });

  Map<String, dynamic> toJson() => {
        'text': text,
        'start': start,
        'duration': duration,
      };
}

class CaptionTrack {
  final String languageCode;
  final String baseUrl;
  final bool isGenerated;

  const CaptionTrack({
    required this.languageCode,
    required this.baseUrl,
    required this.isGenerated,
  });
}
