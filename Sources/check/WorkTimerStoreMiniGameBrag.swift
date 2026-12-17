import CheckCore
import Foundation

// 〔맥 0.4.9 · 12-18 기능 조사 16번 · 대표 #d_T8pL8z38PPG8 "앞지른 사람이 [자랑하기]로 한마디 보내기"〕 — 서버 그대로 · 하루 한 번(게임마다 · KST · 이 기기).
// 새 오늘 최고가 서버에 받아들여진 뒤 다시 읽은 오늘 순위를 제출 전 순위와 견준다(`MiniGameBragRules.overtaken`). 앞지른 사람이 있으면
// 게임 창 아래 띠에 '오늘 순위에서 ○○님을 앞질렀어요' + [자랑하기] — 누르면 정해 둔 한마디를 지금 있는 1:1 메시지로 보낸다.
// 글 · 규칙은 두 폰과 같다(안드로이드 판 16 MiniGameBrag.kt).

@MainActor
extension WorkTimerStore {
    /// 제출 전 오늘 순위 — 오늘 판을 보고 있고 이미 받아 둔 순위가 있을 때만(역대 · 아직 못 받음은 견줄 것이 없다).
    /// 범위([그룹 | 전체])가 다시 읽기 사이에 바뀌면 견주지 않도록 그 열쇠도 함께 쥔다.
    struct MiniGameBragSnapshot {
        let rows: [MiniGameBoardEntry]
        let rankKey: String
    }

    func miniGameBragBoardSnapshot() -> MiniGameBragSnapshot? {
        guard miniGameBoardScope == .today, miniGameBoardLoaded, !miniGameBoardFailed else { return nil }
        return MiniGameBragSnapshot(rows: miniGameBoard, rankKey: rankArgumentsKey)
    }

    /// 다시 읽은 오늘 순위와 견줘 앞지른 사람이 있으면 [자랑하기] 줄을 세운다. 오늘 이 게임으로 이미 보냈으면 세우지 않는다.
    func noteMiniGameOvertake(kind: MiniGameKind, before: MiniGameBragSnapshot) {
        guard let me = session?.userID, !me.isEmpty, kind == miniGameKind,
              miniGameBoardScope == .today, before.rankKey == rankArgumentsKey else { return }
        let day = MiniGameBragRules.day(clock())
        guard !defaults.bool(forKey: MiniGameBragRules.sentKey(me: me, kind: kind, day: day)) else { return }
        guard let peer = MiniGameBragRules.overtaken(before: before.rows, after: miniGameBoard, me: me,
                                                     isExcluded: { [self] id in miniGameBragExcludes(id) }) else { return }
        miniGameBrag = MiniGameBrag(kind: kind, day: day, peerID: peer.userID.lowercased(), peerName: peer.name)
    }

    /// 내가 차단한 사람(차단을 막 건 사람 포함) — 자랑하기 상대에서 뺀다.
    func miniGameBragExcludes(_ id: String) -> Bool {
        let id = id.lowercased()
        return blockHiddenPeerIDs.contains { $0.lowercased() == id } || blockedPeople.contains { $0.userID.lowercased() == id }
    }

    /// [자랑하기] — 정해 둔 한마디를 1:1 메시지로 보낸다. 성공하면 오늘 그 게임은 다시 세우지 않는다(이 기기에 적는다).
    /// 메시지 창의 안내 · 입력칸은 건드리지 않는다(창이 닫혀 있어도 그 화면의 글이 바뀌면 안 된다) — 결과는 이 줄이 말한다.
    func sendMiniGameBrag() {
        guard let current = miniGameBrag, current.state == .ready || current.state == .failed,
              let me = session?.userID, !me.isEmpty else { return }
        if let block = messageSendBlock(to: current.peerID) {
            miniGameBrag?.state = .failed
            miniGameBrag?.failure = block.messageText
            return
        }
        miniGameBrag?.state = .sending
        miniGameBrag?.failure = nil
        let body = MiniGameBragText.message(current.kind, name: current.peerName)
        let generation = sessionGeneration
        let clientMessageID = messageReadRuntime.sendLedger.key(peer: current.peerID, body: body, now: clock())
        let heldNotice = messageNotice
        Task { @MainActor in
            let response = await deliverMessage(to: current.peerID, body: body, clientMessageID: clientMessageID, generation: generation)
            guard generation == sessionGeneration else { return }
            // 같은 줄일 때만 고친다(그 사이 새 판이 줄을 접었거나 다른 줄이 섰으면 그대로 둔다).
            guard let now = miniGameBrag, now.kind == current.kind, now.peerID == current.peerID, now.day == current.day else { return }
            guard let response else {
                // 연결 실패 — `deliverMessage` 가 메시지 창 안내에 쓴 글을 되돌리고 이 줄이 말한다.
                messageNotice = heldNotice
                miniGameBrag?.state = .failed
                miniGameBrag?.failure = Self.messagePhotoUnstableNotice
                return
            }
            messageReadRuntime.sendLedger.settle(key: clientMessageID)
            let outcome = MessageSendOutcome(response: response)
            if outcome == .ok {
                defaults.set(true, forKey: MiniGameBragRules.sentKey(me: me, kind: current.kind, day: current.day))
                miniGameBrag?.state = .sent
                miniGameBrag?.failure = nil
            } else {
                miniGameBrag?.state = .failed
                miniGameBrag?.failure = Self.miniGameBragFailureText(outcome, maxLength: response.maxLength)
            }
        }
    }

    /// 실패 까닭 — 1:1 메시지 창과 같은 글(`applyMessageSendOutcome` 의 갈래).
    nonisolated static func miniGameBragFailureText(_ outcome: MessageSendOutcome, maxLength: Int?) -> String {
        switch outcome {
        case .ok: ""
        case .notWorking: messageNotWorkingNotice
        case .targetNotWorking: messageTargetNotWorkingNotice
        case .targetFocused: messageTargetFocusedNotice
        case .senderFocused: myFocusBlocksSendingNotice
        case .tooLong: messageTooLongNotice(maxLength: maxLength)
        case .notText: messageNotTextNotice
        case .blackout: messageBlackoutNotice
        case .forbiddenWord: messageForbiddenWordNotice
        case .suspended: messageSuspendedNotice
        case .flood, .invalid: messageInvalidNotice
        }
    }
}
