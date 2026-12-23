// 원본: Sources/CheckMobileKit/Push/PushPayload.swift(PushKind 이름·문구) @ ios-1011(988609b) — E§6.5 채널 표
// 채널 id 는 서버·push-send 와 맺은 계약이다(K7: 앱이 data.type 으로 고른다). 이름을 바꾸면 사용자가 꺼 둔 채널 설정이 사라진다.
// work_check 는 끌 수 없다(서버 set_push_prefs 허용 목록 밖) — 앱 안 토글 키가 없다. 시스템 채널은 사용자가 끌 수 있다(두 겹 스위치, E§6.5).
//
// 〔판 10 · WP-18〕 새 푸시 아홉(계약 §5-2 · G07 · 07a 초안 — kind 글자 = 채널 id): 그룹 대화방 · 그룹 가입 요청 · 그룹 가입 결과 · 대결 신청 여섯.
// 중요도는 대화방 · 신청 HIGH, 결과 DEFAULT. 앱 안 토글은 대화방 하나(PushPrefs 에 `team_chat` 칸이 있는 것 — 설정 화면 종류 표가 정한다),
// 나머지는 시스템 채널로만 끈다. `report_admin` 은 채널을 만들지 않는다(A-18 — 운영 화면이 없어 판정이 버린다).
// 〔다듬기 3 · 대표 DV-09〕 그룹 셋('그룹 대화방' · '그룹 가입 요청' · '그룹 가입 결과')은 **그룹 화면 문이 열릴 때** 만든다 — 시작할 때 만들면 legacy(켜는 날 전)에도
// 시스템 알림 설정에 '그룹' 글자가 보인다. 한 번 만들면 지우지 않는다(되돌리는 날에도 — 사용자가 바꾼 설정을 잃지 않게). 그 채널 푸시가 먼저 와도
// 게시 직전에 만든다([NotificationChannels.ensureFor] — NotificationPoster). 대결 신청 여섯은 이름에 '그룹'이 없어 시작할 때 그대로 만든다.
package com.yehsung.aingcheck.android.push

import android.content.Context
import androidx.core.app.NotificationChannelCompat
import androidx.core.app.NotificationManagerCompat
import com.yehsung.aingcheck.android.routing.AingDuelGame
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.first

/** 알림 중요도(android.app.NotificationManager.IMPORTANCE_* 와 같은 값 — 순수 시험이 Android 없이 닿게 숫자로 둔다). */
enum class ChannelImportance(val value: Int) {
    DEFAULT(3),
    HIGH(4),
}

/** 푸시 종류 = 채널(서버 push_outbox.kind · client_devices.push_prefs 키와 같은 글자). */
enum class AingChannel(
    val id: String,
    val title: String,
    val description: String,
    val importance: ChannelImportance,
    /** 서버 `set_push_prefs` 가 받는 키(null = 끌 수 없다 — work_check). 앱 안 토글이 서는지는 설정 화면 종류 표(NotificationTwoLayer)가 정한다. */
    val prefsKey: String?,
    /** 〔WP-18〕 대결 신청 채널이면 그 게임(받은 신청 라우트 `<게임>/invite/<id>`). */
    val duelGame: AingDuelGame? = null,
    /** 〔다듬기 3〕 그룹 채널 — 시작할 때가 아니라 그룹 화면 문이 열릴 때(또는 그 푸시를 게시하기 직전에) 만든다(DV-09). */
    val groupGated: Boolean = false,
) {
    MESSAGE("message", "메시지", "누가 나에게 메시지를 보내면", ChannelImportance.HIGH, "message"),
    GOMOKU_INVITE("gomoku_invite", "오목 신청", "누가 오목 대결을 신청하면", ChannelImportance.HIGH, "gomoku_invite"),
    CHESS_INVITE("chess_invite", "체스 신청", "누가 체스 대결을 신청하면", ChannelImportance.HIGH, "chess_invite"),
    // 〔판 16 다음 · A09〕 신고 검토 마침(report_done)도 이 채널로 온다 — 설명도 둘을 말한다(아이폰 설정 줄과 같은 말).
    FEEDBACK_REPLY("feedback_reply", "제보 답장", "보낸 제보에 답장이 오거나 신고 검토가 끝나면", ChannelImportance.DEFAULT, "feedback_reply"),
    WORK_CHECK("work_check", "근무 확인", "폰으로 연 근무를 오래 확인하지 않으면", ChannelImportance.HIGH, null),

    // ---- 〔판 10 · WP-18〕 그룹 셋(group 모드에서만 온다)
    TEAM_CHAT("team_chat", "그룹 대화방", "내 그룹 대화방에 새 글이 오면", ChannelImportance.HIGH, "team_chat", groupGated = true),
    TEAM_JOIN_REQUEST("team_join_request", "그룹 가입 요청", "내가 관리하는 그룹에 가입 요청이 오면", ChannelImportance.HIGH, "team_join_request", groupGated = true),
    TEAM_JOIN_RESULT("team_join_result", "그룹 가입 결과", "보낸 가입 요청이 승인되거나 거절되면", ChannelImportance.DEFAULT, "team_join_result", groupGated = true),

    // ---- 〔판 10 · WP-18〕 대결 신청 여섯(오목 · 체스는 위). 체스와 같이 누르기만 — [수락] 없음(A-17). [수락]은 오목 하나.
    TETRIS_INVITE("tetris_invite", "테트리스 신청", "누가 테트리스 대결을 신청하면", ChannelImportance.HIGH, "tetris_invite", AingDuelGame.TETRIS),
    REVERSI_INVITE("reversi_invite", "아잉 뒤집기 신청", "누가 아잉 뒤집기 대결을 신청하면", ChannelImportance.HIGH, "reversi_invite", AingDuelGame.REVERSI),
    CROSSY_DUEL_INVITE("crossy_duel_invite", "1:1 길건너 신청", "누가 1:1 길건너 대결을 신청하면", ChannelImportance.HIGH, "crossy_duel_invite", AingDuelGame.CROSSY),
    ALKKAGI_INVITE("alkkagi_invite", "알까기 신청", "누가 알까기 대결을 신청하면", ChannelImportance.HIGH, "alkkagi_invite", AingDuelGame.ALKKAGI),
    RUMMY_INVITE("rummy_invite", "아잉 큐브 초대", "누가 아잉 큐브 방에 나를 초대하면", ChannelImportance.HIGH, "rummy_invite", AingDuelGame.RUMMY),
    MAHJONG_INVITE("mahjong_invite", "아잉 마작 초대", "누가 아잉 마작 방에 나를 초대하면", ChannelImportance.HIGH, "mahjong_invite", AingDuelGame.MAHJONG);

    companion object {
        fun fromId(id: String): AingChannel? = entries.firstOrNull { it.id == id }
    }
}

object NotificationChannels {
    /** 시작할 때 만드는 채널(판 9 다섯 + 대결 신청 여섯 — 이름에 '그룹'이 없다). */
    val startChannels: List<AingChannel> = AingChannel.entries.filter { !it.groupGated }

    /** 그룹 화면 문이 열릴 때 만드는 채널(그룹 대화방 · 가입 요청 · 가입 결과). */
    val groupChannels: List<AingChannel> = AingChannel.entries.filter { it.groupGated }

    /**
     * 시작할 때 만드는 채널을 만든다(멱등 — 같은 id 로 다시 만들면 이름·설명만 갱신되고 사용자가 바꾼 중요도는 남는다).
     * 〔다듬기 3〕 그룹 셋은 여기서 만들지 않는다([ensureGroup]) — legacy 시스템 설정에 '그룹' 글자가 보이지 않게(DV-09).
     */
    fun ensure(context: Context) = create(context, startChannels)

    /** 〔다듬기 3〕 그룹 셋을 만든다(그룹 화면 문이 열렸다 — 멱등 · 지우지 않는다). */
    fun ensureGroup(context: Context) = create(context, groupChannels)

    /** 〔다듬기 3〕 게시 직전: 그 채널이 아직 없으면 만든다(그룹 문을 알기 전에 그룹 푸시가 먼저 와도 버려지지 않게). */
    fun ensureFor(context: Context, channel: AingChannel) {
        val manager = NotificationManagerCompat.from(context)
        if (manager.getNotificationChannelCompat(channel.id) == null) create(context, listOf(channel))
    }

    /**
     * 〔다듬기 3〕 그룹 화면 문([groupsOpen] — 서버 문 `groupsOpen`, 글자 문 DV-09 와 같은 값)이 처음 열리는 순간 [ensure] 를 한 번 부른다.
     * 그 뒤로는 따라가지 않는다(만든 채널은 지우지 않으므로 닫혀도 할 일이 없다). 수집은 부르는 쪽 범위(앱 mainScope)가 쥔다.
     */
    suspend fun followGroupGate(groupsOpen: Flow<Boolean>, ensure: () -> Unit) {
        groupsOpen.first { it }
        ensure()
    }

    private fun create(context: Context, channels: List<AingChannel>) {
        NotificationManagerCompat.from(context).createNotificationChannelsCompat(
            channels.map { channel ->
                NotificationChannelCompat.Builder(channel.id, channel.importance.value)
                    .setName(channel.title)
                    .setDescription(channel.description)
                    .setShowBadge(true)
                    .build()
            },
        )
    }

    /** 시스템에서 꺼진 채널인가(설정 행의 "시스템에서 꺼짐 → 설정 열기", E§6.5). 채널이 없으면 null. */
    fun isBlockedBySystem(context: Context, channel: AingChannel): Boolean? =
        NotificationManagerCompat.from(context).getNotificationChannelCompat(channel.id)?.let {
            it.importance == NotificationManagerCompat.IMPORTANCE_NONE
        }
}
