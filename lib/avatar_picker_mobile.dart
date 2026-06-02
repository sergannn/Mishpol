import 'package:image_picker/image_picker.dart';

import 'avatar_picker_types.dart';

Future<PickedAvatarFile?> pickAvatarFile() async {
  final picker = ImagePicker();
  final image = await picker.pickImage(
    source: ImageSource.gallery,
    maxWidth: 1600,
    maxHeight: 1600,
    imageQuality: 88,
  );

  if (image == null) {
    return null;
  }

  return PickedAvatarFile(name: image.name, bytes: await image.readAsBytes());
}
