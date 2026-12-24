import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart';

ImageProvider? avatarFileImage(String path) => FileImage(File(path));

Future<void> writeAvatarBytes(String path, Uint8List bytes) async {
  await File(path).writeAsBytes(bytes);
}
