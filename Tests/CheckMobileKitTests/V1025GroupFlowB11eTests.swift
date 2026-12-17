import Foundation
import Testing
@testable import CheckMobileKit

/// 〔B11e · 두 폰 합의 12-11 — handoff/B11e-group-flow-proposal-android-1211.md '아이폰 답'〕 내 그룹 · 찾기 · 만들기 흐름 하나.
@MainActor
@Suite("B11e 그룹 흐름 — 배지 하나 · 고른 줄 체크 · [요청] · 목표 1~168")
struct V1025GroupFlowB11eTests {
    @Test("배지: 안 읽은 대화 먼저(방 알림 끔이면 흐림) · 없으면 관리하는 사람에게만 받은 요청 수 · 둘 다 없으면 없음")
    func badge() {
        let owner = GroupCardState(groupID: "g", name: "주말", role: .owner, memberCount: 3, pendingRequests: 2)
        let member = GroupCardState(groupID: "g", name: "주말", role: .member, memberCount: 3, pendingRequests: 2)
        let admin = GroupCardState(groupID: "g", name: "주말", role: .owner, adminManaged: true, memberCount: 3, pendingRequests: 2)
        let unread = GroupChipItem(id: "g", name: "주말", chatUnread: 4, pendingRequests: 2, chatMuted: true)
        let quiet = GroupChipItem(id: "g", name: "주말", chatUnread: 0, pendingRequests: 2)

        #expect(GroupsRules.myGroupBadge(unread, card: owner).map { [$0.count, $0.muted ? 1 : 0] } == [4, 1])
        #expect(GroupsRules.myGroupBadge(quiet, card: owner).map { [$0.count, $0.muted ? 1 : 0] } == [2, 0])
        #expect(GroupsRules.myGroupBadge(quiet, card: member) == nil, "그룹원에게 가입 요청 수가 보인다")
        #expect(GroupsRules.myGroupBadge(quiet, card: admin) == nil, "운영자 관리 그룹에 가입 요청 수가 보인다")
        #expect(GroupsRules.myGroupBadge(quiet, card: nil) == nil)
    }

    @Test("목표 범위 = 서버 · 맥 · 지금 탭과 같은 1~168")
    func goalRange() {
        #expect(GroupsRules.goalHoursRange == 1...168)
        #expect(GroupsRules.goalHoursRange == NowStore.goalRange)
    }

    @Test("화면: 고른 줄 체크 accent · 나머지 › · 배지 CountBadge · 승인제 [요청] · 두 시트 목표 범위 공용")
    func views() throws {
        let sheets = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupSheetViews.swift")
        let row = try GamesChessSpectateTests.block(of: "private func groupRow(_ item: GroupChipItem, isLast: Bool) -> some View", in: sheets)
        #expect(row.contains("let isSelected = groups.selectedID == item.id") && row.contains("Image(systemName: \"checkmark\")")
                && row.contains("foregroundStyle(MobileTheme.accent)") && row.contains("CountBadge(badge.count, muted: badge.muted)")
                && row.contains(".accessibilityAddTraits(isSelected ? .isSelected : [])"))
        #expect(!sheets.contains("in: 1...80") && sheets.contains("in: GroupsRules.goalHoursRange"))
        let discover = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupDiscoverViews.swift")
        #expect(discover.contains("Button(row.needsApproval ? GroupsText.requestShort : GroupsText.enter, action: onJoin)"))
        #expect(!discover.contains("in: 1...80") && discover.contains("in: GroupsRules.goalHoursRange"))
        #expect(GroupsText.requestShort == "요청")
    }
}
