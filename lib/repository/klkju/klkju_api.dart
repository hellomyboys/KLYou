// 昆仑教务（新疆昆仑科技学院 智慧校园 / 昆仑e服）接口基础：
// 签名算法、POST 请求、响应解码。
//
// 接口事实来自抓包与网页端 login.js 的还原：
// - POST application/x-www-form-urlencoded，参数按键名排序拼接
// - sign = MD5(secret + "|" + 排序后的 k=v| + timestamp + "|" + random).toUpperCase()
// - 响应 { err_code, err_msg, business_data }，business_data 为 base64 的 JSON

import 'dart:convert';
import 'dart:math';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:watermeter/repository/logger.dart';

class KlkjuException implements Exception {
  final String message;
  final String? code;

  KlkjuException(this.message, {this.code});

  @override
  String toString() => code == null ? message : '[$code] $message';
}

class KlkjuApiResponse {
  final String errCode;
  final String errMsg;
  final dynamic businessData;

  const KlkjuApiResponse({
    required this.errCode,
    required this.errMsg,
    this.businessData,
  });

  bool get isSuccess => errCode == '00000';
}

class KlkjuApi {
  static const String baseUrl =
      'https://jw.xjklkju.edu.cn/app-ws/ws/app-service';
  static const String defaultSecret = 'supwisdom_eams_app_secret';

  static const String _webOrigin = 'https://jw.xjklkju.edu.cn';
  static const String _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36';

  final Dio _dio;
  String token;
  String secret;

  KlkjuApi({Dio? dio, this.token = '', String? secret})
    : _dio = dio ?? _createDio(),
      secret = (secret == null || secret.isEmpty)
          ? defaultSecret
          : secret;

  static Dio _createDio() {
    final dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 25),
        headers: {
          'User-Agent': _userAgent,
          'Origin': _webOrigin,
          'Referer': '$_webOrigin/app-web/',
          'Accept': 'application/json, text/plain, */*',
        },
      ),
    );
    // 教务网关要求带上 srv_id / INGRESSCOOKIE 这类胶水 cookie（例如 /super/app/login-token）
    dio.interceptors.add(CookieManager(CookieJar()));
    return dio;
  }

  /// 先访问教务网页拿一次网关 cookie，再调需要胶水 cookie 的接口。
  Future<void> warmUpWebCookies() async {
    try {
      await _dio.get<String>(
        '$_webOrigin/app-web/login.html',
        options: Options(
          responseType: ResponseType.plain,
          headers: {'Accept': 'text/html,application/xhtml+xml,*/*;q=0.8'},
        ),
      );
    } catch (e, s) {
      // 拿不到 cookie 不致命，后面的请求自己会报错
      log.handle(e, s, '[KlkjuApi][warmUpWebCookies]');
    }
  }

  /// 计算签名。参与签名的只有业务参数（不含 sign/timestamp/random/token）。
  static String buildSign({
    required Map<String, String> params,
    required String secret,
    required String timestamp,
    required String random,
  }) {
    final buffer = StringBuffer('$secret|');
    final keys = params.keys.toList()..sort();
    for (final key in keys) {
      buffer.write('$key=${params[key]}|');
    }
    buffer.write('$timestamp|$random');
    return md5.convert(utf8.encode(buffer.toString())).toString().toUpperCase();
  }

  /// 解码 business_data：先按 base64 解码再 JSON 解析；失败则按原文 JSON 解析。
  static dynamic decodeBusinessData(String raw) {
    try {
      final decoded = utf8.decode(base64.decode(raw));
      return jsonDecode(decoded);
    } catch (_) {
      try {
        return jsonDecode(raw);
      } catch (_) {
        return raw;
      }
    }
  }

  Future<KlkjuApiResponse> post(
    String path, [
    Map<String, String> params = const {},
  ]) async {
    final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
    final random = (10000 + Random().nextInt(90000)).toString();
    final sign = buildSign(
      params: params,
      secret: secret,
      timestamp: timestamp,
      random: random,
    );
    final all = <String, String>{
      ...params,
      'sign': sign,
      'timestamp': timestamp,
      'random': random,
      if (token.isNotEmpty) 'token': token,
    };
    final keys = all.keys.toList()..sort();
    final body = keys
        .map((key) => '$key=${Uri.encodeQueryComponent(all[key]!)}')
        .join('&');

    final Response response;
    try {
      response = await _dio.post(
        path,
        data: body,
        options: Options(
          contentType: 'application/x-www-form-urlencoded; charset=UTF-8',
          headers: {if (token.isNotEmpty) 'token': token},
        ),
      );
    } on DioException catch (e) {
      throw KlkjuException('网络请求失败：${e.message ?? e.type.name}');
    }

    final data = response.data;
    final map = data is Map
        ? Map<String, dynamic>.from(data)
        : <String, dynamic>{};
    final errCode = (map['err_code'] ?? '').toString();
    final errMsg = (map['err_msg'] ?? '').toString();
    final bd = map['business_data'];
    dynamic businessData;
    if (bd is String && bd.isNotEmpty) {
      businessData = decodeBusinessData(bd);
    } else if (bd != null && bd is! String) {
      businessData = bd;
    }
    return KlkjuApiResponse(
      errCode: errCode,
      errMsg: errMsg,
      businessData: businessData,
    );
  }
}
