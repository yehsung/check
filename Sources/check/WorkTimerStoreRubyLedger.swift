import CheckCore
import Foundation

// MARK: - 루비 내역 — 맥 배선 (0.4.4 · 기능 조사 A02, 서버 12-06 운영 #d_SQ2C6aK6RAgR)
//
// 판정(문 세 갈래 · 커서 · 중복 · 세대 가드)은 전부 코어 `RubyLedgerStore`(Sources/CheckCore/RubyLedger.swift 머리말)에 있다.
// 맥이 더하는 것은 **문 하나와 자리 하나**뿐이다:
//   · 문: 상점 머리의 잔액 칩 옆 '내역 ›'(`CheckShopPanel`). 레일 칸은 더하지 않는다(레일 8칸 높이 계약).
//   · 자리: 상점 패널 자리(`CheckMenuView` 의 상점 갈래가 이 페이지를 대신 그린다 — 지난 확성기와 같은 규약). 하위 패널 깃발이
//     아니다 — 상점 안의 보기라 토큰 행 게이트(`isSubPanelOpen`)는 상점 깃발이 이미 센다. [뒤로]는 상점 첫 화면으로 간다.
// 부르는 자리: 페이지 열기 · [이전 내역 더 보기] · [다시 시도]. 팝오버 열기 · 폴링 틱에서는 부르지 않는다.

@MainActor
extension WorkTimerStore {
    /// 루비 내역 페이지가 지금 상점 자리에 서 있는가 — 디스패치(`CheckMenuView`)가 **이 술어 하나**를 읽는다.
    /// 지난 확성기 페이지가 떠 있으면 그쪽이 먼저다(둘은 문이 달라 함께 열릴 일이 없지만, 겹쳐도 한 장만 선다).
    var isRubyLedgerShowing: Bool {
        isShopPanelVisible && rubyLedger.isOpen && !isMegaphoneFeedShowing
    }

    /// 상점 머리의 '내역 ›'. 상점이 열려 있을 때만 연다. 열면 확성기 작성기 · 뽑기 패널은 접는다(같은 자리를 빌리는 보기들).
    func openRubyLedger() {
        guard isShopPanelVisible, session != nil else { return }
        closeMegaphoneFeed()
        rubyLedger.open()
    }

    /// [뒤로] · 상점 닫기 · 상점 다시 열기. 받아 둔 줄은 남는다(다시 열면 곧바로 보이고 그 위로 새로 읽는다).
    func closeRubyLedger() {
        rubyLedger.close()
    }
}
