import 'dart:io';

import 'package:treeperks/TPTool/TPQuizQuestionBank.dart';

void main(List<String> args) {
  if (args.length != 1) {
    stderr.writeln('Usage: dart run tool/encrypt_quiz_bank.dart <quiz JSON>');
    exitCode = 64;
    return;
  }
  final source = File(args.single).readAsStringSync();
  final encrypted = TPQuizQuestionBank.encode(source);
  File(TPQuizQuestionBank.asset).writeAsBytesSync(encrypted);
}
