import 'avatar_picker_mobile.dart'
    if (dart.library.html) 'avatar_picker_web.dart'
    as picker_impl;
import 'avatar_picker_types.dart';

export 'avatar_picker_types.dart';

Future<PickedAvatarFile?> pickAvatarFile() => picker_impl.pickAvatarFile();
