#if os(iOS)
import UIKit

/// 시스템 탭 막대 배지 색(새 디자인 C13 · C07 — 대표-05 "나머지 배지는 라벤더"): 바탕 `badge`(라벤더) · 글 `onBadge`.
/// 탭 막대 모양 · 흐림 · 안 고른 칸 색은 시스템 값 그대로다(COMPONENTS C13 아이폰 '시스템 TabView + tint 만').
/// 바탕은 시스템 기본(`configureWithDefaultBackground`) · 스크롤 끝은 시스템이 nil 일 때 쓰는 투명 바탕과 같게 — 배지 색만 더한다.
/// `UITabBarItem.appearance().badgeColor` 는 iOS 26 떠 있는 막대에서 먹지 않았다(12-11 시뮬레이터 실측 — 빨강 그대로).
/// 색은 동적 `UIColor` 라 모드를 따라간다. 시스템이 받지 않으면 기본 빨강으로 남는다(허용 — 대표-05).
@MainActor
enum MobileTabBarAppearance {
    static func install() {
        let standard = UITabBarAppearance()
        standard.configureWithDefaultBackground()
        paintBadges(standard)
        let edge = UITabBarAppearance()
        edge.configureWithTransparentBackground()
        paintBadges(edge)
        let bar = UITabBar.appearance()
        bar.standardAppearance = standard
        bar.scrollEdgeAppearance = edge
    }

    private static func paintBadges(_ appearance: UITabBarAppearance) {
        let fill = MobileTheme.uiColor(MobileThemePalette.badge)
        let text: [NSAttributedString.Key: Any] = [.foregroundColor: MobileTheme.uiColor(MobileThemePalette.onBadge)]
        for layout in [appearance.stackedLayoutAppearance, appearance.inlineLayoutAppearance, appearance.compactInlineLayoutAppearance] {
            for state in [layout.normal, layout.selected] {
                state.badgeBackgroundColor = fill
                state.badgeTextAttributes = text
            }
        }
    }
}
#endif
