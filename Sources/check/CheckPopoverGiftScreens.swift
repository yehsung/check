import CheckCore
import SwiftUI

// 맥 0.4.9 — 캐릭터 뽑기 · 생일(선물) 받기를 **팝오버 안 화면**으로(대표 #d_VC9qFiwXjafs "B안으로 하고 0.4.9에 넣기").
// 대표 요청 ⑦(11-03 · 12-18 다시): "캐릭터 뽑기 창에서 엑스 누르면 사라지고 끝이 아닌 직전에 탭바 화면으로 돌아오게".
// 왜 창이 아닌가: 창을 띄우며 팝오버를 닫으면, X 에서 팝오버를 **다시 열어야** 한다 — 메뉴 막대가 숨은 전체 화면(크롬 등)에서는 앱이
// 팝오버를 새로 열 길이 없다(11-03 실측 · 메모리 gacha-close-popover-fullscreen). 팝오버 안 화면은 닫을 일이 없어 ‹ · [닫기] 가 늘 제자리로 간다.
//  · 뽑기: 상점 [뽑기] 탭 [뽑기 기계 열기] → 상점 자리(316pt 칸)에 기계. ‹ · [닫기] → 상점 [뽑기] 탭(루비 내역 · 확성기 쓰기와 같은 '상점 안의 보기').
//  · 선물: 홈 '다시 열기' 카드 · 상점 [선물 열기] → 그 자리에 받는 화면. ‹ · [닫기] · [지금 입기] → 들어온 화면. 선물이 **저절로** 도착해 뜨는
//    축하 창(팝오버 밖에서 — `followUpCakeGiftIfNeeded`)은 창 그대로다(돌아갈 팝오버가 없다).
// 기계 · 받는 화면은 창의 화면(`CheckGachaWindowView` · `CheckCakeGiftWindowView` — 폰과 한 벌인 기계)을 그대로 쓰고 칸 폭에 맞춰 줄인다.
// 팝오버는 늘 어두운 한 벌이라 그 안의 기계도 어둡게 그린다(밝은 모드 보라 기계가 어두운 팝오버 안에 박히지 않게).

@MainActor
extension WorkTimerStore {
    /// 뽑기 화면이 지금 상점 자리에 서 있는가 — 디스패치(`CheckMenuView` 상점 갈래)가 이 술어를 읽는다.
    var isGachaScreenShowing: Bool { isShopPanelVisible && isGachaScreenInPopover }

    /// 뽑기 화면 ‹ · 기계 [닫기] — 상점 [뽑기] 탭으로.
    func closeGachaScreenInPopover() {
        isGachaScreenInPopover = false
    }

    /// 지금 팝오버가 어느 화면인가(패널 깃발들) — 선물 받는 화면은 **연 화면 위에서만** 선다. 레일로 다른 화면에 가면 받는 화면은 내려가고
    /// 선물은 '다시 열기' 카드로 남는다(받지 않았으므로).
    var popoverPanelSignature: [Bool] {
        [isMessagePanelVisible, isFeedbackPanelVisible, isLeaderboardVisible, isTokenBoardVisible, isPokePanelVisible,
         isUltraPanelVisible, isMissionPanelVisible, isInsightsPanelVisible, isShopPanelVisible, isCharacterPanelVisible,
         isGroupPanelVisible]
    }

    /// 선물 받는 화면이 지금 팝오버 본문 자리에 서 있는가.
    var isCakeGiftScreenShowing: Bool {
        cakeGiftScreenSignature.map { $0 == popoverPanelSignature } ?? false
    }

    /// 받는 화면을 연 화면을 떠났으면(레일로 다른 화면) 받는 화면을 내린다 — 그 화면으로 돌아와도 받는 화면이 다시 솟지 않게.
    /// 팝오버가 닫히기만 한 것(화면 그대로)은 떠난 것이 아니다 — 다시 열면 받는 화면이 그대로 있다.
    func dropCakeGiftScreenIfLeft() {
        guard let opened = cakeGiftScreenSignature, opened != popoverPanelSignature else { return }
        closeCakeGiftWindow()
    }
}

/// 팝오버 안 화면 머리(‹ + 제목) — 루비 내역 · 확성기 쓰기 머리와 같은 꼴.
private struct PopoverScreenHeader: View {
    let title: String
    let backHelp: String
    let onBack: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            IconButton(icon: "chevron.left", help: backHelp, action: onBack)
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
            Spacer(minLength: 6)
        }
        .padding(.horizontal, 12)
        .frame(height: PopoverGiftScreenLayout.headerHeight)
    }
}

@MainActor
enum PopoverGiftScreenLayout {
    /// 팝오버 본문 칸 폭(= `CheckMenuView.contentColumnWidth`).
    static let width: CGFloat = CheckMenuView.contentColumnWidth
    static let headerHeight: CGFloat = 36
    /// 선물 받는 화면 머리 글(종류와 상관없이 하나).
    static let cakeHeaderTitle = "선물 받기"
    static func scale(for size: CGSize) -> CGFloat { width / size.width }
    static func height(for size: CGSize) -> CGFloat { (size.height * scale(for: size)).rounded() }
}

/// 상점 자리의 뽑기 기계.
struct CheckGachaPopoverScreen: View {
    @Bindable var store: WorkTimerStore
    let onBack: () -> Void
    /// 스냅샷 전용(앱은 nil): 기계 대신 그릴 무대 · 세울 [지금 입기].
    var previewMachine: AnyView?
    var previewWearID: String?

    /// 기계가 움직여도 되는가(보인다) — 화면이 서 있는 동안 열림. 팝오버가 닫히면 기계는 그리기를 멈춘다.
    @State private var state = GachaWindowState()

    var body: some View {
        let size = GachaWindowLayout.contentSize
        let scale = PopoverGiftScreenLayout.scale(for: size)
        VStack(spacing: 0) {
            PopoverScreenHeader(title: GachaText.title, backHelp: "상점으로", onBack: onBack)
            CheckGachaWindowView(store: store, state: state, onClose: onBack,
                                 previewMachine: previewMachine, previewWearID: previewWearID)
                .environment(\.colorScheme, .dark)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: PopoverGiftScreenLayout.width, height: PopoverGiftScreenLayout.height(for: size), alignment: .topLeading)
                .clipped()
        }
        .frame(width: PopoverGiftScreenLayout.width)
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

/// 팝오버 본문 자리의 선물 받는 화면(생일 · 술 한잔 · 빼빼로 · 센터 · 크리스마스 — 종류는 창과 같이 `cakeGiftPresented` 가 가른다).
struct CheckCakeGiftPopoverScreen: View {
    @Bindable var store: WorkTimerStore

    var body: some View {
        let size = CakeGiftWindowLayout.contentSize
        let scale = PopoverGiftScreenLayout.scale(for: size)
        VStack(spacing: 0) {
            // 머리는 화면 이름만 — 축하 글('생일 축하해요! 🎂' 등)은 바로 아래 받는 화면이 크게 말한다(두 번 쓰지 않는다 · r_eoxzJ).
            PopoverScreenHeader(title: PopoverGiftScreenLayout.cakeHeaderTitle,
                                backHelp: "닫기", onBack: { store.closeCakeGiftWindow() })
            CheckCakeGiftWindowView(store: store, onClose: { store.closeCakeGiftWindow() })
                .environment(\.colorScheme, .dark)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: PopoverGiftScreenLayout.width, height: PopoverGiftScreenLayout.height(for: size), alignment: .topLeading)
                .clipped()
        }
        .frame(width: PopoverGiftScreenLayout.width)
        .pagePanelStyle()
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onDisappear { store.dropCakeGiftScreenIfLeft() }
    }
}
