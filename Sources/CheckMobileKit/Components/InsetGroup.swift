#if os(iOS)
import CheckMobileShared
import SwiftUI

// 목록은 카드마다 한 장이 아니라 **묶음 한 장 안의 줄**(새 디자인 C09). 구분선은 1pt `separator` · 글자 시작점부터(기호·얼굴 뒤 — 50).

/// 묶음 목록 카드(반지름 24 · surface · 1pt 테 + 위 빛 · 넘치는 것 둥글게 잘라냄 · 좌우 바깥 여백은 부르는 쪽이 `MobileTheme.sideMargin`).
/// 줄 사이 구분선은 `GroupRow` 가 긋는다.
///
///     InsetGroup {
///         GroupRow(divider: .inset(52)) { … }
///         GroupRow(divider: .none) { … }       // 마지막 행
///     }
package struct InsetGroup<Content: View>: View {
    private let content: Content

    package init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: MobileTheme.radiusCard, style: .continuous).fill(MobileTheme.surface))
        .clipShape(RoundedRectangle(cornerRadius: MobileTheme.radiusCard, style: .continuous))
        .aingEdge(RoundedRectangle(cornerRadius: MobileTheme.radiusCard, style: .continuous))
    }
}

/// 묶음 안 한 줄(최소 50pt · 좌우 16 · 위아래 8 — 새 디자인 C09). 아래 구분선은 `divider` 로 — 마지막 줄은 `.none`.
package struct GroupRow<Content: View>: View {
    package enum Divider: Equatable, Sendable {
        case none
        /// 행 왼쪽에서 이만큼 떨어진 곳(= 글자 시작점)부터. 16 = 기호 없는 행.
        case inset(CGFloat)
    }

    private let divider: Divider
    private let minHeight: CGFloat
    private let padding: EdgeInsets
    private let isHighlighted: Bool
    private let content: Content
    @Environment(\.displayScale) private var displayScale

    /// - Parameters:
    ///   - isHighlighted: 내 줄(`mineHighlight` — 강조 6~7%).
    package init(
        divider: Divider = .inset(MobileTheme.cardPadding),
        minHeight: CGFloat = MobileTheme.rowHeight,
        padding: EdgeInsets = EdgeInsets(top: 8, leading: MobileTheme.cardPadding, bottom: 8, trailing: MobileTheme.cardPadding),
        isHighlighted: Bool = false,
        @ViewBuilder content: () -> Content
    ) {
        self.divider = divider
        self.minHeight = minHeight
        self.padding = padding
        self.isHighlighted = isHighlighted
        self.content = content()
    }

    package var body: some View {
        HStack(alignment: .center, spacing: MobileTheme.space3) {
            content
        }
        .padding(padding)
        .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
        .background(isHighlighted ? MobileTheme.mineHighlight : Color.clear)
        .overlay(alignment: .bottom) {
            if case .inset(let leading) = divider {
                Rectangle()
                    .fill(MobileTheme.separator)
                    .frame(height: max(MobileTheme.hairline, 1 / max(displayScale, 1)))
                    .padding(.leading, leading)
            }
        }
    }
}

/// 섹션 머리(새 디자인 C10): 제목 13 / 600 `label2` + 오른쪽 보조 글자(13 / 500 `label3Text`) 또는 동작(13 / 600 `accent` · 누르는 높이 44).
/// 글 시작 20(바깥 4) · 위 24 · 아래 8 은 `padded` 로 켠다(카드 안에서 쓰면 끈다).
package struct SectionHeader: View {
    package enum Trailing {
        case none
        /// 보조 글자("남은 4개" · "3/6 보유").
        case text(String)
        /// 링크 버튼("전체 보기").
        case action(String, () -> Void)
    }

    private let title: String
    private let trailing: Trailing
    private let padded: Bool

    package init(_ title: String, trailing: Trailing = .none, padded: Bool = false) {
        self.title = title
        self.trailing = trailing
        self.padded = padded
    }

    /// 예전 모양(제목 + 오른쪽 버튼) — 기존 화면 호환.
    package init(_ title: String, actionTitle: String?, action: (() -> Void)?) {
        self.title = title
        if let actionTitle, let action {
            self.trailing = .action(actionTitle, action)
        } else {
            self.trailing = .none
        }
        self.padded = false
    }

    package var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(MobileTheme.sectionTitle)
                .foregroundStyle(MobileTheme.label2)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            switch trailing {
            case .none:
                EmptyView()
            case .text(let text):
                Text(text)
                    .font(MobileTheme.type13)
                    .monospacedDigit()
                    .foregroundStyle(MobileTheme.label3Text)
            case .action(let label, let action):
                Button(label, action: action)
                    .font(MobileTheme.type13Strong)
                    .foregroundStyle(MobileTheme.accent)
                    .frame(minHeight: AingButtonMetrics.minimumTarget)
                    .contentShape(Rectangle())
            }
        }
        .padding(.horizontal, padded ? MobileTheme.titleMargin - MobileTheme.sideMargin : 0)
        .padding(.top, padded ? 24 : 0)
        .padding(.bottom, padded ? 8 : 0)
    }
}

/// 섹션 머리 + **오른쪽에 아무 뷰**(게임 고르기 메뉴 알약 · 달 넘기기 · 잔량 칩). `SectionHeader.Trailing` 은 글자·링크만 받아
/// 순위 탭이 자기 것을 따로 만들었다 — 통합 때 승격했다. 접근성 글자 크기에서는 부속을 아래 줄로 내린다(가로로 몰면 제목이 꺾인다).
package struct SectionHeaderBar<Trailing: View>: View {
    private let title: String
    private let topPadding: CGFloat
    private let trailing: Trailing
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    package init(_ title: String, topPadding: CGFloat = 24, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.topPadding = topPadding
        self.trailing = trailing()
    }

    package var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    titleText
                    trailing
                }
            } else {
                HStack(alignment: .center, spacing: 8) {
                    titleText
                    Spacer(minLength: 8)
                    trailing
                }
            }
        }
        .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
        .padding(.top, topPadding)
        .padding(.bottom, 8)
    }

    private var titleText: some View {
        Text(title)
            .font(MobileTheme.sectionTitle)
            .foregroundStyle(MobileTheme.label2)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 진행 막대(높이 6 · 얇게 4 · 트랙 `fill`). `.accent` 진행(미달) · `.gauge` '우리 팀' 게이지(그라디언트) · `.done` 달성(초록) · `.ai` AI 토큰.
///
/// `floorOnly` = 이 숫자가 **등호가 아니라 하한**인가(AI 리밋의 `27% 이상`). 참이면 채움을 흐리게 그린다 —
/// 같은 길이의 바가 등호와 하한에서 똑같이 보이면 글자의 "이상"을 읽지 못한 사람에게 바가 거짓말을 한다.
/// 맥 `AILimitBar` · 위젯 `AingWidgetBar` 와 **같은 값**을 쓴다(`AILimitFloorFill`).
package struct ProgressBar: View {
    /// `muted` = 〔새 디자인 C16〕 순위 남의 줄 막대(`label3` — 내 것 · 달성은 `accent`, 그라데이션 없음).
    package enum Style: String, CaseIterable, Sendable { case accent, gauge, done, ai, muted }

    private let fraction: Double
    private let style: Style
    private let thin: Bool
    private let floorOnly: Bool
    /// 높이를 따로 정할 때(〔R49〕 순위 리그 줄 5 — 시안 §1-4). nil 이면 thin 4 · 보통 6.
    private let height: CGFloat?

    package init(_ fraction: Double, style: Style = .accent, thin: Bool = false, floorOnly: Bool = false, height: CGFloat? = nil) {
        self.fraction = ProgressBarRule.clamped(fraction)
        self.style = style
        self.thin = thin
        self.floorOnly = floorOnly
        self.height = height
    }

    package var body: some View {
        let height: CGFloat = self.height ?? (thin ? 4 : 6)
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(MobileTheme.fill)
                if fraction > 0 {
                    Capsule()
                        .fill(fillStyle)
                        .opacity(AILimitFloorFill.opacity(floorOnly: floorOnly))
                        .frame(width: max(height, proxy.size.width * fraction))
                }
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityValue(Text("\(Int((fraction * 100).rounded()))%"))
    }

    private var fillStyle: AnyShapeStyle {
        switch style {
        case .accent: return AnyShapeStyle(MobileTheme.accent)
        case .gauge: return AnyShapeStyle(MobileTheme.gaugeGradient)
        case .done: return AnyShapeStyle(MobileTheme.workingDot)
        case .ai: return AnyShapeStyle(MobileTheme.aiToken)
        case .muted: return AnyShapeStyle(MobileTheme.label3)
        }
    }
}
#endif
