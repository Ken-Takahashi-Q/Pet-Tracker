import 'dart:io';
import 'dart:typed_data';

Future<String?> saveCardPng(Uint8List bytes, String fileName) async {
  Directory targetDir = Directory.systemTemp;
  if (Platform.isAndroid) {
    final downloadDir = Directory('/storage/emulated/0/Download');
    if (await downloadDir.exists()) {
      targetDir = downloadDir;
    }
  } else if (Platform.isMacOS || Platform.isLinux || Platform.isWindows) {
    final home =
        Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    if (home != null && home.isNotEmpty) {
      final downloads = Directory('$home${Platform.pathSeparator}Downloads');
      if (await downloads.exists()) {
        targetDir = downloads;
      }
    }
  }
  final file = File('${targetDir.path}${Platform.pathSeparator}$fileName');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}
