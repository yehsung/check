// 원본: Sources/CheckMobileKit/Push/PushPayload.swift · PushCoordinator.swift(포그라운드 표시 규칙) @ ios-1011(988609b)
// FCM data 전용 메시지(K7) → 알림 사양. **순수 함수**다(E§6.3) — Android 없이 JVM 시험이 페이로드 정본
// (contract/push/payloads, 서버 트리거 실출력)을 넣어 잰다. 게시·PendingIntent 는 NotificationPoster 가 한다.
//
// 규칙
// - data 키는 `type` · 각 id · `title` · `body` · `category` · `thread_id`, 값은 전부 문자열(K7).
// - 모르는 `type` · 필수 id 가 없거나 모양이 틀림 → **게시하지 않는다**(Swift PushPayload: 조용히 "지금"으로 접지 않는다).
// - id 는 다듬고 소문자로(서버 uuid, PushPayload.safeID). 라우트 id 규칙과 같다(영문·숫자·`-`·`_`, 1~64자).
// - 앞에서 **보고 있는 대화**의 메시지는 숨긴다(PushCoordinator 2). 다른 종류는 앞이어도 게시한다(헤즈업).
// - 확성기(메시지 푸시의 `megaphone_id`)는 **앱이 앞이면 어느 화면이든** 숨기고 앱 배너로, 뒤면 게시하고 탭에 표식을 싣는다(눌러 들어오면
//   대화가 아니라 그 확성기 배너 — Swift PushCoordinator `isAppActive` · handleResponse @ a6791165).
// - 체스 신청(chess_invite)은 판 9 부터 Android 가 처리했다(E§6.1). 〔판 10 · WP-18 검토〕 아이폰 1.0.20 과 같이 대결 신청 일곱의 하나로 다룬다 —
//   글자 `chess/invite/<match_id>` · 태그 `chess_invite:<보낸 사람 또는 판>` · [수락] 없음(A-17 · 아이폰 CHESS_INVITE 카테고리도 액션 없음).
//   [수락]은 오목 하나에만 남는다(아이폰 GOMOKU_ACCEPT 와 같음).
// - 짧은 실행 창 안에서 끝낸다: 이 판정은 네트워크·디스크를 쓰지 않는다.
//
// 〔판 10 · WP-18〕 새 아홉(계약 §5-2 · G07 20261127100700 · 07a 20261127100750 초안 — push-send 가 SQL payload 최상위 키를 data 글자로 옮긴다):
// - team_chat `{team_id, team_name, message_id, from_display_name, preview}` → 태그 `team_chat:<team_id>`(방 하나에 알림 하나 — 서버 thread_id ·
//   collapse_key 와 같은 글자) · 묶음 "team_chat" · 누르면 그 방. 앞에서 그 방을 보고 있으면 숨기고 방만 다시 읽는다.
//   〔판 13 · 멘션 · MENTION-contract §4〕 `mention="true"` 면 태그를 `team_chat_mention:<message_id>`(서버 collapse_key 와 같은 글자)로 따로 둔다 —
//   다음 글 알림(방 태그)이 '나를 불렀어요' 한 장을 덮지 않게. message_id 가 없거나 숫자가 아니면 방 태그로 접는다(옛 판과 같은 자리).
// - team_join_request `{team_id, team_name, request_id, requester_display_name}` → 태그 `team_join_request:<team_id>` · 누르면 그 그룹 요청 화면.
// - team_join_result `{team_id, team_name, approved}` → 태그 `team_join_result:<team_id>` · 글자는 아이폰(PushPayload.route)과 같다: 승인 = `team/<id>`,
//   거절 · approved 없음 · 모양 틀림 = `teams`(아이폰 flag — 잘못 열어도 해가 없는 쪽). 알림 탭에는 표식(RouteRequest.joinResult)을 실어 앱이 승인은
//   지금 탭에서 그 그룹을 고르고, 거절은 공개 그룹 찾기를 연다(딥링크로 온 같은 글자는 그룹 상세 · 목록).
// - 대결 일곱(체스 + 07a 여섯) `{game, match_id, from_display_name, stake}` → 글자 `<게임>/invite/<match_id>`(데이터 키는 match_id 하나 — 07a ·
//   아이폰과 같음, 큐브 · 마작도 방 id 가 match_id) · 태그 `<kind>:<보낸 사람>`(같은 보낸 사람 · 같은 게임 하나로 — 서버 collapse_key 와 같은
//   글자). 보낸 사람 id 는 data `from_user_id`(Q-18 요청 — 아직 안 실림) → FCM collapse_key(`<kind>:<uuid>`) 순으로 찾고, 없으면 `<kind>:<match_id>`
//   (체스 collapse_key 는 판 id 라 늘 이쪽). [수락] 없이 누르기만(A-17) — 받은 신청 화면(그 게임 로비 — 다른 판이 흐르면 게임 탭 첫 화면)을 연다.
// - report_admin 은 버린다(A-18 — Android 에 운영 화면이 없다. 채널도 만들지 않는다).
// - 〔판 14 · B10 · #d_SYtpjKuTFxfA〕 앱이 앞일 때(어느 화면이든) 1:1 · 그룹 대화방 새 글은 **바로 게시하지 않는다** — 미리보기(제목 · 본문)와
//   게시할 뻔한 알림([PushDecision.Hide.fallback])을 함께 조정자에 넘긴다. 조정자가 앱 안 배너로 띄우면 끝, 화면이 바빠(시트 · 대결 판 …)
//   못 띄우면(`banner`) 다리(PushBridge)가 그 알림을 그대로 게시한다. 보고 있는 그 대화 · 그 방은 예전처럼 숨기기만 한다(미리보기 없음).
// - 제목 · 본문은 서버 title · body, 없으면 채널 제목 + 미리보기 · 이름으로 짓는다. id 는 모두 safeId 로 거르고 틀리면 버린다.
package com.yehsung.aingcheck.android.push

import com.yehsung.aingcheck.android.routing.AingDuelGame
import com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.feature.phone.push.PhonePushMegaphone
import com.yehsung.aingcheck.feature.phone.push.PhonePushPreview

/** 알림 버튼 하나. 누르면 앱을 연다(앱을 열지 않는 액션은 두지 않는다 — iOS w10 결정). */
data class NotificationActionSpec(val id: String, val title: String, val request: RouteRequest)

/** 게시할 알림 한 건(플랫폼 무관 설명). */
data class NotificationSpec(
    val channel: AingChannel,
    val title: String,
    val body: String,
    /** 같은 태그면 앞 알림을 갈아 끼운다(상대별 메시지 · 판별 신청 · 근무 확인 하나). */
    val tag: String,
    /** 묶음(메시지 — 상대별 알림을 한 덩이로 · 그룹 대화방 — 방별 알림을 한 덩이로). */
    val group: String?,
    /** 본문을 누르면 여는 화면. */
    val tap: RouteRequest,
    val actions: List<NotificationActionSpec>,
    /** android.app.Notification.CATEGORY_* 값. */
    val category: String,
    /** 〔판 16 · 13번〕 소리 · 진동 없이 띄운다(근무를 끝냈다는 알림 — 서버 계약 ④: 아이폰도 소리 없음). */
    val silent: Boolean = false,
    /** 〔판 16 · 4번〕 읽거나 지나면 저절로 지울 알림의 열쇠([NotificationSweep]) — 알림 extras 에 싣는다. null = 지우지 않음. */
    val sweepKey: String? = null,
)

/** 받은 data 메시지로 할 일. 셋 다 [refresh] 로 "그 스토어를 다시 읽어라"를 알린다(W2-f 가 쓴다). */
sealed interface PushDecision {
    data class Post(val spec: NotificationSpec, val refresh: AingChannel) : PushDecision
    /**
     * 게시하지 않는다 — 앞에서 그 대화를 보고 있다(대화만 다시 읽는다), 또는 **앞에서 받은 확성기**다([megaphone] — 시스템 알림 대신 앱 배너로,
     * Swift PushCoordinator `.hidden` + presentFromPush @ a6791165).
     * 〔판 14 · B10〕 또는 앞에서 받은 다른 대화 · 방의 새 글이다([preview] — 앱 안 배너로 띄울 글). 조정자가 못 띄우면 [fallback] 을 게시한다.
     */
    data class Hide(
        val route: AingRoute,
        val refresh: AingChannel,
        val megaphone: PhonePushMegaphone? = null,
        val preview: PhonePushPreview? = null,
        val fallback: NotificationSpec? = null,
    ) : PushDecision
    /** 게시하지 않는다(모르는 type · id 없음 · 모양 틀림). */
    data class Drop(val reason: String) : PushDecision
}

object NotificationSpecs {
    /** 신청 알림 [수락] 버튼 식별자(iOS PushIdentifiers.acceptAction 과 같은 글자). */
    const val ACCEPT_ACTION_ID = "GOMOKU_ACCEPT"
    const val ACCEPT_ACTION_TITLE = "수락"
    const val MESSAGE_GROUP = "message"

    /** 〔WP-18〕 그룹 대화방 알림 묶음(방별 알림을 한 덩이로). */
    const val TEAM_CHAT_GROUP = "team_chat"

    /** 〔WP-18〕 운영자 신고 푸시(A-18 — Android 는 버린다). */
    const val REPORT_ADMIN = "report_admin"

    /**
     * 〔판 16 다음 · 미룬 A09 · 대표 #d_SRA5joGpIdGa〕 신고한 사람에게 '신고 검토를 마쳤어요'(서버 계약 B14-A09 — 결과는 말하지 않는다 · 신고 id 없음).
     * 채널을 새로 두지 않고 '제보 답장' 채널을 같이 쓴다(끄는 줄도 그 하나 — 정보 덜기 · 아이폰과 같다). 글은 서버 title · body 그대로, 누르면 앱만 연다(지금 탭).
     */
    const val REPORT_DONE = "report_done"

    // android.app.Notification.CATEGORY_* (상수 값을 글자로 — 순수 시험용).
    const val CATEGORY_MESSAGE = "msg"
    const val CATEGORY_SOCIAL = "social"
    const val CATEGORY_REMINDER = "reminder"

    /**
     * [data] = RemoteMessage.data. [viewing] = 앱이 앞일 때 보고 있는 라우트(뒤면 null — 앞이어도 라우트 없는 화면이면 null).
     * [isForeground] = 앱이 앞인가(`VisibleRoute.isForeground` — 화면과 상관없이). 기본값은 viewing 이 있으면 앞(순수 시험 표 몫 — 서비스는 넘긴다).
     * [duelsEnabled] = 이 빌드의 판돈 대결 깃발(`AppConfig.duelsEnabled`). 꺼진 빌드(§8-17 #1 — 신청·수락 진입은 켜진 빌드에서만 보인다)는
     * 오목 신청 알림에 [수락] 단추를 달지 않는다 — 본문 탭(신청 화면 열기)만 남는다. 기본값은 꺼짐(안전한 쪽 — 깃발을 잊은 호출이 진입을 열지 않게).
     * 대결 일곱(체스 포함)은 깃발과 상관없이 [수락]이 없다(A-17).
     * [collapseKey] = FCM 메시지의 collapse_key(`RemoteMessage.collapseKey` — 서버 `_apns.collapse_id`). 대결 일곱의 보낸 사람을 찾는 데만 쓴다.
     */
    fun decide(
        data: Map<String, String>,
        viewing: AingRoute?,
        duelsEnabled: Boolean = false,
        isForeground: Boolean = viewing != null,
        collapseKey: String? = null,
        switchedOff: Set<String> = emptySet(),
    ): PushDecision {
        val decided = decideIgnoringSwitches(data, viewing, duelsEnabled, isForeground, collapseKey)
        val channel = (decided as? PushDecision.Post)?.spec?.channel ?: return decided
        val key = switchKey(channel) ?: return decided
        if (key !in switchedOff) return decided
        // 〔판 15 · 게임 스위치〕 쉬는 중인 게임의 신청(서버가 끄기 직전에 보낸 것뿐): 앞이면 띄우지 않고, 뒤면 [수락] 없이 게시한다 —
        // 눌러 열면 GamesStore.routeStep 이 게임 탭 + "지금은 쉬는 중인 게임이에요" 한 줄로 돌린다(아이폰 willPresent .hidden 과 같다).
        if (isForeground) return PushDecision.Hide(decided.spec.tap.route, channel)
        return decided.copy(spec = decided.spec.copy(actions = emptyList()))
    }

    /** 〔판 15 · 게임 스위치〕 대결 신청 알림의 스위치 키(계약 §2 — 테트리스 · 길건너는 1:1 키). 신청이 아니면 null. */
    fun switchKey(channel: AingChannel): String? = when (channel) {
        AingChannel.GOMOKU_INVITE -> GameSwitchKeys.gomoku
        AingChannel.CHESS_INVITE -> GameSwitchKeys.chess
        AingChannel.TETRIS_INVITE -> GameSwitchKeys.tetrisDuel
        AingChannel.REVERSI_INVITE -> GameSwitchKeys.reversi
        AingChannel.CROSSY_DUEL_INVITE -> GameSwitchKeys.crossyDuel
        AingChannel.ALKKAGI_INVITE -> GameSwitchKeys.alkkagi
        AingChannel.RUMMY_INVITE -> GameSwitchKeys.rummy
        AingChannel.MAHJONG_INVITE -> GameSwitchKeys.mahjong
        else -> null
    }

    private fun decideIgnoringSwitches(
        data: Map<String, String>,
        viewing: AingRoute?,
        duelsEnabled: Boolean,
        isForeground: Boolean,
        collapseKey: String?,
    ): PushDecision {
        val rawType = data["type"]?.trim()?.lowercase() ?: return PushDecision.Drop("type 없음")
        if (rawType == REPORT_ADMIN) return PushDecision.Drop("report_admin — Android 에 운영 화면이 없다(A-18)")
        if (rawType == REPORT_DONE) {
            val channel = AingChannel.FEEDBACK_REPLY
            return post(
                channel, data["title"]?.takeIf { it.isNotBlank() } ?: "신고 검토를 마쳤어요", data["body"].orEmpty(),
                tag = REPORT_DONE, group = null, route = AingRoute.Now, CATEGORY_SOCIAL,
            )
        }
        val channel = AingChannel.fromId(rawType) ?: return PushDecision.Drop("모르는 type '$rawType'")
        val title = data["title"]?.takeIf { it.isNotBlank() } ?: channel.title
        val body = data["body"].orEmpty()
        return when (channel) {
            AingChannel.MESSAGE -> {
                val peer = safeId(data["peer_id"]) ?: return PushDecision.Drop("message 에 peer_id 가 없거나 모양이 틀렸다")
                val route = AingRoute.Message(peer)
                // 확성기(계약 S6 — 메시지 푸시의 최상위 `megaphone_id`, 옵셔널 키 · 새 type 없음): 앱이 앞이면 **어느 화면이든** 시스템 알림 대신
                // 앱 배너(Swift `isAppActive` — 보고 있는 라우트로 가르지 않는다). 모양이 틀린 id 는 없는 것으로 접는다(평범한 메시지로 산다).
                // 뒤면 게시하고 탭에 표식을 싣는다 — 눌러 들어오면 대화가 아니라 그 확성기 배너다(메시지함 · 대화에서는 그 줄이 숨겨져 있다).
                // 태그는 확성기별: 같은 상대의 평범한 메시지 알림이 갈아 끼우지 않게(그러면 내용을 볼 길이 사라진다).
                val megaphoneID = safeId(data["megaphone_id"])
                if (megaphoneID != null) {
                    val megaphone = PhonePushMegaphone(megaphoneID, data["title"]?.takeIf { it.isNotBlank() }, body)
                    if (isForeground) return PushDecision.Hide(route, channel, megaphone)
                    return PushDecision.Post(
                        NotificationSpec(channel, title, body, tag = "megaphone-$megaphoneID", group = MESSAGE_GROUP,
                            tap = RouteRequest(route, megaphone = megaphone), actions = emptyList(), category = CATEGORY_MESSAGE),
                        refresh = channel,
                    )
                }
                if (viewing == route) return PushDecision.Hide(route, channel)
                inAppOrPost(
                    isForeground, route,
                    spec(channel, title, body, tag = "message-$peer", group = MESSAGE_GROUP, route = route, CATEGORY_MESSAGE).copy(sweepKey = NotificationSweep.messageKey(peer)),
                )
            }
            AingChannel.GOMOKU_INVITE -> {
                val match = safeId(data["match_id"]) ?: return PushDecision.Drop("gomoku_invite 에 match_id 가 없거나 모양이 틀렸다")
                invite(channel, title, body, tag = "gomoku-$match", route = AingRoute.GomokuInvite(match), duelsEnabled)
            }
            // 〔WP-18 검토 — 아이폰 맞춤〕 체스도 대결 신청 일곱의 하나: 글자 `chess/invite/<match_id>`(판 9 부터 같은 글자) · [수락] 없음.
            AingChannel.CHESS_INVITE -> duelInvite(channel, data, title, collapseKey, "체스", AingRoute::ChessInvite)
            AingChannel.FEEDBACK_REPLY -> {
                // report_id 가 없으면 제보 목록으로 연다(Swift 와 같다). 모양이 틀린 id 도 목록으로 접는다.
                val report = safeId(data["report_id"])
                post(channel, title, body, tag = "feedback-${report ?: "list"}", group = null,
                    route = AingRoute.Feedback(report), CATEGORY_SOCIAL)
            }
            AingChannel.WORK_CHECK ->
                // session_id 는 참고값이다 — 여는 곳은 언제나 지금 탭. 앱을 여는 것 자체가 '아직 근무 중'이라는 답이다.
                // 〔판 16 · 13번〕 state=ended = 확인 알림에 답이 없어 서버가 근무를 닫았다 — 같은 태그로 떠 있는 '아직 근무 중이에요?'를 소리 없이 갈아 끼운다.
                if (data["state"] == "ended") {
                    PushDecision.Post(
                        spec(channel, title, body, tag = "work-check", group = null, route = AingRoute.Now, CATEGORY_REMINDER)
                            .copy(silent = true, sweepKey = NotificationSweep.WORK_ENDED),
                        refresh = channel,
                    )
                } else {
                    PushDecision.Post(
                        spec(channel, title, body, tag = "work-check", group = null, route = AingRoute.Now, CATEGORY_REMINDER).copy(sweepKey = NotificationSweep.WORK_ASK),
                        refresh = channel,
                    )
                }
            AingChannel.TEAM_CHAT -> {
                val team = safeId(data["team_id"]) ?: return PushDecision.Drop("team_chat 에 team_id 가 없거나 모양이 틀렸다")
                val route = AingRoute.TeamChat(team)
                // 앞에서 그 방을 보고 있으면 숨긴다 — 방은 조정자가 다시 읽는다(1:1 대화와 같은 규칙). 다른 방 · 다른 화면이면 게시한다.
                if ((viewing as? AingRoute.TeamChat)?.teamId?.lowercase() == team) return PushDecision.Hide(route, channel)
                inAppOrPost(
                    isForeground, route,
                    spec(
                        channel, serverText(data["title"]) ?: serverText(data["team_name"]) ?: channel.title,
                        serverText(data["body"]) ?: teamChatBody(data),
                        tag = teamChatTag(team, data), group = TEAM_CHAT_GROUP, route = route, CATEGORY_MESSAGE,
                    ).copy(sweepKey = NotificationSweep.teamKey(team)),
                )
            }
            AingChannel.TEAM_JOIN_REQUEST -> {
                val team = safeId(data["team_id"]) ?: return PushDecision.Drop("team_join_request 에 team_id 가 없거나 모양이 틀렸다")
                post(
                    channel, title, serverText(data["body"]) ?: joinRequestBody(data),
                    tag = "team_join_request:$team", group = null, route = AingRoute.GroupRequests(team), CATEGORY_SOCIAL,
                )
            }
            AingChannel.TEAM_JOIN_RESULT -> {
                val team = safeId(data["team_id"]) ?: return PushDecision.Drop("team_join_result 에 team_id 가 없거나 모양이 틀렸다")
                // 아이폰 PushPayload.flag 와 같이: approved 가 없거나 모양이 틀리면 거절로 본다(여는 곳이 `teams` 라 잘못 열어도 해가 없다).
                val approved = flag(data["approved"]) == true
                val route = if (approved) AingRoute.Group(team) else AingRoute.Groups
                PushDecision.Post(
                    NotificationSpec(
                        channel, title, serverText(data["body"]) ?: joinResultBody(data, approved), tag = "team_join_result:$team", group = null,
                        tap = RouteRequest(route, joinResult = true), actions = emptyList(), category = CATEGORY_SOCIAL,
                    ),
                    refresh = channel,
                )
            }
            AingChannel.TETRIS_INVITE, AingChannel.REVERSI_INVITE, AingChannel.CROSSY_DUEL_INVITE,
            AingChannel.ALKKAGI_INVITE, AingChannel.RUMMY_INVITE, AingChannel.MAHJONG_INVITE -> {
                val game = channel.duelGame ?: return PushDecision.Drop("${channel.id} 의 게임을 모른다")
                duelInvite(channel, data, title, collapseKey, duelName(game)) { match -> AingRoute.DuelInvite(game, match) }
            }
        }
    }

    /**
     * 대결 신청 · 방 초대 일곱(체스 + 07a 여섯). 데이터 키는 `match_id` 하나(07a · 아이폰 PushPayload — 큐브 · 마작도 방 id 가 match_id) — 없거나 모양이
     * 틀리면 버린다. 태그 `<kind>:<보낸 사람>`(보낸 사람을 모르면 판 id). [수락] 없이 누르기만(A-17 — 판돈 깃발과 상관없다).
     */
    private fun duelInvite(
        channel: AingChannel,
        data: Map<String, String>,
        title: String,
        collapseKey: String?,
        gameName: String,
        route: (String) -> AingRoute,
    ): PushDecision {
        val match = safeId(data["match_id"]) ?: return PushDecision.Drop("${channel.id} 에 match_id 가 없거나 모양이 틀렸다")
        val sender = safeId(data["from_user_id"]) ?: collapseSender(collapseKey, channel.id)
        return post(
            channel, title, serverText(data["body"]) ?: duelBody(data, gameName, room = channel == AingChannel.RUMMY_INVITE || channel == AingChannel.MAHJONG_INVITE),
            tag = "${channel.id}:${sender ?: match}", group = null, route = route(match), CATEGORY_SOCIAL,
        )
    }

    /** 서버 글자(앞뒤 공백만 걷은 값이 비면 없음). */
    private fun serverText(raw: String?): String? = raw?.takeIf { it.isNotBlank() }

    /** data 의 참거짓 글자(push-send 는 `true`/`false` 로 싣는다). 모양이 틀리면 null. */
    /** 대화방 알림 태그 — 보통 글은 방 하나에 한 장(`team_chat:<team>`), 나를 부른 글은 글마다 한 장(`team_chat_mention:<message_id>`). */
    internal fun teamChatTag(team: String, data: Map<String, String>): String {
        if (flag(data["mention"]) != true) return "team_chat:$team"
        val message = data["message_id"]?.trim()?.takeIf { it.isNotEmpty() && it.length <= 19 && it.all { c -> c in '0'..'9' } }
        return if (message != null) "team_chat_mention:$message" else "team_chat:$team"
    }

    private fun flag(raw: String?): Boolean? = when (raw?.trim()?.lowercase()) {
        "true", "1" -> true
        "false", "0" -> false
        else -> null
    }

    /** FCM collapse_key `<kind>:<보낸 사람 uuid>`(07a `_apns.collapse_id`)에서 보낸 사람. 접두가 다르거나 모양이 틀리면 null. */
    private fun collapseSender(collapseKey: String?, kind: String): String? {
        val key = collapseKey?.trim() ?: return null
        val prefix = "$kind:"
        if (!key.startsWith(prefix)) return null
        return safeId(key.removePrefix(prefix))
    }

    /** 대화방 본문 대체: `보낸 사람: 미리보기`(서버 본문과 같은 꼴) · 이름이 없으면 미리보기만. */
    private fun teamChatBody(data: Map<String, String>): String {
        val preview = serverText(data["preview"]).orEmpty()
        val from = serverText(data["from_display_name"]) ?: return preview
        return if (preview.isEmpty()) from else "$from: $preview"
    }

    private fun joinRequestBody(data: Map<String, String>): String {
        val who = serverText(data["requester_display_name"])
        val team = serverText(data["team_name"])
        return when {
            who != null && team != null -> "${who}님이 ${team}에 들어오고 싶어 해요"
            who != null -> "${who}님이 그룹에 들어오고 싶어 해요"
            else -> AingChannel.TEAM_JOIN_REQUEST.description
        }
    }

    private fun joinResultBody(data: Map<String, String>, approved: Boolean): String {
        val team = serverText(data["team_name"]) ?: "그룹"
        return if (approved) "${team}에 들어갔어요" else "$team 가입 요청이 받아들여지지 않았어요"
    }

    private fun duelName(game: AingDuelGame): String = when (game) {
        AingDuelGame.RUMMY -> "아잉 큐브"
        AingDuelGame.MAHJONG -> "아잉 마작"
        AingDuelGame.TETRIS -> "테트리스"
        AingDuelGame.REVERSI -> "아잉 뒤집기"
        AingDuelGame.CROSSY -> "1:1 길건너"
        AingDuelGame.ALKKAGI -> "알까기"
    }

    /** 대결 본문 대체(서버 본문과 같은 꼴 — 판돈 꼬리는 짓지 않는다). 큐브 · 마작은 방 초대. */
    private fun duelBody(data: Map<String, String>, gameName: String, room: Boolean): String {
        val who = serverText(data["from_display_name"]) ?: "누군가"
        return if (room) "${who}님이 $gameName 방에 초대했어요" else "${who}님이 $gameName 대결을 신청했어요"
    }

    private fun post(
        channel: AingChannel,
        title: String,
        body: String,
        tag: String,
        group: String?,
        route: AingRoute,
        category: String,
    ): PushDecision = PushDecision.Post(spec(channel, title, body, tag, group, route, category), refresh = channel)

    private fun spec(
        channel: AingChannel,
        title: String,
        body: String,
        tag: String,
        group: String?,
        route: AingRoute,
        category: String,
    ): NotificationSpec = NotificationSpec(channel, title, body, tag, group, RouteRequest(route), actions = emptyList(), category)

    /** 〔판 14 · B10〕 앞이면 앱 안 배너 후보(게시할 뻔한 알림을 실어 숨김), 뒤면 게시. 글자는 둘이 같다(배너 = 알림의 제목 · 본문). */
    private fun inAppOrPost(isForeground: Boolean, route: AingRoute, spec: NotificationSpec): PushDecision =
        if (isForeground) {
            PushDecision.Hide(route, spec.channel, preview = PhonePushPreview(spec.title, spec.body), fallback = spec)
        } else {
            PushDecision.Post(spec, refresh = spec.channel)
        }

    private fun invite(channel: AingChannel, title: String, body: String, tag: String, route: AingRoute, duelsEnabled: Boolean): PushDecision =
        PushDecision.Post(
            NotificationSpec(
                channel, title, body, tag, group = null,
                tap = RouteRequest(route),
                actions = if (duelsEnabled) {
                    listOf(NotificationActionSpec(ACCEPT_ACTION_ID, ACCEPT_ACTION_TITLE, RouteRequest(route, accept = true)))
                } else {
                    emptyList()
                },
                category = CATEGORY_SOCIAL,
            ),
            refresh = channel,
        )

    /** PushPayload.safeID: 다듬고, 1~64자 영문·숫자·`-`·`_` 이면 소문자로. */
    fun safeId(raw: String?): String? {
        val trimmed = raw?.trim() ?: return null
        return AingRoute.safeId(trimmed)?.lowercase()
    }
}
