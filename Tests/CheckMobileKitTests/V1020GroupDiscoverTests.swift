import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 1.0.20 — 새 그룹 만들기(명세 6) · 공개 그룹 찾기 · 들어가기 · 미리보기(7 · 10) · 신고(7-3).
/// 읽기 · 쓰기는 `GroupsStore.readCall` · `writeCall`(11-28 CheckCore 그룹 서비스 자리)을 기록기로 바꿔 잰다.
@MainActor
@Suite struct V1020GroupDiscoverTests {
    @MainActor
    final class Server {
        var reads: [GroupRead] = []
        var writes: [GroupWrite] = []
        var pages: [String?: GroupPublicPage] = [:]
        var preview: GroupPreviewOutcome = .notFound
        var write: GroupWriteResult = .ok
        /// 이 검색어의 답은 다음 답이 온 뒤에야 돌려준다(늦게 온 답 시험).
        var slowQuery: String?
        var release: CheckedContinuation<Void, Never>?

        func read(_ read: GroupRead) async -> GroupReadResult {
            reads.append(read)
            switch read {
            case .publicList(let query, let cursor):
                if query == slowQuery { await withCheckedContinuation { release = $0 } }
                return pages[cursor].map { .publicPage($0) } ?? .failed
            case .preview:
                return .preview(preview)
            case .chatPage, .chatItems, .reactionPeople:
                return .failed
            }
        }

        func write(_ write: GroupWrite) -> GroupWriteResult {
            writes.append(write)
            return self.write
        }
    }

    private static let now = MobileClock.demoInstant
    private static let dawn = GroupPublicRowState(id: "g-dawn", name: "새벽 커피단", memberCount: 12, weeklyGoalHours: 25)
    private static let algo = GroupPublicRowState(id: "g-algo", name: "알고리즘 모각코", memberCount: 31, needsApproval: true)
    private static let mine = GroupPublicRowState(id: "g-w", name: "주말 스터디", memberCount: 6)

    private static func store(_ server: Server) -> GroupsStore {
        let store = GroupsStore()
        store.setVisible(true)
        store.apply(items: [GroupChipItem(id: "g-w", name: "주말 스터디", memberCount: 6)],
                    cards: [GroupCardState(groupID: "g-w", name: "주말 스터디", role: .owner, memberCount: 6)])
        store.readCall = { read in await server.read(read) }
        store.writeCall = { write in await server.write(write) }
        store.canReport = true
        return store
    }

    @Test("규칙: 만들기 실패 문구 · 링크 미리보기 오류 문구 · 공개 목록 빈 글 · 만든 그룹 조사")
    func texts() {
        #expect(GroupsRules.createText(.limitDaily, teamsMax: 5) == "그룹은 하루 3개까지 만들 수 있어요 · 내일 다시 만들어 주세요")
        #expect(GroupsRules.createText(.limitTeams, teamsMax: 5) == "그룹은 5개까지 들 수 있어요 · 하나를 나가면 만들 수 있어요")
        #expect(GroupsRules.createText(.limitCreated, teamsMax: 5) == "내가 만든 그룹은 5개까지 둘 수 있어요")
        #expect(GroupsRules.createText(.notAllowed, teamsMax: 5) == nil, "만들 수 없는 계정은 문구가 아니라 이유 카드")
        #expect(GroupsRules.previewErrorText(.notFound) == "없는 초대 코드예요")
        #expect(GroupsRules.previewErrorText(.usedUp) == "쓸 수 있는 횟수가 다 된 코드예요")
        #expect(GroupsRules.previewErrorText(.found(Self.dawn)) == nil)
        #expect(GroupsRules.publicEmptyText(query: "") == "아직 공개 그룹이 없어요")
        #expect(GroupsRules.publicEmptyText(query: "커피") == "찾는 그룹이 없어요 · 초대 코드로 들어가거나 새로 만들어 보세요")
        #expect(GroupsText.createdToast("주말 스터디") == "주말 스터디를 만들었어요")
        #expect(GroupsText.createdToast("독서실") == "독서실을 만들었어요")
        #expect(GroupsText.publicLine(memberCount: 12, goalHours: 25) == "12명 · 1인당 주 25시간")
        #expect(GroupsText.publicLine(memberCount: 12, goalHours: nil) == "12명")
    }

    @Test("공개 목록: 내 그룹 · 보낸 요청을 덧입힌다 · 다음 쪽은 이어 붙이고 겹친 줄은 버린다 · 끝이면 더 부르지 않는다 · 실패 표시")
    func publicList() async {
        let server = Server()
        server.pages = [nil: GroupPublicPage(rows: [Self.dawn, Self.mine], next: "p2"),
                        "p2": GroupPublicPage(rows: [Self.dawn, Self.algo], next: nil)]
        let store = Self.store(server)
        store.applyOutgoing([GroupOutgoingRequestState(id: "r-algo", groupID: "g-algo", name: "알고리즘 모각코", createdAt: Self.now)])
        await store.loadPublic(query: "  ")
        #expect(store.publicQuery == "")
        #expect(store.publicRows.map(\.id) == ["g-dawn", "g-w"])
        #expect(store.publicRows.first { $0.id == "g-w" }?.isMember == true, "든 그룹에 '내 그룹' 표시가 없다")
        await store.loadMorePublic()
        #expect(store.publicRows.map(\.id) == ["g-dawn", "g-w", "g-algo"], "다음 쪽의 겹친 줄을 두 번 넣었다")
        #expect(store.publicRows.last?.pendingRequestID == "r-algo")
        #expect(store.publicNext == nil)
        server.reads = []
        await store.loadMorePublic()
        #expect(server.reads.isEmpty, "끝인데 또 불렀다")
        #expect(store.publicLoaded && !store.publicFailed)

        server.pages = [:]
        await store.loadPublic(query: "없음")
        #expect(store.publicFailed && store.publicRows.isEmpty)
    }

    @Test("검색어가 바뀐 뒤 늦게 온 앞 검색어의 답은 버린다")
    func staleSearchDropped() async {
        let server = Server()
        server.pages = [nil: GroupPublicPage(rows: [Self.dawn])]
        server.slowQuery = "새"
        let store = Self.store(server)
        let slow = Task { await store.loadPublic(query: "새") }
        while server.release == nil { await Task.yield() }
        server.pages = [nil: GroupPublicPage(rows: [Self.algo])]
        await store.loadPublic(query: "알고")
        server.release?.resume()
        await slow.value
        #expect(store.publicQuery == "알고")
        #expect(store.publicRows.map(\.id) == ["g-algo"], "늦게 온 '새' 답이 '알고' 결과를 덮었다")
    }

    @Test("공개 그룹 들어가기: 열린 그룹은 들어오고 그 id · 승인제는 '승인 기다리는 중' + 보낸 요청 줄 · 취소하면 둘 다 지운다 · 5개가 차면 보내지 않는다")
    func joinPublic() async {
        let server = Server()
        server.pages = [nil: GroupPublicPage(rows: [Self.dawn, Self.algo])]
        let store = Self.store(server)
        await store.loadPublic(query: "")

        server.write = .join(.joined(groupID: "g-dawn", name: "새벽 커피단"))
        #expect(await store.joinPublic(Self.dawn, now: Self.now) == "g-dawn")
        #expect(server.writes.last == .joinPublic(groupID: "g-dawn"))
        #expect(store.publicRows.first?.isMember == true)
        #expect(store.toast == "새벽 커피단에 들어왔어요")

        server.write = .join(.requested(requestID: "r-9"))
        #expect(await store.joinPublic(Self.algo, now: Self.now) == nil)
        #expect(store.publicRows.last?.pendingRequestID == "r-9")
        #expect(store.outgoingRequests.map(\.id) == ["r-9"])
        #expect(store.toast == GroupsText.requestSent)

        server.write = .ok
        await store.cancelRequest(toGroup: "g-algo")
        #expect(server.writes.last == .cancelRequest(requestID: "r-9"))
        #expect(store.outgoingRequests.isEmpty)
        #expect(store.publicRows.last?.pendingRequestID == nil, "취소했는데 목록 줄이 아직 '승인 기다리는 중'")

        store.applyLimits(teamsMax: 1)
        server.writes = []
        #expect(await store.joinPublic(Self.algo, now: Self.now) == nil)
        #expect(server.writes.isEmpty, "5개(여기선 1개)가 찼는데 보냈다")
        #expect(store.toast == "그룹은 1개까지 들 수 있어요 · 하나를 나가면 들어갈 수 있어요")
    }

    @Test("링크 미리보기: 다듬은 코드로 묻는다 · 이미 든 그룹은 '이미 든 그룹' · 보낸 요청을 덧입힌다 · 읽기 함수가 없으면 실패(입구 숨김)")
    func linkPreview() async {
        let server = Server()
        let store = Self.store(server)
        server.preview = .found(Self.mine)
        #expect(await store.preview(code: " k7q2 m9xa ") == .alreadyMember(groupID: "g-w"))
        #expect(server.reads == [.preview(code: "K7Q2M9XA")])
        store.applyOutgoing([GroupOutgoingRequestState(id: "r-a", groupID: "g-algo", name: "알고리즘 모각코", createdAt: Self.now)])
        server.preview = .found(Self.algo)
        guard case .found(let row) = await store.preview(code: "ALGO") else { Issue.record("찾은 그룹이어야 한다"); return }
        #expect(row.pendingRequestID == "r-a")
        server.preview = .expired
        #expect(await store.preview(code: "OLD") == .expired)

        let bare = GroupsStore()
        #expect(!bare.canBrowsePublic)
        #expect(await bare.preview(code: "ANY") == .failed)
    }

    @Test("만들기: 다듬은 이름 · 같은 요청 id 로 보낸다 · 만들면 칩 · 카드 · 화면 상태에 바로 넣고 고른다 · 실패 갈래")
    func createGroup() async {
        let server = Server()
        let store = Self.store(server)
        #expect(await store.create(GroupCreateDraft(name: "  "), requestID: "req-1", now: Self.now) == nil)
        #expect(server.writes.isEmpty)
        #expect(store.toast == GroupsText.nameInvalid)

        let invite = GroupInviteState(code: "NEW12345", link: "https://aing-check.vercel.app/g/NEW12345")
        server.write = .create(.created(groupID: "g-new", name: "새벽 독서", invite: invite))
        let draft = GroupCreateDraft(name: " 새벽 독서 ", isPublic: false, needsApproval: true, weeklyGoalHours: 30)
        #expect(await store.create(draft, requestID: "req-2", now: Self.now) == "g-new")
        #expect(server.writes == [.create(GroupCreateDraft(name: "새벽 독서", isPublic: false, needsApproval: true, weeklyGoalHours: 30),
                                          requestID: "req-2")])
        #expect(store.items.map(\.id) == ["g-w", "g-new"], "처음 든 순서대로 — 새 그룹은 뒤에")
        #expect(store.selectedID == "g-new")
        #expect(store.cards["g-new"]?.role == .owner && store.cards["g-new"]?.isPublic == false)
        #expect(store.home("g-new")?.invite == invite && store.home("g-new")?.joinNeedsApproval == true)
        #expect(store.justCreatedGroupID == "g-new")
        #expect(store.toast == "새벽 독서를 만들었어요")

        server.write = .create(.limitDaily)
        #expect(await store.create(GroupCreateDraft(name: "하나 더"), requestID: "req-3", now: Self.now) == nil)
        #expect(store.toast == GroupsText.createLimitDaily)

        server.write = .create(.notAllowed)
        #expect(await store.create(GroupCreateDraft(name: "또"), requestID: "req-4", now: Self.now) == nil)
        #expect(store.createAbility == .needsSocialAccount, "만들 수 없는 계정인데 이유 카드로 바뀌지 않았다")
        server.writes = []
        #expect(await store.create(GroupCreateDraft(name: "또"), requestID: "req-5", now: Self.now) == nil)
        #expect(server.writes.isEmpty, "이유 카드 상태에서 또 보냈다")
    }

    @Test("신고: 서버가 받는 이유 넷(1:1 신고와 같은 글자) · 빈 글은 null · 200자(서버 눈금)를 넘으면 보내지 않는다 · 하루 상한 · 함수가 없으면 보내지 않는다")
    func reportGroup() async {
        #expect(ContentReportReason.allCases.map(\.rawValue) == ["spam", "harassment", "inappropriate", "other"],
                "report_target 이 받는 CHECK 넷과 다르면 서버가 invalid_reason 으로 거절한다")
        #expect(ContentReportReason.allCases.map { GroupsText.reportReason($0) } == ["스팸", "욕설·괴롭힘", "부적절한 내용", "기타"])
        let server = Server()
        let store = Self.store(server)
        #expect(await store.report(.group(groupID: "g-dawn"), reason: .spam, detail: "  "))
        #expect(server.writes == [.report(.group(groupID: "g-dawn"), .spam, detail: nil)])
        #expect(store.toast == GroupsText.reportDone)
        #expect(await store.report(.group(groupID: "g-dawn"), reason: .other, detail: " 계속 광고 글을 올려요 "))
        #expect(server.writes.last == .report(.group(groupID: "g-dawn"), .other, detail: "계속 광고 글을 올려요"))
        server.writes = []
        #expect(!(await store.report(.group(groupID: "g-dawn"), reason: .other, detail: String(repeating: "가", count: 201))))
        #expect(server.writes.isEmpty, "200자를 넘는 글을 잘라 보냈다")
        #expect(store.toast == "자세한 내용은 200자까지예요")
        server.write = .limited
        #expect(!(await store.report(.group(groupID: "g-dawn"), reason: .harassment, detail: nil)))
        #expect(store.toast == GroupsText.reportLimited)

        store.canReport = false
        server.writes = []
        #expect(!(await store.report(.group(groupID: "g-dawn"), reason: .harassment, detail: nil)))
        #expect(server.writes.isEmpty)
    }

    @Test("사람 신고: kind profile 로 그 사람을 보낸다 · 닿을 수 없는 사람(invalid)은 '지금은 할 수 없어요'이고 false — [신고하고 차단]은 이때 차단하지 않는다")
    func reportProfile() async {
        let server = Server()
        let store = Self.store(server)
        #expect(await store.report(.profile(userID: "u-dana"), reason: .harassment, detail: nil))
        #expect(server.writes == [.report(.profile(userID: "u-dana"), .harassment, detail: nil)])
        server.write = .invalid
        #expect(!(await store.report(.profile(userID: "u-gone"), reason: .spam, detail: nil)), "받지 않은 신고를 보낸 것으로 쳤다 — 뒤따를 차단이 먼저 나간다")
        #expect(store.toast == "지금은 할 수 없어요")
    }

    @Test("로그아웃이 공개 목록 · 방금 만든 그룹 표시를 지운다")
    func resetClearsDiscover() async {
        let server = Server()
        server.pages = [nil: GroupPublicPage(rows: [Self.dawn], next: "p2")]
        let store = Self.store(server)
        await store.loadPublic(query: "새")
        server.write = .create(.created(groupID: "g-new", name: "새", invite: nil))
        _ = await store.create(GroupCreateDraft(name: "새"), requestID: "r", now: Self.now)
        store.reset()
        #expect(store.publicRows.isEmpty && store.publicQuery.isEmpty && store.publicNext == nil && !store.publicLoaded)
        #expect(store.justCreatedGroupID == nil)
    }
}
