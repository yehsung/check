import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.24 · 고장 고치기와 작은 것〕 대표 '지금 하기' 묶음(인계 `.claude/feature-survey-1206/HANDOFF-추천11-기기별.md`).
/// 고친 곳을 되돌리면 빨개지는 시험만 둔다.
@MainActor
@Suite("1.0.24 — 고장 고치기와 작은 것")
struct V1024FixesTests {
    // MARK: F07 — 첫 불러오기 실패면 실패 줄 + [다시 시도] (결재 #d_UB9Z6gH7xC85)

    func message(_ id: Int64) -> GroupChatMessageState {
        GroupChatMessageState(id: id, isMine: false, senderName: "가람", kind: .text("글 \(id)"),
                              sentAt: Date(timeIntervalSince1970: 1_789_000_000 + Double(id)))
    }

    @Test("F07 대화방: 받기 전 = 받는 중 · 첫 쪽 실패 = 실패(‘아직 글이 없어요’ 아님) · [다시 시도]로 받으면 빈 방/글 · 받아 둔 뒤의 실패는 글을 그대로")
    func roomFirstLoadFailure() async {
        let store = GroupsStore(defaults: UserDefaults(suiteName: "v1024-f07-\(UUID().uuidString)")!)
        var answer: GroupReadResult = .failed
        var calls = 0
        store.readCall = { read in
            guard case .chatPage = read else { return .failed }
            calls += 1
            return answer
        }
        let g = "g-1"
        #expect(store.roomFirstState(g) == .loading, "받기 전인데 '아직 글이 없어요'를 세운다")
        await store.loadRoom(g, markRead: false)
        #expect(calls == 1 && store.roomFirstState(g) == .failed, "첫 쪽을 못 받았는데 실패 줄이 아니다")

        answer = .chatPage([], hasMore: false)
        await store.loadRoom(g, markRead: false)   // [다시 시도]
        #expect(store.roomFirstState(g) == .empty, "받았는데 빈 방이 아니다")

        answer = .chatPage([message(1), message(2)], hasMore: false)
        await store.loadRoom(g, markRead: false)
        #expect(store.roomFirstState(g) == .shown)

        answer = .failed
        await store.loadRoom(g, markRead: false)   // 새 글 신호로 다시 읽다 실패
        #expect(store.roomFirstState(g) == .shown && store.roomMessages[g]?.count == 2, "받아 둔 글을 실패 줄로 덮었다")

        // 받아 둔 빈 방에서 다시 읽기가 실패해도 실패 줄로 바뀌지 않는다(한 번이라도 받았다).
        let h = "g-2"
        answer = .chatPage([], hasMore: false)
        await store.loadRoom(h, markRead: false)
        answer = .failed
        await store.loadRoom(h, markRead: false)
        #expect(store.roomFirstState(h) == .empty)

        // 로그아웃하면 실패 표시도 지운다.
        let k = "g-3"
        await store.loadRoom(k, markRead: false)
        #expect(store.roomFirstState(k) == .failed)
        store.reset()
        #expect(!store.roomFirstFailed.contains(k))
    }

    @Test("F07 대화방: 읽기 함수가 없으면(데모) 받는 중으로 남지 않고 빈 방")
    func roomFirstStateWithoutReader() {
        let store = GroupsStore(defaults: UserDefaults(suiteName: "v1024-f07d-\(UUID().uuidString)")!)
        #expect(store.roomFirstState("g-demo") == .empty)
    }

    @Test("F07 그룹 화면: 받는 중이면 도는 표시 · 연 뒤 실패면 실패 줄 · 연 앞 실패는 세지 않음")
    func detailLoadFailedRule() {
        let opened = Date(timeIntervalSince1970: 1_789_000_000)
        #expect(!GroupsRules.detailLoadFailed(fetching: false, failedAt: nil, openedAt: opened))
        #expect(GroupsRules.detailLoadFailed(fetching: false, failedAt: opened.addingTimeInterval(2), openedAt: opened))
        #expect(GroupsRules.detailLoadFailed(fetching: false, failedAt: opened, openedAt: opened))
        #expect(!GroupsRules.detailLoadFailed(fetching: true, failedAt: opened.addingTimeInterval(2), openedAt: opened), "다시 받는 중인데 실패 줄")
        #expect(!GroupsRules.detailLoadFailed(fetching: false, failedAt: opened.addingTimeInterval(-60), openedAt: opened), "열기 전 실패를 셌다")
    }

    @Test("F07 배선: 대화방 가운데 줄은 roomFirstState 로 · 그룹 화면과 설정은 현황 실패면 [다시 시도] — 주석을 걷고 본다")
    func f07Wiring() throws {
        let chat = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupChatViews.swift").filter { !$0.isWhitespace }
        #expect(chat.contains("switchgroups.roomFirstState(groupID){case.loading:LoadingRow()"), "대화방이 첫 받기 상태를 보지 않는다")
        #expect(chat.contains("LoadFailureRow(GroupsText.roomLoadFailed){Task{awaitgroups.loadRoom(groupID,markRead:true)}}"), "실패 줄의 [다시 시도]가 첫 쪽을 다시 받지 않는다")
        #expect(!chat.contains("ifmessages.isEmpty{Text(GroupsText.roomEmpty)"), "예전 '빈 방' 갈래가 남았다")

        let home = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupHomeViews.swift").filter { !$0.isWhitespace }
        #expect(home.components(separatedBy: "GroupDetailLoadingView(groups:groups,groupID:groupID,openedAt:openedAt)").count - 1 == 2,
                "그룹 화면 · 설정 둘 다 실패 줄을 쓰지 않는다")
        #expect(home.components(separatedBy: ".onAppear{ifopenedAt==nil{openedAt=now()}}").count - 1 == 2)
        #expect(home.contains("LoadFailureRow(GroupsText.homeLoadFailed){groups.needs(.detail(groupID:groupID))}"))
        #expect(!home.contains("}else{ScrollView{InsetGroup{LoadingRow()"), "도는 표시만 남는 예전 갈래가 남았다")
    }
}

extension V1024FixesTests {
    // MARK: F09 — 구글 로그인 창 완료 처리기가 메인 밖에서 와도 꺼지지 않게 (결재 #d_0hQrVzU9RDoa)

    @Test("F09 배선: 로그인 창 완료 처리기는 @Sendable 이고 결과만 들고 메인으로 넘어가 끝낸다 — 주석을 걷고 본다")
    func f09WebAuthCompletionIsSendable() throws {
        let code = try IntegrationContractTests.code("Sources/CheckMobileKit/Session/MobileSocialViews.swift").filter { !$0.isWhitespace }
        #expect(code.contains("ASWebAuthenticationSession(url:url,callbackURLScheme:callbackScheme){@Sendable[weakself]callback,errorin"),
                "완료 처리기가 @Sendable 이 아니다 — @MainActor 클래스 안이라 메인 격리로 추론돼 메인 밖 호출에서 꺼진다")
        #expect(code.contains("Task{@MainActor[weakself]inself?.finish(result)}"), "메인으로 넘어가 끝내지 않는다")
        #expect(!code.contains("guardletselfelse{return}ifleterror=erroras?ASWebAuthenticationSessionError"), "예전 처리기 몸통이 남았다")
    }
}
