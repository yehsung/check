import CheckCore
import Foundation

// 그룹 개편 M4(맥 화면 2) — 확성기 보낼 그룹 고르기 · 그룹별 지난 글(결정 MG-01 · MG-02 · MG-03, 계약 판 1 §3-8).
//  · group 모드: 확성기는 **보낸 사람이 고른 그룹 하나**에만 간다(`p_team_id` 필수 — 내가 든 그룹). 그룹이 둘 이상이면 작성기 머리에
//    그룹 칩이 서고, 하나면 그 그룹으로 정해진다. 그룹이 없으면(개인) 보낼 곳이 없다 — 단추를 잠그고 한 줄로 말한다.
//  · 지난 확성기는 그 그룹 사람만 본다(`megaphone_feed(p_team_id)`) — 작성기에서 고른 그룹의 지난 글을 연다.
//  · 쿨다운(그룹마다 5분에 하나 · 한 사람 10분)과 30루비는 서버 값 그대로 — 고른 그룹이 바뀌면 `megaphone_info(p_team_id)` 를 다시 읽는다.
//  · legacy(켜는 날 전): 두 스토어의 `selectedTeamID` 는 nil = 지금 바이트(앱 사용자 모두). 화면 글자도 지금 그대로.

enum GroupMegaphoneCopy {
    static func explainer(_ name: String?) -> String { "\(name ?? "그룹") 사람들 화면에 크게 떠요 · 집중 중인 사람은 빼요" }
    static let personal = "그룹에 들면 그 그룹 사람들에게 보낼 수 있어요"
    static func barTitle(_ name: String?) -> String { "\(name ?? "그룹")에 보내기" }
    static func placeholder(_ name: String?) -> String { "\(name ?? "그룹") 사람들에게 할 말을 적어 주세요" }
}

extension WorkTimerStore {
    /// 확성기를 그룹 단위로 다루는가(짝 — 작성기 화면 · 요청의 `p_team_id` 가 이 술어 하나를 본다).
    var megaphoneUsesGroups: Bool { showsGroupScreens && isGroupMode }

    /// 고를 수 있는 그룹(처음 든 그룹 먼저). legacy 는 빈 목록.
    var megaphoneGroupChoices: [GroupSummary] { megaphoneUsesGroups ? myGroups : [] }

    /// 그룹 칩을 세우는가(둘 이상일 때만 — 하나면 그 그룹으로 정해진다).
    var showsMegaphoneGroupPicker: Bool { megaphoneGroupChoices.count >= 2 }

    /// 그룹이 없어 보낼 곳이 없다(group 모드 개인).
    var megaphoneBlockedForPersonal: Bool { megaphoneUsesGroups && myGroups.isEmpty }

    /// 지금 고른 그룹.
    var megaphoneSelectedGroup: GroupSummary? {
        guard let teamID = megaphone.selectedTeamID else { return nil }
        return megaphoneGroupChoices.first { $0.teamId == teamID }
    }

    /// 작성기 머리 한 줄(칩이 없을 때).
    var megaphoneExplainerText: String {
        guard megaphoneUsesGroups else { return MegaphoneText.explainer }
        if megaphoneBlockedForPersonal { return GroupMegaphoneCopy.personal }
        return GroupMegaphoneCopy.explainer(megaphoneSelectedGroup?.name)
    }

    /// 입력칸 안내 글 — group 모드는 고른 그룹 이름으로(MG-01 — '모두에게'가 아니다), 개인은 보낼 수 없는 까닭, legacy 는 지금 글자.
    var megaphonePlaceholderText: String {
        guard megaphoneUsesGroups else { return MegaphoneText.placeholder }
        if megaphoneBlockedForPersonal { return GroupMegaphoneCopy.personal }
        return GroupMegaphoneCopy.placeholder(megaphoneSelectedGroup?.name)
    }

    /// 확성기 스토어의 보내기 문(두 단계 공통)에 꽂는 이유 — group 모드 개인이면 막는다. 단추 잠금(`megaphoneBlockedForPersonal`)과 짝.
    var megaphoneSendBlockedReason: String? {
        megaphoneBlockedForPersonal ? GroupMegaphoneCopy.personal : nil
    }

    /// 하단 바 첫 줄(확인 단계가 아닐 때) — group 모드는 "<그룹>에 보내기", legacy 는 nil(지금 글자).
    var megaphoneGroupBarTitle: String? {
        megaphoneUsesGroups ? GroupMegaphoneCopy.barTitle(megaphoneSelectedGroup?.name) : nil
    }

    /// 두 스토어의 보낼 그룹을 모드에 맞춘다(작성기 열기 · 상점 미리 읽기 · 지난 글 열기 바로 앞). 고른 그룹이 내 목록에 있으면 그대로,
    /// 없으면 홈에서 고른 그룹 → 처음 든 그룹. legacy 면 nil(지금 바이트).
    func syncMegaphoneTeamForMode() {
        let teamID: String?
        if megaphoneUsesGroups {
            let ids = Set(myGroups.map(\.teamId))
            if let current = megaphone.selectedTeamID, ids.contains(current) {
                teamID = current
            } else {
                teamID = currentTeamID.flatMap { ids.contains($0) ? $0 : nil } ?? myGroups.first?.teamId
            }
        } else {
            teamID = nil
        }
        if megaphone.selectedTeamID != teamID { megaphone.selectedTeamID = teamID }
        if megaphoneFeed.selectedTeamID != teamID { megaphoneFeed.selectedTeamID = teamID }
    }

    /// 작성기의 그룹 칩. 고르면 그 그룹의 대기 · 받는 사람 수를 다시 읽고, 지난 글이 떠 있으면 그 그룹 것으로 다시 읽는다.
    func selectMegaphoneGroup(_ teamID: String) {
        guard megaphoneUsesGroups, myGroups.contains(where: { $0.teamId == teamID }) else { return }
        guard megaphone.selectedTeamID != teamID else { return }
        megaphone.selectedTeamID = teamID
        megaphoneFeed.selectedTeamID = teamID
        megaphone.cancelConfirm()
        megaphone.loadInfo()
        if isMegaphoneFeedShowing { megaphoneFeed.refresh() }
    }
}
