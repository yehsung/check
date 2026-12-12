import CheckCore
import Foundation

// MARK: - 받는 확성기 배너의 ··· (맥 셋째 판 2026-12-12 · 대표 결재 #d_UMZl7FceLmbN)
//
// 대표 5번 "지난 확성기 내역 보여주는거 너무 난잡하다. 하지말자" — 지난 확성기 목록과 그리로 가는 문을 맥에서 뺐다. 그 목록 줄 ··· 에만
// 있던 **신고 · 차단 · 그룹에서 내리기 · 운영자 내리기**는 받는 배너의 ··· 로 옮긴다(같은 판에서 — 신고 길이 비는 판이 없게).
// 항목 표는 지난 확성기 줄과 같은 `MegaphoneFeedRowAction` 을 다시 쓴다(글 · 그림 · 순서가 한 벌).
//
// ── 어디에 띄우는가 ──
// 배너 패널은 키를 안 잡는다(대결 중 키보드를 훔치지 않는다) — 신고 시트의 '자세히' 칸에 글을 칠 수 없다. 그래서 [신고하기] · [차단하기]는
// **팝오버를 열고 보낸 사람과의 1:1 대화 자리에** 시트를 세운다(대화 머리 ··· → 신고 · 차단과 같은 자리 · 같은 시트 · 같은 결과 줄).
// 차단하면 대화가 닫히고 콕 목록에 결과 줄이 선다(지금 1:1 머리 ··· 차단과 같은 길). 시트를 세우면 배너는 내린다(그 배너의 일은 끝났다).
// 신고는 그 확성기 한 건을 싣는다 — 받는 사람마다 넣은 `messages` 한 줄(`megaphone_inbox` 의 message_id)이 있어 `report_content(p_message_id)`
// 가 본문을 신고 표에 남긴다. 푸시로만 알고 아직 맞추지 못한 배너(message_id 없음)는 사람 신고로 접힌다.
//
// ── 그룹 이름 · [그룹에서 내리기] ──
// 받는 확성기에는 그룹 칸이 없다 — `megaphone_inbox` 줄도 실시간 'megaphone' 신호도 team_id 를 안 싣는다(서버 G05 · 이번 결재에 서버 변경 없음).
// 그래서 배너 이름 옆 그룹 이름은 넣지 않는다(인계 4-2-3: "못 받으면 그룹 이름은 넣지 말고"). [그룹에서 내리기](`team_megaphone_hide` —
// 서버가 그 확성기의 그룹과 내 역할을 다시 본다)는 **내가 든 그룹 모두에서 그룹장 · 부그룹장일 때만** 세운다 — 어느 그룹에서 온 확성기든
// 내릴 수 있는 사람에게만 서고(그룹 하나면 그 그룹의 그룹장 · 부그룹장), 서버가 '권한 없음'으로 거절할 항목은 세우지 않는다.
//
// ── 내리기 결과 ──
// 성공하면 배너를 내린다(내린 글이 화면에 남지 않게). 결과 한 줄은 팝오버 아래 결과 줄(`showGroupReportNoticeWhenSeen` — 닫혀 있으면
// 다음에 열 때)로 간다. 배너는 단추 줄 말고 글 자리를 더 만들지 않는다.

/// 배너 ··· 규칙(순수 — 결정적 검증 지점). 지난 확성기 줄 규칙(`MegaphoneFeedSafetyRule`)과 같은 결이다.
enum MegaphoneBannerSafetyRule {
    /// [신고하기]·[차단하기]는 **남이 보낸 배너**에만 선다(내가 보낸 '이렇게 떴어요' 배너 · 보낸 사람을 아직 모르는 배너엔 없다).
    /// 내리기 둘은 서버의 확성기 id 를 알 때만(내가 보낸 배너의 `local-` 자리값은 서버가 모른다).
    static func actions(for banner: MegaphoneBanner, me: String?, isAdmin: Bool,
                        canGroupHide: Bool) -> [MegaphoneFeedRowAction] {
        var actions: [MegaphoneFeedRowAction] = []
        if reportTarget(for: banner, me: me) != nil { actions += [.report, .block] }
        if hasServerID(banner) {
            if canGroupHide { actions.append(.groupHide) }
            if isAdmin { actions.append(.adminHide) }
        }
        return actions
    }

    /// 신고 대상 — 그 확성기 한 건(내 메시지함의 그 줄 id 를 알면 본문째). 내 배너 · 보낸 사람 모름이면 nil.
    static func reportTarget(for banner: MegaphoneBanner, me: String?) -> BlockReportTarget? {
        guard let sender = otherSender(banner, me: me) else { return nil }
        guard let messageID = banner.messageID, !messageID.isEmpty else {
            return BlockReportTarget(peerID: sender, peerName: banner.senderName)
        }
        return BlockReportTarget(peerID: sender, peerName: banner.senderName, messageID: messageID, messageBody: banner.body)
    }

    /// 차단 대상 — 보낸 사람(내 배너 · 보낸 사람 모름이면 nil).
    static func blockTarget(for banner: MegaphoneBanner, me: String?) -> BlockReportTarget? {
        guard let sender = otherSender(banner, me: me) else { return nil }
        return BlockReportTarget(peerID: sender, peerName: banner.senderName)
    }

    /// 서버가 아는 확성기 id 인가(내가 보낸 배너를 응답 id 없이 띄운 `local-` 자리값이 아니다).
    static func hasServerID(_ banner: MegaphoneBanner) -> Bool {
        !banner.megaphoneID.isEmpty && !banner.megaphoneID.hasPrefix("local-")
    }

    private static func otherSender(_ banner: MegaphoneBanner, me: String?) -> String? {
        guard !banner.isOwn, let sender = banner.senderID, !sender.isEmpty else { return nil }
        if let me, sender.lowercased() == me.lowercased() { return nil }
        return sender
    }
}

@MainActor
extension WorkTimerStore {
    /// 배너 ··· 에 [그룹에서 내리기]를 세우는가 — 내가 든 그룹 **모두**에서 그룹장 · 부그룹장(머리 주석: 받는 확성기엔 그룹 칸이 없다).
    var offersBannerGroupMegaphoneHide: Bool {
        let groups = megaphoneGroupChoices
        return megaphoneUsesGroups && !groupReport.megaphoneHideUnavailable && !groups.isEmpty
            && groups.allSatisfy { $0.role?.canManageRequests == true }
    }

    /// 이 배너의 ··· 항목(지금 상태로 잰다 — 메뉴를 열 때마다 다시 부른다).
    func megaphoneBannerActions(for banner: MegaphoneBanner) -> [MegaphoneFeedRowAction] {
        MegaphoneBannerSafetyRule.actions(for: banner, me: session?.userID, isAdmin: canHideMegaphonePosts,
                                          canGroupHide: offersBannerGroupMegaphoneHide)
    }

    /// ··· → [신고하기] · [차단하기]. 보낸 사람과의 1:1 대화 자리에 시트를 세운다(팝오버를 여는 것은 부르는 쪽 — 배너 컨트롤러).
    /// 시트를 세웠으면 그 배너를 내리고 참을 돌려준다.
    @discardableResult
    func openMegaphoneBannerSafetySheet(_ action: MegaphoneFeedRowAction, banner: MegaphoneBanner) -> Bool {
        guard session != nil, !isSendingReport else { return false }
        let me = session?.userID
        let target: BlockReportTarget?
        switch action {
        case .report: target = MegaphoneBannerSafetyRule.reportTarget(for: banner, me: me)
        case .block: target = MegaphoneBannerSafetyRule.blockTarget(for: banner, me: me)
        case .groupHide, .adminHide: return false
        }
        guard let target else { return false }
        openMessagePanel(peer: target.peerID, from: .overlay)
        if action == .report {
            openReport(target, surface: .message)
        } else {
            openBlockConfirm(target, surface: .message)
        }
        guard blockReportSheet(on: .message) != nil else { return false }
        if megaphoneBanner.current?.megaphoneID == banner.megaphoneID { megaphoneBanner.dismissCurrent() }
        return true
    }

    /// ··· → [그룹에서 내리기](`team_megaphone_hide`) · 운영자 [내리기](`megaphone_admin_hide`). 성공하면 그 배너를 내리고,
    /// 결과 한 줄은 팝오버 아래 결과 줄로 간다. 반환 Task 는 시험이 기다리는 손잡이다(앱은 버린다).
    @discardableResult
    func hideMegaphoneFromBanner(_ action: MegaphoneFeedRowAction, banner: MegaphoneBanner) -> Task<Void, Never>? {
        guard session != nil, MegaphoneBannerSafetyRule.hasServerID(banner) else { return nil }
        let megaphoneID = banner.megaphoneID
        let generation = sessionGeneration
        switch action {
        case .groupHide:
            guard offersBannerGroupMegaphoneHide, groupReport.hidingMegaphoneID == nil else { return nil }
            groupReport.hidingMegaphoneID = megaphoneID
            return Task { @MainActor in
                defer { if generation == sessionGeneration { groupReport.hidingMegaphoneID = nil } }
                do {
                    let response = try await withSessionRetry { activeSession in
                        try await service.hideGroupMegaphone(accessToken: activeSession.accessToken, megaphoneID: megaphoneID)
                    }
                    guard generation == sessionGeneration else { return }
                    guard let response else {
                        groupReport.megaphoneHideUnavailable = true
                        showGroupReportNoticeWhenSeen(GroupReportCopy.megaphoneHideUnavailable, isError: true)
                        return
                    }
                    switch response.status ?? .ok {
                    case .ok, .notFound:
                        dismissMegaphoneBannerIfShowing(megaphoneID)
                        showGroupReportNoticeWhenSeen(GroupReportCopy.megaphoneHidden, isError: false)
                    case .forbidden:
                        showGroupReportNoticeWhenSeen(GroupReportCopy.megaphoneHideForbidden, isError: true)
                    default:
                        showGroupReportNoticeWhenSeen(GroupReportCopy.megaphoneHideFailed, isError: true)
                    }
                } catch {
                    guard generation == sessionGeneration else { return }
                    if case .cancelled = classifyAuthError(error) { return }
                    showGroupReportNoticeWhenSeen(GroupReportCopy.megaphoneHideFailed, isError: true)
                }
            }
        case .adminHide:
            guard canHideMegaphonePosts else { return nil }
            return Task { @MainActor in
                do {
                    let response = try await withSessionRetry { activeSession in
                        try await service.megaphoneAdminHide(accessToken: activeSession.accessToken, megaphoneID: megaphoneID)
                    }
                    guard generation == sessionGeneration else { return }
                    switch response.outcome {
                    case .hidden:
                        dismissMegaphoneBannerIfShowing(megaphoneID)
                        showGroupReportNoticeWhenSeen(MegaphoneFeedText.adminHidden, isError: false)
                    case .forbidden:
                        showGroupReportNoticeWhenSeen(MegaphoneFeedText.adminForbidden, isError: true)
                    case .failed:
                        showGroupReportNoticeWhenSeen(MegaphoneFeedText.adminHideFailed, isError: true)
                    }
                } catch {
                    guard generation == sessionGeneration else { return }
                    if case .cancelled = classifyAuthError(error) { return }
                    showGroupReportNoticeWhenSeen(MegaphoneFeedText.adminHideFailed, isError: true)
                }
            }
        case .report, .block:
            return nil
        }
    }

    /// 내린 확성기가 아직 떠 있으면 내린다(그 사이 다음 배너로 바뀌었으면 그대로 둔다).
    private func dismissMegaphoneBannerIfShowing(_ megaphoneID: String) {
        if megaphoneBanner.current?.megaphoneID == megaphoneID { megaphoneBanner.dismissCurrent() }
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
