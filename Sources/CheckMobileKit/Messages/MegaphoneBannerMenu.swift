#if os(iOS)
import CheckCore
import SwiftUI
import UIKit

// 〔폰 1.0.26 · 받은 확성기 배너 ···〕 신고하기 · 차단하기 메뉴(✕ 왼쪽 같은 원)와 그 결과 한 줄.
// 근거: 결재 #d_UMZl7FceLmbN('지난 확성기' 목록을 빼며 그 줄 ··· 의 신고 · 차단을 받은 배너로) · 대표 #d_XUlH4NKXHOvx
// "배너 ··· 는 신고 · 차단 두 줄만(세 기기 모두)" · 명세 모바일 디자인 megaphone-report-1212/SPEC.md §3 · §9.
// 카드 · 시트는 `MegaphoneBannerOverlay`, 고른 뒤 흐름은 `MobileAppModel+MegaphoneBannerReport`, 시계 붙들기는 코어 `holdForMenu`.
// 결과 한 줄의 3초(두 줄 4초)는 토스트의 시간이다 — 배너 카드는 여전히 제 시간을 세지 않는다.

/// 〔1.0.26 · 배너 ···〕 ✕ 와 같은 원(보이는 30 · `fill` 바탕 · `ellipsis` footnote bold `label2` — 프로필 ⋯ 과 같은 꼴, 누르는 자리 44).
/// 그림은 SwiftUI 가, 메뉴는 UIKit `UIButton.menu`(`showsMenuAsPrimaryAction`)가 맡는다 — SwiftUI `Menu` 는 열림 · 닫힘을 알려 주지 않아
/// 그 배너의 시계를 붙들 수 없다(SPEC megaphone-report-1212 §3-2 대안). 항목 순서는 고정(`.fixed` — 위로 열려도 신고하기 → 차단하기).
struct MegaphoneBannerMenuButton: View {
    let name: String
    let items: [MegaphoneBannerAction]
    let demoOpensMenu: Bool
    let onMenu: (Bool) -> Void
    let onPick: (MegaphoneBannerAction) -> Void

    var body: some View {
        ZStack {
            Image(systemName: "ellipsis")
                .font(.footnote.weight(.bold))
                .foregroundStyle(MobileTheme.label2)
                .frame(width: 30, height: 30)
                .background(Circle().fill(MobileTheme.fill))
                .accessibilityHidden(true)
            MegaphoneBannerMenuHost(accessibilityName: MegaphoneBannerPhoneText.menuAccessibilityLabel(name: name), items: items,
                                    demoOpensMenu: demoOpensMenu, onMenu: onMenu, onPick: onPick)
        }
        .frame(width: AingButtonMetrics.minimumTarget, height: AingButtonMetrics.minimumTarget)
        .padding(-(AingButtonMetrics.minimumTarget - 30) / 2)
    }
}

/// ··· 의 메뉴 그릇 — 투명한 `UIButton`(누르는 자리 44) 하나. 고르면 `onPick` · 열림/닫힘은 `onMenu`.
struct MegaphoneBannerMenuHost: UIViewRepresentable {
    let accessibilityName: String
    let items: [MegaphoneBannerAction]
    let demoOpensMenu: Bool
    let onMenu: (Bool) -> Void
    let onPick: (MegaphoneBannerAction) -> Void

    func makeUIView(context: Context) -> MegaphoneBannerMenuUIButton {
        let button = MegaphoneBannerMenuUIButton(type: .custom)
        button.showsMenuAsPrimaryAction = true
        button.preferredMenuElementOrder = .fixed
        button.isAccessibilityElement = true
        button.accessibilityTraits = .button
        #if DEBUG
        if demoOpensMenu { button.demoPresentMenuSoon() }
        #endif
        return button
    }

    func updateUIView(_ button: MegaphoneBannerMenuUIButton, context: Context) {
        button.onMenu = onMenu
        button.accessibilityLabel = accessibilityName
        let pick = onPick
        button.menu = UIMenu(children: items.map { action in
            UIAction(title: MegaphoneBannerPhoneText.menuTitle(action),
                     image: UIImage(systemName: MegaphoneBannerPhoneText.menuSymbol(action)),
                     attributes: action == .block ? .destructive : []) { _ in pick(action) }
        })
    }
}

/// 열림 · 닫힘을 알려 주는 단추(`UIControl` 의 메뉴 상호작용 대리 — 열 때 `willDisplayMenuFor` · 닫을 때 `willEndFor`).
final class MegaphoneBannerMenuUIButton: UIButton {
    var onMenu: ((Bool) -> Void)?

    override func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willDisplayMenuFor configuration: UIContextMenuConfiguration,
                                         animator: (any UIContextMenuInteractionAnimating)?) {
        super.contextMenuInteraction(interaction, willDisplayMenuFor: configuration, animator: animator)
        onMenu?(true)
    }

    override func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willEndFor configuration: UIContextMenuConfiguration,
                                         animator: (any UIContextMenuInteractionAnimating)?) {
        super.contextMenuInteraction(interaction, willEndFor: configuration, animator: animator)
        onMenu?(false)
    }

    #if DEBUG
    /// 데모 캡처 전용(`-AingCheckDemoMessages bannermenu`) — 합성 탭이 없어 메뉴를 스스로 연다. 시스템에 여는 공개 API 가 없어 DEBUG 에서만
    /// 비공개 선택자를 부른다(Release 에는 이 갈래가 컴파일되지 않는다). 없으면 조용히 아무것도 안 한다.
    func demoPresentMenuSoon() {
        MessagesDemoLaunch.afterBannerSettles { [weak self] in self?.demoPresentMenu() }
    }

    private func demoPresentMenu() {
        guard window != nil, let interaction = contextMenuInteraction else { return }
        let selector = NSSelectorFromString("_presentMenuAtLocation:")
        guard interaction.responds(to: selector) else { return }
        typealias Present = @convention(c) (AnyObject, Selector, CGPoint) -> Void
        let present = unsafeBitCast(interaction.method(for: selector), to: Present.self)
        present(interaction, selector, CGPoint(x: bounds.midX, y: bounds.midY))
    }
    #endif
}

/// 〔1.0.26 · 배너 ···〕 배너에서 한 신고 · 차단의 결과 한 줄(C21 토스트 — 성공 체크 `accent` · 실패 `danger`). 화면 뿌리 아래에 걸어
/// **어느 탭에서든** 한 번 그린다(배너는 어느 탭 위에나 뜨므로). 자리 = 탭 막대 위 12 · 3초(두 줄 4초) · 누르면 바로 닫힘 · 보이스오버는 바로 읽는다.
struct MegaphoneBannerResultOverlay: View {
    let messages: MessagesStore
    @State private var height: CGFloat = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            if let text = messages.bannerActionNotice {
                let isError = messages.bannerActionNoticeIsError
                AingToast(text, systemImage: isError ? "exclamationmark.circle" : "checkmark.circle.fill",
                          symbolTint: isError ? MobileTheme.danger : MobileTheme.accent)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
                    .padding(.horizontal, MobileTheme.sideMargin)
                    .padding(.bottom, MegaphoneBannerPhoneRules.resultToastBottomInset)
                    .transition(.opacity)
                    .onTapGesture { withAnimation { messages.clearBannerActionNotice(text) } }
                    .accessibilityAddTraits(.isStaticText)
                    .task(id: text) {
                        AccessibilityNotification.Announcement(text).post()
                        #if DEBUG
                        // 캡처 전용(`-AingCheckDemoMessages bannerresult`) — 찍을 때까지 둔다.
                        if MessagesDemoLaunch.holdsBannerResult(isDemo: messages.context.isDemo) { return }
                        #endif
                        let oneLine = MegaphoneBannerPhoneRules.resultToastSeconds(isTwoLines: false)
                        try? await Task.sleep(for: .seconds(oneLine))
                        if MegaphoneBannerPhoneRules.resultToastIsTwoLines(height: height) {
                            try? await Task.sleep(for: .seconds(MegaphoneBannerPhoneRules.resultToastSeconds(isTwoLines: true) - oneLine))
                        }
                        guard !Task.isCancelled else { return }
                        withAnimation { messages.clearBannerActionNotice(text) }
                    }
            }
        }
        // 빈 ZStack 은 손을 받지 않는다 — 한 줄 밖의 자리는 아래 화면을 그대로 누른다.
        .animation(.snappy, value: messages.bannerActionNotice)
    }
}
#endif
