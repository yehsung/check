import AppKit
import Foundation
import CheckCore

// MARK: - 메시지 (v0.2.49) — 창 열고 닫기 · 12시간 이력 · 보내기
//
// 사용자 요청(2026-09-10, 네 번에 걸쳐 정정된 최종본):
//   "메시지 보낼 때 그 순간에 못 보면 내용을 못 보잖아. 메시지 버튼 눌렀을 때 메시지 창이 뜨고
//    거기서 이전 메시지들도 실제 메신저앱들처럼 시간과 함께 뜨게 해줘. 시간과 함께 주고받은 순서대로.
//    12시간 지나면 순차적으로 사라지게. 메시지랑 찌르기는 아예 분리야. 찌르기만 60초 쿨타임 있고
//    메시지는 쿨타임 없이 갈 거야. 진짜 메신저 앱처럼. 3글자 제한도 없애줘."
//
// ── 이 파일이 지키는 다섯 가지 ──
//
// ① **메시지에 쿨타임은 없다.** 서버 `send_message` 는 `cooldown` status 를 영원히 내지 않는다
//    (찌르기 `poke_user` 에는 남아 있다 — 두 규칙을 한 덩어리로 보지 마라). 그래서 이 파일 어디에도
//    쿨타임 미러·카운트다운·그것 때문에 잠기는 버튼이 없다. 되살리면 그게 곧 요구의 정반대다.
//
// ② **수신 거부 수단은 `target_focused` 하나뿐이다.** 쿨타임이 사라진 자리를 그것이 대신한다.
//    `.invalid` 로 접지 마라 — 접는 순간 "왜 안 가는지"를 말할 수 있는 유일한 문장이 사라진다.
//
// ③ **`flood` 를 속도 제한 UI 로 그리지 마라.** 1분 60건은 사람이 못 내는 속도라 실사용에서 안 걸린다.
//    걸리면 조용한 일반 안내로 접는다 — 거기에 카운트다운을 만들면 그건 다시 쿨타임이다.
//
// ④ **폴링을 새로 만들지 않는다.** 이력은 패널 열기 · 전송 성공 · **수신 폴링이 새 메시지를
//    물어왔을 때**만 받는다. 마지막 것이 "화면을 열어 둔 채로 오면 그 자리에서 나타난다"의 근거이고,
//    이미 도는 15초 폴링에 얹혀 있다(`WorkTimerStorePoke.enqueueReceivedMessages`).
//
// ⑤ **이 화면이 나르는 것은 사람이 쓴 문장이다.** 이 파일 어디에도 `print`/`Logger` 를 붙이지 마라.
//    실패 문구도 본문이나 서버 예외 원문을 담지 않는다.
//
// 비동기 관용구는 `performLoadMiniGameBoard`/`WorkTimerStoreFeedback` 을 그대로 따른다:
// 세션 가드 → 세대 캡처 → `withSessionRetry` → 세대 가드, 스키마 부재는 조용히 접기.
// 세대 가드가 없으면 로그아웃 뒤 도착한 응답이 다음 계정 화면에 **앞 사람의 대화**를 그린다.
//
// ── v0.3.30 에서 바뀐 것 (모바일 1차 — 사용자 결정 2026-09-16) ──
//  · **근무 밖에서도 주고받는다.** 서버 send_message 가 not_working/target_not_working 을 지웠다. 그래서 보내기의
//    클라 선게이트(startedAt)도 걷었다 — 서버만 풀고 스토어가 막으면 초록인 채로 아무것도 안 바뀐다(두 겹 게이트).
//    ④의 "폴링을 새로 만들지 않는다"는 그대로다: 근무 밖 수신은 소켓 신호가 **요약 조회**로 받는다(take_pokes 아님).
//  · **보관 24시간.** 창 상단 안내는 상수에서 파생된다(messageHistoryHours).
//  · **읽음은 서버가 판정한다.** 이력은 `message_history_with_reads` 로 받고(없는 서버면 옛 `message_history` 로 접는다),
//    안 읽음 점은 서버 판정(이력·요약 중 더 나중에 띄운 쪽) − 낙관 읽음이다. 규칙은 순수 함수 `MessageUnreadRules` 한 곳.
//    읽음 처리는 **팝오버가 떠 있고 대화 패널이 보이고 그 상대가 골라져 있을 때만** 올린다 — 캐릭터 말풍선으로
//    본 것은 읽음이 아니다(말풍선을 눌러 대화가 열리면 그때 읽음).

@MainActor
extension WorkTimerStore {
    // MARK: 상수

    /// 이력 조회 창(시간). 서버가 1~24 로 접고, 화면의 "24시간이 지난 메시지는 사라져요" 한 줄이 이 값에서 나온다.
    /// 숫자를 문구에 직접 쓰지 마라 — 그러면 값을 바꾼 날 안내만 옛 숫자로 남는다.
    /// v0.3.30: 12 → 24(서버 message_retention_hours() 도 24 — 사용자 결정 2026-09-16). 서버 상한과 같은 값이라
    /// 이보다 키우면 서버가 조용히 24로 접고 안내만 거짓이 된다.
    nonisolated static let messageHistoryHours = MessageNoticeText.historyHours
    /// 한 번에 받아 올 이력 건수. 서버가 1~500 으로 접는다. 26명 규모에서 하루 대화가 이 수를 넘기 어렵고,
    /// 넘으면 **오래된 쪽이 빠진다**(서버가 최신부터 자른다) — 그게 사라지는 규칙과 같은 방향이라 어색하지 않다.
    nonisolated static let messageHistoryLimit = MessageNoticeText.historyLimit
    /// 팝오버를 열 때 요약·이력을 다시 받는 최소 간격(초, v0.3.30). 여닫이마다 두 요청을 내면 무료 플랜 예산을 태운다 —
    /// 그 사이의 변화는 소켓 신호(초인종·읽음)가 메운다. 오목 받은 신청의 60초(GomokuStore.menuInboxThrottleSeconds)와 같은 눈금이다.
    nonisolated static let messageMenuRefreshThrottleSeconds: TimeInterval = 60
    /// 읽음 신호('message_read')와 읽음 처리 성공 뒤의 새로고침을 **한 번으로 모으는 창**(초, v0.3.30 m-fix2 · 부록 B-2).
    ///
    /// 서버는 경계가 커지면 보낸 사람 채널과 **읽은 사람 자신의 채널**에 신호를 보낸다(B-1). 그래서 폰에서 대화 몇 개를 연달아
    /// 읽으면 이 맥에 신호가 몰려 오고, 이 맥이 스스로 읽으면 성공 뒤 새로고침과 **자기 신호의 메아리**가 겹친다 — 창 하나에 모아
    /// 요약(과 보이는 대화의 이력) 한 번으로 갚는다. 1초인 이유: 점이 꺼지는 데 "몇 초 안"이면 충분하고, 메아리는 대개 그 안에 온다.
    ///
    /// ★ m-fix 의 **점이 켜져 있을 때 10초 스로틀**(`messageMenuRefreshUnreadThrottleSeconds`)은 m-fix2 에서 걷었다. 그 예외는
    ///   "다른 기기에서 읽어도 이 맥엔 신호가 없다"를 팝오버 열기로 메우던 것인데, 이제 그 신호가 온다. 남기면 안 읽은 말을 일부러
    ///   남겨 둔 사람이 팝오버를 열 때마다(10초 넘게 벌어지면) 요약·이력 두 건을 내고, 소켓이 끊겨 있던 틈은 조인 직후 따라잡기가
    ///   이미 요약을 받는다. 되살리려는 사람은 V0330MessageReadStoreTests 의 60초 테스트를 먼저 읽어라.
    nonisolated static let messageReadSignalCoalesceSeconds: TimeInterval = 1

    // MARK: 안내 문구 (서버 status 아홉 개의 사람 말 번역)
    //
    // D-base: 문장 자체는 코어 `MessageNoticeText` 로 옮겼다(폰 메시지 탭이 같은 문장을 쓴다). 아래 상수는 그 전달이고, 뜻의 설명은 여기 남는다.
    //
    // **전송 결과를 쓰는 곳은 `messageNotice` 하나뿐**이므로 문구도 여기 산다 — 뷰가 자기 표를 따로 들면
    // 그중 한 벌은 반드시 낡는다(ultraSpentNotice 를 상수에서 파생시킨 것과 같은 규약).

    nonisolated static let messageSentNotice = MessageNoticeText.sent
    nonisolated static let messageNotWorkingNotice = MessageNoticeText.notWorking
    /// 대상이 자리비움일 때. 찌르기의 인라인 문구("자리비움 상태에는 찌를 수 없어요")와 **같은 문장에 동사만 바꿨다** —
    /// 사정이 같으므로 설명도 같아야 하고(두 기능이 같은 일을 다르게 설명하면 사용자는 다른 일로 읽는다),
    /// 동사가 다른 이유는 그쪽 문장을 그대로 쓰면 메시지를 보내려던 사람에게 엉뚱한 동작을 안내하기 때문이다.
    nonisolated static let messageTargetNotWorkingNotice = MessageNoticeText.targetNotWorking
    /// 대상이 집중 모드일 때. **쿨타임이 폐지된 지금 이것이 유일한 수신 거부 수단이다**(v0.2.49) —
    /// `.invalid` 로 접으면 "왜 안 가는지"를 말할 수 있는 문장이 앱에서 사라진다.
    /// 찌르기의 `targetFocusedNotice`("지금 집중 중이에요. 나중에 찔러 주세요")와 **동사만 다르다**.
    nonisolated static let messageTargetFocusedNotice = MessageNoticeText.targetFocused
    /// 서버가 텍스트 난간에 걸었을 때. **길이 문구와 합치면 안 된다** — 못 보내는 이유가 길이라고 읽으면
    /// 사용자는 글자를 줄이고, 줄여도 계속 막힌다(3글자 시절 이모지 안내가 갈라져 있던 것과 같은 근거).
    nonisolated static let messageNotTextNotice = MessageNoticeText.notText
    /// 서버가 메시지 기능을 통째로 내려 둔 구간(점검·사고 대응). "다시 시도"를 말하지 않는다 —
    /// 우리가 올릴 때까지 안 풀리는 상태라, 재시도를 권하면 같은 실패를 반복하게 만든다(제보의 스키마 부재와 같은 판단).
    nonisolated static let messageBlackoutNotice = MessageNoticeText.blackout
    /// 우리가 모르는 실패. **`flood` 도 여기로 접힌다**(위 머리 주석 ③) — 숫자도 카운트다운도 없는 한 문장이다.
    nonisolated static let messageInvalidNotice = MessageNoticeText.invalid
    /// 금칙어 거절(`forbidden_word` — 그룹 개편 G05, group 모드). 그룹 대화방과 같은 글. 글은 입력칸에 남는다.
    nonisolated static let messageForbiddenWordNotice = MessageNoticeText.forbiddenWord
    /// 보낸 사람 정지(`suspended` — 그룹 개편 G05). 그룹 대화방과 같은 글.
    nonisolated static let messageSuspendedNotice = MessageNoticeText.suspended

    /// 길이 초과 안내. 숫자는 **서버가 알려 준 값이 있으면 그것**을, 없으면 클라 상수를 쓴다 —
    /// 둘이 갈리는 날 사용자가 보는 숫자는 실제로 거절한 쪽의 것이어야 한다.
    /// 리터럴을 다시 쓰지 마라(상한을 바꿀 때 문구만 옛 숫자로 남는다).
    nonisolated static func messageTooLongNotice(maxLength: Int? = nil) -> String {
        MessageNoticeText.tooLong(maxLength: maxLength)
    }

    /// 창 상단 한 줄. **사라지는 규칙을 모르면 사용자는 그것을 버그로 읽는다.**
    nonisolated static var messageExpiryNotice: String {
        MessageNoticeText.expiry
    }

    // MARK: 파생값(창이 읽는 것)

    /// 대화 상대별로 묶은 목록(최근 대화순). **왕복을 늘리지 않는다** — `message_history` 한 번으로 받은 것을
    /// 클라에서 나눈다. 상대마다 조회하면 26명 규모에서 요청이 26배가 된다(무료 플랜).
    /// 같은 초 안의 말은 **서버 순서**로 깬다(m-fix F7) — 이력이 읽음 칸을 실어 왔을 때만 그 순서를 안다.
    /// 서버가 아직 모르는 즉시 삽입분(M4)은 그 뒤에 **도착 순서**로 선다(m4-fix). 스토어가 이력을 세울 때와 **같은 두 표**를 넘긴다 —
    /// 한쪽만 넘기면 `messageHistory`(읽음 경계 판정의 자리 순서)와 화면의 순서가 갈린다.
    var messageThreads: [MessageThread] {
        // 확성기 줄(2026-10-30)은 뺀 판으로 묶는다(`visibleMessageHistory` — 계약 C3 한 술어). 배너로 본 말이 대화 목록·열린 대화에 또 서지 않는다.
        MessageThreadBuilder.threads(
            from: visibleMessageHistory,
            serverOrder: messageHistoryReadSnapshot?.serverOrder,
            arrivalOrder: messageReadRuntime.localArrivalOrder
        )
    }

    /// 지금 고른 대화(아무도 안 골랐거나 그 사람과의 대화가 사라졌으면 nil).
    var selectedMessageThread: MessageThread? {
        guard let selectedMessagePeerID else { return nil }
        return messageThreads.first { $0.peerUserID == selectedMessagePeerID }
    }

    /// 안 읽은 것이 있는 상대들(v0.3.30 — M2 의 목록 점·레일 점·메뉴바 점이 이것 하나를 읽는다).
    ///
    /// 서버가 읽음을 알면 **서버 판정**이다: 이력(`isUnread`)과 요약(`message_unread_summary`) 중 **더 나중에 띄운 요청**의
    /// 결과를 쓰고, 그 요청이 모르는 낙관 읽음을 뺀다. 그래서 폰에서 읽으면(요약 total 0) 맥의 점도 사라진다.
    /// 서버가 읽음을 모르면(옛 서버) 옛 규칙 — **받은 것의 마지막 시각 > 내가 그 대화를 마지막으로 연 시각** — 이다.
    /// 내가 보낸 것은 어느 쪽에서도 세지 않는다 — 내 말에 점이 붙으면 그건 아무 정보도 아니다.
    ///
    /// 차단해 걷어낸 상대(`blockHiddenPeerIDs`, v0.3.34)는 뺀다 — 목록에서 사라진 사람의 점이 메뉴바·레일에 남으면 그 점은
    /// 눌러도 갈 곳이 없는 장식이 된다(폰 `MessagesStore` 가 요약·이력을 거르는 것과 같은 판단).
    var unreadMessagePeerIDs: Set<String> {
        // 이력 쪽은 확성기 줄을 뺀 판으로 센다(2026-10-30). 요약 쪽은 필터가 켜져 있으면 확성기 줄을 안 세는 v2 로 받는다
        // (`fetchMessageUnreadSummary` → `MegaphoneBannerStore.fetchUnreadSummary`) — 둘이 같은 줄을 뺀다.
        let unread = MessageUnreadRules.unreadPeerIDs(
            history: visibleMessageHistory,
            historySnapshot: messageHistoryReadSnapshot,
            summary: messageUnreadSummary,
            optimistic: messageOptimisticReads,
            legacyStamps: messageReadStamps
        )
        return blockHiddenPeerIDs.isEmpty ? unread : unread.subtracting(blockHiddenPeerIDs)
    }

    /// 안 읽은 메시지가 하나라도 있는가(메뉴바 점·레일 점의 스위치).
    var hasUnreadMessages: Bool { !unreadMessagePeerIDs.isEmpty }

    /// 화면 머리에 쓸 상대 이름. **세 곳을 차례로 본다** — 한 번도 대화한 적 없는 사람을 콕찌르기 목록에서
    /// 처음 누른 경우가 그 셋이 다 필요한 이유다(그때는 이력에 그 사람 행이 한 줄도 없다).
    ///   ① 이력(이 사람과 주고받은 것이 있으면 그 이름이 가장 최신이다 — 별명을 바꿔도 따라간다)
    ///   ② 콕찌르기 목록(말풍선 버튼을 누른 그 행. 이 화면의 유일한 진입문이라 거의 언제나 있다)
    ///   ③ 수신 큐/마지막 표시분(캐릭터 말풍선을 눌러 들어온 경우 — 그때는 목록을 안 지나왔을 수 있다)
    /// 새 저장 프로퍼티를 만들지 않는 것이 요점이다: 이름을 따로 들면 그 값과 서버 이름이 언젠가 갈린다.
    var selectedMessagePeerName: String? {
        guard let id = selectedMessagePeerID else { return nil }
        if let thread = messageThreads.first(where: { $0.peerUserID == id }) { return thread.peerName }
        if let entry = pokeDirectory.first(where: { $0.userID == id }) { return entry.name }
        if let last = lastShownMessage, last.fromUserID == id { return last.fromName }
        return receivedMessages.first { $0.fromUserID == id }?.fromName
    }

    /// 대화 머리에 쓸 상대의 상태메시지(v0.3.51). **콕찌르기 목록 한 곳**에서만 온다 — 이력 행(message_history)은 상태를
    /// 싣지 않는다(서버 함수를 안 건드렸다). 목록은 팝오버가 열려 있는 동안 30초마다 다시 받으므로 상대가 바꾼 상태가 그 주기로 따라온다.
    /// 차단·숨김으로 목록에서 빠진 사람은 nil 이다(서버가 그 사람을 명부에서 뺀다 — 상태도 같이 사라진다).
    /// 새 저장 프로퍼티를 만들지 않는 이유는 이름과 같다: 따로 들면 서버 값과 언젠가 갈린다.
    var selectedMessagePeerStatusMessage: String? {
        guard let id = selectedMessagePeerID else { return nil }
        return pokeDirectory.first { $0.userID == id }?.statusMessage
    }

    /// 대화 상대가 집중 중인가(2026-11-03 — 대화 머리의 '집중 중' 표시). 상태메시지와 **같은 한 곳**(명부)에서 온다 — 명부는 대화 화면에
    /// 있는 동안에도 30초마다 다시 받는다(`refreshPokeDirectoryIfVisible`). 명부가 모르면 false(모름 = 막지 않는다).
    var selectedMessagePeerIsFocused: Bool {
        guard let id = selectedMessagePeerID else { return false }
        return isPeerFocused(id)
    }

    /// 지금 고른 상대에게 **집중 모드 때문에** 못 보내는 사유(nil = 집중은 막지 않는다 · 2026-11-03 대표 요청 5·6).
    /// `canSendMessageNow` · `canSendStickerNow` · `sendMessage` 본체 · [보내기]/이모티콘 툴팁 · 입력칸 위 안내줄이 전부 이것 하나를 본다 —
    /// 규칙은 `focusSendBlock(to:)`(찌르기와 같은 함수)이다.
    ///
    /// 그룹 개편(계약 판 1 §2-2 MS-03 · §13-7 맥 Q36): 집중이 막지 않아도 **지난 1:1 대화 읽기만**(`.readOnly` · `.peerDeleted`)이면
    /// 같은 값으로 막는다 — 같은 문(입력칸 · [보내기] · 이모티콘 · 사진 · 본체 가드) · 같은 안내줄을 쓰게(`messageSendBlock(to:)`).
    var messageFocusBlock: FocusSendBlock? {
        messageSendBlock(to: selectedMessagePeerID)
    }

    /// 메시지 쪽 막힘 한 곳: 집중(찌르기와 같은 `focusSendBlock`) → 탈퇴한 상대 → 읽기만. 찌르기는 이 함수를 부르지 않는다.
    func messageSendBlock(to userID: String?) -> FocusSendBlock? {
        if let focus = focusSendBlock(to: userID) { return focus }
        return userID.flatMap(messagePeerReadOnlyBlock(_:))
    }

    /// 이 상대와의 1:1 이 읽기만인가(계약 §13-7) — 이력에서 **서버가 칸을 실어 준 가장 최근 줄**이 정한다(안드로이드 판 10 과 같은 규칙).
    /// 줄은 메시지와 **찌르기 둘 다**다(골든 2부 — 상대의 마지막 줄이 찌르기면 메시지 줄만 보던 판정이 그 줄을 놓쳤다).
    /// 칸이 없는 줄(옛 서버 · 방금 보낸 줄 · 소비한 줄)은 건너뛰고, 그런 줄뿐이면 nil(= 보낼 수 있음 — legacy 화면 그대로).
    /// G05 뒤 legacy 는 can_send=true · peer_deleted=false 중립값이라 역시 nil 이다.
    func messagePeerReadOnlyBlock(_ userID: String) -> FocusSendBlock? {
        let message = messageHistory.last(where: { $0.peerUserID == userID && ($0.canSend != nil || $0.peerDeleted != nil) })
        let poke = messagePokeLog.last(where: { $0.peerUserID == userID && ($0.canSend != nil || $0.peerDeleted != nil) })
        let flags: (canSend: Bool?, peerDeleted: Bool?)
        switch (message, poke) {
        case (nil, nil): return nil
        case let (m?, nil): flags = (m.canSend, m.peerDeleted)
        case let (nil, p?): flags = (p.canSend, p.peerDeleted)
        case let (m?, p?):
            // 같은 초면 메시지 쪽(한 응답 안의 값은 상대마다 같다 — 서버가 reach__can 을 한 번 센다).
            flags = p.createdAt > m.createdAt ? (p.canSend, p.peerDeleted) : (m.canSend, m.peerDeleted)
        }
        if flags.peerDeleted == true { return .peerDeleted }
        return flags.canSend == false ? .readOnly : nil
    }

    /// 같은 세 곳에서 오는 아바타(없으면 nil — 그때는 이니셜 원이 그려진다).
    var selectedMessagePeerAvatarURL: URL? {
        guard let id = selectedMessagePeerID else { return nil }
        if let thread = messageThreads.first(where: { $0.peerUserID == id }), let url = thread.peerAvatarURL {
            return url
        }
        return pokeDirectory.first { $0.userID == id }?.avatarURL
    }

    /// 지금 입력칸에 있는 글의 길이(코드포인트 — 서버와 같은 눈금).
    var messageDraftLength: Int { MessageBody.length(messageDraft) }

    /// 지금 [보내기]를 누를 수 있는가.
    ///
    /// **쿨타임은 여기 없다**(위 머리 주석 ①). 판정은 넷이다: 왕복 중이 아니고 · 상대를 골랐고 · 집중이 막지 않고(2026-11-03) ·
    /// 본문이 서버 경계 안이다. 근무중 여부는 **여기서 보지 않는다** — v0.3.30 부터 서버도 보지 않는다
    /// (옛 서버가 `not_working` 으로 답하면 전송 시 안내가 말한다).
    var canSendMessageNow: Bool {
        guard !isSendingMessage, selectedMessagePeerID != nil, messageFocusBlock == nil else { return false }
        if case .ok = MessageBody.validate(messageDraft) { return true }
        return false
    }

    // MARK: 패널 열고 닫기

    /// **이 기능의 공개 진입점.** 콕찌르기 목록의 말풍선 버튼과 캐릭터의 도착 말풍선이 부르는 단 하나의 문이다.
    ///
    /// - Parameters:
    ///   - peer: 이 화면의 상대. **옵셔널이 아니다**(2026-09-11 지적 — "애초에 대화상대를 고르지 않고
    ///     대화창에 진입할 수가 없어야되잖아"). 이 화면의 계약은 **상대는 들어올 때 정해지고 나갈 때까지
    ///     바뀌지 않는다** 하나이고, 그 "들어올 때"가 이 인자다. `String?` 이던 v0.2.50 까지는 nil 로 들어와
    ///     "대화 상대를 고르지 않았어요" 화면이 뜰 수 있었다.
    ///     **`String?` 으로 되돌리지 마라** — `String` 은 `String?` 로 암묵 승격되므로 넓혀도 호출부가 전부
    ///     그대로 컴파일돼 아무도 눈치채지 못한다(그래서 V0251MessagePeerTests 가 이 시그니처를 소스로 못 박는다).
    ///     빈 문자열은 **조용히 무시한다**. `assertionFailure` 로 막으면 디버그에선 멈추고 릴리스에선 지나가
    ///     두 빌드가 다르게 동작한다 — 상대 없는 요청은 크래시로 갚을 일이 아니라 그냥 안 여는 일이다.
    ///   - origin: [뒤로]가 돌아갈 곳. 기본은 콕찌르기 목록이다.
    ///
    /// ★ **팝오버를 닫지 않는다**(v0.2.50 에서 바뀐 지점). 창이던 시절에는 `WindowTopAnchor.dismissMenuPopover()`
    ///   가 여기 있었다 — 팝오버 위에 창을 띄우는 동작이었으니까. 지금은 팝오버 **안에서 화면이 바뀌는 것**이라,
    ///   닫으면 사용자가 방금 연 화면이 그 자리에서 사라진다. 미니게임·설정은 여전히 별도 창이므로 그쪽 호출은
    ///   그대로 남아 있다(이 파일에서 지운 것이 그쪽까지 지운 것으로 읽히면 안 된다).
    ///
    /// 다른 하위 패널과 **상호 배타**다(리그·토큰 보드·콕찌르기·내 기록·울트라·제보·캐릭터·상점·미션). 순서가 뜻이다:
    /// 울트라는 되살림 없이 닫고(`closeUltraPanelForAnotherScreen` — v0.3.56; 예전 `closeUltraPanel()` 은 origin 이 .poke 면
    /// 콕찌르기 목록을 되살렸다), 목록을 내리는 줄은 그래도 그 뒤에 온다(순서가 바뀌어도 깃발이 하나로 끝나게).
    func openMessagePanel(peer: String, from origin: MessagePanelOrigin = .poke) {
        // 빈 id 는 **아무 상태도 세우기 전에** 돌려보낸다. 이 가드를 아래로 내리지 마라 — origin 이나 패널 깃발을
        // 먼저 세우고 나가면 그 상태가 곧 "상대 없는 대화 화면"이다.
        guard !peer.isEmpty else { return }
        // 팝오버가 닫힌 동안 연 대화(캐릭터 말풍선)는 곧 열릴 팝오버의 '5분 뒤 홈으로'가 닫지 않는다(맥 셋째 판 §3 h2 · h6).
        keepPanelOpenedWhileMenuClosed()
        messagePanelOrigin = origin
        isMessagePanelVisible = true
        isLeaderboardVisible = false
        closeTokenBoard()
        closeUltraPanelForAnotherScreen()
        closeFeedbackPanel()
        closeCharacterPanel()
        closeShopPanel()
        closeMissionPanel()
        closeGroupPanel()
        isInsightsPanelVisible = false
        // ★ `closePokePanel()` 이 아니라 깃발 한 줄이다(울트라 배지 탭이 세운 규약 — blocker UI-2).
        //   그 함수는 `lastShownMessage` 를 죽이는데, 말풍선 버튼을 누른 것은 '그 알림을 봤다'가 아니다.
        //   take_pokes 는 서버 원자 소비라 그렇게 지운 글자는 복구할 길이 없다.
        isPokePanelVisible = false
        // 다른 사람에 대해 열어 둔 신고·차단 시트는 이 대화의 것이 아니다(v0.3.34 수리). 대화 패널은 시트를 대화보다 먼저 그려서,
        // 남겨 두면 A 에 대한 "A 님을 차단할까요?"가 B 와의 대화 자리에 선다. 같은 사람이면 쓰던 시트를 그대로 둔다(같은 대화다).
        if let sheet = blockReportSheet(on: .message), sheet.target.peerID != peer {
            dismissBlockReportSheet(on: .message)
        }
        // [이전 대화 더 보기](2026-11-11)의 숨김(함수 없는 서버)은 여기서 "모름"으로 되돌린다 — 숨김을 영구히 들면 db push 가 끝난 뒤에도
        // 재시작 전까지 버튼이 안 선다. 서버를 부르지는 않는다(버튼을 눌러야 묻는다 — WorkTimerStoreMessageOlder 머리 ②).
        rearmOlderMessagesAvailability()
        // 상대를 정하는 자리는 **앱 전체에서 이 한 줄뿐이다.** 이후 어떤 응답·수신 폴링·전송 성공도 이 값을
        // 바꾸지 않는다(performLoadMessageHistory 의 "다시 넣지 마라" 주석, V0251MessagePeerTests 의 소스 계약).
        selectMessagePeer(peer)
        // 사진(2026-11-11 — 맥 0.3.86): 대화를 **사람이 열었을 때** 그 대화의 사진 칸을 한 번 묻는다(24시간 머리 줄에는 사진 칸이 없다).
        // 닫힌 문 · 함수 없음 숨김도 여기서 되돌린다. 팝오버 열기 · 폴링 · 전송은 이 문을 안 지난다(WorkTimerStoreMessagePhotos 머리 ②).
        armMessagePhotoMeta(for: peer)
        // 앞서 다른 사람에 대해 선 차단·신고 결과 한 줄은 이 대화의 것이 아니다(v0.3.34 — 메시지 결과 문구와 같은 규약).
        clearBlockReportNotice(on: .message)
        // 첫 프레임부터 빈 자리에 "불러오는 중…"이 뜨게 한다(제보 목록과 같은 규약).
        // **세션이 있을 때만** 세운다 — 로그인 전이면 아래 로드가 세션 가드에서 조용히 되돌아가는데,
        // 그때 이 깃발을 세워 두면 아무도 내려 주지 않아 화면이 영영 "불러오는 중…"에 갇힌다.
        if session != nil, !messageHistoryLoaded { messageHistoryLoading = true }
        loadMessageHistory()
    }

    /// 캐릭터 머리 위 도착 말풍선이 나르는 **보낸이 id**(모르면 nil). CheckApp 의 말풍선 배선이 읽는다.
    ///
    /// 표시 직후 그 한 건은 큐에서 `lastShownMessage` 로 옮겨지므로 그쪽을 먼저 보고, 아직 안 옮겨졌으면
    /// 큐의 맨 앞(`currentMessage`)을 본다 — v0.2.50 배선이 쓰던 순서 그대로다(이번에 바꾼 것은 nil 의 행방뿐이다).
    /// **nil 이 나오는 길이 실제로 있다**: 보낸이 id 를 안 싣던 옛 행(`ReceivedMessage.fromUserID` 는 하위호환으로
    /// 옵셔널이다), 그리고 말풍선이 떠 있는 사이 `lastShownMessage` 가 소비·만료되고 큐도 빈 경우.
    /// 빈 문자열도 nil 로 접는다 — 그대로 넘기면 `openMessagePanel` 이 조용히 무시해 말풍선이 "눌러도 아무 일 없음"이 된다.
    var arrivalBubbleSenderID: String? {
        guard let peer = lastShownMessage?.fromUserID ?? currentMessage?.fromUserID, !peer.isEmpty else {
            return nil
        }
        return peer
    }

    /// 보낸이를 모르는 도착 말풍선을 눌렀을 때의 갈음 — 대화 패널 대신 **콕찌르기 목록**을 연다(2026-09-11 지적).
    ///
    /// 대화 패널은 상대 없이 열 수 없으므로 사용자가 목록에서 그 사람 행의 말풍선을 눌러 들어가게 한다.
    /// **토글이 아니다** — 이미 목록이 떠 있는데 `togglePokePanel()` 을 그대로 부르면 목록이 닫히고,
    /// 그 길의 `closePokePanel()` 이 방금 뜬 `lastShownMessage` 를 소비한다(take_pokes 는 서버 원자 소비라
    /// 그 글자는 복구할 길이 없다). 이 가드를 지우면 말풍선 두 번 탭이 목록을 닫고 메시지를 버린다.
    func openPokeListToPickAPeer() {
        // 닫힌 동안 연 목록도 같다(이미 떠 있던 목록이 홈으로 닫히지 않게 — 가드보다 앞).
        keepPanelOpenedWhileMenuClosed()
        guard !isPokePanelVisible else { return }
        togglePokePanel()
    }

    /// 대화 패널을 닫는 **유일한** 경로(멱등). [뒤로]와 다른 패널을 여는 다섯 자리가 전부 여기를 지난다.
    ///
    /// 들어온 곳으로 되돌린다 — 콕찌르기에서 들어왔으면 그 목록으로(다른 사람과 얘기하려면 거기서 다시 고른다),
    /// 캐릭터 말풍선에서 들어왔으면 홈(팀 목록)으로. 후자를 콕찌르기로 보내면 가 본 적 없는 화면으로
    /// '돌아가게' 된다(울트라 패널의 `ultraPanelOrigin` 이 세운 규약 그대로다).
    ///
    /// **초안은 지우지 않는다** — 쓰다 만 말이 화면을 잘못 바꿨다고 사라지면 사용자는 그 말을 다시 못 쓴다.
    /// 초안이 사라지는 자리는 전송 성공과 **상대 바꾸기** 둘뿐이다(`selectMessagePeer`).
    func closeMessagePanel() {
        guard isMessagePanelVisible else {
            // 이미 닫혀 있으면 origin 도 건드리지 않는다 — 다른 패널 토글이 부를 때 진입 맥락을 지우면
            // 다음에 열린 대화의 [뒤로]가 엉뚱한 곳으로 간다(closeUltraPanel 과 같은 가드).
            return
        }
        isMessagePanelVisible = false
        // 전송 결과 문구는 이 화면의 것이다. 남기면 콕찌르기 목록 안내줄에 "메시지를 보냈어요"가 떠 있다.
        if messageNotice != nil { messageNotice = nil }
        // 이전 대화(2026-11-11 — 30일)는 이 화면을 떠나면 비운다. 가장 사적인 표면이고, 차단(`hideBlockedPeer`)도 이 문을 지난다.
        clearOlderMessages()
        // 사진(2026-11-11)도 이 화면의 것이다 — 사진 칸 · 고른 사진 · 크게 보기를 걷는다(그림 캐시는 경로 열쇠라 남는다 — 로그아웃이 지운다).
        clearMessagePhotoConversation()
        // 반응(맥 0.4.6)도 이 화면의 것이다 — 받아 둔 칩 · 고르개 · 날아가던 읽기를 버린다.
        clearMessageReactions()
        // 신고·차단 시트(v0.3.34)도 이 화면의 것이다 — 떠나면 걷는다(레일 · [뒤로] · 다른 패널이 전부 이 문을 지난다).
        // 남기면 다음에 연 **다른 사람의 대화** 자리에 앞사람 시트가 선다(수리 전 실측). 보내던 신고는 결과 한 줄로 돌아온다.
        dismissBlockReportSheet(on: .message)
        switch messagePanelOrigin {
        case .poke, .profile(.poke):
            // `togglePokePanel()` 이 아니라 직접 세운다 — 그 토글은 열려 있으면 closePokePanel() 을 타서
            // 아직 안 본 메시지를 소비한다(closeUltraPanel 이 같은 이유로 같은 모양을 쓴다).
            isPokePanelVisible = true
            loadPokeDirectory()
        case .overlay, .profile(.home), .profile(.group):
            // 깃발만 내린다. 그룹 설정 · 대화방 되살림은 [뒤로] 전용 `backFromMessagePanel` 몫이다(2026-12-05 인계 4-1) —
            // 이 문은 다른 패널을 여는 함수들이 **자기 깃발을 세운 뒤** 부르는 곳이라, 여기서 그룹 화면을 열면 방금 선 패널이 내려간다.
            break
        }
        messagePanelOrigin = .poke
    }

    /// 대화 상대를 고른다(왼쪽 목록의 행 · 진입점의 인자 · 전송 성공 뒤 자리 유지).
    ///
    /// 고르는 순간 **읽음으로 친다** — 대화를 열어 놓고도 점이 남아 있으면 그 점은 아무 뜻도 없는 장식이 된다.
    /// 초안은 상대를 바꿀 때 **비운다**: 앞사람에게 쓰던 말이 뒷사람 칸에 남아 나가면 그게 곧 사고다
    /// (3글자 시절 인라인 작성기가 지키던 규약 그대로다 — 200자가 된 지금 사고의 값만 커졌다).
    func selectMessagePeer(_ peerUserID: String?) {
        guard selectedMessagePeerID != peerUserID else {
            // 같은 사람을 다시 골라도 읽음 도장은 새로 찍는다(그 사이 새 말이 왔을 수 있다).
            if let peerUserID { messageReadStamps[peerUserID] = clock() }
            evaluateMessageReadMarking()
            return
        }
        selectedMessagePeerID = peerUserID
        messageDraft = ""
        // 앞사람과의 반응(맥 0.4.6)은 뒷사람 대화의 것이 아니다.
        clearMessageReactions()
        // 앞사람과의 이전 대화(2026-11-11)는 뒷사람 화면의 것이 아니다 — 비우고 날아가던 조회도 버린다.
        clearOlderMessages()
        // 앞사람에게서 받은 전송 결과 문구도 함께 내린다 — 다른 대화 위에 남으면 무엇에 대한 말인지 알 수 없다.
        if messageNotice != nil { messageNotice = nil }
        if let peerUserID { messageReadStamps[peerUserID] = clock() }
        // 서버가 읽음을 알면 여기서 서버 경계를 올린다(v0.3.30). 판정(팝오버·패널·상대·서버 기준 안 읽음)은 그 함수 하나에 있다 —
        // 위 도장은 옛 서버용이라 서버 경계와 따로 산다.
        evaluateMessageReadMarking()
    }

    // MARK: 이력

    /// 이력을 로드한다(Task 발사). **패널 열기 · 전송 성공 · 수신 도착에서만 부른다.**
    /// [새로고침] 버튼은 없다 — 최신을 보는 길은 "[뒤로] 뒤 다시 말풍선"과 수신 도착 자동 갱신 둘이다.
    func loadMessageHistory() {
        Task { @MainActor in await performLoadMessageHistory() }
    }

    /// 수신(take_pokes drain)이 새 메시지를 물어왔을 때의 갱신(`enqueueReceivedMessages`·`receiveConsumedMessages` 가 부른다).
    ///
    /// v0.3.30 m-fix(F2): **메시지 활동 새로고침**이다 — 안 읽음 요약 1회 + 대화가 팝오버에 보이면 이력 1회.
    /// 근무 중인 맥은 초인종을 take_pokes 로 소비하고 말풍선으로 띄우는데, 말풍선으로 본 것은 읽음이 아니다(M1.8).
    /// 여기서 요약을 안 받으면 서버는 "안 읽음"이라 말하는데 메뉴바·레일·목록 점이 꺼진 채다(이력만 받던 v0.2.49~ 의 틈).
    ///
    /// **이력은 여전히 볼 사람이 있을 때만** 받는다(대화 화면이 떠 있을 수 있음 — `isMessageConversationOnScreen`, 부르는 순간 판정).
    /// 패널 깃발은 팝오버를 닫아도 안 내려가므로 깃발만 보면 닫힌 팝오버에도 이력 조회가 붙는다(v0.2.50).
    /// 건너뛴 이력은 "낡음"으로 적혀 대화가 보이는 채로 팝오버를 다시 열 때 받는다(F1). 폴링이 아니다 — 도착 1건당 1회다.
    func refreshMessageHistoryOnArrival() {
        guard session != nil else { return }
        requestMessageActivityRefresh()
    }

    /// `message_history_with_reads`(없는 서버면 `message_history`)를 받아 반영한다.
    ///
    /// 서버는 오래된 것부터 준다고 약속하지만 **정렬을 다시 세운다** — 순서가 곧 사용자가 읽는 순서라
    /// 서버 정렬을 신뢰하지 않는 것이 이 저장소의 규약이다(sortedForPokeDisplay·제보 목록과 같은 근거).
    /// 다만 **서버가 준 순서는 따로 적어 둔다**(`MessageHistoryReadSnapshot.serverOrder`, v0.3.30): 화면 정렬 키인
    /// `createdAt` 은 초 단위라 같은 초 안의 선후를 모르고, "마지막으로 받은 메시지"(읽음 경계)를 고르는 판정은
    /// 그 선후를 틀리면 영영 안 꺼지는 점을 만든다.
    func performLoadMessageHistory() async {
        guard session != nil else { return }
        let generation = sessionGeneration
        // 요청을 **띄우는 순간**의 일련번호(v0.3.30). 응답 도착 순서가 아니라 요청 순서가 서버 상태의 순서다 —
        // 늦게 도착한 옛 응답이 새 응답을 덮지 않게 하고, 요약과 어느 쪽이 더 최신인지 가르는 근거다.
        let serial = messageReadRuntime.nextHistorySerial()
        if !messageHistoryLoading { messageHistoryLoading = true }
        if messageHistoryFailed { messageHistoryFailed = false }
        defer { if generation == sessionGeneration, messageHistoryLoading { messageHistoryLoading = false } }
        do {
            // v0.3.65: 찌르기 기록까지 한 왕복으로 받는다(`message_history_with_pokes` — 없는 서버면 예전 두 단계로 접는다).
            let conversation = try await withSessionRetry { activeSession in
                try await fetchConversationHistory(accessToken: activeSession.accessToken)
            }
            let loaded = conversation.history
            // 세대가 갈렸으면 이 응답은 앞 계정의 것이다 — 그대로 대입하면 새 계정 화면에 남의 대화가 그려진다.
            guard generation == sessionGeneration else { return }
            // 더 나중에 띄운 조회가 이미 반영됐다 — 이 응답은 그보다 낡은 서버 상태다(읽음 1 이 되살아나면 안 된다).
            guard serial > messageReadRuntime.lastAppliedHistorySerial else { return }
            messageReadRuntime.lastAppliedHistorySerial = serial
            // 이 조회가 "낡음" 표시보다 나중에 띄워졌으면 그 계기를 반영했다(F1).
            messageReadRuntime.clearHistoryStale(appliedSerial: serial)
            // 즉시 삽입(v0.3.31 M4)한 도착분 중 **이 조회보다 나중에 넣은 것**은 남긴다. 넣기 전에 띄운 조회는 그 말을 모를 수 있다 —
            // 그 응답이 판을 통째로 갈면 방금 그려진 말이 사라졌다가 다음 조회에 되살아난다(0.3.29 대조군 c4 의 "늦게 온 옛 이력").
            // 서버 값이 이기는 것은 **그 말을 아는** 조회다: 같은 id 가 응답에 있으면 서버 행이, 넣은 뒤에 띄운 조회에 없으면(보관 창 밖) 서버가 이긴다.
            let kept = messageReadRuntime.survivingLocalArrivals(
                historySerial: serial, current: messageHistory, server: loaded.entries
            )
            // 전송 성공 응답으로 세운 내 말(2026-10-30 안정화)도 같은 자리에서 판정한다. 규칙이 도착분보다 **길다**:
            // 그 id 를 실은 응답이 (세운 뒤에 띄운 것으로) 올 때까지, 또는 60초까지 남긴다(`survivingConfirmedSentRows`).
            // 전송 **전에** 띄운 이력이 늦게 와 이 판을 갈아도 방금 보낸 말풍선이 사라졌다 다시 나타나지 않는다.
            let keptSent = messageReadRuntime.survivingConfirmedSentRows(
                historySerial: serial, current: messageHistory, server: loaded.entries, now: clock()
            )
            // 같은 초의 동률은 서버 순서로 깬다(F7). 읽음 칸이 없는 옛 서버는 id 로(예전 그대로).
            // 남긴 즉시 삽입분은 서버가 모르는 말이라 그 뒤에 **도착 순서**로 선다(m4-fix — 위 정리 뒤라 표에는 남긴 것만 있다).
            let sorted = (loaded.entries + kept + keptSent).sortedForMessageHistory(
                serverOrder: loaded.hasReadReceipts ? loaded.serverOrder : nil,
                arrivalOrder: messageReadRuntime.localArrivalOrder
            )
            // 이전 대화(2026-11-11)를 펼쳐 둔 채 24시간 경계가 움직였으면, 새 판에서 빠진 옛 줄을 지난 쪽 끝으로 옮긴다
            // (안 옮기면 지난 쪽과 새 판 사이가 빈다). 쪽을 한 번도 안 받았으면 아무것도 안 한다 — 이 판(`messageHistory`)은 그대로다.
            // 앞 판은 **화면이 보던 판**(`visibleMessageHistory`)으로 넘긴다 — 날것을 넘기면 받은 확성기 줄이 24시간을 넘는 순간
            // 지난 쪽으로 옮겨져 메시지 말풍선으로 선다(확성기는 메시지함 밖이다).
            carryOlderMessagesAcrossHeadSlide(previousHead: visibleMessageHistory, nextHead: sorted)
            if messageHistory != sorted { messageHistory = sorted }
            // 열린 대화의 머리에 사진 칸을 모르는 줄이 생겼으면 한 번 묻는다(2026-11-11 — 합쳐서 · 하나씩만 · 이 맥이 보낸 말은 빼고).
            noteMessageHeadChangedForPhotos()
            // 📢 로 시작하는데 아직 판정 못 한 줄(2026-10-30 — 계약 C3 경합)은 배너 목록을 한 번 받아 본 뒤 거른다. 그동안은 붙든다
            // (`visibleMessageHistory`) — 접두만 보고 숨기지 않고, 확인이 실패하면 메시지로 돌아온다.
            verifyMegaphoneCandidatesIfNeeded()
            applyMessageHistoryReadCapability(loaded, serial: serial)
            // 찌르기 기록(v0.3.65)도 **같은 응답**으로 바꾼다 — 읽음 판정(아래 evaluate) 앞이어야 방금 온 찌르기가 경계에 든다.
            applyMessagePokeLog(conversation, serial: serial)
            if !messageHistoryLoaded { messageHistoryLoaded = true }
            if messageHistoryFailed { messageHistoryFailed = false }
            // 새 이력이 왔다 — 지금 보이는 대화에 서버 기준 안 읽은 말이 있으면 읽음으로 올린다(새 메시지 도착 포함).
            evaluateMessageReadMarking()
            // 〔맥 0.4.6 반응〕 열린 대화의 이력이 올 때마다 최근 100개의 반응을 읽는다(계약 §3-2 — 문이 닫혀 있으면 요청 0).
            scheduleOpenMessageReactionsRefresh()
            // ★★ **이 응답으로 대화 상대를 바꾸지 마라. 아래 코드를 다시 넣지 마라.** (2026-09-11 지적)
            //
            //   v0.2.50 까지 여기 이런 두 갈래가 있었다:
            //       if let selected = selectedMessagePeerID, !sorted.contains(where: { $0.peerUserID == selected }) {
            //           selectedMessagePeerID = nil                                    // ← ①
            //       } else if selectedMessagePeerID == nil {
            //           selectMessagePeer(MessageThreadBuilder.threads(from: sorted).first?.peerUserID)  // ← ②
            //       }
            //
            //   ① 이 줄이 사용자가 본 버그다: "특정 사람의 프로필에 있는 대화 버튼을 눌러서 진입하는건데
            //     대화 상대를 고르지 않았다고 떠. 애초에 대화상대를 고르지 않고 대화창에 진입할 수가
            //     없어야되잖아." — **한 번도 대화한 적 없는 사람**은 이력에 행이 한 줄도 없으므로 조건이
            //     언제나 참이고, 진입 직후 첫 왕복이 끝나는 순간 선택이 지워져 화면이
            //     "대화 상대를 고르지 않았어요"로 갈아엎힌다. 즉 **처음 말 거는 모든 사람**에게서 재현된다.
            //     원래 의도였던 '12시간 경과로 대화가 사라짐'조차 이 처리는 옳지 않다: 보던 대화가 만료되면
            //     화면을 통째로 바꿀 것이 아니라 그 자리에서 "아직 주고받은 메시지가 없어요"로 비어야 한다
            //     (뷰의 `MessagePanelEmptyMessage` 가 hasPeer=true 로 이미 그 문장을 갖고 있다 — 고칠 것이 없다).
            //
            //   ② 자동 선택도 함께 걷었다. v0.2.50 에 왼쪽 대화 목록이 사라지면서 이 화면은 **한 사람짜리**가
            //     됐는데, 이 줄이 살아 있으면 **응답이 도착하는 순간** 가장 최근 대화가 대신 열린다 — 누른 사람과
            //     화면에 뜬 사람이 다를 수 있다는 뜻이고, 그건 메시지 화면에서 가장 나쁜 종류의 버그다.
            //     2026-09-11 사용자 재확인: "대화 상대를 매번 새롭게 선택하는게 아니라. 만약에 다른사람한테
            //     보내고 싶으면 나와서 그 다른사람 옆에 있는 대화창을 눌러서 진입하면 되는거야."
            //     v0.2.51 부터 진입점 `openMessagePanel(peer:)` 의 인자가 `String` 이라 "선택이 nil 인 채로 이
            //     응답에 도착하는" 정상 경로는 없다. 그래서 ② 는 **죽은 가지라 무해해 보여 되돌아오기 쉬운 자리**다 —
            //     살아나는 순간, 그 nil 이 어디서 오든 응답이 상대를 고른다.
            //
            //   그래서 **선택을 사용자 조작 없이 바꾸는 자리는 이 앱에 하나도 없다.** 남은 것은 두 곳뿐이다:
            //   사용자가 고르는 `selectMessagePeer(_:)` 와, 계정이 갈릴 때 비우는 `clearPersistedSession()`.
            //   서버 응답(빈 이력·만료·실패·늦게 온 앞 계정 응답)과 수신 폴링 갱신, 전송 성공은 전부
            //   **선택을 읽기만 한다**. 되돌리려는 사람은 V0251MessagePeerTests 를 먼저 읽어라 — 런타임 테스트가
            //   응답의 각 얼굴을 재고, 소스 계약 테스트가 이 함수 본문에 선택 대입도 `selectMessagePeer(` 호출도
            //   없음을 본다(대입 개수만 세면 ② 처럼 문을 **부르는** 재유입은 초록으로 지나간다 — 실측).
        } catch {
            if case .cancelled = classifyAuthError(error) { return }
            guard generation == sessionGeneration else { return }
            if case SupabaseWorkServiceError.databaseSchemaMissing = error {
                // 마이그레이션 전 창(브루 배포가 db push 보다 앞선 경우): 실패가 아니라 '아직 함수가 없다'.
                // 빈 이력으로 조용히 접는다 — 실패 문구와 [다시 시도] 는 **사용자가 고칠 수 있는 일**에만 쓴다
                // (제보 목록이 세운 관례). 그 며칠 동안 모두가 빨간 화면을 보면 그건 우리 배포 순서의 값이다.
                if !messageHistoryLoaded { messageHistoryLoaded = true }
                // 두 함수가 다 없는 서버다 — 읽음도 모른다(1 을 그리지 않는다).
                if messageReadReceiptsAvailable { messageReadReceiptsAvailable = false }
                // 찌르기 기록도 모른다(v0.3.65 — 셋 다 없는 서버).
                applyMessagePokeLog(MessageConversationLoad(history: MessageHistoryLoad(entries: [], hasReadReceipts: false), pokes: nil), serial: serial)
                // 받을 이력이 없는 서버다 — 낡음 표시를 붙들고 있으면 열 때마다 헛조회한다.
                // 이것은 실패가 아니라 "받을 것이 없다"는 답이라 아래 실패 가지의 우회 소진과 다르다: 소진은 같은 계기로 한 번 더
                // 막을 뿐이고, 지우기는 표시 자체를 내린다(m-reverify R8 — 이 줄이 없으면 여닫을 때마다 헛조회 세 건).
                messageReadRuntime.clearHistoryStale(appliedSerial: serial)
            } else {
                // 5xx·네트워크 — 낡음 표시는 **남긴다**(아직 못 받았다). 대신 이 조회가 그 표시보다 나중에 띄운 것이면 그 표시로는
                // 스로틀을 다시 우회하지 않는다(m-fix2 · m-reverify R3). 안 막으면 장애 동안 여닫이마다 요약·이력 두 건이 나간다.
                // 다음 계기(새 신호)나 60초 스로틀, 화면의 [다시 시도]가 다시 받는다.
                messageReadRuntime.noteHistoryFailed(serial: serial)
                if !messageHistoryFailed { messageHistoryFailed = true }
            }
        }
    }

    /// 읽음 칸이 붙은 이력을 먼저 부르고, **그 함수가 없는 서버**(404 / PGRST202)면 옛 `message_history` 로 접는다.
    ///
    /// 폴백을 캐시하지 않는다(takePokes 의 옛 모양 재호출과 같은 판단): 메뉴바 앱은 몇 주씩 살아 있고 db push 는 그 사이
    /// 언제든 끝난다 — 한 번 옛 서버로 판정해 눌러앉으면 서버가 고쳐진 뒤에도 재시작 전까지 읽음 표시가 영영 안 뜬다.
    /// 그 대가는 옛 서버 창에서 이력 조회 1회당 요청 2건이고, 이력은 이벤트로만 부르므로 작다.
    func fetchMessageHistoryPreferringReads(accessToken: String) async throws -> MessageHistoryLoad {
        do {
            let entries = try await service.fetchMessageHistoryWithReads(
                accessToken: accessToken,
                hours: Self.messageHistoryHours,
                limit: Self.messageHistoryLimit
            )
            return MessageHistoryLoad(entries: entries, hasReadReceipts: true)
        } catch let error as SupabaseWorkServiceError where Self.isMissingMessageReadFunction(error) {
            let entries = try await service.fetchMessageHistory(
                accessToken: accessToken,
                hours: Self.messageHistoryHours,
                limit: Self.messageHistoryLimit
            )
            return MessageHistoryLoad(entries: entries, hasReadReceipts: false)
        }
    }

    /// "이 서버에는 그 함수가 없다"의 판정(v0.3.30). PostgREST 는 404 + PGRST202("… in the schema cache")를 내고 공용 매핑이
    /// `.databaseSchemaMissing` 으로 접는다. 본문이 그 문장이 아닌 404 도 같은 뜻으로 본다(프록시·게이트웨이가 본문을 바꾸는 날).
    /// **401/403·5xx·네트워크는 여기에 넣지 않는다** — 그걸 "함수 없음"으로 접으면 일시 장애 한 번에 읽음 표시가 꺼진다.
    nonisolated static func isMissingMessageReadFunction(_ error: SupabaseWorkServiceError) -> Bool {
        switch error {
        case .databaseSchemaMissing: return true
        case .invalidResponse(let status): return status == 404
        default: return false
        }
    }

    /// 이력 응답이 말해 준 읽음 기능 여부와 서버 순서를 반영한다.
    private func applyMessageHistoryReadCapability(_ loaded: MessageHistoryLoad, serial: Int) {
        guard loaded.hasReadReceipts else {
            // 옛 서버 — 읽음을 모른다. 들고 있던 스냅샷을 버린다(서버가 되돌아간 날 낡은 판정이 점을 붙들지 않게).
            if messageHistoryReadSnapshot != nil { messageHistoryReadSnapshot = nil }
            if messageReadReceiptsAvailable { messageReadReceiptsAvailable = false }
            return
        }
        let snapshot = MessageHistoryReadSnapshot(serial: serial, serverOrder: loaded.serverOrder)
        if messageHistoryReadSnapshot != snapshot { messageHistoryReadSnapshot = snapshot }
        if !messageReadReceiptsAvailable { messageReadReceiptsAvailable = true }
    }

    // MARK: 보내기

    /// 창의 [보내기] 버튼(과 ⌘Enter)이 부르는 문. 판정은 `canSendMessageNow` 하나이고 여기서 다시 세지 않는다.
    func sendDraftMessage() {
        guard canSendMessageNow, let peer = selectedMessagePeerID else { return }
        // 사진 미리 보기가 떠 있으면(2026-11-11) 입력칸의 글은 **그 사진의 설명**이다 — 덮개가 "입력칸의 글도 함께 보내요"라고 말한다.
        // ↩ · ⌘↩ · [보내기]가 글만 따로 보내면 사진이 덮개에 남고 설명이 따로 간다. 그래서 사진 문으로 넘긴다(조합 확정은 이미 지났다).
        if selectedMessagePhotoDraft != nil {
            sendMessagePhotoDraft()
            return
        }
        // 신고 결과 한 줄(v0.3.34)은 입력칸 위 같은 자리를 쓴다 — 새로 보낸 말의 결과가 그 자리를 이어받는다.
        clearBlockReportNotice(on: .message)
        // **이 전송이 초안에서 나왔다**고 알린다 — 성공하면 입력칸을 비우는 쪽이다(`sendMessage` 의 그 인자).
        sendMessage(to: peer, body: messageDraft, clearsDraftOnSuccess: true)
    }

    /// 지금 아잉이 이모티콘을 보낼 수 있는가(v0.3.62).
    ///
    /// `canSendMessageNow` 를 쓰지 않는 이유는 **그 판정이 입력칸 글을 보기 때문**이다(빈 칸이면 false).
    /// 이모티콘의 본문은 상수 토큰이라 빈 칸·200자 판정이 **언제나** 통과한다 — 그래서 남는 조건은 셋이고,
    /// 그 셋은 `canSendMessageNow` 의 guard 줄과 **글자 그대로 같다**(순서까지 같게 적어 둔다).
    /// 근무 여부는 여기서도 보지 않는다(v0.3.30 — 서버가 그 조건을 지웠다). 집중은 본다(2026-11-03 — `messageFocusBlock`, 글과 같은 규칙).
    var canSendStickerNow: Bool {
        guard !isSendingMessage, selectedMessagePeerID != nil, messageFocusBlock == nil else { return false }
        return true
    }

    /// 아잉이 이모티콘 한 장을 보낸다(v0.3.62 — 사용자 요청 "메시지에 아잉이 이모티콘 만들어주세요").
    ///
    /// **입력칸을 거치지 않는다.** 이모티콘은 말풍선 한 칸을 통째로 차지하므로 글과 섞지 않고(사용자 결정),
    /// 고른 그 순간 그 자리에서 나간다. 입력칸에 쓰던 글은 **건드리지 않는다** — 토큰을 초안에 넣고 보내는
    /// 식으로 만들면 성공 분기의 `messageDraft = ""`(비동기)가 사용자가 쓰던 글을 뒤늦게 지운다.
    /// 그 분기는 **이 전송이 초안에서 나왔는지**로 가른다(`clearsDraftOnSuccess` — 기본값이 거짓이라
    /// 여기서는 아무것도 안 적으면 된다. 글자 비교로 가르면 평범한 글의 비우기가 같이 깨진다).
    ///
    /// ★ **전송 문을 새로 뚫지 않는다.** 본문을 만든 뒤로는 `sendMessage(to:body:)` **그대로**다 —
    ///   왕복 겹침 방지 · 세션 세대 검사 · 아홉 가지 실패 문구 · 성공 뒤 이력 재조회가 전부 그 함수 하나에
    ///   있고, 그중 하나라도 여기 다시 적으면 두 벌이 갈린다(갈린 쪽은 실패한 날에만 드러난다).
    ///   서버·마이그레이션은 **하나도 안 고쳤다**: 이모티콘은 평범한 텍스트 메시지다(`AingSticker` 머리말).
    ///
    /// **나갔는가를 돌려준다.** 그리드는 이 값으로 접을지 정한다 — 못 보냈는데 접으면 화면에 남는 신호가
    /// "그리드가 닫혔다" 하나뿐이라, 직전 전송의 "보냈어요"를 보고 이모티콘도 간 줄 안다.
    /// 왕복 중에 고른 경우에는 **문구 한 줄을 남긴다**(상대를 안 골랐으면 남기지 않는다 — 그 화면엔
    /// 대화도 그리드도 없고, 그 침묵은 `sendDraftMessage` 와 같은 규약이다).
    @discardableResult
    func sendSticker(_ sticker: AingSticker) -> Bool {
        guard canSendStickerNow, let peer = selectedMessagePeerID else {
            // 집중이 막았으면 그 사유를 말한다 — "보내는 중이에요"로 접으면 다시 누르면 될 것처럼 읽힌다(2026-11-03).
            if let block = messageFocusBlock {
                messageNotice = block.messageText
            } else if selectedMessagePeerID != nil {
                messageNotice = AingStickerText.sendingNowNotice
            }
            return false
        }
        // 신고 결과 한 줄은 입력칸 위 같은 자리를 쓴다 — 방금 보낸 이모티콘의 결과가 그 자리를 이어받는다.
        clearBlockReportNotice(on: .message)
        sendMessage(to: peer, body: sticker.token)
        return true
    }

    /// 대상에게 메시지를 보낸다.
    ///
    /// **쿨타임 미러가 없다**(v0.2.49). 옛 구현은 성공할 때마다 60초 미러를 세우고 버튼을 잠갔는데,
    /// 서버가 그 규칙을 폐지했으므로 미러를 남기면 **아무도 갱신하지 않는 잠금**이 화면에 남는다.
    ///
    /// **근무 여부는 여기서 거르지 않는다.** 서버가 판정한다(옛 서버는 not_working).
    /// 클라가 자기 미러로 한 번 더 판정하면 두 판정이 언젠가 갈리고, 그때 화면은 서버가 허락한 전송을 막거나
    /// 막을 전송을 허락한다 — 사용자가 원인을 알 수 없는 종류의 버그다. v0.2.49~v0.3.29 에는 "내가 근무중이 아닌 것만은"
    /// 선게이트로 막았는데, v0.3.30 에 서버가 그 규칙을 지워 **바로 그 버그가 되었으므로** 걷었다.
    ///
    /// **집중 모드는 2026-11-03 부터 여기서도 거른다**(대표 요청 5·6 — `messageFocusBlock` 한 규칙). 위 경고와 갈리는 이유:
    ///   · 내 집중(요청 6)은 **서버에 없는 규칙**이다 — 서버는 보낸이의 집중을 보지 않는다. 그래서 막는 자리는 클라뿐이다.
    ///   · 상대 집중(요청 5)은 서버와 **같은 규칙**(target_focused)의 예고다. 명부가 모르면(옛 서버 · 아직 못 받음) 막지 않고 서버가 판정하므로,
    ///     갈릴 수 있는 쪽은 "명부가 30초 낡아 방금 집중을 끈 사람에게 잠깐 못 보낸다" 하나다 — 안내 문장이 "나중에"를 말하는 까닭이다.
    ///   이모티콘·Enter·[보내기]가 전부 이 함수로 오므로 본체 가드는 여기 한 줄이고, 화면 잠금(`canSendMessageNow` · `canSendStickerNow`)이 같은 규칙을 본다.
    ///
    /// 빈 본문·200자 초과도 여기서 판정하지 않는다. `service.sendMessage` 가 MessageBody 로 사전 판정해
    /// **네트워크를 타지 않고** 서버와 같은 status 를 즉답하므로, 아래 switch 하나가 로컬 거절과 서버 거절을
    /// 같은 문구로 다룬다(같은 실패를 catch 와 switch 두 곳에서 다루면 그 둘은 반드시 갈린다).
    ///
    /// ## `clearsDraftOnSuccess` — **"이 전송이 초안에서 나왔는가"**(v0.3.62)
    /// 성공했을 때 입력칸을 비울지는 **부르는 쪽이 안다.** 초안 전송(`sendDraftMessage`)은 참,
    /// 이모티콘(`sendSticker`)은 거짓이다. 기본값이 거짓인 이유: 모르는 호출부가 **사용자가 쓰던 글을
    /// 지우는** 쪽으로 기울면 그건 되돌릴 수 없다(왕복이 끝난 뒤에 지워진다).
    ///
    /// ⚠️ **보낸 글자와 입력칸 글자를 비교해서 가르지 마라.** 한 번 그렇게 좁힌 적이 있는데(0.3.62 초안),
    ///    평범한 글의 계약이 깨졌다 — 왕복(0.2~1.5초) 중에 다음 문장을 한 글자라도 이어 치면 비교가
    ///    어긋나 **보낸 말이 입력칸에 그대로 남고**, 지우지 않고 Enter 를 누르면 같은 말이 또 나간다.
    ///    반대로 사용자가 우연히 `[아잉:기쁨]` 을 손으로 쳐 둔 경우에는 비교가 참이 되어 이모티콘이
    ///    쓰던 글을 지웠다. 가르는 기준은 글자가 아니라 **의도**다.
    func sendMessage(to userID: String, body: String, clearsDraftOnSuccess: Bool = false) {
        guard session != nil else { return }
        // ★ 근무중 선게이트(`startedAt != nil`)는 **v0.3.30 에 걷었다.** 서버가 send_message 의 보낸이·받는이 근무 조건을
        //   지웠으므로 그 게이트는 서버가 허락하는 전송을 클라가 막는 자리가 된다(찌르기 sendPoke 의 게이트는 서버 규칙이
        //   그대로라 남는다). 옛 서버가 `not_working` 으로 답하면 아래 분기가 같은 문구로 말한다.
        // 왕복이 이미 떠 있으면 두 번째를 만들지 않는다. 문구도 건드리지 않는다 — 방금 누른 것의 결과가
        // 곧 도착하는데 여기서 다른 말을 쓰면 그 결과가 한 프레임 만에 덮인다.
        guard !isSendingMessage else { return }
        // 집중 선게이트(2026-11-03 — 위 주석). 왕복 가드 **뒤**다: 떠 있는 왕복의 결과 문구를 이 줄이 덮지 않게.
        // 지난 1:1 읽기만(§13-7 can_send · peer_deleted)도 같은 자리에서 막는다(`messageSendBlock`).
        if let block = messageSendBlock(to: userID) {
            messageNotice = block.messageText
            return
        }
        isSendingMessage = true
        let generation = sessionGeneration
        // 전송 멱등 키(2026-10-30 안정화) — **이 한 번의 전송 의도**의 이름이다. 서버의 답을 못 받은 같은 말을 같은 사람에게
        // 10분 안에 다시 보내면 그때의 키를 다시 쓴다(`MessageSendLedger.key`): 앞 전송이 이미 저장됐어도 서버가 한 통으로 접는다.
        // 확정 답을 받은 말은 기억하지 않으므로 같은 말을 일부러 두 번 보내는 것은 두 통이다(정상 사용).
        let clientMessageID = messageReadRuntime.sendLedger.key(peer: userID, body: body, now: clock())
        // 보내기 **전의** 집중 선택 번호(sender_focused 를 들일 때 낡음을 가른다 — sendPoke 와 같은 규약).
        let focusIntentAtRequest = focusIntentSerial
        // 답장하기(12-18) — 그 사람 대화에 띠가 서 있으면 원글 id 를 싣는다(글 · 이모티콘 모두).
        let replyID = messageReplyID(for: userID)
        Task { @MainActor in
            // 세대가 바뀐 뒤(로그아웃/재로그인)의 잠금 해제는 새 세션의 잠금을 푸는 짓이 된다 —
            // 그쪽은 clearPersistedSession 이 이미 false 로 되돌려 놓았다.
            // 응답 유실 재시도(`deliverMessage`)가 자는 1.5초 동안에도 잠금은 그대로다 — 그 사이 두 번째 전송이 끼면 키가 둘이 된다.
            defer { if generation == sessionGeneration { isSendingMessage = false } }
            // nil = 실패 문구·모호 기억까지 그 안에서 끝냈다(또는 취소·세대 변경).
            guard let response = await deliverMessage(
                to: userID, body: body, clientMessageID: clientMessageID, generation: generation, replyTo: replyID
            ) else { return }
            // 서버 행의 시각(ISO 8601 그대로)은 서비스의 parseDate 로 읽는다. actor 왕복이라 **세대 가드 앞에서** 끝낸다 —
            // 가드 뒤에 await 을 두면 그 사이 로그아웃이 끼어 앞 계정의 말이 새 계정 이력에 선다.
            let confirmedAt: Date? = if let raw = response.createdAt { await service.parseDate(raw) } else { nil }
            guard generation == sessionGeneration else { return }
            // 서버가 답했다(ok 든 거절 status 든) — 이 키의 일은 끝났다. 같은 말을 또 보내면 그건 새 전송이다.
            messageReadRuntime.sendLedger.settle(key: clientMessageID)
            // `reply_unavailable` 이면 글은 안 들어갔다 — 띠만 내리고 쓴 글은 그대로 둔다(답장하기 12-18).
            if settleMessageReply(status: response.status, sentReplyID: replyID, peer: userID) { return }
            // 결과 처리는 **한 함수**다(2026-11-11 — 사진 보내기 `sendMessagePhotoDraft` 가 같은 처리를 지난다). 여기 다시 적지 마라.
            applyMessageSendOutcome(
                MessageSendOutcome(response: response),
                response: response,
                to: userID,
                sentBody: body,
                confirmedAt: confirmedAt,
                clearsDraftOnSuccess: clearsDraftOnSuccess,
                focusIntentAtRequest: focusIntentAtRequest
            )
        }
    }

    /// 서버가 답한 전송 결과를 화면에 반영한다(문구 · 초안 비우기 · 확정 줄 · 명부 · 집중) — **글 · 이모티콘 · 사진이 같은 하나를 지난다**
    /// (2026-11-11 사진 보내기에서 `sendMessage` 의 switch 를 그대로 옮겨 왔다 — 두 벌로 두면 실패한 날에만 갈린다).
    /// 부르는 쪽이 세대 가드를 이미 지났다. `sentBody` 는 서버가 저장 본문을 안 실었을 때 확정 줄에 쓸 글이다(사진은 설명 또는 '📷 사진').
    func applyMessageSendOutcome(
        _ outcome: MessageSendOutcome,
        response: PokeSendResponse,
        to userID: String,
        sentBody body: String,
        confirmedAt: Date?,
        clearsDraftOnSuccess: Bool,
        focusIntentAtRequest: Int
    ) {
        switch outcome {
        case .ok:
            messageNotice = Self.messageSentNotice
            // 보낸 값을 비운다 — 남아 있으면 다음 Enter 에 같은 말이 또 나간다.
            // **비우는 자리는 여기 하나뿐이다**: 창을 닫아도, 실패해도 글은 남는다.
            //
            // ★ **초안에서 나온 전송만** 비운다(v0.3.62 — 위 `clearsDraftOnSuccess` 주석).
            //   아잉이 이모티콘은 입력칸을 거치지 않고 상수 토큰으로 나가는데(`sendSticker`),
            //   조건이 "상대가 같다" 하나면 이모티콘 한 장이 **사용자가 쓰던 글을 지운다**
            //   — 왕복이 끝난 뒤라 되돌릴 수도 없다. 상대 비교는 그대로 남는다(왕복 중에 다른
            //   대화로 옮겨 갔으면 그쪽 입력칸을 비울 이유가 없다).
            if clearsDraftOnSuccess, selectedMessagePeerID == userID { messageDraft = "" }
            // 이 서버는 키로 중복을 거른다는 증거다(키를 모르는 옛 서버는 message_id 를 안 싣는다) — 이 실행에서
            // 처음 본 뒤로 응답 유실 재시도가 열린다(`deliverMessage`). 로그아웃이 장부째 바꿔 지운다.
            if response.messageId != nil { messageReadRuntime.sendLedger.serverConfirmsRows = true }
            // 방금 보낸 말이 그 자리에서 대화에 나타나야 "메신저"다. 예전엔 낙관 삽입 대신 이력을 다시 받기만 했다 —
            // **서버가 본문을 정규화하고 시각을 정하기 때문**이다(내가 만든 가짜 행과 다음 갱신의 진짜 행이 다르면
            // 말풍선이 순간 두 개로 보이거나 순서가 튄다). 이제 서버가 ok 에 **저장한 행의 id 와 시각**을 실어 주므로
            // 그 행을 그 자리에 세운다(2026-10-30 안정화 — 이력 왕복 하나를 기다리지 않는다). id 가 서버 것이라 다음 이력의
            // 진짜 행과 **같은 줄**이고(둘이 되지 않는다), 시각과 본문도 서버 것이다. 키가 없는 옛 서버 응답이면 nil → 예전 그대로.
            if let entry = confirmedSentMessageEntry(response, to: userID, sentBody: body, createdAt: confirmedAt) {
                insertConfirmedSentMessage(entry)
            }
            // 이 맥이 보낸 말은 사진 칸을 물을 것이 없다(2026-11-11 — 다른 기기가 보낸 내 말만 묻게). 아래 이력 재조회 **앞**이어야 한다.
            noteMessageSentForPhotos(messageID: response.messageId, peer: userID)
            // 이력은 그대로 다시 받는다 — 읽음(1)·같은 초 서버 순서·상대 이름을 서버 판으로 맞춘다.
            loadMessageHistory()
        case .notWorking:
            messageNotice = Self.messageNotWorkingNotice
        case .targetNotWorking:
            // 대상 자리비움. 디렉토리의 '근무중' 배지가 낡았다는 뜻이므로 즉시 재조회한다 — 안 그러면
            // 화면은 계속 "근무중"이라 말하는데 전송만 거절돼, 사용자는 왜 안 되는지 알 방법이 없다
            // (sendPoke/sendUltraPoke 의 같은 분기와 같은 처리다).
            messageNotice = Self.messageTargetNotWorkingNotice
            loadPokeDirectory()
        case .targetFocused:
            messageNotice = Self.messageTargetFocusedNotice
            // 명부가 그 사람을 집중 아님으로 알고 있었다(알았으면 위 선게이트가 막았다) — 대화 중에 상대가 켠 경우다.
            // 다시 받아 머리의 '집중 중' 표시와 [보내기] 잠금이 따라오게 한다(target_not_working 과 같은 처리). 문구는 그대로다.
            loadPokeDirectory()
        case .senderFocused:
            // 서버가 **내** 집중으로 거절했다(2026-11-03 서버 차단). 이 맥은 몰랐다 — 서버값을 들여 [보내기] 잠금이 따라오게 한다.
            messageNotice = Self.myFocusBlocksSendingNotice
            adoptServerSenderFocused(intentSerialAtRequest: focusIntentAtRequest)
        case .tooLong:
            // 서버가 숫자를 알려 줬으면 그 숫자를 말한다(클라 상수와 갈리는 날 진실은 거절한 쪽에 있다).
            messageNotice = Self.messageTooLongNotice(maxLength: response.maxLength)
        case .notText:
            messageNotice = Self.messageNotTextNotice
        case .blackout:
            messageNotice = Self.messageBlackoutNotice
        case .forbiddenWord:
            // 12-01 대표 캡처(#d_cheSRWSmuVmk): 예전엔 `.invalid` 로 접혀 "잠시 후 다시 시도해 주세요"가 떴다 — 기다려도 안 풀린다.
            messageNotice = Self.messageForbiddenWordNotice
        case .suspended:
            messageNotice = Self.messageSuspendedNotice
        case .flood, .invalid:
            // ★ flood 를 여기 접어 두는 것이 계약이다(머리 주석 ③). 남은 초를 세거나 버튼을 잠그면
            //   그건 이름만 다른 쿨타임이고, 사장님이 없애라고 한 바로 그것이다.
            messageNotice = Self.messageInvalidNotice
        }
    }

    /// 응답 유실 재시도 앞의 대기(초). 서버가 막 넘어진 순간을 한 박자 비켜 가되, 사용자가 "안 갔나" 하고 다시 누르기 전이다.
    nonisolated static let messageSendRetryDelaySeconds: TimeInterval = 1.5

    /// 한 번의 전송 의도를 서버에 건넨다(2026-10-30 안정화). 돌려주는 값은 **서버의 답**이고, nil 이면 실패 처리(문구 ·
    /// 모호 기억)를 여기서 이미 끝냈거나 취소·세대 변경으로 조용히 접었다.
    ///
    /// **응답 유실 재시도는 한 번이다.** 서버의 답을 못 받은 실패(`isAmbiguousMessageSendFailure`)면 1.5초 뒤 **같은 키로**
    /// 한 번만 다시 보낸다. 장애 중에 요청을 불리지 않도록 그 이상은 없다 — 남은 몫은 사용자의 [보내기]이고, 그때도 같은 키다(장부).
    /// ★ 재시도는 서버가 키로 중복을 걸러 줄 때만 안전하다. 키를 모르는 옛 서버(공용 서비스가 옛 두 인자 모양으로 되묻는다)에
    ///   다시 보내면 **두 통**이 된다. 그래서 이 실행에서 ok 응답에 message_id 를 한 번이라도 본 뒤(`serverConfirmsRows`)에만 한다 —
    ///   그 전에는 예전 그대로 한 번 실패로 끝난다.
    func deliverMessage(
        to userID: String,
        body: String,
        clientMessageID: String,
        generation: Int,
        replyTo: String? = nil
    ) async -> PokeSendResponse? {
        var retried = false
        var answerMissed = false
        while true {
            do {
                return try await withSessionRetry { activeSession in
                    try await service.sendMessage(
                        accessToken: activeSession.accessToken, to: userID, body: body, clientMessageID: clientMessageID,
                        replyTo: replyTo
                    )
                }
            } catch {
                if case .cancelled = classifyAuthError(error) { return nil }
                guard generation == sessionGeneration else { return nil }
                let ambiguous = Self.isAmbiguousMessageSendFailure(error)
                if ambiguous { answerMissed = true }
                if ambiguous, !retried, messageReadRuntime.sendLedger.serverConfirmsRows {
                    retried = true
                    await messageSendRetrySleep(Self.messageSendRetryDelaySeconds)
                    // 자는 동안 로그아웃했으면 앞 계정의 말을 새 계정 토큰으로 보내게 된다 — 다시 잰다.
                    guard generation == sessionGeneration else { return nil }
                    continue
                }
                // 한 번이라도 답을 못 받았으면 그 말은 **저장됐을 수 있다** — 키를 기억해 두면 사용자의 다시 보내기가 같은 키로 나가
                // 서버가 한 통으로 접는다. 재시도가 확정 실패(4xx 등)로 끝나도 앞 시도의 몫이 남으므로 기억한다.
                if answerMissed {
                    messageReadRuntime.sendLedger.rememberUnanswered(
                        peer: userID, body: body, key: clientMessageID, at: clock()
                    )
                }
                // 마이그레이션 미적용 서버(404/PGRST202)도 여기로 떨어진다 — 메시지만 조용히 못 쓰고
                // 찌르기/울트라는 그대로 산다.
                messageNotice = "연결이 불안정해요. 잠시 후 다시 시도해 주세요"
                return nil
            }
        }
    }

    /// "서버의 답을 못 받았다" — 보낸 말이 **저장됐는지 모르는** 실패의 판정(2026-10-30 안정화).
    ///
    /// · 5xx(공용 매핑이 `.invalidResponse(≥500)` 으로 접는다): 504 는 게이트웨이가 기다리다 포기한 것이라 DB 는 저장했을 수 있다.
    /// · 연결이 끊기거나 시간이 지난 URLError: 요청이 서버에 닿았는지 모른다. 닿지 않은 것이 확실한 갈래(연결 못 함 · 주소 못 찾음 ·
    ///   오프라인)도 넣는다 — 같은 키로 다시 보내는 것은 그쪽에서도 해가 없고, 가르려 들면 판정이 플랫폼마다 갈린다.
    /// · **확정 답은 넣지 않는다**: 4xx·429(서버가 거절했다 — 저장 안 됨) · 401(withSessionRetry 가 이미 갱신해 다시 보냈다) ·
    ///   디코드 실패(답은 받았다). 취소는 부르는 쪽이 먼저 걸러 조용히 접는다.
    nonisolated static func isAmbiguousMessageSendFailure(_ error: Error) -> Bool {
        if let serviceError = error as? SupabaseWorkServiceError {
            if case .invalidResponse(let status) = serviceError { return status >= 500 }
            return false
        }
        guard let urlError = error as? URLError else { return false }
        switch urlError.code {
        case .timedOut, .networkConnectionLost, .cannotConnectToHost, .notConnectedToInternet,
             .cannotFindHost, .dnsLookupFailed, .badServerResponse, .secureConnectionFailed:
            return true
        default:
            return false
        }
    }

    /// send_message `ok` 가 실어 준 **서버 행 확정**(message_id · created_at) → 내 말 한 줄(2026-10-30 안정화).
    /// 둘 중 하나라도 없거나 시각을 못 읽으면 nil — 옛 서버다(이력 재조회로만 선다, 예전 그대로).
    ///
    /// · 시각은 서버 created_at 을 **이력 행과 같은 눈금(초, 반올림)**으로 둔다. 이력은 `created_epoch`
    ///   (`extract(epoch …)::bigint` — 반올림)로 시각을 세우므로, 소수초를 남기면 다음 이력의 같은 행과 시각이 달라
    ///   같은 초의 다른 말과 자리가 한 번 튄다.
    /// · 본문은 **서버가 ok 에 실어 준 저장 본문**(`response.body`)이 정본이다 — 서버만 하는 접기(CRLF → LF · 빈 줄 셋 이상 → 둘 ·
    ///   가장자리 ZWSP/BOM)가 걸린 글을 클라 본문으로 세우면, 곧바로 따라오는 이력이 같은 id 로 갈아 끼울 때 글자가 한 번 바뀐다.
    ///   그 키가 없는 응답이면 **보낸 정규화 본문**(`MessageBody.validate` 가 전선에 실은 값)으로 접는다. 어느 쪽이든 이력 행과
    ///   같은 옮김 규칙(`sanitized` · 빈 본문 버림)을 지난다.
    /// · 이름·아바타는 이미 아는 값(그 사람과의 이력 → 콕찌르기 목록)에서 채운다. 대화 묶음은 **가장 최근 행**의 이름을 쓰므로
    ///   여기서 지어낸 "사용자"가 들어가면 머리 이름이 한 왕복 동안 바뀐다. 모르면 이력 행 규칙 그대로("사용자", 아바타 없음).
    /// · 읽음(1): 서버가 읽음을 알면 false(방금 보냈다 — 아직 안 읽었다), 모르면 nil(옛 서버 — 1 을 그리지 않는 이력 규칙).
    ///   내 말이라 `isUnread` 는 언제나 nil 이다 — 안 읽음 집합·목록 순서를 움직이지 않는다.
    func confirmedSentMessageEntry(
        _ response: PokeSendResponse,
        to peer: String,
        sentBody: String,
        createdAt: Date?
    ) -> MessageHistoryEntry? {
        guard let id = response.messageId, !id.isEmpty, let createdAt else { return nil }
        let wireBody: String? = if case .ok(let normalized) = MessageBody.validate(sentBody) { normalized } else { nil }
        guard let stored = response.body ?? wireBody else { return nil }
        let body = MessageBody.sanitized(stored)
        guard MessageBody.hasVisibleContent(body) else { return nil }
        let identity = knownMessagePeerIdentity(peer)
        return MessageHistoryEntry(
            id: id,
            peerUserID: peer,
            peerName: identity.name,
            peerAvatarURL: identity.avatarURL,
            body: body,
            createdAt: Date(timeIntervalSince1970: createdAt.timeIntervalSince1970.rounded()),
            isMine: true,
            readByPeer: messageReadReceiptsAvailable ? false : nil,
            isUnread: nil,
            // 답장하기(12-18) — 보내기 응답의 원글 요약으로 곧바로 그린다(다시 읽기가 오면 서버 값으로 바뀐다).
            replyTo: response.replyTo
        )
    }

    /// 그 사람의 이름·아바타 중 **이미 아는 값**(이력의 가장 최근 행 → 콕찌르기 목록 → 이력 행 폴백).
    private func knownMessagePeerIdentity(_ peer: String) -> (name: String, avatarURL: URL?) {
        if let latest = messageHistory.last(where: { $0.peerUserID == peer }) {
            return (latest.peerName, latest.peerAvatarURL)
        }
        if let entry = pokeDirectory.first(where: { $0.userID == peer }), !entry.name.isEmpty {
            return (entry.name, entry.avatarURL)
        }
        return ("사용자", nil)
    }

    /// 서버가 확정한 내 말을 **지금** 이력에 넣는다(2026-10-30 안정화). 반환값은 넣었는가.
    ///
    /// · id 가 이미 있으면 넣지 않는다 — 서버 행이 이긴다(중복 재전송의 `duplicate` 응답이 같은 id 를 돌려줘도 한 줄이다).
    /// · 넣은 id 는 장부에 (넣은 순간의 일련번호, 넣은 시각)으로 적는다 — **전송 전에 띄운 이력 응답이 나중에 도착해** 이 줄 없는
    ///   목록으로 판을 갈아도 말풍선이 사라지지 않게(`survivingConfirmedSentRows`), 그리고 같은 초 동률의 도착 순서표로.
    /// · 정렬은 이력 응답·즉시 삽입과 **같은 규칙**(`sortedForMessageHistory`, 같은 두 표)이다.
    /// · 읽음 판정은 돌지 않는다 — 내 말은 안 읽음이 아니라 올릴 경계가 없다.
    @discardableResult
    func insertConfirmedSentMessage(_ entry: MessageHistoryEntry) -> Bool {
        guard !messageHistory.contains(where: { $0.id == entry.id }) else { return false }
        messageReadRuntime.confirmedSentRows[entry.id] = MessageReadRuntime.ConfirmedSentRow(
            serial: messageReadRuntime.nextSerial(), insertedAt: clock()
        )
        let merged = (messageHistory + [entry]).sortedForMessageHistory(
            serverOrder: messageHistoryReadSnapshot?.serverOrder,
            arrivalOrder: messageReadRuntime.localArrivalOrder
        )
        if messageHistory != merged { messageHistory = merged }
        return true
    }
}

// MARK: - 읽음 (v0.3.30) — 서버 경계 · 요약 · 낙관 읽음
//
// 서버 계약은 SPEC-wave1 §1.1 이다. 이 절이 지키는 넷:
//  ① **읽음을 올리는 자리는 `evaluateMessageReadMarking()` 하나다.** 조건(팝오버가 떠 있음 · 대화 패널이 보임 · 그 상대가
//     골라져 있음 · 서버 기준 안 읽은 받은 메시지가 있음)을 여기저기 흩어 두면 "말풍선으로 본 것도 읽음"이 어느 한 자리로
//     새어 들어온다. 부르는 자리(패널 열기·상대 고르기·이력 도착·팝오버 열기)는 판정하지 않고 부르기만 한다.
//  ② **시각을 비교하지 않는다.** 안 읽음은 서버 플래그, 경계는 메시지 id, 선후는 서버 순서·요청 일련번호다.
//  ③ **메시지 활동 새로고침은 겹치지 않는다**(진행 중이면 뒤따르는 한 번으로 합친다 — requestDrain 과 같은 모양).
//     읽음 신호와 읽음 처리 성공 뒤는 그 앞에 **1초 합치기 창**을 더 거친다(m-fix2 · 부록 B-2 — 서버가 읽은 사람 채널에도 신호를 보내
//     몰려 오는 신호와 자기 메아리를 한 번으로 갚는다).
//  ④ 세대 가드: 로그아웃 뒤 도착한 응답은 다음 계정의 점·경계를 건드리지 않는다.

@MainActor
extension WorkTimerStore {
    /// **메시지 활동 새로고침** — 안 읽음 요약 1회(+ 대화가 팝오버에 보이거나 `includeHistory` 면 이력 1회 — 요약과 **나란히** 띄운다,
    /// `performLoadMessageSummaryAlongsideHistory`).
    ///
    /// 부르는 자리: 소비할 수 없는 맥의 초인종·조인 직후 따라잡기(근무 여부 무관)·로그인 직후·팝오버 열기(스로틀)·
    /// **drain 이 메시지를 받았을 때**(m-fix F2)·합치기 창이 닫힐 때(읽음 신호 `message_read`·읽음 처리 성공 뒤 — m-fix2,
    /// `requestMessageActivityRefreshCoalesced`). **폴링이 아니다** — 이벤트마다 한 번이다.
    /// 도는 중에 또 불리면 새 Task 를 만들지 않고 뒤따르는 한 번을 예약한다(버리면 조회가 나간 뒤 도착한 신호가 안 보이고,
    /// 셋 다 쏘면 무료 플랜 왕복만 는다). 반환 Task 는 기다려야 하는 호출부(조인 따라잡기)와 테스트용이다.
    ///
    /// 이력을 받을지는 **부르는 순간** 정한다(m-fix F1). 그 계기를 볼 사람이 없어(팝오버 닫힘·패널 안 보임) 이력을 건너뛰면
    /// "이력 낡음"을 적는다 — 대화가 보이는 채로 팝오버를 다시 열면 스로틀과 무관하게 받는다(`refreshMessageActivityOnMenuOpen`).
    /// 안 적으면 닫힌 동안 온 읽음·새 말이 60초 안에 다시 연 대화에 안 그려진다(1 이 안 사라지고, 점은 켜졌는데 새 말은 없다).
    @discardableResult
    func requestMessageActivityRefresh(includeHistory: Bool = false) -> Task<Void, Never>? {
        guard session != nil else { return nil }
        let runtime = messageReadRuntime
        if includeHistory || isMessageConversationOnScreen {
            runtime.activityWantsHistory = true
        } else {
            runtime.markHistoryStale()
        }
        if let running = runtime.activityTask {
            runtime.activityAgain = true
            return running
        }
        let generation = sessionGeneration
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            repeat {
                // 루프 **안에서 먼저** 내린다. 뒤에 내리면 이번 조회가 도는 동안 도착한 신호를 지운다(requestDrain 규약).
                runtime.activityAgain = false
                let wantsHistory = runtime.activityWantsHistory
                runtime.activityWantsHistory = false
                if wantsHistory {
                    await self.performLoadMessageSummaryAlongsideHistory()
                } else {
                    await self.performLoadMessageUnreadSummary()
                }
                guard generation == self.sessionGeneration else { return }
            } while runtime.activityAgain
            runtime.activityTask = nil
        }
        runtime.activityTask = task
        return task
    }

    /// 합치기 창을 거친 **메시지 활동 새로고침**(v0.3.30 m-fix2 · 부록 B-2). 읽음 신호(`message_read`)와 읽음 처리 성공 뒤가 부른다.
    ///
    /// 창이 없으면 열고(`messageReadSignalCoalesceSeconds` 뒤 닫힌다), 있으면 그 창에 합친다 — 신호가 몰려도, 이 맥의 읽음 처리와
    /// 서버가 읽은 사람 채널로 되돌려 보내는 메아리가 겹쳐도 새로고침은 한 번이다. **팝오버가 닫혀 있어도 요약은 받는다**
    /// (다른 기기에서 읽은 것이 메뉴바·레일·목록 점에 몇 초 안에 닿는 근거). 창이 닫힐 때 새로고침이 도는 중이면 뒤따르는 한 번으로
    /// 합쳐진다(`requestMessageActivityRefresh` 의 직렬화).
    ///
    /// 이력은 부르는 순간 대화가 안 보이면 **지금** 낡음으로 적는다 — 창이 닫히기 전에 대화를 띄운 채 팝오버를 열어도
    /// `refreshMessageActivityOnMenuOpen` 의 우회가 곧바로 받게. 대화가 보이면 창이 닫힐 때 받는다.
    func requestMessageActivityRefreshCoalesced() {
        guard session != nil else { return }
        let runtime = messageReadRuntime
        if !isMessageConversationOnScreen { runtime.markHistoryStale() }
        // 이 계기를 반영하려면 **지금 이후에 띄운** 조회여야 한다(창이 닫힐 때 이미 그런 조회가 나갔으면 다시 묻지 않는다).
        runtime.activityWindowSerial = runtime.serial
        guard runtime.activityWindowTask == nil else { return }
        let generation = sessionGeneration
        let sleep = messageReadSignalSleep
        let seconds = Self.messageReadSignalCoalesceSeconds
        runtime.activityWindowTask = Task { @MainActor [weak self] in
            await sleep(seconds)
            // 어느 가지로 나가든 창은 닫는다 — 안 닫으면 이후 신호가 전부 죽은 창에 합쳐져 영영 새로고침이 없다.
            // (로그아웃 뒤 깬 창이 닫는 것은 옛 장부의 창이다 — clearPersistedSession 이 장부를 통째로 바꾼다.)
            runtime.activityWindowTask = nil
            // 로그아웃·계정 전환 뒤 깬 창은 새 계정에 새로고침을 쏘지 않는다(취소 + 세대 가드).
            guard !Task.isCancelled, let self, generation == self.sessionGeneration else { return }
            self.closeMessageActivityWindow(pendingSerial: runtime.activityWindowSerial)
        }
    }

    /// 합치기 창이 닫혔다. 창에 모인 계기(`pendingSerial` 순간까지의 서버 변화)를 **그보다 나중에 띄운** 조회가 이미 맡았으면
    /// 다시 묻지 않는다 — 창이 열린 사이 팝오버를 열어 요약·이력을 받았으면 그게 이 계기의 답이다(신호는 커밋 뒤에 오므로
    /// 신호를 받은 뒤 띄운 조회는 그 변화를 본다).
    private func closeMessageActivityWindow(pendingSerial: Int) {
        let runtime = messageReadRuntime
        let conversationOnScreen = isMessageConversationOnScreen
        let historyTaken = runtime.lastHistoryLaunchSerial > pendingSerial
        let summaryTaken = runtime.lastSummaryLaunchSerial > pendingSerial
        if !conversationOnScreen, !historyTaken {
            // 볼 사람이 없는 이력은 낡음으로 적는다(창이 열린 사이 팝오버가 닫혔을 수 있다 — 다시 열 때 우회가 받는다).
            runtime.markHistoryStale()
        }
        // 안 보이는 대화의 이력은 위 낡음 표시가 맡는다. 보이는 대화는 창 뒤에 띄운 이력이 있어야 맡은 것이다.
        let historyCovered = historyTaken || !conversationOnScreen
        if summaryTaken, historyCovered { return }
        requestMessageActivityRefresh()
    }

    /// 팝오버를 열 때(스로틀). **대화 패널이 안 보여도 이력까지 받는다** — 안 읽음 점은 이력·요약 중 더 나중에 띄운
    /// 쪽을 기준으로 계산되고, 이력만이 "어느 메시지가" 안 읽혔는지 안다(요약은 개수뿐이다).
    ///
    /// 스로틀은 둘로 갈린다:
    ///  · 대화가 보이는데 이력이 낡았다(닫힌 동안 온 계기가 이력을 건너뛰었다) → **스로틀 없이** 받는다(m-fix F1).
    ///    **같은 낡음 표시로는 한 번만**이다(m-fix2 · m-reverify R3): 그 조회가 실패하면 표시는 남지만 우회는 다 썼다 — 안 그러면
    ///    이력 장애 동안 여닫이마다 요청 두 건이 나간다. 새 계기가 새 표시를 적으면 다시 한 번 우회한다.
    ///  · 그 밖 → 60초. 점이 켜져 있어도 같다(m-fix 의 10초 예외는 m-fix2 에서 걷었다 — 다른 기기의 읽음은 이제 신호가 온다,
    ///    `messageReadSignalCoalesceSeconds` 주석).
    func refreshMessageActivityOnMenuOpen() {
        guard session != nil else { return }
        let now = clock()
        let runtime = messageReadRuntime
        // 대화 패널 조건을 빼지 마라(m-reverify R4 · MR09): 로그인 직후·닫힌 팝오버의 거의 모든 새로고침이 낡음을 적으므로,
        // 빠지면 팝오버 열기 60초 스로틀이 사실상 사라진다.
        let staleConversationOnScreen = isMessagePanelVisible && runtime.staleHistoryMayBypassThrottle
        guard staleConversationOnScreen
            || now.timeIntervalSince(runtime.lastMenuRefreshAt) >= Self.messageMenuRefreshThrottleSeconds
        else { return }
        runtime.lastMenuRefreshAt = now
        requestMessageActivityRefresh(includeHistory: true)
    }

    /// `message_unread_summary` 를 받아 반영한다. 함수가 없는 서버·실패는 **조용히** 접고 들고 있던 요약을 지우지 않는다 —
    /// 못 물어봤다는 사실은 "안 읽은 것이 없다"는 답이 아니다(제보 답장 배너와 같은 규약).
    func performLoadMessageUnreadSummary() async {
        guard session != nil else { return }
        let generation = sessionGeneration
        let serial = messageReadRuntime.nextSummarySerial()
        guard let summary = await fetchMessageUnreadSummary(generation: generation) else { return }
        applyMessageUnreadSummary(summary, serial: serial)
    }

    /// 요약과 이력을 **나란히** 띄우고, 요약은 이력 왕복이 끝난 **뒤에** 반영한다(v0.3.31 m4-fix). 새로고침이 이력을 원할 때의 한 차례다.
    ///
    /// 옛 순서는 요약 왕복 → 이력 왕복의 줄 서기였다. 근무 밖 맥의 초인종(소비할 수 없어 본문이 없다 — 이력이 곧 새 말)은 그 줄 뒤에 서서
    /// 보이는 대화에 새 말이 **요약이 늦는 만큼** 늦게 그려졌다(적대적 검증 P2: 요약만 1.2초 붙잡으면 이력이 한 건도 안 떠남 ·
    /// P2c: 왕복 0.3초에서 근무 중 0.31초 대 근무 밖 0.83초). 명세의 "대화가 떠 있으면 즉시 이력 재조회"가 아니었다.
    ///
    /// · **번호는 요약이 먼저**다(이 함수가 동기로 받는다). 둘 다 반영되면 더 나중에 띄운 이력이 판정한다 — 옛 순서와 같은 선후라
    ///   `MessageUnreadRules` 의 "더 나중에 띄운 쪽" 규칙이 그대로 산다. 응답 도착 순서는 선후에 끼지 않는다.
    /// · **반영은 이력 뒤**다. 요약이 먼저 반영되면 보고 있는 대화에 막 온 말이 그려지기(이력 → 읽음 처리 → 낙관 읽음) 전에 요약이 그 상대를
    ///   안 읽음으로 세워 메뉴바·레일 점이 한 왕복 동안 켜졌다(검증 P2b). 이력이 먼저 반영되면 읽음 판정이 낙관 읽음을 먼저 세우므로 켜질 틈이 없다.
    ///   대가는 다른 상대의 점이 이력 왕복만큼 늦는 것이다(요약 왕복과 같은 눈금).
    /// · 이력이 실패해도 요약은 반영한다 — 이력 실패에 다른 사람의 점을 묶지 않는다.
    private func performLoadMessageSummaryAlongsideHistory() async {
        guard session != nil else { return }
        let generation = sessionGeneration
        let summarySerial = messageReadRuntime.nextSummarySerial()
        async let summary = fetchMessageUnreadSummary(generation: generation)
        await performLoadMessageHistory()
        let fetched = await summary
        guard generation == sessionGeneration, let fetched else { return }
        applyMessageUnreadSummary(fetched, serial: summarySerial)
    }

    /// `message_unread_summary` 를 받아 **돌려준다**(반영은 부르는 쪽 — 번호도 부르는 쪽이 띄운 순간에 받는다).
    /// 함수가 없는 서버·실패·세대 변경은 nil 로 **조용히** 접는다 — 못 물어봤다는 사실은 "안 읽은 것이 없다"는 답이 아니다.
    private func fetchMessageUnreadSummary(generation: Int) async -> MessageUnreadSummary? {
        do {
            // 함수 이름은 배너 스토어가 고른다(2026-10-30 — 계약 C3): 필터가 켜져 있으면 확성기 줄을 안 세는 v2, 아니면 옛 함수.
            // v2 가 없는 서버면 그 안에서 옛 함수로 내리고 필터도 끈다 — 줄만 숨기고 옛 요약이 그 줄을 세면 점이 영영 안 꺼진다.
            let response = try await megaphoneBanner.fetchUnreadSummary()
            guard generation == sessionGeneration else { return nil }
            return response.summary
        } catch {
            // 취소·스키마 부재(옛 서버)·네트워크 — 전부 조용히. 점은 다음 계기(신호·팝오버 열기)에 다시 맞춰진다.
            return nil
        }
    }

    /// 확성기 필터가 막 켜졌다(2026-10-30 — `requestMegaphoneBannerRefresh`). 들고 있는 요약은 옛 함수로 받은 것이라 확성기 줄도 셌다 —
    /// v2 로 한 번 다시 받는다(그 줄로 켜진 점이 다음 계기까지 남지 않게). 요약이 아직 없으면 할 일이 없다(다음 조회가 v2 다).
    func megaphoneFilterDidTurnOn() {
        guard messageUnreadSummary != nil else { return }
        requestMessageActivityRefresh()
    }

    /// 요약 반영(순수 상태 전이 — 네트워크 없음). **더 나중에 띄운 요약이 이미 있으면 버린다**(늦게 온 옛 응답).
    func applyMessageUnreadSummary(_ summary: MessageUnreadSummary, serial: Int) {
        if let current = messageUnreadSummary, current.serial > serial { return }
        let next = MessageUnreadSummarySnapshot(serial: serial, summary: summary)
        if messageUnreadSummary != next { messageUnreadSummary = next }
    }

    /// **읽음을 올리는 유일한 판정.** 조건이 전부 맞을 때만 `mark_messages_read` 를 부른다(위 머리 주석 ①):
    ///  · 로그인 · 대화가 **실제로 보인다**(`isMessageConversationSeen` — 대화 패널 · 대화 뷰/팝오버 표시, 창 서버가 "없다"고 하지 않음) · 상대가 골라져 있음
    ///  · 서버가 읽음을 앎(마지막 이력이 읽음 칸을 실어 옴)
    ///  · 그 대화에 서버 기준 안 읽은 받은 메시지가 있고, 같은 경계로 이미 올린(또는 올리는 중인) 기록이 없음
    /// 경계는 **그 대화의 마지막 받은 메시지 id**(서버 순서, 그 뒤에 즉시 삽입된 말은 그 뒤 — `effectiveOrder`)다 — 이력에 없는 말까지
    /// 읽음으로 올리지 않게.
    ///
    /// v0.3.31 M4: 옛 게이트는 `isMenuPresented` 한 칸이었다. 그 칸은 두 출처(팝오버 루트 onAppear·키 창 통지)의 마지막 쓰기라 **떠 있는
    /// 팝오버에서 false 로 남는 순서**가 있고(우리 다른 창이 활성화와 함께 키를 가져가도 팝오버는 안 닫힌다 — CheckWindowAnchor 의 실측 표),
    /// 그 동안 본 메시지가 읽음으로 안 올라가 대화를 닫으면 점이 됐다("이미 읽은 메시지에 점이 자꾸 생긴다").
    ///
    /// v0.3.65: **찌르기도 같은 자리에서** 올린다 — 대화를 열면 메시지와 찌르기가 둘 다 읽음이 된다(사용자 결정 "찌르기도 친다").
    /// 찌르기 경계는 그 대화의 마지막 받은 찌르기(`MessagePokeLogRules.markTarget` — 화면에 보인 마지막 것)이고, 서버가 찌르기 기록을
    /// 모르면(`messagePokeLogSnapshot == nil`) 없다 — 찌르기 경계가 없으면 나가는 호출은 옛 `mark_messages_read` 그대로다.
    func evaluateMessageReadMarking() {
        guard session != nil, isMessageConversationSeen, let peer = selectedMessagePeerID else { return }
        let messageThrough = messageHistoryReadSnapshot.flatMap { snapshot in
            MessageUnreadRules.markTarget(
                peer: peer,
                history: messageHistory,
                snapshot: snapshot,
                optimistic: messageOptimisticReads[peer]
            )
        }
        let pokeThrough = messagePokeLogSnapshot.flatMap { snapshot in
            MessagePokeLogRules.markTarget(
                peer: peer,
                log: messagePokeLog,
                snapshot: snapshot,
                optimistic: messagePokeOptimisticReads[peer]
            )
        }
        guard messageThrough != nil || pokeThrough != nil else { return }
        markConversationRead(peer: peer, throughMessageID: messageThrough, throughPokeID: pokeThrough)
    }

    /// 읽음 처리 1회(메시지 경계 · 찌르기 경계 — 둘 중 하나 이상). **상대별로 겹치지 않는다**(날아가는 중이면 끝난 뒤 한 번 더 판정한다).
    ///
    /// 응답 전에 낙관 읽음을 세워 점을 **곧바로** 끈다. 실패해도 되돌리지 않는다 — 그 기록은 "실패로 정산됨"이 되고,
    /// 그보다 나중에 띄운 서버 조회(다음 새로고침)가 사실을 말한다(`MessageUnreadRules`). 메시지 경계를 올렸으면 요약·이력을 한 번 다시 받아
    /// 서버 판정으로 넘어간다. **찌르기만 올렸으면 다시 받지 않는다** — 찌르기에는 요약도 읽음 신호도 없고(받은 사람만의 상태),
    /// 정산된 낙관 읽음이 다음 이력까지 점을 끈 채 둔다(찌르기 한 번에 왕복 둘을 더 쓰지 않는다).
    func markConversationRead(peer: String, throughMessageID through: String?, throughPokeID pokeThrough: String?) {
        guard session != nil, !peer.isEmpty else { return }
        let messageThrough = through.flatMap { $0.isEmpty ? nil : $0 }
        let pokeThroughID = pokeThrough.flatMap { $0.isEmpty ? nil : $0 }
        guard messageThrough != nil || pokeThroughID != nil else { return }
        let runtime = messageReadRuntime
        guard !runtime.markInFlight.contains(peer) else {
            runtime.markAgain.insert(peer)
            return
        }
        runtime.markInFlight.insert(peer)
        if let messageThrough {
            let optimistic = MessageOptimisticRead(throughID: messageThrough, recordedSerial: runtime.nextSerial())
            if messageOptimisticReads[peer] != optimistic { messageOptimisticReads[peer] = optimistic }
        }
        if let pokeThroughID {
            let optimistic = MessageOptimisticRead(throughID: pokeThroughID, recordedSerial: runtime.nextSerial())
            if messagePokeOptimisticReads[peer] != optimistic { messagePokeOptimisticReads[peer] = optimistic }
        }
        let generation = sessionGeneration
        Task { @MainActor in
            var outcome = ConversationReadMarkOutcome(messageMarked: false, pokeMarked: false)
            do {
                outcome = try await withSessionRetry { activeSession in
                    try await performConversationReadMark(
                        accessToken: activeSession.accessToken,
                        peer: peer,
                        throughMessageID: messageThrough,
                        throughPokeID: pokeThroughID
                    )
                }
            } catch {
                // 취소·네트워크·스키마 부재 — 전부 "이번엔 못 올렸다"다. 낙관 표시는 되돌리지 않는다(위 주석).
            }
            // 로그아웃·계정 전환 뒤 도착한 결과는 새 계정의 장부를 만지지 않는다(그쪽 장부는 이미 새것이다).
            guard generation == sessionGeneration else { return }
            runtime.markInFlight.remove(peer)
            if let messageThrough {
                settleOptimisticRead(peer: peer, through: messageThrough, succeeded: outcome.messageMarked)
            }
            if let pokeThroughID {
                settlePokeOptimisticRead(peer: peer, through: pokeThroughID, succeeded: outcome.pokeMarked)
            }
            // 성공 뒤 새로고침은 **합치기 창**으로 간다(m-fix2): 서버가 읽은 사람 채널(= 이 맥)로 같은 경계의 'message_read' 를
            // 되돌려 보내므로(부록 B-1) 곧바로 쏘면 메아리가 한 번 더 부른다. 점은 낙관 읽음이 이미 껐다 — 1초 늦은 서버 확인은 안 보인다.
            if messageThrough != nil, outcome.messageMarked { requestMessageActivityRefreshCoalesced() }
            if runtime.markAgain.remove(peer) != nil { evaluateMessageReadMarking() }
        }
    }

    /// 낙관 읽음을 정산한다(서버 왕복이 끝났다). 그 사이 같은 상대에게 더 새 경계가 세워졌으면 건드리지 않는다.
    private func settleOptimisticRead(peer: String, through: String, succeeded: Bool) {
        guard var record = messageOptimisticReads[peer], record.throughID == through, record.settledSerial == nil else {
            return
        }
        record.settledSerial = messageReadRuntime.nextSerial()
        record.failed = !succeeded
        messageOptimisticReads[peer] = record
    }

    /// 근무 시작 drain 으로 들어온 메시지를 **말풍선으로 띄우지 않을 것인가**(v0.3.30).
    /// 서버 기준 이미 읽은 것(`isUnread == false`)이나 로컬 낙관 읽음으로 덮인 것은 띄우지 않는다 — 대화 창에서 읽은 말이
    /// 근무를 시작하는 순간 캐릭터 머리 위로 다시 튀어나오면 그건 알림이 아니라 소음이다.
    /// "서버 기준"은 **서버의 최신 판정**이다(m-fix F3): 이력보다 나중에 띄운 요약이 그 상대 0건이라 말하면(다른 기기에서 읽음)
    /// 점은 꺼져 있는데 말풍선만 뜨는 어긋남이 생기므로 그것도 읽은 것으로 본다.
    func isMessageAlreadyReadForBubble(_ message: ReceivedMessage) -> Bool {
        MessageUnreadRules.isAlreadyRead(
            messageID: message.id,
            history: messageHistory,
            snapshot: messageHistoryReadSnapshot,
            optimistic: messageOptimisticReads,
            summary: messageUnreadSummary
        )
    }
}

// MARK: - 열린 대화에 즉시 (v0.3.31 M4)
//
// 사용자 신고(2026-09-17, 0.3.29): "상대와의 채팅창에 접속해 있는 상태에서 메시지 받으면 그 메시지가 채팅창에 바로 안 뜨고 시간이 좀 지난
// 다음에 뜨거나, 아예 창 뒤로 갔다가 다시 들어와야 뜬다. 실제 메신저앱처럼 메시지마다 바로 대화창에 뜨게."
//
// 서버는 결백했다(운영 실측: 24시간 156건 전부 consumed_at − created_at p95 0.2초). 받는 맥이 받은 **뒤**에 틈이 셋 있었다 —
// 전부 헤드리스 재현(0.3.29 사본 대조군 CtlM4Tests · 수정 전 mobile-int 사본 CtlPreM4Tests, 결과는 V0331MessageArrivalTests 머리)으로 가렸다:
//  ① **보이는가의 판정이 `isMenuPresented` 한 칸이었다.** 그 칸은 팝오버 루트의 onAppear/onDisappear 와 창 키 획득/상실 통지가
//     마지막 쓰기로 겹쳐 쓴다. 우리 다른 창이 활성화와 함께 키를 가져가도 팝오버는 **안 닫힌다**(CheckWindowAnchor 의 실측 표) — 그때 키 상실이
//     false 를 쓰면 그 뒤 도착은 이력 조회를 건너뛰었고, [뒤로] 뒤 다시 들어가야(openMessagePanel 의 무조건 조회) 떴다. 신고의 두 번째 모양이다.
//     (사용자 세션에서 **어느** 순서가 실제로 일어났는지는 실행 중 앱을 재지 못해 확정하지 못했다 — 그래서 한 순서에 맞춰 고치지 않고
//     순서와 무관한 사실로 판정을 바꿨다. 모형은 V0331MessageArrivalTests.)
//  ② **도착한 내용을 대화에 넣지 않고 이력 재조회만 했다.** take_pokes 가 본문을 이미 들고 왔는데 한 왕복을 더 기다렸고, 0.3.29 는
//     겹친 조회의 늦은 옛 응답이 방금 뜬 말을 지웠다(첫 번째 모양 "시간이 좀 지난 다음에").
//  ③ **말풍선용 5분 신선도 필터가 갱신 자체를 막았다.** 맥 시계가 서버보다 5분 넘게 빠르면 도착이 비어 갱신을 안 불렀다.
//
// 그래서: 보이는가는 **대화 뷰 자신의 생명주기 + 팝오버 창의 실제 표시(창 서버)** 로 본다(①). 소비한 메시지 행은 신선도와 무관하게
// 보이는 대화에 **곧바로 넣고** 이력·읽음 재조회로 서버 값에 맞춘다(②③). 판정이 "안 보이는데 보인다"로 틀려도 값은 도착당 이력 1건이다 —
// 그쪽으로 기운다. 단 **읽음 처리**는 창 서버가 "안 떠 있다"고 답하면 올리지 않는다(못 본 말을 읽었다고 상대에게 알리면 거짓이다).

@MainActor
extension WorkTimerStore {
    /// 대화 화면이 **떠 있을 수 있는가** — 도착 갱신(이력 조회)과 즉시 삽입의 게이트. 판정은 `MessageConversationVisibility` 하나다.
    var isMessageConversationOnScreen: Bool {
        MessageConversationVisibility.mayBeOnScreen(currentMessageConversationSignals)
    }

    /// 대화를 **실제로 보고 있는가** — 읽음 처리의 게이트(위보다 엄격: 창 서버가 "없다"고 하면 거짓).
    var isMessageConversationSeen: Bool {
        MessageConversationVisibility.isSeen(currentMessageConversationSignals)
    }

    private var currentMessageConversationSignals: MessageConversationVisibility.Signals {
        MessageConversationVisibility.Signals(
            signedIn: session != nil,
            panelVisible: isMessagePanelVisible,
            conversationViewShown: !messageConversationViewTokens.isEmpty,
            menuPresented: isMenuPresented,
            // 창 서버 질의는 로그인 + 대화 패널일 때만 한다(대화 패널이 아닌 화면에서 도착마다 창 목록을 읽지 않게).
            popoverOnScreen: (session != nil && isMessagePanelVisible) ? menuPopoverOnScreenProbe() : nil
        )
    }

    /// 대화 뷰가 화면에 섰다(`CheckMessageView.onAppear`). 표식을 넣고, 보이는 대화의 안 읽은 말을 읽음으로 올린다(멱등 — 같은 경계는 한 번).
    func messageConversationViewDidAppear(_ token: UUID) {
        messageConversationViewTokens.insert(token)
        evaluateMessageReadMarking()
    }

    /// 대화 뷰가 화면에서 내려갔다(`CheckMessageView.onDisappear`). **자기 표식만** 뺀다 — 다른 뷰의 나타남이 먼저 왔어도 남는다.
    func messageConversationViewDidDisappear(_ token: UUID) {
        messageConversationViewTokens.remove(token)
    }

    /// take_pokes 가 **소비한** 행에서 메시지를 받아들인다(drain 이 부르는 유일한 문, v0.3.31 M4).
    ///
    /// 순서가 뜻이다:
    ///  1. 보이는 대화의 상대가 보낸 행을 **곧바로** 그 대화에 넣는다(`insertConsumedMessagesIntoVisibleConversation`) — 신선도와 무관.
    ///  2. 말풍선 큐에는 예전 그대로 **신선한 것 중 이미 읽지 않은 것만** 올린다(5분 규칙 · 읽은 것 필터). 그룹 알림을 끈 줄(`quiet`, NT-02)은
    ///     말풍선에서만 빠진다(`bubbleEligibleMessageRows`) — 1 · 3 은 그 줄도 그대로 탄다(메시지함 · 안 읽은 점).
    ///     1 에서 **보고 있는 대화에 들어가 읽음으로 올라간 말**은 이 필터가 거른다 — 대화창에 방금 뜬 말을 캐릭터 머리 위로 한 번 더
    ///     띄우지 않는다(메신저가 열린 대화의 알림을 안 띄우는 것과 같다). 창 서버가 "안 떠 있다"고 하면 읽음이 안 올라가 말풍선은 그대로 뜬다.
    ///  3. 소비한 메시지 행이 **하나라도** 있으면 도착 새로고침 1회(요약 + 보이면 이력). 말풍선 큐가 비었어도 부른다 — 0.3.29 는 신선도가
    ///     큐를 비우면 갱신까지 건너뛰었다(③).
    ///
    /// 확성기 줄(2026-10-30 — 계약 C3)은 이 문 **앞에서** 가른다(`partitionMegaphoneRows`): 배너 목록이 아는 줄은 버리고(대화 · 말풍선 ·
    /// 팝오버 도착 줄 · 도착 새로고침 어디에도 안 간다), 📢 로 시작하는데 아직 모르는 줄은 배너 목록을 한 번 받아 본 뒤 남은 것만 들인다.
    func receiveConsumedMessages(rows: [TakenPokeRow], now: Date) {
        let gate = partitionMegaphoneRows(rows)
        acceptConsumedMessages(rows: gate.ready, now: now)
        guard !gate.held.isEmpty else { return }
        let held = gate.held
        let generation = sessionGeneration
        let verification = requestMegaphoneBannerRefresh(verifying: Set(held.map(\.id)))
        Task { @MainActor [weak self] in
            await verification?.value
            guard let self, generation == self.sessionGeneration else { return }
            self.acceptConsumedMessages(rows: held.filter { !self.megaphoneBanner.hides(messageID: $0.id) }, now: now)
        }
    }

    /// 확성기 판정을 지난 행을 들인다(위 순서 1~3 그대로).
    private func acceptConsumedMessages(rows: [TakenPokeRow], now: Date) {
        let consumed = Self.consumedMessageEntries(rows: rows, receiptsKnown: messageReadReceiptsAvailable)
        insertConsumedMessagesIntoVisibleConversation(consumed)
        appendToMessageBubbleQueue(
            Self.freshReceivedMessages(rows: Self.bubbleEligibleMessageRows(rows), now: now)
                .filter { !isMessageAlreadyReadForBubble($0) }
        )
        guard !consumed.isEmpty else { return }
        refreshMessageHistoryOnArrival()
    }

    /// 소비한 메시지 행 → 대화 한 줄(순수). 옮김 규칙은 이력 행과 같다(본문 정규화 · 보이는 글자 없음 버림 · 보낸이 없음 버림 · 이름 폴백).
    /// 받은 말이므로 `isUnread` 는 서버가 읽음을 알면 true(방금 왔다), 모르면 nil(옛 서버 — 도장 규칙이 판정한다).
    nonisolated static func consumedMessageEntries(rows: [TakenPokeRow], receiptsKnown: Bool) -> [MessageHistoryEntry] {
        rows.compactMap { row -> MessageHistoryEntry? in
            guard PokeKind(rawServerValue: row.kind) == .message, !row.id.isEmpty, !row.fromUser.isEmpty else { return nil }
            let body = MessageBody.sanitized(row.body ?? "")
            guard MessageBody.hasVisibleContent(body) else { return nil }
            return MessageHistoryEntry(
                id: row.id,
                peerUserID: row.fromUser,
                peerName: row.fromDisplayName.isEmpty ? "사용자" : row.fromDisplayName,
                peerAvatarURL: row.fromAvatarUrl.flatMap { URL(string: $0) },
                body: body,
                createdAt: Date(timeIntervalSince1970: TimeInterval(row.createdEpoch)),
                isMine: false,
                readByPeer: nil,
                isUnread: receiptsKnown ? true : nil
            )
        }
    }

    /// 보이는 대화의 상대가 보낸 것만 **지금** 이력에 넣는다. 반환값은 넣은 개수.
    ///
    /// · 다른 사람의 말·닫힌 대화는 넣지 않는다 — 그쪽은 도착 새로고침이 요약(점)으로 알리고, 이력은 볼 때 받는다(서버 판이 정본).
    /// · 이미 있는 id 는 건드리지 않는다(서버 행이 이긴다 — 중복도 없다).
    /// · 정렬은 이력 응답과 **같은 규칙**(`sortedForMessageHistory`, 서버 순서를 모르는 새 id 는 같은 초 안에서 뒤, 그들끼리는 도착 순서)이다.
    /// · 넣은 id 는 장부에 "넣은 순간의 일련번호"(한 줄에 하나, 행 순서대로)로 적는다 — 그보다 먼저 띄운 이력 응답이 이 말을 지우지 않게
    ///   (`survivingLocalArrivals`), 그리고 같은 초 동률의 도착 순서표로(m4-fix).
    /// · 넣은 뒤 곧바로 읽음 판정을 돈다(보고 있는 대화의 말이다 — 기존 규칙 그대로 `evaluateMessageReadMarking`).
    @discardableResult
    func insertConsumedMessagesIntoVisibleConversation(_ entries: [MessageHistoryEntry]) -> Int {
        guard !entries.isEmpty, isMessageConversationOnScreen, let peer = selectedMessagePeerID else { return 0 }
        var known = Set(messageHistory.map(\.id))
        var additions: [MessageHistoryEntry] = []
        for entry in entries where entry.peerUserID == peer && !known.contains(entry.id) {
            known.insert(entry.id)
            additions.append(entry)
        }
        guard !additions.isEmpty else { return 0 }
        // 한 줄에 번호 **하나씩**, take_pokes 행 순서(= 서버 created_at 순서)대로(m4-fix). 이 번호가 곧 같은 초 동률의 도착 순서표다 —
        // 한 번 삽입에 번호 하나를 같이 주면 같은 초의 두 말이 id 사전순으로 뒤집혀 그려지고 읽음 경계를 앞 말로 올렸다(검증 P1).
        // "넣은 순간" 비교(`survivingLocalArrivals`)는 그대로 산다: 이 반복 사이에 띄운 이력은 없다(동기).
        for entry in additions { messageReadRuntime.localArrivalSerials[entry.id] = messageReadRuntime.nextSerial() }
        let merged = (messageHistory + additions).sortedForMessageHistory(
            serverOrder: messageHistoryReadSnapshot?.serverOrder,
            arrivalOrder: messageReadRuntime.localArrivalOrder
        )
        if messageHistory != merged { messageHistory = merged }
        evaluateMessageReadMarking()
        // 방금 받은 말이 사진일 수 있다(도착 줄에는 사진 칸이 없다 — 본문 '📷 사진') — 열린 대화면 사진 칸을 한 번 묻는다(2026-11-11).
        noteMessageHeadChangedForPhotos()
        return additions.count
    }
}

/// 대화 화면이 보이는가의 **순수 판정**(v0.3.31 M4). 입력은 사실들, 출력은 두 질문의 답이다.
///
/// 사실은 셋이고 각자 틀리는 방향이 다르다:
///  · `menuPresented`(`isMenuPresented`) — 두 출처의 마지막 쓰기. **떠 있는데 false** 로 남는 순서가 있다(키 상실만 오고 팝오버는 그대로).
///  · `conversationViewShown`(대화 뷰의 onAppear/onDisappear 표식 집합) — 순서에 강하다. 다만 앱 비활성으로 팝오버가 화면에서만 사라지고
///    SwiftUI 가 모르는 경로에서는 **안 보이는데 true** 로 남을 수 있다.
///  · `popoverOnScreen`(창 서버 질의) — 이 저장소가 믿는 사실(`NSWindow.isVisible` 이 거짓말한 전례). 창을 못 잡으면 nil.
enum MessageConversationVisibility {
    /// 상대(`selectedMessagePeerID`)는 여기서 보지 않는다 — 대화 패널은 상대 없이 열리지 않고(`openMessagePanel(peer:)`),
    /// 상대가 필요한 두 자리(즉시 삽입·읽음 처리)는 각자 그 상대를 꺼내며 확인한다.
    struct Signals: Equatable, Sendable {
        var signedIn: Bool
        var panelVisible: Bool
        var conversationViewShown: Bool
        var menuPresented: Bool
        var popoverOnScreen: Bool?
    }

    /// 떠 있을 수 있는가(도착 갱신 · 즉시 삽입). **긍정 신호 하나면 참**이다 — 틀려도 값은 도착당 이력 1건이고, 거짓으로 틀리면 신고 그대로
    /// "다시 들어가야 뜬다"가 된다. 대화 패널·로그인은 필수(닫힌 대화에 조회를 붙이지 않는다).
    static func mayBeOnScreen(_ s: Signals) -> Bool {
        guard s.signedIn, s.panelVisible else { return false }
        return s.conversationViewShown || s.menuPresented || s.popoverOnScreen == true
    }

    /// 실제로 보고 있는가(읽음 처리). 위가 참이고 **창 서버가 "안 떠 있다"고 하지 않을 때**만 참이다 — 못 본 말을 읽었다고 올리면
    /// 상대 화면의 1 이 지워지고 이 맥의 점도 안 뜬다(되돌릴 길이 없다). 창 서버가 모르면(nil) 생명주기 신호를 믿는다.
    static func isSeen(_ s: Signals) -> Bool {
        mayBeOnScreen(s) && s.popoverOnScreen != false
    }
}

/// 읽음 절의 비관찰 장부. 스토어의 `messageReadRuntime` 하나로 들고, 로그아웃이 통째로 새것으로 바꾼다.
@MainActor
final class MessageReadRuntime {
    /// 요청·정산 순서의 단조 증가 번호. 응답 도착 순서가 아니라 **띄운 순서**가 서버 상태의 순서다.
    private(set) var serial = 0
    /// 마지막으로 반영한 이력 요청의 번호(늦게 온 옛 이력이 새 이력을 덮지 않게).
    var lastAppliedHistorySerial = 0
    var activityTask: Task<Void, Never>?
    var activityAgain = false
    var activityWantsHistory = false
    var lastMenuRefreshAt: Date = .distantPast
    var markInFlight: Set<String> = []
    var markAgain: Set<String> = []
    /// 새로고침이 **이력을 건너뛴** 마지막 순간의 일련번호(m-fix F1). nil = 그 뒤에 띄운 이력이 반영됐다(낡지 않았다).
    /// 볼 사람이 없어 건너뛴 계기(닫힌 팝오버에 온 읽음·새 말)를, 대화가 보이는 채로 팝오버를 다시 열 때 스로틀과 무관하게 받는 근거다.
    private(set) var historyStaleSerial: Int?
    /// 스로틀 우회를 **다 쓴** 낡음 표시(m-fix2 · m-reverify R3). 그 표시보다 나중에 띄운 이력 조회가 실패로 끝났을 때 적힌다 —
    /// 같은 표시로는 다시 우회하지 않는다. 새 계기는 더 큰 번호로 표시를 옮기므로 다시 한 번 우회한다.
    private(set) var staleBypassSpentSerial: Int?
    /// 합치기 창(m-fix2 · 부록 B-2). nil = 열린 창 없음.
    var activityWindowTask: Task<Void, Never>?
    /// 창에 모인 **마지막 계기**의 순간(그때의 `serial`). 이보다 나중에 띄운 조회만 그 계기를 반영한다.
    var activityWindowSerial = 0
    /// 마지막으로 **띄운**(응답 여부와 무관) 요약·이력 요청의 번호. 창이 닫힐 때 "이미 맡은 조회가 있나"의 근거다.
    private(set) var lastSummaryLaunchSerial = 0
    private(set) var lastHistoryLaunchSerial = 0
    /// 보이는 대화에 **즉시 삽입한** 도착분(v0.3.31 M4): 메시지 id → 넣은 순간의 일련번호(한 줄에 하나 — take_pokes 행 순서대로 커진다).
    /// 그보다 **먼저 띄운** 이력 응답은 그 말을 모를 수 있으므로 판을 갈 때 이 말을 남기고, **나중에 띄운** 응답이 오면 서버가 이긴다.
    /// 같은 표가 서버가 아직 모르는 말끼리의 **같은 초 도착 순서**다(m4-fix · `sortedForMessageHistory(arrivalOrder:)`).
    var localArrivalSerials: [String: Int] = [:]
    /// 대화 기록에 **즉시 넣은** 찌르기(v0.3.65 — take_pokes 소비분): 찌르기 id → 넣은 순간의 일련번호. 위 표와 같은 규칙이다
    /// (그보다 먼저 띄운 이력 응답은 그 찌르기를 지우지 않고, 나중에 띄운 응답이 오면 서버가 이긴다 · 같은 초의 도착 순서표).
    var pokeLocalArrivalSerials: [String: Int] = [:]
    /// 전송 성공 응답의 **서버 행 확정**으로 세운 내 말(2026-10-30 안정화): 메시지 id → (세운 순간의 일련번호, 세운 시각).
    /// 도착분(`localArrivalSerials`)과 표를 나누는 이유는 남기는 규칙이 다르기 때문이다 — `survivingConfirmedSentRows`.
    var confirmedSentRows: [String: ConfirmedSentRow] = [:]
    /// 전송 멱등 키 장부(2026-10-30 안정화). 계정에 묶인다 — 로그아웃이 이 장부를 통째로 바꿔 깃발·기억을 함께 지운다.
    var sendLedger = MessageSendLedger()

    struct ConfirmedSentRow: Equatable {
        let serial: Int
        let insertedAt: Date
    }

    /// 서버 행 확정으로 세운 내 말을 남기는 상한(초). 그동안 그 id 를 실은 이력이 안 오면(보관 창 밖 · 서버에서 사라짐) 서버가 이긴다.
    nonisolated static let confirmedSentRetentionSeconds: TimeInterval = 60

    nonisolated init() {}

    /// 서버가 아직 모르는 줄들의 같은 초 **도착 순서표**: 즉시 삽입한 도착분 ∪ 서버 행 확정으로 세운 내 말(한 일련번호 눈금).
    /// 이력을 세울 때·즉시 삽입할 때·대화 묶음을 만들 때 **이 표 하나**를 넘긴다 — 한 자리만 다른 표를 보면 화면 순서와
    /// 읽음 경계 판정의 자리 순서가 갈린다(`messageThreads` 주석).
    var localArrivalOrder: [String: Int] {
        guard !confirmedSentRows.isEmpty else { return localArrivalSerials }
        var order = localArrivalSerials
        for (id, row) in confirmedSentRows where order[id] == nil { order[id] = row.serial }
        return order
    }

    /// 일련번호 `historySerial` 로 띄운 이력 응답(`server`)을 반영할 때 **남겨야 할 내 말**(서버 행 확정분)을 고르고 장부를 정리한다.
    ///  · 세운 **뒤에** 띄운 응답이 그 id 를 실었으면 → 서버 행이 이긴다(장부에서 뺀다). 그 뒤의 응답은 번호 가드상 이보다 나중 것뿐이다.
    ///  · 세운 **앞에** 띄운 응답이 그 id 를 실었으면 → 그 줄은 서버 행으로 선다(남기지 않는다 — 한 줄). 장부는 남긴다.
    ///  · 응답에 없으면 → 남긴다. 전송 전에 띄운 조회는 그 말을 모르고, 뒤에 띄운 조회도 복제 지연·늦은 커밋이면 모를 수 있다.
    ///  · 세운 지 60초가 지났으면 → 서버가 답할 시간을 충분히 줬다. 장부에서 빼고, 응답에 없으면 남기지 않는다(서버가 이긴다).
    /// 남기는 줄은 **지금 이력에 있는 그 줄**이다(도착분과 같은 규칙 — 다른 자리가 걷어 낸 줄을 되살리지 않는다).
    func survivingConfirmedSentRows(
        historySerial: Int,
        current: [MessageHistoryEntry],
        server: [MessageHistoryEntry],
        now: Date
    ) -> [MessageHistoryEntry] {
        guard !confirmedSentRows.isEmpty else { return [] }
        let serverIDs = Set(server.map(\.id))
        var keepIDs: Set<String> = []
        for (id, row) in confirmedSentRows {
            let known = serverIDs.contains(id)
            let expired = now.timeIntervalSince(row.insertedAt) >= Self.confirmedSentRetentionSeconds
            if (known && historySerial > row.serial) || expired {
                confirmedSentRows[id] = nil
            } else if !known {
                keepIDs.insert(id)
            }
        }
        guard !keepIDs.isEmpty else { return [] }
        var seen: Set<String> = []
        return current.filter { keepIDs.contains($0.id) && seen.insert($0.id).inserted }
    }

    /// `survivingLocalArrivals` 의 찌르기 짝(v0.3.65). 규칙은 글자 그대로 같다 — 타입만 다르다.
    func survivingLocalPokeArrivals(
        historySerial: Int,
        current: [MessagePokeLogEntry],
        server: [MessagePokeLogEntry]
    ) -> [MessagePokeLogEntry] {
        guard !pokeLocalArrivalSerials.isEmpty else { return [] }
        let serverIDs = Set(server.map(\.id))
        var keepIDs: Set<String> = []
        for (id, inserted) in pokeLocalArrivalSerials {
            if serverIDs.contains(id) || historySerial > inserted {
                pokeLocalArrivalSerials[id] = nil
            } else {
                keepIDs.insert(id)
            }
        }
        guard !keepIDs.isEmpty else { return [] }
        var seen: Set<String> = []
        return current.filter { keepIDs.contains($0.id) && seen.insert($0.id).inserted }
    }

    /// 일련번호 `historySerial` 로 띄운 이력 응답(`server`)을 반영할 때 **남겨야 할 즉시 삽입분**을 고르고 장부를 정리한다.
    ///  · 응답에 같은 id 가 있으면 → 서버 행이 이긴다(장부에서 뺀다).
    ///  · 응답이 삽입보다 **나중에** 띄운 것인데 없으면 → 서버가 답했다(보관 창 밖 등). 장부에서 빼고 남기지 않는다.
    ///  · 응답이 삽입보다 **먼저** 띄운 것이면 → 그 조회는 이 말을 모를 수 있다. 지금 이력에 있는 그 줄을 남긴다.
    func survivingLocalArrivals(
        historySerial: Int,
        current: [MessageHistoryEntry],
        server: [MessageHistoryEntry]
    ) -> [MessageHistoryEntry] {
        guard !localArrivalSerials.isEmpty else { return [] }
        let serverIDs = Set(server.map(\.id))
        var keepIDs: Set<String> = []
        for (id, inserted) in localArrivalSerials {
            if serverIDs.contains(id) || historySerial > inserted {
                localArrivalSerials[id] = nil
            } else {
                keepIDs.insert(id)
            }
        }
        guard !keepIDs.isEmpty else { return [] }
        var seen: Set<String> = []
        return current.filter { keepIDs.contains($0.id) && seen.insert($0.id).inserted }
    }

    func nextSerial() -> Int {
        serial += 1
        return serial
    }

    /// 요약 요청을 띄운다(번호를 받고 "띄움"을 적는다).
    func nextSummarySerial() -> Int {
        let next = nextSerial()
        lastSummaryLaunchSerial = next
        return next
    }

    /// 이력 요청을 띄운다(번호를 받고 "띄움"을 적는다).
    func nextHistorySerial() -> Int {
        let next = nextSerial()
        lastHistoryLaunchSerial = next
        return next
    }

    /// 이번 계기가 이력을 건너뛰었다. 지금까지의 번호로 적는다 — 이보다 **나중에 띄운** 이력만 이 표시를 지운다.
    func markHistoryStale() {
        historyStaleSerial = serial
    }

    /// 일련번호 `appliedSerial` 로 띄운 이력이 반영됐다. 낡음 표시보다 나중에 띄운 것이면 지운다(먼저 띄운 늦은 응답은 못 지운다).
    func clearHistoryStale(appliedSerial: Int) {
        guard let stale = historyStaleSerial, appliedSerial > stale else { return }
        historyStaleSerial = nil
    }

    /// 일련번호 `failedSerial` 로 띄운 이력이 실패로 끝났다(5xx·네트워크). 낡음 표시보다 나중에 띄운 것이면 그 표시의 우회를 다 썼다
    /// (먼저 띄운 조회의 실패는 이 표시를 맡은 적이 없으니 우회를 빼앗지 않는다 — `clearHistoryStale` 과 같은 비교).
    func noteHistoryFailed(serial failedSerial: Int) {
        guard let stale = historyStaleSerial, failedSerial > stale else { return }
        staleBypassSpentSerial = stale
    }

    /// 팝오버 열기가 이 낡음 표시로 60초 스로틀을 건너뛸 수 있는가(표시가 있고, 그 표시의 우회를 아직 안 썼다).
    var staleHistoryMayBypassThrottle: Bool {
        guard let stale = historyStaleSerial else { return false }
        return stale != staleBypassSpentSerial
    }

    /// 로그아웃에서 부른다. 도는 새로고침과 열린 합치기 창은 끊는다(세대 가드가 결과를 버리지만 왕복 자체를 줄인다).
    func cancelAll() {
        activityTask?.cancel()
        activityTask = nil
        activityWindowTask?.cancel()
        activityWindowTask = nil
    }
}

// D-base: 순수 규칙(읽음 값 타입 · `MessageUnreadRules` · 정렬 · `MessageThreadBuilder`)과 안내 문장은 코어 `MessageRules.swift` 로 옮겼다.

/// 전송 멱등 키 장부(2026-10-30 안정화 — 순수 값). `MessageReadRuntime.sendLedger` 로 들고, 로그아웃이 장부째 바꾼다.
///
/// 서버(`send_message(p_to, p_body, p_client_message_id)`)는 같은 (보낸이, 키)를 두 번 받으면 행을 하나만 두고 그 행을
/// `duplicate` 로 돌려준다. 그래서 키는 **"같은 한 번의 전송 의도"**의 이름이어야 한다 — 이 장부가 그 경계를 정한다:
///  · 전송마다 새 키(UUID 소문자).
///  · 단, **서버의 답을 못 받은** 전송(저장됐는지 모른다)은 (상대, 본문, 키, 시각)을 기억하고, 10분 안에 **같은 상대에게
///    같은 본문**을 보내면 그 키를 다시 쓴다 — 사용자의 "다시 보내기"가 두 통이 되지 않는다.
///  · 서버가 확정 답(ok · 거절 status)을 준 전송은 기억하지 않는다 — 같은 말을 일부러 두 번 보내는 것은 정상 사용이다.
///  · 본문 비교는 **전선에 실리는 값**(`MessageBody.validate` 의 정규화 본문)으로 한다. 다른 글에 같은 키를 실으면 서버는 앞 글을
///    돌려주고 새 글은 조용히 사라진다 — 그래서 한 글자라도 다르면 새 키다.
/// `serverConfirmsRows` 는 "이 서버는 키로 중복을 거른다"의 증거(이 실행에서 ok 응답에 message_id 를 본 적이 있다)다.
/// 응답 유실 **자동** 재시도만 이 깃발을 본다 — 수동 재전송의 키 재사용은 옛 서버에서도 해가 없다(옛 서버는 키를 버린다).
struct MessageSendLedger: Equatable {
    struct Unanswered: Equatable {
        let peer: String
        let body: String
        let key: String
        let at: Date
    }

    /// 답을 못 받은 전송의 키를 다시 쓰는 창(초). 서버는 메시지를 24시간 두므로 그 안쪽이고, 이보다 늦게 같은 말을 보내면 새 말로 본다.
    static let reuseWindowSeconds: TimeInterval = 600
    /// 기억하는 개수 상한(장애가 길어도 장부가 자라지 않게 — 오래된 것부터 버린다).
    static let capacity = 16

    private(set) var unanswered: [Unanswered] = []
    var serverConfirmsRows = false

    init() {}

    /// 이번 전송의 키. 10분 안에 답을 못 받은 같은 (상대, 본문)이 있으면 그 키, 아니면 새 키.
    mutating func key(peer: String, body: String, now: Date) -> String {
        prune(now: now)
        let wire = Self.wireBody(body)
        if let hit = unanswered.last(where: { $0.peer == peer && $0.body == wire }) { return hit.key }
        return UUID().uuidString.lowercased()
    }

    /// 답을 못 받았다 — 이 키를 기억한다. 같은 키가 이미 있으면 **처음 시각**을 지킨다(창은 첫 실패에서 잰다).
    mutating func rememberUnanswered(peer: String, body: String, key: String, at: Date) {
        prune(now: at)
        guard !unanswered.contains(where: { $0.key == key }) else { return }
        unanswered.append(Unanswered(peer: peer, body: Self.wireBody(body), key: key, at: at))
        if unanswered.count > Self.capacity { unanswered.removeFirst(unanswered.count - Self.capacity) }
    }

    /// 서버가 이 키에 답했다(ok · 거절) — 잊는다.
    mutating func settle(key: String) {
        unanswered.removeAll { $0.key == key }
    }

    private mutating func prune(now: Date) {
        unanswered.removeAll { now.timeIntervalSince($0.at) >= Self.reuseWindowSeconds }
    }

    /// 전선에 실리는 본문(공용 서비스가 보내는 바로 그 값). 보낼 수 없는 본문(빈 글·초과)은 네트워크를 안 타므로 원문 그대로 둔다.
    static func wireBody(_ body: String) -> String {
        if case .ok(let normalized) = MessageBody.validate(body) { return normalized }
        return body
    }
}
