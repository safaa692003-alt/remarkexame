import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;
import '../services/landing_media_service.dart';

class InlineVideoPlayer extends StatefulWidget {
  final String videoUrl;
  final String title;
  final bool autoPlay;

  const InlineVideoPlayer({
    super.key,
    required this.videoUrl,
    required this.title,
    this.autoPlay = false,
  });

  @override
  State<InlineVideoPlayer> createState() => _InlineVideoPlayerState();
}

class _InlineVideoPlayerState extends State<InlineVideoPlayer> {
  static int _viewCounter = 0;
  late String _viewType;

  @override
  void initState() {
    super.initState();
    _registerView();
  }

  @override
  void didUpdateWidget(covariant InlineVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl ||
        oldWidget.autoPlay != widget.autoPlay) {
      _registerView();
    }
  }

  String? _extractGoogleDriveId(String url) {
    final patterns = [
      RegExp(r'drive\.google\.com/file/d/([a-zA-Z0-9_-]+)'),
      RegExp(r'drive\.google\.com/open\?id=([a-zA-Z0-9_-]+)'),
    ];
    for (final p in patterns) {
      final m = p.firstMatch(url);
      if (m != null && m.groupCount >= 1) return m.group(1);
    }
    return null;
  }

  void _registerView() {
    _viewCounter++;
    _viewType = 'nz-inline-video-$_viewCounter';
    final url = widget.videoUrl.trim();
    final autoPlay = widget.autoPlay;

    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId) {
      final wrapper = web.HTMLDivElement()
        ..style.position = 'relative'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.margin = '0'
        ..style.padding = '0'
        ..style.overflow = 'hidden'
        ..style.direction = 'ltr'
        ..style.backgroundColor = '#0F172A';

      final ytId = LandingVideoItem.extractYouTubeId(url);
      if (ytId != null) {
        final iframe = web.HTMLIFrameElement()
          ..src =
              'https://www.youtube.com/embed/$ytId?rel=0${autoPlay ? '&autoplay=1' : ''}'
          ..allow =
              'accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; fullscreen'
          ..allowFullscreen = true
          ..style.position = 'absolute'
          ..style.top = '0'
          ..style.left = '0'
          ..style.border = 'none'
          ..style.width = '100%'
          ..style.height = '100%'
          ..style.display = 'block'
          ..style.backgroundColor = '#0F172A';
        wrapper.appendChild(iframe);
        return wrapper;
      }

      final driveId = _extractGoogleDriveId(url);
      if (driveId != null) {
        final iframe = web.HTMLIFrameElement()
          ..src = 'https://drive.google.com/file/d/$driveId/preview'
          ..allow = 'autoplay; fullscreen'
          ..allowFullscreen = true
          ..style.position = 'absolute'
          ..style.top = '0'
          ..style.left = '0'
          ..style.border = 'none'
          ..style.width = '100%'
          ..style.height = '100%'
          ..style.display = 'block'
          ..style.backgroundColor = '#0F172A';
        wrapper.appendChild(iframe);
        return wrapper;
      }

      final video = web.HTMLVideoElement()
        ..src = url
        ..controls = true
        ..playsInline = true
        ..autoplay = autoPlay
        ..preload = 'metadata'
        ..style.position = 'absolute'
        ..style.top = '0'
        ..style.left = '0'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.maxWidth = '100%'
        ..style.maxHeight = '100%'
        ..style.display = 'block'
        ..style.objectFit = 'contain'
        ..style.backgroundColor = '#0F172A';
      wrapper.appendChild(video);
      return wrapper;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: HtmlElementView(
        key: ValueKey(_viewType),
        viewType: _viewType,
      ),
    );
  }
}
