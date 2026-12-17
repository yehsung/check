import AppKit
import CheckCore
import SwiftUI

// 〔시험판 12-18 · 대표 요청 ⑦ 다시〕 캐릭터 뽑기 창에서 X 를 누르면 창만 사라지지 않고 직전 팝오버(탭바 화면)로 돌아오게.
// 11-03 실측(메모리 gacha-close-popover-fullscreen): 메뉴 막대가 숨은 전체 화면에서는 앱이 팝오버를 **새로 여는** 길이 없다 —
// 그래서 지금 문(`returnToMenuPopover` = 상태바 버튼 performClick)은 전체 화면에서 빈 화면을 남긴다. 다시 여는 계열은 재시도하지 않는다.
// 남은 두 안을 한 문에서 고른다(대표가 고르면 하나만 남기고 이 파일은 정리한다):
//  · A `hiddenPopover` — 열 때 팝오버를 **닫지 않고** 투명 · 클릭 통과로 숨겼다가 X 에서 되살린다. 앱의 다른 창을 앞으로 해도
//    팝오버는 그대로 떠 있다(09-10 실측 — `WindowTopAnchor.dismissMenuPopover` 표 1행). 되살리기는 '새로 열기'가 아니다.
//  · B `popoverScreen` — 창 없이 팝오버 상점 **안의 보기**로 기계를 세운다(루비 내역 · 확성기 쓰기와 같은 자리). ‹ · [닫기] 는 상점 [뽑기] 탭.

enum GachaPresentation: String, CaseIterable {
    /// 지금(0.4.8까지): 창을 띄우고 팝오버를 닫는다 · X 는 팝오버를 다시 열려 한다(전체 화면에선 못 연다).
    case window
    /// A안.
    case hiddenPopover = "hidden_popover"
    /// B안.
    case popoverScreen = "popover_screen"

    /// 시험판 실화면 비교용 스위치(기본은 지금 그대로). 앱 설정 화면에는 없다.
    static let defaultsKey = "check.proto.gachaPresentation"
    @MainActor static var testOverride: GachaPresentation?
    @MainActor static var current: GachaPresentation {
        if let testOverride { return testOverride }
        return UserDefaults.standard.string(forKey: defaultsKey).flatMap(GachaPresentation.init(rawValue:)) ?? .window
    }
}

// MARK: - A안: 팝오버를 숨겼다 되살리기

extension WindowTopAnchor {
    /// 숨겨 둔 팝오버 창(되살릴 때까지). 창 객체는 MenuBarExtra 가 쥔다 — 여기선 약하게 잡는다.
    private static weak var hiddenPopoverWindow: NSWindow?

    /// 지금 숨겨 둔 팝오버가 있는가(시험 · 로그 재료).
    static var hasHiddenMenuPopover: Bool { hiddenPopoverWindow != nil }

    /// 뽑기 창을 띄우기 **전에** 부른다: 떠 있는 팝오버를 닫지 않고 숨긴다(알파 0 · 클릭 통과). 떠 있지 않으면 아무것도 안 한다.
    @discardableResult
    static func hideMenuPopoverForWindow() -> Bool {
        guard let window = current?.window, isMenuPopoverPresented() else { return false }
        hiddenPopoverWindow = window
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        return true
    }

    /// 뽑기 창 X: 숨긴 팝오버를 되살린다. 그사이 팝오버가 닫혔으면(아이콘을 눌렀다 · 로그아웃) 예전 문으로 연다 — 그 문은 데스크톱에서만 먹는다.
    /// 클릭 처리 안에서 동기로 불러야 한다(`activateForKeyboardInput` 과 같은 까닭 — 사용자 이벤트 안에서만 활성화가 먹는다).
    @discardableResult
    static func revealHiddenMenuPopover() -> MenuPopoverPresentation {
        guard let window = hiddenPopoverWindow else { return returnToMenuPopover() }
        hiddenPopoverWindow = nil
        window.alphaValue = 1
        window.ignoresMouseEvents = false
        guard isMenuPopoverPresented() else { return returnToMenuPopover() }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        return .alreadyPresented
    }

    /// 팝오버 내용이 사라지거나 다시 설 때 — 숨긴 채 닫혔으면(아이콘 클릭이 보이지 않는 팝오버를 닫았다) 알파를 되돌려
    /// **다음에 여는 팝오버가 투명하게 서지 않게** 한다. MenuBarExtra 는 창 객체를 다시 쓴다.
    static func restoreHiddenMenuPopoverIfNeeded() {
        guard let window = hiddenPopoverWindow ?? current?.window, window.alphaValue < 1 else { return }
        hiddenPopoverWindow = nil
        window.alphaValue = 1
        window.ignoresMouseEvents = false
    }
}

// MARK: - B안: 팝오버 상점 안의 뽑기 보기

@MainActor
extension WorkTimerStore {
    /// B안 [뒤로] · 기계 [닫기] — 상점 [뽑기] 탭으로.
    func closeGachaScreenInPopover() {
        isGachaScreenInPopover = false
    }
}

/// B안: 상점 자리(316pt 칸)에 뽑기 기계를 세운다. 기계 화면(`CheckGachaWindowView` — 코어 · 폰과 한 벌)은 그대로 쓰고 칸 폭에 맞춰 줄인다.
struct CheckGachaPopoverScreen: View {
    @Bindable var store: WorkTimerStore
    let onBack: () -> Void
    /// 스냅샷 전용(앱은 nil): 기계 대신 그릴 무대 · 세울 [지금 입기].
    var previewMachine: AnyView?
    var previewWearID: String?

    @State private var state = GachaWindowState()

    static let width: CGFloat = CheckMenuView.contentColumnWidth
    static var scale: CGFloat { width / GachaWindowLayout.contentSize.width }
    static var machineHeight: CGFloat { (GachaWindowLayout.contentSize.height * scale).rounded() }
    static let headerHeight: CGFloat = 36

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                IconButton(icon: "chevron.left", help: "상점으로", action: onBack)
                Text(GachaText.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                Spacer(minLength: 6)
            }
            .padding(.horizontal, 12)
            .frame(height: Self.headerHeight)
            CheckGachaWindowView(store: store, state: state, onClose: onBack,
                                 previewMachine: previewMachine, previewWearID: previewWearID)
                // 팝오버는 늘 어두운 한 벌이다 — 그 안의 기계도 어둡게(밝은 모드에서 보라 기계가 어두운 팝오버 안에 박히지 않게).
                .environment(\.colorScheme, .dark)
                .scaleEffect(Self.scale, anchor: .topLeading)
                .frame(width: Self.width, height: Self.machineHeight, alignment: .topLeading)
                .clipped()
        }
        .frame(width: Self.width)
        .pagePanelStyle()
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onAppear { state.isOpen = true }
        .onDisappear { state.isOpen = false }
    }
}

extension CheckGachaPopoverScreen {
    /// 스냅샷 전용(팝오버 통째로 그릴 때 기계 무대를 넣는 자리). 앱은 늘 nil.
    @MainActor static var previewMachineForTests: AnyView?
    @MainActor static var previewWearIDForTests: String?
}
