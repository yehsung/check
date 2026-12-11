import CheckCore
import CoreGraphics
import Foundation
import Observation

// 그룹 사진 바꾸기(맥 0.4.4 — 대표 #d_yqxZzEGZ7LPn '0.4.4 = 그룹장·부그룹장 그룹 사진 바꾸기').
// 인계 `.claude/group-photo-1206/HANDOFF-mac.md` 5-5 · 6절 · 계약 CONTRACT §2 · §4 · §8.
// 자르기 셈 · 만들기 · 전선은 공용 커밋 B(`GroupPhotoCrop` · `GroupPhotoRenderer` · `GroupPhotoWire`)를 그대로 쓴다 — 맥이 따로 짓지 않는다.
//
// ★ 기능 문 = `groupGates.teamPhoto`(features.team_photo). **꺼져 있으면 칸 자체가 서지 않고, 쓰기 함수는 요청 없이 끝난다** —
//   그룹장이 not_enabled 오류를 보지 않게(대표 지시 '스위치가 꺼지면 단추를 숨긴다'). 저장한 부트 문에는 더하지 않는다(앱을 켠 뒤
//   첫 부트 답 전에는 입구가 숨는다 — 쓰기 입구라 늦게 서는 쪽이 안전, 인계 5-2).
// ★ 칸 판정은 `canEditGroupPhoto`(그룹장 · 부그룹장) 하나다. 소마(`adminManaged`)도 같다(#d_juIw4xHqPWH9) —
//   이 파일은 그 칸 · 소마 표시 키를 읽지 않는다.

/// 고른 사진 한 장(자르기 덮개가 그린다). 그림은 `GroupPhotoRenderer.workingImage(from:)` 결과 — EXIF 방향을 마친 ≤2048px.
/// 투명은 그대로다(흰 바탕은 덮개가 깔고, 올릴 JPEG 은 `render` 가 편다).
struct GroupPhotoDraft: Equatable {
    let id: UUID
    let teamID: String
    let image: MessagePhotoImageBox
    var pixelWidth: Int { image.image.width }
    var pixelHeight: Int { image.image.height }
    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
}

/// 사진 칸 한 줄(성공 초록 · 실패 빨강).
struct GroupPhotoNotice: Equatable {
    let text: String
    let isError: Bool
}

/// 그룹 사진 바꾸기 상태 한 벌(계정의 것 — 로그아웃이 비운다).
@MainActor
@Observable
final class GroupPhotoState {
    var draft: GroupPhotoDraft?
    /// 고른 파일을 읽는 중.
    var preparing = false
    /// 만들기 · begin · 올리기 · set.
    var uploading = false
    /// 덮개 안 한 줄(실패 — 덮개를 닫지 않고 [완료]로 다시).
    var cropError: String?
    /// 사진 칸 한 줄.
    var notice: GroupPhotoNotice?
    var prepareToken = 0
    /// 서버가 사진 쓰기를 닫았다고 답했다(`not_enabled` · 함수 없음 — 부트 문은 열림이었는데 서버가 끈 경합).
    /// 이번 로그인 동안 입구(사진 칸 · 사진 신고)를 닫는다 — 아이폰 1.0.24 `teamPhotoOpen = false` 와 같은 반응(12-07 맞춤).
    /// 로그아웃(`reset`)만 푼다. 다음 부트가 문을 닫아 두면 그대로 닫혀 있다.
    var serverClosed = false

    // MARK: 그룹 만들 때 사진 필수(맥 0.4.5 — `WorkTimerStoreGroupPhotoRequired`)

    /// 만들기 칸에서 고른 사진(자르기 [완료]가 만든 384 JPEG). **만들기 전에는 올리지 않는다**(그룹 id 가 없어 begin 을 못 부른다).
    /// 그룹 패널을 닫으면 버린다(공통 §1 '시트를 닫으면 고른 사진은 버린다').
    var createPhoto: GroupCreatePhoto?
    /// 사진 없이 [그룹 만들기]를 눌렀다 — 사진 줄이 빨갛다. 사진을 고르면 풀린다.
    var createNudging = false
    /// 누른 횟수 — 사진 줄이 이 값이 바뀔 때마다 한 번 흔들린다(동작 줄이기면 색만).
    var createNudgeCount = 0
    /// 만들기 사진 줄의 실패 한 줄(쓸 수 없는 사진 · 자르기 실패).
    var createNotice: String?
    /// [그룹 만들기] 뒤 team_create → begin → 올리기 → set 이 도는 중(단추 자리에 진행 표시 · 두 번 눌림 막기 · 만든 카드는 끝난 뒤에).
    var creating = false
    /// 만든 직후 올리기에 실패한 그룹의 JPEG(그룹 id 별) — **앱이 켜져 있는 동안만**. 띠 [다시 올리기]가 고르기 없이 이것을 올린다.
    var failedCreatePhotos: [String: Data] = [:]
    /// 띠의 결과 한 줄(다시 올리기 실패 — 한도 · 그 밖). 그 글을 낸 그룹(`bandNoticeTeamID`)의 띠에만 붙는다.
    var bandNotice: GroupPhotoNotice?
    var bandNoticeTeamID: String?

    var busy: Bool { preparing || uploading || creating }

    init() {}

    func reset() {
        draft = nil
        preparing = false
        uploading = false
        cropError = nil
        notice = nil
        prepareToken += 1
        serverClosed = false
        discardCreatePhoto()
        creating = false
        failedCreatePhotos = [:]
        bandNotice = nil
        bandNoticeTeamID = nil
    }

    func discardDraft() {
        draft = nil
        cropError = nil
    }

    /// 만들기 칸의 고른 사진 · 빨간 표시 · 실패 줄을 버린다(패널을 닫거나 만들기가 끝났을 때).
    func discardCreatePhoto() {
        createPhoto = nil
        createNudging = false
        createNotice = nil
    }
}

/// 문구 — CONTRACT §8-2 ③ 표 · §8-3 ① ② ⑨ 글자 그대로(세 기기 같은 글자).
extension GroupPhotoCopy {
    static let sectionTitle = "그룹 사진"
    static let changeButton = "사진 바꾸기"
    static let changed = "그룹 사진을 바꿨어요"
    static let uploading = "사진을 올리는 중…"
    static let unreadable = "이 사진은 쓸 수 없어요. 다른 사진을 골라 주세요"
    static let forbiddenRole = "그룹장·부그룹장만 바꿀 수 있어요"
    /// forbidden{photo_locked} · 잠김 안내 줄.
    static let locked = "운영자가 그룹 사진 바꾸기를 잠갔어요"
    static let hidden = "운영자가 그룹 사진을 가렸어요. 새 사진을 올릴 수 있어요"
    static let rateLimited = "오늘은 그룹 사진을 더 바꿀 수 없어요"
    /// 올리기 몫: 함수 없음 · not_enabled · unauthorized · invalid_photo · Storage 403/413 · 그 밖.
    static let failed = "올리지 못했어요. 다시 시도해 주세요"
    /// 자르기 안내(맥).
    static let cropGuide = "끌어서 옮기고, 핀치·휠·밀대로 크기를 맞춰요"
    /// 덮개 보이스오버 동작 둘(아이폰 1.0.24 자르기 화면과 같은 이름 — 12-07 맞춤).
    static let fillAction = "꽉 채우기"
    static let fitAction = "전체 보이기"
    static let cropTitle = "사진 맞추기"
    /// 맥 파일 열기 창 안내.
    static let pickerMessage = "그룹 사진으로 쓸 사진을 고르세요"
    static let reportPickTitle = "무엇을 신고할까요?"
    static let reportPickName = "그룹 이름"
    static let reportPickPhoto = "그룹 사진"
    /// §8-3 ⑨ — 머리글이 실기에서 안 서면 두 칸 꼴.
    static let reportNameItem = "그룹 이름 신고"
    static let reportPhotoItem = "그룹 사진 신고"
    /// 맥에만 있는 밀대 읽는 말(§8-3 ⑪ — 그대로).
    static let sliderLabel = "크기"
    /// 정지 계정 — 맥의 지금 정지 문구 그대로(새 글자를 만들지 않는다 — §8-2 ③ '각 기기의 지금 정지 문구').
    static var suspended: String { WorkTimerStore.groupStatusMessage(.suspended, action: .update, teamsMax: nil) }
}

// MARK: - 판정(뷰와 스토어가 같은 하나를 쓴다 — 메모 client-gates-come-in-pairs)

extension WorkTimerStore {
    /// 그룹 사진 문 — 부트 `features.team_photo` ∧ 서버가 이번 로그인에 닫았다고 답하지 않음(`GroupPhotoState.serverClosed`).
    /// 사진 칸 · 사진 신고 갈래가 모두 이것 하나를 본다(아이폰 `teamPhotoOpen` 과 같은 자리).
    var groupPhotoDoorOpen: Bool { groupGates.teamPhoto && !groupPhoto.serverClosed }

    /// 설정 맨 위 '그룹 사진' 칸을 그리는가 — group 모드 · 문(team_photo) · 내 역할 그룹장/부그룹장.
    /// 소마(운영자 관리)여도 같다(#d_juIw4xHqPWH9 — 그룹 사진에 소마 예외 없음). 그룹 관리 칸 판정(그룹장 ∧ 소마 아님)을 쓰지 않는다.
    var showsSelectedGroupPhotoSection: Bool {
        isGroupMode && groupPhotoDoorOpen && selectedGroupRole?.canEditGroupPhoto == true
    }

    /// 서버가 문을 닫아 칸이 사라진 뒤 그 자리에 한 번 남기는 실패 줄("올리지 못했어요…" / "지우지 못했어요…").
    /// 그룹 패널을 닫으면 지워진다(`closeGroupPanel`).
    var groupPhotoClosedLine: String? {
        guard groupPhoto.serverClosed, isGroupMode, selectedGroupRole?.canEditGroupPhoto == true,
              let notice = groupPhoto.notice, notice.isError else { return nil }
        return notice.text
    }

    /// 정지 계정인가(부트 `me.suspended` — null = 정지 아님). 틀려도 서버가 begin 에서 `suspended` 로 막는다.
    var isGroupPhotoAccountSuspended: Bool { appBootstrap?.me?.suspended != nil }

    /// [사진 바꾸기] · 띠 [올리기] · [다시 올리기]를 누를 수 있는가. ([지우기]는 0.4.5 에 뺐다 — 사진 필수, 공통 §4.)
    var canChangeSelectedGroupPhoto: Bool {
        showsSelectedGroupPhotoSection && selectedGroup?.photoLocked != true
            && !isGroupPhotoAccountSuspended && !groupPhoto.busy
    }

    /// 사진 칸 안내 줄 — 위에서부터 첫 하나만(정지 → 잠금 → 가림). 가림은 **경로와 상관없이** `photoHidden` 하나만 본다(§8-3 ⑫).
    var groupPhotoGuideLine: String? {
        guard showsSelectedGroupPhotoSection else { return nil }
        if isGroupPhotoAccountSuspended { return GroupPhotoCopy.suspended }
        if selectedGroup?.photoLocked == true { return GroupPhotoCopy.locked }
        if selectedGroup?.photoHidden == true { return GroupPhotoCopy.hidden }
        return nil
    }

    /// 사진 칸 상태 줄(준비 · 올림). 결과 한 줄(`notice`)은 따로.
    var groupPhotoProgressLine: String? {
        if groupPhoto.preparing { return MessagePhotoText.preparing }
        if groupPhoto.uploading, visibleGroupPhotoDraft == nil { return GroupPhotoCopy.uploading }
        return nil
    }

    /// 덮개에 그릴 사진 — 그룹 패널 · 설정 쪽 · 같은 그룹 · 칸이 설 때만(그룹을 바꾸거나 역할이 바뀌면 저절로 사라진다).
    var visibleGroupPhotoDraft: GroupPhotoDraft? {
        guard isGroupPanelVisible, case .settings = groupState.panelPage, showsSelectedGroupPhotoSection,
              let draft = groupPhoto.draft, draft.teamID == selectedGroupID else { return nil }
        return draft
    }
}

// MARK: - 고르기 · 올리기

extension WorkTimerStore {
    /// [사진 바꾸기] — 열기 창(팝오버를 닫지 않는 `runModal` 길, 새 창 · NSApp.activate 없음) → 고른 파일 읽기.
    func pickGroupPhoto() {
        guard canChangeSelectedGroupPhoto, !CheckPanelVisibility.isRunningTests else { return }
        guard let url = MessagePhotoPanels.pickFile(message: GroupPhotoCopy.pickerMessage) else { return }
        prepareGroupPhoto(fileURL: url)
    }

    /// 고른 파일을 메인 밖에서 읽어(EXIF 방향 · ≤2048px) 덮개에 세운다. 반환 Task 는 시험이 기다리는 손잡이다.
    @discardableResult
    func prepareGroupPhoto(fileURL: URL) -> Task<Void, Never>? {
        guard canChangeSelectedGroupPhoto, let teamID = selectedGroupID else { return nil }
        groupPhoto.prepareToken += 1
        let token = groupPhoto.prepareToken
        let generation = sessionGeneration
        groupPhoto.preparing = true
        groupPhoto.notice = nil
        groupPhoto.cropError = nil
        return Task { @MainActor in
            // 고른 직후 바로 읽는다(샌드박스 사용자 선택 파일 허락이 살아 있는 동안).
            let box = await Task.detached(priority: .userInitiated) { () -> MessagePhotoImageBox? in
                (try? Data(contentsOf: fileURL)).flatMap(GroupPhotoRenderer.workingImage(from:)).map(MessagePhotoImageBox.init)
            }.value
            guard generation == sessionGeneration, token == groupPhoto.prepareToken else { return }
            groupPhoto.preparing = false
            guard selectedGroupID == teamID, showsSelectedGroupPhotoSection else { return }
            guard let box else {
                groupPhoto.notice = GroupPhotoNotice(text: GroupPhotoCopy.unreadable, isError: true)
                return
            }
            groupPhoto.draft = GroupPhotoDraft(id: UUID(), teamID: teamID, image: box)
        }
    }

    /// 덮개 [취소]. 올리는 중이면 아무것도 안 한다(날고 있는 올리기는 멈출 수 없다).
    func cancelGroupPhotoCrop() {
        guard !groupPhoto.uploading else { return }
        groupPhoto.discardDraft()
    }

    /// 덮개 [완료] — 만들기(384 JPEG) → begin → 올리기 → set. `rect` = 작업 그림 픽셀(위 · 왼쪽 원점, `GroupPhotoCrop.cropRect`).
    func commitGroupPhotoCrop(_ rect: CGRect) async {
        guard canChangeSelectedGroupPhoto, session != nil, let draft = visibleGroupPhotoDraft else { return }
        let teamID = draft.teamID
        let generation = sessionGeneration
        groupPhoto.uploading = true
        groupPhoto.cropError = nil
        groupPhoto.notice = nil
        defer { if generation == sessionGeneration { groupPhoto.uploading = false } }

        let image = draft.image
        let jpeg = await Task.detached(priority: .userInitiated) { GroupPhotoRenderer.render(image.image, crop: rect) }.value
        guard generation == sessionGeneration else { return }
        guard let jpeg else {
            groupPhoto.cropError = GroupPhotoCopy.failed
            return
        }

        switch await sendGroupPhoto(jpeg, teamID: teamID) {
        case .stale:
            return
        case .done(let team):
            await applyGroupPhotoTeam(team, teamID: teamID)
            guard generation == sessionGeneration else { return }
            groupPhoto.draft = nil
            groupPhoto.notice = GroupPhotoNotice(text: GroupPhotoCopy.changed, isError: false)
        case .refused(let status, let reason):
            await refuseGroupPhoto(status, reason: reason, teamID: teamID)
        case .failed(let error):
            guard let error else {
                groupPhoto.cropError = GroupPhotoCopy.failed
                return
            }
            if case .cancelled = classifyAuthError(error) { return }
            groupPhoto.cropError = Self.groupPhotoErrorText(error, fallback: GroupPhotoCopy.failed)
        }
    }

    /// 사진 한 장을 그룹에 올리는 한 길 — begin → Storage 올리기 → set. 설정 [사진 바꾸기] · 만든 직후 · 띠 [다시 올리기]가 같이 쓴다.
    /// invalid_photo{expired|used} 면 begin 부터 **한 번만** 다시(새 경로를 받아 다시 올린다). 같은 경로 409 는 이미 올라간 것.
    /// 결과만 돌려주고 화면 상태는 건드리지 않는다(부르는 쪽이 자기 자리에 그린다).
    func sendGroupPhoto(_ jpeg: Data, teamID: String) async -> GroupPhotoSendOutcome {
        let generation = sessionGeneration
        do {
            for attempt in 1...2 {
                let begin = try await withSessionRetry { active in
                    try await service.beginTeamPhoto(accessToken: active.accessToken, teamID: teamID)
                }
                guard generation == sessionGeneration else { return .stale }
                guard let begin else { return .refused(nil, reason: nil) }
                guard (begin.status ?? .ok) == .ok else { return .refused(begin.status, reason: begin.reason) }
                guard let path = begin.path else { return .failed(nil) }
                do {
                    try await withSessionRetry { active in
                        try await service.uploadTeamPhoto(accessToken: active.accessToken, path: path, jpeg: jpeg)
                    }
                } catch PrivateStorageError.alreadyExists {
                    // 같은 경로로 한 번 더 보낸 경우(세션 다시 고침) — 이미 올라가 있다. 대화방 사진과 같은 규칙.
                }
                guard generation == sessionGeneration else { return .stale }
                let set = try await withSessionRetry { active in
                    try await service.setTeamPhoto(accessToken: active.accessToken, teamID: teamID, path: path)
                }
                guard generation == sessionGeneration else { return .stale }
                guard let set else { return .refused(nil, reason: nil) }
                let status = set.status ?? .ok
                if status == .ok { return .done(set.team) }
                if status == .invalidPhoto, Self.groupPhotoRetryReasons.contains(set.reason ?? ""), attempt == 1 { continue }
                return .refused(status, reason: set.reason)
            }
            return .failed(nil)
        } catch {
            guard generation == sessionGeneration else { return .stale }
            return .failed(error)
        }
    }

    /// begin · set 의 `invalid_photo` 가운데 begin 부터 다시 할 이유. `bad_file` 은 다시 하지 않는다(같은 JPEG 이면 또 걸린다).
    nonisolated static let groupPhotoRetryReasons: Set<String> = ["expired", "used"]

    /// 던져진 오류의 문구 — 만료 토큰(다시 고쳐도 실패)은 지금 로그인 문구, 나머지(Storage 403 · 413 · 네트워크 등)는 사진 문구.
    nonisolated static func groupPhotoErrorText(_ error: Error, fallback: String) -> String {
        if let serviceError = error as? SupabaseWorkServiceError, serviceError == .sessionExpired {
            return AuthErrorRules.message(for: error, fallback: fallback)
        }
        return fallback
    }

    /// 거절 표(인계 6-6 · CONTRACT §8-2 ③). 덮개를 닫는 갈래는 사진 칸 `notice`(빨강), 열어 두는 갈래는 덮개 안 `cropError`.
    /// 맥의 옛 그룹 문구(아직 열리지 않은 기능 · 권한이 없어요 · 잠시 후)는 이 흐름에서 쓰지 않는다.
    private func refuseGroupPhoto(_ status: RPCStatus?, reason: String?, teamID: String) async {
        let decision = Self.groupPhotoRefusal(status, reason: reason, failed: GroupPhotoCopy.failed)
        if decision.closesDoor { groupPhoto.serverClosed = true }
        if decision.rereadMembership {
            let generation = sessionGeneration
            await confirmGroupMembership()
            guard generation == sessionGeneration else { return }
        }
        if decision.closesCrop {
            groupPhoto.discardDraft()
            groupPhoto.notice = GroupPhotoNotice(text: decision.text, isError: true)
        } else {
            groupPhoto.cropError = decision.text
        }
    }

    /// 거절 한 건의 판정(순수 — 시험이 표로 잰다). `status` nil = 함수 없음.
    /// 12-07 아이폰 1.0.24 와 맞춤: ① `rate_limited` 는 덮개를 **열어 둔다**(덮개 안 한 줄) ·
    /// ② `not_enabled` · 함수 없음 · `unauthorized` 는 실패 한 줄 뒤 **이번 로그인 동안 입구를 닫는다**(`closesDoor`).
    nonisolated static func groupPhotoRefusal(_ status: RPCStatus?, reason: String?, failed: String)
        -> (text: String, closesCrop: Bool, rereadMembership: Bool, closesDoor: Bool) {
        guard let status else { return (failed, true, false, true) }
        switch status {
        case .notEnabled: return (failed, true, false, true)
        case .unauthorized: return (failed, true, false, true)
        case .forbidden:
            // reason 은 role · photo_locked 둘뿐(소마는 서버가 보지 않는다). 모르면 권한 갈래 — 다시 읽은 값이 스스로 맞춘다.
            return reason == "photo_locked" ? (GroupPhotoCopy.locked, true, true, false)
                : (GroupPhotoCopy.forbiddenRole, true, true, false)
        case .suspended: return (GroupPhotoCopy.suspended, true, false, false)
        case .rateLimited: return (GroupPhotoCopy.rateLimited, false, false, false)
        default: return (failed, false, false, false)
        }
    }

    /// set 응답의 그룹 줄에서 **사진 네 칸만** 옮긴다. 줄을 통째로 바꾸지 않는다 — 응답의 `chat_unread` 는 늘 0 이라
    /// 통째로 바꾸면 대화방 안 읽은 배지가 사라진다(서버 인계 §3). 응답에 줄이 없으면 목록을 다시 읽는다.
    func applyGroupPhotoTeam(_ team: GroupSummary?, teamID: String) async {
        guard let team, team.teamId == teamID, var list = groupState.list, var teams = list.teams,
              let index = teams.firstIndex(where: { $0.teamId == teamID }) else {
            await confirmGroupMembership()
            return
        }
        teams[index].photoPath = team.photoPath
        teams[index].photoHidden = team.photoHidden
        teams[index].photoLocked = team.photoLocked
        teams[index].photoMine = team.photoMine
        list.teams = teams
        groupState.list = list
        // 사진이 생기면 만든 직후 실패해 들고 있던 JPEG 은 쓸 데가 없다(설정 [사진 바꾸기]로 올렸을 때도).
        if GroupPhoto.url(path: team.photoPath) != nil {
            groupPhoto.failedCreatePhotos[teamID] = nil
            if groupPhoto.bandNoticeTeamID == teamID { groupPhoto.bandNotice = nil }
        }
    }
}
