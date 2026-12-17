#if os(iOS)
import UIKit

/// 세그먼트(새 디자인 C23 `SegmentedPicker` — 아이폰은 시스템 `Picker(.segmented)` 를 칠해서 살린다, SCREENS §6 '먼저 appearance 로'):
/// 길 바탕 `surface` · 고른 칸 `tabPill`(탭 막대 고름과 같은 색) · 고른 글 `accent` 13/600 · 나머지 `label2` 13/500.
/// 모양 · 누르는 크기 · 보이스오버 고름(시스템이 '선택됨'을 읽는다)은 시스템 그대로다. 앱 안 모든 시스템 세그먼트에 한 벌로 걸린다
/// (잔디 상세 [근무 / AI 토큰] · 제보 종류 · 순위 판 고르기 — 화면마다 따로 칠하지 않는다).
/// 글자는 `UIFontMetrics` 로 큰 글자를 따라간다. 색은 동적 `UIColor` 라 모드를 따라간다.
@MainActor
enum MobileSegmentAppearance {
    static func install() {
        let control = UISegmentedControl.appearance()
        control.backgroundColor = MobileTheme.uiColor(MobileThemePalette.surface)
        control.selectedSegmentTintColor = MobileTheme.uiColor(MobileThemePalette.tabPill)
        control.setTitleTextAttributes(attributes(color: MobileThemePalette.accent, weight: .semibold), for: .selected)
        control.setTitleTextAttributes(attributes(color: MobileThemePalette.label2, weight: .medium), for: .normal)
    }

    private static func attributes(color: MobileThemePalette.Pair, weight: UIFont.Weight) -> [NSAttributedString.Key: Any] {
        [.foregroundColor: MobileTheme.uiColor(color),
         .font: UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .systemFont(ofSize: 13, weight: weight))]
    }
}
#endif
