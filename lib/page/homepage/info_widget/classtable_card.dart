// Copyright 2023-2025 BenderBlog Rodriguez and contributors
// Copyright 2025 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0
//
// 昆仑版主页「明日没有安排」课表卡：照搬旧版 XDYou 的版式与文案。
// 课表本身降为二级页面，点这张卡进入。

import 'package:material_ui/material_ui.dart';

import 'package:intl/intl.dart';
import 'package:signals/signals_flutter.dart';
import 'package:styled_widget/styled_widget.dart';
import 'package:watermeter/controller/classtable_controller.dart';
import 'package:watermeter/controller/global_timer_controller.dart';
import 'package:watermeter/controller/semester_controller.dart';
import 'package:watermeter/controller/week_swift_controller.dart';
import 'package:watermeter/model/home_arrangement.dart';
import 'package:watermeter/page/classtable/classtable.dart';
import 'package:watermeter/page/classtable/class_table_view/completed_class_style.dart';
import 'package:watermeter/page/homepage/home_card_padding.dart';
import 'package:watermeter/page/public_widget/context_extension.dart';
import 'package:watermeter/themes/color_seed.dart';
import 'package:watermeter/generated/translations.g.dart';

enum _ArrangementState { fetching, fetched, error, none }

class ClassTableCard extends StatelessWidget {
  const ClassTableCard({super.key});

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(
      builder: (context) {
        final controller = ClassTableController.i;
        // 让学期/周次偏移变化时也重新构建
        SemesterController.i.semesterSignal.value;
        WeekSwiftController.i.weekSwiftSignal.value;

        final updateTime = GlobalTimerController.i.currentTimeSignal.value;
        final isTomorrow =
            updateTime.hour * 60 + updateTime.minute > 21 * 60 + 25;
        final displayTime = isTomorrow
            ? updateTime.add(const Duration(days: 1))
            : updateTime;

        final state = controller.schoolClassTableStateSignal.value;
        final arrangementState = state.isLoading
            ? _ArrangementState.fetching
            : controller.hasValidClassInfo.value
            ? _ArrangementState.fetched
            : state.hasError
            ? _ArrangementState.error
            : _ArrangementState.none;

        final List<HomeArrangement> arrangements;
        if (isTomorrow) {
          arrangements = [
            ...controller.arrangementOfTomorrowComputedSignal.value,
          ]..sort();
        } else {
          arrangements = controller.arrangementOfTodayComputedSignal.value
              .where((e) => updateTime.isBefore(e.endTime))
              .toList()
            ..sort();
        }

        final currentWeek = controller.getCurrentWeek(displayTime);
        final semesterLength = controller
            .classTableComputedSignal
            .value
            .semesterLength;

        final emptyInfoText = switch (arrangementState) {
          _ArrangementState.fetching =>
            context.t.homepage.classTableCard.scheduleFetchingInfoText,
          _ArrangementState.error =>
            context.t.homepage.classTableCard.scheduleErrorInfoText,
          _ArrangementState.none =>
            context.t.homepage.classTableCard.scheduleNoneInfoText,
          _ArrangementState.fetched =>
            context.t.homepage.classTableCard.noArrangementInfoText,
        };

        return _ClassArrangementListCard(
          arrangements: arrangements,
          isTomorrow: isTomorrow,
          emptyInfoText: emptyInfoText,
          arrangementState: arrangementState,
          displayTime: displayTime,
          currentWeek: currentWeek,
          semesterLength: semesterLength,
        ).paddingDirectional(horizontal: 16, vertical: 8).withHomeCardStyle(
          context,
          onPressed: () => context.push(const ClasstableWindow()),
        );
      },
    );
  }
}

class _ClassArrangementListCard extends StatelessWidget {
  final List<HomeArrangement> arrangements;
  final bool isTomorrow;
  final String emptyInfoText;
  final _ArrangementState arrangementState;
  final DateTime displayTime;
  final int currentWeek;
  final int semesterLength;

  const _ClassArrangementListCard({
    required this.arrangements,
    required this.isTomorrow,
    required this.emptyInfoText,
    required this.arrangementState,
    required this.displayTime,
    required this.currentWeek,
    required this.semesterLength,
  });

  @override
  Widget build(BuildContext context) {
    return [
      [
        const Icon(Icons.calendar_month, size: 32),
        const SizedBox(width: 18),
        [
          DefaultTextStyle(
            style: TextStyle(
              fontSize: 20,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            child: Builder(
              builder: (context) {
                if (isTomorrow) {
                  if (arrangements.isEmpty) {
                    return Text(context.t.homepage.classTableCard.tomorrowNone);
                  }
                  return Text(
                    context.t.homepage.classTableCard.tomorrow(
                      remain: arrangements.length.toString(),
                    ),
                  );
                }
                if (arrangements.isEmpty) {
                  return Text(
                    context.t.homepage.classTableCard.todayFinished,
                  );
                }
                return Text(
                  context.t.homepage.classTableCard.today(
                    remain: arrangements.length.toString(),
                  ),
                );
              },
            ),
          ),
          DefaultTextStyle(
            style: TextStyle(
              fontSize: 14,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            child: Builder(
              builder: (context) {
                String timeString = DateFormat(
                  "MMMd",
                  Localizations.localeOf(context).toString(),
                ).format(displayTime);

                String weekString = DateFormat(
                  "E",
                  Localizations.localeOf(context).toString(),
                ).format(displayTime);

                String weekInfo =
                    currentWeek >= 0 && currentWeek < semesterLength
                    ? context.t.homepage.classTableCard.weekInfo(
                        weekinfo: "${currentWeek + 1}",
                      )
                    : context.t.homepage.classTableCard.onHoliday;

                String toShow = switch (arrangementState) {
                  _ArrangementState.fetched =>
                    "$timeString $weekString $weekInfo",
                  _ArrangementState.error => context.t.homepage.loadError,
                  _ => context.t.homepage.loading,
                };
                return Text(toShow);
              },
            ),
          ),
        ].toColumn(crossAxisAlignment: CrossAxisAlignment.start),
      ].toRow(),
      const SizedBox(height: 8),
      if (arrangements.isEmpty)
        Text(
              emptyInfoText,
              style: TextStyle(
                color: Theme.of(context).primaryColor,
                fontSize: 16,
              ),
            )
            .center()
            .padding(horizontal: 10, vertical: 8)
            .decorated(
              color: Theme.of(context).primaryColor.withValues(alpha: 0.125),
              borderRadius: const BorderRadius.all(Radius.circular(8)),
            )
            .width(double.infinity)
            .padding(vertical: 4)
      else
        [
          ...arrangements.asMap().entries.map(
            (entry) => _ClassArrangementListTile(
              arrangement: entry.value,
              colorIndex: entry.key,
            ),
          ),
        ].toColumn(),
    ].toColumn(crossAxisAlignment: CrossAxisAlignment.start);
  }
}

class _ClassArrangementListTile extends StatelessWidget {
  final HomeArrangement arrangement;
  final int colorIndex;
  const _ClassArrangementListTile({
    required this.arrangement,
    required this.colorIndex,
  });

  @override
  Widget build(BuildContext context) {
    final index = arrangement.colorIndex ?? colorIndex;
    final style = CompletedClassStyle.resolve(
      palette: colorList[index % colorList.length],
      isCompleted: false,
    );
    final color = style.textColor;
    final backgroundColor = style.innerColor.withValues(
      alpha: style.innerAlpha,
    );
    return [
          Container(
            width: 8,
            decoration: BoxDecoration(
              color: style.borderColor,
              borderRadius: const BorderRadius.all(Radius.circular(8)),
            ),
          ),
          const SizedBox(width: 8),
          [
                Text(
                  arrangement.name,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: color,
                  ),
                ),
                Builder(
                  builder: (context) {
                    String place =
                        arrangement.place ??
                        context.t.homepage.classTableCard.unknownPlace;
                    if (arrangement.seat != null) {
                      place += " ";
                      place += context.t.homepage.classTableCard.seat(
                        seatnum: arrangement.seat!,
                      );
                    }
                    return Text(
                      place,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    );
                  },
                ),
              ]
              .toColumn(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
              )
              .expanded(),
          [
            Text(
              "${arrangement.startTime.hour.toString().padLeft(2, '0')}:"
              "${arrangement.startTime.minute.toString().padLeft(2, '0')}",
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
            Text(
              "${arrangement.endTime.hour.toString().padLeft(2, '0')}:"
              "${arrangement.endTime.minute.toString().padLeft(2, '0')}",
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ].toColumn(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
          ),
        ]
        .toRow(crossAxisAlignment: CrossAxisAlignment.stretch)
        .parent(({required child}) => IntrinsicHeight(child: child))
        .padding(horizontal: 8, vertical: 6)
        .decorated(
          color: backgroundColor,
          borderRadius: const BorderRadius.all(Radius.circular(8)),
        )
        .padding(vertical: 4);
  }
}
