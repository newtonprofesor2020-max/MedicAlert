Future<void> saveBytes({
  required String filename,
  required List<int> bytes,
  required String mimeType,
}) async {
  throw UnsupportedError(
    'La descarga automática de archivos está implementada para Flutter Web. '
    'Para Android/iOS se debe guardar el archivo con un plugin como file_saver o path_provider.',
  );
}
