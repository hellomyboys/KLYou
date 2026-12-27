// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0
//
// 更新提示控制器：照搬旧版 XDYou 的 UpdateNoticeController 交互，
// 数据源换成 KLYou 自己的发布渠道：
//   1) 主源：GitHub Releases（api.github.com，能访问 GitHub 时可用）。
//      拉取全部 Release，每个版本只写本版增量更新点，这里按本机版本
//      自动筛出「比本机新」的版本并分节合并（跨几个版本就合并几节）；
//   2) 后备：夸克网盘分享页（pan.quark.cn / drive.quark.cn，国内直连），
//      读取分享根目录里的文件夹名 KLYou_vX.Y.Z 得到最新版本号。

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:watermeter/repository/app_links.dart';
import 'package:watermeter/repository/logger.dart';
import 'package:watermeter/repository/preference.dart' as pref;

/// 一个版本的更新说明
class UpdateSection {
  final String code;
  final List<String> updates;

  const UpdateSection({required this.code, required this.updates});
}

/// 服务器上的最新版本信息（含需要展示的多个版本更新说明）
class UpdateNoticeInfo {
  /// 线上最新版本号
  final String code;

  /// 比本机新的各版本更新说明，按版本号从新到旧排列
  final List<UpdateSection> sections;

  /// 因版本太多被折叠掉的更早版本数量
  final int olderSkipped;

  final String downloadUrl;

  /// 来源：'github' 或 'quark'
  final String source;

  const UpdateNoticeInfo({
    required this.code,
    required this.sections,
    this.olderSkipped = 0,
    required this.downloadUrl,
    required this.source,
  });
}

/// 更新检查状态
class UpdateNoticeState {
  final bool loading;
  final Object? error;
  final UpdateNoticeInfo? info;

  const UpdateNoticeState({
    this.loading = false,
    this.error,
    this.info,
  });
}

/// 聚合结果
class UpdateAggregate {
  final List<UpdateSection> sections;
  final int olderSkipped;

  const UpdateAggregate({required this.sections, required this.olderSkipped});
}

class UpdateNoticeController {
  UpdateNoticeController._();

  static final UpdateNoticeController i = UpdateNoticeController._();

  final ValueNotifier<UpdateNoticeState> state = ValueNotifier(
    const UpdateNoticeState(loading: true),
  );

  Future<void>? _flight;

  /// 上一次检查完成的时间（用于切回前台时判断是否需要重查）
  DateTime? lastFinishedAt;

  /// true: 有新版本；false: 已是最新；null: 本地版本比线上还新（测试版）
  bool? get isNewVersionAvailable {
    final info = state.value.info;
    if (info == null) return false;
    return compareVersion(remote: info.code, local: pref.packageInfo.version);
  }

  /// 纯函数：比较版本号。[remote] 高于 [local] 返回 true；相等返回 false；
  /// 低于返回 null（测试版）。
  static bool? compareVersion({
    required String remote,
    required String local,
  }) {
    final c = compareCodes(remote, local);
    if (c > 0) return true;
    if (c < 0) return null;
    return false;
  }

  /// 版本号数值比较：a>b 返回 1，a<b 返回 -1，相等返回 0。
  static int compareCodes(String a, String b) {
    List<int> parse(String v) => v
        .split('.')
        .map((e) => int.tryParse(e.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
    final x = parse(a);
    final y = parse(b);
    final n = x.length < y.length ? x.length : y.length;
    for (var i = 0; i < n; i++) {
      if (x[i] != y[i]) return x[i] > y[i] ? 1 : -1;
    }
    if (x.length == y.length) return 0;
    return x.length > y.length ? 1 : -1;
  }

  /// 纯函数：从全部 Release（每个版本只含本版增量说明）里筛出比 [localVersion]
  /// 新的版本，按版本从新到旧排序，最多保留 [maxSections] 个版本，
  /// 其余更早的版本计入 [UpdateAggregate.olderSkipped]。
  static UpdateAggregate aggregateReleases({
    required List<UpdateSection> releases,
    required String localVersion,
    int maxSections = 3,
  }) {
    final newer = releases
        .where((r) => compareCodes(r.code, localVersion) > 0)
        .toList()
      ..sort((a, b) => compareCodes(b.code, a.code));
    if (newer.length <= maxSections) {
      return UpdateAggregate(sections: newer, olderSkipped: 0);
    }
    return UpdateAggregate(
      sections: newer.sublist(0, maxSections),
      olderSkipped: newer.length - maxSections,
    );
  }

  /// 重新获取更新信息；并发调用共用同一个请求。
  Future<void> reloadUpdateNoticeInfo() => _flight ??= _reload();

  Future<void> _reload() async {
    final previous = state.value.info;
    state.value = UpdateNoticeState(loading: true, info: previous);
    try {
      // 两个源并行：夸克国内直连、通常最快，先出结果让主页马上能显示；
      // GitHub 若也能通，到了之后再覆盖成带详细更新说明的结果（不阻塞界面）。
      final quarkFuture = fetchFromQuark();
      final githubFuture = _fetchFromGitHub();
      final quark = await quarkFuture;
      if (quark != null) {
        state.value = UpdateNoticeState(info: quark);
        unawaited(
          githubFuture.then((gh) {
            if (gh != null) {
              final current = state.value.info;
              if (current == null ||
                  compareCodes(gh.code, current.code) >= 0) {
                state.value = UpdateNoticeState(info: gh);
              }
            }
          }).catchError((_) {}),
        );
        return;
      }
      final gh = await githubFuture;
      if (gh == null) {
        throw StateError('无法从 GitHub 或夸克网盘获取版本信息');
      }
      state.value = UpdateNoticeState(info: gh);
    } catch (e, s) {
      log.handle(e, s, '[UpdateNoticeController][_reload]');
      state.value = UpdateNoticeState(error: e, info: previous);
    } finally {
      lastFinishedAt = DateTime.now();
      _flight = null;
    }
  }

  // ---------------- 主源：GitHub Releases ----------------

  Future<UpdateNoticeInfo?> _fetchFromGitHub() async {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 4),
        receiveTimeout: const Duration(seconds: 6),
        headers: {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'KLYou-Android',
        },
      ),
    );
    try {
      // 拉全部 Release（新→旧），每个 Release 正文只写本版增量更新点
      final resp = await dio.get(
        'https://api.github.com/repos/$kGitHubRepo/releases',
        queryParameters: {'per_page': 30},
      );
      final data = resp.data;
      if (data is! List) return null;
      final all = <UpdateSection>[];
      for (final raw in data) {
        if (raw is! Map) continue;
        if (raw['draft'] == true) continue;
        var code = (raw['tag_name'] ?? '').toString();
        if (code.startsWith('v') || code.startsWith('V')) {
          code = code.substring(1);
        }
        if (!RegExp(r'^\d+(\.\d+)+$').hasMatch(code)) continue;
        all.add(
          UpdateSection(
            code: code,
            updates: _parseChangelog((raw['body'] ?? '').toString()),
          ),
        );
      }
      if (all.isEmpty) return null;
      // 线上最新版本号 = 所有 Release 里版本号最大的
      var latest = all.first.code;
      for (final s in all) {
        if (compareCodes(s.code, latest) > 0) latest = s.code;
      }
      final agg = aggregateReleases(
        releases: all,
        localVersion: pref.packageInfo.version,
      );
      return UpdateNoticeInfo(
        code: latest,
        sections: agg.sections,
        olderSkipped: agg.olderSkipped,
        downloadUrl: giteeApkUrl(latest),
        source: 'github',
      );
    } catch (e) {
      log.info('[UpdateNoticeController] GitHub 更新源不可用: $e');
      return null;
    } finally {
      dio.close();
    }
  }

  /// 把 Release 说明里的 markdown 列表整理成一条条更新内容
  static List<String> _parseChangelog(String body) {
    final out = <String>[];
    for (final raw in body.split('\n')) {
      var line = raw.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('#')) continue;
      line = line.replaceFirst(RegExp(r'^[-*+]\s+'), '');
      line = line.replaceFirst(RegExp(r'^\d+[.、)]\s*'), '');
      line = line.replaceAll('**', '').replaceAll('`', '').trim();
      if (line.isNotEmpty) out.add(line);
    }
    return out;
  }

  // ---------------- 后备：夸克网盘分享页 ----------------

  Future<UpdateNoticeInfo?> fetchFromQuark() async {
    final dio = Dio(
      BaseOptions(
        baseUrl: 'https://drive.quark.cn',
        connectTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 8),
        validateStatus: (s) => s != null && s < 500,
        headers: {
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
              'AppleWebKit/537.36 (KHTML, like Gecko) '
              'Chrome/144.0.0.0 Safari/537.36',
          'Accept': 'application/json, text/plain, */*',
          'Referer': 'https://pan.quark.cn/',
        },
      ),
    );
    try {
      // 1) 匿名取分享令牌
      final tokenResp = await dio.post(
        '/1/clouddrive/share/sharepage/token',
        queryParameters: {'pr': 'ucpro', 'fr': 'pc'},
        data: {'pwd_id': kQuarkSharePwdId, 'passcode': ''},
      );
      final tokenData = tokenResp.data;
      if (tokenData is! Map || tokenData['code'] != 0) return null;
      final stoken = (tokenData['data']?['stoken'] ?? '').toString();
      if (stoken.isEmpty) return null;

      // 2) 列分享根目录：文件夹名为 KLYou_vX.Y.Z
      final detailResp = await dio.get(
        '/1/clouddrive/share/sharepage/detail',
        queryParameters: {
          'pr': 'ucpro',
          'fr': 'pc',
          'pwd_id': kQuarkSharePwdId,
          'stoken': stoken,
          'pdir_fid': '0',
          '_page': 1,
          '_size': 50,
          '_fetch_total': 1,
        },
      );
      final detailData = detailResp.data;
      if (detailData is! Map || detailData['code'] != 0) return null;
      final list = detailData['data']?['list'];
      if (list is! List) return null;
      for (final item in list.whereType<Map>()) {
        final name = (item['file_name'] ?? '').toString();
        final m = RegExp(r'^KLYou_v(\d+(?:\.\d+)+)$').firstMatch(name);
        if (m != null) {
          final code = m.group(1)!;
          return UpdateNoticeInfo(
            code: code,
            sections: [
              UpdateSection(
                code: code,
                updates: const [
                  '请点击「下载安装包」前往夸克网盘下载新版本，覆盖安装即可升级，登录态与本地设置会保留。',
                  '详细更新内容见分享页里的 README.md。',
                ],
              ),
            ],
            downloadUrl: giteeApkUrl(code),
            source: 'quark',
          );
        }
      }
      return null;
    } catch (e) {
      log.info('[UpdateNoticeController] 夸克更新源不可用: $e');
      return null;
    } finally {
      dio.close();
    }
  }
}
