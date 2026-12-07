import CheckCore
import Foundation
import Observation

/// 〔1.0.24 · A05〕 1:1 대화마다 알림 끄기 — 안드로이드 판 13(9b6f0b63 · `.claude/feature-survey-1206/android/android-v13-A05-done.md`)과 같은 규칙.
///
/// 읽기(`message_mutes_mine`, 대화 화면이 설 때마다 한 번):
///  · `ok` → 종이 선다. 목록에 있는 상대는 빗금 종.
///  · 아직 못 읽음 · 실패(연결 · 5xx · 모르는 낱말) → 서지 않는다(모름). 이미 섰으면 그대로.
///  · 함수 없음(404 · PGRST202) → 숨김. 다음 대화 열기에서 다시 묻는다.
///  · 로그아웃 · 계정 바꾸기(`reset`) → 비움.
/// 누르기(`message_mute_set`): 곧바로 바뀌고(낙관), `ok` 면 응답 `muted`(없으면 보낸 값) · 한 줄 안내.
/// 거절 · 실패 → 되돌리고 빨간 한 줄. 취소 → 되돌리고 조용히. 함수 없음 → 되돌리고 종 숨김(글 없음).
/// 한 상대에 왕복은 하나(날아가는 동안 종 잠금). 읽기가 날아가는 사이 누른 상대는 늦게 온 목록이 덮지 않는다.
/// 상대 id 는 소문자로 견준다.
@MainActor
@Observable
package final class MessageMuteStore {
    package enum ReadResult: Equatable, Sendable { case ok([String]), missing, failed }
    package enum WriteResult: Equatable, Sendable { case ok(Bool?), rejected, missing, cancelled, failed }

    package struct Notice: Equatable, Sendable {
        package var text: String
        package var isError: Bool
        package var serial: Int
    }

    package static let mutedText = "이 대화 알림을 껐어요"
    package static let unmutedText = "이 대화 알림을 켰어요"
    package static let failedText = "알림 설정을 바꾸지 못했어요. 잠시 후 다시 시도해 주세요"
    package static let noticeSeconds: TimeInterval = 2.5

    /// 서버 읽기 · 쓰기(MessagesStore 가 잇는다 · 시험은 바꿔 끼운다).
    @ObservationIgnored package var read: (@MainActor () async -> ReadResult)?
    @ObservationIgnored package var write: (@MainActor (String, Bool) async -> WriteResult)?
    @ObservationIgnored package var sleep: @Sendable (TimeInterval) async -> Void = { seconds in
        try? await Task.sleep(for: .seconds(seconds))
    }

    /// 종을 세워도 되는가 — 이번 사람으로 `ok` 를 한 번 받았고, 그 뒤 함수 없음이 오지 않았다.
    package private(set) var available = false
    package private(set) var muted: Set<String> = []
    package private(set) var inFlight: Set<String> = []
    package private(set) var notice: Notice?

    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var reading = false
    @ObservationIgnored private var touchedDuringRead: Set<String> = []
    @ObservationIgnored private var serial = 0

    package init() {}

    package static func key(_ peerID: String) -> String { peerID.lowercased() }

    package func isMuted(_ peerID: String) -> Bool { muted.contains(Self.key(peerID)) }
    package func isBusy(_ peerID: String) -> Bool { inFlight.contains(Self.key(peerID)) }

    /// 종이 서는가 — 읽기 `ok` 뒤 · 상대 id 있음 · 나 자신 아님 · 탈퇴한 상대 아님.
    package func showsBell(for peerID: String, me: String?, peerDeleted: Bool) -> Bool {
        guard available, !peerID.isEmpty, !peerDeleted else { return false }
        if let me, Self.key(me) == Self.key(peerID) { return false }
        return true
    }

    /// 대화 화면이 설 때. 읽기가 이미 날아가는 중이면 겹쳐 부르지 않는다.
    package func refresh() async {
        guard let read, !reading else { return }
        let generation = generation
        reading = true
        touchedDuringRead = []
        let result = await read()
        guard generation == self.generation else { return }
        reading = false
        defer { touchedDuringRead = [] }
        switch result {
        case .ok(let ids):
            available = true
            var next = Set(ids.map(Self.key))
            // 읽는 사이 누른 상대 · 아직 날아가는 상대는 지금 값을 지킨다.
            for key in touchedDuringRead.union(inFlight) {
                if muted.contains(key) { next.insert(key) } else { next.remove(key) }
            }
            muted = next
        case .missing:
            available = false
        case .failed:
            break
        }
    }

    /// 종 누르기. 끝날 때까지 기다린다(화면은 `Task` 로 부른다).
    package func toggle(_ peerID: String) async {
        let key = Self.key(peerID)
        guard available, !key.isEmpty, !inFlight.contains(key), let write else { return }
        let generation = generation
        let target = !muted.contains(key)
        apply(key, target)
        inFlight.insert(key)
        if reading { touchedDuringRead.insert(key) }
        let result = await write(peerID, target)
        guard generation == self.generation else { return }
        inFlight.remove(key)
        switch result {
        case .ok(let saved):
            let final = saved ?? target
            apply(key, final)
            show(final ? Self.mutedText : Self.unmutedText, isError: false)
        case .rejected, .failed:
            apply(key, !target)
            show(Self.failedText, isError: true)
        case .cancelled:
            apply(key, !target)
        case .missing:
            apply(key, !target)
            available = false
        }
    }

    /// 로그아웃 · 계정 바꾸기 — 다음 사람의 값이 아니다. 날아가던 왕복의 답은 버린다.
    package func reset() {
        generation += 1
        available = false
        muted = []
        inFlight = []
        notice = nil
        reading = false
        touchedDuringRead = []
    }

    private func apply(_ key: String, _ value: Bool) {
        if value { muted.insert(key) } else { muted.remove(key) }
    }

    private func show(_ text: String, isError: Bool) {
        serial += 1
        let mine = serial
        notice = Notice(text: text, isError: isError, serial: mine)
        let sleep = sleep
        let generation = generation
        Task { @MainActor [weak self] in
            await sleep(Self.noticeSeconds)
            guard let self, generation == self.generation, self.notice?.serial == mine else { return }
            self.notice = nil
        }
    }
}

extension MessagesStore {
    /// `message_mutes_mine` 한 번 → 읽기 결과.
    func readMessageMutes() async -> MessageMuteStore.ReadResult {
        guard isSignedIn else { return .failed }
        let service = context.service
        do {
            let response = try await context.withMobileSessionRetry { session in
                try await service.fetchMessageMutes(accessToken: session.accessToken)
            }
            return response.status == "ok" ? .ok(response.peerIds) : .failed
        } catch let error as SupabaseWorkServiceError where Self.isMissingFunction(error) {
            return .missing
        } catch {
            return .failed
        }
    }

    /// `message_mute_set` 한 번 → 쓰기 결과.
    func writeMessageMute(peerID: String, muted: Bool) async -> MessageMuteStore.WriteResult {
        guard isSignedIn else { return .failed }
        let service = context.service
        do {
            let response = try await context.withMobileSessionRetry { session in
                try await service.setMessageMute(accessToken: session.accessToken, peerID: peerID, muted: muted)
            }
            return response.status == "ok" ? .ok(response.muted) : .rejected
        } catch let error as SupabaseWorkServiceError where Self.isMissingFunction(error) {
            return .missing
        } catch is CancellationError {
            return .cancelled
        } catch let error as URLError where error.code == .cancelled {
            return .cancelled
        } catch {
            return .failed
        }
    }

    /// 대화 화면이 설 때 종 상태를 한 번 읽는다.
    func refreshMessageMutes() {
        guard isSignedIn else { return }
        Task { @MainActor [weak self] in await self?.mutes.refresh() }
    }
}

/// 종 그림 · 읽어 주기 글(안드로이드 TalkBack 과 같은 글).
package enum MessageMuteBell {
    package static func symbol(muted: Bool) -> String { muted ? "bell.slash" : "bell" }
    package static func actionLabel(muted: Bool) -> String { muted ? "이 대화 알림 켜기" : "이 대화 알림 끄기" }
    package static func stateValue(muted: Bool) -> String { muted ? "알림 꺼짐" : "알림 켜짐" }
}
