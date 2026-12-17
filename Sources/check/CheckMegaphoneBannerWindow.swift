import AppKit
import SwiftUI
import Observation
import CheckCore

// MARK: - 확성기 배너 창 (2026-10-30 · 계약 docs/plan/megaphone-banner-contract.md "맥 배너")
//
// 받은 확성기를 **마우스가 있는 화면 위쪽 가운데**, 메뉴바 아래 12pt 에 한 장씩 띄운다. 판정(한 번에 하나 · 1분 · 쉬고 0.4초 ·
// 호버 멈춤의 "남은 시간과 3초 중 긴 쪽" · 미룸)은 전부 코어 `MegaphoneBannerStore` 에 있고, 이 파일은 그 `current` 를 그리기만 한다.
//
// ① 창: `CheckMousePanel` 하위 — 키를 안 잡는다(대결 중 키보드를 훔치지 않는다) · 모든 스페이스 · 전체화면 보조 · 캐릭터 패널(.floating)
//    한 칸 위 · 화면 공유에 안 비친다. **시험 실행에서는 알파 0 + 모든 화면 밖(x = -30000)** — 케이크 선물 창과 같은 규약.
// ② 움직임: 창 자체는 제자리에 서고, 안의 카드가 위에서 0.25초 미끄러져 내려온다(창이 메뉴바 아래 끝까지 닿아 있어 카드가 메뉴바 밑에서
//    나온다). 닫을 때는 0.2초 올라간다. **불투명도는 미끄러짐에 쓰지 않는다** — 이징으로 불투명도를 깎으면 밀려나기 전에 사라진다.
//    동작 줄이기가 켜져 있으면 미끄러짐 없이 페이드만.
// ③ 호버: `NSTrackingArea`(.activeAlways — 키가 아닌 패널에서도 온다, 캐릭터 패널 방식). 들어오면 멈추고, 떠나면 다시 센다.
// ④ 단추는 [닫기]와 ··· 다. 처음엔 [닫기] 하나였다(2026-10-30 사용자 결정 — [답장] 은 뺐다: "닫기 버튼만 냅두고. 5초 지나면 자동으로
//    다시 올라가게". 시간은 2026-11-02 에 1분으로 바꿨다). 셋째 판(2026-12-12 · 결재 #d_UMZl7FceLmbN)이 지난 확성기 목록을 빼면서 그 줄에만
//    있던 신고 · 차단 · 그룹에서 내리기 · 운영자 내리기를 [닫기] 옆 ··· 로 옮겼다(항목이 없는 사람 — 내가 보낸 배너 — 에겐 ··· 가 없다).
//    ··· 는 AppKit 팝업 메뉴(`MegaphoneFeedRowPopup` — 키를 안 잡는 패널에서도 마우스로 고른다)이고, 떠 있는 동안 1분 타이머는 멈춘다.
//    신고 시트 · 차단 확인은 팝오버의 1:1 대화 자리에 선다(`WorkTimerStoreMegaphoneBannerMenu` 머리 주석 — 패널은 글을 칠 수 없다).
//    말풍선이 없으니 루트에 `.checkTooltipLayer()` 도 걸지 않는다(캐릭터 표는 보낸 사람 얼굴에 필요해 남는다).
//    그룹 이름은 붙이지 않는다 — 받는 확성기에 그룹 칸(team_id)이 오지 않는다(같은 머리 주석).

/// 배너 자리 계산(순수 함수 — 시험이 화면 없이 잰다).
enum MegaphoneBannerLayout {
    /// 화면 한 장의 두 틀(AppKit 좌표 — 아래가 0).
    struct Screen: Equatable {
        var frame: CGRect
        var visibleFrame: CGRect
    }

    /// 메뉴바(보이는 틀 위 끝)와 카드 사이.
    static let topGap: CGFloat = 12
    /// 화면 폭에서 뺄 양(좌우 24pt 씩).
    static let horizontalInset: CGFloat = 48
    /// 카드 최대 폭.
    static let maxWidth: CGFloat = 520
    /// 본문 최대 줄 수(접힌 배너). 넘치면 [더 보기] 가 서고, 누르면 전체 글로 펼쳐진다.
    /// 대표 결정(2026-11-10, 제보 "열심히 198자 써서 확성기 썼는데 잘렸어요"): "확성기가 한번에 나타낼 수 있는 글자수 넘어가면 표시를 안하는게
    /// 아니라 뒤에 내용들 볼 수 있는 버튼을 둬서 그거 누르면 전체 내용으로 뜨게끔 팝업창에 추가하자." — 4줄이면 한글 띄어쓰기 글 약 139자에서 접힌다.
    static let bodyLineLimit = 4
    /// 본문 폭(카드 최대 폭에서 안쪽 여백 14×2 · 아바타 36 · 간격 12 를 뺀 값).
    static let bodyMaxWidth: CGFloat = maxWidth - 14 * 2 - 36 - 12
    /// 카드 폭에서 본문 폭.
    static func bodyWidth(cardWidth: CGFloat) -> CGFloat { cardWidth - 14 * 2 - 36 - 12 }
    /// 본문 글꼴(배너 카드의 본문 Text 와 같은 값 — 넘침 판정이 같은 글꼴로 잰다).
    static func bodyFont() -> NSFont { NSFont.systemFont(ofSize: 17, weight: .semibold) }
    /// 넘침 판정의 여유 폭. 판정은 실제보다 **4pt 좁게** 잰다 — 넘치는데 [더 보기] 가 안 서는 쪽(글을 못 읽는다)을 막고,
    /// 경계에서 다 보이는데 단추가 서는 쪽(눌러도 같은 글)은 받아들인다.
    static let overflowSlack: CGFloat = 4

    /// 이 글이 접힌 배너(`bodyLineLimit` 줄)에 다 안 들어가는가 — [더 보기] 를 세울지. 배너에 실제로 그리는 글(마크다운 기호를 벗긴 것)로 잰다.
    static func needsMore(_ body: String, cardWidth: CGFloat) -> Bool {
        let text = ChatMarkdown.plainPreview(body)
        let font = bodyFont()
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        let width = max(40, bodyWidth(cardWidth: cardWidth) - overflowSlack)
        let rect = (text as NSString).boundingRect(with: NSSize(width: width, height: 100_000),
                                                   options: [.usesLineFragmentOrigin], attributes: [.font: font])
        return (rect.height / lineHeight).rounded() > CGFloat(bodyLineLimit)
    }
    /// ··· 단추의 글자(셋째 판 — 시안 `banner-group_v3`).
    static let moreTitle = "···"
    /// 미끄러져 내려오는 시간 · 올라가는 시간.
    static let enterDuration: TimeInterval = 0.25
    static let exitDuration: TimeInterval = 0.2
    /// 시험 실행에서 창을 세우는 자리(모든 화면 밖 — 케이크 선물 창과 같은 값).
    static let testParkingOrigin = NSPoint(x: -30_000, y: 200)

    /// 카드 폭 = min(화면 폭 − 48, 520).
    static func width(screenWidth: CGFloat) -> CGFloat {
        max(0, min(screenWidth - horizontalInset, maxWidth))
    }

    /// 마우스가 있는 화면(경계 포함). 어느 화면에도 없으면(이론상) 첫 화면.
    static func screen(containing point: CGPoint, in screens: [Screen]) -> Screen? {
        screens.first { screen in
            point.x >= screen.frame.minX && point.x <= screen.frame.maxX
                && point.y >= screen.frame.minY && point.y <= screen.frame.maxY
        } ?? screens.first
    }

    /// 카드 틀: 보이는 틀 위쪽 가운데, 메뉴바 아래 12pt.
    static func cardFrame(visibleFrame: CGRect, cardHeight: CGFloat) -> CGRect {
        let width = width(screenWidth: visibleFrame.width)
        return CGRect(x: (visibleFrame.midX - width / 2).rounded(), y: visibleFrame.maxY - topGap - cardHeight,
                      width: width, height: cardHeight)
    }

    /// 창 틀: 카드 + 그 위 12pt(메뉴바 아래 끝까지 — 카드가 메뉴바 밑에서 미끄러져 나오는 길).
    static func windowFrame(visibleFrame: CGRect, cardHeight: CGFloat) -> CGRect {
        let card = cardFrame(visibleFrame: visibleFrame, cardHeight: cardHeight)
        return CGRect(x: card.minX, y: card.minY, width: card.width, height: cardHeight + topGap)
    }
}

// MARK: - 패널

/// 배너 패널. 키를 잡지 않는다 — 대결 · 미니게임 · 다른 앱에서 치던 키를 가로채지 않는다(머리 주석 ①).
final class MegaphoneBannerPanel: CheckMousePanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// 시험 실행에서만 화면 안으로 끌어오기를 끈다(화면 밖 주차가 그대로 서게 — 케이크 선물 창과 같다).
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        guard CheckPanelVisibility.isRunningTests else { return super.constrainFrameRect(frameRect, to: screen) }
        return frameRect
    }

    /// 캐릭터 패널(.floating)보다 한 칸 위.
    static let bannerLevel = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)

    static func make() -> MegaphoneBannerPanel {
        let panel = MegaphoneBannerPanel(contentRect: NSRect(x: 0, y: 0, width: MegaphoneBannerLayout.maxWidth, height: 120),
                                         styleMask: [.borderless, .nonactivatingPanel],
                                         backing: .buffered, defer: false)
        panel.level = bannerLevel
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = false
        // NSPanel 기본값(true)이면 다른 앱을 쓰는 동안 배너가 숨는다 — 배너는 바로 그때 떠야 한다.
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.sharingType = .none
        panel.appearance = NSAppearance(named: .darkAqua)
        CheckPanelVisibility.apply(to: panel)
        return panel
    }
}

/// 호버 감지 뷰(창의 콘텐츠 뷰). `.activeAlways` 라 키가 아닌 패널에서도 들어옴/떠남이 온다.
final class MegaphoneBannerHoverView: NSView {
    var onHoverChanged: ((Bool) -> Void)?
    private(set) var hoverTrackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTrackingArea { removeTrackingArea(hoverTrackingArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    override func mouseEntered(with event: NSEvent) { onHoverChanged?(true) }
    override func mouseExited(with event: NSEvent) { onHoverChanged?(false) }
}

/// 첫 클릭부터 단추가 눌리는 호스팅 뷰(키가 아닌 패널 — 첫 클릭이 활성화에 먹히지 않게).
final class MegaphoneBannerHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

// MARK: - 화면 내용

/// 카드가 읽는 상태(컨트롤러가 쓴다).
@MainActor
@Observable
final class MegaphoneBannerPresentation {
    var banner: MegaphoneBanner?
    /// 카드가 제자리에 내려와 있는가(거짓이면 창 위로 숨어 있다 — 미끄러짐 · 페이드의 두 끝).
    var isShown = false
    var reduceMotion = false
    var width: CGFloat = MegaphoneBannerLayout.maxWidth
    /// 잰 카드 높이(숨은 자리 = 이만큼 + 12pt 위).
    var cardHeight: CGFloat = 120
    /// 글이 접힌 배너에 다 안 들어간다 — [더 보기] 를 세운다(`MegaphoneBannerLayout.needsMore`).
    var canExpand = false
    /// [더 보기] 를 눌러 전체 글로 펼쳤다(배너가 바뀌면 다시 접힌다).
    var isExpanded = false
    /// ··· 메뉴의 항목(셋째 판). 비면 ··· 가 서지 않는다 — 띄울 때 스토어 상태로 잰다(`megaphoneBannerActions`).
    var moreActions: [MegaphoneBannerAction] = []
}

struct MegaphoneBannerView: View {
    let presentation: MegaphoneBannerPresentation
    let store: WorkTimerStore?
    let onClose: () -> Void
    /// [더 보기] — 컨트롤러가 펼치고 창 높이를 다시 잰다.
    var onExpand: () -> Void = {}
    /// ··· — 컨트롤러가 메뉴를 띄운다(셋째 판).
    var onMore: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: MegaphoneBannerLayout.topGap)
            if let banner = presentation.banner {
                card(banner)
                    .offset(y: slideOffset)
                    .opacity(presentation.reduceMotion ? (presentation.isShown ? 1 : 0) : 1)
            }
        }
        .frame(width: presentation.width, alignment: .top)
        .clipped()
        .appUserAvatarCharacters(from: store)
        .environment(\.colorScheme, .dark)
    }

    /// 미끄러짐: 숨은 자리는 창 위(카드 높이 + 12pt). 동작 줄이기면 움직이지 않는다.
    private var slideOffset: CGFloat {
        guard !presentation.reduceMotion, !presentation.isShown else { return 0 }
        return -(presentation.cardHeight + MegaphoneBannerLayout.topGap)
    }

    private func card(_ banner: MegaphoneBanner) -> some View {
        HStack(alignment: .top, spacing: 12) {
            // 사진 → 착용 캐릭터 → (표가 모르는 사람) 기본 아잉.
            CheckAvatarView(name: banner.senderName, userID: banner.senderID, avatarURL: banner.senderAvatarURL,
                            size: 36, characterHint: "aing")
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text("📢").font(.system(size: 14))
                    Text(banner.senderName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(CheckTheme.secondaryText)
                        .lineLimit(1)
                    if banner.isOwn {
                        Text("· 모두의 화면에 이렇게 떴어요")
                            .font(.system(size: 12))
                            .foregroundStyle(CheckTheme.secondaryText)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                // 마크다운 기호는 벗긴다(대표 요청 2026-11-03 ③). 배너는 누르는 자리가 아니라 링크는 글자로만 보인다.
                Text(ChatMarkdown.plainPreview(banner.body))
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(presentation.isExpanded ? nil : MegaphoneBannerLayout.bodyLineLimit)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    // 넘칠 때만 선다 · 펼친 뒤엔 사라진다(같은 줄이라 카드 높이를 바꾸지 않는다).
                    if presentation.canExpand && !presentation.isExpanded {
                        bannerButton("더 보기", action: onExpand)
                    }
                    // 셋째 판: 신고 · 차단 · 그룹에서 내리기 · 운영자 내리기(지난 확성기 줄 ··· 에서 옮겨 옴). 항목이 없으면 서지 않는다.
                    if !presentation.moreActions.isEmpty {
                        moreButton(presentation.moreActions)
                    }
                    bannerButton("닫기", action: onClose)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(CheckTheme.background.opacity(0.97))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(CheckTheme.border, lineWidth: 1)
        )
    }

    /// ··· — [닫기]와 같은 캡슐(글자 대신 점 셋 · 좌우가 조금 좁다). 누르면 컨트롤러가 메뉴를 띄운다.
    private func moreButton(_ actions: [MegaphoneBannerAction]) -> some View {
        Button(action: onMore) {
            Text(MegaphoneBannerLayout.moreTitle)
                .font(.system(size: 12, weight: .semibold))
                .tracking(1)
                .foregroundStyle(CheckTheme.primaryText)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(CheckTheme.trackFill))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(actions.map(\.feedRowAction.title).joined(separator: " · "))
    }

    private func bannerButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(CheckTheme.primaryText)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Capsule().fill(CheckTheme.trackFill))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 컨트롤러

/// 배너 스토어의 `current` 를 지켜보다 창을 띄우고 내린다. 앱 시작 때 오버레이 컨트롤러를 만든 **뒤에** `start()` 한다(AppDelegate).
@MainActor
final class MegaphoneBannerWindowController {
    /// 바깥 세계로 나가는 문(시험은 가짜로 갈아 끼운다 — 진짜 팝오버 단추를 누르지 않는다).
    struct Hooks {
        var mouseLocation: @MainActor () -> CGPoint
        var screens: @MainActor () -> [MegaphoneBannerLayout.Screen]
        var reduceMotion: @MainActor () -> Bool
        /// 퇴장 애니메이션이 끝난 뒤 창을 내리는 타이머.
        var schedule: @MainActor (_ after: TimeInterval, _ fire: @escaping @MainActor () -> Void) -> Void
        /// ··· 메뉴(셋째 판). 진짜는 AppKit 팝업 — 고를 때까지 돌아오지 않는다(고르면 `onSelect` 를 부르고 돌아온다).
        /// 시험은 가짜로 갈아 끼운다(기본값은 아무것도 안 띄운다 — 진짜 메뉴는 스위트를 멈춘다).
        var presentMenu: @MainActor (_ actions: [MegaphoneBannerAction],
                                     _ onSelect: @escaping @MainActor (MegaphoneBannerAction) -> Void) -> Void = { _, _ in }
        /// 팝오버를 연다(신고 시트 · 차단 확인이 그 안 1:1 대화 자리에 선다). 기본값은 아무것도 안 한다 — 진짜 상태바 단추를 누르지 않는다.
        var presentPopover: @MainActor () -> Void = {}

        static var live: Hooks {
            Hooks(
                mouseLocation: { NSEvent.mouseLocation },
                screens: { NSScreen.screens.map { MegaphoneBannerLayout.Screen(frame: $0.frame, visibleFrame: $0.visibleFrame) } },
                reduceMotion: { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion },
                schedule: { after, fire in
                    DispatchQueue.main.asyncAfter(deadline: .now() + after) { MainActor.assumeIsolated { fire() } }
                },
                presentMenu: { actions, onSelect in
                    // 팝업은 지난 확성기 줄과 같은 부품(글 · 순서가 한 벌) — 배너 항목은 신고 · 차단 둘뿐이라 가름줄이 서지 않는다.
                    MegaphoneFeedRowPopup.present(actions.map(\.feedRowAction)) { choice in
                        MainActor.assumeIsolated {
                            if let action = MegaphoneBannerAction(feedRowAction: choice) { onSelect(action) }
                        }
                    }
                },
                presentPopover: { WindowTopAnchor.presentMenuPopover() }
            )
        }
    }

    let store: WorkTimerStore
    var hooks: Hooks
    let presentation = MegaphoneBannerPresentation()
    private(set) var panel: MegaphoneBannerPanel?
    private(set) var hoverView: MegaphoneBannerHoverView?
    /// 표시 의도(헤드리스 검증 지점 — `isVisible` 은 이 저장소에서 거짓말한 적이 있다).
    private(set) var isOpen = false
    /// 마지막으로 계산한 카드 틀(시험 실행에서는 창이 화면 밖에 서므로 이것이 "어디에 떴을까"의 답이다).
    private(set) var lastCardFrame: CGRect?
    /// 마지막으로 띄운 화면의 보이는 틀([더 보기] 로 펼칠 때 같은 자리를 다시 계산한다).
    private var lastVisibleFrame: CGRect?
    private var shownBannerID: String?
    private var started = false
    private var generation = 0
    /// ··· 메뉴가 떠 있다(그동안 오는 호버 떠남은 타이머를 다시 세지 않는다 — 메뉴로 마우스를 옮긴 것이다).
    private(set) var isMenuOpen = false

    init(store: WorkTimerStore, hooks: Hooks = .live) {
        self.store = store
        self.hooks = hooks
    }

    /// 지켜보기를 시작한다(멱등).
    func start() {
        guard !started else { return }
        started = true
        arm()
        apply()
    }

    /// 지켜보기를 멈추고 창을 내린다(시험 정리 · 앱 종료).
    func stop() {
        started = false
        generation += 1
        isOpen = false
        shownBannerID = nil
        panel?.orderOut(nil)
    }

    private func arm() {
        withObservationTracking {
            _ = store.megaphoneBanner.current
            _ = store.isMegaphoneBannerDeferred
        } onChange: { [weak self] in
            // onChange 는 값이 바뀌기 직전(willSet)에 온다 — 한 틱 뒤 메인 액터에서 새 값을 읽는다.
            Task { @MainActor in self?.applyThenRearm() }
        }
    }

    private func applyThenRearm() {
        guard started else { return }
        apply()
        arm()
    }

    /// 지금 상태대로 맞춘다: 미룸이 바뀌었으면 스토어에 알리고(떠 있던 배너를 줄로 되돌리거나 · 기다리던 것을 띄운다), `current` 를 그린다.
    func apply() {
        store.megaphoneBannerDeferralMayHaveChanged()
        if let banner = store.megaphoneBanner.current {
            show(banner)
        } else {
            hide()
        }
    }

    // MARK: 단추 · 호버

    /// [닫기].
    func close() {
        store.megaphoneBanner.dismissCurrent()
    }

    /// [더 보기] — 같은 자리(위 끝 고정)에서 전체 글 높이로 펼친다. 넘치지 않는 배너 · 이미 펼친 배너에서는 아무것도 안 한다.
    func expand() {
        guard isOpen, let banner = presentation.banner, presentation.canExpand, !presentation.isExpanded,
              let visible = lastVisibleFrame, let panel else { return }
        presentation.isExpanded = true
        let cardHeight = Self.measureCardHeight(banner: banner, width: presentation.width, expanded: true)
        presentation.cardHeight = cardHeight
        let frame = MegaphoneBannerLayout.windowFrame(visibleFrame: visible, cardHeight: cardHeight)
        lastCardFrame = MegaphoneBannerLayout.cardFrame(visibleFrame: visible, cardHeight: cardHeight)
        if CheckPanelVisibility.isRunningTests {
            panel.setFrame(NSRect(origin: MegaphoneBannerLayout.testParkingOrigin, size: frame.size), display: false)
        } else {
            panel.setFrame(frame, display: true)
        }
    }

    /// ··· — 지금 상태로 항목을 다시 재고 메뉴를 띄운다. 메뉴가 떠 있는 동안 그 배너 한 장의 1분 시계를 붙든다(공용 코어
    /// `holdForMenu` — 그동안 다시 세기는 무시되고, 닫힘 소식이 끊겨도 60초 뒤 저절로 풀린다). 닫히면 풀고(남은 시간과 3초 중 긴 쪽),
    /// 마우스가 배너 위면 호버 멈춤으로 다시 멈춘다.
    func openMoreMenu() {
        guard isOpen, !isMenuOpen, let banner = presentation.banner else { return }
        let actions = store.megaphoneBannerActions(for: banner)
        presentation.moreActions = actions
        guard !actions.isEmpty else { return }
        isMenuOpen = true
        store.megaphoneBanner.holdForMenu(true, megaphoneID: banner.megaphoneID)
        hooks.presentMenu(actions) { [weak self] choice in self?.perform(choice, banner: banner) }
        isMenuOpen = false
        // 고른 것이 배너를 내렸으면(시트를 세움) 붙들기는 이미 풀렸다 — 같은 id 가 아니면 코어가 무시한다.
        store.megaphoneBanner.holdForMenu(false, megaphoneID: banner.megaphoneID)
        let inside = lastCardFrame.map { $0.contains(hooks.mouseLocation()) } ?? false
        if inside, store.megaphoneBanner.current?.megaphoneID == banner.megaphoneID { store.megaphoneBanner.pauseTimer() }
    }

    /// 메뉴에서 고른 것(신고 · 차단 둘뿐 — #d_XUlH4NKXHOvx). 팝오버의 1:1 대화 자리에 시트를 세우고 팝오버를 연다.
    func perform(_ action: MegaphoneBannerAction, banner: MegaphoneBanner) {
        if store.openMegaphoneBannerSafetySheet(action, banner: banner) { hooks.presentPopover() }
    }

    /// 마우스가 배너에 들어왔다/떠났다 — 멈춤 · 다시 세기(남은 시간과 3초 중 긴 쪽)는 스토어가 정한다.
    func hoverChanged(_ inside: Bool) {
        // 메뉴가 떠 있는 동안의 떠남은 메뉴로 옮긴 것이다 — 닫힐 때 `openMoreMenu` 가 다시 정한다.
        if isMenuOpen && !inside { return }
        if inside {
            store.megaphoneBanner.pauseTimer()
        } else {
            store.megaphoneBanner.resumeTimer()
        }
    }

    // MARK: 띄우기 · 내리기

    private func show(_ banner: MegaphoneBanner) {
        // 같은 배너의 정보만 얹힌 경우(새로고침이 아바타를 맞췄다) — 다시 미끄러지지 않는다.
        if isOpen, shownBannerID == banner.megaphoneID {
            presentation.banner = banner
            // 새로고침이 보낸 사람 · 메시지 id 를 맞췄으면 ··· 항목도 다시 잰다(같은 줄이라 높이는 그대로).
            presentation.moreActions = store.megaphoneBannerActions(for: banner)
            return
        }
        guard let panel = ensurePanel() else { return }
        generation += 1
        shownBannerID = banner.megaphoneID
        let screen = MegaphoneBannerLayout.screen(containing: hooks.mouseLocation(), in: hooks.screens())
        let visible = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1_440, height: 900)
        let reduce = hooks.reduceMotion()
        presentation.reduceMotion = reduce
        presentation.isShown = false
        presentation.width = MegaphoneBannerLayout.width(screenWidth: visible.width)
        presentation.banner = banner
        presentation.isExpanded = false
        presentation.canExpand = MegaphoneBannerLayout.needsMore(banner.body, cardWidth: presentation.width)
        presentation.moreActions = store.megaphoneBannerActions(for: banner)
        lastVisibleFrame = visible
        let cardHeight = Self.measureCardHeight(banner: banner, width: presentation.width)
        presentation.cardHeight = cardHeight
        let frame = MegaphoneBannerLayout.windowFrame(visibleFrame: visible, cardHeight: cardHeight)
        lastCardFrame = MegaphoneBannerLayout.cardFrame(visibleFrame: visible, cardHeight: cardHeight)
        if CheckPanelVisibility.isRunningTests {
            panel.setFrame(NSRect(origin: MegaphoneBannerLayout.testParkingOrigin, size: frame.size), display: false)
        } else {
            panel.setFrame(frame, display: false)
        }
        // 키를 잡지 않고 맨 앞에 선다.
        panel.orderFrontRegardless()
        isOpen = true
        if CheckPanelVisibility.isRunningTests {
            presentation.isShown = true
        } else {
            let token = generation
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.generation == token else { return }
                    withAnimation(reduce ? .linear(duration: MegaphoneBannerLayout.enterDuration)
                                         : .easeOut(duration: MegaphoneBannerLayout.enterDuration)) {
                        self.presentation.isShown = true
                    }
                }
            }
            // 이미 마우스가 그 자리에 있다(앞 배너 위에 올려 둔 채 다음 장이 떴다) — 들어옴 알림이 다시 오지 않으니 여기서 멈춘다.
            if frame.contains(hooks.mouseLocation()) { hoverChanged(true) }
        }
    }

    private func hide() {
        guard isOpen else { return }
        isOpen = false
        shownBannerID = nil
        generation += 1
        let token = generation
        if CheckPanelVisibility.isRunningTests {
            presentation.isShown = false
            panel?.orderOut(nil)
            presentation.banner = nil
            return
        }
        withAnimation(presentation.reduceMotion ? .linear(duration: MegaphoneBannerLayout.exitDuration)
                                                : .easeIn(duration: MegaphoneBannerLayout.exitDuration)) {
            presentation.isShown = false
        }
        hooks.schedule(MegaphoneBannerLayout.exitDuration + 0.05) { [weak self] in
            // 그 사이 다음 배너가 떴으면 그 창을 내리지 않는다.
            guard let self, self.generation == token else { return }
            self.panel?.orderOut(nil)
            self.presentation.banner = nil
        }
    }

    /// 카드 높이를 잰다(폭 고정 — 본문 줄 수만큼 자란다). 떠 있는 호스팅 뷰는 관찰 갱신이 다음 틱에 와서 방금 바꾼 값을 못 잰다 —
    /// 그 값으로 처음부터 그리는 잼 전용 호스팅 뷰를 하나 세워 잰다.
    static func measureCardHeight(banner: MegaphoneBanner, width: CGFloat, expanded: Bool = false) -> CGFloat {
        let probe = MegaphoneBannerPresentation()
        probe.banner = banner
        probe.width = width
        probe.isShown = true
        probe.canExpand = MegaphoneBannerLayout.needsMore(banner.body, cardWidth: width)
        probe.isExpanded = expanded
        let view = NSHostingView(rootView: MegaphoneBannerView(presentation: probe, store: nil, onClose: {}))
        let total = view.fittingSize.height
        return max(60, (total - MegaphoneBannerLayout.topGap).rounded(.up))
    }

    private func ensurePanel() -> MegaphoneBannerPanel? {
        if let panel { return panel }
        let created = MegaphoneBannerPanel.make()
        let hover = MegaphoneBannerHoverView(frame: created.contentLayoutRect)
        hover.autoresizingMask = [.width, .height]
        hover.onHoverChanged = { [weak self] inside in self?.hoverChanged(inside) }
        let hosting = MegaphoneBannerHostingView(rootView: MegaphoneBannerView(
            presentation: presentation, store: store,
            onClose: { [weak self] in self?.close() },
            onExpand: { [weak self] in self?.expand() },
            onMore: { [weak self] in self?.openMoreMenu() }
        ))
        // 고유 크기만 알린다 — 최소·최대 크기 제약을 걸면 창 틀(자리 계산이 정한다)과 다툰다.
        hosting.sizingOptions = [.intrinsicContentSize]
        hosting.frame = hover.bounds
        hosting.autoresizingMask = [.width, .height]
        hover.addSubview(hosting)
        created.contentView = hover
        hover.updateTrackingAreas()
        panel = created
        hoverView = hover
        return created
    }
}
