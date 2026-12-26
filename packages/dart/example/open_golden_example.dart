import 'dart:io';
import 'package:open_golden/open_golden.dart';

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('Usage: dart run example/open_golden_example.dart <png>');
    exitCode = 64;
    return;
  }

  final file = File(args.first);
  final existing = OpenGolden.readFileSync(file);
  if (existing == null) {
    stdout.writeln('No OpenGolden metadata found in ${file.path}.');
  } else {
    stdout.writeln('Scene type: ${existing.sceneType.value}');
    stdout.writeln('Schema version: ${existing.schemaVersion}');
    if (existing.name != null) {
      stdout.writeln('Name: ${existing.name}');
    }
  }
}
