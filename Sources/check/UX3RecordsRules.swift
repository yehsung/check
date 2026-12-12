import CheckCore
import SwiftUI

// 맥 셋째 판 decl-05 — 내 기록(지난주 회고 · 근무 리듬 · 12주 잔디) 덜어 내기의 글 · 작은 부품.
// 그리는 자리는 `InsightsPanel`(CheckMenuView.swift). 판정 글은 시험이 값으로 묻는다.

/// 12주 잔디 한 자리에 무엇을 보일까(머리 오른쪽 [근무|AI 토큰] — decl-05 3).
enum InsightsGrassKind: String, CaseIterable, Sendable {
    case work
    case token

    var title: String {
        switch self {
        case .work: return "근무"
        case .token: return "AI 토큰"
        }
    }

    /// 잔디 범례('적게 ■■■■ 많이')를 옮긴 말풍선. AI 토큰은 하루 경계 안내(`tokenDayAxisNote`)도 여기 — 옛 토큰 잔디 제목 말풍선.
    static func legendHelp(_ kind: InsightsGrassKind) -> String {
        let legend = "옅을수록 적게 · 진할수록 많이"
        switch kind {
        case .work: return legend
        case .token: return legend + "\n" + TokenUsageMonthly.tokenDayAxisNote
        }
    }
}

/// 근무 리듬 아래 한 줄 — 가장 활발한 시간만(decl-05 2). 그 주 총 시간은 회고 카드 · 머리 '이번 주'가 말한다.
/// 기록이 없으면 지금 글 그대로('이번 주 기록이 아직 없어요' · '이 주는 기록이 없어요' — 폰과 같은 `WorkRhythmWeekText`).
enum InsightsRhythmCaption {
    static func text(_ heatmap: WorkRhythmHeatmap, offset: Int) -> String {
        guard heatmap.totalSeconds > 0 else { return WorkRhythmWeekText.caption(heatmap, offset: offset) }
        let names = ["월", "화", "수", "목", "금", "토", "일"]
        guard let peak = heatmap.peakSlot, names.indices.contains(peak.day) else { return "" }
        return "가장 활발한 시간: \(names[peak.day])요일 \(peak.hour)시"
    }
}

/// [근무|AI 토큰] 두 칸 고르기(지금 테마 색만 — 고른 칸 파랑 글 · 파랑 옅은 바탕 · 파랑 테).
struct InsightsGrassPicker: View {
    let selection: InsightsGrassKind
    let onPick: (InsightsGrassKind) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(InsightsGrassKind.allCases, id: \.self) { kind in
                let on = kind == selection
                Button {
                    onPick(kind)
                } label: {
                    Text(kind.title)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(on ? CheckTheme.accent : CheckTheme.secondaryText)
                        .padding(.horizontal, 9)
                        .frame(height: 20)
                        .background(
                            Capsule()
                                .fill(on ? CheckTheme.accent.opacity(0.16) : Color.clear)
                                .overlay(Capsule().stroke(on ? CheckTheme.accent.opacity(0.7) : Color.clear, lineWidth: 1))
                        )
                        .contentShape(Capsule())
                        .fixedSize()
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
        .padding(2)
        .background(Capsule().stroke(CheckTheme.border, lineWidth: 1))
    }
}
