import CheckCore
import Foundation

// 〔1.0.27 · 기능 조사 12-18 16번 · 대표 #d_T8pL8z38PPG8 "앞지른 사람이 [자랑하기]로 한마디 보내기"〕 미니게임 오늘 순위에서 앞질렀을 때.
//
// 서버 그대로 · 앱만(새 알림 종류 · 서버 함수 없음 — 받는 쪽 폰 알림은 메시지 알림 그대로). 규칙은 안드로이드 판 16 과 같다(인계 HANDOFF-android-13-16-17):
// - 누구: 제출 뒤 오늘 순위에서 내 아래로 내려간 사람 가운데 제출 전에는 내 위였던 사람, 그중 지금 가장 높은 사람(= 앞지른 사람 중 가장 높던 사람).
//   그 사람이 나 · 내가 차단한 사람이면 그다음 앞지른 사람, 없으면 줄 없음.
// - 언제: 새 오늘 최고점이 서버에 받아들여졌고(`improved`) 앞지른 사람이 있을 때만.
//   순위: 제출 전 = 화면이 쥐고 있던 오늘 순위, 제출 뒤 = 제출 성공 뒤 오늘 순위를 다시 읽는 기존 길(`loadBoard`). 제출 전 순위를 못 쥐었으면 줄 없음.
// - 하루 한 번: 열쇠 = 내 id + 게임 + KST 날짜(기기 저장). **보내기에 성공했을 때만** 쓴다. 이미 보낸 날은 그 게임에 줄 자체를 안 보인다.
// - 실패: 단추가 '다시 보내기'로 바뀌고 다시 누를 수 있다(기존 메시지 실패 문구 한 줄). 상대가 나를 차단해 서버가 거절(`invalid`)하면 줄을 접는다.
// - 순위 루비 상 규칙은 건드리지 않는다.

/// 정해 둔 글 한 통을 보낸 결과(`MessagesStore.sendPresetText`).
package enum MessagesPresetSendResult: Equatable, Sendable {
    case sent
    /// 서버 `invalid` — 나를 차단한 사람 · 받을 수 없는 사람(앱은 미리 모른다).
    case refused
    /// 그 밖 실패(연결 · 상대 집중 · 자리 비움 …) — 기존 메시지 실패 문구.
    case failed(String)
}

package enum GamesMiniGameBragText {
    /// 결과 한 줄.
    package static func line(name: String) -> String { "오늘 순위에서 \(name)님을 앞질렀어요" }
    /// 보내는 한마디(정해 둔 글).
    package static func message(game: String, name: String) -> String { "[\(game)] 오늘 순위에서 \(name)님을 앞질렀어요! 🏆" }
    package static let send = "자랑하기"
    package static let sent = "보냈어요"
    package static let resend = "다시 보내기"
}

/// 결과 칸의 자랑하기 한 줄(게임 하나 · 한 사람).
package struct MiniGameBrag: Equatable, Sendable {
    package enum Phase: Equatable, Sendable {
        case ready
        case sending
        case sent
        /// 보내지 못했다 — 기존 메시지 실패 문구 한 줄 · 단추는 '다시 보내기'.
        case failed(String)
    }

    package let kind: MiniGameKind
    package let targetID: String
    package let targetName: String
    package var phase: Phase

    package init(kind: MiniGameKind, targetID: String, targetName: String, phase: Phase = .ready) {
        self.kind = kind
        self.targetID = targetID
        self.targetName = targetName
        self.phase = phase
    }

    package var line: String { GamesMiniGameBragText.line(name: targetName) }
    package var message: String { GamesMiniGameBragText.message(game: kind.title, name: targetName) }
    /// 단추 글: 자랑하기 · 보냈어요 · 다시 보내기(보내는 중은 자랑하기 + 스피너).
    package var buttonTitle: String {
        switch phase {
        case .ready, .sending: GamesMiniGameBragText.send
        case .sent: GamesMiniGameBragText.sent
        case .failed: GamesMiniGameBragText.resend
        }
    }
    package var canSend: Bool {
        switch phase {
        case .ready, .failed: true
        case .sending, .sent: false
        }
    }
    package var failureNotice: String? {
        if case .failed(let notice) = phase { return notice }
        return nil
    }
}

package enum MiniGameBragRules {
    /// 앞지른 사람(위 규칙 — 안드로이드 `MiniGameBragRules.overtaken` 과 같은 계산): 제출 뒤 순위에서 내 아래를 위에서부터 보며,
    /// 제출 전에는 내 위였던 첫 사람(나 · 차단한 사람은 건너뜀). 제출 전 순위에 내가 없었으면 맨 아래였던 것으로 본다 · 제출 전 순위에
    /// 없던 사람은 앞지른 것이 아니다. 두 목록은 이 안에서 다시 정렬한다(서버 정렬을 믿지 않는 순위표와 같은 규칙). id 는 대소문자 무시.
    package static func overtaken(before: [MiniGameBoardEntry], after: [MiniGameBoardEntry], me: String,
                                  isBlocked: (String) -> Bool) -> MiniGameBoardEntry? {
        let meKey = me.lowercased()
        let previous = before.sortedForMiniGameBoard()
        let current = after.sortedForMiniGameBoard()
        guard let myNow = current.firstIndex(where: { $0.userID.lowercased() == meKey }) else { return nil }
        var wasAt: [String: Int] = [:]
        for (index, entry) in previous.enumerated() where wasAt[entry.userID.lowercased()] == nil {
            wasAt[entry.userID.lowercased()] = index
        }
        let myBefore = wasAt[meKey] ?? previous.count
        return current.dropFirst(myNow + 1).first { entry in
            let key = entry.userID.lowercased()
            guard key != meKey, let was = wasAt[key], was < myBefore else { return false }
            return !isBlocked(entry.userID)
        }
    }

    /// 하루 한 번 열쇠(계정 · 게임) — 값은 보낸 날 KST 'YYYY-MM-DD'. 같은 날이면 이미 보냈다.
    package static func sentDayKey(userID: String, kind: MiniGameKind) -> String {
        "aing.minigame.bragSentDay.\(userID.lowercased()).\(kind.rawValue)"
    }

    package static func alreadySent(userID: String, kind: MiniGameKind, now: Date, defaults: UserDefaults) -> Bool {
        defaults.string(forKey: sentDayKey(userID: userID, kind: kind)) == MiniGameDayKey.key(for: now)
    }

    package static func markSent(userID: String, kind: MiniGameKind, now: Date, defaults: UserDefaults) {
        defaults.set(MiniGameDayKey.key(for: now), forKey: sentDayKey(userID: userID, kind: kind))
    }
}

extension GamesMiniGameHub {
    /// 제출이 받아들여진 직후(오늘 순위를 다시 읽은 뒤): 앞지른 사람이 있고 오늘 이 게임으로 아직 안 보냈으면 한 줄을 세운다.
    /// `before` = 제출 응답 전에 화면이 쥐고 있던 오늘 순위(없으면 부르지 않는다).
    func noteBragAfterSubmit(kind: MiniGameKind, before: [MiniGameBoardEntry]) {
        guard let me = myUserID, let board = boards[kind], board.loaded, !board.failed, !board.loading else { return }
        let defaults = context.storage.defaults
        guard !MiniGameBragRules.alreadySent(userID: me, kind: kind, now: context.clock.now(), defaults: defaults) else { return }
        let messages = context.links.messages
        guard let target = MiniGameBragRules.overtaken(before: before, after: board.entries, me: me,
                                                       isBlocked: { messages?.isBlockedPeer($0) == true }) else { return }
        let name = target.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        brag = MiniGameBrag(kind: kind, targetID: target.userID, targetName: name)
    }

    /// [자랑하기] · [다시 보내기]. 기존 1:1 메시지 보내기 길로 정해 둔 한마디를 보낸다.
    package func sendBrag() {
        guard var current = brag, current.canSend, let me = myUserID else { return }
        guard let messages = context.links.messages else {
            current.phase = .failed(MessagesSendRules.connectionNotice)
            brag = current
            return
        }
        let target = current.targetID
        let kind = current.kind
        let generation = context.generation
        current.phase = .sending
        brag = current
        let launched = messages.sendPresetText(current.message, to: target) { [weak self] result in
            guard let self, generation == self.context.generation,
                  var now = self.brag, now.kind == kind, now.targetID == target else { return }
            switch result {
            case .sent:
                MiniGameBragRules.markSent(userID: me, kind: kind, now: self.context.clock.now(), defaults: self.context.storage.defaults)
                now.phase = .sent
                self.brag = now
            case .refused:
                self.brag = nil
            case .failed(let notice):
                now.phase = .failed(notice)
                self.brag = now
            }
        }
        if !launched {
            current.phase = .failed(messages.focusBlock(for: target)?.notice ?? MessagesSendRules.connectionNotice)
            brag = current
        }
    }

    /// 화면이 그릴 자랑하기 줄(이 게임 것이고 판이 돌지 않을 때만).
    package func bragLine(for kind: MiniGameKind) -> MiniGameBrag? {
        guard let brag, brag.kind == kind else { return nil }
        if let controller, controller.kind == kind, controller.isPlaying { return nil }
        return brag
    }
}
