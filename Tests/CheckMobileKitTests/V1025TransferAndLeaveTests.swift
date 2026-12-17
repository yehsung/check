import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25〕 그룹장 '넘기고 나가기' — 나가기 확인 → [그룹장 넘기기] → 고르기 → 넘기기와 나가기를 한 번에(안드로이드 판 14 `transferAndLeave` · android-to-ios-1211.md).
/// 설정의 '그룹장 넘기기' 줄은 지금처럼 넘기기만 한다.
@MainActor
@Suite("1.0.25 그룹장 넘기고 나가기")
struct V1025TransferAndLeaveTests {
    final class Recorder {
        var writes: [GroupWrite] = []
        var results: [GroupWriteResult] = []
        func record(_ write: GroupWrite) -> GroupWriteResult {
            writes.append(write)
            return results.isEmpty ? .ok : results.removeFirst()
        }
    }

    private static func store(_ recorder: Recorder) -> GroupsStore {
        let store = GroupsStore()
        store.setVisible(true)
        store.apply(items: [GroupChipItem(id: "g-w", name: "주말 스터디", memberCount: 3)],
                    cards: [GroupCardState(groupID: "g-w", name: "주말 스터디", role: .owner, memberCount: 3)])
        store.applyHomes([GroupHomeState(groupID: "g-w", weeklyGoalHours: 20, members: [
            GroupMemberState(id: "me", name: "지우", role: .owner, isMe: true),
            GroupMemberState(id: "u-minjun", name: "민준", role: .deputy),
            GroupMemberState(id: "u-dana", name: "다나"),
        ])])
        store.select("g-w")
        store.writeCall = { write in await recorder.record(write) }
        return store
    }

    @Test("넘기기 → 나가기 차례로 보내고 그룹이 목록에서 빠진다")
    func transfersThenLeaves() async {
        let recorder = Recorder()
        let store = Self.store(recorder)
        #expect(await store.transferAndLeave("g-w", userID: "u-dana") == .left)
        #expect(recorder.writes == [.transferOwner(groupID: "g-w", userID: "u-dana"), .leave(groupID: "g-w")])
        #expect(store.cards["g-w"] == nil)
        #expect(store.toast == GroupsText.leftToast("주말 스터디"))
    }

    @Test("넘기기가 실패하면 나가지 않는다 · 나는 그대로 그룹장")
    func transferFailureStays() async {
        let recorder = Recorder()
        recorder.results = [.failed]
        let store = Self.store(recorder)
        #expect(await store.transferAndLeave("g-w", userID: "u-dana") == .failed)
        #expect(recorder.writes == [.transferOwner(groupID: "g-w", userID: "u-dana")])
        #expect(store.cards["g-w"]?.role == .owner)
    }

    @Test("넘긴 뒤 나가기만 실패하면 부그룹장으로 남는다(다시 나가기를 누를 수 있다)")
    func leaveFailureAfterTransfer() async {
        let recorder = Recorder()
        recorder.results = [.ok, .failed]
        let store = Self.store(recorder)
        #expect(await store.transferAndLeave("g-w", userID: "u-dana") == .transferredOnly)
        #expect(store.cards["g-w"]?.role == .deputy)
        #expect(store.home("g-w")?.members.first { $0.id == "u-dana" }?.role == .owner)
        #expect(store.toast == GroupsText.retryLater)
    }

    @Test("화면: 나가기 확인에서만 '넘기고 나가기' · 설정의 '그룹장 넘기기' 줄은 넘기기만 · 글은 안드로이드와 같다")
    func screenRouting() throws {
        let view = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupHomeViews.swift")
        let leaveConfirm = try GamesChessSpectateTests.block(of: "private func leaveConfirm(_ card: GroupCardState)", in: view)
        #expect(leaveConfirm.contains("GroupDestination.members(groupID: groupID, picksNewOwner: true, leavesAfter: true)"))
        let settingsRow = "navRow(GroupsText.transferOwner) {\n" + String(repeating: " ", count: 20)
            + "router.push(GroupDestination.members(groupID: groupID, picksNewOwner: true), on: router.selectedTab)"
        #expect(view.contains(settingsRow), "설정의 '그룹장 넘기기' 줄까지 나가기로 바뀌었다")
        #expect(view.contains("switch await groups.transferAndLeave(groupID, userID: member.id)"))
        #expect(GroupsText.transferAndLeaveTitle("다나") == "‘다나’님에게 그룹장을 넘기고 나갈까요?")
        #expect(GroupsText.transferAndLeaveButton == "넘기고 나가기")
        #expect(GroupsText.pickSuccessorThenLeave == "그룹장을 넘길 사람을 골라 주세요 · 넘긴 뒤 바로 나가요")
    }
}
