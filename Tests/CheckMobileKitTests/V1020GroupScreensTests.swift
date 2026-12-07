import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 1.0.20 — 그룹 화면(그림 ③) · 톱니 설정(보완 1) · 멤버 · 초대 시트(그림 ⑥) · 가입 요청 · 내 그룹 시트(그림 ②)의 규칙과 스토어 동작.
/// 쓰기는 `GroupsStore.writeCall`(11-28 CheckCore 그룹 서비스 자리)을 기록기로 바꿔 잰다 — 무엇을 보냈고, 실패하면 화면이 되돌아가는가.
@MainActor
@Suite struct V1020GroupScreensTests {
    @MainActor
    final class Recorder {
        var writes: [GroupWrite] = []
        var result: GroupWriteResult = .ok
        func record(_ write: GroupWrite) -> GroupWriteResult {
            writes.append(write)
            return result
        }
    }

    private static let now = MobileClock.demoInstant

    private static func owner(_ id: String = "g-w", members: Int = 6, isPublic: Bool = true) -> GroupCardState {
        GroupCardState(groupID: id, name: "주말 스터디", role: .owner, isPublic: isPublic, memberCount: members, chatUnread: 3, pendingRequests: 2)
    }

    private static func home(_ id: String = "g-w") -> GroupHomeState {
        GroupHomeState(groupID: id, weeklyGoalHours: 20, joinNeedsApproval: true,
                       invite: GroupInviteState(code: "K7Q2M9XA", link: "https://aing-check.vercel.app/g/K7Q2M9XA"),
                       requests: [
                           GroupJoinRequestState(id: "r-1", userID: "u-yuna", name: "유나", requestedAt: now),
                           GroupJoinRequestState(id: "r-2", userID: "u-taeo", name: "태오", requestedAt: now),
                       ],
                       members: [
                           GroupMemberState(id: "me", name: "지우", role: .owner, isMe: true),
                           GroupMemberState(id: "u-minjun", name: "민준", role: .deputy),
                           GroupMemberState(id: "u-dana", name: "다나"),
                           GroupMemberState(id: "u-out", name: "정지", isSuspended: true),
                       ])
    }

    /// 그룹 둘(소마 · 주말 스터디 — 내가 그룹장) + 화면 상태 + 기록기.
    private static func store(_ recorder: Recorder? = nil) -> GroupsStore {
        let store = GroupsStore()
        store.setVisible(true)
        store.apply(items: [GroupChipItem(id: "g-soma", name: "소마 15기", memberCount: 79, chatUnread: 5),
                            GroupChipItem(id: "g-w", name: "주말 스터디", memberCount: 6, chatUnread: 3, pendingRequests: 2)],
                    cards: [GroupCardState(groupID: "g-soma", name: "소마 15기", adminManaged: true, memberCount: 79, chatUnread: 5),
                            owner()])
        store.applyHomes([home(), GroupHomeState(groupID: "g-soma", memberLimit: nil)])
        store.applyChat(rows: [GroupChatRowState(id: "g-w", name: "주말 스터디", memberCount: 6, unread: 3)])
        store.select("g-w")
        if let recorder { store.writeCall = { write in await recorder.record(write) } }
        return store
    }

    // MARK: 규칙

    @Test("정보 줄: '6 / 50명 · 부그룹장 민준' · 부그룹장이 여럿이면 '외 n' · 상한을 모르면 인원만")
    func infoLine() {
        var home = Self.home()
        #expect(GroupsRules.infoLine(Self.owner(), home) == "6 / 50명 · 부그룹장 민준")
        home.members.append(GroupMemberState(id: "u-x", name: "하린", role: .deputy))
        #expect(GroupsRules.infoLine(Self.owner(), home) == "6 / 50명 · 부그룹장 민준 외 1")
        home.members.removeAll { $0.role == .deputy }
        home.memberLimit = nil
        #expect(GroupsRules.infoLine(Self.owner(), home) == "6명")
    }

    @Test("목표 %: 평균 ÷ (목표 시간) 반올림 · 목표나 평균을 모르면 nil")
    func goalPercent() {
        #expect(GroupsRules.goalPercent(averageSeconds: 15 * 3600 + 40 * 60, goalHours: 20) == 78)
        #expect(GroupsRules.goalPercent(averageSeconds: 25 * 3600, goalHours: 20) == 125, "넘으면 넘는 대로")
        #expect(GroupsRules.goalPercent(averageSeconds: nil, goalHours: 20) == nil)
        #expect(GroupsRules.goalPercent(averageSeconds: 3600, goalHours: nil) == nil)
        #expect(GroupsRules.goalPercent(averageSeconds: 3600, goalHours: 0) == nil)
    }

    @Test("초대 코드 아래 줄: '7일 뒤 만료 · 20번 중 3번 씀' · '만료 없음 · 횟수 제한 없음' · 오늘 끝나면 '오늘 만료' · 지났으면 '만료됨'")
    func inviteUsage() {
        let week = GroupInviteState(code: "C", link: "L", expiresAt: Self.now.addingTimeInterval(7 * 86_400), maxUses: 20, usedCount: 3)
        #expect(GroupsRules.inviteUsageLine(week, now: Self.now) == "7일 뒤 만료 · 20번 중 3번 씀")
        #expect(GroupsRules.inviteUsageLine(GroupInviteState(code: "C", link: "L"), now: Self.now) == "만료 없음 · 횟수 제한 없음")
        let today = GroupInviteState(code: "C", link: "L", expiresAt: Self.now.addingTimeInterval(3600), maxUses: nil)
        #expect(GroupsRules.inviteUsageLine(today, now: Self.now) == "오늘 만료 · 횟수 제한 없음")
        let past = GroupInviteState(code: "C", link: "L", expiresAt: Self.now.addingTimeInterval(-60), maxUses: 20, usedCount: 20)
        #expect(GroupsRules.inviteUsageLine(past, now: Self.now) == "만료됨 · 20번 중 20번 씀", "지난 코드를 '오늘 만료'로 보였다")
    }

    @Test("나가기 갈래 넷: 그룹원 · 다른 사람이 있는 그룹장(넘긴 뒤에) · 혼자 남은 그룹장(해산) · 운영자 관리")
    func leaveBranches() {
        var member = Self.owner()
        member.role = .member
        #expect(GroupsRules.leaveConfirm(member) == .member)
        member.role = .deputy
        #expect(GroupsRules.leaveConfirm(member) == .member)
        #expect(GroupsRules.leaveConfirm(Self.owner(members: 6)) == .ownerMustTransfer)
        #expect(GroupsRules.leaveConfirm(Self.owner(members: 1)) == .ownerAlone)
        let soma = GroupCardState(groupID: "s", name: "소마 15기", role: .owner, adminManaged: true, memberCount: 79)
        #expect(GroupsRules.leaveConfirm(soma) == .adminManaged, "운영자 관리 그룹은 역할과 상관없이 소마 문구")
    }

    @Test("멤버 ⋯ 관리 메뉴: 그룹장은 지정/해제 · 넘기기 · 내보내기, 부그룹장은 그룹원만 내보내기, 그룹원 · 나 · 그룹장 줄 · 운영자 관리는 없음")
    func memberActions() {
        let ownerCard = Self.owner()
        let deputy = GroupMemberState(id: "d", name: "민준", role: .deputy)
        let plain = GroupMemberState(id: "p", name: "다나")
        let suspended = GroupMemberState(id: "s", name: "정지", isSuspended: true)
        let me = GroupMemberState(id: "me", name: "지우", role: .owner, isMe: true)
        #expect(GroupsRules.memberActions(viewer: ownerCard, target: deputy) == [.removeDeputy, .transferOwner, .kick])
        #expect(GroupsRules.memberActions(viewer: ownerCard, target: plain) == [.makeDeputy, .transferOwner, .kick])
        #expect(GroupsRules.memberActions(viewer: ownerCard, target: suspended) == [.kick], "정지된 사람에게 역할을 주거나 넘기지 않는다")
        #expect(GroupsRules.memberActions(viewer: ownerCard, target: me).isEmpty)

        var deputyCard = ownerCard
        deputyCard.role = .deputy
        #expect(GroupsRules.memberActions(viewer: deputyCard, target: plain) == [.kick])
        #expect(GroupsRules.memberActions(viewer: deputyCard, target: deputy).isEmpty, "부그룹장은 부그룹장을 내보내지 못한다(계약 l.414)")
        #expect(GroupsRules.memberActions(viewer: deputyCard, target: GroupMemberState(id: "o", name: "그룹장", role: .owner)).isEmpty)

        var memberCard = ownerCard
        memberCard.role = .member
        #expect(GroupsRules.memberActions(viewer: memberCard, target: plain).isEmpty)
        let soma = GroupCardState(groupID: "s", name: "소마", role: .owner, adminManaged: true, memberCount: 79)
        #expect(GroupsRules.memberActions(viewer: soma, target: plain).isEmpty)
    }

    @Test("멤버 줄 순서: 그룹장 → 부그룹장 → 나 → 나머지 이름순")
    func memberOrder() {
        let sorted = GroupsRules.sortedMembers([
            GroupMemberState(id: "1", name: "하린"), GroupMemberState(id: "2", name: "다나"),
            GroupMemberState(id: "3", name: "지우", isMe: true), GroupMemberState(id: "4", name: "민준", role: .deputy),
            GroupMemberState(id: "5", name: "유나", role: .owner),
        ])
        #expect(sorted.map(\.name) == ["유나", "민준", "지우", "다나", "하린"])
    }

    @Test("초대 입구: 운영자 관리 그룹은 없음 · 화면 상태가 오면 서버가 invite 를 준 사람만 · 오기 전엔 그룹장·부그룹장만")
    func inviteEntrance() {
        var card = Self.owner()
        var home = Self.home()
        #expect(GroupsRules.showsInvite(card, home))
        home.invite = nil
        #expect(!GroupsRules.showsInvite(card, home), "invite 가 null 이면 입구가 없다(명세 8-1)")
        #expect(GroupsRules.showsInvite(card, nil))
        card.role = .member
        #expect(!GroupsRules.showsInvite(card, nil))
        card.adminManaged = true
        card.role = .owner
        #expect(!GroupsRules.showsInvite(card, Self.home()))
    }

    @Test("내 그룹 시트 줄 · 칩 · 더하기 상한 · 만들기 부제")
    func myGroupsRows() {
        var card = Self.owner()
        card.workingNames = ["다나", "민준"]
        #expect(GroupsRules.myGroupLine(card) == "6명 · 공개 · ● 2명 근무 중")
        card.workingNames = []
        card.isPublic = false
        #expect(GroupsRules.myGroupLine(card) == "6명 · 비공개", "근무 중이 없으면 그 칸은 뺀다")
        #expect(GroupsRules.myGroupChip(card) == "그룹장")
        card.role = .member
        #expect(GroupsRules.myGroupChip(card) == nil)
        card.adminManaged = true
        #expect(GroupsRules.myGroupChip(card) == "운영자 관리")
        #expect(GroupsRules.canAddGroup(count: 4, max: 5))
        #expect(!GroupsRules.canAddGroup(count: 5, max: 5))
        #expect(GroupsRules.createSubtitle(.allowed) == "하루 3개까지 만들 수 있어요")
        #expect(GroupsRules.createSubtitle(.needsSocialAccount) == "구글·애플로 가입한 계정만 그룹을 만들 수 있어요")
        #expect(GroupsRules.createSubtitle(.suspended) == "이용이 정지된 계정이에요")
    }

    @Test("이름 칸 1~20자(앞뒤 공백 걷음) · 코드 칸 공백 걷고 대문자 · 해산 제목 조사")
    func inputs() {
        #expect(GroupsRules.validGroupName("  주말 스터디 ") == "주말 스터디")
        #expect(GroupsRules.validGroupName("   ") == nil)
        #expect(GroupsRules.validGroupName(String(repeating: "가", count: 20)) != nil)
        #expect(GroupsRules.validGroupName(String(repeating: "가", count: 21)) == nil)
        #expect(GroupsRules.normalizedCode(" k7q2 m9xa ") == "K7Q2M9XA")
        #expect(GroupsRules.normalizedCode("  ") == nil)
        #expect(GroupsText.disbandTitle("주말 스터디") == "주말 스터디를 해산할까요?")
        #expect(GroupsText.disbandTitle("독서실") == "독서실을 해산할까요?")
    }

    @Test("들어가기 · 요청 처리 문구(명세 9-2 · 9-3)")
    func outcomeTexts() {
        #expect(GroupsRules.joinText(.joined(groupID: "g", name: "주말 스터디"), teamsMax: 5) == "주말 스터디에 들어왔어요")
        #expect(GroupsRules.joinText(.requested(requestID: "r"), teamsMax: 5) == "가입 요청을 보냈어요 · 결과는 알림으로 알려 드려요")
        #expect(GroupsRules.joinText(.limitTeams, teamsMax: 5) == "그룹은 5개까지 들 수 있어요 · 하나를 나가면 들어갈 수 있어요")
        #expect(GroupsRules.joinText(.expired, teamsMax: 5) == "만료된 코드예요 · 그룹장에게 새 코드를 받아 주세요")
        #expect(GroupsRules.decisionError(.ok) == nil)
        #expect(GroupsRules.decisionError(.full) == "인원이 다 차서 승인할 수 없어요")
        #expect(GroupsRules.decisionError(.limitTeams) == "이 사람은 이미 그룹 5개에 들어 있어요")
        #expect(GroupsRules.decisionError(.notFound) == "이미 처리된 요청이에요")
    }

    @Test("나 탭: 프로필 소속 줄은 고른 그룹(+ '외 n') · 0개면 '그룹 없음' · '내 그룹' 줄은 이름들과 'n/5' · 0개면 '그룹에 들어 보세요'")
    func meTabLines() {
        let items = [GroupChipItem(id: "a", name: "소마 15기"), GroupChipItem(id: "b", name: "주말 스터디")]
        #expect(GroupsRules.meProfileLine(items: items, selectedID: "b") == "주말 스터디 외 1")
        #expect(GroupsRules.meProfileLine(items: Array(items.prefix(1)), selectedID: "a") == "소마 15기")
        #expect(GroupsRules.meProfileLine(items: items, selectedID: "gone") == "소마 15기 외 1", "고른 그룹이 없으면 첫 그룹")
        #expect(GroupsRules.meProfileLine(items: [], selectedID: nil) == "그룹 없음")
        #expect(GroupsRules.meRowDetail(items: items, max: 5) == "소마 15기 · 주말 스터디  2/5")
        #expect(GroupsRules.meRowDetail(items: [], max: 5) == "그룹에 들어 보세요")
    }

    // MARK: 스토어

    @Test("스위치: 먼저 바꿔 보이고 서버에 보낸다 · 실패하면 원래대로 + '저장하지 못했어요' · 그룹장 아닌 사람은 그룹 설정을 못 바꾼다")
    func switchSaveAndRevert() async {
        let recorder = Recorder()
        let store = Self.store(recorder)
        #expect(await store.setSwitch("g-w", .showWork, false))
        #expect(store.home("g-w")?.prefs.showWork == false)
        #expect(recorder.writes == [.setSwitch(groupID: "g-w", .showWork, false)])

        recorder.result = .failed
        #expect(!(await store.setSwitch("g-w", .celebrate, false)))
        #expect(store.home("g-w")?.prefs.celebrate == true, "실패했는데 스위치가 꺼진 채로 남았다")
        #expect(store.toast == GroupsText.saveFailed)

        recorder.result = .ok
        recorder.writes = []
        #expect(!(await store.setSwitch("g-soma", .joinNeedsApproval, true)), "운영자 관리 그룹의 그룹 설정을 바꿨다")
        #expect(recorder.writes.isEmpty)
        #expect(await store.setSwitch("g-w", .inviteByMembers, true))
        #expect(store.home("g-w")?.inviteByMembers == true)
    }

    @Test("알림 타일: '이 그룹 알림 끄기'를 뒤집고 안내 · 끈 그룹의 대화방은 배지 합계에서 빠진다")
    func notifyTileAndBadge() async {
        let store = Self.store()
        #expect(store.chatBadge == 8)
        await store.toggleNotify("g-w")
        #expect(store.home("g-w")?.prefs.notifyMuted == true)
        #expect(store.toast == GroupsText.notifyMutedToast)
        #expect(store.chatBadge == 5, "알림을 끈 그룹(3)이 배지에 남았다")
        #expect(store.chatUnreadAll == 8, "부제는 알림 끈 방도 센다")
        await store.toggleNotify("g-w")
        #expect(store.toast == GroupsText.notifyUnmutedToast)
        #expect(store.chatBadge == 8)
    }

    @Test("가입 요청 승인: 줄이 사라지고 요청 수 · 인원이 맞춰지며 '유나님이 들어왔어요' · 거절은 조용히 · 인원 참은 줄을 남기고 안내 · 이미 처리됨은 줄을 지운다")
    func decideRequests() async {
        let recorder = Recorder()
        let store = Self.store(recorder)
        await store.decideRequest("g-w", requestID: "r-1", approve: true)
        #expect(recorder.writes == [.decideRequest(groupID: "g-w", requestID: "r-1", approve: true)])
        #expect(store.home("g-w")?.requests.map(\.id) == ["r-2"])
        #expect(store.cards["g-w"]?.pendingRequests == 1)
        #expect(store.items.first { $0.id == "g-w" }?.pendingRequests == 1, "칩 · 카드의 요청 수가 갈렸다")
        #expect(store.cards["g-w"]?.memberCount == 7)
        #expect(store.chatRow("g-w")?.memberCount == 7)
        #expect(store.toast == "유나님이 들어왔어요")

        recorder.result = .decision(.full)
        store.toast = nil
        await store.decideRequest("g-w", requestID: "r-2", approve: true)
        #expect(store.home("g-w")?.requests.map(\.id) == ["r-2"], "승인하지 못했는데 줄을 지웠다")
        #expect(store.toast == GroupsText.requestFull)

        recorder.result = .decision(.notFound)
        await store.decideRequest("g-w", requestID: "r-2", approve: true)
        #expect(store.home("g-w")?.requests.isEmpty == true)
        #expect(store.toast == GroupsText.requestNotFound)
        #expect(store.cards["g-w"]?.pendingRequests == 0)

        let quiet = Self.store(Recorder())
        await quiet.decideRequest("g-w", requestID: "r-2", approve: false)
        #expect(quiet.home("g-w")?.requests.map(\.id) == ["r-1"])
        #expect(quiet.toast == nil, "거절은 안내 없이 처리한다")
        #expect(quiet.cards["g-w"]?.memberCount == 6)
    }

    @Test("요청 취소 · 코드 바꾸기(관리자만, 서버가 준 새 코드로) · 실패면 그대로")
    func cancelAndRotate() async {
        let recorder = Recorder()
        let store = Self.store(recorder)
        store.applyOutgoing([GroupOutgoingRequestState(id: "o-1", groupID: "g-x", name: "모각코", createdAt: Self.now)])
        recorder.result = .failed
        await store.cancelOutgoing("o-1")
        #expect(store.outgoingRequests.count == 1)
        recorder.result = .ok
        await store.cancelOutgoing("o-1")
        #expect(store.outgoingRequests.isEmpty)
        #expect(store.toast == GroupsText.requestCancelled)

        let fresh = GroupInviteState(code: "NEWCODE1", link: "https://aing-check.vercel.app/g/NEWCODE1", maxUses: 5)
        recorder.result = .invite(fresh)
        recorder.writes = []
        #expect(await store.rotateCode("g-w", expiresInDays: nil, maxUses: 5, now: Self.now))
        #expect(recorder.writes == [.rotateCode(groupID: "g-w", expiresInDays: nil, maxUses: 5)])
        #expect(store.home("g-w")?.invite == fresh)
        #expect(store.toast == GroupsText.rotatedToast)
        recorder.writes = []
        #expect(!(await store.rotateCode("g-soma", expiresInDays: 7, maxUses: nil, now: Self.now)), "운영자 관리 그룹 코드를 바꿨다")
        #expect(recorder.writes.isEmpty)
    }

    @Test("나가기: 칩 · 카드 · 화면 상태 · 대화방 · 사람별 순위에서 모두 빠지고 고른 그룹은 남은 첫 줄 · '…에서 나왔어요' · 실패면 그대로")
    func leaveRemovesEverywhere() async {
        let recorder = Recorder()
        let store = Self.store(recorder)
        store.applyRankings(people: [(groupID: "g-w", weeksAgo: 0, rows: [GroupPersonRankRowState(id: "me", name: "지우", seconds: 60)])])
        recorder.result = .failed
        #expect(!(await store.leave("g-w")))
        #expect(store.cards["g-w"] != nil)
        recorder.result = .ok
        #expect(await store.leave("g-w"))
        #expect(store.items.map(\.id) == ["g-soma"])
        #expect(store.cards["g-w"] == nil && store.home("g-w") == nil && store.chatRow("g-w") == nil)
        #expect(store.personRows("g-w", weeksAgo: 0).isEmpty, "나간 그룹의 순위가 남았다")
        #expect(store.selectedID == "g-soma")
        #expect(store.toast == "주말 스터디에서 나왔어요")
        #expect(store.chatBadge == 5)
    }

    @Test("멤버 동작: 넘기면 그 사람이 그룹장 · 나는 부그룹장 · 내보내면 인원이 준다 · 메뉴에 없는 동작은 보내지 않는다")
    func memberWrites() async {
        let recorder = Recorder()
        let store = Self.store(recorder)
        #expect(await store.memberAction("g-w", userID: "u-dana", .makeDeputy))
        #expect(store.home("g-w")?.members.first { $0.id == "u-dana" }?.role == .deputy)
        #expect(await store.memberAction("g-w", userID: "u-out", .kick))
        #expect(store.cards["g-w"]?.memberCount == 5)
        recorder.writes = []
        #expect(!(await store.memberAction("g-w", userID: "me", .kick)), "나를 내보냈다")
        #expect(recorder.writes.isEmpty)
        #expect(await store.memberAction("g-w", userID: "u-minjun", .transferOwner))
        #expect(recorder.writes == [.transferOwner(groupID: "g-w", userID: "u-minjun")])
        #expect(store.home("g-w")?.members.first { $0.id == "u-minjun" }?.role == .owner)
        #expect(store.home("g-w")?.members.first(where: \.isMe)?.role == .deputy)
        #expect(store.cards["g-w"]?.role == .deputy)
        recorder.writes = []
        #expect(!(await store.memberAction("g-w", userID: "u-dana", .transferOwner)), "부그룹장이 된 뒤에도 넘기기를 보냈다")
        #expect(recorder.writes.isEmpty)
    }

    @Test("이름 바꾸기: 1~20자가 아니면 보내지 않고 안내 · 바뀌면 칩 · 카드 · 대화방 줄이 함께 바뀐다 · 목표 · 공개 전환")
    func renameGoalVisibility() async {
        let recorder = Recorder()
        let store = Self.store(recorder)
        #expect(!(await store.rename("g-w", to: "   ")))
        #expect(recorder.writes.isEmpty)
        #expect(store.toast == GroupsText.nameInvalid)
        #expect(await store.rename("g-w", to: " 토요 스터디 "))
        #expect(recorder.writes == [.rename(groupID: "g-w", name: "토요 스터디")])
        #expect(store.cards["g-w"]?.name == "토요 스터디")
        #expect(store.items.first { $0.id == "g-w" }?.name == "토요 스터디")
        #expect(store.chatRow("g-w")?.name == "토요 스터디")
        #expect(await store.setGoal("g-w", hours: 25))
        #expect(store.home("g-w")?.weeklyGoalHours == 25)
        #expect(await store.setVisibility("g-w", isPublic: false))
        #expect(store.cards["g-w"]?.isPublic == false)
        recorder.writes = []
        #expect(!(await store.setVisibility("g-w", isPublic: false)), "이미 비공개인데 또 보냈다")
        #expect(recorder.writes.isEmpty)
    }

    @Test("코드로 들어가기: 다듬은 코드를 보낸다 · 들어오면 그 그룹을 고르고(목록에 없으면 다음 목록이) id 를 돌려준다 · 빈 칸은 보내지 않는다")
    func joinByCode() async {
        let recorder = Recorder()
        let store = Self.store(recorder)
        #expect(await store.join(code: "  ") == nil)
        #expect(recorder.writes.isEmpty)
        recorder.result = .join(.joined(groupID: "g-new", name: "새벽 커피단"))
        #expect(await store.join(code: " k7q2 m9xa") == "g-new")
        #expect(recorder.writes == [.join(code: "K7Q2M9XA")])
        #expect(store.toast == "새벽 커피단에 들어왔어요")
        store.apply(items: store.items + [GroupChipItem(id: "g-new", name: "새벽 커피단", memberCount: 12)], cards: Array(store.cards.values))
        #expect(store.selectedID == "g-new", "들어온 그룹이 목록에 들어오면 골라야 한다")
        recorder.result = .join(.expired)
        #expect(await store.join(code: "OLD") == nil)
        #expect(store.toast == GroupsText.joinExpired)
    }

    @Test("들지 않은 그룹의 화면 상태는 버린다 · 그룹 화면 순위는 순위 탭 주 넘기기와 상관없이 이번 주 · 로그아웃이 모두 지운다")
    func applyAndReset() {
        let store = Self.store()
        store.applyHomes([GroupHomeState(groupID: "g-stranger")])
        #expect(store.home("g-stranger") == nil)
        store.applyRankings(people: [(groupID: "g-w", weeksAgo: 0, rows: [GroupPersonRankRowState(id: "a", name: "가", seconds: 10)]),
                                     (groupID: "g-w", weeksAgo: 1, rows: [])])
        store.stepPersonWeek(by: -1)
        #expect(store.personRows("g-w").isEmpty)
        #expect(store.personRows("g-w", weeksAgo: 0).count == 1)
        store.applyOutgoing([GroupOutgoingRequestState(id: "o", groupID: "x", name: "x", createdAt: Self.now)])
        store.applyLimits(teamsMax: 3, createAbility: .needsSocialAccount)
        store.toast = "안내"
        store.reset()
        #expect(store.homes.isEmpty && store.outgoingRequests.isEmpty && store.toast == nil)
        #expect(store.teamsMax == 5 && store.createAbility == .allowed)
    }
}
