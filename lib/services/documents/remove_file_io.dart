import 'dart:io';

/// Deletes the copy of a picture that the camera leaves behind.
Future<void> removeFile(String path) async {
  try {
    await File(path).delete();
  } on FileSystemException {
    // Gone already
  }
}
