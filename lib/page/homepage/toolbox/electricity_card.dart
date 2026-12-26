// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0
//
// 昆仑版主页小格子：电费。

import 'package:material_ui/material_ui.dart';
import 'package:watermeter/page/ecard/electricity_page.dart';
import 'package:watermeter/page/homepage/small_function_card.dart';
import 'package:watermeter/page/public_widget/context_extension.dart';

class ElectricityCard extends StatelessWidget {
  const ElectricityCard({super.key});

  @override
  Widget build(BuildContext context) {
    return SmallFunctionCard(
      onPressed: () => context.push(const ElectricityPage()),
      icon: Icons.bolt_rounded,
      name: '电费',
    );
  }
}
