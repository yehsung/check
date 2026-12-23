// 〔판 16 · 12-18 4번 · 대표 #d_S8FOvbAXA8bE〕 이미 읽은 대화 알림 · 지난 근무 확인 알림을 알림 창과 앱 아이콘 숫자(런처가 알림 수로 센다)에서 저절로 지운다.
// 서버 그대로. 지우는 근거는 **알림이 뜬 뒤에 서버에서 새로 받은 값**뿐이다 — 알림이 막 왔는데 아직 다시 읽지 않은 값으로 지우지 않는다.
//   · 1:1 메시지(message:<상대>) — 이력을 알림 뒤에 받았고 그 상대에게 안 읽은 말이 없다(앱 안 · 맥에서 읽음).
//   · 그룹 대화방(team:<방>) — 방별 안 읽은 수를 알림 뒤에 받았고 그 방이 0이다(멘션 알림 포함).
//   · '아직 근무 중이에요?'(work-ask) — 알림 뒤 생존 신호가 닿았거나, 알림 뒤 새로 읽은 카드가 근무 안 함이다.
//   · '근무를 끝냈어요'(work-ended) — 앱이 앞에 있고 알림 뒤 카드를 새로 읽었다(지금 탭 한 줄이 말한다).
// 묶음 요약(group summary)은 묶음의 알림이 다 지워지면 함께 지운다. 열쇠가 없는 알림(옛 판이 띄운 것 · 대결 신청 등)은 건드리지 않는다.
package com.yehsung.aingcheck.android.push

import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import androidx.compose.runtime.snapshotFlow
import com.yehsung.aingcheck.android.lifecycle.AppLifecycle
import com.yehsung.aingcheck.feature.phone.app.PhoneAppModel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch

object NotificationSweep {
    const val EXTRA = "aing.sweep"
    const val WORK_ASK = "work-ask"
    const val WORK_ENDED = "work-ended"
    private const val MESSAGE = "message:"
    private const val TEAM = "team:"

    fun messageKey(peer: String): String = MESSAGE + peer.lowercase()
    fun teamKey(team: String): String = TEAM + team.lowercase()

    /** 떠 있는 알림 하나(시각은 1970 기준 초). */
    data class Note(val tag: String?, val id: Int, val group: String?, val key: String?, val postedAt: Double, val isSummary: Boolean)

    /** 지우는 근거(시각은 1970 기준 초 · 모르면 null). */
    data class Facts(
        val unreadPeers: Set<String>,
        val messagesAt: Double?,
        val unreadTeams: Set<String>,
        val teamsAt: Double?,
        val workOpen: Boolean,
        val workAt: Double?,
        val touchOkAt: Double?,
        val foreground: Boolean,
    )

    private fun after(at: Double?, posted: Double): Boolean = at != null && at > posted

    /** 지울 알림. */
    fun stale(notes: List<Note>, f: Facts): List<Note> {
        val gone = notes.filter { n ->
            val key = n.key ?: return@filter false
            when {
                key.startsWith(MESSAGE) -> after(f.messagesAt, n.postedAt) && key.removePrefix(MESSAGE) !in f.unreadPeers
                key.startsWith(TEAM) -> after(f.teamsAt, n.postedAt) && key.removePrefix(TEAM) !in f.unreadTeams
                key == WORK_ASK -> after(f.touchOkAt, n.postedAt) || (after(f.workAt, n.postedAt) && !f.workOpen)
                key == WORK_ENDED -> f.foreground && after(f.workAt, n.postedAt)
                else -> false
            }
        }
        if (gone.isEmpty()) return gone
        val left = notes - gone.toSet()
        val summaries = left.filter { s ->
            s.isSummary && s.group != null && gone.any { it.group == s.group } && left.none { !it.isSummary && it.group == s.group }
        }
        return gone + summaries
    }
}

/** 앱 모델의 값이 바뀔 때마다(앱 앞 · 뒤 포함) 떠 있는 알림을 훑어 지운다. 로그아웃 중이면 아무것도 안 한다(로그아웃이 전부 지운다). */
class NotificationSweeper(
    private val context: Context,
    private val phone: PhoneAppModel,
    private val lifecycle: AppLifecycle,
    private val scope: CoroutineScope,
) {
    @OptIn(FlowPreview::class)
    fun start() {
        scope.launch {
            snapshotFlow { facts(foreground = false) }
                .combine(lifecycle.isForeground) { f, fg -> f?.copy(foreground = fg) }
                .distinctUntilChanged()
                .debounce(SETTLE_MILLIS)
                .collect { f -> if (f != null) sweep(context, f) }
        }
    }

    private fun facts(foreground: Boolean): NotificationSweep.Facts? {
        if (!phone.session.isSignedIn) return null
        val messages = phone.messages
        val teamChat = phone.teamChat
        return NotificationSweep.Facts(
            unreadPeers = messages.unreadPeerIDs.map { it.lowercase() }.toSet(),
            messagesAt = messages.historyFetchedAt?.timeIntervalSince1970,
            unreadTeams = teamChat.unreadItems.filterValues { (it.unread ?: 0) > 0 }.keys.map { it.lowercase() }.toSet(),
            teamsAt = teamChat.unreadFetchedAt?.timeIntervalSince1970,
            workOpen = phone.now.isMyWorkOpen,
            workAt = phone.now.lastRefreshedAt?.timeIntervalSince1970,
            touchOkAt = phone.work.lastTouchOkAt?.timeIntervalSince1970,
            foreground = foreground,
        )
    }

    companion object {
        /** 값이 몰려 바뀔 때(새로고침 한 번에 여럿) 한 번만 훑는다. */
        const val SETTLE_MILLIS: Long = 500

        /** 떠 있는 이 앱 알림을 읽어 지운다(시험이 부른다). */
        internal fun sweep(context: Context, facts: NotificationSweep.Facts) {
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            val notes = try {
                manager.activeNotifications.filter { it.packageName == context.packageName }.map {
                    NotificationSweep.Note(
                        tag = it.tag, id = it.id, group = it.notification.group,
                        key = it.notification.extras?.getString(NotificationSweep.EXTRA),
                        postedAt = it.postTime / 1000.0,
                        isSummary = it.notification.flags and Notification.FLAG_GROUP_SUMMARY != 0,
                    )
                }
            } catch (_: RuntimeException) {
                return
            }
            NotificationSweep.stale(notes, facts).forEach { manager.cancel(it.tag, it.id) }
        }
    }
}
