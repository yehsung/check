import CheckCore
import Foundation

// 〔1.0.20 · 그룹 개편〕 확성기 보낼 그룹 고르기 · 그룹별 지난 확성기 · 그룹장 · 부그룹장 [그룹에서 내리기]
// (결정 MG-01 · MG-02 · MG-03 · SF-06, 계약 판 1 §3-8, 명세 11-5 · 11-6). 맥 `WorkTimerStoreGroupMegaphone` · `WorkTimerStoreGroupReports` 의 폰 짝.
//  · group 모드: 확성기는 고른 그룹 하나에만 간다(`p_team_id`). 그룹이 둘 이상이면 작성 시트 머리에 그룹 칩, 하나면 그 그룹, 없으면 보낼 곳이 없다.
//  · 지난 확성기는 그 그룹 사람만 본다(`megaphone_feed(p_team_id)`).
//  · 그룹장 · 부그룹장은 지난 확성기 줄마다 [그룹에서 내리기](`team_megaphone_hide`) — 함수가 없는 서버면 이 실행 동안 숨긴다.
//  · legacy(켜는 날 전 · 그룹 화면 문 닫힘): 두 스토어의 `selectedTeamID` 는 nil = 지금 바이트, 화면 글자도 지금 그대로.

/// 맥 `GroupMegaphoneCopy` · `GroupReportCopy`(확성기 내리기)와 같은 글자.
package enum MessagesGroupMegaphoneText {
    package static func explainer(_ name: String?) -> String { "\(name ?? "그룹") 사람들 화면에 크게 떠요 · 집중 중인 사람은 빼요" }
    package static let personal = "그룹에 들면 그 그룹 사람들에게 보낼 수 있어요"
    package static func barTitle(_ name: String?) -> String { "\(name ?? "그룹")에 보내기" }
    package static func placeholder(_ name: String?) -> String { "\(name ?? "그룹") 사람들에게 할 말을 적어 주세요" }
    package static func feedTitle(_ name: String?) -> String { "\(name ?? "그룹") \(MegaphoneFeedText.title)" }
    package static let hideAction = "그룹에서 내리기"
    /// 확인(명세 11-6).
    package static let hideConfirmTitle = "이 확성기를 내릴까요?"
    package static let hideConfirmBody = "그룹 사람 모두의 지난 확성기에서 사라져요"
    package static let hidden = "이 확성기를 그룹에서 내렸어요"
    package static let hideForbidden = "그룹장 · 부그룹장만 내릴 수 있어요"
    package static let hideFailed = "내리지 못했어요 · 잠시 후 다시 해 주세요"
    package static let hideUnavailable = "아직 그룹에서 내릴 수 없어요"
}

extension MessagesStore {
    /// 확성기를 그룹 단위로 다루는가(group 모드 + 그룹 화면 문). 작성 화면 글자 · 요청의 `p_team_id` 가 이 술어 하나를 본다.
    package var megaphoneUsesGroups: Bool { context.links.groups?.megaphoneByGroup == true }

    /// 고를 수 있는 그룹(처음 든 순서). legacy 는 빈 목록.
    package var megaphoneGroupChoices: [GroupChipItem] { megaphoneUsesGroups ? (context.links.groups?.items ?? []) : [] }

    /// 그룹 칩을 세우는가(둘 이상일 때만 — 하나면 그 그룹으로 정해진다).
    package var showsMegaphoneGroupPicker: Bool { megaphoneGroupChoices.count >= 2 }

    /// 그룹이 없어 보낼 곳이 없다(group 모드 개인).
    package var megaphoneBlockedForPersonal: Bool { megaphoneUsesGroups && megaphoneGroupChoices.isEmpty }

    /// 지금 보낼 그룹.
    package var megaphoneSelectedGroup: GroupChipItem? {
        guard let teamID = megaphone.selectedTeamID else { return nil }
        return megaphoneGroupChoices.first { $0.id == teamID }
    }

    /// 작성 시트 머리 한 줄.
    package var megaphoneExplainerText: String {
        guard megaphoneUsesGroups else { return MegaphoneText.explainer }
        if megaphoneBlockedForPersonal { return MessagesGroupMegaphoneText.personal }
        return MessagesGroupMegaphoneText.explainer(megaphoneSelectedGroup?.name)
    }

    /// 입력칸 안내 글.
    package var megaphonePlaceholderText: String {
        guard megaphoneUsesGroups else { return MegaphoneText.placeholder }
        if megaphoneBlockedForPersonal { return MessagesGroupMegaphoneText.personal }
        return MessagesGroupMegaphoneText.placeholder(megaphoneSelectedGroup?.name)
    }

    /// 보내기 문에 꽂는 이유(group 모드 개인이면 막는다).
    package var megaphoneSendBlockedReason: String? {
        megaphoneBlockedForPersonal ? MessagesGroupMegaphoneText.personal : nil
    }

    /// 두 스토어의 보낼 그룹을 모드에 맞춘다(작성 시트 열기 바로 앞). 고른 그룹이 내 목록에 있으면 그대로, 없으면 그룹 화면에서 고른 그룹 →
    /// 처음 든 그룹. legacy 면 nil(지금 바이트).
    package func syncMegaphoneTeamForMode() {
        let teamID: String?
        if megaphoneUsesGroups {
            let ids = Set(megaphoneGroupChoices.map(\.id))
            if let current = megaphone.selectedTeamID, ids.contains(current) {
                teamID = current
            } else {
                teamID = context.links.groups?.selectedID.flatMap { ids.contains($0) ? $0 : nil } ?? megaphoneGroupChoices.first?.id
            }
        } else {
            teamID = nil
        }
        if megaphone.selectedTeamID != teamID { megaphone.selectedTeamID = teamID }
        if megaphoneFeed.selectedTeamID != teamID { megaphoneFeed.selectedTeamID = teamID }
    }

    /// 작성 시트의 그룹 칩. 고르면 그 그룹의 정보(쿨다운 · 받는 사람 수)를 다시 읽는다.
    package func selectMegaphoneGroup(_ teamID: String) {
        guard megaphoneUsesGroups, megaphoneGroupChoices.contains(where: { $0.id == teamID }) else { return }
        guard megaphone.selectedTeamID != teamID else { return }
        megaphone.selectedTeamID = teamID
        megaphoneFeed.selectedTeamID = teamID
        megaphone.cancelConfirm()
        megaphone.loadInfo()
    }

    /// 그룹 설정 '지난 확성기 내리기 ›'에서 온 페이지 — 그 그룹의 지난 글을 본다(group 모드에서 내 그룹일 때만).
    package func showMegaphoneFeed(for teamID: String) {
        guard megaphoneUsesGroups, megaphoneGroupChoices.contains(where: { $0.id == teamID }) else { return }
        if megaphoneFeed.selectedTeamID != teamID { megaphoneFeed.selectedTeamID = teamID }
    }

    /// 지난 확성기 페이지 제목(group 모드는 그룹 이름을 붙인다).
    package var megaphoneFeedTitle: String {
        guard megaphoneUsesGroups, let teamID = megaphoneFeed.selectedTeamID else { return MegaphoneFeedText.title }
        return MessagesGroupMegaphoneText.feedTitle(megaphoneGroupChoices.first { $0.id == teamID }?.name)
    }

    /// 지난 확성기 줄에 [그룹에서 내리기]를 다는가 — 보고 있는 그룹의 그룹장 · 부그룹장(소마처럼 운영자가 관리하는 그룹은 아님).
    package var offersGroupMegaphoneHide: Bool {
        guard megaphoneUsesGroups, !groupMegaphoneHideUnavailable, let teamID = megaphoneFeed.selectedTeamID,
              let card = context.links.groups?.cards[teamID] else { return false }
        return GroupsRules.canManage(card)
    }

    /// [그룹에서 내리기](확인 뒤). 성공이면 첫 쪽을 다시 읽는다(서버가 내린 글을 빼고 준다). 결과는 페이지 한 줄(`blockNotice` 자리).
    @discardableResult
    package func hideGroupMegaphone(_ item: MegaphoneFeedItem) -> Task<Void, Never>? {
        guard offersGroupMegaphoneHide, hidingGroupMegaphoneID == nil, context.session.isSignedIn else { return nil }
        let generation = context.generation
        let megaphoneID = item.megaphoneID
        hidingGroupMegaphoneID = megaphoneID
        blockNotice = nil
        let service = context.service
        return Task { @MainActor [weak self] in
            guard let self else { return }
            defer { if generation == self.context.generation { self.hidingGroupMegaphoneID = nil } }
            do {
                let response = try await self.context.withMobileSessionRetry { session in
                    try await service.hideGroupMegaphone(accessToken: session.accessToken, megaphoneID: megaphoneID)
                }
                guard generation == self.context.generation else { return }
                guard let response else {
                    self.groupMegaphoneHideUnavailable = true
                    self.showGroupMegaphoneNotice(MessagesGroupMegaphoneText.hideUnavailable, isError: true)
                    return
                }
                switch response.status ?? .ok {
                case .ok, .notFound:
                    self.showGroupMegaphoneNotice(MessagesGroupMegaphoneText.hidden, isError: false)
                    self.megaphoneFeed.refresh()
                case .forbidden:
                    self.showGroupMegaphoneNotice(MessagesGroupMegaphoneText.hideForbidden, isError: true)
                default:
                    self.showGroupMegaphoneNotice(MessagesGroupMegaphoneText.hideFailed, isError: true)
                }
            } catch {
                guard generation == self.context.generation else { return }
                if case .cancelled = AuthErrorRules.classify(error) { return }
                self.showGroupMegaphoneNotice(MessagesGroupMegaphoneText.hideFailed, isError: true)
            }
        }
    }

    private func showGroupMegaphoneNotice(_ text: String, isError: Bool) {
        blockNotice = text
        blockNoticeIsError = isError
    }
}
