/// Big saved data (titles per server, posters) lives in files on the phone; small settings in
/// SharedPreferences. The web preview build keeps everything in the browser instead.
library;

export 'store_io.dart' if (dart.library.js_interop) 'store_web.dart';
