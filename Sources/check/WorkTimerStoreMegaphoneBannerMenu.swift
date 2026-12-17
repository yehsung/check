import CheckCore
import Foundation

// MARK: - 받는 확성기 배너의 ··· (맥 셋째 판 2026-12-12 · 대표 결재 #d_UMZl7FceLmbN · #d_XUlH4NKXHOvx)
//
// 대표 5번 "지난 확성기 내역 보여주는거 너무 난잡하다. 하지말자" — 지난 확성기 목록과 그리로 가는 문을 맥에서 뺐다. 그 목록 줄 ··· 에만
// 있던 **신고 · 차단**은 받는 배너의 ··· 로 옮긴다(같은 판에서 — 신고 길이 비는 판이 없게).
// 대표 #d_XUlH4NKXHOvx "배너 ··· 는 신고 · 차단 두 줄만(세 기기 모두)" — '그룹에서 내리기' · 운영자 '내리기'는 배너에 두지 않는다.
// 항목 표 · 대상 · 고르는 순간의 배너는 맥 · 폰 공용 코어(`MegaphoneBannerActions` — 27ddb6bb6)가 정한다.
//
// ── 어디에 띄우는가 ──
// 배너 패널은 키를 안 잡는다(대결 중 키보드를 훔치지 않는다) — 신고 시트의 '자세히' 칸에 글을 칠 수 없다. 그래서 [신고하기] · [차단하기]는
// **팝오버를 열고 보낸 사람과의 1:1 대화 자리에** 시트를 세운다(대화 머리 ··· → 신고 · 차단과 같은 자리 · 같은 시트 · 같은 결과 줄).
// 차단하면 대화가 닫히고 콕 목록에 결과 줄이 선다(지금 1:1 머리 ··· 차단과 같은 길) · 그 사람 배너는 줄에서도 빠진다(`dropSender`).
// 시트를 세우면 그 배너는 내린다(`dismiss(megaphoneID:)` — 그 사이 다음 장이 떴으면 그 장은 그대로).
// 신고는 그 확성기 한 건을 싣는다 — 받는 사람마다 넣은 `messages` 한 줄(`megaphone_inbox` 의 message_id)이 있어 `report_content(p_message_id)`
// 가 본문을 신고 표에 남긴다. 푸시로만 알고 아직 맞추지 못한 배너(message_id 없음)는 사람 신고로 접힌다.

extension MegaphoneBannerAction {
    /// 팝업 메뉴 부품(`MegaphoneFeedRowPopup`)의 같은 항목 — 글 · 순서를 지난 확성기 줄과 한 벌로 쓴다.
    var feedRowAction: MegaphoneFeedRowAction {
        switch self {
        case .report: return .report
        case .block: return .block
        }
    }

    /// 팝업에서 고른 항목 → 배너 항목(배너 메뉴에 없는 내리기 둘은 nil).
    init?(feedRowAction: MegaphoneFeedRowAction) {
        switch feedRowAction {
        case .report: self = .report
        case .block: self = .block
        case .groupHide, .adminHide: return nil
        }
    }
}

@MainActor
extension WorkTimerStore {
    /// 이 배너의 ··· 항목 — 신고 · 차단 둘(내 배너 · 보낸 사람 모름 · 자리값이면 비어 ··· 가 서지 않는다). 메뉴를 열 때마다 다시 잰다.
    func megaphoneBannerActions(for banner: MegaphoneBanner) -> [MegaphoneBannerAction] {
        MegaphoneBannerActions.items(for: banner, me: session?.userID)
    }

    /// ··· → [신고하기] · [차단하기]. 보낸 사람과의 1:1 대화 자리에 시트를 세운다(팝오버를 여는 것은 부르는 쪽 — 배너 컨트롤러).
    /// 대상은 **메뉴를 연 그 배너**다(아직 떠 있으면 새로고침이 맞춘 그 최신 값). 시트를 세웠으면 그 배너를 내리고 참을 돌려준다.
    @discardableResult
    func openMegaphoneBannerSafetySheet(_ action: MegaphoneBannerAction, banner opened: MegaphoneBanner) -> Bool {
        guard session != nil, !isSendingReport else { return false }
        let banner = MegaphoneBannerActions.chosen(opened: opened, current: megaphoneBanner.current)
        guard let target = MegaphoneBannerActions.target(for: banner, me: session?.userID) else { return false }
        openMessagePanel(peer: target.peerID, from: .overlay)
        switch action {
        case .report:
            if let messageID = target.messageID {
                openReport(BlockReportTarget(peerID: target.peerID, peerName: target.peerName, messageID: messageID,
                                             messageBody: target.body), surface: .message)
            } else {
                openReport(BlockReportTarget(peerID: target.peerID, peerName: target.peerName), surface: .message)
            }
        case .block:
            openBlockConfirm(BlockReportTarget(peerID: target.peerID, peerName: target.peerName), surface: .message)
        }
        guard blockReportSheet(on: .message) != nil else { return false }
        megaphoneBanner.dismiss(megaphoneID: target.megaphoneID)
        return true
    }

    // MARK: 확성기 쓰기 화면 · 콕 위 울트라 문 (셋째 판)

    /// 확성기 쓰기 화면이 상점 자리에 서 있는가(셋째 판 4-2-1 — '‹ 확성기 · 💎30' 따로 된 한 화면). 디스패치(`CheckMenuView`)가 이 술어
    /// 하나를 읽는다. 깃발은 작성기 열림(`megaphone.isComposerOpen`) 그대로다 — 상점 [소모품]의 확성기 카드가 연다.
    var isMegaphoneScreenShowing: Bool {
        isShopPanelVisible && megaphone.isComposerOpen
    }

    /// 쓰기 화면의 ‹ — 상점(들어온 곳 [소모품])으로 돌아간다. 쓰던 글은 남는다(`MegaphoneStore.close`).
    func closeMegaphoneScreen() {
        guard megaphone.isComposerOpen else { return }
        toggleMegaphoneComposer()
    }

    /// 콕 위 울트라 0개 '상점에서 사기 ›'(셋째 판 4-2-2). 상점을 연다.
    /// ⚠️ 통합: a 갈래의 `openShop(tab: .consumables, select: .ultra, origin: .poke)` 가 들어오면 그 한 줄로 바꾼다([소모품] 탭 · 울트라를
    /// 고른 채 · ‹ 는 콕으로). 이 갈래에는 그 문이 아직 없어 상점 첫 화면을 연다.
    func openShopForUltraFromPoke() {
        guard !isShopPanelVisible else { return }
        toggleShopPanel()
    }
}
