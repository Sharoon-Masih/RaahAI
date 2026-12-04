// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:async';
import 'dart:html' as html;
import 'dart:typed_data';

import 'bulk_file_picker.dart';

bool get supportsNativePicker => true;

Future<PickedBulkFile?> pickSpreadsheetFile() async {
  final input = html.FileUploadInputElement()..accept = '.csv,.xlsx';
  final completer = Completer<PickedBulkFile?>();

  input.onChange.first.then((_) {
    final files = input.files;
    if (files == null || files.isEmpty) {
      if (!completer.isCompleted) completer.complete(null);
      return;
    }
    final file = files.first;
    final reader = html.FileReader();
    reader.onError.first.then((_) {
      if (!completer.isCompleted) completer.complete(null);
    });
    reader.onLoadEnd.first.then((_) {
      final result = reader.result;
      Uint8List bytes;
      if (result is Uint8List) {
        bytes = result;
      } else if (result is ByteBuffer) {
        bytes = result.asUint8List();
      } else {
        bytes = Uint8List(0);
      }
      if (!completer.isCompleted) {
        completer.complete(PickedBulkFile(filename: file.name, bytes: bytes));
      }
    });
    reader.readAsArrayBuffer(file);
  });

  input.click();
  return completer.future;
}

Future<PickedBulkFile> readSpreadsheetFromPath(String path) {
  throw UnsupportedError('Direct local file paths are not supported on Web.');
}
