#if os(iOS)
import CheckCore
import CheckMobileShared
import SwiftUI
import WidgetKit

// MARK: - 〔1.0.27 · A10 · 대표 #d_nCq1boJMwepR〕 잠금 화면 위젯(뷰)
//
// '내 오늘' — 네모(accessoryRectangular) · 동그라미(accessoryCircular, 이번 주 목표 % 고리) · 한 줄(accessoryInline, 날짜 옆).
// '지금 근무 중' — 동그라미(지금 탭에서 고른 그룹의 근무 중 수).
// 잠금 화면은 색이 빠진 한 빛깔로 그려진다 — 색 없이 `.primary` · `.secondary` 단계와 고리만. %는 동그라미에만 둔다.
// 값 · 글은 `AingLockWidgetModel.swift`(테스트 대상)에서 온다.

/// 잠금 화면 크기인가 — 껍데기(`AingWidgetContainer`)가 홈 화면 배경 대신 빈 배경을 깐다.
extension WidgetFamily {
    var isAingAccessory: Bool {
        switch self {
        case .accessoryCircular, .accessoryRectangular, .accessoryInline: return true
        default: return false
        }
    }
}

/// '내 오늘' 의 잠금 화면 세 크기를 가른다.
struct AingLockMyTodayContent: View {
    let entry: AingWidgetEntry
    let family: WidgetFamily

    var body: some View {
        let me = AingLockModel.me(snapshot: entry.snapshot, at: entry.date)
        switch family {
        case .accessoryCircular: AingLockGoalCircular(me: me)
        case .accessoryInline: AingLockMyTodayInline(me: me)
        default: AingLockMyTodayRectangular(me: me, date: entry.date, emptyText: emptyText)
        }
    }

    /// 나를 그릴 수 없을 때 네모 둘째 줄 — 홈 위젯과 같은 글.
    private var emptyText: String {
        guard let snapshot = entry.snapshot else { return AingWidgetText.signedOut }
        if case .noTeam = AingWidgetMyTodayState(snapshot: snapshot, at: entry.date) {
            return AingWidgetText.noTeam(group: snapshot.groupWording == true)
        }
        return AingWidgetText.noData
    }
}

/// 네모: '오늘 · 근무 중'(근무 안 함이면 '오늘') / 오늘 시간(근무 중이면 흐르는 시계) / '이번 주 24.8/40시간'.
struct AingLockMyTodayRectangular: View {
    let me: AingWidgetMe?
    let date: Date
    let emptyText: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(AingLockText.header(ticking: me?.isTicking == true))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if let me {
                todayValue(me)
                Text(AingLockText.week(me.weekCaption))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            } else {
                Text(emptyText)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func todayValue(_ me: AingWidgetMe) -> some View {
        if let start = me.timerStart(at: date), let end = me.timerEnd(at: date) {
            // 〔1.0.27 · 5번〕 끝이 멈춤 때라 다음 칸을 기다리지 않고 거기서 선다.
            Text(timerInterval: start...end, countsDown: false)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .widgetAccentable()
        } else {
            Text(AingWidgetFormat.hoursMinutes(me.todaySeconds))
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .widgetAccentable()
        }
    }
}

/// 동그라미(내 오늘): 이번 주 목표 % 고리 · 가운데 '62%'. 목표가 없으면 고리 없이 '24.8' / '이번 주'. 모르면 '–'.
struct AingLockGoalCircular: View {
    let me: AingWidgetMe?

    var body: some View {
        if let me, me.hasGoal {
            Gauge(value: me.progress) {
                Text(AingLockText.weekUnit)
            } currentValueLabel: {
                Text("\(me.percent)%")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .widgetAccentable()
            .accessibilityLabel(AingLockText.goalSpoken(me.percent))
        } else {
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Text(me.map { AingWidgetFormat.hoursOneDecimal($0.weekSeconds) } ?? AingLockText.unknown)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(AingLockText.weekUnit)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 4)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// 한 줄(날짜 옆): '오늘 1:12'. 시스템이 한 줄로 자르고 글꼴을 정한다.
struct AingLockMyTodayInline: View {
    let me: AingWidgetMe?

    var body: some View {
        Text(AingLockText.inline(me?.todaySeconds))
    }
}

/// 동그라미(지금 근무 중): 사람 그림 / '4명' / '근무 중'. 낡았거나 모르면 '–'.
struct AingLockGroupWorkingCircular: View {
    let entry: AingWidgetEntry

    var body: some View {
        let count = AingLockModel.groupWorkingCount(snapshot: entry.snapshot, at: entry.date)
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 1) {
                Image(systemName: "person.2.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(count.map(AingLockText.people) ?? AingLockText.unknown)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .widgetAccentable()
                Text(AingLockText.working)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(AingLockText.workingSpoken(count))
    }
}
#endif
