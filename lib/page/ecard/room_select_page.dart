// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0
//
// 电费房间选择页：按 校区 → 楼栋 → 房间 逐级选择（一卡通 /server/utilities/location）。
// 选好后把 area / building / room 及显示名写进本地偏好，电费页以后直接用。

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:watermeter/page/public_widget/public_widget.dart';
import 'package:watermeter/repository/klkju/ecard_api.dart';
import 'package:watermeter/repository/preference.dart' as pref;
import 'package:watermeter/repository/logger.dart';

/// 选好的房间信息
class EcardRoomSelection {
  final String areaId;
  final String buildingId;
  final String roomId;
  final String displayName;

  const EcardRoomSelection({
    required this.areaId,
    required this.buildingId,
    required this.roomId,
    required this.displayName,
  });

  String get savedName => displayName;

  Future<void> save() async {
    await pref.setString(pref.Preference.ecardArea, areaId);
    await pref.setString(pref.Preference.ecardBuilding, buildingId);
    await pref.setString(pref.Preference.ecardRoom, roomId);
    await pref.setString(pref.Preference.ecardRoomName, displayName);
  }

  static EcardRoomSelection? fromPref() {
    final area = pref.getString(pref.Preference.ecardArea);
    final building = pref.getString(pref.Preference.ecardBuilding);
    final room = pref.getString(pref.Preference.ecardRoom);
    final name = pref.getString(pref.Preference.ecardRoomName);
    if (area.isEmpty || building.isEmpty || room.isEmpty) return null;
    return EcardRoomSelection(
      areaId: area,
      buildingId: building,
      roomId: room,
      displayName: name.isEmpty ? '已选房间' : name,
    );
  }
}

class RoomSelectPage extends StatefulWidget {
  const RoomSelectPage({super.key});

  @override
  State<RoomSelectPage> createState() => _RoomSelectPageState();
}

class _RoomSelectPageState extends State<RoomSelectPage> {
  final EcardApi _api = EcardApi();

  bool _loading = true;
  Object? _error;
  StackTrace? _stackTrace;

  String _areaId = '';
  String _areaName = '';
  String _buildingId = '';
  String _buildingName = '';

  /// 当前展示的一级：building（楼栋列表）或 room（房间列表）
  String _step = 'building';
  List<EcardLocation> _items = const [];

  /// 房间搜索关键字（房间有 70+ 个，支持按房号过滤）
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// 先取校区；只有一个校区时自动进入楼栋列表。
  Future<void> _start() async {
    setState(() {
      _loading = true;
      _error = null;
      _stackTrace = null;
    });
    try {
      final page = await _api.location(level: 'bigArea');
      if (!mounted) return;
      if (page.items.isEmpty) {
        throw EcardException('暂无可选校区');
      }
      _areaId = page.items.first.id;
      _areaName = page.items.first.name;
      await _loadBuildings();
    } catch (e, s) {
      log.handle(e, s, '[RoomSelectPage][_start]');
      if (!mounted) return;
      setState(() {
        _error = e;
        _stackTrace = s;
        _loading = false;
      });
    }
  }

  Future<void> _loadBuildings() async {
    setState(() {
      _loading = true;
      _error = null;
      _stackTrace = null;
    });
    try {
      final page = await _api.location(level: 'building', area: _areaId);
      if (!mounted) return;
      _searchController.clear();
      setState(() {
        _step = 'building';
        _buildingId = '';
        _buildingName = '';
        _query = '';
        _items = page.items;
        _loading = false;
      });
    } catch (e, s) {
      log.handle(e, s, '[RoomSelectPage][_loadBuildings]');
      if (!mounted) return;
      setState(() {
        _error = e;
        _stackTrace = s;
        _loading = false;
      });
    }
  }

  Future<void> _loadRooms(EcardLocation building) async {
    setState(() {
      _loading = true;
      _error = null;
      _stackTrace = null;
      _buildingId = building.id;
      _buildingName = building.name;
    });
    try {
      final page = await _api.location(
        level: 'unit',
        area: _areaId,
        building: building.id,
      );
      if (!mounted) return;
      _searchController.clear();
      setState(() {
        _step = 'room';
        _query = '';
        _items = page.items;
        _loading = false;
      });
    } catch (e, s) {
      log.handle(e, s, '[RoomSelectPage][_loadRooms]');
      if (!mounted) return;
      setState(() {
        _error = e;
        _stackTrace = s;
        _loading = false;
      });
    }
  }

  void _selectRoom(EcardLocation room) {
    final selection = EcardRoomSelection(
      areaId: _areaId,
      buildingId: _buildingId,
      roomId: room.id,
      displayName: '$_buildingName ${room.name}',
    );
    Navigator.of(context).pop(selection);
  }

  void _handleBack() {
    if (_step == 'room') {
      unawaited(_loadBuildings());
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _step == 'room' ? _buildingName : '选择楼栋';
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: _loading ? null : _handleBack,
        ),
        title: Text(title.isEmpty ? '选择房间' : title),
      ),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return ReloadWidget(
        errorStatus: _error,
        stackTrace: _stackTrace,
        function: () => unawaited(_step == 'room' && _buildingId.isNotEmpty
            ? _loadRooms(
                EcardLocation(id: _buildingId, name: _buildingName),
              )
            : _start()),
      );
    }
    if (_items.isEmpty) {
      return const Center(child: Text('没有可选项目'));
    }
    final theme = Theme.of(context);
    final isRoom = _step == 'room';
    final shown = isRoom && _query.isNotEmpty
        ? _items
              .where(
                (e) => e.name.toLowerCase().contains(_query.toLowerCase()),
              )
              .toList()
        : _items;

    Widget buildList() => ListView.separated(
      itemCount: shown.length + 1,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Text(
              isRoom
                  ? '$_areaName · $_buildingName（'
                        '${_query.isEmpty ? '${_items.length} 个房间' : '找到 ${shown.length} 个'}）'
                  : '$_areaName（${_items.length} 栋楼）',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          );
        }
        final item = shown[index - 1];
        return ListTile(
          title: Text(item.name),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => isRoom
              ? _selectRoom(item)
              : unawaited(_loadRooms(item)),
        );
      },
    );

    if (!isRoom) return buildList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
          child: TextField(
            controller: _searchController,
            style: const TextStyle(fontSize: 14),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: '搜索房间号（如 205）',
              isDense: true,
            ),
            onChanged: (value) => setState(() => _query = value.trim()),
          ),
        ),
        Expanded(child: buildList()),
      ],
    );
  }
}
