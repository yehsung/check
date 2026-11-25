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
    package static let deletedUser = "탈퇴한 사용자"
    package static let hiddenByOperator = "운영자가 가린 글이에요"
    package static let photoLabel = "사진"
    package static let composerPlaceholder = "메시지 보내기"
    package static let resend = "다시 보내기"
    /// 대화방 글 길이 상한(계약 §3-6 — 1:1 과 같다).
    package static let messageLimit = 200

    // 순위 탭(B안 ⑦ · 명세 12)
    package static let rankingsAllChip = "전체"
    /// 그룹 모드 세그먼트 첫 칸(켜는 날 전은 지금처럼 '팀 리그').
    package static let workSegment = "근무"
    package static let leagueTitle = "그룹 리그"
    package static let leagueNote = "여러 그룹에 든 사람의 근무는 그룹마다 잡혀요 · 공개 그룹(3명 이상)만 나와요"
    package static let myGroupChip = "내 그룹"
    package static let nobodyWorkingShort = "근무 중 없음"
    package static let lockedPrivate = "비공개라 리그엔 안 나가요 · 우리만 봐요"
    package static let lockedTooFew = "근무를 보이는 사람이 3명이 되면 리그에 나가요 · 우리만 봐요"
    package static let leagueEmptyThisWeek = "아직 이번 주 근무한 그룹이 없어요"
    package static let leagueEmptyPastWeek = "그 주엔 근무한 그룹이 없었어요"
    package static func personTitle(_ weekName: String) -> String { "\(weekName) 순위" }
    package static let personFooter = "이 그룹에 근무를 보이게 한 사람만 나와요"
    package static let personEmptyThisWeek = "이번 주 근무를 보인 사람이 아직 없어요"
    package static let personEmptyPastWeek = "그 주엔 근무를 보인 사람이 없었어요"
    package static let meChip = "나"
    package static func workingFor(_ text: String) -> String { "지금 \(text)째" }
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
    package static let optInSettingsHint = "나 → 설정 → 공개 설정에서도 바꿀 수 있어요"
}
