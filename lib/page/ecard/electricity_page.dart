// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0
//
// 电费页（昆仑）：一卡通 /server/utilities/account
// 选好房间后显示「校园卡余额」与「剩余电量」；水费直接从校园卡余额扣。

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:watermeter/page/ecard/room_select_page.dart';
import 'package:watermeter/page/ecard/trade_list_page.dart';
import 'package:watermeter/page/public_widget/context_extension.dart';
import 'package:watermeter/page/public_widget/public_widget.dart';
import 'package:watermeter/repository/klkju/ecard_api.dart';
import 'package:watermeter/repository/logger.dart';

class ElectricityPage extends StatefulWidget {
  const ElectricityPage({super.key});

  @override
  State<ElectricityPage> createState() => _ElectricityPageState();
}

class _ElectricityPageState extends State<ElectricityPage> {
  final EcardApi _api = EcardApi();

  bool _loading = true;
  Object? _error;
  StackTrace? _stackTrace;
  EcardRoomSelection? _selection;
  EcardAccount? _account;

  @override
  void initState() {
    super.initState();
    _selection = EcardRoomSelection.fromPref();
    if (_selection != null) {
      unawaited(_loadAccount());
    } else {
      _loading = false;
    }
  }

  Future<void> _loadAccount() async {
    final selection = _selection;
    if (selection == null) return;
    setState(() {
      _loading = true;
      _error = null;
      _stackTrace = null;
    });
    try {
      final account = await _api.account(
        area: selection.areaId,
        building: selection.buildingId,
        room: selection.roomId,
      );
      if (!mounted) return;
      setState(() {
        _account = account;
        _loading = false;
      });
    } catch (e, s) {
      log.handle(e, s, '[ElectricityPage][_loadAccount]');
      if (!mounted) return;
      setState(() {
        _error = e;
        _stackTrace = s;
        _loading = false;
      });
    }
  }

  Future<void> _chooseRoom() async {
    final result = await context.push<EcardRoomSelection>(
      const RoomSelectPage(),
    );
    if (result == null || !mounted) return;
    await result.save();
    setState(() {
      _selection = result;
      _account = null;
    });
    await _loadAccount();
  }

  Widget _metricCard(BuildContext context, String label, String value, String unit) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
        child: Column(
          children: [
            Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  value,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 4),
                Text(unit, style: theme.textTheme.bodySmall),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final theme = Theme.of(context);
    final selection = _selection;
    if (selection == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.home_work_outlined,
                size: 64,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text('还没有选择房间', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(
                '选择你所在公寓的房间，查看校园卡余额与剩余电量',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _chooseRoom,
                icon: const Icon(Icons.search),
                label: const Text('选择房间'),
              ),
            ],
          ),
        ),
      );
    }
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return ReloadWidget(
        errorStatus: _error,
        stackTrace: _stackTrace,
        function: () => unawaited(_loadAccount()),
      );
    }
    final account = _account;
    if (account == null) {
      return const Center(child: Text('暂无电费数据'));
    }
    return ListView(
      padding: EdgeInsets.fromLTRB(
        12,
        12,
        12,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(Icons.meeting_room_outlined),
            title: Text(selection.displayName),
            subtitle: Text(
              [
                if (account.userName.isNotEmpty) account.userName,
                if (account.statusName.isNotEmpty) '状态：${account.statusName}',
              ].join(' · '),
            ),
            trailing: TextButton(
              onPressed: _chooseRoom,
              child: const Text('更换'),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _metricCard(
                context,
                '校园卡余额',
                account.yktBalance,
                '元',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _metricCard(
                context,
                '剩余电量',
                account.remainingKwh,
                '度',
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          '水费（淋浴/热水）直接从校园卡余额扣，明细可在「消费记录」里筛出。',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => context.push(const TradeListPage()),
          icon: const Icon(Icons.receipt_long_outlined),
          label: const Text('查看消费记录'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasRoom = _selection != null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('电费'),
        actions: [
          if (hasRoom)
            IconButton(
              icon: const Icon(Icons.replay_outlined),
              tooltip: '刷新',
              onPressed: _loading ? null : () => unawaited(_loadAccount()),
            ),
        ],
      ),
      body: _buildBody(context),
    );
  }
}
