#if os(iOS)
import SwiftUI

extension EnvironmentValues {
    /// 〔1.0.25 출시 전 · 대표 12-12〕 대화방(1:1 · 그룹) 안과 방에서 뜬 시트 — 강조색을 대화창 강조(`MobileTheme.chatAccent*` — 밝은 = 라벤더 그대로,
    /// 어두운 = 1.0.24 파랑)로 칠한다. 안드로이드도 방 안 강조 자리 전부(방에서 뜬 시트의 주 단추 포함)에 같은 값을 쓴다.
    @Entry package var aingChatAccent: Bool = false
}

extension View {
    /// 이 화면(과 여기서 뜨는 시트)의 단추 강조색을 대화창 강조로 — 대화방 화면 뿌리에만 건다.
    package func aingChatAccent() -> some View {
        environment(\.aingChatAccent, true)
    }
}

// 단추(새 디자인 12-08 — COMPONENTS C03 · C04, 안드로이드 키트 `AingButton` 과 같은 값): 보이는 높이 50 / 44 / 30, 캡슐. 누름 영역은 늘 44pt 이상.
// 종류 이름 대응(안드로이드): filled = Primary · gray = Secondary · tinted = Tinted · plain = Plain · destructive = Destructive.
// 화면에 채운 단추는 하나만 둔다 — 보조 동작은 회색(보조)·틴트·글자. '도전' 같은 행 안 동작은 `.tinted` + `.sm`(번개 금지 — 울트라 전용).

/// 버튼 모양. `.buttonStyle(AingButtonStyle(.filled, size: .lg))` 또는 `AingButton(...)`.
package struct AingButtonStyle: ButtonStyle {
    package enum Kind: String, CaseIterable, Sendable {
        /// 주 단추: accentFill + 잉크(`onAccentFill`). 화면당 하나.
        case filled
        /// 틴트: accentTint + 1pt accentLine + accent 글자.
        case tinted
        /// 보조: surface + 1pt 테 + 위 빛 + label 글자(옛 회색 fill 칠).
        case gray
        /// 바탕 없음 + accent 글자(링크형).
        case plain
        /// dangerTint + danger 글자(기권·삭제 확인 — 꽉 찬 빨강 금지).
        case destructive
    }

    private let kind: Kind
    private let size: AingButtonMetrics.Size
    private let fillsWidth: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.aingChatAccent) private var chatAccent

    package init(_ kind: Kind = .filled, size: AingButtonMetrics.Size = .lg, fillsWidth: Bool = false) {
        self.kind = kind
        self.size = size
        self.fillsWidth = fillsWidth
    }

    package func makeBody(configuration: Configuration) -> some View {
        // 비활성(새 디자인 C03 · C04): 주 단추는 회색 판(fill2) + 글 3(label3Text), 나머지는 바탕 그대로 글만 label3Text.
        // 흐리게만 하면 라이트에서 옅은 판 위 글자가 1.1~1.3:1 로 사실상 안 보였다(w15 검증 medium 2) — 투명도로 끄지 않는다.
        let disabled = !isEnabled
        configuration.label
            .font(font)
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .foregroundStyle(disabled ? MobileTheme.label3Text : foreground)
            .padding(.horizontal, size.horizontalPadding)
            .padding(.vertical, 4)
            .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: size.height)
            .background { capsule(disabled: disabled) }
            .opacity(configuration.isPressed && !disabled ? 0.75 : 1)
            .frame(minHeight: AingButtonMetrics.targetHeight(for: size))
            .contentShape(Rectangle())
    }

    @ViewBuilder
    private func capsule(disabled: Bool) -> some View {
        switch kind {
        case .filled:
            Capsule().fill(disabled ? MobileTheme.fill2 : (chatAccent ? MobileTheme.chatAccentFill : MobileTheme.accentFill))
        case .tinted:
            Capsule().fill(chatAccent ? MobileTheme.chatAccentTint : MobileTheme.accentTint)
                .overlay(Capsule().strokeBorder(chatAccent ? MobileTheme.chatAccentLine : MobileTheme.accentLine, lineWidth: MobileTheme.hairline))
        case .gray:
            Capsule().fill(MobileTheme.surface).aingEdge(Capsule())
        case .plain:
            Color.clear
        case .destructive:
            Capsule().fill(MobileTheme.dangerTint)
        }
    }

    /// 글: lg 16 / 600 · md 15 / 600(보조 15 / 500) · sm 13 / 600(TOKENS §3-2).
    private var font: Font {
        switch size {
        case .lg: return MobileTheme.type16Strong
        case .md: return kind == .gray ? MobileTheme.type15 : MobileTheme.type15Strong
        case .sm: return MobileTheme.type13Strong
        }
    }

    private var foreground: Color {
        switch kind {
        case .filled: return chatAccent ? MobileTheme.onChatAccentFill : MobileTheme.onAccentFill
        case .tinted, .plain: return chatAccent ? MobileTheme.chatAccent : MobileTheme.accent
        case .gray: return MobileTheme.label
        case .destructive: return MobileTheme.danger
        }
    }

}

/// 글자(+ 선택 기호) 버튼 한 줄 조립.
package struct AingButton: View {
    private let title: String
    private let systemImage: String?
    private let kind: AingButtonStyle.Kind
    private let size: AingButtonMetrics.Size
    private let fillsWidth: Bool
    private let isBusy: Bool
    private let role: ButtonRole?
    private let action: () -> Void
    @Environment(\.aingChatAccent) private var chatAccent

    /// - Parameters:
    ///   - isBusy: 도는 중이면 스피너를 앞에 두고 눌리지 않는다.
    ///   - role: 시스템 뜻(`.destructive` — 보이스오버가 "삭제" 성격을 읽고, 시트 안에서 되돌릴 수 없는 동작임을 시스템도 안다).
    ///     색은 `kind` 가 정한다(역할이 색을 바꾸지 않는다 — 토큰 규칙).
    package init(
        _ title: String,
        systemImage: String? = nil,
        kind: AingButtonStyle.Kind = .filled,
        size: AingButtonMetrics.Size = .lg,
        fillsWidth: Bool = false,
        isBusy: Bool = false,
        role: ButtonRole? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.kind = kind
        self.size = size
        self.fillsWidth = fillsWidth
        self.isBusy = isBusy
        self.role = role
        self.action = action
    }

    package var body: some View {
        Button(role: role, action: action) {
            HStack(spacing: 6) {
                if isBusy {
                    ProgressView()
                        .controlSize(.small)
                        .tint(kind == .filled ? (chatAccent ? MobileTheme.onChatAccentFill : MobileTheme.onAccentFill)
                                              : (chatAccent ? MobileTheme.chatAccent : MobileTheme.accent))
                } else if let systemImage {
                    Image(systemName: systemImage)
                        .imageScale(.medium)
                        .accessibilityHidden(true)
                }
                Text(title)
            }
        }
        .buttonStyle(AingButtonStyle(kind, size: size, fillsWidth: fillsWidth))
        .disabled(isBusy)
    }
}

/// 원 단추 · 알약 · 하단 막대 바탕(새 디자인 12-08 — TOKENS §5): **불투명 `surface` + 1pt 테 + 위 빛, 그림자 없음.**
/// 뒤로 무엇이 지나가는 자리(대화방 머리 · 토스트 · 확성기 배너)만 `FloatingGlassBackground`(흐림 + `glass`).
package struct GlassBackground<S: InsettableShape>: View {
    private let shape: S

    package init(shape: S) {
        self.shape = shape
    }

    package var body: some View {
        shape
            .fill(MobileTheme.surface)
            .aingEdge(shape)
    }
}

/// 떠 있는 작은 유리(TOKENS §5): `.ultraThinMaterial` + `glass` 칠 + 테 + 위 빛. 투명도 줄이기면 불투명 `surface`.
package struct FloatingGlassBackground<S: InsettableShape>: View {
    private let shape: S
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    package init(shape: S) {
        self.shape = shape
    }

    package var body: some View {
        Group {
            if reduceTransparency {
                shape.fill(MobileTheme.surface)
            } else {
                shape.fill(.ultraThinMaterial).overlay(shape.fill(MobileTheme.glass))
            }
        }
        .aingEdge(shape)
    }
}

/// 결 테(TOKENS §4-3): 1pt — 위는 `highlight`, 30% 지점부터 `stroke`(CSS `inset 0 1px 0` 흉내). 장식 선이라 그라데이션 금지(글자 붓)와 무관.
package struct AingEdge<S: InsettableShape>: ViewModifier {
    private let shape: S

    package init(_ shape: S) {
        self.shape = shape
    }

    package func body(content: Content) -> some View {
        content.overlay(
            shape.strokeBorder(
                LinearGradient(stops: [.init(color: MobileTheme.highlight, location: 0), .init(color: MobileTheme.stroke, location: 0.3)],
                               startPoint: .top, endPoint: .bottom),
                lineWidth: MobileTheme.hairline
            )
            .allowsHitTesting(false)
        )
    }
}

extension View {
    /// 카드 · 원 단추 · 보조 단추의 결 테(1pt 테 + 위 빛).
    package func aingEdge<S: InsettableShape>(_ shape: S) -> some View {
        modifier(AingEdge(shape))
    }
}

/// 원 단추가 놓인 자리(COMPONENTS C05): 시스템 툴바 안이면 iOS 26 은 시스템이 유리를 두르므로 맨 기호만(유리 두 겹 방지).
package enum GlassIconPlacement: Sendable {
    case content
    case toolbar
}

/// 원 단추의 바탕 꼴. `.opaque` = 지금 불투명 원(TOKENS §5) · `.liquid` = 〔1.0.28 맑은 유리 A〕 떠 있는 유리 원(iOS 26 — `liquidGlass`).
/// 공용 `GlassBackground` 를 통째로 바꾸지 않는다: 게임 판 화면(체스 AI · 루미큐브 · 뽑기)도 이 단추를 쓰고, 게임 화면은 이번에 바꾸지 않는다.
package enum GlassCircleStyle: Sendable {
    case opaque
    case liquid
}

/// 원 단추(44pt — COMPONENTS C05 `GlassIconButton`) — 새 대화 · 설정 · 더보기(…) · 시트 닫기 같은 도구.
/// 기호 22(시트 ✕ 는 17) · `label` · 꺼짐 `label3` · 눌림 75%. 툴바 안(`placement: .toolbar`)이면 iOS 26 은 맨 기호.
package struct GlassCircleButton: View {
    private let systemImage: String
    private let accessibilityLabel: String
    private let symbolSize: CGFloat
    private let placement: GlassIconPlacement
    private let style: GlassCircleStyle
    private let action: () -> Void

    package init(systemImage: String, accessibilityLabel: String, symbolSize: CGFloat = 22,
                 placement: GlassIconPlacement = .content, style: GlassCircleStyle = .opaque, action: @escaping () -> Void) {
        self.systemImage = systemImage
        self.accessibilityLabel = accessibilityLabel
        self.symbolSize = symbolSize
        self.placement = placement
        self.style = style
        self.action = action
    }

    package var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: symbolSize, weight: .regular))
                .frame(width: AingButtonMetrics.minimumTarget, height: AingButtonMetrics.minimumTarget)
                .liquidGlass(in: Circle(), enabled: style == .liquid && placement == .content) {
                    if drawsBackground { GlassBackground(shape: Circle()) }
                }
                .contentShape(Circle())
        }
        .buttonStyle(GlassIconPressStyle())
        .accessibilityLabel(Text(accessibilityLabel))
    }

    private var drawsBackground: Bool {
        guard placement == .toolbar else { return true }
        if #available(iOS 26, *) { return false }
        return true
    }
}

/// 원 단추 눌림 75% · 꺼짐 기호 `label3`.
private struct GlassIconPressStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isEnabled ? MobileTheme.label : MobileTheme.label3)
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// 유리 알약(44pt 높이) — 안에 무엇이든(루비 잔량은 `RubyBalanceChip(_, style: .glass)` 가 이미 유리다).
package struct GlassPill<Content: View>: View {
    private let content: Content

    package init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    package var body: some View {
        HStack(spacing: 6) { content }
            .padding(.leading, 12)
            .padding(.trailing, 16)
            .frame(minHeight: AingButtonMetrics.minimumTarget)
            .background(GlassBackground(shape: Capsule()))
    }
}
#endif
