import 'bulk_file_picker.dart';

bool get supportsNativePicker => false;

Future<PickedBulkFile?> pickSpreadsheetFile() async => null;

Future<PickedBulkFile> readSpreadsheetFromPath(String path) {
  throw UnsupportedError('Reading local file paths is not supported here.');
}
