import 'dart:io';

import 'package:path_provider/path_provider.dart';

Future<void> deleteWindowsLegacySecureFile() async {
  final directory = await getApplicationSupportDirectory();
  final file = File(
    '${directory.path}${Platform.pathSeparator}flutter_secure_storage.dat',
  );
  if (await file.exists()) {
    await file.delete();
  }
}
