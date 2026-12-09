/// Web stub: browsers cannot bind local HTTP servers.
library;

import 'package:flutter/foundation.dart';

class WifiHub {
  static bool get supported => false;
  static final running = ValueNotifier<bool>(false);
  static final url = ValueNotifier<String>('');
  static final clients = ValueNotifier<int>(0);
  static final error = ValueNotifier<String>('');

  static Future<bool> start({int port = 8765}) async => false;
  static Future<void> stop() async {}
}
