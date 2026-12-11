#if os(iOS)
import UIKit

/// 시스템 탭 막대 배지 색(새 디자인 C13 · C07 — 대표-05 "나머지 배지는 라벤더"): 바탕 `badge`(라벤더) · 글 `onBadge`.
/// 탭 막대 모양 · 흐림 · 안 고른 칸 색은 시스템 값 그대로다(COMPONENTS C13 아이폰 '시스템 TabView + tint 만').
/// 색은 동적 `UIColor` 라 모드를 따라간다. 시스템이 받지 않으면 기본 빨강으로 남는다(허용 — 대표-05).
@MainActor
enum MobileTabBarAppearance {
    static func install() {
        let item = UITabBarItem.appearance()
        item.badgeColor = MobileTheme.uiColor(MobileThemePalette.badge)
        item.setBadgeTextAttributes([.foregroundColor: MobileTheme.uiColor(MobileThemePalette.onBadge)], for: .normal)
        item.setBadgeTextAttributes([.foregroundColor: MobileTheme.uiColor(MobileThemePalette.onBadge)], for: .selected)
    }
}
#endif
