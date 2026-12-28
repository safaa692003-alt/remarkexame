import 'package:flutter/material.dart';
import '../services/export_platform.dart';
import '../services/locale_service.dart';

class InlineVideoPlayer extends StatelessWidget {
  final String videoUrl;
  final String title;
  final bool autoPlay;

  const InlineVideoPlayer({
    super.key,
    required this.videoUrl,
    required this.title,
    this.autoPlay = false,
  });

  static const String _hostedBaseUrl = 'https://remarkexame.web.app';

  String get _resolvedUrl {
    final clean = videoUrl.trim();
    if (clean.isEmpty) return '$_hostedBaseUrl/videos/promo.mp4';
    if (clean.startsWith('http://') || clean.startsWith('https://')) {
      return clean;
    }
    final normalized = clean.startsWith('/') ? clean : '/$clean';
    return '$_hostedBaseUrl$normalized';
  }

  @override
  Widget build(BuildContext context) {
    watchLocale(context);
    final url = _resolvedUrl;

    return Material(
      color: const Color(0xFF0F172A),
      child: InkWell(
        onTap: () => openExternalUrl(url),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.play_circle_fill_rounded,
                  color: Color(0xFF10B981),
                  size: 56,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () => openExternalUrl(url),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10,
                  ),
                ),
                icon: const Icon(Icons.play_arrow_rounded, size: 20),
                label: Text(tr('تشغيل الفيديو', 'Play Video')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
