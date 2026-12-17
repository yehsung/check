import CoreGraphics

package enum AingRankRowMetrics {
    /// 얼굴(C17 크기 계단 40 — 목록 · 순위).
    package static let faceSize: CGFloat = 40
    /// 줄 높이(두 줄 56).
    package static let minHeight: CGFloat = 56
    /// 구분선 시작 = 좌 16 + 숫자 16 + 12 + 얼굴 40 + 12(css:152 `.rk+.rk::before{left:96px}`).
    package static let dividerInset: CGFloat = 96
    /// 순위 숫자 칸 폭.
    package static let rankWidth: CGFloat = 16
}

#if os(iOS)
import SwiftUI

// 정본: .claude/mobile-design-1207/spec/COMPONENTS.md C16 순위 줄 · 시안 mock/a/row.html css:180-191 · 안드로이드 `AingRankKit.kt`(423a5c63).
//
// 〔새 디자인 2단계 · 그룹 화면〕 순위 줄 한 벌. 그룹 화면 '이번 주 순위'가 처음 쓰고, 3단계 순위 탭이 같은 줄로 옮겨 온다
// (C16 '합칠 한 벌' — 메달 원 없이 1~3위 = accent 숫자, 대표-06).


/// 순위 줄(C16): 최소 56 · 좌우 16 · 사이 12 · 순위 숫자 폭 16 가운데 15/600(1~3위 `accent`, 나머지 `label3Text`) · 얼굴 40 ·
/// 이름 16/500 + '나' 딱지(C06 작은 꼴) · 아래 상태(`status`) · 오른쪽 값 17/500 고정폭 · 내 줄 바탕 `mineHighlight`.
/// `rank` 가 nil 이면 숫자 칸을 비운다(근무를 숨긴 내 줄). 줄은 한 문장(`spoken`)으로 읽힌다.
/// 구분선은 부르는 쪽이 고른다(내 줄 위아래는 숨김 — css:191).
package struct AingRankRow<Face: View, Status: View>: View {
    private let rank: Int?
    private let name: String
    private let value: String?
    private let isMine: Bool
    private let mineLabel: String?
    private let showsDivider: Bool
    private let spoken: String
    private let face: Face
    private let status: Status

    package init(
        rank: Int?,
        name: String,
        value: String?,
        isMine: Bool = false,
        mineLabel: String? = nil,
        showsDivider: Bool,
        spoken: String,
        @ViewBuilder face: () -> Face,
        @ViewBuilder status: () -> Status
    ) {
        self.rank = rank
        self.name = name
        self.value = value
        self.isMine = isMine
        self.mineLabel = mineLabel
        self.showsDivider = showsDivider
        self.spoken = spoken
        self.face = face()
        self.status = status()
    }

    package var body: some View {
        GroupRow(
            divider: showsDivider ? .inset(AingRankRowMetrics.dividerInset) : .none,
            minHeight: AingRankRowMetrics.minHeight,
            padding: EdgeInsets(top: 8, leading: MobileTheme.cardPadding, bottom: 8, trailing: MobileTheme.cardPadding),
            isHighlighted: isMine
        ) {
            Text(rank.map(String.init) ?? "")
                .font(MobileTheme.type15Strong.monospacedDigit())
                .foregroundStyle(rank.map { (1...3).contains($0) } == true ? MobileTheme.accent : MobileTheme.label3Text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: AingRankRowMetrics.rankWidth)
            face
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(MobileTheme.type16)
                        .foregroundStyle(MobileTheme.label)
                        .lineLimit(1)
                    if let mineLabel {
                        AingChip(text: mineLabel, tint: MobileTheme.accent, size: .small)
                    }
                }
                status
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let value {
                Text(value)
                    .font(MobileTheme.type17Num.monospacedDigit())
                    .foregroundStyle(MobileTheme.label)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(spoken))
    }
}

/// 순위 줄 아래 상태 한 줄(C16 css:186-188): 13/500 · 점이 있으면 6 + 같은 색.
package struct AingRankStatus: View {
    private let text: String
    private let color: Color
    private let dot: Bool

    package init(_ text: String, color: Color, dot: Bool = false) {
        self.text = text
        self.color = color
        self.dot = dot
    }

    package var body: some View {
        HStack(spacing: 5) {
            if dot { Circle().fill(color).frame(width: 6, height: 6) }
            Text(text)
                .font(MobileTheme.type13)
                .foregroundStyle(color)
                .lineLimit(1)
        }
        .frame(minHeight: 17)
    }
}
#endif
