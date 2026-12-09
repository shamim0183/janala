/// Local Wi-Fi Hub: lets an Android phone/tablet/TV (or Windows PC) running Janala Next
/// share its BDIX movie catalog & Live TV with iPhones, iPads, or any browser on the same Wi-Fi.
library;

export 'wifi_hub_io.dart' if (dart.library.js_interop) 'wifi_hub_web.dart';
