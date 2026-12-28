import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'admin_analytics_service.dart';
import 'license_service.dart';
import 'locale_service.dart';

class LandingImageSlide {
  final String id;
  final String stepBadge;
  final String title;
  final String description;
  final List<String> highlights;
  final String imageUrl; // https://... OR data:image/jpeg;base64,... OR empty
  final int colorStart;
  final int colorEnd;

  const LandingImageSlide({
    required this.id,
    required this.stepBadge,
    required this.title,
    required this.description,
    required this.highlights,
    this.imageUrl = '',
    this.colorStart = 0xFF1D4ED8,
    this.colorEnd = 0xFF0284C7,
  });

  LandingImageSlide copyWith({
    String? id,
    String? stepBadge,
    String? title,
    String? description,
    List<String>? highlights,
    String? imageUrl,
    int? colorStart,
    int? colorEnd,
  }) {
    return LandingImageSlide(
      id: id ?? this.id,
      stepBadge: stepBadge ?? this.stepBadge,
      title: title ?? this.title,
      description: description ?? this.description,
      highlights: highlights ?? this.highlights,
      imageUrl: imageUrl ?? this.imageUrl,
      colorStart: colorStart ?? this.colorStart,
      colorEnd: colorEnd ?? this.colorEnd,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'stepBadge': stepBadge,
        'title': title,
        'description': description,
        'highlights': highlights,
        'imageUrl': imageUrl,
        'colorStart': colorStart,
        'colorEnd': colorEnd,
      };

  factory LandingImageSlide.fromMap(Map<String, dynamic> map) {
    final rawHighlights = map['highlights'];
    final highlights = rawHighlights is List
        ? rawHighlights.map((e) => e.toString()).where((s) => s.isNotEmpty).toList()
        : <String>[];
    return LandingImageSlide(
      id: (map['id'] ?? '').toString(),
      stepBadge: (map['stepBadge'] ?? '').toString(),
      title: (map['title'] ?? '').toString(),
      description: (map['description'] ?? '').toString(),
      highlights: highlights,
      imageUrl: (map['imageUrl'] ?? '').toString(),
      colorStart: (map['colorStart'] is int) ? map['colorStart'] as int : 0xFF1D4ED8,
      colorEnd: (map['colorEnd'] is int) ? map['colorEnd'] as int : 0xFF0284C7,
    );
  }
}

class LandingVideoItem {
  final String id;
  final String title;
  final String description;
  final String videoUrl;
  final String thumbnailUrl; // https://... OR data:image/jpeg;base64,... OR empty

  const LandingVideoItem({
    required this.id,
    required this.title,
    required this.description,
    this.videoUrl = '',
    this.thumbnailUrl = '',
  });

  LandingVideoItem copyWith({
    String? id,
    String? title,
    String? description,
    String? videoUrl,
    String? thumbnailUrl,
  }) {
    return LandingVideoItem(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      videoUrl: videoUrl ?? this.videoUrl,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
    );
  }

  /// Extracts a YouTube thumbnail URL automatically when [videoUrl] is a YouTube link.
  String get effectiveThumbnailUrl {
    if (thumbnailUrl.trim().isNotEmpty) return thumbnailUrl.trim();
    final ytId = extractYouTubeId(videoUrl);
    if (ytId != null) {
      return 'https://img.youtube.com/vi/$ytId/hqdefault.jpg';
    }
    return '';
  }

  static String? extractYouTubeId(String url) {
    final clean = url.trim();
    if (clean.isEmpty) return null;
    final patterns = [
      RegExp(r'youtu\.be/([a-zA-Z0-9_-]{11})'),
      RegExp(r'youtube\.com/watch\?.*v=([a-zA-Z0-9_-]{11})'),
      RegExp(r'youtube\.com/embed/([a-zA-Z0-9_-]{11})'),
      RegExp(r'youtube\.com/shorts/([a-zA-Z0-9_-]{11})'),
    ];
    for (final p in patterns) {
      final m = p.firstMatch(clean);
      if (m != null && m.groupCount >= 1) return m.group(1);
    }
    return null;
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'description': description,
        'videoUrl': videoUrl,
        'thumbnailUrl': thumbnailUrl,
      };

  factory LandingVideoItem.fromMap(Map<String, dynamic> map) {
    return LandingVideoItem(
      id: (map['id'] ?? '').toString(),
      title: (map['title'] ?? '').toString(),
      description: (map['description'] ?? '').toString(),
      videoUrl: (map['videoUrl'] ?? '').toString(),
      thumbnailUrl: (map['thumbnailUrl'] ?? '').toString(),
    );
  }
}

class LandingMediaConfig {
  final List<LandingImageSlide> images;
  final List<LandingVideoItem> videos;
  final String androidApkUrl;
  final String androidApkVersion;

  const LandingMediaConfig({
    required this.images,
    required this.videos,
    this.androidApkUrl = '',
    this.androidApkVersion = '1.0.0',
  });

  LandingMediaConfig copyWith({
    List<LandingImageSlide>? images,
    List<LandingVideoItem>? videos,
    String? androidApkUrl,
    String? androidApkVersion,
  }) {
    return LandingMediaConfig(
      images: images ?? this.images,
      videos: videos ?? this.videos,
      androidApkUrl: androidApkUrl ?? this.androidApkUrl,
      androidApkVersion: androidApkVersion ?? this.androidApkVersion,
    );
  }

  Map<String, dynamic> toMap() => {
        'images': images.map((e) => e.toMap()).toList(),
        'videos': videos.map((e) => e.toMap()).toList(),
        'androidApkUrl': androidApkUrl,
        'androidApkVersion': androidApkVersion,
      };

  factory LandingMediaConfig.fromMap(Map<String, dynamic> map) {
    final rawImages = map['images'];
    final rawVideos = map['videos'];
    final images = rawImages is List
        ? rawImages
            .whereType<Map>()
            .map((m) => LandingImageSlide.fromMap(Map<String, dynamic>.from(m)))
            .toList()
        : <LandingImageSlide>[];
    final videos = rawVideos is List
        ? rawVideos
            .whereType<Map>()
            .map((m) => LandingVideoItem.fromMap(Map<String, dynamic>.from(m)))
            .toList()
        : <LandingVideoItem>[];
    final apkUrl = (map['androidApkUrl'] ?? '').toString().trim();
    final apkVer = (map['androidApkVersion'] ?? '').toString().trim();
    return LandingMediaConfig(
      images: images,
      videos: videos,
      androidApkUrl: apkUrl,
      androidApkVersion: apkVer.isNotEmpty ? apkVer : '1.0.0',
    );
  }
}

/// Manages the Landing Page images and videos.
/// Syncs with Firestore (`site_media/landing`) and caches locally in SharedPreferences.
class LandingMediaService {
  LandingMediaService._();
  static final LandingMediaService instance = LandingMediaService._();

  static const String _cacheKey = 'landing_media_config_v1';

  static final LandingMediaConfig defaultConfig = LandingMediaConfig(
    images: const [
      LandingImageSlide(
        id: 'default_1',
        stepBadge: 'الخطوة 1',
        title: 'إنشاء الاختبار ومفتاح الإجابة بسهولة',
        description:
            'حدد عدد الأسئلة (حتى 100 سؤال) وعدد الخيارات (A B C D) والدرجة لكل سؤال ومفتاح الإجابة الصحيح خلال ثوانٍ.',
        highlights: ['حتى 100 سؤال', 'ترتيب عربي أو إنجليزي', 'تعديل فوري للمفتاح'],
        colorStart: 0xFF1D4ED8,
        colorEnd: 0xFF0284C7,
      ),
      LandingImageSlide(
        id: 'default_2',
        stepBadge: 'الخطوة 2',
        title: 'توليد وطباعة ورقة التظليل (OMR) تلقائياً',
        description:
            'يولّد البرنامج ورقة إجابة احترافية بصيغة PDF بمقاس A4 مزودة بعلامات ضبط ذكية في الزوايا لأعلى دقة تصحيح.',
        highlights: ['تصميم A4 قياسي', 'طباعة أو مشاركة PDF', 'علامات محاذاة دقيقة'],
        colorStart: 0xFF0F766E,
        colorEnd: 0xFF0D9488,
      ),
      LandingImageSlide(
        id: 'default_3',
        stepBadge: 'الخطوة 3',
        title: 'التصحيح الفوري بالكاميرا أو السكانر أو PDF',
        description:
            'صوّر الورقة بكاميرا الهاتف أو اسحب رزمة أوراق بالماسح الضوئي أو ارفع ملف PDF متعدد الصفحات ليصححها النظام فوراً.',
        highlights: ['كاميرا الهاتف', 'ماسح ضوئي ADF', 'استيراد صور و PDF'],
        colorStart: 0xFF4F46E5,
        colorEnd: 0xFF7C3AED,
      ),
      LandingImageSlide(
        id: 'default_4',
        stepBadge: 'الخطوة 4',
        title: 'تقارير النتائج وتصدير Excel بضغطة زر',
        description:
            'احصل على إحصائيات شاملة للدرجات، وراجع ورقة كل طالب مع الدوائر الملونة، وصدّر النتائج إلى ملف Excel منسق.',
        highlights: ['ملف Excel (.xlsx)', 'إرسال النتيجة بالبريد', 'تعديل يدوي عند الحاجة'],
        colorStart: 0xFF059669,
        colorEnd: 0xFF10B981,
      ),
    ],
    videos: const [
      LandingVideoItem(
        id: 'default_video_1',
        title: 'الفيديو التعريفي لبرنامج N.Z.remark',
        description:
            'شاهد كيف يعمل N.Z.remark لتصحيح الاختبارات بالكاميرا أو الماسح الضوئي وتصدير درجات Excel فوراً.',
        videoUrl: 'videos/promo.mp4',
        thumbnailUrl: '',
      ),
    ],
  );

  static LandingImageSlide localizeSlide(LandingImageSlide slide) {
    if (!LocaleService.instance.isEnglish) return slide;
    if (slide.id == 'default_1' ||
        slide.title == 'إنشاء الاختبار ومفتاح الإجابة بسهولة') {
      return slide.copyWith(
        stepBadge: 'Step 1',
        title: 'Create Exams & Answer Keys Effortlessly',
        description:
            'Set the number of questions (up to 100), choices (A B C D), points per question, and the correct answer key in seconds.',
        highlights: const [
          'Up to 100 Questions',
          'Arabic or English Layout',
          'Instant Key Editing',
        ],
      );
    }
    if (slide.id == 'default_2' ||
        slide.title == 'توليد وطباعة ورقة التظليل (OMR) تلقائياً') {
      return slide.copyWith(
        stepBadge: 'Step 2',
        title: 'Auto-Generate & Print OMR Bubble Sheets',
        description:
            'Automatically generates professional A4 PDF answer sheets with smart corner alignment markers for maximum grading accuracy.',
        highlights: const [
          'Standard A4 Layout',
          'Print or Share PDF',
          'Precision Alignment Markers',
        ],
      );
    }
    if (slide.id == 'default_3' ||
        slide.title == 'التصحيح الفوري بالكاميرا أو السكانر أو PDF') {
      return slide.copyWith(
        stepBadge: 'Step 3',
        title: 'Instant Grading via Camera, Scanner, or PDF',
        description:
            'Snap a photo with your phone camera, feed a batch through an ADF document scanner, or upload a multi-page PDF for instant grading.',
        highlights: const [
          'Phone Camera',
          'ADF Document Scanner',
          'Import Images & PDF',
        ],
      );
    }
    if (slide.id == 'default_4' ||
        slide.title == 'تقارير النتائج وتصدير Excel بضغطة زر') {
      return slide.copyWith(
        stepBadge: 'Step 4',
        title: 'Analytics Reports & One-Click Excel Export',
        description:
            'Get comprehensive score analytics, review each student sheet with color-coded bubbles, and export formatted Excel reports instantly.',
        highlights: const [
          'Excel (.xlsx) Export',
          'Email Student Results',
          'Manual Override Anytime',
        ],
      );
    }
    return slide;
  }

  static LandingVideoItem localizeVideo(LandingVideoItem video) {
    if (!LocaleService.instance.isEnglish) return video;
    if (video.id == 'default_video_1' ||
        video.title == 'الفيديو التعريفي لبرنامج N.Z.remark') {
      return video.copyWith(
        title: 'N.Z.remark Introductory Video',
        description:
            'Watch how N.Z.remark grades exams via camera or scanner and exports Excel grades instantly.',
      );
    }
    return video;
  }

  final ValueNotifier<LandingMediaConfig> notifier =
      ValueNotifier<LandingMediaConfig>(defaultConfig);

  bool _loadedOnce = false;

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  bool get _firebaseReady => LicenseService.instance.isFirebaseReady;

  Future<LandingMediaConfig> loadMedia({bool forceRefresh = false}) async {
    if (!_loadedOnce) {
      await _loadFromCache();
      _loadedOnce = true;
    }
    if (!_firebaseReady) {
      return notifier.value;
    }
    try {
      final snap = await _db
          .collection('site_media')
          .doc('landing')
          .get(
            forceRefresh
                ? const GetOptions(source: Source.server)
                : const GetOptions(),
          )
          .timeout(const Duration(seconds: 6));
      if (snap.exists && snap.data() != null) {
        final parsed = LandingMediaConfig.fromMap(snap.data()!);
        final merged = LandingMediaConfig(
          images: parsed.images.isNotEmpty ? parsed.images : defaultConfig.images,
          videos: parsed.videos.isNotEmpty ? parsed.videos : defaultConfig.videos,
          androidApkUrl: parsed.androidApkUrl,
          androidApkVersion: parsed.androidApkVersion.isNotEmpty
              ? parsed.androidApkVersion
              : defaultConfig.androidApkVersion,
        );
        notifier.value = merged;
        await _saveToCache(merged);
      }
    } catch (_) {
      // Keep cached or default config if offline or Firestore rules not yet updated
    }
    return notifier.value;
  }

  Future<void> saveMedia(LandingMediaConfig config, {String? logDetails}) async {
    notifier.value = config;
    await _saveToCache(config);

    if (_firebaseReady) {
      await _db.collection('site_media').doc('landing').set({
        ...config.toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      AdminAnalyticsService.instance.logActivity(
        action: 'تحديث وسائط الصفحة الرئيسية',
        details: logDetails ??
            'الصور: ${config.images.length} | الفيديوهات: ${config.videos.length}',
      );
    }
  }

  /// Compresses raw image bytes to a compact JPEG data URI safe for Firestore storage.
  static String encodeImageBytesToDataUri(Uint8List rawBytes) {
    try {
      final decoded = img.decodeImage(rawBytes);
      if (decoded != null) {
        img.Image processed = decoded;
        if (decoded.width > 900 || decoded.height > 900) {
          processed = decoded.width >= decoded.height
              ? img.copyResize(decoded, width: 900)
              : img.copyResize(decoded, height: 900);
        }
        final jpgBytes = img.encodeJpg(processed, quality: 78);
        return 'data:image/jpeg;base64,${base64Encode(jpgBytes)}';
      }
    } catch (_) {
      // Fallback to raw base64 if image decoding fails
    }
    return 'data:image/png;base64,${base64Encode(rawBytes)}';
  }

  /// Builds an [Image] widget from either a `data:image/...;base64,...` URI or an `http(s)` URL.
  static Widget? buildImageFromSource(
    String source, {
    BoxFit fit = BoxFit.cover,
    double? width,
    double? height,
  }) {
    final clean = source.trim();
    if (clean.isEmpty) return null;
    if (clean.startsWith('data:image/')) {
      final commaIdx = clean.indexOf(',');
      if (commaIdx != -1) {
        try {
          final bytes = base64Decode(clean.substring(commaIdx + 1));
          return Image.memory(
            bytes,
            fit: fit,
            width: width,
            height: height,
            errorBuilder: (_, __, ___) => const Icon(
              Icons.broken_image_outlined,
              color: Colors.white70,
              size: 40,
            ),
          );
        } catch (_) {
          return null;
        }
      }
      return null;
    }
    if (clean.startsWith('http://') || clean.startsWith('https://')) {
      return Image.network(
        clean,
        fit: fit,
        width: width,
        height: height,
        loadingBuilder: (ctx, child, progress) {
          if (progress == null) return child;
          return const Center(
            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
          );
        },
        errorBuilder: (_, __, ___) => const Icon(
          Icons.broken_image_outlined,
          color: Colors.white70,
          size: 40,
        ),
      );
    }
    return null;
  }

  Future<void> _loadFromCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null || raw.isEmpty) return;
      final map = jsonDecode(raw);
      if (map is Map<String, dynamic>) {
        final parsed = LandingMediaConfig.fromMap(map);
        if (parsed.images.isNotEmpty || parsed.videos.isNotEmpty) {
          notifier.value = LandingMediaConfig(
            images: parsed.images.isNotEmpty ? parsed.images : defaultConfig.images,
            videos: parsed.videos.isNotEmpty ? parsed.videos : defaultConfig.videos,
          );
        }
      }
    } catch (_) {}
  }

  Future<void> _saveToCache(LandingMediaConfig config) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, jsonEncode(config.toMap()));
    } catch (_) {}
  }
}
