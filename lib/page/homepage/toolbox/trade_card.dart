// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0
//
// 昆仑版主页小格子：消费记录（含按水控筛出的水费）。

import 'package:material_ui/material_ui.dart';
import 'package:watermeter/page/ecard/trade_list_page.dart';
import 'package:watermeter/page/homepage/small_function_card.dart';
import 'package:watermeter/page/public_widget/context_extension.dart';

class TradeCard extends StatelessWidget {
  const TradeCard({super.key});

  @override
  Widget build(BuildContext context) {
    return SmallFunctionCard(
      onPressed: () => context.push(const TradeListPage()),
      icon: Icons.receipt_long_rounded,
      name: '消费记录',
    );
  }
}
