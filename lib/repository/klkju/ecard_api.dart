// 昆仑校园一卡通（电费 / 交易记录）接口：
// 用 CAS 登录拿到的 idToken 换 accessToken，之后所有 /server/* 接口带 authorization 头。
// 接口事实来自 2026-12-26 抓包（见 HANDOFF-2026-12-26-数据接入.md）。

import 'package:dio/dio.dart';
import 'package:watermeter/repository/preference.dart' as pref;

/// 一卡通接口异常（message 为可直接展示给用户的中文提示）
class EcardException implements Exception {
  final String message;

  EcardException(this.message);

  @override
  String toString() => message;
}

/// 一卡通可选业务（水/电/宽带）
class EcardUtilityType {
  final String utilityType;
  final bool enable;
  final String bind;

  const EcardUtilityType({
    required this.utilityType,
    required this.enable,
    this.bind = '',
  });

  factory EcardUtilityType.fromJson(Map<String, dynamic> json) =>
      EcardUtilityType(
        utilityType: (json['utilityType'] ?? '').toString(),
        enable: json['enable'] == true || json['enable'] == 'true',
        bind: (json['bind'] ?? '').toString(),
      );
}

/// 房间选择的一项（校区 / 楼栋 / 房间）
class EcardLocation {
  final String id;
  final String name;

  const EcardLocation({required this.id, required this.name});

  factory EcardLocation.fromJson(Map<String, dynamic> json) => EcardLocation(
    id: (json['id'] ?? '').toString(),
    name: (json['name'] ?? '').toString(),
  );
}

/// 一次逐级选择返回的分页信息
class EcardLocationPage {
  final String locationType;
  final String nextLocationType;
  final bool end;
  final List<EcardLocation> items;

  const EcardLocationPage({
    required this.locationType,
    required this.nextLocationType,
    required this.end,
    required this.items,
  });

  factory EcardLocationPage.fromJson(dynamic raw) {
    if (raw is! Map) {
      return const EcardLocationPage(
        locationType: '',
        nextLocationType: '',
        end: true,
        items: [],
      );
    }
    final map = Map<String, dynamic>.from(raw);
    final list = map['locationList'];
    return EcardLocationPage(
      locationType: (map['locationType'] ?? '').toString(),
      nextLocationType: (map['nextLocationType'] ?? '').toString(),
      end: map['end'] == true || map['end'] == 'true',
      items: list is List
          ? list
                .whereType<Map>()
                .map((e) => EcardLocation.fromJson(Map<String, dynamic>.from(e)))
                .toList()
          : const [],
    );
  }
}

/// 电费账户概览（取 templateList 的 校园卡余额 + 剩余电量）
class EcardAccount {
  final String yktBalance;
  final String remainingKwh;
  final String userName;
  final String statusName;

  const EcardAccount({
    this.yktBalance = '--',
    this.remainingKwh = '--',
    this.userName = '',
    this.statusName = '',
  });

  factory EcardAccount.fromJson(dynamic raw) {
    if (raw is! Map) return const EcardAccount();
    final map = Map<String, dynamic>.from(raw);
    String findValue(String code) {
      final list = map['templateList'];
      if (list is! List) return '--';
      for (final item in list.whereType<Map>()) {
        if (item['code'] == code) {
          final v = item['value'];
          return (v == null || v.toString().isEmpty) ? '--' : v.toString();
        }
      }
      return '--';
    }

    return EcardAccount(
      yktBalance: findValue('ykt_balance'),
      remainingKwh: findValue('quantity'),
      userName: (map['utilityUsername'] ?? '').toString(),
      statusName: (map['utilityStatusName'] ?? '').toString(),
    );
  }
}

/// 一条一卡通交易记录
class EcardTrade {
  final String date;
  final String summary;
  final String merchantName;
  final double amt;
  final String amtText;
  final bool isRefund;
  final String journo;

  const EcardTrade({
    required this.date,
    required this.summary,
    required this.merchantName,
    required this.amt,
    required this.amtText,
    this.isRefund = false,
    this.journo = '',
  });

  /// 是否为水控（淋浴/热水）消费，水费直接从校园卡余额扣
  bool get isWaterControl => summary.contains('水控');

  factory EcardTrade.fromJson(Map<String, dynamic> json) {
    final amtText = (json['amt'] ?? '0').toString();
    return EcardTrade(
      date: (json['date'] ?? '').toString(),
      summary: (json['summary'] ?? '').toString(),
      merchantName: (json['merchantName'] ?? '').toString(),
      amt: double.tryParse(amtText) ?? 0,
      amtText: amtText,
      isRefund: json['isRefund'] == '1' || json['isRefund'] == 1,
      journo: (json['journo'] ?? '').toString(),
    );
  }
}

class EcardApi {
  static const String baseUrl = 'https://ecard.xjklkju.edu.cn';
  static const String _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36';

  final Dio _dio;

  EcardApi({Dio? dio}) : _dio = dio ?? _createDio();

  static Dio _createDio() {
    return Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 25),
        headers: {
          'User-Agent': _userAgent,
          'Accept': 'application/json, text/plain, */*',
        },
        validateStatus: (status) => status != null && status < 500,
      ),
    );
  }

  /// 取 accessToken：idToken → host/open（不跟随重定向取 tid）→ getToken。
  /// 有效期内直接复用本地存的 token。
  Future<void> ensureAccessToken({bool force = false}) async {
    final token = pref.getString(pref.Preference.ecardAccessToken);
    final expireAt = pref.getInt(pref.Preference.ecardAccessTokenExpire);
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!force && token.isNotEmpty && now < expireAt - 60 * 1000) return;

    final idToken = pref.getString(pref.Preference.klkjuIdToken);
    if (idToken.isEmpty) {
      throw EcardException('请重新登录后再使用一卡通功能');
    }

    final Response redirectResp;
    try {
      redirectResp = await _dio.get(
        '/server/auth/host/open',
        queryParameters: {
          'host': '16',
          'org': '2',
          'superappKey': 'token',
          'token': idToken,
        },
        options: Options(
          followRedirects: false,
          responseType: ResponseType.plain,
          headers: {
            'Accept':
                'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
          },
        ),
      );
    } on DioException catch (e) {
      throw EcardException('连接一卡通服务失败：${e.message ?? e.type.name}');
    }
    final location = redirectResp.headers.value('location') ?? '';
    final tid = _extractTid(location);
    if (tid.isEmpty) {
      throw EcardException('一卡通授权失败，登录可能已过期，请重新登录');
    }

    final Response tokenResp;
    try {
      tokenResp = await _dio.post(
        '/server/auth/getToken',
        data: {'tid': tid},
        options: Options(contentType: Headers.jsonContentType),
      );
    } on DioException catch (e) {
      throw EcardException('一卡通换取令牌失败：${e.message ?? e.type.name}');
    }
    final map = tokenResp.data is Map
        ? Map<String, dynamic>.from(tokenResp.data as Map)
        : <String, dynamic>{};
    final result = map['resultData'] is Map
        ? Map<String, dynamic>.from(map['resultData'] as Map)
        : <String, dynamic>{};
    final accessToken = (result['accessToken'] ?? '').toString();
    if (map['success'] != true || accessToken.isEmpty) {
      final msg = (map['message'] ?? '').toString();
      throw EcardException(
        msg.isEmpty ? '一卡通换取令牌失败，请重新登录' : '一卡通换取令牌失败：$msg',
      );
    }
    final expireSeconds =
        int.tryParse((result['accessTokenExpire'] ?? '3600').toString()) ?? 3600;
    await pref.setString(pref.Preference.ecardAccessToken, accessToken);
    await pref.setInt(
      pref.Preference.ecardAccessTokenExpire,
      now + expireSeconds * 1000,
    );
  }

  /// 从 302 的 Location 里取 tid。
  /// 形如：https://ecard.xjklkju.edu.cn/#/pages/redirect/superApp?tid=xxx&orgId=2
  static String _extractTid(String location) {
    if (location.isEmpty) return '';
    final hash = location.indexOf('#');
    final target = hash >= 0 ? location.substring(hash + 1) : location;
    final mark = target.indexOf('?');
    if (mark < 0) return '';
    try {
      return Uri.splitQueryString(target.substring(mark + 1))['tid'] ?? '';
    } catch (_) {
      return '';
    }
  }

  /// 带 authorization 调 /server/* 接口；返回 resultData。
  Future<dynamic> _post(
    String path,
    Map<String, dynamic> body, {
    bool retry = true,
  }) async {
    await ensureAccessToken();
    final token = pref.getString(pref.Preference.ecardAccessToken);
    final Response resp;
    try {
      resp = await _dio.post(
        path,
        data: body,
        options: Options(
          contentType: Headers.jsonContentType,
          headers: {'authorization': token},
        ),
      );
    } on DioException catch (e) {
      throw EcardException('请求一卡通接口失败：${e.message ?? e.type.name}');
    }
    final map = resp.data is Map
        ? Map<String, dynamic>.from(resp.data as Map)
        : <String, dynamic>{};
    if (map['success'] == true) return map['resultData'];
    final msg = (map['message'] ?? '').toString();
    final looksExpired =
        resp.statusCode == 401 ||
        msg.toLowerCase().contains('token') ||
        msg.contains('登录') ||
        msg.contains('过期');
    if (retry && looksExpired) {
      await ensureAccessToken(force: true);
      return _post(path, body, retry: false);
    }
    throw EcardException(
      msg.isEmpty ? '一卡通接口返回失败（${resp.statusCode}）' : msg,
    );
  }

  /// 可用业务列表
  Future<List<EcardUtilityType>> typeList() async {
    final data = await _post('/server/utilities/typeList', {});
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((e) => EcardUtilityType.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// 逐级选择房间：level 依次为 bigArea → building → unit
  Future<EcardLocationPage> location({
    required String level,
    String area = '',
    String building = '',
  }) async {
    final body = <String, dynamic>{
      'utilityType': 'electric',
      'locationType': level,
      if (area.isNotEmpty) 'area': area,
      if (building.isNotEmpty) 'building': building,
    };
    final data = await _post('/server/utilities/location', body);
    return EcardLocationPage.fromJson(data);
  }

  /// 查某个房间的电费（校园卡余额 + 剩余电量）
  Future<EcardAccount> account({
    required String area,
    required String building,
    required String room,
  }) async {
    final data = await _post('/server/utilities/account', {
      'utilityType': 'electric',
      'appId': 'electric',
      'area': area,
      'building': building,
      'room': room,
    });
    return EcardAccount.fromJson(data);
  }

  /// 交易记录：tradeType 1=消费 2=充值 3=补助；日期格式 yyyy-MM-dd 必填
  Future<List<EcardTrade>> tradeList({
    required String fromDate,
    required String toDate,
    int tradeType = 1,
    int pageNo = 1,
    int pageSize = 20,
  }) async {
    final data = await _post('/server/user/tradeList', {
      'fromDate': fromDate,
      'toDate': toDate,
      'tradeType': tradeType.toString(),
      'pageNo': pageNo,
      'pageSize': pageSize,
    });
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((e) => EcardTrade.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }
}
