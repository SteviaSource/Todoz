import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todoz/models/todo.dart';
import 'package:todoz/screens/home_screen.dart';
import 'package:todoz/services/vault_repository.dart';
import 'package:todoz/theme/app_theme.dart';

void main() {
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('listodo-home-');
  });

  tearDown(() async {
    if (tmp.existsSync()) await tmp.delete(recursive: true);
  });
}
