#if os(iOS)
import CheckCore
import SwiftUI

// 기반 공용 부품(SPEC-ios-build §1-2). 전부 `MobileTheme` 토큰만 쓰고, 글자는 Dynamic Type 텍스트 스타일이라
// 큰 글자에서 잘리지 않고 줄바꿈한다. 탭 작업자는 고치지 말고 조합한다(모양을 바꿔야 하면 "기반 수정 요청").

/// 카드(새 디자인 C08: 반지름 24 · 1pt 테 + 위 빛 · 그림자 없음 · 안쪽 16 · 줄 사이 12). 행 목록은 `InsetGroup` + `GroupRow`.
/// `.glass` = 뒤로 무엇이 지나갈 때만(떠 있는 작은 유리 — TOKENS §5).
package struct AingCard<Content: View>: View {
    package enum Surface: Sendable { case solid, glass }

    private let padding: CGFloat
    private let surface: Surface
    private let content: Content

    package init(padding: CGFloat = MobileTheme.cardPadding, surface: Surface = .solid, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.surface = surface
        self.content = content()
    }

    package var body: some View {
        // 여러 자식을 넘겨도 카드 하나에 담는다(VStack 없이 수정자를 걸면 자식마다 카드가 따로 생긴다 — 데모 스크린샷 실측).
        VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
            content
        }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background {
                let shape = RoundedRectangle(cornerRadius: MobileTheme.radiusCard, style: .continuous)
                switch surface {
                case .solid: shape.fill(MobileTheme.surface).aingEdge(shape)
                case .glass: FloatingGlassBackground(shape: shape)
                }
            }
    }
}

/// 아바타: 원격 이미지(AsyncImage — URLCache) → 없거나 실패하면 그 사람의 **착용 캐릭터**(환경값 `\.appUserCharacters` 를 `userID` 로
/// 찾는다) → 캐릭터를 모를 때만 이니셜 원. 얼굴은 `PersonAvatar` 와 같은 `AppUserAvatarFace` 한 벌이다. 해시색은 맥
/// `CheckTheme.avatarColor(for:)` 와 같은 규칙.
///
/// **크기 정책은 여기 하나다**(`MobileAvatarScale`): 탭은 기본 글자 크기에서의 지름(`size`)만 넘기고, 글자가 커지면 이 부품이
/// 본문 글자 배율을 따라 키운다(작아지지는 않고, 상한 `MobileAvatarScale.maximum`). 예전에는 순위·나 탭만 제 `@ScaledMetric` 으로
/// 약 2.5배까지 키우고 메시지·오목은 그대로라, 같은 AX 크기에서 탭마다 아바타 크기가 달랐다(통합 검증 sheet-X).
/// 자리를 맞춰야 하는 빈 칸은 `AvatarSpacer` 를 쓴다. 내비게이션 막대처럼 높이가 고정된 곳은 `scalesWithText: false`.
package struct AvatarView: View {
    private let name: String
    private let url: URL?
    private let userID: String?
    private let baseSize: CGFloat
    private let scalesWithText: Bool
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1
    @Environment(\.appUserCharacters) private var characters

    /// - userID: 이 사람의 사용자 id(착용 캐릭터를 찾는 열쇠 — 기본값이 없다: 빠뜨리면 그 자리만 이니셜로 남는다).
    package init(name: String, url: URL?, userID: String?, size: CGFloat = 36, scalesWithText: Bool = true) {
        self.name = name
        self.url = url
        self.userID = userID
        self.baseSize = size
        self.scalesWithText = scalesWithText
    }

    private var size: CGFloat {
        scalesWithText ? MobileAvatarScale.side(base: baseSize, textScale: textScale) : baseSize
    }

    package var body: some View {
        let size = self.size
        return AppUserAvatarFace(avatar: characters.avatar(for: userID, photoURL: url), name: name, size: size)
            .frame(width: size, height: size)
            .clipShape(Circle())
            .accessibilityLabel(Text("\(name) 프로필 사진"))
    }
}

/// `AvatarView` 와 같은 폭의 빈 칸(묶음 말풍선의 아바타 자리 등). 같은 규칙으로 커진다.
package struct AvatarSpacer: View {
    private let baseSize: CGFloat
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1

    package init(size: CGFloat) {
        self.baseSize = size
    }

    package var body: some View {
        Color.clear.frame(width: MobileAvatarScale.side(base: baseSize, textScale: textScale), height: 1)
    }
}

/// 빈 화면(새 디자인 C19): 가운데 · 위아래 32 · 기호 34 `label3` · 사이 12 · 제목(옛 화면 — 15 / 600 `label`) · 한 줄 15 / 500 `label2`
/// · 사이 16 · 보조 단추 md 하나(채운 단추 아님). 아잉이 표정 그림은 자산이 오면(C18).
package struct EmptyStateView: View {
    private let systemImage: String
    private let title: String?
    private let message: String?
    private let actionTitle: String?
    private let action: (() -> Void)?

    package init(systemImage: String, title: String, message: String? = nil, actionTitle: String? = nil, action: (() -> Void)? = nil) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    /// 〔새 디자인 §10 · C19〕 제목 줄 없는 꼴 — 기호 + 한 줄 15 / 500 `label2`(안드로이드 `EmptyState(message, icon)` 과 같은 꼴).
    /// 카드 속 회색 한 줄로 그리던 빈 목록(순위 · 그룹 찾기)이 이것을 쓴다.
    package init(systemImage: String, message: String, actionTitle: String? = nil, action: (() -> Void)? = nil) {
        self.systemImage = systemImage
        self.title = nil
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    package var body: some View {
        VStack(spacing: 0) {
            Image(systemName: systemImage)
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(MobileTheme.label3)
                .accessibilityHidden(true)
                .padding(.bottom, 12)
            if let title {
                Text(title)
                    .font(MobileTheme.type15Strong)
                    .foregroundStyle(MobileTheme.label)
                    .multilineTextAlignment(.center)
            }
            if let message {
                Text(message)
                    .font(MobileTheme.type15)
                    .foregroundStyle(MobileTheme.label2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, title == nil ? 0 : 4)
            }
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(AingButtonStyle(.gray, size: .md))
                    .padding(.top, 16)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .accessibilityElement(children: .combine)
    }
}

/// 주 버튼(예전 이름) = `AingButtonStyle(.filled, size: .lg)` — 캡슐 · accentFill · 흰 글자 · 보이는 높이 50.
/// 새 코드는 `AingButtonStyle` · `AingButton` 을 바로 쓴다. 화면당 채운 버튼은 하나.
package struct AingPrimaryButtonStyle: ButtonStyle {
    private let fillsWidth: Bool

    package init(fillsWidth: Bool = true) {
        self.fillsWidth = fillsWidth
    }

    package func makeBody(configuration: Configuration) -> some View {
        AingButtonStyle(.filled, size: .lg, fillsWidth: fillsWidth).makeBody(configuration: configuration)
    }
}

/// 줄 안 안내(새 디자인 C21): **바탕 없는 한 줄** · 기호 16(정보 `label3` · 경고 `pending` · 오류 `danger`) · 13 / 500 `label2`.
/// 정보색 파랑은 없앴다. 원인과 할 일을 말하는 문장을 넣는다.
///
/// 〔1.0.27 · A15〕 정지로 막혔다는 글(`SuspensionAppealLines`)이면 끝에 [이의 신청]을 단다(환경 `suspensionAppeal` 이 있을 때만).
/// `trailingAction` 을 주면 그것이 앞선다(제보 화면 맨 위처럼 그 자리에서 할 일이 따로 있는 곳).
package struct InlineNotice: View {
    package enum Kind: Sendable { case info, warning, error }

    private let text: String
    private let kind: Kind
    private let trailingAction: (@MainActor () -> Void)?
    @Environment(\.suspensionAppeal) private var appeal

    package init(text: String, kind: Kind = .info, trailingAction: (@MainActor () -> Void)? = nil) {
        self.text = text
        self.kind = kind
        self.trailingAction = trailingAction
    }

    /// 끝에 설 [이의 신청]이 누를 일. nil 이면 단추 없음(지금 그대로).
    private var appealAction: (@MainActor () -> Void)? {
        if let trailingAction { return trailingAction }
        guard let appeal, SuspensionAppealLines.offersAppeal(text) else { return nil }
        return appeal.open
    }

    private var tint: Color {
        switch kind {
        case .info: return MobileTheme.label3
        case .warning: return MobileTheme.pending
        case .error: return MobileTheme.danger
        }
    }

    private var symbol: String {
        switch kind {
        case .info: return "info.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "xmark.octagon.fill"
        }
    }

    package var body: some View {
        if let appealAction {
            // 단추가 있으면 묶지 않는다(묶으면 화면 읽기가 단추를 누를 길을 잃는다).
            line { SuspensionAppealButton(action: appealAction) }
                .accessibilityElement(children: .contain)
        } else {
            line { EmptyView() }
                .accessibilityElement(children: .combine)
        }
    }

    private func line(@ViewBuilder trailing: () -> some View) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(text)
                .font(MobileTheme.type13)
                .foregroundStyle(MobileTheme.label2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            trailing()
        }
        .padding(.vertical, 4)
    }
}

/// 공용 [다시 시도] — 아이콘 · 문구 `MobileLoadText.retry` · **보이는 캡슐 자체가 44pt 이상**(누르는 곳 = 보이는 곳).
/// 탭마다 `.bordered`(약 32~35pt)·글자 링크·채운 버튼으로 갈리던 것을 하나로 모았다(통합 검증 E-rank-league · E-me-*).
/// 도는 중이면 스피너 + `MobileLoadText.retrying` 이고 눌리지 않는다(연타가 요청을 겹치지 않게).
package struct RetryButton: View {
    private let isRetrying: Bool
    private let action: () -> Void

    package init(isRetrying: Bool = false, action: @escaping () -> Void) {
        self.isRetrying = isRetrying
        self.action = action
    }

    package var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if isRetrying {
                    ProgressView().controlSize(.small)
                    Text(MobileLoadText.retrying)
                } else {
                    Image(systemName: "arrow.clockwise").accessibilityHidden(true)
                    Text(MobileLoadText.retry)
                }
            }
        }
        .buttonStyle(AingSecondaryButtonStyle())
        .disabled(isRetrying)
    }
}

/// 보조 단추 모양(새 디자인 C04 `.secondary` md — surface + 1pt 테 + 위 빛 · 15 / 500 `label` · **보이는 캡슐이 최소 44×44**)
/// — `RetryButton` · 설정 앱 열기 같은 한 줄 보조 동작. `.buttonStyle(.bordered)` 는 캡슐이 약 32~35pt 라 쓰지 않는다(통합 검증 실측).
package struct AingSecondaryButtonStyle: ButtonStyle {
    /// HIG 최소 누름 영역(pt).
    package static let minimumTarget: CGFloat = 44
    @Environment(\.isEnabled) private var isEnabled

    package init() {}

    package func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(MobileTheme.type15)
            .foregroundStyle(isEnabled ? MobileTheme.label : MobileTheme.label3Text)
            .lineLimit(1)
            .padding(.horizontal, 18)
            .frame(minWidth: Self.minimumTarget, minHeight: Self.minimumTarget)
            .background(Capsule().fill(MobileTheme.surface).aingEdge(Capsule()))
            .opacity(configuration.isPressed && isEnabled ? 0.75 : 1)
            .contentShape(Capsule())
            .fixedSize()
    }
}

/// 카드 안 한 절의 조회 실패: 경고 한 줄(무엇을 못 불러왔나) + `RetryButton`. 큰 글자에서는 버튼을 아래 줄로 내린다.
/// 탭 첫 화면 전체가 비었으면 이 행 대신 `EmptyStateView` 를 쓴다(`MobileLoadText` 머리 주석의 규칙).
package struct LoadFailureRow: View {
    private let text: String
    private let isRetrying: Bool
    private let retry: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize

    /// - Parameter retry: nil 이면 버튼 없이 한 줄만(같은 조회의 버튼이 바로 위 절에 있을 때).
    package init(_ text: String, isRetrying: Bool = false, retry: (() -> Void)?) {
        self.text = text
        self.isRetrying = isRetrying
        self.retry = retry
    }

    package var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
        layout {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(MobileTheme.pending)
                    .accessibilityHidden(true)
                Text(text)
                    .font(MobileTheme.type15)
                    .foregroundStyle(MobileTheme.label2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let retry {
                if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                RetryButton(isRetrying: isRetrying, action: retry)
            }
        }
        .frame(maxWidth: .infinity, minHeight: MobileTheme.rowHeight, alignment: .leading)
    }
}

/// 불러오는 중 한 줄(새 디자인 C19: 줄 높이 50 · 도는 원 `label2` + 15 / 500 `label2`).
package struct LoadingRow: View {
    private let text: String

    package init(_ text: String = "불러오는 중…") {
        self.text = text
    }

    package var body: some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
                .tint(MobileTheme.label2)
            Text(text)
                .font(MobileTheme.type15)
                .foregroundStyle(MobileTheme.label2)
            Spacer(minLength: 0)
        }
        .frame(minHeight: MobileTheme.rowHeight)
        .accessibilityElement(children: .combine)
    }
}

/// 숫자 배지(새 디자인 C07 — 안드로이드 `CountBadge` 와 같은 값): 높이 18 · 최소 폭 18 · 좌우 5 · `accentFill` + `onAccentFill` 11 / 700
/// · 조용(알림 끈 방) = `fill` + `label2` · 0 이하 = 그리지 않음 · 100 이상 '99+'. 글자가 커져도 상한 xxxLarge.
package struct CountBadge: View {
    private let count: Int
    private let muted: Bool

    package init(_ count: Int, muted: Bool = false) {
        self.count = count
        self.muted = muted
    }

    package var body: some View {
        if count > 0 {
            Text(CountBadgeRule.text(count))
                .font(MobileTheme.type11.monospacedDigit())
                .foregroundStyle(muted ? MobileTheme.label2 : MobileTheme.onAccentFill)
                .lineLimit(1)
                .padding(.horizontal, 5)
                .frame(minWidth: 18, minHeight: 18)
                .background(Capsule().fill(muted ? MobileTheme.fill : MobileTheme.accentFill))
                .fixedSize()
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
    }
}

/// 칸 막대(새 디자인 C14 — 주간 단계 · 첫 안내 쪽 점): `count` 칸 · 사이 4 · 높이 6 · 빈 칸 `fill` · 찬 칸 `accent`.
package struct StepBar: View {
    private let count: Int
    private let filled: Int

    package init(count: Int, filled: Int) {
        self.count = max(0, count)
        self.filled = filled
    }

    package var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<count, id: \.self) { index in
                Capsule()
                    .fill(index < filled ? MobileTheme.accent : MobileTheme.fill)
                    .frame(maxWidth: .infinity)
                    .frame(height: 6)
            }
        }
        .accessibilityElement()
        .accessibilityValue(Text("\(min(max(filled, 0), count))/\(count)"))
    }
}

/// 띠 한 줄(새 디자인 C21): 최소 52 · 반지름 18 · 좌우 12 · 사이 10 · `surface` + 테 · 위 빛(맨 위에 떠 있으면 `floating`).
/// 앞(얼굴 32 등) · 글(앞 15 / 600 + 뒤 15 / 500 `label2`) · 끝(13 / 600 `accent`) · 누르는 띠면 꺾쇠 16 `label3` · 눌림 75%.
package struct InfoBand<Leading: View>: View {
    private let title: String
    private let detail: String?
    private let trailingText: String?
    /// 끝 글 앞 점 7(사이 6 · `accent`) — 할 일(예: 게임 띠 '● 내 차례'). 기본 꺼짐.
    private let trailingDot: Bool
    private let floating: Bool
    private let action: (() -> Void)?
    private let leading: Leading

    package init(_ title: String, detail: String? = nil, trailingText: String? = nil, trailingDot: Bool = false, floating: Bool = false,
                 action: (() -> Void)? = nil, @ViewBuilder leading: () -> Leading) {
        self.title = title
        self.detail = detail
        self.trailingText = trailingText
        self.trailingDot = trailingDot
        self.floating = floating
        self.action = action
        self.leading = leading()
    }

    package var body: some View {
        if let action {
            Button(action: action) { band(chevron: true) }
                .buttonStyle(PressedOpacityStyle())
        } else {
            band(chevron: false)
        }
    }

    private func band(chevron: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: MobileTheme.radiusBand, style: .continuous)
        return HStack(spacing: 10) {
            leading
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title).font(MobileTheme.type15Strong).foregroundStyle(MobileTheme.label).lineLimit(2)
                if let detail {
                    Text(detail).font(MobileTheme.type15).foregroundStyle(MobileTheme.label2).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            if let trailingText {
                HStack(spacing: 6) {
                    if trailingDot { Circle().fill(MobileTheme.accent).frame(width: 7, height: 7) }
                    Text(trailingText).font(MobileTheme.type13Strong).foregroundStyle(MobileTheme.accent).lineLimit(1)
                }
            }
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(MobileTheme.label3)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .background {
            if floating { FloatingGlassBackground(shape: shape) } else { shape.fill(MobileTheme.surface).aingEdge(shape) }
        }
        .contentShape(shape)
    }
}

extension InfoBand where Leading == EmptyView {
    package init(_ title: String, detail: String? = nil, trailingText: String? = nil, floating: Bool = false, action: (() -> Void)? = nil) {
        self.init(title, detail: detail, trailingText: trailingText, floating: floating, action: action) { EmptyView() }
    }
}

/// 토스트(새 디자인 C21): 떠 있는 작은 유리 알약 · 최소 44 · 좌우 16 · 기호 17 `label2` · 15 / 500 `label` · 동작 15 / 600 `accent`
/// · 그림자 없음 · 두 줄까지(두 줄이면 반지름 18). 자리 · 보이는 시간은 부르는 화면이 정한다(아래 · 탭 막대 위 12 · 3초).
package struct AingToast: View {
    private let text: String
    private let systemImage: String?
    private let symbolTint: Color
    private let actionTitle: String?
    private let action: (() -> Void)?

    /// `symbolTint` — 기호 색(기본 `label2` · 실패 알림은 `danger` — 글은 늘 `label`).
    package init(_ text: String, systemImage: String? = nil, symbolTint: Color = MobileTheme.label2,
                 actionTitle: String? = nil, action: (() -> Void)? = nil) {
        self.text = text
        self.systemImage = systemImage
        self.symbolTint = symbolTint
        self.actionTitle = actionTitle
        self.action = action
    }

    package var body: some View {
        let shape = RoundedRectangle(cornerRadius: MobileTheme.radiusBand, style: .continuous)
        HStack(spacing: 8) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(symbolTint)
                    .accessibilityHidden(true)
            }
            Text(text)
                .font(MobileTheme.type15)
                .foregroundStyle(MobileTheme.label)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(AingButtonStyle(.plain, size: .md))
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, actionTitle == nil ? 16 : 6)
        .padding(.vertical, 6)
        .frame(minHeight: AingButtonMetrics.minimumTarget)
        .background(FloatingGlassBackground(shape: shape))
    }
}

/// 띠 · 카드 전체를 누를 때(눌림 = 불투명도 75%).
package struct PressedOpacityStyle: ButtonStyle {
    package init() {}

    package func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// 상대 시각("방금" · "5분 전" · "어제" …). `now` 는 스토어 시계에서 받는다(1분마다 다시 그리려면 부모가 TimelineView 로 감싼다).
package struct RelativeTimeText: View {
    private let date: Date
    private let now: Date

    package init(_ date: Date, now: Date) {
        self.date = date
        self.now = now
    }

    package var body: some View {
        Text(MobileRelativeTime.text(for: date, now: now))
            .monospacedDigit()
    }
}
#endif
