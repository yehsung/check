// 〔판 13 · A05〕 1:1 대화마다 알림 끄기 — 결재 #d_2V3yhtqpN0GN "지금 하기" · 계약 .claude/feature-survey-1206/server/A05-message-mute-contract.md
//
// 서버는 받는 사람이 끈 상대의 1:1 메시지 푸시만 거른다(글 · 안 읽은 수 · 목록 · 실시간은 그대로, 상대에게 표시 없음). 앱 몫은 대화 화면 위 종 단추 하나.
// 지키는 다섯:
//  ① 종은 이 서버에 함수가 있다고 **들었을 때만** 선다(`message_mutes_mine` 이 ok 로 답함). 모름(아직 못 읽음 · 읽기 실패)이면 서지 않는다 —
//     운영 적용 전(404 · PGRST202)에 단추를 세웠다가 누르면 사라지는 일이 없게. 함수 없음을 들으면 숨기고, 다음 대화 열기에서 다시 묻는다.
//  ② 누르면 곧바로 바뀐다(낙관). 서버가 ok 면 응답 `muted`(없으면 보낸 값)를 들이고, 거절 · 연결 실패면 **되돌리고** 한 줄을 띄운다.
//     누름 도중 함수가 없어졌다(null)면 되돌리고 종을 숨긴다(문구 없음).
//  ③ 한 상대에 왕복은 하나 — 날아가는 동안 그 종은 잠긴다.
//  ④ 읽기 도중 누른 상대는 늦게 온 목록이 덮지 않는다(누른 값이 이긴다).
//  ⑤ 계정에 묶인다 — 로그아웃 · 계정 바꾸기([reset])에 비우고, 그 전에 띄운 왕복의 답은 버린다.
// Windows 플라이아웃도 같은 대화 화면을 쓰지만 기능 동결이라 [enabled] 가 꺼진 채(요청 0 · 종 없음)다. 폰 조립만 켠다.
package com.yehsung.aingcheck.core.stores.messages

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.fetchMessageMutes
import com.yehsung.aingcheck.core.net.setMessageMute
import com.yehsung.aingcheck.core.session.context.SessionContext
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/** 종 단추 · 한 줄 글자(아이폰이 맞출 값 — 그룹 대화방 방별 끄기 글과 같은 말씨). */
object MessageMuteText {
    const val muteAction = "이 대화 알림 끄기"
    const val unmuteAction = "이 대화 알림 켜기"
    const val mutedState = "알림 꺼짐"
    const val unmutedState = "알림 켜짐"
    const val mutedNotice = "이 대화 알림을 껐어요"
    const val unmutedNotice = "이 대화 알림을 켰어요"
    const val failed = "알림 설정을 바꾸지 못했어요. 잠시 후 다시 시도해 주세요"
}

/** 대화 화면 아래 한 줄(그 상대의 화면에서만 그린다). [serial] 은 같은 글이 거듭 떠도 화면이 새 줄로 알게 한다. */
data class MessageMuteNotice(val peerID: String, val text: String, val isError: Boolean, val serial: Int)

class MessageMuteStore(
    private val context: SessionContext,
    private val scope: CoroutineScope,
    /** 폰 조립만 켠다(Windows v1 동결 — 꺼지면 요청 0 · 종 없음). */
    val enabled: Boolean,
) {
    /** 이 서버에 함수가 있나 — null 모름(종 숨김) · true 있음 · false 없음(404 · PGRST202 → 숨김). */
    var available: Boolean? by mutableStateOf(null)
        private set

    /** 내가 알림을 끈 상대(소문자 uid). 누른 값은 곧바로 든다(낙관). */
    var mutedPeerIDs: Set<String> by mutableStateOf(emptySet())
        private set

    /** 왕복이 날아가는 상대(그 종을 잠근다). */
    var savingPeerIDs: Set<String> by mutableStateOf(emptySet())
        private set

    var notice: MessageMuteNotice? by mutableStateOf(null)
        private set

    private class Epoch
    private var epoch = Epoch()
    private var readInFlight = false
    private var writeSerial = 0
    private var noticeSerial = 0
    private val lastWriteSerial = mutableMapOf<String, Int>()

    private val signedIn: Boolean get() = context.sessionStore.isSignedIn

    /** 이 상대의 대화 화면에 종을 세울까 — 켜진 조립 · 로그인 · 함수 있음을 들음 · 나 아닌 상대. 탈퇴한 상대는 화면이 따로 뺀다. */
    fun showsBell(peerID: String): Boolean {
        if (!enabled || !signedIn || available != true || peerID.isEmpty()) return false
        return !peerID.equals(context.sessionStore.userID, ignoreCase = true)
    }

    fun isMuted(peerID: String): Boolean = peerID.lowercase() in mutedPeerIDs

    fun isSaving(peerID: String): Boolean = peerID.lowercase() in savingPeerIDs

    /**
     * 끈 상대 목록을 한 번 읽는다(대화 화면이 설 때). 날아가는 중이면 겹쳐 띄우지 않는다. 함수 없음 → 종 숨김. 실패 · 모르는 낱말 → 값 그대로
     * (모름이었으면 계속 숨김).
     */
    fun refresh() {
        if (!enabled || !signedIn || readInFlight) return
        readInFlight = true
        val owner = epoch
        val generation = context.generation
        val serialAtStart = writeSerial
        val service = context.service
        scope.launch {
            val response = try {
                context.withSessionRetry { s -> service.fetchMessageMutes(s.accessToken) }
            } catch (_: Throwable) {
                if (owner === epoch && generation == context.generation) readInFlight = false
                return@launch
            }
            if (owner !== epoch || generation != context.generation) return@launch
            readInFlight = false
            if (response == null) {
                available = false
                return@launch
            }
            if (!RPCStatus.isOK(response.status)) return@launch
            val fresh = response.peerIds.orEmpty().map { it.lowercase() }.filter { it.isNotEmpty() }.toMutableSet()
            // ④ 읽는 동안 누른 상대는 누른 값(지금 [mutedPeerIDs])이 이긴다.
            for ((peer, serial) in lastWriteSerial) {
                if (serial <= serialAtStart) continue
                if (peer in mutedPeerIDs) fresh += peer else fresh -= peer
            }
            mutedPeerIDs = fresh
            available = true
        }
    }

    /** 종을 눌렀다. 곧바로 바꾸고 `message_mute_set` 을 보낸다 — 실패면 되돌리고 한 줄. */
    fun setMuted(peerID: String, muted: Boolean) {
        if (!showsBell(peerID)) return
        val key = peerID.lowercase()
        if (key in savingPeerIDs) return
        val before = key in mutedPeerIDs
        writeSerial += 1
        lastWriteSerial[key] = writeSerial
        savingPeerIDs = savingPeerIDs + key
        apply(key, muted)
        notice = null
        val owner = epoch
        val generation = context.generation
        val service = context.service
        scope.launch {
            val response = try {
                context.withSessionRetry { s -> service.setMessageMute(s.accessToken, peerID, muted) }
            } catch (error: Throwable) {
                if (owner !== epoch || generation != context.generation) return@launch
                savingPeerIDs = savingPeerIDs - key
                apply(key, before)
                if (AuthErrorRules.classify(error) != AuthErrorDisposition.cancelled) say(peerID, MessageMuteText.failed, isError = true)
                return@launch
            }
            if (owner !== epoch || generation != context.generation) return@launch
            savingPeerIDs = savingPeerIDs - key
            when {
                response == null -> {
                    apply(key, before)
                    available = false
                }
                RPCStatus.isOK(response.status) -> {
                    val value = response.muted ?: muted
                    apply(key, value)
                    say(peerID, if (value) MessageMuteText.mutedNotice else MessageMuteText.unmutedNotice, isError = false)
                }
                else -> {
                    apply(key, before)
                    say(peerID, MessageMuteText.failed, isError = true)
                }
            }
        }
    }

    /** 화면이 한 줄을 다 보였다(같은 줄일 때만 걷는다 — 그 사이 새 줄이 떴으면 남긴다). */
    fun dismissNotice(shown: MessageMuteNotice) {
        if (notice == shown) notice = null
    }

    /** 대화 화면을 다 닫았다 — 한 줄을 걷는다(함수 없음은 다음 대화 열기의 [refresh] 가 다시 묻는다). */
    fun conversationDidDisappear() {
        notice = null
    }

    fun reset() {
        epoch = Epoch()
        available = null
        mutedPeerIDs = emptySet()
        savingPeerIDs = emptySet()
        notice = null
        readInFlight = false
        writeSerial = 0
        lastWriteSerial.clear()
    }

    private fun apply(key: String, muted: Boolean) {
        val next = if (muted) mutedPeerIDs + key else mutedPeerIDs - key
        if (next != mutedPeerIDs) mutedPeerIDs = next
    }

    private fun say(peerID: String, text: String, isError: Boolean) {
        noticeSerial += 1
        notice = MessageMuteNotice(peerID, text, isError, noticeSerial)
    }
}
