import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

// Copy of the logic to test it in isolation
Future<Directory> libraryDirectory({String? homeOverride}) async {
  final home = homeOverride ?? Platform.environment['HOME'] ?? '';
  return Directory('$home/Movies/LearnerVideoPlayer');
}

Future<void> migrateIfNeeded(Directory oldDir, Directory newDir) async {
  if (!oldDir.existsSync()) return;
  if (newDir.existsSync() && newDir.listSync().isNotEmpty) return;
  await newDir.create(recursive: true);
  await for (final entity in oldDir.list()) {
    if (entity is File) {
      final name = entity.path.split(Platform.pathSeparator).last;
      await entity.copy('${newDir.path}${Platform.pathSeparator}$name');
    }
  }
  await oldDir.delete(recursive: true);
}

void main() {
  test('libraryDirectory returns ~/Movies/LearnerVideoPlayer', () async {
    final dir = await libraryDirectory(homeOverride: '/home/testuser');
    expect(dir.path, '/home/testuser/Movies/LearnerVideoPlayer');
  });

  test('migrateIfNeeded copies files from old to new dir', () async {
    final tmp = await Directory.systemTemp.createTemp('migration_test');
    final oldDir = Directory('${tmp.path}/old');
    final newDir = Directory('${tmp.path}/new');
    await oldDir.create();
    await File('${oldDir.path}/sentences.db').writeAsString('data');
    await File('${oldDir.path}/sentence-1.mp4').writeAsString('video');

    await migrateIfNeeded(oldDir, newDir);

    expect(File('${newDir.path}/sentences.db').existsSync(), isTrue);
    expect(File('${newDir.path}/sentence-1.mp4').existsSync(), isTrue);
    expect(oldDir.existsSync(), isFalse);
    await tmp.delete(recursive: true);
  });

  test('migrateIfNeeded skips if new dir already has content', () async {
    final tmp = await Directory.systemTemp.createTemp('migration_test2');
    final oldDir = Directory('${tmp.path}/old');
    final newDir = Directory('${tmp.path}/new');
    await oldDir.create();
    await File('${oldDir.path}/old.db').writeAsString('old');
    await newDir.create();
    await File('${newDir.path}/new.db').writeAsString('new');

    await migrateIfNeeded(oldDir, newDir);

    expect(oldDir.existsSync(), isTrue);
    await tmp.delete(recursive: true);
  });
}
