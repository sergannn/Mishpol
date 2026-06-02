import 'dart:typed_data';

class PickedAvatarFile {
  const PickedAvatarFile({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}
