#if os(iOS)
import SwiftUI

/// 〔1.0.28 · 맑은 유리 A — 대표 #d_aKcKvPmYnvLb "A 맑은 유리로(카톡 결)" · #d_RpQeZ6JCynLY "이대로 정하고 안드로이드도 같은 결로"〕
///
/// 규칙 하나: 화면 위에 **떠서 내용이 밑으로 지나가는 것만** 시스템 유리(iOS 26 `glassEffect`)다.
/// 목록 줄 · 카드 · 말풍선 · 게임 칸은 지금처럼 불투명(글 또렷하게) — 게임 판 화면은 이번에 바꾸지 않는다(상시 규칙 r_GE21).
/// - iOS 18(배포 하한)은 **지금 모양 그대로** — 부르는 쪽이 `legacy` 로 지금 바탕을 넘긴다(구성도 지금 그대로: `isAvailable`).
/// - 투명도 줄이기(접근성)면 불투명 `surface` + 결 테(TOKENS §5)로 돌아간다 — 구성(자리 · 크기 · 글)은 그대로.
/// - 두 모드는 색 · 질감만 다르다(시스템 유리가 스스로 맞춘다) — 자리 · 크기 · 글은 같다(상시 규칙 r_HxsSb).
/// 안드로이드 판 18 은 같은 자리 · 크기에 반투명 + 흐림(check 개발 `c-v18-next`).
package enum LiquidGlass {
    /// 유리 구성(떠 있는 입력 알약 · 머리 캡슐 · ⋯ 안 '모두 읽음')을 쓰는 OS 인가 — iOS 26 이상.
    /// 투명도 줄이기와는 무관하다: 구성은 같고 바탕만 불투명으로 돌아간다.
    package static var isAvailable: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }
}

/// 떠 있는 유리 한 겹. iOS 26 = `glassEffect(.regular.interactive())`(투명도 줄이기면 불투명 `surface` + 결 테), 그 전 = `legacy`.
/// `enabled` 가 거짓이면 OS 와 무관하게 `legacy` 다(같은 부품의 '내용' 꼴 — 예: 나 탭 카드 안 작은 루비 칩).
private struct LiquidGlassBackground<S: InsettableShape, Legacy: View>: ViewModifier {
    let shape: S
    let enabled: Bool
    let legacy: Legacy
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), enabled {
            if reduceTransparency {
                content.background(shape.fill(MobileTheme.surface).aingEdge(shape))
            } else {
                content.glassEffect(.regular.interactive(), in: shape)
            }
        } else {
            content.background(legacy)
        }
    }
}

/// 유리 시트(아잉이 이모티콘 고르기): iOS 26 은 불투명 바탕을 깔지 않아 시스템 시트 유리가 그대로 보인다.
/// 투명도 줄이기 · iOS 18 은 지금처럼 앱 바탕. **확인 · 신고 · 차단 · 계정 삭제 · 반응 시트는 쓰지 않는다**(불투명 그대로).
private struct LiquidGlassSheetBackground: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if LiquidGlass.isAvailable, !reduceTransparency {
            content
        } else {
            content.background(MobileTheme.background.ignoresSafeArea())
        }
    }
}

extension View {
    /// 떠 있는 유리 바탕(위 `LiquidGlassBackground`). `legacy` 는 iOS 18 에서 지금 그리는 바탕 그대로를 넘긴다.
    package func liquidGlass<S: InsettableShape, Legacy: View>(in shape: S, enabled: Bool = true,
                                                               @ViewBuilder legacy: () -> Legacy) -> some View {
        modifier(LiquidGlassBackground(shape: shape, enabled: enabled, legacy: legacy()))
    }

    /// 바닥에 떠 있는 쓰기 줄 자리: iOS 26 은 `safeAreaBar` — 알약 밑 틈(알약과 화면 바닥 사이)에 시스템 아래 흐림(스크롤 가장자리 효과)이
    /// 깔려, 올라가던 말풍선 글이 잘린 채 비치지 않는다(모바일 디자인 '아이폰 덧붙임' 12-20). iOS 18 은 지금처럼 `safeAreaInset`.
    @ViewBuilder
    package func liquidGlassBottomBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        if #available(iOS 26.0, *) {
            safeAreaBar(edge: .bottom, spacing: 0, content: bar)
        } else {
            safeAreaInset(edge: .bottom, spacing: 0, content: bar)
        }
    }

    /// 고르기 시트 바탕(위 `LiquidGlassSheetBackground`).
    package func liquidGlassSheetBackground() -> some View {
        modifier(LiquidGlassSheetBackground())
    }
}
#endif
