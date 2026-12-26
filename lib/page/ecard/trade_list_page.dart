// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0
//
// 消费记录页（昆仑）：一卡通 /server/user/tradeList
// 支持 消费 / 充值 / 补助 三类切换、按日期范围查询、只看水控（水费）消费、翻页加载更多。

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:watermeter/page/public_widget/public_widget.dart';
import 'package:watermeter/repository/klkju/ecard_api.dart';
import 'package:watermeter/repository/logger.dart';

class TradeListPage extends StatefulWidget {
  const TradeListPage({super.key});

  @override
  State<TradeListPage> createState() => _TradeListPageState();
}

class _TradeListPageState extends State<TradeListPage> {
  static const int _pageSize = 20;

  final EcardApi _api = EcardApi();

  int _tradeType = 1;
  bool _onlyWater = false;
  late DateTimeRange _range;

  final List<EcardTrade> _items = [];
  int _pageNo = 1;
  bool _hasMore = true;
  bool _loading = true;
  bool _loadingMore = false;
  Object? _error;
  StackTrace? _stackTrace;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _range = DateTimeRange(
      start: DateTime(now.year, now.month, now.day).subtract(
        const Duration(days: 89),
      ),
      end: now,
    );
    unawaited(_load());
  }

  static String _fmtDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _stackTrace = null;
      _pageNo = 1;
      _hasMore = true;
      _items.clear();
    });
    try {
      final list = await _api.tradeList(
        fromDate: _fmtDate(_range.start),
        toDate: _fmtDate(_range.end),
        tradeType: _tradeType,
        pageNo: 1,
        pageSize: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _items.addAll(list);
        _hasMore = list.length >= _pageSize;
        _loading = false;
      });
    } catch (e, s) {
      log.handle(e, s, '[TradeListPage][_load]');
      if (!mounted) return;
      setState(() {
        _error = e;
        _stackTrace = s;
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final list = await _api.tradeList(
        fromDate: _fmtDate(_range.start),
        toDate: _fmtDate(_range.end),
        tradeType: _tradeType,
        pageNo: _pageNo + 1,
        pageSize: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _pageNo += 1;
        _items.addAll(list);
        _hasMore = list.length >= _pageSize;
        _loadingMore = false;
      });
    } catch (e, s) {
      log.handle(e, s, '[TradeListPage][_loadMore]');
      if (!mounted) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('加载更多失败：$e')),
      );
    }
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      initialDateRange: _range,
      firstDate: DateTime(2024, 1, 1),
      lastDate: now,
      helpText: '选择日期范围',
      saveText: '确定',
    );
    if (picked == null || !mounted) return;
    setState(() => _range = picked);
    await _load();
  }

  void _changeType(int type) {
    if (_tradeType == type) return;
    setState(() {
      _tradeType = type;
      if (type != 1) _onlyWater = false;
    });
    unawaited(_load());
  }

  List<EcardTrade> get _shown =>
      _onlyWater ? _items.where((e) => e.isWaterControl).toList() : _items;

  Widget _buildFilters(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 1, label: Text('消费')),
              ButtonSegment(value: 2, label: Text('充值')),
              ButtonSegment(value: 3, label: Text('补助')),
            ],
            selected: {_tradeType},
            onSelectionChanged: (set) => _changeType(set.first),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: _pickRange,
                icon: const Icon(Icons.date_range, size: 18),
                label: Text(
                  '${_fmtDate(_range.start)} ~ ${_fmtDate(_range.end)}',
                ),
              ),
              if (_tradeType == 1)
                FilterChip(
                  label: const Text('只看水费（水控）'),
                  selected: _onlyWater,
                  onSelected: (v) => setState(() => _onlyWater = v),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _tradeType == 1
                ? (_onlyWater
                      ? '水控消费 ${_shown.length} 笔 · 已加载 ${_items.length} 笔'
                      : '已加载 ${_items.length} 笔')
                : '已加载 ${_items.length} 笔',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItem(BuildContext context, EcardTrade trade) {
    final theme = Theme.of(context);
    final isWater = trade.isWaterControl;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            trade.merchantName.isEmpty
                                ? trade.summary
                                : trade.merchantName,
                            style: theme.textTheme.bodyMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isWater) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary.withValues(
                                alpha: 0.12,
                              ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '水费',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      trade.summary,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      trade.date,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${trade.amtText} 元',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('消费记录'),
        actions: [
          IconButton(
            icon: const Icon(Icons.replay_outlined),
            tooltip: '刷新',
            onPressed: _loading ? null : () => unawaited(_load()),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildFilters(context),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          Expanded(child: _buildList(context)),
        ],
      ),
    );
  }

  Widget _buildList(BuildContext context) {
    if (_loading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _items.isEmpty) {
      return ReloadWidget(
        errorStatus: _error,
        stackTrace: _stackTrace,
        function: () => unawaited(_load()),
      );
    }
    final shown = _shown;
    if (shown.isEmpty) {
      return Center(
        child: Text(
          _onlyWater ? '该时间段内没有水控消费记录' : '该时间段内没有记录',
        ),
      );
    }
    return ListView.builder(
      itemCount: shown.length + 1,
      itemBuilder: (context, index) {
        if (index == shown.length) {
          return Padding(
            padding: EdgeInsets.only(
              top: 8,
              bottom: 24 + MediaQuery.paddingOf(context).bottom,
            ),
            child: Center(
              child: _hasMore
                  ? (_loadingMore
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : OutlinedButton(
                            onPressed: () => unawaited(_loadMore()),
                            child: const Text('加载更多'),
                          ))
                  : Text(
                      '已全部加载',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
            ),
          );
        }
        return _buildItem(context, shown[index]);
      },
    );
  }
}
