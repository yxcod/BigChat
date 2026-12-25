import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Clear the editor from the route's focus history before pushing a sheet.
/// Unfocusing the whole route can restore its last focused child on pop.
void dismissChatKeyboard(BuildContext context, FocusNode editor) {
  final focused = editor.hasFocus;
  editor.unfocus();
  // iOS can still be presenting its candidate panel during a focus change.
  // Hide it immediately, never on a timer that can close a subsequent edit.
  if (defaultTargetPlatform == TargetPlatform.iOS &&
      (focused || View.of(context).viewInsets.bottom > 0)) {
    unawaited(SystemChannels.textInput.invokeMethod<void>('TextInput.hide'));
  }
}
