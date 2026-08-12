import 'download_helper_stub.dart'
    if (dart.library.html) 'download_helper_web.dart';

Future<void> downloadBytes({
  required String filename,
  required List<int> bytes,
  required String mimeType,
}) {
  return saveBytes(filename: filename, bytes: bytes, mimeType: mimeType);
}
