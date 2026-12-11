#if os(iOS)
import SwiftUI

/// 무대 카드(새 디자인 C18): 캐릭터가 카드 **뒤**에 선다 — 머리는 카드 위로 나오고 몸 아래쪽은 카드가 가린다. 받침 · 그림자 · 발밑 빛 없음.
/// 카드는 불투명 `surface` + 결 테(안드로이드 1차와 같은 판 — 흐린 몸 비침은 없다). 카드 안쪽 = 무대 판 `stagePadding` 20(위 18).
/// 자리 값은 `StagePlacement` · `StageSlotGeometry`(안드로이드 `CharacterStageCard` 와 같은 값). 캐릭터는 장식이라 말을 숨기고 손을 받지 않는다
/// (그림 칸 위쪽 투명한 자리가 위 줄의 단추를 가로채지 않게 — 안드로이드 `AingStage(interactive = false)` 와 같은 까닭).
package struct CharacterStageCard<Character: View, Content: View>: View {
    private let placement: StagePlacement
    private let extraTop: CGFloat
    private let padding: EdgeInsets
    private let character: Character
    private let content: Content

    /// - extraTop: 카드 위 여백에 더할 값(나 탭 +12 — 여우처럼 몸 상자 위로 귀가 솟는 캐릭터의 그림 칸이 머리줄 위로 넘지 않게, 안드로이드 stage2b 와 같은 값).
    /// - padding: 카드 안쪽(기본 = 무대 판 `stagePadding` 20 · 위 18 — 지금 탭. 나 탭은 16).
    package init(_ placement: StagePlacement, extraTop: CGFloat = 0, padding: EdgeInsets = CharacterStageCardDefaults.padding,
                 @ViewBuilder character: () -> Character, @ViewBuilder content: () -> Content) {
        self.placement = placement
        self.extraTop = extraTop
        self.padding = padding
        self.character = character()
        self.content = content()
    }

    package var body: some View {
        let shape = RoundedRectangle(cornerRadius: MobileTheme.radiusCard, style: .continuous)
        let side = placement.artSize
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(padding)
        .background { shape.fill(MobileTheme.surface).aingEdge(shape) }
        // 뒤에 건 배경이 앞 배경 아래에 깔린다 — 캐릭터 → 카드 순서(카드가 몸 아래쪽을 가린다).
        .background(alignment: .topTrailing) {
            character
                .frame(width: side, height: side)
                .offset(x: side / 2 - placement.centerFromEnd, y: StageSlotGeometry.artTopInCard(placement))
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
        .padding(.top, placement.top + extraTop)
    }
}

package enum CharacterStageCardDefaults {
    /// 무대 판 안쪽(지금 탭 — 시안 a.css:127 `.mine`): 좌우 · 아래 `stagePadding` 20 · 위 18.
    package static let padding = EdgeInsets(top: 18, leading: MobileTheme.stagePadding, bottom: MobileTheme.stagePadding, trailing: MobileTheme.stagePadding)
    /// 나 탭 프로필 카드 안쪽 16(stage2b-me.md).
    package static let mePadding = EdgeInsets(top: MobileTheme.cardPadding, leading: MobileTheme.cardPadding,
                                              bottom: MobileTheme.cardPadding, trailing: MobileTheme.cardPadding)
}

/// 근무 글(새 디자인 C17 `WorkingLabel`): 점 8 · 사이 6 · `type13` 500. 색 = 상태 색(근무 중 `working` · 끊김 `pending` · 쉼 `label2`). 점은 `dot` 일 때만.
package struct WorkingLabel: View {
    private let text: String
    private let color: Color
    private let dot: Bool

    package init(_ text: String, color: Color, dot: Bool = true) {
        self.text = text
        self.color = color
        self.dot = dot
    }

    package var body: some View {
        HStack(spacing: 6) {
            if dot {
                Circle().fill(color).frame(width: 8, height: 8)
                    .accessibilityHidden(true)
            }
            Text(text)
                .font(MobileTheme.type13)
                .foregroundStyle(color)
                .lineLimit(1)
        }
        .frame(minHeight: 18)
    }
}
#endif
