import CheckCore
import Foundation
import Observation

// 그룹 개편 — 신고 · 그룹 확성기 내리기 입구(결정 SF-06 · GR-09, 계약 판 1 §3-6 · §3-8 · §3-11 · §13-6 J).
//
//  · 그룹 이름 신고(`report_target('team_name')`): 리그 줄 · 공개 그룹 목록 줄(내 그룹이 아닌 줄) 우클릭 → [그룹 이름 신고하기 ▸ 사유].
//  · 대화방 글 신고(`report_target('team_chat')`): 남의 글 우클릭 → [이 글 신고하기 ▸ 사유] — 보낸 사람 · 글 id · 그룹을 싣는다.
//  · 그룹 확성기 내리기(`team_megaphone_hide`): 지난 확성기 줄 ··· → [그룹에서 내리기] — 고른 그룹의 그룹장 · 부그룹장만.
//
// 신고 내용은 운영자만 본다(SF-06 — 그룹장에게 가지 않는다). 사유 없이는 보내지 않는다(메뉴가 사유를 고르는 자리다).
// 함수가 없는 서버(`optionalRPC` 가 nil)면 이 실행 동안 그 입구를 숨긴다. 그룹 화면 문(groups_ui)이 닫혀 있으면 입구 자체가 없다 —
// 켜는 날 전(legacy)엔 지금 화면 그대로다. 1:1 메시지 · 사람 신고는 지금 `report_content` 시트 그대로다(이 파일 밖).

/// 그룹 신고 대상.
enum GroupReportTarget: Equatable, Sendable {
    /// 그룹 이름(리그 줄 · 공개 그룹 목록). 사람이 아니라 그룹이다 — `p_team_id` 만.
    case groupName(teamID: String)
    /// 그룹 사진(0.4.4 — CONTRACT §2-6). 인자는 그룹 이름 신고와 같다(`p_team_id` 만), 종류만 `team_photo`.
    case groupPhoto(teamID: String)
    /// 그룹 대화방 글 한 건 — `p_target_user` 보낸 사람 · `p_ref` 글 id · `p_team_id` 그 방.
    case chatMessage(teamID: String, messageID: Int64, senderID: String)
    /// 사람 프로필 카드의 사람 신고(2026-12-05) — `p_target_user` 만. 폰 사람 시트(`GroupReportSheet(target: .profile)`)와 같은 길이다.
    case profile(userID: String)

    var kind: ReportTargetKind {
        switch self {
        case .groupName: return .teamName
        case .groupPhoto: return .teamPhoto
        case .chatMessage: return .teamChat
        case .profile: return .profile
        }
    }
}

/// 신고 · 내리기 결과 한 줄(팝오버 아래쪽에 잠깐 — 자리를 차지하지 않는 덧그림).
struct GroupReportNotice: Equatable, Sendable {
    let text: String
    let isError: Bool
}

enum GroupReportCopy {
    static let groupNameAction = "그룹 이름 신고하기"
    /// 그룹 설정 맨 아래 한 줄(0.4.4 — CONTRACT §8-5 ② · 아이폰 `GroupsText.reportGroup` 과 같은 글자).
    static let groupRowAction = "이 그룹 신고"
    static let chatAction = "이 글 신고하기"
    static let sent = "신고를 보냈어요 · 운영자가 확인해요"
    static let failed = "신고를 못 보냈어요 · 잠시 후 다시 해 주세요"
    static let tooMany = "오늘은 신고를 더 보낼 수 없어요"
    static let suspended = "지금은 신고할 수 없어요"
    static let unavailable = "아직 신고를 받을 수 없어요"
    /// 사람 프로필 카드 [신고하고 차단] 도중 카드가 닫혀 차단 확인을 못 본 경우(덧붙임 M-8).
    static let reportedNotBlocked = "신고는 보냈어요 · 차단은 하지 않았어요"
    static let megaphoneHideAction = "그룹에서 내리기"
    static let megaphoneHidden = "이 확성기를 그룹에서 내렸어요"
    static let megaphoneHideForbidden = "그룹장 · 부그룹장만 내릴 수 있어요"
    static let megaphoneHideFailed = "내리지 못했어요 · 잠시 후 다시 해 주세요"
    static let megaphoneHideUnavailable = "아직 그룹에서 내릴 수 없어요"
}

/// 신고 · 내리기 상태 한 벌(계정의 것 — 로그아웃이 비운다).
@MainActor
@Observable
final class GroupReportState {
    /// 팝오버 아래 결과 한 줄.
    var notice: GroupReportNotice?
    /// 이 서버에 `report_target` 이 없다고 들었다 — 이 실행 동안 신고 입구를 숨긴다.
    var reportUnavailable = false
    /// 이 서버에 `team_megaphone_hide` 가 없다고 들었다 — 이 실행 동안 [그룹에서 내리기]를 숨긴다.
    var megaphoneHideUnavailable = false
    /// 보내는 중(겹쳐 누르면 하나만).
    var sending = false
    /// 내리는 중인 확성기 id.
    var hidingMegaphoneID: String?
    /// 결과 줄을 걷는 세대(새 결과가 앞 결과의 타이머에 걷히지 않게).
    @ObservationIgnored var noticeGeneration = 0
    /// 결과 줄을 몇 초 뒤 걷는가(시험이 줄인다).
    @ObservationIgnored var noticeSeconds: TimeInterval = 4
    /// 팝업이 닫힌 동안 세운 결과 줄 — 다음에 열 때 띄운다(덧붙임 M-8).
    var heldNotice: GroupReportNotice?

    init() {}

    func reset() {
        notice = nil
        reportUnavailable = false
        megaphoneHideUnavailable = false
        sending = false
        hidingMegaphoneID = nil
        heldNotice = nil
        noticeGeneration += 1
    }
}

extension WorkTimerStore {
    // MARK: 입구 판정(화면이 묻는 것 — 문이 닫히면 늘 거짓)

    /// 그룹 신고 입구를 세우는가(그룹 화면 문 · group 모드 · 서버에 함수가 있음 · 로그인).
    var showsGroupReportEntries: Bool {
        isSignedIn && showsGroupScreens && isGroupMode && !groupReport.reportUnavailable
    }

    /// 리그 · 공개 목록 줄에 [그룹 이름 신고하기]를 다는가 — 내가 든 그룹이 아닐 때만.
    func offersGroupNameReport(teamID: String) -> Bool {
        showsGroupReportEntries && !teamID.isEmpty && !isMyLeagueRow(teamID)
    }

    /// 리그 · 공개 목록 줄의 신고 메뉴에 [그룹 사진]을 넣는가 — **남의 그룹 줄에만**(CONTRACT §8-5 ② · §8-7-1),
    /// 이름 신고 조건과 따로(§8-3 ④ — 이름 가린 줄도 사진이 보이면 선다). 사진 문 · 그 줄에 사진이 보임(가린 사진은 경로가 null).
    /// 자기 그룹 사진 신고는 그룹 설정 맨 아래 [이 그룹 신고](`offersSelectedGroupPhotoReport`)가 맡는다.
    func offersGroupPhotoReport(teamID: String, photoPath: String?) -> Bool {
        showsGroupReportEntries && groupGates.teamPhoto && !teamID.isEmpty
            && !isMyLeagueRow(teamID)
            && GroupPhoto.url(path: photoPath) != nil
    }

    /// 그룹 설정 맨 아래 [이 그룹 신고] 줄의 [그룹 이름] — 고른 그룹의 그룹원 · 부그룹장(역할 · 소마 상관없음).
    /// **그룹장은 뺀다**(§8-7-3 — 신고 대상 = 그룹장 = 자기라 서버가 늘 invalid).
    var offersSelectedGroupNameReport: Bool {
        showsGroupReportEntries && selectedGroup != nil && selectedGroupRole != .owner
    }

    /// 그 줄의 [그룹 사진] — 사진 문 · 사진 보임(가린 사진은 경로 null) · 내가 올린 사진 아님(§8-1 ⑩ `photo_mine`).
    var offersSelectedGroupPhotoReport: Bool {
        showsGroupReportEntries && selectedGroup != nil && groupGates.teamPhoto
            && GroupPhoto.url(path: selectedGroup?.photoPath) != nil && selectedGroup?.photoMine != true
    }

    /// 그룹 설정 맨 아래 [이 그룹 신고] 줄을 세우는가 — 이름이나 사진 가운데 하나라도 고를 수 있을 때(§8-7-2 · §8-7-3 —
    /// 사진 문과 상관없이 서고, 그룹장은 사진도 못 고르면 숨는다).
    var offersSelectedGroupReport: Bool {
        offersSelectedGroupNameReport || offersSelectedGroupPhotoReport
    }

    /// 대화방 글에 [이 글 신고하기]를 다는가 — 남의 글 · 보낸 사람을 알 때 · 가려지지 않은 글.
    func offersGroupChatReport(_ message: GroupChatMessage) -> Bool {
        guard showsGroupReportEntries, groupChat.teamID != nil, message.hidden != true,
              let sender = message.from?.userId, !sender.isEmpty else { return false }
        return !isMyGroupChatMessage(message)
    }

    /// 지난 확성기 줄에 [그룹에서 내리기]를 다는가 — 고른 그룹의 그룹장 · 부그룹장 · 그 그룹의 지난 글을 보고 있을 때.
    var offersGroupMegaphoneHide: Bool {
        megaphoneUsesGroups && !groupReport.megaphoneHideUnavailable
            && megaphoneFeed.selectedTeamID != nil
            && megaphoneFeed.selectedTeamID == megaphone.selectedTeamID
            && megaphoneSelectedGroup?.role?.canManageRequests == true
    }

    // MARK: 신고

    /// 사유를 고른 그 순간 보낸다(메뉴가 사유를 고르는 자리 — 사유 없이 보내는 길이 없다). 반환 Task 는 시험이 기다리는 손잡이다.
    @discardableResult
    func sendGroupReport(_ target: GroupReportTarget, reason: ContentReportReason) -> Task<Void, Never>? {
        guard let task = startGroupReport(target, reason: reason) else { return nil }
        return Task { @MainActor in _ = await task.value }
    }

    /// 보내고 결과 줄을 세운다. 반환 Task 의 값은 **서버가 받았는가**(`ok`) — 프로필 카드의 [신고하고 차단]이 이것을 보고서야
    /// 차단 확인 시트로 넘어간다(차단한 뒤에는 서버가 신고를 invalid 로 거절한다 — 인계 4-3).
    func startGroupReport(_ target: GroupReportTarget, reason: ContentReportReason) -> Task<Bool, Never>? {
        guard showsGroupReportEntries, session != nil, !groupReport.sending else { return nil }
        let generation = sessionGeneration
        groupReport.sending = true
        return Task { @MainActor in
            defer { if generation == sessionGeneration { groupReport.sending = false } }
            do {
                let response = try await withSessionRetry { activeSession in
                    switch target {
                    case .groupName(let teamID), .groupPhoto(let teamID):
                        return try await service.reportTarget(accessToken: activeSession.accessToken, kind: target.kind,
                                                              reason: reason.rawValue, teamID: teamID)
                    case .chatMessage(let teamID, let messageID, let senderID):
                        return try await service.reportTarget(accessToken: activeSession.accessToken, kind: target.kind,
                                                              reason: reason.rawValue, targetUserID: senderID,
                                                              ref: String(messageID), teamID: teamID)
                    case .profile(let userID):
                        return try await service.reportTarget(accessToken: activeSession.accessToken, kind: target.kind,
                                                              reason: reason.rawValue, targetUserID: userID)
                    }
                }
                guard generation == sessionGeneration else { return false }
                guard let response else {
                    groupReport.reportUnavailable = true
                    showGroupReportNotice(GroupReportCopy.unavailable, isError: true)
                    return false
                }
                switch response.status ?? .ok {
                case .ok:
                    showGroupReportNotice(GroupReportCopy.sent, isError: false)
                    return true
                // `.rateLimit` = 같은 대상 신고 24시간 상한(사람 신고가 처음 만나는 거절 — 2026-12-05 인계 4-3).
                case .limitDaily, .flood, .rateLimit: showGroupReportNotice(GroupReportCopy.tooMany, isError: true)
                case .suspended: showGroupReportNotice(GroupReportCopy.suspended, isError: true)
                default: showGroupReportNotice(GroupReportCopy.failed, isError: true)
                }
                return false
            } catch {
                guard generation == sessionGeneration else { return false }
                if case .cancelled = classifyAuthError(error) { return false }
                showGroupReportNotice(GroupReportCopy.failed, isError: true)
                return false
            }
        }
    }

    // MARK: 그룹 확성기 내리기

    /// 지난 확성기 줄 [그룹에서 내리기]. 성공이면 그 줄을 목록에서 빼려고 첫 쪽을 다시 읽는다(서버가 내린 글을 빼고 준다).
    @discardableResult
    func hideGroupMegaphone(_ item: MegaphoneFeedItem) -> Task<Void, Never>? {
        guard offersGroupMegaphoneHide, session != nil, groupReport.hidingMegaphoneID == nil else { return nil }
        let generation = sessionGeneration
        let megaphoneID = item.megaphoneID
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
                    showGroupReportNotice(GroupReportCopy.megaphoneHideUnavailable, isError: true)
                    return
                }
                switch response.status ?? .ok {
                case .ok, .notFound:
                    showGroupReportNotice(GroupReportCopy.megaphoneHidden, isError: false)
                    if isMegaphoneFeedShowing { megaphoneFeed.refresh() }
                case .forbidden:
                    showGroupReportNotice(GroupReportCopy.megaphoneHideForbidden, isError: true)
                default:
                    showGroupReportNotice(GroupReportCopy.megaphoneHideFailed, isError: true)
                }
            } catch {
                guard generation == sessionGeneration else { return }
                if case .cancelled = classifyAuthError(error) { return }
                showGroupReportNotice(GroupReportCopy.megaphoneHideFailed, isError: true)
            }
        }
    }

    // MARK: 결과 줄

    /// 팝업이 열려 있으면 바로, 닫혀 있으면 다음에 열 때 결과 줄을 세운다(닫힌 동안 4초 타이머가 흘러가 못 보게 되지 않게).
    func showGroupReportNoticeWhenSeen(_ text: String, isError: Bool) {
        guard !isMenuPresented else {
            showGroupReportNotice(text, isError: isError)
            return
        }
        groupReport.heldNotice = GroupReportNotice(text: text, isError: isError)
        groupReport.notice = nil
    }

    /// 닫힌 동안 남긴 결과 줄을 띄운다(`setMenuPresented(true)` 가 부른다).
    func showHeldGroupReportNotice() {
        guard let held = groupReport.heldNotice else { return }
        groupReport.heldNotice = nil
        showGroupReportNotice(held.text, isError: held.isError)
    }

    func showGroupReportNotice(_ text: String, isError: Bool) {
        groupReport.notice = GroupReportNotice(text: text, isError: isError)
        groupReport.noticeGeneration += 1
        let token = groupReport.noticeGeneration
        let seconds = groupReport.noticeSeconds
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, self.groupReport.noticeGeneration == token else { return }
            self.groupReport.notice = nil
        }
    }
}
