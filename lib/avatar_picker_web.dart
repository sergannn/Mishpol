import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:typed_data';

import 'avatar_picker_types.dart';

Future<PickedAvatarFile?> pickAvatarFile() async {
  html.window.console.log('avatar:web picker opened');

  final input = html.FileUploadInputElement()
    ..accept = 'image/*'
    ..multiple = false
    ..style.display = 'none';
  html.document.body?.append(input);
  input.click();

  final completer = Completer<PickedAvatarFile?>();
  late final StreamSubscription<html.Event> changeSub;
  late final StreamSubscription<html.Event> errorSub;

  void cleanup() {
    changeSub.cancel();
    errorSub.cancel();
    input.remove();
  }

  errorSub = input.onError.listen((_) {
    html.window.console.error('avatar:web picker input error');
    cleanup();
    if (!completer.isCompleted) {
      completer.completeError(Exception('Не удалось открыть выбор файла'));
    }
  });

  changeSub = input.onChange.listen((_) {
    final file = input.files?.isNotEmpty == true ? input.files!.first : null;
    if (file == null) {
      html.window.console.log('avatar:web picker cancelled');
      cleanup();
      if (!completer.isCompleted) {
        completer.complete(null);
      }
      return;
    }

    html.window.console.log(
      'avatar:web file selected: ${file.name} (${file.size} bytes)',
    );

    final reader = html.FileReader();

    reader.onLoad.first.then((_) {
      final result = reader.result;
      if (result is! String || !result.startsWith('data:')) {
        html.window.console.error(
          'avatar:web file reader returned no data url',
        );
        cleanup();
        if (!completer.isCompleted) {
          completer.complete(null);
        }
        return;
      }

      final commaIndex = result.indexOf(',');
      if (commaIndex == -1) {
        html.window.console.error('avatar:web data url missing payload');
        cleanup();
        if (!completer.isCompleted) {
          completer.complete(null);
        }
        return;
      }

      final payload = result.substring(commaIndex + 1);
      final bytes = base64Decode(payload);
      html.window.console.log('avatar:web file bytes ready');
      cleanup();
      if (!completer.isCompleted) {
        completer.complete(PickedAvatarFile(name: file.name, bytes: bytes));
      }
    });

    reader.onError.first.then((_) {
      html.window.console.error('avatar:web file reader error');
      cleanup();
      if (!completer.isCompleted) {
        completer.completeError(Exception('Не удалось прочитать файл'));
      }
    });

    reader.readAsDataUrl(file);
  });

  return completer.future;
}
