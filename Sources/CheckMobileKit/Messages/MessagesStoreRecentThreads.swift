import CheckCore
import Foundation

// MARK: - 30일 대화 목록(폰 1.0.23 — `message_threads`)
//
// 대표(12-05 원문): "모바일 앱에서 24시간 지난 대화방은 표시를 안해버리는데 이것도 해결해줘".
//
// 원인: 1:1 대화 목록 줄은 **24시간 머리**(`message_history_with_pokes` — `MessageNoticeText.historyHours`)로만 세웠다.
//   마지막 말이 24시간을 넘은 상대는 목록에서 통째로 빠졌다(메시지는 30일 보관 — 대표 #d_IKem7qxZXc5b — 인데 그 대화로 가는 줄이 없었다).
//   맥은 콕/메시지 칸이 **사람 목록**이라 같은 상대가 늘 보인다(대화는 그 사람 칸에서 [이전 대화 더 보기]로 30일 안을 넘긴다).
// 고침: 서버 `message_threads(p_limit)`(11-14 · G05 — 상대별 30일 안 마지막 글 한 줄, 운영에 이미 있다)로 **머리에 없는 상대의 줄만** 채운다.
//
// 이 파일이 지키는 것:
//  ① **머리가 이긴다.** 24시간 머리(또는 찌르기 기록)에 있는 상대는 지금 줄 그대로다. 30일 줄은 머리에 없는 상대만 더한다.
//  ② **줄만 더한다.** 대화 줄 · 안 읽음 점 · 개수 배지 · 탭 배지 · 읽음 처리는 24시간 머리 그대로다(지난 쪽 ②와 같은 판단 —
//     머리 요약이 세지 않는 말로 점을 켜면 영영 안 꺼진다). 그래서 서버의 `unread` 칸은 쓰지 않는다.
//  ③ **받은 확성기 줄은 세우지 않는다.** 서버 함수가 받은 확성기 줄(`megaphone_id`)을 거르지 않고 그 칸도 없다 —
//     마지막 글이 서버 표식(`📢 ` — `MegaphoneBanner.hasMegaphonePrefix`)으로 시작하는 **받은** 줄이면 그 상대 줄은 세우지 않는다
//     (확성기는 메시지함 밖이다 — 지난 쪽 ③). 서버가 거르게 되면 이 거름은 할 일이 없어질 뿐이다.
//  ④ 함수 없는 서버(404 · PGRST202)면 조용히 접는다(지금 목록 그대로). 실패는 지난 값을 둔다(다음 때에 다시).
//  ⑤ 서버를 부르는 때: 이력이 반영된 뒤 — 처음 · 지난 조회에서 `refreshInterval` 이 지났을 때 · 머리에서 상대가 빠졌을 때(미끄러짐).
//  ⑥ 그 상대의 대화를 열면 머리에 말이 없으니 지난 쪽 첫 쪽을 한 번 받는다(버튼과 같은 길 `loadOlderMessages` — 빈 대화에 버튼만 서지 않게).
//  ⑦ 차단해 숨긴 상대는 빼고(머리와 같은 관문), 탈퇴한 상대는 '탈퇴한 사용자'(머리와 같은 이름 규칙).

/// 서버 `message_threads` 한 줄. 서비스 디코더가 `.convertFromSnakeCase` 라 칸 이름은 카멜이다. 칸이 하나 비어도 줄 하나만 버린다(전부 옵셔널).
package struct MessagesRecentThreadRow: Decodable, Equatable, Sendable {
    package let peerUserId: String?
    package let peerDisplayName: String?
    package let peerAvatarUrl: String?
    package let lastMessageId: String?
    package let lastBody: String?
    package let lastHasPhoto: Bool?
    package let lastIsMine: Bool?
    package let lastEpochMs: Int64?
    package let unread: Int?
    package let canSend: Bool?
    package let fromDeleted: Bool?
    package let peerDeleted: Bool?

    package init(peerUserId: String?, peerDisplayName: String? = nil, peerAvatarUrl: String? = nil, lastMessageId: String? = nil,
                 lastBody: String?, lastHasPhoto: Bool? = false, lastIsMine: Bool?, lastEpochMs: Int64?, unread: Int? = 0,
                 canSend: Bool? = nil, fromDeleted: Bool? = nil, peerDeleted: Bool? = nil) {
        self.peerUserId = peerUserId
        self.peerDisplayName = peerDisplayName
        self.peerAvatarUrl = peerAvatarUrl
        self.lastMessageId = lastMessageId
        self.lastBody = lastBody
        self.lastHasPhoto = lastHasPhoto
        self.lastIsMine = lastIsMine
        self.lastEpochMs = lastEpochMs
        self.unread = unread
        self.canSend = canSend
        self.fromDeleted = fromDeleted
        self.peerDeleted = peerDeleted
    }
}

/// 요청 본문 `{"p_limit": N}`.
struct MessagesRecentThreadsRequest: Encodable {
    let pLimit: Int
    enum CodingKeys: String, CodingKey { case pLimit = "p_limit" }
}

/// 목록에 더할 수 있는 30일 대화 한 줄(순수 값).
package struct MessagesRecentThread: Equatable, Sendable {
    package let peerUserID: String
    package let peerName: String
    package let peerAvatarURL: URL?
    package let lastAt: Date
    /// 미리보기 원문(사진만이면 서버와 같은 대체 글 "📷 사진").
    package let lastBody: String
    package let lastIsMine: Bool
    /// 읽기만 · 탈퇴(머리에 줄이 없을 때 대화 화면 입력줄이 볼 마지막 사실).
    package let canSend: Bool?
    package let peerDeleted: Bool?

    package init(peerUserID: String, peerName: String, peerAvatarURL: URL?, lastAt: Date, lastBody: String, lastIsMine: Bool,
                 canSend: Bool? = nil, peerDeleted: Bool? = nil) {
        self.peerUserID = peerUserID
        self.peerName = peerName
        self.peerAvatarURL = peerAvatarURL
        self.lastAt = lastAt
        self.lastBody = lastBody
        self.lastIsMine = lastIsMine
        self.canSend = canSend
        self.peerDeleted = peerDeleted
    }

    /// 목록 줄 재료 — 말이 없는 스레드(대화 줄은 머리 · 지난 쪽이 채운다).
    package var thread: MessageThread {
        MessageThread(peerUserID: peerUserID, peerName: peerName, peerAvatarURL: peerAvatarURL, messages: [])
    }
}

package enum MessagesRecentThreadRules {
    /// 서버 함수 이름(전선은 이 파일 한 곳).
    package static let rpcName = "message_threads"
    /// 한 번에 받는 상대 수(서버 범위 1~300 · 기본 100).
    package static let requestLimit = 100
    /// 다시 묻는 간격(초). 머리에서 상대가 빠지면 기다리지 않는다(⑤).
    package static let refreshInterval: TimeInterval = 300

    /// 서버 줄 → 목록 재료. 나 자신 · 빈 id · 시각 없는 줄 · 같은 상대의 두 번째 줄 · **받은 확성기 줄**(③)은 버린다.
    package static func threads(from rows: [MessagesRecentThreadRow], me: String?) -> [MessagesRecentThread] {
        var seen = Set<String>()
        var result: [MessagesRecentThread] = []
        for row in rows {
            guard let peer = row.peerUserId, !peer.isEmpty, peer != me, let ms = row.lastEpochMs else { continue }
            guard seen.insert(peer).inserted else { continue }
            let body = row.lastBody ?? ""
            let mine = row.lastIsMine == true
            if !mine, MegaphoneBanner.hasMegaphonePrefix(body) { continue }
            let text = body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && row.lastHasPhoto == true
                ? MessageNoticeText.photoFallbackBody : body
            result.append(MessagesRecentThread(
                peerUserID: peer,
                peerName: MessageNoticeText.peerName(row.peerDisplayName, peerDeleted: row.peerDeleted),
                peerAvatarURL: row.peerDeleted == true ? nil : avatarURL(row.peerAvatarUrl),
                lastAt: Date(timeIntervalSince1970: Double(ms) / 1000),
                lastBody: text,
                lastIsMine: mine,
                canSend: row.canSend,
                peerDeleted: row.peerDeleted
            ))
        }
        return result
    }

    /// 목록에 **더할** 줄 — 머리(24시간) · 찌르기 기록에 이미 있는 상대와 차단해 숨긴 상대는 뺀다(① · ⑦).
    package static func extras(_ recent: [MessagesRecentThread], known: Set<String>, hidden: Set<String>) -> [MessagesRecentThread] {
        recent.filter { !known.contains($0.peerUserID) && !hidden.contains($0.peerUserID) }
    }

    /// 머리가 미끄러져 **상대 하나가 통째로** 빠졌는가(앞 머리에 있던 상대가 새 머리에 없다) — 30일 줄을 기다리지 않고 다시 묻는 때(⑤).
    package static func headLostPeer(previous: [MessageHistoryEntry], next: [MessageHistoryEntry]) -> Bool {
        let nextPeers = Set(next.map(\.peerUserID))
        return previous.contains { !nextPeers.contains($0.peerUserID) }
    }

    /// 지금 물을 때인가(⑤).
    package static func isDue(lastFetchedAt: Date?, now: Date, headLostPeer: Bool) -> Bool {
        guard let lastFetchedAt else { return true }
        return headLostPeer || now.timeIntervalSince(lastFetchedAt) >= refreshInterval || now < lastFetchedAt
    }

    private static func avatarURL(_ raw: String?) -> URL? {
        guard let raw, let url = URL(string: raw), let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" else { return nil }
        return url
    }
}

@MainActor
extension MessagesStore {
    /// 목록에 더할 30일 줄(머리 · 찌르기에 없는 상대 · 차단 숨김 뺌). `threadItems(now:)` 가 넘긴다.
    package var recentThreadExtras: [MessagesRecentThread] {
        guard !recentThreads.isEmpty else { return [] }
        let known = Set(threads.map(\.peerUserID)).union(visiblePokeLog.map(\.peerUserID))
        return MessagesRecentThreadRules.extras(recentThreads, known: known, hidden: hiddenBlockedPeerIDs)
    }

    /// 머리에 말이 없는 상대의 30일 줄(대화 머리 이름 · 얼굴 · 읽기만 판정의 마지막 폴백).
    package func recentThread(for peerID: String) -> MessagesRecentThread? {
        guard !peerID.isEmpty, !hiddenBlockedPeerIDs.contains(peerID) else { return nil }
        return recentThreads.first { $0.peerUserID == peerID }
    }

    /// 이력이 반영된 뒤 부른다(⑤). 떠 있는 조회가 있으면 한 번만.
    func refreshRecentThreadsIfDue(headLostPeer: Bool) {
        guard isSignedIn, recentThreadsAvailable != false, !recentThreadsInFlight else { return }
        let now = context.clock.now()
        guard MessagesRecentThreadRules.isDue(lastFetchedAt: recentThreadsFetchedAt, now: now, headLostPeer: headLostPeer) else { return }
        recentThreadsInFlight = true
        Task { @MainActor [weak self] in await self?.performLoadRecentThreads() }
    }

    /// `message_threads` 한 번. 세대가 바뀌면(로그아웃 · 계정 전환) 응답을 버린다.
    package func performLoadRecentThreads() async {
        guard isSignedIn else { recentThreadsInFlight = false; return }
        let generation = context.generation
        let service = context.service
        let me = context.session.userID
        recentThreadsInFlight = true
        defer { if generation == context.generation { recentThreadsInFlight = false } }
        do {
            let rows: [MessagesRecentThreadRow]? = try await context.withMobileSessionRetry { session in
                try await service.optionalRPC(
                    MessagesRecentThreadRules.rpcName,
                    body: MessagesRecentThreadsRequest(pLimit: MessagesRecentThreadRules.requestLimit),
                    accessToken: session.accessToken
                )
            }
            guard generation == context.generation else { return }
            recentThreadsFetchedAt = context.clock.now()
            guard let rows else {
                // 함수 없는 서버(④) — 지금 목록 그대로. 로그인이 바뀌기 전까지 다시 묻지 않는다.
                if recentThreadsAvailable != false { recentThreadsAvailable = false }
                if !recentThreads.isEmpty { recentThreads = [] }
                return
            }
            if recentThreadsAvailable != true { recentThreadsAvailable = true }
            let next = MessagesRecentThreadRules.threads(from: rows, me: me)
            if recentThreads != next { recentThreads = next }
        } catch {
            // 실패는 지난 값을 둔다(④). 다음 이력 반영에서 간격이 지나면 다시 묻는다.
            guard generation == context.generation else { return }
            recentThreadsFetchedAt = context.clock.now()
        }
    }

    /// 대화를 열 때(⑥): 머리에 그 상대 말이 없고 30일 줄로만 아는 상대면 지난 쪽 첫 쪽을 한 번 받는다.
    func loadOlderIfOnlyRecent(peerID: String) {
        guard thread(for: peerID) == nil, recentThread(for: peerID) != nil,
              olderPages[peerID] == nil, olderHasMore[peerID] == nil else { return }
        loadOlderMessages(peerID: peerID)
    }

    /// 로그아웃 · 계정 전환.
    func resetRecentThreads() {
        recentThreads = []
        recentThreadsAvailable = nil
        recentThreadsFetchedAt = nil
        recentThreadsInFlight = false
    }
}
