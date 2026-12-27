import 'package:flutter/foundation.dart';

class CommunityApps {
  CommunityApps._();

  static bool get canScan => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
}
