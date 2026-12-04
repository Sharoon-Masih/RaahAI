import 'dart:typed_data';

import 'bulk_file_picker_stub.dart'
    if (dart.library.html) 'bulk_file_picker_web.dart'
    if (dart.library.io) 'bulk_file_picker_io.dart' as impl;

/// Selected spreadsheet file payload for `POST /reception/bulk-upload`.
class PickedBulkFile {
  const PickedBulkFile({
    required this.filename,
    required this.bytes,
  });

  final String filename;
  final Uint8List bytes;
}

/// Whether the current platform supports native browser file-chooser picking.
bool get supportsNativeSpreadsheetPicker => impl.supportsNativePicker;

/// Opens a browser file picker on Web (`.csv`, `.xlsx`), or returns `null` on non-web targets.
Future<PickedBulkFile?> pickSpreadsheetFile() => impl.pickSpreadsheetFile();

/// Reads a local spreadsheet file path on IO platforms (throws on web/missing file).
Future<PickedBulkFile> readSpreadsheetFromPath(String path) =>
    impl.readSpreadsheetFromPath(path);
