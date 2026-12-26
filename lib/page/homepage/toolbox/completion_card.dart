// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0
//
// 昆仑版主页小格子：计划完成情况。

import 'package:material_ui/material_ui.dart';
import 'package:watermeter/page/homepage/small_function_card.dart';
import 'package:watermeter/page/public_widget/context_extension.dart';
import 'package:watermeter/page/plan/completion_page.dart';

class CompletionCard extends StatelessWidget {
  const CompletionCard({super.key});

  @override
  Widget build(BuildContext context) {
    return SmallFunctionCard(
      onPressed: () => context.push(const CompletionPage()),
      icon: Icons.task_alt_rounded,
      name: '完成情况',
    );
  }
}
