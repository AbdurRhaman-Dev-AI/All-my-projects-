import 'package:flutter_test/flutter_test.dart';
import 'package:mediavault/core/constants/api_constants.dart';
import 'package:mediavault/core/extractors/cookie_helper.dart';
import 'package:mediavault/core/extractors/media_extractor_service.dart';
import 'package:mediavault/core/utils/formatters.dart';
import 'package:mediavault/data/models/format_option.dart';
import 'package:mediavault/data/models/inspect_result.dart';
import 'package:mediavault/data/models/media_item.dart';
import 'package:mediavault/data/models/queue_job.dart';
import 'package:mediavault/data/repositories/local_vault_repository.dart';
import 'package:mediavault/state/settings_provider.dart';

void main() {
  group('Platform normalization & Pinterest detection', () {
    test('detectSiteInfo handles pinterest.com and pin.it', () {
      final p1 = detectSiteInfo('https://www.pinterest.com/pin/123456789/');
      expect(p1.platform, 'pinterest');
      expect(p1.siteName, 'Pinterest');

      final p2 = detectSiteInfo('https://pin.it/abcDEF1');
      expect(p2.platform, 'pinterest');
      expect(p2.domain, 'pinterest.com');
    });

    test('resolvePlatformMeta returns Pinterest label and icon', () {
      final meta = resolvePlatformMeta('pinterest');
      expect(meta.label, 'Pinterest');
    });

    test('normalizePlatform unifies aliases cleanly', () {
      expect(normalizePlatform('instagram.com'), 'instagram');
      expect(normalizePlatform('instagr.am'), 'instagram');
      expect(normalizePlatform('Instagram'), 'instagram');
      expect(normalizePlatform('other', sourceDomain: 'instagram.com'), 'instagram');
      expect(normalizePlatform('pin.it'), 'pinterest');
      expect(normalizePlatform('other', sourceDomain: 'pinterest.com'), 'pinterest');
      expect(normalizePlatform('youtu.be'), 'youtube');
      expect(normalizePlatform('x.com'), 'twitter');
      expect(normalizePlatform('fb.watch'), 'facebook');
    });
  });

  group('LocalVaultRepository filtering & stats', () {
    final repo = LocalVaultRepository();
    final sampleItems = [
      MediaItem(
        id: '1',
        platform: 'instagram.com',
        sourceDomain: 'instagram.com',
        siteName: 'Instagram',
        originalUrl: 'https://instagram.com/reel/abc',
        creator: '@creator_ig',
        caption: 'IG Reel',
        mediaType: 'video',
        filePaths: const ['/tmp/ig.mp4'],
        fileSize: 1500000,
        tags: const [],
        notes: '',
        createdAt: DateTime(2026, 12, 1),
      ),
      MediaItem(
        id: '2',
        platform: 'pin.it',
        sourceDomain: 'pin.it',
        siteName: 'Pin',
        originalUrl: 'https://pin.it/xyz',
        creator: '@pin_user',
        caption: 'Pinterest Pin',
        mediaType: 'image',
        filePaths: const ['/tmp/pin.jpg'],
        fileSize: 21000,
        tags: const [],
        notes: '',
        createdAt: DateTime(2026, 12, 2),
      ),
      MediaItem(
        id: '3',
        platform: 'youtube',
        sourceDomain: 'youtube.com',
        siteName: 'YouTube',
        originalUrl: 'https://youtube.com/watch?v=123',
        creator: '@yt_user',
        caption: 'YT Song',
        mediaType: 'audio',
        filePaths: const ['/tmp/song.m4a'],
        fileSize: 4000000,
        tags: const [],
        notes: '',
        createdAt: DateTime(2026, 12, 3),
      ),
    ];

    test('Instagram filter shows Instagram video even if legacy platform key had .com', () {
      final filtered = repo.filterItems(sampleItems, platform: 'instagram');
      expect(filtered.length, 1);
      expect(filtered.first.id, '1');
    });

    test('Pinterest filter shows pin.it item normalized as pinterest', () {
      final filtered = repo.filterItems(sampleItems, platform: 'pinterest');
      expect(filtered.length, 1);
      expect(filtered.first.id, '2');
    });

    test('computeStats aggregates normalized platforms cleanly', () {
      final stats = repo.computeStats(sampleItems);
      expect(stats.totalItems, 3);
      final platforms = stats.platforms.map((p) => p.platform).toSet();
      expect(platforms, containsAll(['instagram', 'pinterest', 'youtube']));
    });
  });

  group('QueueJob serialization & paused state', () {
    test('round-trips paused job with byte progress and downloadSpec', () {
      final original = QueueJob(
        jobId: 'job_42',
        url: 'https://youtube.com/watch?v=abc',
        platform: 'youtube',
        sourceDomain: 'youtube.com',
        siteName: 'YouTube',
        creator: '@channel',
        caption: 'Long 4K Documentary',
        formatId: 'mp4_1080p',
        status: QueueStatus.paused,
        percent: 42.5,
        downloadedBytes: 42500000,
        totalBytes: 100000000,
        mediaType: 'video',
        resolution: '1080p',
        tags: const ['doc', '4k'],
        notes: 'Resume on Wi-Fi',
        downloadSpec: const {
          'mode': 'dual_mux',
          'video_url': 'https://example.com/v.mp4',
          'audio_url': 'https://example.com/a.m4a',
        },
        createdAt: DateTime.utc(2026, 12, 22, 1, 0, 0),
      );

      final decoded = QueueJob.fromJson(original.toJson());
      expect(decoded.jobId, 'job_42');
      expect(decoded.status, QueueStatus.paused);
      expect(decoded.status.isPaused, isTrue);
      expect(decoded.status.isInFlight, isTrue);
      expect(decoded.status.isActive, isFalse);
      expect(decoded.downloadedBytes, 42500000);
      expect(decoded.totalBytes, 100000000);
      expect(decoded.resolution, '1080p');
      expect(decoded.downloadSpec?['mode'], 'dual_mux');
      expect(decoded.tags, ['doc', '4k']);
    });
  });

  group('FormatOption displaySpecs & selectFormat', () {
    test('displaySpecs includes dimensions/bitrate and size', () {
      const video = FormatOption(
        id: 'mp4_1080p',
        kind: 'video',
        label: '1080p',
        description: 'H.264',
        width: 1920,
        height: 1080,
        estimatedSizeBytes: 25 * 1024 * 1024,
      );
      expect(video.displaySpecs, contains('1920×1080'));
      expect(video.displaySpecs, contains('25.0 MB'));

      const audio = FormatOption(
        id: 'audio_m4a_hq',
        kind: 'audio',
        label: 'Audio HQ',
        description: 'AAC',
        bitrateKbps: 128,
        estimatedSizeLabel: '~3.2 MB',
      );
      expect(audio.displaySpecs, contains('128 kbps'));
      expect(audio.displaySpecs, contains('~3.2 MB'));
    });

    test('selectFormat matches video, audio, and image aliases', () {
      const res = InspectResult(
        url: 'https://www.pinterest.com/pin/1/',
        platform: 'pinterest',
        sourceDomain: 'pinterest.com',
        siteName: 'Pinterest',
        creator: '@pin',
        caption: 'Test',
        mediaType: 'video',
        formats: [
          FormatOption(id: 'best_mp4', kind: 'video', label: 'Best', description: '', height: 1080, videoUrl: 'https://e/v.mp4'),
          FormatOption(id: 'mp4_720p', kind: 'video', label: '720p', description: '', height: 720, videoUrl: 'https://e/v720.mp4'),
          FormatOption(id: 'audio_m4a_hq', kind: 'audio', label: 'Audio', description: '', videoUrl: 'https://e/v.mp4', extractAudioOnly: true),
          FormatOption(id: 'original_images', kind: 'image', label: 'Cover', description: '', customImageUrls: ['https://e/img.jpg']),
        ],
      );

      expect(MediaExtractorService.instance.selectFormat(res, 'mp4_720p').id, 'mp4_720p');
      expect(MediaExtractorService.instance.selectFormat(res, 'audio_mp3_320').id, 'audio_m4a_hq');
      expect(MediaExtractorService.instance.selectFormat(res, 'original_images').id, 'original_images');
    });

    test('selectFormat handles full batch resolution and audio/image options', () {
      const ytRes = InspectResult(
        url: 'https://www.youtube.com/watch?v=abc12345678',
        platform: 'youtube',
        sourceDomain: 'youtube.com',
        siteName: 'YouTube',
        creator: '@yt',
        caption: 'Song',
        mediaType: 'video',
        formats: [
          FormatOption(id: 'best_mp4', kind: 'video', label: 'Best', description: '', height: 2160, videoUrl: 'https://e/v2160.mp4'),
          FormatOption(id: 'mp4_2160p', kind: 'video', label: '2160p', description: '', height: 2160, videoUrl: 'https://e/v2160.mp4'),
          FormatOption(id: 'mp4_1080p', kind: 'video', label: '1080p', description: '', height: 1080, videoUrl: 'https://e/v1080.mp4'),
          FormatOption(id: 'mp4_720p', kind: 'video', label: '720p', description: '', height: 720, videoUrl: 'https://e/v720.mp4'),
          FormatOption(id: 'mp4_480p', kind: 'video', label: '480p', description: '', height: 480, videoUrl: 'https://e/v480.mp4'),
          FormatOption(id: 'mp4_360p', kind: 'video', label: '360p', description: '', height: 360, videoUrl: 'https://e/v360.mp4'),
          FormatOption(id: 'audio_m4a_hq', kind: 'audio', label: 'HQ', description: '', audioUrl: 'https://e/a_hq.m4a'),
          FormatOption(id: 'audio_m4a_std', kind: 'audio', label: 'Std', description: '', audioUrl: 'https://e/a_std.m4a'),
          FormatOption(id: 'original_images', kind: 'image', label: 'Thumb', description: '', customImageUrls: ['https://e/thumb.jpg']),
        ],
      );

      expect(MediaExtractorService.instance.selectFormat(ytRes, 'mp4_2160p').id, 'mp4_2160p');
      expect(MediaExtractorService.instance.selectFormat(ytRes, 'mp4_1080p').id, 'mp4_1080p');
      expect(MediaExtractorService.instance.selectFormat(ytRes, 'mp4_720p').id, 'mp4_720p');
      expect(MediaExtractorService.instance.selectFormat(ytRes, 'mp4_480p').id, 'mp4_480p');
      expect(MediaExtractorService.instance.selectFormat(ytRes, 'mp4_360p').id, 'mp4_360p');
      expect(MediaExtractorService.instance.selectFormat(ytRes, 'audio_m4a_hq').id, 'audio_m4a_hq');
      expect(MediaExtractorService.instance.selectFormat(ytRes, 'audio_m4a_std').id, 'audio_m4a_std');
      expect(MediaExtractorService.instance.selectFormat(ytRes, 'audio_mp3_320').id, 'audio_m4a_hq');
      expect(MediaExtractorService.instance.selectFormat(ytRes, 'original_images').id, 'original_images');
    });
  });

  group('YouTube & YT Music playlist / Mix detection', () {
    test('detects regular playlists, YT Music playlists, and Mix links', () {
      expect(
        MediaExtractorService.instance.isYoutubePlaylistUrl(
          'https://youtube.com/playlist?list=PLSgn_rH3Gabc123',
        ),
        isTrue,
      );
      expect(
        MediaExtractorService.instance.isYoutubePlaylistUrl(
          'https://music.youtube.com/playlist?list=OLAK5uy_n12345',
        ),
        isTrue,
      );
      expect(
        MediaExtractorService.instance.isYoutubePlaylistUrl(
          'https://www.youtube.com/watch?v=abc12345678&list=RDabc12345678',
        ),
        isTrue,
      );
      expect(
        MediaExtractorService.instance.isYoutubePlaylistUrl(
          'https://youtu.be/abc12345678?list=RDMMabc12345678',
        ),
        isTrue,
      );
      expect(
        MediaExtractorService.instance.isYoutubePlaylistUrl(
          'https://www.youtube.com/watch?v=abc12345678',
        ),
        isFalse,
      );
      expect(
        MediaExtractorService.instance.isYoutubePlaylistUrl(
          'https://www.instagram.com/reel/abc123/?list=foo',
        ),
        isFalse,
      );
    });
  });

  group('Auto-save Gallery / Music defaults & exportedPaths', () {
    test('SettingsState defaults to native Gallery and Music folders', () {
      const s = SettingsState();
      expect(s.folderLabelFor('video'), contains('Movies/MediaVault'));
      expect(s.folderLabelFor('image'), contains('Pictures/MediaVault'));
      expect(s.folderLabelFor('carousel'), contains('Pictures/MediaVault'));
      expect(s.folderLabelFor('audio'), contains('Music/MediaVault'));
    });

    test('QueueJob preserves exportedPaths across JSON serialization', () {
      final job = QueueJob(
        jobId: 'exp_1',
        url: 'https://instagram.com/reel/xyz',
        platform: 'instagram',
        creator: '@ig',
        caption: 'Reel',
        formatId: 'best_mp4',
        status: QueueStatus.completed,
        percent: 100.0,
        exportedPaths: const ['Movies/MediaVault/Reel_exp_1.mp4'],
        createdAt: DateTime.utc(2026, 12, 22),
      );
      final restored = QueueJob.fromJson(job.toJson());
      expect(restored.exportedPaths, ['Movies/MediaVault/Reel_exp_1.mp4']);
    });

    test('MediaItem round-trips exportedPaths cleanly', () {
      final item = MediaItem(
        id: 'm1',
        platform: 'youtube',
        sourceDomain: 'youtube.com',
        siteName: 'YouTube',
        originalUrl: 'https://youtube.com/watch?v=abc',
        creator: '@yt',
        caption: 'Video',
        mediaType: 'video',
        filePaths: const ['/tmp/v.mp4'],
        exportedPaths: const ['Movies/MediaVault/v.mp4'],
        fileSize: 1024,
        tags: const [],
        notes: '',
        createdAt: DateTime.utc(2026, 12, 22),
      );
      final restored = MediaItem.fromJson(item.toJson());
      expect(restored.exportedPaths, ['Movies/MediaVault/v.mp4']);
    });

    test('FormatOption aspectRatioLabel computes standard ratios accurately', () {
      const f169 = FormatOption(id: 'a', kind: 'video', label: '1080p', description: '', width: 1920, height: 1080);
      const f916 = FormatOption(id: 'b', kind: 'video', label: 'Reel', description: '', width: 1080, height: 1920);
      const f45 = FormatOption(id: 'c', kind: 'image', label: 'Post', description: '', width: 1080, height: 1350);
      const f11 = FormatOption(id: 'd', kind: 'image', label: 'Sq', description: '', width: 1080, height: 1080);

      expect(f169.aspectRatioLabel, '16:9');
      expect(f169.displaySpecs, contains('1920×1080 (16:9)'));
      expect(f916.aspectRatioLabel, '9:16');
      expect(f45.aspectRatioLabel, '4:5');
      expect(f11.aspectRatioLabel, '1:1');
    });
  });

  group('Pornhub detection & unlimited 1 MB–100 GB+ sizes', () {
    test('detectSiteInfo, normalizePlatform, and resolvePlatformMeta handle Pornhub domains', () {
      for (final url in const [
        'https://www.pornhub.com/view_video.php?viewkey=ph64abc123',
        'https://rt.pornhub.com/view_video.php?viewkey=ph64abc123',
        'https://www.pornhub.org/embed/ph64abc123',
      ]) {
        final info = detectSiteInfo(url);
        expect(info.platform, 'pornhub');
        expect(info.domain, 'pornhub.com');
        expect(info.siteName, 'Pornhub');
      }

      expect(normalizePlatform('pornhub.com'), 'pornhub');
      expect(normalizePlatform('rt.pornhub.com'), 'pornhub');
      expect(normalizePlatform('other', sourceDomain: 'pornhub.org'), 'pornhub');
      expect(resolvePlatformMeta('pornhub').label, 'Pornhub');
    });

    test('formatBytes supports 1 MB, 50 GB, 100 GB, and 1.5 TB', () {
      expect(formatBytes(1024 * 1024), '1.0 MB');
      expect(formatBytes(50 * 1024 * 1024 * 1024), '50.0 GB');
      expect(formatBytes(107374182400), '100 GB');
      expect(formatBytes((1.5 * 1024 * 1024 * 1024 * 1024).round()), '1.5 TB');
    });

    test('QueueJob round-trips 64-bit 100 GB byte counts accurately', () {
      const hundredGb = 107374182400;
      final job = QueueJob(
        jobId: 'big_100g',
        url: 'https://www.pornhub.com/view_video.php?viewkey=ph100g',
        platform: 'pornhub',
        creator: '@creator',
        caption: 'Huge Archive',
        formatId: 'best_mp4',
        status: QueueStatus.downloading,
        percent: 50.0,
        downloadedBytes: 53687091200,
        totalBytes: hundredGb,
        createdAt: DateTime.utc(2026, 12, 22),
      );
      final decoded = QueueJob.fromJson(job.toJson());
      expect(decoded.totalBytes, hundredGb);
      expect(decoded.downloadedBytes, 53687091200);
      expect(decoded.platform, 'pornhub');
    });
  });
}
