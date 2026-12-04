import 'dart:io';

import 'bulk_file_picker.dart';

bool get supportsNativePicker => false;

Future<PickedBulkFile?> pickSpreadsheetFile() async => null;

Future<PickedBulkFile> readSpreadsheetFromPath(String path) async {
  final file = File(path.trim());
  if (!await file.exists()) {
    throw FileSystemException('File not found', path.trim());
  }
  final bytes = await file.readAsBytes();
  final segments = file.uri.pathSegments;
  final filename = segments.isNotEmpty && segments.last.isNotEmpty
      ? segments.last
      : 'bulk_import.csv';
  return PickedBulkFile(filename: filename, bytes: bytes);
}
