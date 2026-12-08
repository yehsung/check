#if os(iOS)
import CheckCore
import SwiftUI
import UIKit

/// 폰 디자인 토큰 — 재디자인 방향 B(`b2.html` 토큰 표). **뷰는 이 토큰만 쓴다** — 색·치수를 뷰에 리터럴로 적지 않는다.
///
/// 이름은 시안 변수와 한 줄씩 맞춘다: `--b-bg` → `background` · `--b-surface` → `surface` · `--b-label-2` → `label2` …
/// 숫자는 `MobileThemePalette`(플랫폼 무관 — `BaseThemeTests` 가 대비와 맥 색 일치를 잰다). 반투명 토큰은 색 객체도 반투명이라
/// 아래 면에 겹쳐 그려진다(시안 rgba 와 같다).
///
/// 색은 뜻으로만: 초록 = 근무 중·달성 · 앰버 = 연결 끊김·대기 · 파랑 = 선택·진행·주요 동작 · 빨강 = 위험·기권 · 보라 = AI 토큰 ·
/// 청회색 = 근무 안 함. 토글·할 일 체크·제보 칩에 초록 금지, 이월 배지는 회색(`fill` + `label2`).
package enum MobileTheme {
    // MARK: 바탕·표면
    package static let background = color(MobileThemePalette.background)
    package static let surface = color(MobileThemePalette.surface)
    package static let surface2 = color(MobileThemePalette.surface2)
    package static let fill = color(MobileThemePalette.fill)
    package static let fill2 = color(MobileThemePalette.fill2)
    package static let separator = color(MobileThemePalette.separator)
    package static let glass = color(MobileThemePalette.glass)
    package static let glassLine = color(MobileThemePalette.glassLine)
    /// 테 1pt(옛 `glassLine` — 새 디자인 12-08).
    package static let stroke = color(MobileThemePalette.stroke)
    /// 위 하이라이트(안쪽 위 1pt 결 테).
    package static let highlight = color(MobileThemePalette.highlight)
    /// 게임 그림 위 딱지 단색(흐림 없음).
    package static let glassChip = color(MobileThemePalette.glassChip)
    package static let bubbleIn = color(MobileThemePalette.bubbleIn)
    /// 줄 · 카드 · 탭 알약 눌림(위에 더한다).
    package static let pressedOverlay = color(MobileThemePalette.pressedOverlay)
    /// 밝은 판만 들림 그림자 색(어두운 판 알파 0).
    package static let liftShadow = color(MobileThemePalette.liftShadow)
    /// 탭 막대 고른 칸 알약 · 안 고른 칸 잉크.
    package static let tabPill = color(MobileThemePalette.tabPill)
    package static let tabInkOff = color(MobileThemePalette.tabInkOff)

    // MARK: 글자
    package static let label = color(MobileThemePalette.label)
    package static let label2 = color(MobileThemePalette.label2)
    /// 선·기호 전용(글자 금지 — 글자는 `label3Text`).
    package static let label3 = color(MobileThemePalette.label3)
    package static let label3Text = color(MobileThemePalette.label3Text)

    // MARK: 뜻 색
    package static let accent = color(MobileThemePalette.accent)
    package static let accentFill = color(MobileThemePalette.accentFill)
    package static let accentTint = color(MobileThemePalette.accentTint)
    package static let accentLine = color(MobileThemePalette.accentLine)
    package static let onAccentFill = color(MobileThemePalette.onAccentFill)
    package static let tabSelected = color(MobileThemePalette.tabSelected)
    /// 내 줄 바탕(순위 · 명단의 '나').
    package static let mineHighlight = color(MobileThemePalette.mineHighlight)
    package static let working = color(MobileThemePalette.working)
    package static let workingDot = color(MobileThemePalette.workingDot)
    package static let workingTint = color(MobileThemePalette.workingTint)
    package static let offWork = color(MobileThemePalette.offWork)
    package static let offWorkDot = color(MobileThemePalette.offWorkDot)
    package static let pending = color(MobileThemePalette.pending)
    package static let pendingDot = color(MobileThemePalette.pendingDot)
    package static let pendingTint = color(MobileThemePalette.pendingTint)
    package static let danger = color(MobileThemePalette.danger)
    package static let dangerTint = color(MobileThemePalette.dangerTint)
    /// 빨강 채움 위 글자 · 기호.
    package static let onDanger = color(MobileThemePalette.onDanger)
    package static let aiToken = color(MobileThemePalette.aiToken)
    package static let badge = color(MobileThemePalette.badge)
    /// 배지(= 강조 `accent` 값) 위 숫자 — 밝은 흰 · 어두운 잉크. `accent` 로 칠한 알약 위 글자에도 쓴다(같은 값).
    package static let onBadge = color(MobileThemePalette.onBadge)
    /// 막대 · 세그먼트 칠(진행 · 목표 막대).
    package static let barFill = color(MobileThemePalette.barFill)

    // MARK: 메달
    package static let gold = color(MobileThemePalette.gold)
    package static let silver = color(MobileThemePalette.silver)
    package static let bronze = color(MobileThemePalette.bronze)
    package static let crownInk = color(MobileThemePalette.crownInk)

    // MARK: 희귀 강조(뽑기 전용 내장 둘 — 황금 · 무지개)

    /// 금빛 글자·기호(메달 `gold` 는 원 바탕 전용 — 글자로 쓰면 라이트에서 1.8:1 이다).
    package static let goldText = color(MobileThemePalette.goldText)
    /// 무지개 일곱 빛을 글자·테두리에 거는 칠(왼쪽 → 오른쪽 — 맥 `GachaPalette.rainbow` 와 같은 방향).
    package static let rainbow = LinearGradient(colors: MobileThemePalette.rainbowStops.map(color),
                                                startPoint: .leading, endPoint: .trailing)
    /// B안(폰 1.0.10 색 고르기): 라이트에서 **짧은 글자**(확률 숫자 "2%")에 거는 단색. 일곱 빛을 두세 글자에 깔면 두어 색만
    /// 지나가 애매한 한 색으로 읽힌다 — 그 자리만 일곱 중 **보라**(여섯 번째, 라이트 값)로 둔다. 새 색이 아니라 그 일곱 중
    /// 하나이고(신원이 흔들리지 않는다), 흰 카드 위 5.09:1 이다. 이름(긴 글자)과 다크는 그대로 일곱 빛이다.
    package static let rainbowSolid = color(MobileThemePalette.rainbowStops[5])
    /// 무지개 받침(결과 줄 바탕) — 같은 일곱 빛을 금 받침과 같은 세기로 깐다.
    package static let rainbowTint = LinearGradient(
        colors: MobileThemePalette.rainbowStops.map { color($0, opacity: MobileThemePalette.rareTintOpacity) },
        startPoint: .leading, endPoint: .trailing)

    /// 희귀 강조 칠(황금 = 금빛 글자색 · 무지개 = 일곱 빛 · 평범 = nil → 호출부가 제 기본색을 쓴다).
    /// 맥 `GachaPalette.rare(_:)` 와 같은 갈림이고, 판정은 3D 마감과 한 곳(`CharacterManifest.Finish`)이다.
    package static func rare(_ finish: CharacterManifest.Finish) -> AnyShapeStyle? {
        switch finish {
        case .gold: return AnyShapeStyle(goldText)
        case .rainbow: return AnyShapeStyle(rainbow)
        case .standard: return nil
        // 케이크(v0.3.66)는 희귀가 아니다 — 생일 선물 전용이라 뽑기 화면에 서지 않는다(`Finish.isRare` 거짓). 이슬(v0.3.74 맥 먼저)도 같다.
        case .cakeStrawberry, .cakeChoco, .isul, .pepero, .hwoo, .ruby, .dev, .busan, .seoul, .santa, .reindeer: return nil
        }
    }

    /// 희귀면 그 칠, 아니면 `otherwise`(맥 `GachaPalette.ink(_:otherwise:)` 와 같은 모양).
    package static func ink(_ finish: CharacterManifest.Finish, otherwise: Color) -> AnyShapeStyle {
        rare(finish) ?? AnyShapeStyle(otherwise)
    }

    /// 반짝임 **기호**(뽑기 전용 타일의 `sparkles`) 전용 빛깔. **글자(`ink`)와 규칙이 갈린다** — 폰 1.0.10 색 고르기(2026-10-20).
    ///
    /// 왜 하나로 안 가나(1.0.9 까지는 둘 다 `ink(_:otherwise: goldText)` 하나였다):
    /// 1. **짧은 자리에는 그라데이션이 안 읽힌다.** 일곱 빛은 왼쪽 → 오른쪽으로 깔리니 caption2 기호 한 글자폭에는 일곱 중
    ///    한두 색만 걸려 '무지개'가 아니라 짙은 청록 한 색으로 읽힌다(실측). 그래서 라이트 무지개는 `rainbowSolid` 한 색이다.
    /// 2. **장식은 글자 대비 기준을 안 쓴다.** `goldText` 는 "모든 글자 4.5:1" 때문에 라이트에서 밝기를 내린 색이라 기호가
    ///    흙빛으로 보였다. 이 기호는 글자가 아니라 장식이고(뜻은 옆 글자가 말한다 — `accessibilityHidden`) 메달 금
    ///    `gold`(흰 카드 위 1.80:1)로 되돌린다. **기호는 1.8:1 이어도 된다**는 것이 사장님 판단이다.
    ///
    /// **다크는 한 픽셀도 안 바뀐다**(직접 확인): `MobileThemePalette.gold.dark` 와 `goldText.dark` 가 같은 `#FFD24A` 라
    /// 금을 `gold` 로 되돌려도 다크 기호 색은 그대로이고, 다크 무지개는 일곱 빛 그대로다.
    /// 평범(`.standard`)이 금빛인 것은 서버가 `gacha_only` 표식만 준 id 의 기호다 — 얻는 길이 같으니 1.0.9 까지와 같은 그림이다.
    package static func sparkle(_ finish: CharacterManifest.Finish, in colorScheme: ColorScheme) -> AnyShapeStyle {
        switch finish {
        case .rainbow: return colorScheme == .light ? AnyShapeStyle(rainbowSolid) : AnyShapeStyle(rainbow)
        case .gold, .standard: return AnyShapeStyle(gold)
        // 케이크(v0.3.66)는 당분간 평범과 같은 갈래(진짜 그림은 다음 단계 — 케이크는 뽑기 전용 타일이 아니다).
        case .cakeStrawberry, .cakeChoco, .isul, .pepero, .hwoo, .ruby, .dev, .busan, .seoul, .santa, .reindeer: return AnyShapeStyle(gold)
        }
    }

    /// 희귀 받침(금빛 14% · 무지개 일곱 빛 14%). 평범은 nil.
    package static func rareTint(_ finish: CharacterManifest.Finish) -> AnyShapeStyle? {
        switch finish {
        case .gold: return AnyShapeStyle(gold.opacity(MobileThemePalette.rareTintOpacity))
        case .rainbow: return AnyShapeStyle(rainbowTint)
        case .standard: return nil
        // 케이크(v0.3.66)는 희귀가 아니다 — 생일 선물 전용이라 뽑기 화면에 서지 않는다(`Finish.isRare` 거짓). 이슬(v0.3.74 맥 먼저)도 같다.
        case .cakeStrawberry, .cakeChoco, .isul, .pepero, .hwoo, .ruby, .dev, .busan, .seoul, .santa, .reindeer: return nil
        }
    }

    /// 희귀 받침, 아니면 `otherwise`.
    package static func tint(_ finish: CharacterManifest.Finish, otherwise: Color) -> AnyShapeStyle {
        rareTint(finish) ?? AnyShapeStyle(otherwise)
    }

    // MARK: 그라디언트(뜻으로만 — '우리 팀' 게이지 · 로그인 버튼 · 나무판 · 희귀 강조의 무지개는 '희귀 강조' 절에)
    package static let gaugeGradient = LinearGradient(colors: MobileThemePalette.gaugeStops.map(fixed), startPoint: .leading, endPoint: .trailing)
    package static let startGradient = LinearGradient(colors: MobileThemePalette.startStops.map(fixed), startPoint: .topLeading, endPoint: .bottomTrailing)
    package static let woodGradient = LinearGradient(colors: MobileThemePalette.woodStops.map(fixed), startPoint: .topLeading, endPoint: .bottomTrailing)

    // MARK: 위젯
    package static let widgetBackground = color(MobileThemePalette.widgetBackground)

    // MARK: 치수(4pt 계단 · 모서리는 .continuous)

    /// 인셋 그룹·카드 모서리(22).
    package static let groupRadius: CGFloat = 22
    /// 캐릭터 타일 모서리(16).
    package static let tileRadius: CGFloat = 16
    /// 카드 안 2차 상자 · 입력칸 모서리(12).
    package static let innerRadius: CGFloat = 12
    /// 위젯 모서리(22).
    package static let widgetRadius: CGFloat = 22
    /// 카드 좌우 바깥 여백(16).
    package static let sideMargin: CGFloat = 16
    /// 큰 제목·섹션 머리 좌우 여백(20).
    package static let titleMargin: CGFloat = 20
    /// 카드 안쪽 여백(16).
    package static let cardPadding: CGFloat = 16
    /// 카드 사이 · 카드 안 줄 사이(12).
    package static let rowSpacing: CGFloat = 12
    /// 4pt 계단.
    package static let space1: CGFloat = 4
    package static let space2: CGFloat = 8
    package static let space3: CGFloat = 12
    package static let space4: CGFloat = 16
    package static let space5: CGFloat = 20
    package static let space6: CGFloat = 24
    package static let space8: CGFloat = 32
    /// 행 높이: 한 줄 44 · 두 줄 56 · 미니게임 48 · 팀 리그 64.
    package static let rowHeight: CGFloat = 44
    package static let rowHeightTwoLine: CGFloat = 56
    /// 구분선 두께(0.5pt).
    package static let hairline: CGFloat = 0.5

    // MARK: 글꼴 — Dynamic Type 을 따르는 텍스트 스타일만(고정 pt 금지). 시안 크기 ↔ 스타일:
    // 큰 제목 34 = .largeTitle · 섹션 19 = .title3 bold · 행 이름 16 = .callout semibold · 부제 13 = .footnote · 칩 11 = .caption2 semibold.

    /// 숫자(SF Pro + `.monospacedDigit()` 를 뷰에서 함께 건다).
    package static func number(_ style: Font.TextStyle, weight: Font.Weight = .semibold) -> Font {
        .system(style, design: .default, weight: weight)
    }

    /// 게임 점수 · 순위 원 · 이니셜 전용 둥근 숫자.
    package static func roundedNumber(_ style: Font.TextStyle, weight: Font.Weight = .semibold) -> Font {
        .system(style, design: .rounded, weight: weight)
    }

    /// 큰 제목(화면 머리).
    package static func title(_ style: Font.TextStyle = .title2) -> Font {
        .system(style, design: .default, weight: .bold)
    }

    /// 섹션 머리(19 bold).
    package static let sectionTitle = Font.system(.title3, design: .default, weight: .bold)
    /// 행 이름(16 semibold).
    package static let rowTitle = Font.system(.callout, design: .default, weight: .semibold)
    /// 행 부제(13).
    package static let rowSubtitle = Font.footnote
    /// 칩 글자(11 semibold).
    package static let chip = Font.system(.caption2, design: .default, weight: .semibold)

    // MARK: 내부

    private static func color(_ pair: MobileThemePalette.Pair) -> Color {
        Color(uiColor: UIColor { traits in ui(traits.userInterfaceStyle == .dark ? pair.dark : pair.light) })
    }

    private static func fixed(_ rgb: MobileThemePalette.RGB) -> Color {
        Color(uiColor: ui(rgb))
    }

    /// 같은 토큰을 다른 불투명도로(희귀 받침 — 일곱 빛을 14% 로 깐다).
    private static func color(_ pair: MobileThemePalette.Pair, opacity: Double) -> Color {
        color(MobileThemePalette.Pair(light: pair.light.opacity(opacity), dark: pair.dark.opacity(opacity)))
    }

    /// UIKit 색(토큰 → 외관별). 시스템 부품(탭 막대 모양 등)에 넘길 때.
    package static func uiColor(_ pair: MobileThemePalette.Pair) -> UIColor {
        UIColor { traits in ui(traits.userInterfaceStyle == .dark ? pair.dark : pair.light) }
    }

    private static func ui(_ rgb: MobileThemePalette.RGB) -> UIColor {
        UIColor(red: rgb.r, green: rgb.g, blue: rgb.b, alpha: rgb.alpha)
    }
}

/// 크기를 고정 pt 로 주되 Dynamic Type 을 따라 키우는 글꼴(타이머 48 · 위젯 큰 수처럼 텍스트 스타일에 없는 크기).
package struct ScaledFontModifier: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let weight: Font.Weight
    private let design: Font.Design

    package init(size: CGFloat, weight: Font.Weight, design: Font.Design, relativeTo style: Font.TextStyle) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: style)
        self.weight = weight
        self.design = design
    }

    package func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight, design: design))
    }
}

extension View {
    /// `size`pt 를 기본으로 `style` 배율을 따라 커지는 글꼴. 예: 지금 탭 타이머 `.scaledFont(size: 48, weight: .semibold)`.
    package func scaledFont(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default, relativeTo style: Font.TextStyle = .largeTitle) -> some View {
        modifier(ScaledFontModifier(size: size, weight: weight, design: design, relativeTo: style))
    }
}
#endif
