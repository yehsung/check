import CheckCore
import Foundation

/// 그룹 화면 문구(1.0.20 · 대표 B안 #d_JTKIs4okxaxt "탭 그대로, 지금 탭에서 그룹 고르기(보완 포함)").
/// 새 문구는 모두 여기 한 곳에 둔다 — 출시 게이트 기능 문구 표가 여기서 가져간다. '팀→그룹' 일괄 바꾸기는 마지막 한 커밋.
package enum GroupsText {
    // 칩 줄
    package static let addGroupChip = "+ 그룹"
    package static let personalChip = "개인"
    /// 칩이 넘칠 때(GroupsRules.chipMenuThreshold 초과) 펼침 메뉴 머리. 예: "내 그룹 5개".
    package static func menuTitle(count: Int) -> String { "내 그룹 \(count)개" }
    package static let manageGroups = "내 그룹 관리"
    /// 〔1.0.22〕 카드 그룹 이름(▾) — 보이스오버 힌트(누르면 내 그룹 팝업).
    package static let pickerHint = "그룹 바꾸기"

    // 그룹 카드(지금 탭)
    package static let roleOwner = "그룹장"
    package static let roleDeputy = "부그룹장"
    package static let adminManaged = "운영자 관리"
    package static let visibilityPublic = "공개"
    package static let visibilityPrivate = "비공개"
    package static func memberCount(_ count: Int) -> String { "\(count)명" }
    package static func workingCount(_ count: Int) -> String { "\(count)명 근무 중" }
    package static let nobodyWorking = "지금 근무 중인 사람이 없어요"
    package static func groupAverage(_ text: String) -> String { "그룹 평균 \(text)" }
    package static let chatButton = "대화방"
    package static let inviteButton = "초대"
    package static let rankingButton = "순위"

    // 그룹이 없을 때(보완 (2))
    package static let soloTitle = "혼자서도 돼요"
    /// 〔1.0.27 · 20번 · 대표 #d_vnQh4V5j2mGO〕 든 그룹 없이 가입 승인을 기다릴 때 '혼자서도 돼요' 카드 맨 위 한 줄 — 안드로이드 판 16 과 같은 글:
    /// 하나면 '○○ 그룹 승인 기다리는 중', 둘 이상이면 '○○ 그룹 외 N곳 승인 기다리는 중'(○○ = 가장 최근 요청 · N = 나머지 수).
    /// 이름이 비면 '그룹 승인 기다리는 중' · 여럿이면 '그룹 N곳 승인 기다리는 중'(N = 전부 — 이름 없는 '그룹 외'는 읽히지 않는다).
    package static func soloPendingLine(_ groupName: String, others: Int = 0) -> String {
        let name = groupName.trimmingCharacters(in: .whitespacesAndNewlines)
        let others = max(0, others)
        if name.isEmpty { return others == 0 ? "그룹 승인 기다리는 중" : "그룹 \(others + 1)곳 승인 기다리는 중" }
        return others == 0 ? "\(name) 그룹 승인 기다리는 중" : "\(name) 그룹 외 \(others)곳 승인 기다리는 중"
    }
    package static let soloLines = [
        "근무 기록 · 할 일 · 미니게임 · 루비는 지금처럼 쓸 수 있어요",
        "그룹에 들면 같이 일하는 사람과 근무 · 대화방 · 순위를 함께 봐요",
    ]
    package static let enterCode = "초대 코드 넣기"
    package static let findGroup = "공개 그룹 찾기"
    package static let createGroup = "새 그룹 만들기"
    /// PR-05 — 그룹을 근태 관리에 쓰지 않는다는 안내(만들기 · 0개 카드 · 들어갈 때).
    package static let notAttendance = "그룹은 근태 관리용이 아니에요"

    // 메시지 탭 · 대화방(B안 ④⑤ · MS-05·MS-06)
    package static let chatSectionTitle = "그룹 대화방"
    package static func chatSectionCount(_ count: Int) -> String { "\(count)개" }
    package static let directSectionTitle = "1:1 대화"
    package static func roomSubtitle(memberCount: Int) -> String { "\(memberCount)명 · 대화방" }
    package static let noReadReceipts = "읽음 표시가 없는 방이에요"
    package static let roomMuted = "이 방 알림을 껐어요 · 안 읽은 수만 쌓여요"
    package static let roomUnmuted = "이 방 알림을 다시 켰어요"
    package static let roomEmpty = "아직 글이 없어요 · 첫 인사를 남겨 보세요"
    /// 대화방 목록 줄 빗금 종의 읽는 말(1.0.25 까지 줄 안 기호 라벨 — 1.0.26 부터 줄 한 마디 `GroupsRules.chatRowAccessibilityText` 가 잇는다).
    package static let chatRowMutedSpoken = "알림 끔"
    package static let deletedUser = "탈퇴한 사용자"
    package static let hiddenByOperator = "운영자가 가린 글이에요"
    /// 〔1.0.24 · A46〕 그룹장 · 부그룹장이 가린 글 자리표(계약 §2-1 예시 글 그대로 — 부그룹장이 가려도 이 글이다. 누가 가렸는지는 보이지 않는다).
    package static let hiddenByLeader = "그룹장이 가린 글이에요"
    /// 〔1.0.24 · A46〕 말풍선 메뉴 · 확인 창 · 안내(세 기기 같은 글자 — 인계 `.claude/phone-1024/HANDOFF-A46-ios-1206.md`).
    package static let hideAction = "가리기"
    package static let unhideAction = "다시 보이기"
    package static let hideConfirmTitle = "이 글을 가릴까요?"
    package static let hideConfirmBody = "그룹원 모두에게 ‘그룹장이 가린 글이에요’로 보여요. 그룹장 · 부그룹장은 다시 보이게 할 수 있어요."
    package static let unhideConfirmTitle = "이 글을 다시 보이게 할까요?"
    package static let unhideConfirmBody = "그룹원 모두에게 원래 글이 다시 보여요."
    package static let messageHiddenToast = "글을 가렸어요"
    package static let messageUnhiddenToast = "글을 다시 보이게 했어요"
    package static let hideForbidden = "이 글은 가릴 수 없어요"
    package static let unhideForbidden = "이 글은 다시 보이게 할 수 없어요"
    package static let hideAdminDecided = "운영자가 확인한 글이라 가릴 수 없어요"
    package static let unhideAdminHidden = "운영자가 가린 글이라 다시 보이게 할 수 없어요"
    package static let hideNotFound = "찾을 수 없는 글이에요"
    package static let hideUnavailable = "지금은 글을 가릴 수 없어요"
    package static let hideFailed = "가리지 못했어요 · 잠시 뒤 다시 해 주세요"
    package static let unhideFailed = "다시 보이게 하지 못했어요 · 잠시 뒤 다시 해 주세요"
    package static let photoLabel = "사진"
    /// 〔새 디자인 3단계 · C22〕 1:1 쓰기 칸과 같은 자리글 하나(`MessagesComposerRules.placeholder`).
    package static let composerPlaceholder = MessagesComposerRules.placeholder
    package static let resend = "다시 보내기"
    package static let sendFailed = "보내지 못했어요"
    /// 대화방 사진(명세 쓰기 칸 · MS-02).
    package static let photoSendFailed = "사진을 보내지 못했어요"
    /// 올리기가 거절됐는데 서버가 다른 사유를 말하지 않았다(대개 한 시간 한도 — 맥 `photoUploadRefused` 와 같은 글자).
    package static let photoUploadRefused = "사진을 올리지 못했어요 · 잠시 뒤에 보내 주세요"
    package static let photoCaptionTooLong = "설명은 200자까지 보낼 수 있어요"
    /// 대화방 ⋯ 메뉴 — 그룹 화면으로.
    package static let groupScreen = "그룹 화면"
    /// 대화방 글 길이 상한(계약 §3-6 — 1:1 과 같다).
    package static let messageLimit = 200

    // 그룹 화면(그림 ③ · 명세 3)
    package static let showWorkOnBand = "이 그룹에 내 근무가 보여요"
    package static let showWorkOffBand = "이 그룹엔 내 근무가 안 보여요"
    package static let turnOff = "끄기"
    package static let turnOn = "켜기"
    package static func memberOfLimit(_ count: Int, _ limit: Int?) -> String { limit.map { "\(count) / \($0)명" } ?? "\(count)명" }
    package static func deputyLine(_ names: [String]) -> String? {
        guard let first = names.first else { return nil }
        return names.count == 1 ? "부그룹장 \(first)" : "부그룹장 \(first) 외 \(names.count - 1)"
    }
    package static let roleMember = "그룹원"
    package static func goalLine(hours: Int) -> String { "그룹 목표 1인당 주 \(hours)시간" }
    package static let noGoal = "그룹 목표가 아직 없어요"
    package static func percent(_ value: Int) -> String { "\(value)%" }
    package static let tileChat = "대화방"
    /// 〔새 디자인 2단계 · 그룹 화면〕 3열 단추 [초대 n](요청 수 배지 — 시안 한 낱말, 안드로이드 `GroupHomeText.invite`).
    package static let tileInvite = "초대"
    /// 〔B7〕 [초대] 읽는 말 — 요청 수 배지(그룹장 · 부그룹장)가 있으면 "초대, 가입 요청 2개"(안드로이드와 같은 말).
    package static func inviteSpoken(pending: Int) -> String { pending > 0 ? "\(tileInvite), 가입 요청 \(pending)개" : tileInvite }
    /// 〔B7〕 [알림 켬]/[알림 꺼짐] 읽는 말 — 누르면 무엇이 되는지.
    package static func notifySpoken(muted: Bool) -> String {
        muted ? "\(tileNotifyOff), 누르면 이 그룹 알림을 켜요" : "\(tileNotifyOn), 누르면 이 그룹 알림을 꺼요"
    }
    /// 〔B7〕 '이번 주 순위' 오른쪽 "6명 ›"(그룹 인원) — 누르면 멤버 화면. 읽는 말 "멤버 6명".
    package static func membersCount(_ count: Int) -> String { "\(count)명" }
    package static func membersEntrySpoken(_ count: Int) -> String { "멤버 \(count)명" }
    package static let tileNotifyOn = "알림 켬"
    package static let tileNotifyOff = "알림 꺼짐"
    package static let notifyMutedToast = "이 그룹 알림을 껐어요 · 소식은 그대로 오고 소리·알림만 꺼져요"
    package static let notifyUnmutedToast = "이 그룹 알림을 다시 켰어요"
    package static let weekRankingTitle = "이번 주 순위"
    package static let myRowHidden = "이 그룹엔 근무를 안 보여요"
    /// 〔새 디자인 2단계 · 그룹 화면〕 정보 판 아래 칸 제목(안드로이드 `GroupHomeText` 와 같은 글).
    package static let groupAverageTitle = "이번 주 그룹 평균"
    /// 평균을 모를 때(보인 사람 없음 · 받기 전).
    package static let unknownAverage = "–"
    /// "/ 목표 40시간" — 목표가 없으면 nil(줄 · % · 막대 없음).
    package static func goalSuffix(hours: Int?) -> String? {
        guard let hours, hours > 0 else { return nil }
        return "/ 목표 \(hours)시간"
    }
    /// 정보 판 이름 아래 "6명 · 공개"(운영자 관리면 "79명 · 운영자 관리"). 역할은 화면이 왕관 + 강조색으로 덧붙인다.
    package static func homeInfoLine(memberCount: Int, isPublic: Bool, adminManaged: Bool) -> String {
        "\(memberCount)명 · \(adminManaged ? Self.adminManaged : (isPublic ? visibilityPublic : visibilityPrivate))"
    }
    package static let homeLoadFailed = "그룹을 불러오지 못했어요"
    /// 〔1.0.24 · F07〕 대화방 첫 쪽을 못 받았다(예전엔 '아직 글이 없어요'가 떴다).
    package static let roomLoadFailed = "대화를 불러오지 못했어요"
    package static func leftToast(_ name: String) -> String { "\(name)에서 나왔어요" }
    package static let disbandedToast = "해산한 그룹이에요"
    /// 〔1.0.24 · B43〕 남이 나를 내보냈거나(또는 신호를 놓쳐 까닭을 모름) 그룹이 해산됐다 — 어느 화면에 있든 한 번(안드로이드 WP-08 과 같은 말).
    package static func removedNotice(_ name: String) -> String {
        name.isEmpty ? "그룹에서 나가게 됐어요" : "‘\(name)’ 그룹에서 나가게 됐어요"
    }
    package static func disbandedNotice(_ name: String) -> String {
        name.isEmpty ? "그룹이 해산됐어요" : "‘\(name)’ 그룹이 해산됐어요"
    }
    package static let saveFailed = "저장하지 못했어요 · 잠시 뒤 다시 시도해 주세요"

    // 그룹 설정(톱니 · 명세 4)
    package static let settingsTitle = "그룹 설정"
    package static let sectionMine = "나에게만 적용"
    package static let sectionInfo = "그룹 정보"
    package static let sectionManage = "그룹장 · 부그룹장"
    package static let showWorkSwitch = "이 그룹에 내 근무 보이기"
    package static let showWorkDetail = "끄면 이 그룹 현황·사람별 순위·리그 숫자에서 내 근무가 빠져요"
    package static let notifySwitch = "이 그룹 알림 끄기"
    package static let notifyDetail = "찌르기·메시지·확성기·대화방 소식은 그대로 오고, 소리·말풍선·폰 알림만 꺼져요"
    package static let celebrateSwitch = "맥 출근 인사·목표 말풍선"
    package static let celebrateDetail = "맥 캐릭터가 이 그룹 사람의 출근과 주간 목표 달성을 알려 줘요"
    package static let leaveGroup = "그룹 나가기"
    package static func membersRow(_ count: Int, _ limit: Int?) -> String { "멤버 " + memberOfLimit(count, limit) }
    package static let publicGroup = "공개 그룹"
    package static let privateGroup = "비공개 그룹"
    package static let adminManagedNote = "운영자가 관리하는 그룹이에요 · 설정은 운영자가 바꿔요"
    /// 〔1.0.24 · F25〕 운영자가 이름을 가린 그룹 — 그룹 화면 · 설정 한 줄. 이름을 바꿔도 풀리지 않아서(서버 `team_update` 는
    /// `name_hidden_at` 을 두고 바꾼다) '바꾸면 다시 보여요'라고 하지 않는다.
    package static let nameHiddenNote = "운영자가 이 그룹 이름을 가렸어요 · 그룹 밖에서는 이름이 보이지 않아요"
    package static func goalRow(hours: Int?) -> String { hours.map { "주간 목표 1인당 주 \($0)시간" } ?? "주간 목표" }
    package static let inviteCodeRow = "초대 코드"
    package static func requestsRow(_ count: Int) -> String { count > 0 ? "가입 요청 \(count)" : "가입 요청" }
    /// 그룹 설정 관리 칸(명세 4 표 · SF-06) — 이 그룹 지난 확성기로 간다.
    package static let megaphoneHideRow = "지난 확성기 내리기"
    package static let groupNameRow = "그룹 이름"
    package static let visibilityRow = "공개 / 비공개"
    package static let approvalSwitch = "승인 받고 들이기"
    package static let approvalDetail = "코드·링크로 와도 승인해야 들어와요"
    package static let inviteByMembersSwitch = "그룹원도 초대하기"
    package static let assignDeputy = "부그룹장 지정"
    package static let transferOwner = "그룹장 넘기기"
    package static let disband = "그룹 해산"

    // 나가기 · 해산 확인(명세 4-3)
    package static func leaveTitle(_ name: String) -> String { "\(name)에서 나갈까요?" }
    package static let leaveBody = "나가도 내 근무 기록은 남아요. 이 그룹 대화방과 순위에서 빠지고, 다른 그룹을 함께 쓰지 않는 사람과는 지난 대화만 읽을 수 있어요. 그 사람과 걸려 있던 대결 신청은 닫혀요."
    package static let leaveButton = "나가기"
    package static let ownerMustTransfer = "그룹장은 그룹장을 넘긴 뒤에 나갈 수 있어요"
    package static let ownerAloneTitle = "혼자 남은 그룹이라 나가면 해산돼요"
    package static let ownerAloneBody = "7일 뒤 완전히 지워져요."
    package static let ownerAloneButton = "나가고 해산"
    package static let adminLeaveBody = "운영자가 관리하는 그룹이라 초대 코드로 다시 들어올 수 없어요. 다시 들어오려면 운영자에게 요청해야 해요."
    package static func disbandTitle(_ name: String) -> String { "\(name)\(MeText.particle(name, withFinal: "을", withoutFinal: "를")) 해산할까요?" }
    package static let disbandBody = "모든 사람이 이 그룹에서 빠지고 리그·공개 목록에서도 바로 빠져요. 대화방도 닫혀요. 7일 뒤 완전히 지워지고, 근무 기록은 각자에게 남아요."
    package static let disbandButton = "해산"
    package static let cancel = "취소"

    // 시트 문구(명세 4-4)
    package static let nameLimit = 20
    package static let nameInvalid = "이름은 1~20자로 적어 주세요"
    package static let save = "저장"
    package static let goalSheetTitle = "주간 목표"
    package static func goalHoursOption(_ hours: Int) -> String { "1인당 주 \(hours)시간" }
    package static let makePublicTitle = "공개로 바꿀까요?"
    package static let makePublicBody = "공개 목록·검색에 나오고, 근무를 보이는 사람이 3명 이상이면 이번 주부터 리그에 이름·인원·1인당 평균 근무 시간·근무 중 인원이 보여요."
    package static let makePrivateTitle = "비공개로 바꿀까요?"
    package static let makePrivateBody = "코드·링크로만 들어올 수 있고, 리그에서도 지난 주 기록까지 빠져요."
    package static let makePublic = "공개로 바꾸기"
    package static let makePrivate = "비공개로 바꾸기"

    // 멤버 화면(명세 4-2)
    package static func membersTitle(_ count: Int, _ limit: Int?) -> String { limit.map { "멤버 \(count) / \($0)" } ?? "멤버 \(count)" }
    package static let makeDeputy = "부그룹장으로 지정"
    package static let removeDeputy = "부그룹장 해제"
    package static let kick = "내보내기"
    package static func kickTitle(_ name: String) -> String { "\(name)님을 내보낼까요?" }
    package static func kickBody(_ name: String) -> String { "\(name)님 근무 기록은 남고 이 그룹에서만 빠져요. 다시 들어오려면 초대 코드가 필요해요." }
    package static func transferTitle(_ name: String) -> String { "\(name)님에게 그룹장을 넘길까요?" }
    package static let transferBody = "넘기면 나는 부그룹장이 돼요."
    package static let transferButton = "넘기기"
    // 〔1.0.25〕 넘기고 나가기(나가기 확인 → [그룹장 넘기기] → 고르기) — 안드로이드 판 14 GroupManageText 와 같은 글.
    package static let pickSuccessorThenLeave = "그룹장을 넘길 사람을 골라 주세요 · 넘긴 뒤 바로 나가요"
    package static func transferAndLeaveTitle(_ name: String) -> String { "‘\(name)’님에게 그룹장을 넘기고 나갈까요?" }
    package static let transferAndLeaveBody = "넘기면 나는 부그룹장이 돼요 · 되돌리려면 새 그룹장이 다시 넘겨 줘야 해요"
    package static let transferAndLeaveButton = "넘기고 나가기"
    package static let suspendedMember = "이용 정지"
    package static let sendMessage = "메시지 보내기"
    package static let block = "차단"

    // 초대 시트(그림 ⑥ · 명세 8)
    package static func inviteTitle(_ name: String) -> String { "\(name)에 초대" }
    package static let inviteCodeLabel = "초대 코드"
    package static let copy = "복사"
    package static let copied = "복사됨"
    package static func expiresIn(days: Int) -> String { days <= 0 ? "오늘 만료" : "\(days)일 뒤 만료" }
    package static let noExpiry = "만료 없음"
    package static let expired = "만료됨"
    package static func usesOf(_ used: Int, _ max: Int) -> String { "\(max)번 중 \(used)번 씀" }
    package static let noUseLimit = "횟수 제한 없음"
    package static let rotateCode = "코드 바꾸기"
    package static let sendInviteLink = "초대 링크 보내기"
    package static let inviteLinkNote = "링크를 누르면 앱이 열려 이 그룹을 미리 보여 줘요. 앱이 없으면 웹에서 코드를 보여 줘요."
    package static func inviteShare(name: String, link: String) -> String { "아잉체크 '\(name)' 그룹에 초대해요\n\(link)" }
    package static func headcount(_ count: Int, _ limit: Int?) -> String { "인원 " + memberOfLimit(count, limit) }
    package static let inviteLoadFailed = "초대 코드를 불러오지 못했어요"
    package static func requestsTitle(_ count: Int) -> String { "가입 요청 \(count)명" }
    package static let requestsEmpty = "받은 가입 요청이 없어요"
    package static let approve = "승인"
    package static let reject = "거절"
    package static func approvedToast(_ name: String) -> String { "\(name)님이 들어왔어요" }
    package static let requestFull = "인원이 다 차서 승인할 수 없어요"
    package static let requestLimitTeams = "이 사람은 이미 그룹 5개에 들어 있어요"
    package static let requestNotFound = "이미 처리된 요청이에요"
    package static let retryLater = "잠시 뒤 다시 시도해 주세요"

    // 코드 바꾸기 시트(명세 8-2)
    package static let rotateTitle = "초대 코드 바꾸기"
    package static let expiryLabel = "만료"
    package static let usesLabel = "횟수"
    /// 만료 고르기(일 — nil = 만료 없음).
    package static let expiryOptions: [Int?] = [nil, 1, 7, 30]
    /// 횟수 고르기(번 — nil = 제한 없음).
    package static let useOptions: [Int?] = [nil, 1, 5, 20, 50]
    package static func expiryOption(_ days: Int?) -> String { days.map { "\($0)일" } ?? "만료 없음" }
    package static func useOption(_ count: Int?) -> String { count.map { "\($0)번" } ?? "제한 없음" }
    package static let rotateWarning = "새 코드를 만들면 지금 코드와 링크는 바로 쓸 수 없어요"
    package static let rotateButton = "새 코드 만들기"
    package static let rotatedToast = "새 코드를 만들었어요"

    // 내 그룹 시트(그림 ② · 명세 5)
    package static let myGroupsTitle = "내 그룹"
    package static func myGroupsCount(_ count: Int, _ max: Int) -> String { "\(count) / \(max)" }
    package static let myGroupsSubtitle = "처음 든 순서대로 지금 탭에 칩이 놓여요"
    package static let waitingApproval = "승인 기다리는 중"
    package static let cancelRequest = "요청 취소"
    package static let requestCancelled = "요청을 취소했어요"
    package static let addGroupTitle = "그룹 더하기"
    package static let codePlaceholder = "초대 코드"
    package static let enter = "들어가기"
    /// 〔B11e ④〕 승인제 공개 그룹 줄 단추(안드로이드와 같은 글).
    package static let requestShort = "요청"
    package static let createAllowed = "하루 3개까지 만들 수 있어요"
    package static let createNeedsSocial = "구글·애플로 가입한 계정만 그룹을 만들 수 있어요"
    package static let createSuspended = "이용이 정지된 계정이에요"
    package static func groupsFull(_ max: Int) -> String { "그룹은 \(max)개까지 들 수 있어요 · 하나를 나가면 더할 수 있어요" }
    package static let close = "닫기"

    // 나 탭(보완 4 · 명세 13)
    package static let meNoGroups = "그룹 없음"
    package static let meJoinPrompt = "그룹에 들어 보세요"
    package static func meProfileGroup(_ name: String, others: Int) -> String { others > 0 ? "\(name) 외 \(others)" : name }

    // 들어가기 결과(명세 9-3)
    package static func joinedToast(_ name: String) -> String { "\(name)에 들어왔어요" }
    package static let requestSent = "가입 요청을 보냈어요 · 결과는 알림으로 알려 드려요"
    package static let alreadyMember = "이미 든 그룹이에요"
    package static let joinNotFound = "그룹을 찾지 못했어요 · 코드를 확인해 주세요"
    package static let joinExpired = "만료된 코드예요 · 그룹장에게 새 코드를 받아 주세요"
    package static let joinUsedUp = "쓸 수 있는 횟수가 다 된 코드예요"
    package static let joinFull = "인원이 다 찬 그룹이에요"
    package static func joinLimitTeams(_ max: Int) -> String { "그룹은 \(max)개까지 들 수 있어요 · 하나를 나가면 들어갈 수 있어요" }
    package static let suspendedAction = "이용이 정지된 계정이라 할 수 없어요"

    // 새 그룹 만들기(명세 6)
    package static let createTitle = "새 그룹 만들기"
    package static let namePlaceholder = "그룹 이름"
    package static let publicOptionNote = "공개 목록·검색·리그에 나와요"
    package static let privateOptionNote = "코드·링크로만 들어와요 · 리그에도 안 나가요"
    package static let goalStepperNote = "나중에 그룹장·부그룹장이 바꿀 수 있어요"
    package static let createNotes = [
        "그룹은 근태 관리용이 아니에요 · 각자 그룹마다 내 근무 보이기를 끌 수 있어요",
        "공개 그룹은 이름·인원·1인당 평균 근무 시간·근무 중 인원이 리그에서 모두에게 보일 수 있어요",
    ]
    package static let createButton = "만들기"
    package static let cannotCreateTitle = "그룹을 만들 수 없는 계정이에요"
    package static let cannotCreateSuspended = "이용이 정지된 계정이라 그룹을 만들 수 없어요"
    package static func createdToast(_ name: String) -> String { "\(name)\(MeText.particle(name, withFinal: "을", withoutFinal: "를")) 만들었어요" }
    package static let createdReward = "내가 만든 그룹에 2명이 모이면 루비 50, 5명이 모이면 루비 200"
    package static func createLimitTeams(_ max: Int) -> String { "그룹은 \(max)개까지 들 수 있어요 · 하나를 나가면 만들 수 있어요" }
    package static let createLimitCreated = "내가 만든 그룹은 5개까지 둘 수 있어요"
    package static let createLimitDaily = "그룹은 하루 3개까지 만들 수 있어요 · 내일 다시 만들어 주세요"

    // 공개 그룹 찾기 · 미리보기(명세 7)
    package static let findTitle = "공개 그룹 찾기"
    package static let searchPrompt = "그룹 이름 찾기"
    package static let approvalChip = "승인제"
    package static func publicLine(memberCount: Int, goalHours: Int?) -> String {
        goalHours.map { "\(memberCount)명 · 1인당 주 \($0)시간" } ?? "\(memberCount)명"
    }
    package static let myGroupBadge = "내 그룹"
    package static let findEmptySearch = "찾는 그룹이 없어요 · 초대 코드로 들어가거나 새로 만들어 보세요"
    package static let findEmptyAll = "아직 공개 그룹이 없어요"
    package static let findFailed = "공개 그룹을 불러오지 못했어요"
    package static func findFull(_ max: Int) -> String { "그룹은 \(max)개까지 들 수 있어요" }
    package static let previewNotice = "들어가면 이 그룹 사람이 내 근무 중 여부·시작 시각·오늘과 이번 주 시간을 봐요 · 그룹마다 끌 수 있어요"
    package static let sendRequest = "가입 요청 보내기"
    package static let reportGroup = "이 그룹 신고"
    /// 그룹 표지 사진의 읽는 말(계약 group-photo-1206 §8-2-3). 이름 글자가 곁에 보이는 자리에서는 표지를 숨겨 읽히지 않는다(§8-5-4).
    package static func photoBadgeLabel(_ name: String) -> String { "\(name) 그룹 사진" }
    package static let inviteReceivedTitle = "그룹 초대"
    package static let previewNotFound = "없는 초대 코드예요"
    package static let open = "열기"

    // 신고(명세 7-3)
    package static let reportGroupTitle = "이 그룹을 신고할까요?"
    package static let reportMessageTitle = "이 글을 신고할까요?"
    /// 대화방 남의 글 · 사진 길게 누르기(맥 `GroupReportCopy.chatAction` 과 같은 글자).
    package static let reportMessageAction = "이 글 신고하기"
    /// 이유 글자는 1:1 신고 · 운영자 화면과 같은 `ContentReportReason.label`(스팸 · 욕설·괴롭힘 · 부적절한 내용 · 기타).
    package static func reportReason(_ reason: ContentReportReason) -> String { reason.label }
    package static func reportProfileTitle(_ name: String) -> String { "\(name)님을 신고할까요?" }
    package static let reportDetailPlaceholder = "직접 적기"
    package static let reportDetailLimit = ContentReportDetail.maxLength
    package static let reportDetailOverflow = "자세한 내용은 \(ContentReportDetail.maxLength)자까지예요"
    package static let reportAndBlock = "신고하고 차단"
    /// [신고하고 차단] 시트의 설명 — 1:1 신고의 차단 설명과 같은 글자.
    /// 차단 사실 문장은 코어 한 곳에서만(`BlockReportText.reportAlsoBlockDetail` — 맥 시험 '폰과 맥이 같은 문구 원천을 읽는다').
    package static let reportAndBlockNote = "신고한 뒤 차단해요 · " + BlockReportText.reportAlsoBlockDetail
    package static let report = "신고"
    package static let invalidAction = "지금은 할 수 없어요"
    package static let reportSend = "신고하기"
    package static let reportDone = "신고를 받았어요 · 운영자가 확인해요"
    package static let reportLimited = "오늘은 더 신고할 수 없어요"

    // 순위 탭(B안 ⑦ · 명세 12)
    package static let rankingsAllChip = "전체"
    /// 〔B11d〕 순위 탭 머리 범위 메뉴의 보이스오버 이름(값 = 고른 범위 이름).
    package static let rankingScopeLabel = "순위 범위"
    /// 그룹 모드 세그먼트 첫 칸(켜는 날 전은 지금처럼 '팀 리그').
    package static let workSegment = "근무"
    /// 〔1.0.25 출시 전 R03 · 12-11 시안 §1-3〕 판 위 기간 줄: '이번 주 · 1인당 평균'(지난 주 '지난주 · 1인당 평균'). 예전 제목 '그룹 리그'와
    /// 그 아래 긴 안내 줄은 뺐다(§1-3 '긴 설명 문장은 뺀다' — 안드로이드도 없다).
    package static func leaguePeriod(_ weekName: String) -> String { "\(weekName) · \(RankingsText.leagueAverageHint)" }
    package static let myGroupChip = "내 그룹"
    package static let nobodyWorkingShort = "근무 중 없음"
    /// 〔1.0.25 출시 전 R49〕 리그 줄 둘째 줄 — 이번 주 기록이 아예 없는 그룹(안드로이드 `RankingsText.leagueWorking` 과 같은 글).
    package static let leagueNoRecord = "이번 주 기록 없음"
    /// 〔R49〕 리그 줄 둘째 줄 끝 '목표 40시간'.
    package static func leagueGoal(_ hours: Int) -> String { "목표 \(hours)시간" }
    /// 〔R49〕 달성 % 를 모를 때(평균 0 · 목표 모름).
    package static let leagueNoPercent = "—"
    package static let lockedPrivate = "비공개라 리그엔 안 나가요 · 우리만 봐요"
    package static let lockedTooFew = "근무를 보이는 사람이 3명이 되면 리그에 나가요 · 우리만 봐요"
    package static let leagueEmptyThisWeek = "아직 이번 주 근무한 그룹이 없어요"
    package static let leagueEmptyPastWeek = "그 주엔 근무한 그룹이 없었어요"
    /// 〔R03 · 시안 §1-3〕 그룹을 고른 근무 판의 기간 줄: '이번 주 · 6명'(그룹 인원 — 모르면 주 이름만). 안드로이드 `peoplePeriod` 와 같은 꼴.
    /// 예전 제목 '이번 주 순위'와 아래 꼬리 글('이 그룹에 근무를 보이게 한 사람만 나와요')은 뺐다.
    package static func personPeriod(_ weekName: String, members: Int?) -> String {
        guard let members, members > 0 else { return weekName }
        return "\(weekName) · \(memberCount(members))"
    }
    package static let personEmptyThisWeek = "이번 주 근무를 보인 사람이 아직 없어요"
    package static let personEmptyPastWeek = "그 주엔 근무를 보인 사람이 없었어요"
    package static let meChip = "나"
    package static let statusResting = "쉬는 중"
    package static let statusDisconnected = "연결 끊김"
    package static let statusFocus = "집중"
    package static let thisWeek = "이번 주"
    package static let lastWeek = "지난주"
    package static func weeksAgo(_ count: Int) -> String { "\(count)주 전" }
    // 전체 순위를 아직 안 켠 사람(need_opt_in)
    package static let optInTitle = "전체 순위는 켠 사람끼리 봐요"
    package static let optInBody = "'전체 순위 공개'를 켜면 다른 그룹 사람과 함께 순위에 나와요. 다른 그룹 사람에게는 별명·캐릭터만 보여요."
    package static let optInButton = "켜기"
    /// 그룹 모드의 설정 절 이름은 '순위 공개'다(`MeText.rankSection`).
    package static let optInSettingsHint = "나 → 설정 → 순위 공개에서도 바꿀 수 있어요"
    /// 순위 공개 스위치 저장 실패(그 칸을 되돌린 뒤 — 안드로이드 판 10 과 같은 글).
    package static let rankSaveFailed = "순위 공개 설정을 저장하지 못했어요 — 잠시 뒤 다시 시도해 주세요"

    // 〔1.0.23 · 사람 프로필(대표 #d_8dQ72Rrka7eq "대결 신청은 빼고 시안대로")〕 — '이번 주' · '이번 주 순위' · '쉬는 중' · '연결 끊김' ·
    // '이용 정지' · '메시지 보내기' 는 위 글을 그대로 쓴다.
    package static func profileWorking(_ duration: String) -> String { "근무 중 · \(duration)째" }
    package static let profileWorkingPlain = "근무 중"
    /// 덧붙임 6 — 시작 1분 안('0분째'가 아니다).
    package static let profileWorkingJustStarted = "근무 중 · 방금 시작했어요"
    /// 덧붙임 7 · 8 — 연 그룹 현황(또는 디렉터리) 받기 실패. 안드로이드와 같은 글.
    package static let profileLoadFailed = "프로필을 불러오지 못했어요"
    package static let profileToday = "오늘"
    package static func profileRank(_ rank: Int) -> String { "\(rank)위" }
    package static func profileRankOf(_ total: Int) -> String { "\(total)명 중" }
    package static let profileSharedGroups = "같이 있는 그룹"
    package static let profileEditMine = "내 프로필 고치기"
    /// 사람 줄 · 얼굴 · 이름표에 다는 보이스오버 힌트.
    package static let profileHint = "프로필 보기"
    package static func profileTodaySpoken(_ duration: String) -> String { "오늘 근무 \(duration)" }
    package static func profileWeekSpoken(_ duration: String) -> String { "이번 주 근무 \(duration)" }
    /// 순위 타일 보이스오버 — 어느 그룹 기준인지 함께 읽는다("주말 스터디 이번 주 순위 2위, 8명 중").
    package static func profileRankSpoken(group: String?, rank: Int, total: Int) -> String {
        "\(group.map { "\($0) " } ?? "")이번 주 순위 \(rank)위, \(total)명 중"
    }

    // 〔1.0.24 · 그룹 사진 바꾸기 — 계약 group-photo-1206 §8-2-3 · §8-3-1 · §8-3-2 공통 문구(세 기기 같은 글자)〕
    package static let photoSection = "그룹 사진"
    package static let photoChange = "사진 바꾸기"
    package static let photoDone = "완료"
    package static let photoChanged = "그룹 사진을 바꿨어요"
    // 〔1.0.25 · 그룹 만들 때 사진 필수 — 대표 #d_m5z8s2VhxRtW · 인계 group-photo-required-1211 §1 · §3 · §7〕 세 기기 같은 글(안드로이드 GroupPhotoText).
    package static let createPick = "그룹 사진 고르기"
    package static let createPicked = "그룹 사진 · 눌러서 바꾸기"
    package static let createPickedSpoken = "그룹 사진, 눌러서 바꾸기"
    package static let createNeedPhoto = "그룹 사진을 올려 주세요"
    package static let createHint = "사진과 이름을 넣으면 만들 수 있어요"
    package static let bandPromptTitle = "그룹 사진을 올려 주세요"
    package static let bandPromptDetail = "그룹장·부그룹장에게만 보여요"
    package static let bandFailedTitle = "그룹 사진을 올리지 못했어요"
    package static let bandFailedDetail = "고른 사진을 다시 올릴 수 있어요"
    package static let bandHiddenTitle = "운영자가 그룹 사진을 가렸어요"
    package static let bandHiddenDetail = "새 사진을 올릴 수 있어요"
    package static let bandLockedTitle = "운영자가 그룹 사진 바꾸기를 잠갔어요"
    package static let bandUpload = "올리기"
    package static let bandRetry = "다시 올리기"
    /// 홀로 읽히는 자리(설정 '그룹 사진' 칸)의 사진 없는 표지(아잉이 그림).
    package static let noPhotoSpoken = "그룹 사진 없음"
    package static let photoUploading = "사진을 올리는 중…"
    package static let photoUnreadable = "이 사진은 쓸 수 없어요. 다른 사진을 골라 주세요"
    package static let photoForbidden = "그룹장·부그룹장만 바꿀 수 있어요"
    package static let photoLockedNote = "운영자가 그룹 사진 바꾸기를 잠갔어요"
    package static let photoHiddenNote = "운영자가 그룹 사진을 가렸어요. 새 사진을 올릴 수 있어요"
    package static let photoRateLimited = "오늘은 그룹 사진을 더 바꿀 수 없어요"
    package static let photoFailed = "올리지 못했어요. 다시 시도해 주세요"
    package static let photoCropTitle = "사진 맞추기"
    package static let photoCropHint = "끌어서 옮기고, 두 손가락으로 크기를 맞춰요"
    /// 큰 표지(그룹 화면 정보 카드)를 사진 고르기로 감쌌을 때 읽는 이름.
    package static let photoChangeSpoken = "그룹 사진 바꾸기"
    /// 자르기 화면 보이스오버 동작(핀치 대신).
    package static let photoFill = "꽉 채우기"
    package static let photoFit = "전체 보이기"
    package static let reportWhichTitle = "무엇을 신고할까요?"
    package static let reportPickName = "그룹 이름"
    package static let reportPickPhoto = "그룹 사진"
    package static let reportPhotoTitle = "그룹 사진을 신고할까요?"
    /// 신고 깃발 · 리그 줄 보이스오버 동작 — 사진 고르기가 서는 줄.
    package static let reportGroupFlag = "그룹 신고"
    /// 이름 가린 리그 · 공개 줄(사진만 신고) — 리그 메뉴 · 공개 깃발 · 공개 미리보기 단추.
    package static let reportPhotoFlag = "그룹 사진 신고"
}
