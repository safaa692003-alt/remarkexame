import 'package:flutter_web_plugins/url_strategy.dart';

/// Enables clean path-based URLs on Flutter Web (e.g. `/saranoza-panel`).
void configureWebUrlStrategy() {
  usePathUrlStrategy();
}
