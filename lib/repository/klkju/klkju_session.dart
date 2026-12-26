// 昆仑教务会话：登录、取学期、按周拉取课表，并转换成 XDYou 的课表模型。
//
// 与原来的 ClassTableSession（西电教务）接口保持一致的使用方式：
// getClassTable/getCache/deleteCache，方便课表控制器直接换用。
//
// 登录链路（2026-12-26 实测）：
// 学号+密码 → 学校统一身份认证 CAS（cas.xjklkju.edu.cn/cas/login，密码 RSA 加密，无需图形验证码）
// → 回执里的 idToken → 教务超应用 /super/app/login-token → token + secret → 后续接口用。

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:encrypter_plus/encrypter_plus.dart';
import 'package:pointycastle/export.dart' show RSAPublicKey;
import 'package:watermeter/generated/translations.g.dart';
import 'package:watermeter/model/fetch_result.dart';
import 'package:watermeter/model/xidian_ids/classtable.dart';
import 'package:watermeter/repository/klkju/klkju_api.dart';
import 'package:watermeter/repository/klkju/klkju_classtable_adapter.dart';
import 'package:watermeter/repository/klkju/klkju_models.dart';
import 'package:watermeter/repository/logger.dart';
import 'package:watermeter/repository/network_client.dart';
import 'package:watermeter/repository/preference.dart' as pref;
import 'package:watermeter/repository/single_flight.dart';

enum ClasstableCacheHint implements CacheHint {
  passwordWrong,
  loginFailed,
  networkFailed,
  unknownError;

  @override
  String resolve(Translations t) {
    switch (this) {
      case passwordWrong:
        return t.classtable.cacheHintPasswordWrong;
      case loginFailed:
        return t.classtable.cacheHintLoginFailed;
      case networkFailed:
        return t.classtable.cacheHintNetworkFailed;
      case unknownError:
        return t.classtable.cacheHintUnknownError;
    }
  }
}

/// 登录态失效（token 过期、密码错误等），界面收到后应回到登录页。
class KlkjuAuthException extends KlkjuException {
  KlkjuAuthException(super.message, {super.code});
}

class KlkjuSession {
  /// 与桌面小组件共用同一个缓存文件名，小组件直接读这份数据。
  static const String _cacheFileName = 'ClassTable.json';
  static const String _semesterCacheKey = 'klkju_semesters.json';

  // 学校统一身份认证（CAS）参数
  static const String _casBase = 'https://cas.xjklkju.edu.cn';
  // CAS 回执里带 idToken 的服务地址（门户），与浏览器端登录一致
  static const String _casService = 'https://portal.xjklkju.edu.cn/';
  static const String _casUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36';

  File get _classCacheFile => File('${supportPath.path}/$_cacheFileName');
  File get _semesterCacheFile => File('${supportPath.path}/$_semesterCacheKey');

  final KlkjuApi api = KlkjuApi(
    token: pref.getString(pref.Preference.klkjuToken),
    secret: pref.getString(pref.Preference.klkjuSecret),
  );

  /// 从本地存储同步登录态到 [api]。
  ///
  /// 这个会话对象可能在登录前就被创建（启动时通知服务会提前实例化控制器），
  /// 那时 token 还是空的；登录成功后必须再同步一次，否则后续请求会一直不带 token。
  void _syncAuthFromPreference() {
    final token = pref.getString(pref.Preference.klkjuToken);
    if (api.token != token) api.token = token;
    final secret = pref.getString(pref.Preference.klkjuSecret);
    if (secret.isNotEmpty && api.secret != secret) api.secret = secret;
  }

  Future<bool>? _reloginFlight;

  /// 登录过期时用本地记住的学号 + 密码静默重登（登录页承诺「登录一次后自动记住」）。
  Future<bool> _reloginSilently() {
    return _reloginFlight ??= () async {
      try {
        final account = pref.getString(pref.Preference.idsAccount);
        final password = pref.getString(pref.Preference.idsPassword);
        if (account.isEmpty || password.isEmpty) return false;
        await login(account: account, password: password);
        log.info('[KlkjuSession] 登录态失效，已用本地记住的账号自动重新登录');
        return true;
      } catch (e) {
        log.warning('[KlkjuSession][_reloginSilently] 自动重登失败: $e');
        return false;
      } finally {
        _reloginFlight = null;
      }
    }();
  }

  /// 带自动重登的业务请求：识别到登录失效时重登一次并重试，仍失败则原样返回。
  Future<KlkjuApiResponse> _postWithRelogin(
    String path, [
    Map<String, String> params = const {},
  ]) async {
    _syncAuthFromPreference();
    var response = await api.post(path, params);
    if (!response.isSuccess &&
        _looksLikeAuthError(response.errCode, response.errMsg)) {
      if (await _reloginSilently()) {
        _syncAuthFromPreference();
        response = await api.post(path, params);
      }
    }
    return response;
  }

  final SingleFlight<FetchResult<ClassTableData>> _classTableFlight =
      SingleFlight<FetchResult<ClassTableData>>();

  bool get isLoggedIn =>
      pref.getString(pref.Preference.klkjuToken).isNotEmpty;

  // ---------------- 登录（统一身份认证 → 教务超应用 token） ----------------

  Future<KlkjuLoginResult> login({
    required String account,
    required String password,
  }) async {
    final idToken = await _casLoginIdToken(
      account: account,
      password: password,
    );
    // 一卡通（电费）接口要用 CAS 的 idToken，登录成功就先存下来
    await pref.setString(pref.Preference.klkjuIdToken, idToken);

    // 换教务超应用的 token / secret
    await api.warmUpWebCookies();
    KlkjuApiResponse response;
    try {
      response = await api.post('/super/app/login-token', {
        'userToken': idToken,
      });
    } on KlkjuException {
      rethrow;
    }
    if (!response.isSuccess) {
      final message = response.errMsg.isEmpty
          ? '教务登录失败（${response.errCode}）'
          : response.errMsg;
      throw KlkjuAuthException(message, code: response.errCode);
    }

    final data = response.businessData is Map
        ? Map<String, dynamic>.from(response.businessData as Map)
        : <String, dynamic>{};
    final token = (data['token'] ?? data['access_token'] ?? '').toString();
    final secret = (data['secret'] ?? '').toString();
    if (token.isEmpty) {
      throw KlkjuException('登录成功但接口未返回 token');
    }
    final userInfo = data['user_info'] is Map
        ? Map<String, dynamic>.from(data['user_info'] as Map)
        : <String, dynamic>{};

    api.token = token;
    if (secret.isNotEmpty) api.secret = secret;

    await pref.setString(pref.Preference.klkjuToken, token);
    if (secret.isNotEmpty) {
      await pref.setString(pref.Preference.klkjuSecret, secret);
    }
    await pref.setString(pref.Preference.idsAccount, account);
    await pref.setString(pref.Preference.idsPassword, password);

    return KlkjuLoginResult(
      token: token,
      secret: secret,
      userName: (userInfo['user_name'] ?? userInfo['name'] ?? '').toString(),
      userCode: (userInfo['user_code'] ?? account).toString(),
    );
  }

  /// 走学校统一身份认证（CAS）：学号 + 密码（RSA 加密），成功后从回执里取 idToken。
  Future<String> _casLoginIdToken({
    required String account,
    required String password,
  }) async {
    final casDio = Dio(
      BaseOptions(
        baseUrl: _casBase,
        followRedirects: false,
        validateStatus: (status) => status != null && status < 500,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 25),
        headers: {
          'User-Agent': _casUserAgent,
          'Accept':
              'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
          'Accept-Language': 'zh-CN,zh;q=0.9',
        },
      ),
    );
    casDio.interceptors.add(CookieManager(CookieJar()));

    // 1. 打开登录页，拿 execution 令牌
    final Response pageResp;
    try {
      pageResp = await casDio.get(
        '/cas/login',
        queryParameters: {'service': _casService},
      );
    } on DioException catch (e) {
      throw KlkjuException('无法连接学校统一身份认证：${e.message ?? e.type.name}');
    }
    final html = pageResp.data.toString();
    final execution = RegExp(
      r'name="execution"\s+value="([^"]+)"',
    ).firstMatch(html)?.group(1);
    if (execution == null) {
      throw KlkjuException('统一身份认证页面解析失败（未找到 execution）');
    }

    // 2. 取 RSA 公钥并加密密码（与网页端一致：__RSA__ + Base64(PKCS1 v1.5)）
    final Response keyResp;
    try {
      keyResp = await casDio.get(
        '/cas/jwt/publicKey',
        options: Options(responseType: ResponseType.plain),
      );
    } on DioException catch (e) {
      throw KlkjuException('获取统一身份认证公钥失败：${e.message ?? e.type.name}');
    }
    final parsedKey = RSAKeyParser().parse(keyResp.data.toString().trim());
    if (parsedKey is! RSAPublicKey) {
      throw KlkjuException('统一身份认证公钥格式异常');
    }
    final encrypted = Encrypter(
      RSA(publicKey: parsedKey, encoding: RSAEncoding.PKCS1),
    ).encrypt(password);
    final encryptedPassword = '__RSA__${encrypted.base64}';

    // 3. 提交登录（学号 + 加密密码；首次登录不需要图形验证码）
    final Response loginResp;
    try {
      loginResp = await casDio.post(
        '/cas/login',
        queryParameters: {'service': _casService},
        data: {
          'username': account,
          'password': encryptedPassword,
          'captcha': '',
          'currentMenu': '1',
          'failN': '0',
          'mfaState': '',
          'execution': execution,
          '_eventId': 'submit',
          'geolocation': '',
          'fpVisitorId': '',
          'trustAgent': '',
          'rememberMe': 'on',
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
    } on DioException catch (e) {
      throw KlkjuException('统一身份认证登录请求失败：${e.message ?? e.type.name}');
    }

    final location = loginResp.headers.value('location') ?? '';
    final ticket = Uri.tryParse(location)?.queryParameters['ticket'] ?? '';
    if (ticket.isEmpty) {
      throw KlkjuAuthException(_casErrorText(loginResp.data.toString()));
    }

    // 4. 回执是个 JWT，里面的 idToken 才是教务要的 userToken
    final idToken = _extractIdToken(ticket);
    if (idToken == null) {
      throw KlkjuException('统一身份认证未返回 idToken');
    }
    return idToken;
  }

  static String? _extractIdToken(String ticket) {
    final parts = ticket.split('.');
    if (parts.length != 3) return null;
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (payload is! Map) return null;
      final idToken = payload['idToken'];
      if (idToken is String && idToken.isNotEmpty) return idToken;
      if (payload.containsKey('ATTR_userNo') ||
          payload.containsKey('ATTR_accountName')) {
        return ticket;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static String _casErrorText(String html) {
    if (html.contains('锁定')) {
      return '账号已被锁定，请稍后再试或到学校统一身份认证找回密码';
    }
    if (html.contains('验证码')) {
      return '统一身份认证要求输入图形验证码，请先在网页端登录一次';
    }
    if (html.contains('密码错误') ||
        html.contains('密码不正确') ||
        html.contains('用户名或密码')) {
      return '学号或密码不正确';
    }
    if (html.contains('不存在')) {
      return '账号不存在';
    }
    return '学号或密码不正确（统一身份认证未通过）';
  }

  Future<void> logout() async {
    api.token = '';
    await pref.remove(pref.Preference.klkjuToken);
    await pref.remove(pref.Preference.klkjuSecret);
    await pref.remove(pref.Preference.klkjuIdToken);
    await pref.remove(pref.Preference.ecardAccessToken);
    await pref.remove(pref.Preference.ecardAccessTokenExpire);
  }

  // ---------------- 学期 ----------------

  /// 取学期列表：优先接口，失败时使用本地缓存，再退到内置兜底学期。
  Future<List<KlkjuSemester>> fetchSemesters() async {
    _syncAuthFromPreference();
    try {
      final response = await _postWithRelogin('/common/get-semester', {
        'biz_type_id': '1',
      });
      if (response.isSuccess) {
        final list = _parseSemesters(response.businessData);
        if (list.isNotEmpty) {
          await _writeSemesterCache(response.businessData);
          return list;
        }
      }
      log.warning(
        '[KlkjuSession][fetchSemesters] '
        'err=${response.errCode} ${response.errMsg}',
      );
    } catch (e, s) {
      log.handle(e, s, '[KlkjuSession][fetchSemesters]');
    }
    final cached = _readSemesterCache();
    if (cached.isNotEmpty) return cached;
    return [KlkjuSemester.fallback(DateTime.now())];
  }

  Future<void> _writeSemesterCache(dynamic raw) async {
    try {
      await _semesterCacheFile.writeAsString(jsonEncode(raw));
    } catch (_) {}
  }

  List<KlkjuSemester> _readSemesterCache() {
    try {
      if (!_semesterCacheFile.existsSync()) return const [];
      return _parseSemesters(
        jsonDecode(_semesterCacheFile.readAsStringSync()),
      );
    } catch (_) {
      return const [];
    }
  }

  List<KlkjuSemester> _parseSemesters(dynamic raw) {
    final maps = _asMapList(raw);
    final today = DateTime.now();
    // 真实返回：{cur_semester_id: "2", semesters: [{code: "2026-2027-1", id: "2", ...}]}
    final curId = raw is Map
        ? _firstString(
            Map<String, dynamic>.from(raw),
            ['cur_semester_id', 'curSemesterId'],
          )
        : '';
    final result = <KlkjuSemester>[];
    for (final map in maps) {
      final id = _firstString(map, ['semester_id', 'id', 'semesterId']);
      // 优先用 code（如 2026-2027-1）做展示名；旧结构退到 name
      final name = _firstString(map, [
        'code',
        'semester_name',
        'name',
        'semesterName',
        'title',
        'semester',
      ]);
      final startRaw = _firstString(map, [
        'start_date',
        'startDate',
        'begin_date',
        'beginDate',
        'ks_date',
      ]);
      final endRaw = _firstString(map, [
        'end_date',
        'endDate',
        'endDateStr',
        'js_date',
      ]);
      if (id.isEmpty && name.isEmpty) continue;
      final start = DateTime.tryParse(startRaw) ?? DateTime(2026, 8, 31);
      int weeks =
          int.tryParse(
            _firstString(map, [
              'total_weeks',
              'totalWeeks',
              'weeks',
              'week_num',
            ]),
          ) ??
          0;
      final end = DateTime.tryParse(endRaw);
      if (weeks <= 0 && end != null) {
        weeks = (end.difference(start).inDays + 1) ~/ 7;
      }
      if (weeks <= 0) weeks = 20;
      final isCurrent = curId.isNotEmpty
          ? id == curId
          : !today.isBefore(start) &&
                today.isBefore(start.add(Duration(days: weeks * 7)));
      result.add(
        KlkjuSemester(
          id: id.isEmpty ? '0' : id,
          name: name.isEmpty ? '学期$id' : name,
          startDate: start,
          totalWeeks: weeks,
          isCurrent: isCurrent,
        ),
      );
    }
    return result;
  }

  static String _firstString(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final value = map[key];
      if (value != null && value.toString().isNotEmpty) return value.toString();
    }
    return '';
  }

  static List<Map<String, dynamic>> _asMapList(dynamic raw) {
    dynamic target = raw;
    if (target is Map) {
      for (final key in ['rows', 'list', 'semesters', 'data', 'records']) {
        if (target[key] is List) {
          target = target[key];
          break;
        }
      }
    }
    if (target is! List) return const [];
    return target.whereType<Map>().map(Map<String, dynamic>.from).toList();
  }

  // ---------------- 成绩 ----------------

  /// 取一个学期的成绩：`/student/exam/grade/get-grades`。
  Future<KlkjuGrades> fetchGrades(KlkjuSemester semester) async {
    _syncAuthFromPreference();
    final response = await _postWithRelogin('/student/exam/grade/get-grades', {
      'biz_type_id': '1',
      'semester_id': semester.id,
    });
    if (!response.isSuccess) {
      if (_looksLikeAuthError(response.errCode, response.errMsg)) {
        throw KlkjuAuthException('登录已失效，请重新登录', code: response.errCode);
      }
      throw KlkjuException(
        response.errMsg.isEmpty ? '获取成绩失败' : response.errMsg,
        code: response.errCode,
      );
    }
    final parsed = KlkjuGrades.fromJson(response.businessData);
    // 实测（2026-12-27）：成绩接口会忽略 semester_id，一次返回全部学期的成绩。
    // 逐学期调用时必须按请求的学期过滤，否则同一门课会在「所有学期」里重复出现。
    final matched = parsed.semesterLessons
        .where(
          (s) =>
              (s.code.isNotEmpty && s.code == semester.name) ||
              (s.id.isNotEmpty && s.id == semester.id),
        )
        .toList();
    if (matched.isEmpty && parsed.semesterLessons.isNotEmpty) {
      // 返回里没有学期标识时不硬过滤，保留全部（交给页面去重）
      return parsed;
    }
    return KlkjuGrades(
      lookGrades: parsed.lookGrades,
      semesterLessons: matched,
      totalCredits: parsed.totalCredits,
      totalGp: parsed.totalGp,
    );
  }

  // ---------------- 培养方案 / 计划完成情况 ----------------

  /// 取培养方案：`/student/course/plan/my-plan`。
  Future<KlkjuPlan> fetchPlan() async {
    _syncAuthFromPreference();
    final response = await _postWithRelogin('/student/course/plan/my-plan', {
      'biz_type_id': '1',
    });
    if (!response.isSuccess) {
      if (_looksLikeAuthError(response.errCode, response.errMsg)) {
        throw KlkjuAuthException('登录已失效，请重新登录', code: response.errCode);
      }
      throw KlkjuException(
        response.errMsg.isEmpty ? '获取培养方案失败' : response.errMsg,
        code: response.errCode,
      );
    }
    return KlkjuPlan.fromJson(response.businessData);
  }

  /// 取计划完成情况：
  /// `/student/course/plan/completion/my-plan-completion`。
  Future<KlkjuPlanCompletion> fetchPlanCompletion() async {
    _syncAuthFromPreference();
    final response = await _postWithRelogin(
      '/student/course/plan/completion/my-plan-completion',
      {'biz_type_id': '1'},
    );
    if (!response.isSuccess) {
      if (_looksLikeAuthError(response.errCode, response.errMsg)) {
        throw KlkjuAuthException('登录已失效，请重新登录', code: response.errCode);
      }
      throw KlkjuException(
        response.errMsg.isEmpty ? '获取计划完成情况失败' : response.errMsg,
        code: response.errCode,
      );
    }
    return KlkjuPlanCompletion.fromJson(response.businessData);
  }

  // ---------------- 课表 ----------------

  bool get isCacheExist => _classCacheFile.existsSync();

  void deleteCache() {
    if (_classCacheFile.existsSync()) {
      _classCacheFile.deleteSync();
    }
  }

  (DateTime, ClassTableData)? getCache() {
    try {
      final data = ClassTableData.fromJson(
        jsonDecode(_classCacheFile.readAsStringSync()),
      );
      return (_classCacheFile.lastModifiedSync(), data);
    } catch (e, s) {
      log.handle(e, s, '[KlkjuSession][getCache]');
      return null;
    }
  }

  Future<void> _writeCache(ClassTableData data) async {
    await _classCacheFile.writeAsString(jsonEncode(data.toJson()));
  }

  /// 拉取整个学期的课表并转成 [ClassTableData]。
  Future<FetchResult<ClassTableData>> getClassTable(
    KlkjuSemester semester, {
    void Function(int done, int total)? onProgress,
  }  ) {
    return _classTableFlight.run(() async {
      _syncAuthFromPreference();
      try {
        final data = await fetchClassTable(semester, onProgress: onProgress);
        final fetchTime = DateTime.now();
        await _writeCache(data);
        return FetchResult.fresh(fetchTime: fetchTime, data: data);
      } catch (e, s) {
        log.handle(e, s, '[KlkjuSession][getClassTable]');
        // 登录失效时不拿旧缓存顶着，让界面把用户送回登录页
        if (e is KlkjuAuthException) rethrow;
        final cache = getCache();
        if (cache != null) {
          return FetchResult.cache(
            fetchTime: cache.$1,
            data: cache.$2,
            cacheHint: ClasstableCacheHint.networkFailed,
          );
        }
        rethrow;
      }
    });
  }

  Future<ClassTableData> fetchClassTable(
    KlkjuSemester semester, {
    void Function(int done, int total)? onProgress,
  }) async {
    final total = semester.totalWeeks;
    final rows = <KlkjuCourseRow>[];
    final done = <int>{};

    // 每周请求一次（周一到周日），并发 4 个，失败重试 2 次
    final pending = List<int>.generate(total, (i) => i);
    Future<void> worker() async {
      while (pending.isNotEmpty) {
        final weekIndex = pending.removeAt(0);
        final start = semester.startDate.add(Duration(days: 7 * weekIndex));
        final weekRows = await _fetchWeekWithRetry(semester.id, start);
        rows.addAll(weekRows);
        done.add(weekIndex);
        onProgress?.call(done.length, total);
      }
    }

    await Future.wait([for (var i = 0; i < 4 && i < total; i++) worker()]);

    return buildClassTableDataFromRows(
      rows,
      semesterCode: semester.name,
      termStartDay: semester.termStartDay,
      semesterLength: total,
    );
  }

  Future<List<KlkjuCourseRow>> _fetchWeekWithRetry(
    String semesterId,
    DateTime weekStart,
  ) async {
    Object? lastError;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        return await _fetchWeek(semesterId, weekStart);
      } on KlkjuAuthException {
        rethrow;
      } catch (e) {
        lastError = e;
        await Future.delayed(Duration(milliseconds: 400 * (attempt + 1)));
      }
    }
    throw lastError ?? KlkjuException('拉取课表失败');
  }

  Future<List<KlkjuCourseRow>> _fetchWeek(
    String semesterId,
    DateTime weekStart,
  ) async {
    final end = weekStart.add(const Duration(days: 6));
    final response = await _postWithRelogin(
      '/student/course/schedule/get-course-tables',
      {
        'biz_type_id': '1',
        'semester_id': semesterId,
        'start_date': _formatDate(weekStart),
        'end_date': _formatDate(end),
      },
    );
    if (!response.isSuccess) {
      if (_looksLikeAuthError(response.errCode, response.errMsg)) {
        throw KlkjuAuthException(
          '登录已失效，请重新登录',
          code: response.errCode,
        );
      }
      throw KlkjuException(
        response.errMsg.isEmpty ? '拉取课表失败' : response.errMsg,
        code: response.errCode,
      );
    }
    final list = _asMapList(response.businessData);
    return list.map(KlkjuCourseRow.fromJson).toList();
  }

  bool _looksLikeAuthError(String code, String message) {
    // 网关会话过期时可能直接返回空响应（HTTP 200、无 body），这时 err_code / err_msg 都为空
    if (code.isEmpty && message.isEmpty) return true;
    final text = '$code $message'.toLowerCase();
    return text.contains('token') ||
        text.contains('登录') ||
        text.contains('未授权') ||
        code == '03001' ||
        code == '04001';
  }

  static String _formatDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}
