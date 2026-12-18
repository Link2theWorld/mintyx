import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

final _quickStart = Uri.parse(
  'https://github.com/Link2theWorld/mintyx#quick-start',
);

final _quickStartZh = Uri.parse(
  'https://github.com/Link2theWorld/mintyx/blob/main/README.zh-CN.md'
  '#%E5%BC%80%E5%A7%8B%E7%94%A8',
);

/// Where Mintyx's README starts a newcomer off: downloading the deployer.
Uri mintyxQuickStart(String localeName) =>
    localeName.split('_').first == 'zh' ? _quickStartZh : _quickStart;

@visibleForTesting
Future<bool> Function(Uri uri) launchMintyxGuide = launchUrl;

void openMintyxQuickStart(String localeName) {
  unawaited(launchMintyxGuide(mintyxQuickStart(localeName)));
}
