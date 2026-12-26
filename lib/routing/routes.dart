// Copyright 2023-2025 BenderBlog Rodriguez and contributors
// Copyright 2025 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0

import 'package:material_ui/material_ui.dart';
import 'package:watermeter/page/classtable/classtable.dart';
import 'package:watermeter/page/setting/about_page/about_page.dart';

class Routes {
  Routes._();

  // Route name constants
  static const classTable = '/class-table';
  static const about = '/about';

  static Widget _resolve(String name, Object? arguments) {
    return switch (name) {
      classTable => const ClasstableWindow(),
      about => const AboutPage(),
      _ => const SizedBox.shrink(),
    };
  }

  /// Build a [MaterialPageRoute] from a registered route name.
  static Route<T> resolveRoute<T extends Object?>(
    String name, {
    Object? arguments,
  }) {
    return MaterialPageRoute<T>(
      settings: RouteSettings(name: name, arguments: arguments),
      builder: (_) => _resolve(name, arguments),
    );
  }
}
