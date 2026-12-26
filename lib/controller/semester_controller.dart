// Copyright 2026 Traintime PDA Authours, originally by BenderBlog Rodriguez.
// SPDX-License-Identifier: MPL-2.0
//
// 学期控制器（昆仑）：从昆仑教务接口取学期列表与当前学期。

import 'package:signals/signals.dart';
import 'package:watermeter/repository/klkju/klkju_models.dart';
import 'package:watermeter/repository/klkju/klkju_session.dart';
import 'package:watermeter/repository/logger.dart';
import 'package:watermeter/repository/preference.dart' as pref;

class SemesterSyncEvent {
  final String oldSemester;
  final String remoteSemester;
  final String effectiveSemester;
  final bool didChange;
  final bool isUserDefinedSemester;

  const SemesterSyncEvent({
    required this.oldSemester,
    required this.remoteSemester,
    required this.effectiveSemester,
    required this.didChange,
    required this.isUserDefinedSemester,
  });
}

class SemesterSyncResult {
  final String localSemester;
  final String remoteSemester;
  final String effectiveSemester;
  final bool didChange;
  final bool isUserDefinedSemester;

  const SemesterSyncResult({
    required this.localSemester,
    required this.remoteSemester,
    required this.effectiveSemester,
    required this.didChange,
    required this.isUserDefinedSemester,
  });
}

class SemesterController {
  static final SemesterController i = SemesterController._();
  final KlkjuSession session = KlkjuSession();
  SemesterController._();

  final semesterSignal = signal(
    pref.getString(pref.Preference.currentSemester),
    options: SignalOptions(name: "SemesterSignal"),
  );

  final semesterSyncEventSignal = signal<SemesterSyncEvent?>(
    null,
    options: SignalOptions(name: "SemesterSyncEventSignal"),
  );

  /// 接口返回的学期列表（含兜底学期）
  final semesterListSignal = signal<List<KlkjuSemester>>(const []);

  /// 当前生效的学期对象（供课表拉取使用）
  KlkjuSemester get currentSemester {
    final code = semesterSignal.value;
    final list = semesterListSignal.value;
    for (final semester in list) {
      if (semester.name == code) return semester;
    }
    if (list.isNotEmpty) return _pickCurrent(list);
    final fallback = KlkjuSemester.fallback(DateTime.now());
    for (final semester in _fallbackList) {
      if (semester.name == code) return semester;
    }
    return fallback;
  }

  List<KlkjuSemester> get _fallbackList => [
    KlkjuSemester.fallback(DateTime.now()),
  ];

  KlkjuSemester _pickCurrent(List<KlkjuSemester> list) {
    for (final semester in list) {
      if (semester.isCurrent) return semester;
    }
    final sorted = [...list]
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
    return sorted.last;
  }

  int _semesterOrder(String semesterCode) {
    if (semesterCode.isEmpty) return -1;
    try {
      return pref.parseSemesterCodeToInt(semesterCode);
    } catch (_) {
      return -1;
    }
  }

  String _latestSemester(String a, String b) {
    return _semesterOrder(a) >= _semesterOrder(b) ? a : b;
  }

  Future<String> fetchRemoteSemester() async {
    final list = await session.fetchSemesters();
    semesterListSignal.value = list;
    return _pickCurrent(list).name;
  }

  Future<SemesterSyncResult> _syncSemester({String? preferredSemester}) async {
    final localSemester = semesterSignal.value;
    final remoteSemester = await fetchRemoteSemester();
    final preferred = preferredSemester != null && preferredSemester.isNotEmpty
        ? preferredSemester
        : localSemester;
    final effectiveSemester = _latestSemester(remoteSemester, preferred);
    final didChange = effectiveSemester != localSemester;
    final isUserDefinedSemester = effectiveSemester != remoteSemester;

    await pref.setString(pref.Preference.currentSemester, effectiveSemester);
    await pref.setBool(
      pref.Preference.isUserDefinedSemester,
      isUserDefinedSemester,
    );
    semesterSignal.value = effectiveSemester;
    semesterSyncEventSignal.value = SemesterSyncEvent(
      oldSemester: localSemester,
      remoteSemester: remoteSemester,
      effectiveSemester: effectiveSemester,
      didChange: didChange,
      isUserDefinedSemester: isUserDefinedSemester,
    );

    log.info(
      "[SemesterController][_syncSemester] "
      "local=$localSemester remote=$remoteSemester "
      "preferred=$preferred effective=$effectiveSemester "
      "changed=$didChange userDefined=$isUserDefinedSemester.",
    );

    return SemesterSyncResult(
      localSemester: localSemester,
      remoteSemester: remoteSemester,
      effectiveSemester: effectiveSemester,
      didChange: didChange,
      isUserDefinedSemester: isUserDefinedSemester,
    );
  }

  /// Directly set the semester locally without any network request.
  /// Used by the semester switch dialog for manual user selection.
  Future<bool> setSemesterDirectly(String semester) async {
    final localSemester = semesterSignal.value;
    final didChange = semester != localSemester;

    await pref.setString(pref.Preference.currentSemester, semester);
    await pref.setBool(pref.Preference.isUserDefinedSemester, true);
    semesterSignal.value = semester;
    semesterSyncEventSignal.value = SemesterSyncEvent(
      oldSemester: localSemester,
      remoteSemester: semester,
      effectiveSemester: semester,
      didChange: didChange,
      isUserDefinedSemester: true,
    );

    log.info(
      "[SemesterController][setSemesterDirectly] "
      "local=$localSemester new=$semester changed=$didChange.",
    );

    return didChange;
  }

  Future<void> refreshSemesterInfo() async {
    await _syncSemester();
  }

  Future<SemesterSyncResult> switchSemester(String preferredSemester) async {
    return _syncSemester(preferredSemester: preferredSemester);
  }
}
