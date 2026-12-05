import CheckCore
import Foundation
import Testing
@testable import check

// 12-01 대표 캡처 "이거 메세지 왜 못보내?"(#d_cheSRWSmuVmk "안내 글을 바로잡고, 평범한 말이 걸리는 것도 서버에서 줄이기").
// 그룹 개편 G05(20261127100500)가 1:1 send_message 에 새로 낸 두 거절 — forbidden_word(group 모드 금칙어) · suspended(보낸 사람 정지) —
// 을 맥 1:1 이 몰라 `.invalid` → "지금은 메시지를 보낼 수 없어요. 잠시 후 다시 시도해 주세요"로 접었다. 기다려도 풀리지 않는 거절이다.
// 이제 그룹 대화방과 같은 글로 까닭을 말한다. 결과(화면 글 · 입력칸)로 잰다 — 응답은 HTTP 스텁을 지나 디코드된다.

private let srPeer = "00000000-0000-0000-0000-0000000412b1"

@MainActor
private func srSend(_ label: String, reply: String, draft: String = "다시 발표 언제야") async -> (notice: String?, draft: String, calls: Int) {
    let (store, host) = makeMessageReadStore(label) { call, _ in
        call.rpc == "send_message" ? MessageReadStubProtocol.Reply(body: reply) : nil
    }
    store.openMessagePanel(peer: srPeer)
    store.messageDraft = draft
    store.sendMessage(to: srPeer, body: draft, clearsDraftOnSuccess: true)
    await messageReadWait { !store.isSendingMessage && MessageReadStubProtocol.count(host: host, rpc: "send_message") == 1 }
    let result = (store.messageNotice, store.messageDraft, MessageReadStubProtocol.count(host: host, rpc: "send_message"))
    await messageReadWait { messageReadIdle(store) }
    return result
}

@Suite("1:1 보내기 거절의 까닭 — 금칙어 · 보낸 사람 정지(12-01)", .serialized)
@MainActor
struct MessageSendReasonsTests {
    @Test(.gomokuDefaultsCleanup)
    func 금칙어로_막히면_그_까닭을_말하고_쓴_글은_입력칸에_남는다() async {
        let sent = await srSend("sr-forbidden", reply: #"{"status":"forbidden_word"}"#)
        #expect(sent.calls == 1)
        #expect(sent.notice == "쓸 수 없는 낱말이 들어 있어요")
        #expect(sent.notice != MessageNoticeText.invalid, "금칙어 거절이 다시 '잠시 후 다시 시도'로 접혔다")
        // 고쳐서 다시 보내게 글은 남는다(성공 때만 비운다).
        #expect(sent.draft == "다시 발표 언제야")
    }

    @Test(.gomokuDefaultsCleanup)
    func 내_계정이_정지면_그_까닭을_말한다() async {
        let sent = await srSend("sr-suspended", reply: #"{"status":"suspended"}"#)
        #expect(sent.notice == "이용이 잠시 멈춘 계정이에요")
        #expect(sent.draft == "다시 발표 언제야")
    }

    @Test(.gomokuDefaultsCleanup)
    func 대조_닿을_수_없음과_모르는_말은_예전_그대로_일반_안내다() async {
        // 받는 사람 정지 · 차단 · 같은 그룹 아님은 서버가 invalid 로 접는다(알리지 않는다) — 그 문은 바꾸지 않았다.
        let invalid = await srSend("sr-invalid", reply: #"{"status":"invalid"}"#)
        #expect(invalid.notice == MessageNoticeText.invalid)
        let future = await srSend("sr-future", reply: #"{"status":"뭔가새로운것"}"#)
        #expect(future.notice == MessageNoticeText.invalid)
        // 성공이면 글을 비운다(같은 스텁 길이 살아 있다는 기준선).
        let ok = await srSend("sr-ok", reply: #"{"status":"ok","body":"다시 발표 언제야","ring":"sent"}"#)
        #expect(ok.draft.isEmpty && ok.notice == WorkTimerStore.messageSentNotice)
    }

    @Test("사진 보내기(send_photo_message)도 같은 두 거절을 같은 글로 — 공용 어휘가 그대로 지난다")
    func photoPathCarriesTheSameReasons() throws {
        func outcome(_ json: String) throws -> MessagePhotoSendOutcome {
            MessagePhotoSendOutcome(response: try JSONDecoder().decode(SendPhotoMessageResponse.self, from: Data(json.utf8)))
        }
        #expect(try outcome(#"{"status":"forbidden_word"}"#) == .message(.forbiddenWord))
        #expect(try outcome(#"{"status":"suspended"}"#) == .message(.suspended))
        #expect(try outcome(#"{"status":"invalid_photo"}"#) == .invalidPhoto)
    }

    @Test("그룹 대화방과 1:1 이 같은 글 한 곳을 쓴다(갈리지 않게)")
    func groupChatAndDirectShareOneText() {
        #expect(GroupChatRules.sendMessage(.forbiddenWord) == MessageNoticeText.forbiddenWord)
        #expect(GroupChatRules.sendMessage(.suspended) == MessageNoticeText.suspended)
        #expect(WorkTimerStore.messageForbiddenWordNotice == MessageNoticeText.forbiddenWord)
        #expect(WorkTimerStore.messageSuspendedNotice == MessageNoticeText.suspended)
    }
}
