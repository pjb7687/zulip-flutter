import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

/// Images and files on the system clipboard, for pasting into a message:
/// Flutter's own paste takes text only.  The platform says when the
/// clipboard changes (MainActivity.kt, AppDelegate.swift).
class ClipboardFiles extends ChangeNotifier {
  ClipboardFiles._() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'clipChanged') await refresh();
    });
    refresh();
  }

  static final instance = ClipboardFiles._();

  static const _channel = MethodChannel('zulip/clipboard');

  /// Whether the clipboard holds an image or a file rather than text.
  bool get hasFile => _hasFile;
  bool _hasFile = false;

  Future<void> refresh() async {
    bool has;
    try {
      has = await _channel.invokeMethod<bool>('hasFile') ?? false;
    } on Object {
      has = false;
    }
    if (has != _hasFile) {
      _hasFile = has;
      notifyListeners();
    }
  }

  /// The file on the clipboard, or null when there is none.
  Future<XFile?> read() async {
    final result = await _channel.invokeMapMethod<String, Object?>('readFile');
    final bytes = result?['bytes'];
    if (bytes is! Uint8List) return null;
    final mime = result?['mime'] as String?;
    var name = (result?['name'] as String?) ?? '';
    if (name.isEmpty) name = pastedName(mime);
    // On Android and iOS an XFile's name comes from its path (`name` is
    // ignored there), and a file without one never reaches the server.
    return XFile.fromData(bytes, path: name, name: name, mimeType: mime, length: bytes.length);
  }
}

/// A name for pasted content that came without one, like Zulip's
/// desktop app gives a pasted screenshot: by the time, with the type's
/// extension.
String pastedName(String? mime, [DateTime? now]) {
  final ext = switch (mime) {
    'image/jpeg' => 'jpg',
    'image/svg+xml' => 'svg',
    final String m when m.startsWith('image/') || m.startsWith('video/') || m.startsWith('audio/') =>
      m.substring(m.indexOf('/') + 1),
    'application/pdf' => 'pdf',
    _ => 'bin',
  };
  final stamp = DateFormat('yyyyMMdd-HHmmss').format(now ?? DateTime.now());
  return 'pasted-$stamp.$ext';
}
