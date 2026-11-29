import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// System share sheet and file picker, behind an interface so screens can be
/// tested without platform dialogs.
abstract interface class FileGateway {
  /// Opens the share sheet for [file]. Returns once the sheet is closed.
  Future<void> shareFile(File file, {String? subject});

  /// Lets the user choose a file; `null` when they cancel.
  Future<File?> pickFile();
}

/// [FileGateway] using `share_plus` and `file_picker`.
class PlatformFileGateway implements FileGateway {
  /// Creates the gateway.
  const PlatformFileGateway();

  @override
  Future<void> shareFile(File file, {String? subject}) async {
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], subject: subject),
    );
  }

  @override
  Future<File?> pickFile() async {
    final picked = await FilePicker.pickFile();
    if (picked == null) return null;
    final path = picked.path;
    if (path != null) return File(path);
    // Content URIs (Android) have no path: copy into the app's temp folder.
    final dir = await getTemporaryDirectory();
    final copy = File(p.join(dir.path, 'picked-${picked.name}'));
    await copy.writeAsBytes(await picked.readAsBytes(), flush: true);
    return copy;
  }
}

/// The platform file dialogs. Overridden with a fake in tests.
final fileGatewayProvider = Provider<FileGateway>(
  (ref) => const PlatformFileGateway(),
);
