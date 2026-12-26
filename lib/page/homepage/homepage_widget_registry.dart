// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0
//
// KLYou主页（校园信息查询）卡片注册表：
// 只保留昆仑有数据的入口：成绩查询、学期列表、培养方案、计划完成情况、电费、消费记录。

import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:watermeter/page/homepage/toolbox/completion_card.dart';
import 'package:watermeter/page/homepage/toolbox/electricity_card.dart';
import 'package:watermeter/page/homepage/toolbox/plan_card.dart';
import 'package:watermeter/page/homepage/toolbox/score_card.dart';
import 'package:watermeter/page/homepage/toolbox/semester_card.dart';
import 'package:watermeter/page/homepage/toolbox/trade_card.dart';
import 'package:watermeter/generated/translations.g.dart';
import 'package:watermeter/repository/preference.dart' as prefs;

typedef HomepageWidgetBuilder =
    Widget Function(BuildContext context, bool editMode);

class HomepageWidgetEntry {
  final String id;
  final String Function(BuildContext) titleBuilder;
  final HomepageWidgetBuilder builder;
  final bool Function()? visible;
  final int gridSpan;

  const HomepageWidgetEntry({
    required this.id,
    required this.titleBuilder,
    required this.builder,
    required this.gridSpan,
    this.visible,
  });
}

const defaultAllOrder = [
  'score',
  'semester',
  'plan',
  'completion',
  'electricity',
  'trade',
];

final homepageRegistry = <HomepageWidgetEntry>[
  HomepageWidgetEntry(
    id: 'score',
    titleBuilder: (ctx) => ctx.t.homepage.toolbox.score,
    gridSpan: 1,
    builder: (_, _) => const ScoreCard(),
  ),
  HomepageWidgetEntry(
    id: 'semester',
    titleBuilder: (_) => '学期列表',
    gridSpan: 1,
    builder: (_, _) => const SemesterCard(),
  ),
  HomepageWidgetEntry(
    id: 'plan',
    titleBuilder: (_) => '培养方案',
    gridSpan: 1,
    builder: (_, _) => const PlanCard(),
  ),
  HomepageWidgetEntry(
    id: 'completion',
    titleBuilder: (_) => '完成情况',
    gridSpan: 1,
    builder: (_, _) => const CompletionCard(),
  ),
  HomepageWidgetEntry(
    id: 'electricity',
    titleBuilder: (_) => '电费',
    gridSpan: 1,
    builder: (_, _) => const ElectricityCard(),
  ),
  HomepageWidgetEntry(
    id: 'trade',
    titleBuilder: (_) => '消费记录',
    gridSpan: 1,
    builder: (_, _) => const TradeCard(),
  ),
];

// ---- 顺序读写 ----

List<String> _readOrder(prefs.Preference prefKey) {
  final raw = prefs.getString(prefKey);
  if (raw.isEmpty) return [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is List) return decoded.cast<String>();
  } catch (_) {}
  return [];
}

List<HomepageWidgetEntry> getOrderedEntries() {
  List<String> saved = _readOrder(prefs.Preference.homepageAllOrder);
  if (saved.isEmpty) {
    final info = _readOrder(prefs.Preference.homepageInfoOrder);
    final small = _readOrder(prefs.Preference.homepageSmallOrder);
    saved = [...info, ...small];
  }
  if (saved.isEmpty) saved = defaultAllOrder;

  final map = {for (var e in homepageRegistry) e.id: e};
  final ordered = <HomepageWidgetEntry>[];
  for (final id in saved) {
    if (map.containsKey(id)) ordered.add(map.remove(id)!);
  }
  ordered.addAll(map.values);

  return ordered.where((e) => e.visible?.call() ?? true).toList();
}

Future<void> saveOrder(List<String> ids) async {
  await prefs.setString(prefs.Preference.homepageAllOrder, jsonEncode(ids));
}

// ---- 隐藏读写 ----

List<String> _readHiddenIds() {
  final raw = prefs.getString(prefs.Preference.homepageHiddenIds);
  if (raw.isEmpty) return [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is List) return decoded.cast<String>();
  } catch (_) {}
  return [];
}

Future<void> _saveHiddenIds(List<String> ids) async {
  await prefs.setString(prefs.Preference.homepageHiddenIds, jsonEncode(ids));
}

List<HomepageWidgetEntry> getHiddenEntries() {
  final hidden = _readHiddenIds();
  final map = {for (var e in homepageRegistry) e.id: e};
  return hidden
      .where((id) => map.containsKey(id))
      .map((id) => map[id]!)
      .toList();
}

List<HomepageWidgetEntry> filterHidden(List<HomepageWidgetEntry> entries) {
  final hidden = _readHiddenIds().toSet();
  return entries.where((e) => !hidden.contains(e.id)).toList();
}

Future<void> hideEntry(String id) async {
  final hidden = _readHiddenIds();
  if (!hidden.contains(id)) {
    hidden.add(id);
    await _saveHiddenIds(hidden);
  }
}

Future<void> unhideEntry(String id) async {
  final hidden = _readHiddenIds();
  if (hidden.remove(id)) {
    await _saveHiddenIds(hidden);
  }
}

Future<void> clearHidden() async {
  await prefs.remove(prefs.Preference.homepageHiddenIds);
}

/// 重置为默认顺序并清除隐藏。
Future<void> resetAll() async {
  await prefs.remove(prefs.Preference.homepageAllOrder);
  await prefs.remove(prefs.Preference.homepageInfoOrder);
  await prefs.remove(prefs.Preference.homepageSmallOrder);
  await clearHidden();
}
