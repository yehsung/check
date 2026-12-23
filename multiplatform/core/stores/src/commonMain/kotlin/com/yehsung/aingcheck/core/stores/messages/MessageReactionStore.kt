// 〔판 13 · 반응 #d_3wiDGkXmO7pY "1대1 메세지에도 ㄱ"〕 1:1 메시지 이모지 반응 — 계약 .claude/chat-asks-1206/server/REACTIONS-HIDE-contract.md §3
//
// 1:1 읽기 함수(이력 · 지난 쪽 · 목록)는 바뀌지 않았다 — 반응은 `message_reactions(p_peer, p_ids)` 로 따로 읽는다. 지키는 것:
//  ① 문: 폰 조립만 켠다([enabled] — Windows v1 동결은 요청 0 · 칩 없음) ∧ 서버 스위치 `chat_reactions`(그룹 대화방과 같은 값) ∧ 이번 실행에 문이
//     닫히지 않음(`not_enabled` · 함수 없음 404). 꺼져 있으면 **읽지도 않는다**(아무도 달 수 없으니 칩도 없다 — 요청 0).
//  ② 읽는 때(계약 §3-2 "24시간 머리 · 지난 쪽 · 막 받은 줄 셋 다"): 열린 대화의 이력이 올 때마다(열기 · 24시간 다시 읽기 · 새 말 · 다시 이음)
//     받아 둔 최근 100개 · 지난 쪽을 받았을 때 그 쪽의 id · 실시간 `message_reaction`(신호에 상대가 실려 오지만 열린 대화 하나만 다시 읽으면 된다).
//     최근 100개 읽기는 한 번에 하나 — 날아가는 동안 또 부르면 끝난 뒤 한 번 더 읽는다(그 사이 바뀐 받아 둔 id 로).
//  ③ 누르기는 그룹과 같은 규칙(ChatReactionRules.tap) — 바로 칠하고 답으로 바꾼다 · 실패면 되돌리고 한 줄 · 한 글에 한 번에 하나.
//  ④ 달 수 있는 말: 보낼 수 있는 사이(부르는 쪽이 [canSend] 로 준다 — 차단 · 탈퇴 · 같은 그룹 아님이면 메뉴 없음) · 서버 id 가 있는 말(보내는 중 ·
//     실패한 자리 말풍선 · 찌르기 줄은 다른 줄 꼴이라 애초에 오지 않는다). 확성기 줄은 반응 서버(필터가 있는 서버)에서는 대화에서 이미 빠진다
//     (MessagesStore.visibleHistory) — 그래도 남은 줄을 누르면 서버가 `not_found` 로 막는다.
//  ⑤ 대화를 다 닫으면 비운다 · 계정에 묶인다([reset]).
package com.yehsung.aingcheck.core.stores.messages

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.fetchMessageReactions
import com.yehsung.aingcheck.core.net.reactMessage
import com.yehsung.aingcheck.core.rules.text.ChatReactionChip
import com.yehsung.aingcheck.core.rules.text.ChatReactionKind
import com.yehsung.aingcheck.core.rules.text.ChatReactionRules
import com.yehsung.aingcheck.core.rules.text.ChatReactionText
import com.yehsung.aingcheck.core.session.context.SessionContext
import com.yehsung.aingcheck.core.wire.models.ChatReaction
import com.yehsung.aingcheck.core.wire.models.MessageReactionsResponse
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/** 대화 화면 아래 한 줄(그 상대의 화면에서만). [serial] 은 같은 글이 거듭 떠도 새 줄로 알게 한다. */
data class MessageReactionNotice(val peerID: String, val text: String, val serial: Int)

class MessageReactionStore(
    private val context: SessionContext,
    private val scope: CoroutineScope,
    /** 폰 조립만 켠다(Windows v1 동결 — 꺼지면 요청 0 · 칩 없음). */
    val enabled: Boolean,
    /** 열린 대화의 받아 둔 말 id(화면 차례 — 옛 것부터). 최근 100개 읽기가 끝에서 자른다. */
    private val heldIDs: (String) -> List<String> = { emptyList() },
) {
    /** 열린 대화의 받아 둔 반응(말 id 소문자 → 반응). 읽은 적 없는 말은 없음(= 칩 없음). */
    var reactions: Map<String, List<ChatReaction>> by mutableStateOf(emptyMap())
        private set

    /** 누른 뒤 답을 기다리는 말의 바로 칠한 값. */
    var overlay: Map<String, List<ChatReaction>> by mutableStateOf(emptyMap())
        private set

    var reactingIDs: Set<String> by mutableStateOf(emptySet())
        private set

    /** 이번 실행에 문이 닫혔다(`not_enabled` · 함수 없음). */
    var doorClosed: Boolean by mutableStateOf(false)
        private set

    var notice: MessageReactionNotice? by mutableStateOf(null)
        private set

    private class Epoch
    private var epoch = Epoch()
    private var peer: String? = null
    private var latestJob: Job? = null
    private var latestRerun = false
    private var noticeSerial = 0

    /** 반응 문(읽기 · 누르기 · 칩). */
    val on: Boolean get() = enabled && context.sessionStore.isSignedIn && context.serverGate.state.chatReactionsOn && !doorClosed

    /** 말 하나의 칩(바로 칠한 값 먼저). 문이 닫혔거나 꺼진 조립이면 빈 목록. */
    fun chips(messageID: String): List<ChatReactionChip> {
        if (!enabled) return emptyList()
        val id = messageID.lowercase()
        return ChatReactionRules.chips(overlay[id] ?: reactions[id] ?: return emptyList())
    }

    fun mineKey(messageID: String): String? {
        val id = messageID.lowercase()
        return ChatReactionRules.mineKey(overlay[id] ?: reactions[id] ?: return null)
    }

    /** 이 말에 반응을 달 수 있나 — 문 · 보낼 수 있는 사이([canSend]) · 답을 기다리는 중이 아님. */
    fun canReact(peerID: String, messageID: String, canSend: Boolean): Boolean =
        on && canSend && peer == peerID.lowercase() && messageID.isNotEmpty() && messageID.lowercase() !in reactingIDs

    /** 대화가 섰다 — 다른 상대면 비우고 true(읽기는 이력이 오면 — [historyDidLoad]). */
    fun conversationDidAppear(peerID: String): Boolean {
        val key = peerID.lowercase()
        if (peer == key) return false
        newEpoch()
        peer = key
        clearValues()
        return true
    }

    /** 대화를 다 닫았다. */
    fun conversationDidDisappear() {
        newEpoch()
        peer = null
        clearValues()
        notice = null
    }

    /** 이력이 왔다 — 열린 대화면 받아 둔 최근 100개를 다시 읽는다(24시간 다시 읽기 · 새 말 · 다시 이음 모두 이 문). */
    fun historyDidLoad(): Job? = refreshLatest()

    /** 지난 쪽을 받았다 — 그 쪽의 말만 읽는다(100개씩). */
    fun olderPageDidLoad(peerID: String, ids: List<String>): Job? {
        if (peer != peerID.lowercase() || ids.isEmpty()) return null
        return read(peerID, ids)
    }

    /** 실시간 `message_reaction`(본문은 버린다) — 열린 대화의 최근 100개를 다시 읽는다. */
    fun signalArrived(): Job? = refreshLatest()

    /** 〔판 16 다음 · A06〕 지운 글 — 그 글의 반응을 지운다(서버도 지웠다 · 칩이 남지 않게). */
    fun forget(messageID: String) {
        if (messageID in overlay) overlay = overlay - messageID
    }

    private fun refreshLatest(): Job? {
        val current = peer ?: return null
        if (!on) return null
        if (latestJob?.isActive == true) {
            latestRerun = true
            return latestJob
        }
        val ids = heldIDs(current).takeLast(MessageReactionsResponse.maxIDs)
        val job = read(current, ids) ?: return null
        latestJob = job
        val owner = epoch
        job.invokeOnCompletion {
            scope.launch {
                if (owner !== epoch || !latestRerun) return@launch
                latestRerun = false
                refreshLatest()
            }
        }
        return job
    }

    private fun newEpoch() {
        epoch = Epoch()
        latestJob = null
        latestRerun = false
    }

    private fun read(peerID: String, ids: List<String>): Job? {
        if (!on) return null
        val chunks = ids.map { it.lowercase() }.filter { it.isNotEmpty() }.distinct().chunked(MessageReactionsResponse.maxIDs)
        if (chunks.isEmpty()) return null
        val owner = epoch
        val generation = context.generation
        val service = context.service
        return scope.launch {
            for (chunk in chunks) {
                val response = try {
                    context.withSessionRetry { s -> service.fetchMessageReactions(s.accessToken, peerID, chunk) }
                } catch (_: Throwable) {
                    return@launch
                }
                if (owner !== epoch || generation != context.generation) return@launch
                when {
                    response == null -> {
                        doorClosed = true
                        return@launch
                    }
                    RPCStatus.isOK(response.status) -> {
                        // 돌려주지 않은 말은 반응 없음(30일 밖 · 차단 사이 — 칩을 지운다).
                        val got = response.items.orEmpty().associate { it.messageId to it.reactions }
                        reactions = reactions + chunk.associateWith { got[it].orEmpty() }
                    }
                    response.status == RPCStatus.notEnabled -> {
                        doorClosed = true
                        return@launch
                    }
                    else -> return@launch
                }
            }
        }
    }

    /** [key] 를 눌렀다(칩 · 고르개). [canSend] 는 부르는 쪽이 본 '보낼 수 있는 사이'. */
    fun react(peerID: String, messageID: String, key: String, canSend: Boolean): Job? {
        if (!canReact(peerID, messageID, canSend) || ChatReactionKind.of(key) == null) return null
        val id = messageID.lowercase()
        val tap = ChatReactionRules.tap(overlay[id] ?: reactions[id] ?: emptyList(), key)
        overlay = overlay + (id to tap.optimistic)
        reactingIDs = reactingIDs + id
        notice = null
        val owner = epoch
        val generation = context.generation
        val service = context.service
        return scope.launch {
            val response = try {
                context.withSessionRetry { s -> service.reactMessage(s.accessToken, id, tap.key, tap.on) }
            } catch (error: Throwable) {
                if (owner !== epoch || generation != context.generation) return@launch
                settle(id, null)
                if (AuthErrorRules.classify(error) != AuthErrorDisposition.cancelled) say(peerID, if (tap.on) ChatReactionText.failedOn else ChatReactionText.failedOff)
                return@launch
            }
            if (owner !== epoch || generation != context.generation) return@launch
            val effect = ChatReactionRules.effect(response?.status, tap.on, serverMissing = response == null)
            if (effect.closesDoor) doorClosed = true
            val ok = response != null && RPCStatus.isOK(response.status)
            settle(id, if (ok) response?.reactions.orEmpty() else null)
            effect.notice?.let { say(peerID, it) }
        }
    }

    private fun settle(id: String, value: List<ChatReaction>?) {
        reactingIDs = reactingIDs - id
        if (value != null) reactions = reactions + (id to value)
        overlay = overlay - id
    }

    /** 화면이 한 줄을 다 보였다. */
    fun dismissNotice(shown: MessageReactionNotice) {
        if (notice == shown) notice = null
    }

    fun reset() {
        newEpoch()
        peer = null
        clearValues()
        doorClosed = false
        notice = null
    }

    private fun clearValues() {
        if (reactions.isNotEmpty()) reactions = emptyMap()
        if (overlay.isNotEmpty()) overlay = emptyMap()
        if (reactingIDs.isNotEmpty()) reactingIDs = emptySet()
    }

    private fun say(peerID: String, text: String) {
        noticeSerial += 1
        notice = MessageReactionNotice(peerID.lowercase(), text, noticeSerial)
    }
}
