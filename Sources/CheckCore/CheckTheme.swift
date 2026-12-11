import SwiftUI

package enum CheckTheme {
    // Window — 콘텐츠 맞춤(동적) 높이
    // 폭은 340으로 고정하되 높이는 상태별 콘텐츠에 맞춘다(MenuBarExtra(.window)가 콘텐츠 크기로 창을 잡음).
    // 메인 화면의 팀 멤버 리스트는 팀원 수에 비례해 자라고, maxVisibleRows를 넘으면 그 높이로 고정 후 스크롤한다.
    // 팀 멤버 행 고정 높이. 보조줄("마지막 확인 N분 전")·주간 목표 진행 바 유무와 무관하게 동일 높이로 두어
    // 행 단위 높이 변화가 리스트 내부(스크롤 포함)에서 점프를 만들지 않게 한다. 행마다 바+캡션을 수납하도록 상향.
    package static let memberRowHeight: CGFloat = 58

    // Surfaces
    package static let background = LinearGradient(
        colors: [
            Color(red: 0.10, green: 0.11, blue: 0.15),
            Color(red: 0.14, green: 0.15, blue: 0.20)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    package static let panel = Color(red: 0.17, green: 0.18, blue: 0.24)
    package static let panelElevated = Color(red: 0.21, green: 0.22, blue: 0.29)
    package static let border = Color.white.opacity(0.14)
    package static let fieldFill = Color.black.opacity(0.20)
    package static let trackFill = Color.black.opacity(0.28)

    // Text — secondaryText kept near 4.5:1 on panel
    package static let primaryText = Color.white.opacity(0.94)
    package static let secondaryText = Color.white.opacity(0.68)

    // Status accents (names preserved)
    package static let working = Color(red: 0.35, green: 0.88, blue: 0.63)
    package static let offWork = Color(red: 0.58, green: 0.68, blue: 0.80)
    package static let pending = Color(red: 1.0, green: 0.72, blue: 0.33)
    /// 강조색 = 라벤더 #C9B8FF(맥 0.4.7 — 대표 결재 #d_OXH1glyynva3 "맥 전체를 라벤더로" · 폰 A 밤 유리 `accent` 와 같은 값).
    /// 라벤더로 **채운** 단추 · 칩 위 글은 흰색이 아니라 잉크 `onAccent`(#17122B)다 — 흰 글은 라벤더 위 1.78:1 이라 안 읽힌다.
    /// 0.4.6 까지는 파랑 rgb(0.33, 0.67, 1.0) 이었다.
    package static let accent = Color(red: 0.788, green: 0.722, blue: 1.0)
    /// 강조색으로 채운 바탕 위 글 · 기호(짙은 남보라 잉크 #17122B — 폰 `onAccentFill`).
    package static let onAccent = Color(red: 0.090, green: 0.071, blue: 0.169)
    package static let danger = Color(red: 1.0, green: 0.45, blue: 0.46)
    /// AI 토큰 잔디의 표시색(보라). 내 기록 패널에서 근무 잔디(초록)·근무 리듬 히트맵(파랑 accent)과
    /// **한눈에 갈리는 세 번째 축**이 필요해 새로 둔다 — 잔디 둘이 같은 파랑이라 근무와 토큰이 헷갈린다는
    /// 지적(2026-09-04)이 출발점이다. 팔레트의 다른 색과 채도·밝기 톤을 맞췄다.
    /// 이미 뜻이 박힌 색은 재사용하지 않는다: pending(주황)='대기', danger(빨강)='위험', offWork(청회색)='퇴근'.
    package static let aiToken = Color(red: 0.72, green: 0.55, blue: 1.0)

    // Gradients for pills / gauges
    package static let startGradient = LinearGradient(
        colors: [Color(red: 0.32, green: 0.85, blue: 0.58), Color(red: 0.18, green: 0.68, blue: 0.62)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    package static let stopGradient = LinearGradient(
        colors: [Color(red: 1.0, green: 0.63, blue: 0.30), Color(red: 0.96, green: 0.36, blue: 0.40)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    package static let gaugeGradient = LinearGradient(
        colors: [Color(red: 0.35, green: 0.88, blue: 0.63), Color(red: 0.33, green: 0.67, blue: 1.0)],
        startPoint: .leading,
        endPoint: .trailing
    )

    // Initial-avatar palette (name-hash indexed)
    package static let avatarPalette: [Color] = [
        Color(red: 0.40, green: 0.55, blue: 0.95),
        Color(red: 0.24, green: 0.74, blue: 0.71),
        Color(red: 0.95, green: 0.64, blue: 0.30),
        Color(red: 0.93, green: 0.45, blue: 0.56),
        Color(red: 0.65, green: 0.50, blue: 0.92),
        Color(red: 0.38, green: 0.79, blue: 0.55)
    ]

    package static func avatarColor(for name: String) -> Color {
        guard !avatarPalette.isEmpty else { return accent }
        let seed = name.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return avatarPalette[abs(seed) % avatarPalette.count]
    }
}
