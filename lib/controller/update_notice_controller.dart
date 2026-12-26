// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0
//
// 更新提示控制器：照搬旧版 XDYou 的 UpdateNoticeController 交互，
// 数据源换成 KLYou 自己的发布渠道：
//   1) 主源：GitHub Releases（api.github.com，能访问 GitHub 时可用，带更新说明）；
//   2) 后备：夸克网盘分享页（pan.quark.cn / drive.quark.cn，国内直连），
//      读取分享根目录里的文件夹名 KLYou_vX.Y.Z 得到最新版本号。

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:watermeter/repository/app_links.dart';
import 'package:watermeter/repository/logger.dart';
import 'package:watermeter/repository/preference.dart' as pref;

/// 服务器上的最新版本信息
class UpdateNoticeInfo {
  final String code;
  final List<String> updates;
  final String downloadUrl;

  /// 来源：'github' 或 'quark'
  final String source;

  const UpdateNoticeInfo({
    required this.code,
    required this.updates,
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

class UpdateNoticeController {
  UpdateNoticeController._();

  static final UpdateNoticeController i = UpdateNoticeController._();

  final ValueNotifier<UpdateNoticeState> state = ValueNotifier(
    const UpdateNoticeState(loading: true),
  );

  Future<void>? _flight;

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
    List<int> parse(String v) => v
        .split('.')
        .map((e) => int.tryParse(e.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
    final r = parse(remote);
    final l = parse(local);
    final n = r.length < l.length ? r.length : l.length;
    for (var i = 0; i < n; i++) {
      if (r[i] > l[i]) return true;
      if (r[i] < l[i]) return null;
    }
    return false;
  }

  /// 重新获取更新信息；并发调用共用同一个请求。
  Future<void> reloadUpdateNoticeInfo() => _flight ??= _reload();

  /// 上一次检查完成的时间（用于切回前台时判断是否需要重查）
  DateTime? lastFinishedAt;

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
                  (compareVersion(remote: gh.code, local: current.code) ??
                      false) ||
                  gh.code == current.code) {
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
        receiveTimeout: const Duration(seconds: 5),
        headers: {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'KLYou-Android',
        },
      ),
    );
    try {
      final resp = await dio.get(
        'https://api.github.com/repos/$kGitHubRepo/releases/latest',
      );
      final data = resp.data;
      if (data is! Map) return null;
      var code = (data['tag_name'] ?? '').toString();
      if (code.startsWith('v') || code.startsWith('V')) {
        code = code.substring(1);
      }
      if (!RegExp(r'^\d+(\.\d+)+$').hasMatch(code)) return null;
      final updates = _parseChangelog((data['body'] ?? '').toString());
      return UpdateNoticeInfo(
        code: code,
        updates: updates,
        downloadUrl: kQuarkShareUrl,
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
          return UpdateNoticeInfo(
            code: m.group(1)!,
            updates: const [
              '请点击「下载安装包」前往夸克网盘下载新版本，覆盖安装即可升级，登录态与本地设置会保留。',
              '详细更新内容见分享页里的 README.md。',
            ],
            downloadUrl: kQuarkShareUrl,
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
