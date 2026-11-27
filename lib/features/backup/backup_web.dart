import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

bool get backupAvailable => web.window.isSecureContext;
const scheduledBackupAvailable = false;
Future<({int days, int? lastSavedMs, bool failed})?>
scheduledBackupStatus() async => null;
Future<bool> scheduleBackup(int days, String password) async => false;
Future<void> stopScheduledBackup() async {}
bool get backupLocationAvailable =>
    backupAvailable && web.window.has('showSaveFilePicker');

const _format = 'remember-you-personal-backup-1';
const _maxFileBytes = 32 * 1024 * 1024;
const _fileName = 'remember-you.rybackup';
final _subtle = web.window.crypto.subtle;

@JS('window.showSaveFilePicker')
external JSPromise<web.FileSystemFileHandle> _showSaveFilePicker(
  JSObject options,
);

@JS('Promise.reject')
external JSPromise<JSAny?> _rejectPromise(JSAny? reason);

Future<web.CryptoKey> _key(String password, Uint8List salt) async {
  final material = await _subtle
      .importKey(
        'raw',
        Uint8List.fromList(utf8.encode(password)).toJS,
        'PBKDF2'.toJS,
        false,
        ['deriveKey'.toJS].toJS,
      )
      .toDart;
  return (await _subtle
          .deriveKey(
            {
              'name': 'PBKDF2',
              'salt': salt.toJS,
              'iterations': 600000,
              'hash': 'SHA-256',
            }.jsify()!,
            material,
            {'name': 'AES-GCM', 'length': 256}.jsify()!,
            false,
            ['encrypt'.toJS, 'decrypt'.toJS].toJS,
          )
          .toDart)
      as web.CryptoKey;
}

Uint8List _random(int length) =>
    (web.window.crypto.getRandomValues(Uint8List(length).toJS) as JSUint8Array)
        .toDart;

JSAny _parameters(Uint8List nonce) => {
  'name': 'AES-GCM',
  'iv': nonce.toJS,
  'additionalData': Uint8List.fromList(utf8.encode(_format)).toJS,
}.jsify()!;

Future<String> encryptBackup(String data, String password) async {
  final salt = _random(16);
  final nonce = _random(12);
  final key = await _key(password, salt);
  final encrypted =
      (await _subtle
              .encrypt(
                _parameters(nonce),
                key,
                Uint8List.fromList(utf8.encode(data)).toJS,
              )
              .toDart)
          as JSArrayBuffer;
  final contents = jsonEncode({
    'format': _format,
    'salt': base64Encode(salt),
    'nonce': base64Encode(nonce),
    'data': base64Encode(encrypted.toDart.asUint8List()),
  });
  if (contents.length > _maxFileBytes) {
    throw const FormatException('The backup exceeds 32 MB.');
  }
  return contents;
}

Future<bool> downloadBackup(String contents) async {
  final file = web.Blob(
    [contents.toJS].toJS,
    web.BlobPropertyBag(type: 'application/octet-stream'),
  );
  final url = web.URL.createObjectURL(file);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = _fileName;
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  Timer(const Duration(seconds: 30), () => web.URL.revokeObjectURL(url));
  return true;
}

Future<bool> saveBackupToLocation(String contents) async {
  final options =
      {
            'suggestedName': _fileName,
            'types': [
              {
                'description': 'Remember You backup',
                'accept': {
                  'application/octet-stream': ['.rybackup'],
                },
              },
            ],
            'excludeAcceptAllOption': true,
          }.jsify()!
          as JSObject;
  final picker = _showSaveFilePicker(options);
  // Identify cancellation while the rejection is still a JavaScript value.
  final handle = await picker
      .callMethod<JSPromise<web.FileSystemFileHandle?>>(
        'catch'.toJS,
        ((JSAny? reason) {
          if (reason.isA<web.DOMException>() &&
              (reason as web.DOMException).name == 'AbortError') {
            return null;
          }
          return _rejectPromise(reason);
        }).toJS,
      )
      .toDart;
  if (handle == null) return false;
  final stream = await handle.createWritable().toDart;
  try {
    await stream.write(contents.toJS).toDart;
    await stream.close().toDart;
  } catch (_) {
    try {
      await stream.abort().toDart;
    } catch (_) {
      // Keep the original failure if the stream already closed or errored.
    }
    rethrow;
  }
  return true;
}

Future<String?> chooseBackup() async {
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = '.rybackup';
  input.style.display = 'none';
  final picked = Completer<web.File?>();
  input.addEventListener(
    'change',
    ((web.Event _) {
      picked.complete(input.files?.item(0));
    }).toJS,
    web.AddEventListenerOptions(once: true),
  );
  input.addEventListener(
    'cancel',
    ((web.Event _) {
      picked.complete(null);
    }).toJS,
    web.AddEventListenerOptions(once: true),
  );
  web.document.body!.append(input);
  try {
    input.click();
    final file = await picked.future;
    if (file == null) return null;
    if (file.size > _maxFileBytes) {
      throw const FormatException('The backup exceeds 32 MB.');
    }
    return (await file.text().toDart).toDart;
  } finally {
    input.remove();
  }
}

Future<String> openBackup(String file, String password) async {
  final decoded = jsonDecode(file);
  if (decoded case {
    'format': _format,
    'salt': final String saltText,
    'nonce': final String nonceText,
    'data': final String data,
  }) {
    final salt = base64Decode(saltText);
    final nonce = base64Decode(nonceText);
    final encrypted = base64Decode(data);
    if (salt.length != 16 || nonce.length != 12 || encrypted.length < 16) {
      throw const FormatException('Invalid backup file.');
    }
    final key = await _key(password, salt);
    final result =
        (await _subtle.decrypt(_parameters(nonce), key, encrypted.toJS).toDart)
            as JSArrayBuffer;
    return utf8.decode(result.toDart.asUint8List());
  }
  throw const FormatException('This file is not a Remember You backup.');
}
