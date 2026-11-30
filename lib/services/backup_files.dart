import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../domain/app_backup.dart';

/// Only authenticated encrypted bytes pass to Android's document chooser.
class BackupFiles {
  static const _channel = MethodChannel('internship/backup_crypto');
  static const maxFileBytes = AppBackup.maxBytes + 54;

  Future<bool> save(AppBackup backup, String password) async {
    final plaintext = await compute(_encode, backup);
    late final Uint8List encrypted;
    try {
      encrypted = (await _channel.invokeMethod<Uint8List>('encrypt', {
        'bytes': plaintext,
        'password': password,
      }))!;
    } finally {
      plaintext.fillRange(0, plaintext.length, 0);
    }
    final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(
      RegExp(r'[:.]'),
      '-',
    );
    try {
      return await _channel.invokeMethod<bool>('save', {
            'filename': 'internship-backup-$stamp.idrbackup',
            'bytes': encrypted,
          }) ??
          false;
    } on PlatformException {
      throw const FormatException(
        'The backup could not be saved and verified. Choose a writable location and retry.',
      );
    }
  }

  Future<Uint8List?> choose() async {
    Uint8List? bytes;
    try {
      bytes = await _channel.invokeMethod<Uint8List>('choose');
    } on PlatformException {
      throw const FormatException(
        'The backup could not be read. Choose an accessible .idrbackup file smaller than 24 MB.',
      );
    }
    if (bytes == null) return null;
    if (bytes.length < 55 ||
        bytes.length > maxFileBytes ||
        !listEquals(bytes.take(9).toList(), 'IDRBACKUP'.codeUnits)) {
      throw const FormatException(
        'Choose an Internship Deployment .idrbackup file.',
      );
    }
    return bytes;
  }

  Future<AppBackup> open(Uint8List encrypted, String password) async {
    Uint8List? plaintext;
    try {
      plaintext = await _channel.invokeMethod<Uint8List>('decrypt', {
        'bytes': encrypted,
        'password': password,
      });
      if (plaintext == null) {
        throw const FormatException('The backup could not be opened.');
      }
      return await compute(AppBackup.decode, plaintext);
    } on PlatformException {
      throw const FormatException(
        'Incorrect password, or the backup is damaged or unsupported.',
      );
    } finally {
      plaintext?.fillRange(0, plaintext.length, 0);
    }
  }
}

Uint8List _encode(AppBackup backup) => backup.encode();
