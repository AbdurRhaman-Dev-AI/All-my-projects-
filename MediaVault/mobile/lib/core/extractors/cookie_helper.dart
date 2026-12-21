import 'dart:io';

import 'package:dio/dio.dart';

/// Shared HTTP, cookie, HTML/JSON decoding, and site-classification helpers
/// used by all pure-Dart native extractors.
const String kDesktopUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

const String kDiscordBotUserAgent =
    'Mozilla/5.0 (compatible; Discordbot/2.0; +https://discordapp.com)';

const String kIosYoutubeUserAgent =
    'com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)';

/// Parses an optional Netscape `cookies.txt` file and returns a `Cookie` header
/// string matching [host], or null if no cookies match.
Future<String?> cookieHeaderForHost(String? cookiesPath, String host) async {
  if (cookiesPath == null || cookiesPath.trim().isEmpty) return null;
  try {
    final file = File(cookiesPath);
    if (!await file.exists()) return null;
    final lines = await file.readAsLines();
    final target = host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
    final pairs = <String>[];
    final seenNames = <String>{};

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty ||
          (line.startsWith('#') && !line.startsWith('#HttpOnly_'))) {
        continue;
      }
      final cleaned =
          line.startsWith('#HttpOnly_') ? line.substring(10) : line;
      final parts = cleaned.split('\t');
      if (parts.length < 7) continue;

      final domain = parts[0].trim().toLowerCase().replaceFirst(RegExp(r'^\.'), '');
      final name = parts[5].trim();
      final value = parts[6].trim();
      if (name.isEmpty || domain.isEmpty) continue;

      final matches = target == domain || target.endsWith('.$domain');
      if (matches && seenNames.add(name)) {
        pairs.add('$name=$value');
      }
    }
    return pairs.isEmpty ? null : pairs.join('; ');
  } catch (_) {
    return null;
  }
}

/// Decodes JSON-escaped URLs found inside HTML `<script>` blobs
/// (e.g. `\/`, `\u0026`, `\u003d`, `\u0025`).
String decodeJsonUnicodeEscapes(String raw) {
  var out = raw.replaceAll(r'\/', '/').replaceAll(r'\\', '\\');
  out = out.replaceAllMapped(
    RegExp(r'\\u([0-9a-fA-F]{4})'),
    (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
  );
  return out;
}

/// Decodes common HTML entities in meta tags and page titles.
String unescapeHtmlEntities(String input) {
  return input
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&#x27;', "'")
      .replaceAll('&#x2F;', '/')
      .replaceAll('&nbsp;', ' ')
      .replaceAllMapped(
        RegExp(r'&#x([0-9a-fA-F]+);'),
        (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
      )
      .replaceAllMapped(
        RegExp(r'&#(\d+);'),
        (m) => String.fromCharCode(int.parse(m.group(1)!)),
      );
}

/// Extracts a balanced JSON object starting at the first `{` after [marker].
String? extractBalancedJsonAfter(String html, String marker) {
  final idx = html.indexOf(marker);
  if (idx < 0) return null;
  final start = html.indexOf('{', idx + marker.length);
  if (start < 0) return null;

  var depth = 0;
  var inString = false;
  var escaped = false;

  for (var i = start; i < html.length; i++) {
    final c = html.codeUnitAt(i);
    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (c == 92 /* \ */) {
        escaped = true;
      } else if (c == 34 /* " */) {
        inString = false;
      }
      continue;
    }
    if (c == 34 /* " */) {
      inString = true;
    } else if (c == 123 /* { */) {
      depth++;
    } else if (c == 125 /* } */) {
      depth--;
      if (depth == 0) {
        return html.substring(start, i + 1);
      }
    }
  }
  return null;
}

/// Extracts an HTML `<meta>` tag content attribute by property or name.
String? extractMetaContent(String html, String key) {
  final escaped = RegExp.escape(key);
  final p1 = RegExp(
    '<meta[^>]+(?:property|name)=["\']$escaped["\'][^>]+content=["\']([^"\']*)["\']',
    caseSensitive: false,
  ).firstMatch(html);
  if (p1 != null) {
    final val = unescapeHtmlEntities(p1.group(1) ?? '').trim();
    if (val.isNotEmpty) return val;
  }
  final p2 = RegExp(
    '<meta[^>]+content=["\']([^"\']*)["\'][^>]+(?:property|name)=["\']$escaped["\']',
    caseSensitive: false,
  ).firstMatch(html);
  if (p2 != null) {
    final val = unescapeHtmlEntities(p2.group(1) ?? '').trim();
    if (val.isNotEmpty) return val;
  }
  return null;
}

/// Normalizes creator handle to start with `@`.
String normalizeCreator(String? raw) {
  final cleaned = (raw ?? '').trim();
  if (cleaned.isEmpty) return '@unknown';
  return cleaned.startsWith('@') ? cleaned : '@$cleaned';
}

({String platform, String domain, String siteName}) detectSiteInfo(String url) {
  final uri = Uri.tryParse(url);
  final host =
      (uri?.host ?? '').toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  final path = (uri?.path ?? '').toLowerCase();

  if (host == 'youtube.com' ||
      host == 'm.youtube.com' ||
      host == 'music.youtube.com' ||
      host == 'youtu.be') {
    if (path.contains('/shorts/')) {
      return (
        platform: 'youtube_shorts',
        domain: 'youtube.com',
        siteName: 'YouTube Shorts',
      );
    }
    return (platform: 'youtube', domain: 'youtube.com', siteName: 'YouTube');
  }
  if (host.contains('tiktok.com')) {
    return (platform: 'tiktok', domain: 'tiktok.com', siteName: 'TikTok');
  }
  if (host.contains('twitter.com') ||
      host.contains('x.com') ||
      host == 't.co' ||
      host.contains('fxtwitter.com') ||
      host.contains('vxtwitter.com') ||
      host.contains('fixvx.com')) {
    return (platform: 'twitter', domain: 'x.com', siteName: 'X / Twitter');
  }
  if (host.contains('instagram.com') || host.contains('instagr.am')) {
    return (
      platform: 'instagram',
      domain: 'instagram.com',
      siteName: 'Instagram',
    );
  }
  if (host.contains('pinterest.') || host == 'pin.it' || host.endsWith('.pin.it')) {
    return (
      platform: 'pinterest',
      domain: 'pinterest.com',
      siteName: 'Pinterest',
    );
  }
  if (host.contains('facebook.com') ||
      host.contains('fb.watch') ||
      host.contains('fb.com')) {
    return (platform: 'facebook', domain: 'facebook.com', siteName: 'Facebook');
  }
  if (host.contains('reddit.com') || host == 'redd.it') {
    return (platform: 'reddit', domain: 'reddit.com', siteName: 'Reddit');
  }
  if (host.contains('vimeo.com')) {
    return (platform: 'vimeo', domain: 'vimeo.com', siteName: 'Vimeo');
  }
  if (host.contains('pornhub.')) {
    return (platform: 'pornhub', domain: 'pornhub.com', siteName: 'Pornhub');
  }

  if (host.isNotEmpty) {
    final first = host.split('.').first;
    final cleanName = first.isNotEmpty
        ? '${first[0].toUpperCase()}${first.substring(1)}'
        : host;
    return (platform: host, domain: host, siteName: cleanName);
  }
  return (platform: 'other', domain: 'web', siteName: 'Web');
}

String classifyExtractError(Object error) {
  if (error is DioException) {
    if (error.type == DioExceptionType.cancel) {
      return 'Cancelled';
    }
    final status = error.response?.statusCode;
    if (status == 403) {
      return 'Access denied (HTTP 403) by the media server. Try again or pick another quality.';
    }
    if (status == 404) {
      return 'This post could not be found. It may have been deleted or the URL is invalid.';
    }
    if (status == 429) {
      return 'Rate-limited by the platform. Wait a moment and try again.';
    }
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      return 'The server took too long to respond. Please try again.';
    }
    final inner = error.error?.toString().toLowerCase() ?? '';
    if (inner.contains('connection closed') ||
        inner.contains('broken pipe') ||
        inner.contains('connection reset')) {
      return 'Connection dropped while downloading. Check your internet and tap retry.';
    }
    if (error.type == DioExceptionType.connectionError ||
        inner.contains('socketexception') ||
        inner.contains('failed host lookup')) {
      return 'Network error while reaching the site. Check your internet connection and try again.';
    }
    if (status != null) {
      return 'Download server returned HTTP $status. Please try again.';
    }
  }

  var msg = error.toString().trim();
  msg = msg.replaceFirst(RegExp(r'^Exception:\s*'), '');
  msg = msg.replaceFirst(RegExp(r'^Bad state:\s*'), '');

  final platformMatch = RegExp(
    r'^PlatformException\([^,]+,\s*(.*?)(?:,\s*null,\s*null\))?$',
    dotAll: true,
  ).firstMatch(msg);
  if (platformMatch != null && platformMatch.group(1) != null) {
    msg = platformMatch.group(1)!.trim();
    if (msg.endsWith(')')) msg = msg.substring(0, msg.length - 1).trim();
  }

  final lower = msg.toLowerCase();
  if (lower.contains('connection closed') ||
      lower.contains('connection reset') ||
      lower.contains('broken pipe')) {
    return 'Connection dropped while downloading. Check your internet and tap retry.';
  }
  if (lower.contains('socketexception') ||
      lower.contains('failed host lookup') ||
      lower.contains('connection error') ||
      lower.contains('network is unreachable') ||
      lower.contains('connection timed out')) {
    return 'Network error while reaching the site. Check your internet connection and try again.';
  }
  if (lower.contains('receive timeout') || lower.contains('connection timeout')) {
    return 'The site took too long to respond. Please try again.';
  }
  if (lower.contains('429') || lower.contains('rate limit')) {
    return 'Rate-limited by the platform. Wait a moment and try again.';
  }
  if (lower.contains('403') || lower.contains('forbidden')) {
    return 'Access denied (HTTP 403) by the media server. Try again or pick another quality.';
  }
  if (lower.contains('404') ||
      lower.contains('not found') ||
      lower.contains('deleted')) {
    return 'This post could not be found. It may have been deleted or the URL is invalid.';
  }
  if (lower.contains('private') ||
      lower.contains('login') ||
      lower.contains('cookies') ||
      lower.contains('sign in') ||
      lower.contains('age-restricted')) {
    return msg.length > 160
        ? 'This post may be private or require login. Add cookies in Settings → Platform Cookies and try again.'
        : msg;
  }
  if (msg.length > 220) {
    return '${msg.substring(0, 220)}...';
  }
  return msg.isEmpty ? 'Failed to extract media from this link.' : msg;
}
