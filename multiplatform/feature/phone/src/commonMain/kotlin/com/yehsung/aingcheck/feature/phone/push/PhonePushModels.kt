// 원본: Sources/CheckMobileKit/Push/PushPayload.swift(PushKind · PushPayload.Content · PushAction · PushPresentation · PushAuthorizationStatus ·
//       PushText) · Sources/CheckMobileKit/Push/PushNotificationSystem.swift @ 3bd04bd
package com.yehsung.aingcheck.feature.phone.push

import com.yehsung.aingcheck.core.stores.games.GamesRouteRequest
import com.yehsung.aingcheck.core.stores.me.MeRoute
import com.yehsung.aingcheck.core.wire.models.PushPrefs
import com.yehsung.aingcheck.feature.phone.routing.PhoneRouteTarget

/**
 * 푸시 종류(서버 `push_outbox.kind` · `client_devices.push_prefs` 키와 같은 글자 — Android 채널 id 도 같다, K7).
 *
 * [workCheck] 는 **끌 수 없다**(서버 `set_push_prefs` 허용 목록 밖) — 그래서 나 탭 토글 목록([configurable])에서 빠진다.
 * [chessInvite] 는 판 9 부터 Android 가 받았다(E§6.1 — 아이폰은 1.0.20 부터 같은 kind 를 대결 신청 일곱의 하나로 받는다). 앱 안 토글은 두지 않는다: 와이어 `PushPrefs` 가 세 칸
 * (message · gomoku_invite · feedback_reply)뿐이라 이 판에서 보내면 서버 칸을 지어내게 된다 — 시스템 채널로만 끈다(두 겹 스위치의 바깥쪽).
 *
 * 〔판 10 · WP-18〕 새 아홉(계약 §5-2): 그룹 대화방([teamChat] — 와이어 `PushPrefs.teamChat` 칸이 있어 나 탭 토글 '그룹 대화방'이 선다, 대화방 문이
 * 열렸을 때만) · 가입 요청 · 가입 결과 · 대결 신청 여섯(시스템 채널로만 끈다). 설명 시트는 [primerKinds] 묶음 다섯 줄(판 14 출시 전 R27).
 */
enum class PhonePushKind(val rawValue: String, val settingTitle: String, val settingDetail: String) {
    message("message", "메시지", "누가 나에게 메시지를 보내면"),
    gomokuInvite("gomoku_invite", "오목 신청", "누가 오목 대결을 신청하면"),
    chessInvite("chess_invite", "체스 신청", "누가 체스 대결을 신청하면"),
    feedbackReply("feedback_reply", "제보 답장", "보낸 제보에 답장이 오면"),
    workCheck("work_check", "근무 확인", "폰으로 연 근무를 오래 확인하지 않으면"),

    // ---- 〔판 10 · WP-18〕 그룹 셋 · 대결 신청 여섯(글자 = 서버 kind = Android 채널 id)
    teamChat("team_chat", "그룹 대화방", "내 그룹 대화방에 새 글이 오면"),
    teamJoinRequest("team_join_request", "그룹 가입 요청", "내가 관리하는 그룹에 가입 요청이 오면"),
    teamJoinResult("team_join_result", "그룹 가입 결과", "보낸 가입 요청이 승인되거나 거절되면"),
    tetrisInvite("tetris_invite", "테트리스 신청", "누가 테트리스 대결을 신청하면"),
    reversiInvite("reversi_invite", "아잉 뒤집기 신청", "누가 아잉 뒤집기 대결을 신청하면"),
    crossyDuelInvite("crossy_duel_invite", "1:1 길건너 신청", "누가 1:1 길건너 대결을 신청하면"),
    alkkagiInvite("alkkagi_invite", "알까기 신청", "누가 알까기 대결을 신청하면"),
    rummyInvite("rummy_invite", "아잉 큐브 초대", "누가 아잉 큐브 방에 나를 초대하면"),
    mahjongInvite("mahjong_invite", "아잉 마작 초대", "누가 아잉 마작 방에 나를 초대하면");

    /** 설명 시트 줄 이름 — 묶음 줄('그룹' · '대결 신청')만 다르고 나머지는 설정 이름 그대로(아이폰 PushKind.primerTitle). legacy 줄은 [settingTitle]. */
    val primerTitle: String
        get() = when (this) {
            teamChat -> "그룹"
            gomokuInvite -> "대결 신청"
            else -> settingTitle
        }

    /** 설명 시트 줄 설명(아이폰 PushKind.primerDetail). */
    val primerDetail: String
        get() = when (this) {
            teamChat -> "그룹 대화방에 새 글이 오거나 가입 요청 · 결과가 오면"
            gomokuInvite -> "누가 1:1 대결을 신청하거나 방에 초대하면"
            else -> settingDetail
        }

    /** 지금 설정에서 켜져 있는가(앱 안 칸이 없는 종류는 늘 켜짐 — 시스템 채널로만 끈다). */
    fun isEnabled(prefs: PushPrefs): Boolean = when (this) {
        message -> prefs.message
        gomokuInvite -> prefs.gomokuInvite
        feedbackReply -> prefs.feedbackReply
        teamChat -> prefs.isTeamChatOn
        chessInvite, workCheck, teamJoinRequest, teamJoinResult,
        tetrisInvite, reversiInvite, crossyDuelInvite, alkkagiInvite, rummyInvite, mahjongInvite -> true
    }

    /** 이 종류만 바꾼 설정(앱 안 칸이 없는 종류는 그대로). */
    fun setting(enabled: Boolean, prefs: PushPrefs): PushPrefs = when (this) {
        message -> prefs.copy(message = enabled)
        gomokuInvite -> prefs.copy(gomokuInvite = enabled)
        // 〔판 16 다음 · A09〕 '제보 답장' 줄 하나가 신고 검토 마침(report_done)도 함께 켜고 끈다(아이폰 1.0.27 setting 과 같다).
        feedbackReply -> prefs.copy(feedbackReply = enabled, reportDone = enabled)
        teamChat -> prefs.copy(teamChat = enabled)
        chessInvite, workCheck, teamJoinRequest, teamJoinResult,
        tetrisInvite, reversiInvite, crossyDuelInvite, alkkagiInvite, rummyInvite, mahjongInvite -> prefs
    }

    companion object {
        /** 나 탭에서 켜고 끌 수 있는 종류(서버 `set_push_prefs` 허용 목록 중 와이어가 싣는 셋 — Swift `configurable` 과 같은 순서). */
        val configurable: List<PhonePushKind> = listOf(message, gomokuInvite, feedbackReply)

        /** 〔WP-18〕 대화방 문(`features.team_chat`)이 열렸을 때 나 탭 토글 — 위 셋 + 그룹 대화방. */
        fun configurable(teamChatOpen: Boolean): List<PhonePushKind> = if (teamChatOpen) configurable + teamChat else configurable

        /**
         * 알림 권한 설명 시트의 줄 — 종류마다 한 줄이면 열네 줄이라 묶어서 다섯 줄(〔판 14 출시 전 R27 · 아이폰 1.0.25 B02〕 '그룹' · '대결 신청'이
         * 묶음 줄이다). 묶음 줄의 글은 [primerTitle] · [primerDetail]. 전엔 판 9 다섯(메시지 · 오목 신청 · 체스 신청 · 제보 답장 · 근무 확인)이었다.
         */
        val primerKinds: List<PhonePushKind> = listOf(message, teamChat, gomokuInvite, feedbackReply, workCheck)

        /** 판 9 다섯 줄 — 그룹 화면 문이 닫힌 legacy 는 판 9 와 한 글자도 안 다르다(DV-09 #d_rqHKpxTJvoil). 줄 글은 설정 이름 · 설명 그대로. */
        val legacyPrimerKinds: List<PhonePushKind> = listOf(message, gomokuInvite, chessInvite, feedbackReply, workCheck)

        /** 설명 시트 줄 — 그룹 문이 열렸으면 묶음 다섯 줄([primerKinds]), 닫혔으면(legacy) 판 9 다섯 줄. */
        fun primerKinds(groupWording: Boolean): List<PhonePushKind> = if (groupWording) primerKinds else legacyPrimerKinds

        fun of(raw: String): PhonePushKind? = entries.firstOrNull { it.rawValue == raw }
    }
}

/**
 * 알림 한 건이 가리키는 것(Swift `PushPayload.Content`). FCM data 메시지(K7)의 판정은 셸의 `NotificationSpecs.decide`(W1-g)가 한다 —
 * 조립이 그 판정(게시 · 숨김)의 라우트를 이 값으로 옮겨 [PhonePushCoordinator.didReceive] 에 넘긴다(파서를 두 벌 두지 않는다).
 */
sealed interface PhonePushContent {
    /**
     * [megaphone] — 확성기로 온 메시지면 그 표식(서버 `push_on_message_insert` 의 최상위 `megaphone_id` · 계약 S6). 새 종류를 만들지 않는다.
     * [preview] — 〔판 14 · B10〕 앱이 앞일 때 받은 글이면 알림이 될 뻔한 제목 · 본문(조정자가 앱 안 배너로 옮긴다).
     */
    data class Message(
        val peerID: String,
        val megaphone: PhonePushMegaphone? = null,
        override val preview: PhonePushPreview? = null,
    ) : PhonePushContent
    data class GomokuInvite(val matchID: String) : PhonePushContent

    /** Android 에만(E§6.1). */
    data class ChessInvite(val matchID: String) : PhonePushContent

    /** null = 제보 목록. */
    data class FeedbackReply(val reportID: String?) : PhonePushContent

    /** 근무 확인(0.3.51). session_id 는 참고값이다 — 여는 곳은 언제나 지금 탭이다. */
    data class WorkCheck(val sessionID: String?) : PhonePushContent

    /** 〔WP-18〕 그룹 대화방 새 글(방 하나에 알림 하나). [preview] — 〔판 14 · B10〕 앞에서 받은 글의 알림 제목 · 본문. */
    data class TeamChat(val teamID: String, override val preview: PhonePushPreview? = null) : PhonePushContent

    /** 〔WP-18〕 내가 관리하는 그룹에 가입 요청(그룹장 · 부그룹장). */
    data class TeamJoinRequest(val teamID: String) : PhonePushContent

    /**
     * 〔WP-18〕 보낸 가입 요청의 결과. 알림 글자는 아이폰과 같다(승인 `team/<id>` · 거절 `teams` — 거절 글자는 그룹을 싣지 않아 [teamID] 가 없을 수 있다).
     * 누르면 안드로이드는 승인 = 지금 탭에서 그 그룹 고르기, 거절 = 공개 그룹 찾기([target]).
     */
    data class TeamJoinResult(val teamID: String?, val approved: Boolean) : PhonePushContent

    /** 〔WP-18〕 대결 신청 · 초대 여섯(오목 · 체스 밖). [matchID] = 그 판(큐브 · 마작은 방) id. [수락] 없이 받은 신청 화면만 연다(A-17). */
    data class DuelInvite(val game: GamesRouteRequest.DuelGame, val matchID: String) : PhonePushContent

    val kind: PhonePushKind
        get() = when (this) {
            is Message -> PhonePushKind.message
            is GomokuInvite -> PhonePushKind.gomokuInvite
            is ChessInvite -> PhonePushKind.chessInvite
            is FeedbackReply -> PhonePushKind.feedbackReply
            is WorkCheck -> PhonePushKind.workCheck
            is TeamChat -> PhonePushKind.teamChat
            is TeamJoinRequest -> PhonePushKind.teamJoinRequest
            is TeamJoinResult -> PhonePushKind.teamJoinResult
            is DuelInvite -> when (game) {
                GamesRouteRequest.DuelGame.tetris -> PhonePushKind.tetrisInvite
                GamesRouteRequest.DuelGame.reversi -> PhonePushKind.reversiInvite
                GamesRouteRequest.DuelGame.crossyDuel -> PhonePushKind.crossyDuelInvite
                GamesRouteRequest.DuelGame.alkkagi -> PhonePushKind.alkkagiInvite
                GamesRouteRequest.DuelGame.rummy -> PhonePushKind.rummyInvite
                GamesRouteRequest.DuelGame.mahjong -> PhonePushKind.mahjongInvite
            }
        }

    /**
     * 알림을 눌렀을 때 여는 곳(Swift `PushPayload.route`). 〔WP-18〕 그룹 셋은 앱 모델의 대상 해석이 문(`groups_ui` · `team_chat`)을 본다 — 닫혀
     * 있으면 지금 탭으로 접는다. 대결은 게임 탭 `routeStep` 이 그 게임의 입구 막기(한 사람 한 판)를 본다.
     */
    val target: PhoneRouteTarget
        get() = when (this) {
            is Message -> PhoneRouteTarget.Message(peerID)
            is GomokuInvite -> PhoneRouteTarget.Games(GamesRouteRequest.GomokuInvite(matchID))
            is ChessInvite -> PhoneRouteTarget.ChessInvite(matchID)
            is FeedbackReply -> PhoneRouteTarget.Me(MeRoute.Feedback(reportID))
            is WorkCheck -> PhoneRouteTarget.Now
            is TeamChat -> PhoneRouteTarget.TeamChat(teamID)
            is TeamJoinRequest -> PhoneRouteTarget.GroupRequests(teamID)
            is TeamJoinResult -> if (approved && teamID != null) PhoneRouteTarget.GroupOnNow(teamID) else PhoneRouteTarget.GroupFind
            is DuelInvite -> PhoneRouteTarget.Games(GamesRouteRequest.DuelInvite(game, matchID))
        }

    /** 메시지 알림이면 보낸 사람(대화 상대). */
    val messagePeerID: String? get() = (this as? Message)?.peerID

    /** 〔판 14 · B10〕 앱 안 배너로 옮길 글(1:1 · 그룹 대화방만 — 나머지는 늘 null). */
    val preview: PhonePushPreview? get() = null
}

/**
 * 〔판 14 · B10 · #d_SYtpjKuTFxfA〕 앱이 앞일 때 받은 1:1 · 그룹 대화방 새 글의 알림 제목 · 본문(1:1 = 보낸 사람 · 글, 그룹 = 그룹 이름 · '이름: 글').
 * 시스템 알림 대신 앱 안 배너로 옮길 때만 쓴다.
 */
data class PhonePushPreview(val title: String, val body: String)

/**
 * 확성기 푸시의 표식과 알림 글(Swift `PushPayload.megaphoneID` + `PushAlert` @ a6791165). 제목 = 보낸 사람 닉네임 · 본문 = 메시지.
 * 앱이 앞일 때 시스템 알림 대신 앱 배너로 옮길 때만 쓴다.
 */
data class PhonePushMegaphone(val megaphoneID: String, val title: String?, val body: String?)

/** 사용자가 알림에 한 일(Swift `PushAction`). 앱을 열지 않고 도는 액션은 없다(w10 — 알림을 눌러 앱에서 한다). */
enum class PhonePushAction {
    /** 알림 본문을 눌렀다 · 모르는 액션 → 그 화면 열기. */
    open,

    /** 신청 알림 "수락"(앱을 연다 — 셸이 증표를 확인한 뒤 넘긴다). */
    acceptInvite,

    /** 알림 지우기 — 아무것도 하지 않는다. */
    dismiss,
}

/** 앞에서 알림이 왔을 때 보일지(Swift `PushPresentation`). */
enum class PhonePushPresentation { banner, hidden }

/**
 * 시스템 알림 권한(Swift `PushAuthorizationStatus` 의 Android 판). Android 13+ 는 `POST_NOTIFICATIONS` 런타임 권한(미결정 → 허락/거절),
 * 26~32 는 기본 허락이고 사용자가 앱 알림을 끄면 거절로 읽는다(`areNotificationsEnabled`). iOS 의 provisional·ephemeral 은 없다.
 */
enum class PhonePushAuthorization {
    /** 아직 읽지 않았다. */
    unknown,
    notDetermined,
    denied,
    authorized;

    /** 알림을 받을 수 있는가(토큰을 서버에 올릴 이유가 있는가). */
    val allowsDelivery: Boolean get() = this == authorized
}

/**
 * 푸시 조정자가 시스템(FCM · NotificationManager · 권한 창 · 설명 시트)에 시키는 일. Android 구현은 조립이 단다(androidApp — Firebase 는
 * 앱 모듈에만 있다). 시험은 기록하는 가짜가 구현한다 — 조정자는 Android 없이 JVM 시험으로 잰다(Swift 와 같은 구조).
 */
interface PhonePushSystem {
    /** 〔판 16 · 24번〕 앱 알림은 켜져 있는데 '근무 확인' 알림 종류만 꺼졌는가(안드로이드 채널). 기본 아니다(아이폰 · 시험). */
    fun isWorkCheckOff(): Boolean = false

    /** 지금 알림 권한. */
    suspend fun authorizationStatus(): PhonePushAuthorization

    /** 시스템 권한 창을 띄운다(이미 답한 뒤면 창 없이 지금 값). 허락이면 true. API 26~32 는 창 없이 지금 값. */
    suspend fun requestAuthorization(): Boolean

    /** FCM 토큰을 받아 온다(`FirebaseMessaging.getToken`) — 결과는 [PhonePushCoordinator.didReceivePushToken] · [PhonePushCoordinator.didFailToRegister] 로 온다. */
    fun registerForRemoteNotifications()

    /** 이 설치의 FCM 토큰을 버린다(`deleteToken` — 로그아웃·치명 만료). 버린 토큰은 FCM 이 UNREGISTERED 로 거절해 서버 발송기가 비운다. */
    fun unregisterForRemoteNotifications()

    /** 알림 창에 남은 이 앱 알림을 모두 지운다(로그아웃한 앞 계정의 보낸 사람·본문이 남지 않게). */
    fun removeAllDeliveredNotifications()

    /** 앱 아이콘 숫자. Android 는 공식 API 가 없어(런처가 알림 수로 센다 — E§6.5) 구현이 비워 둘 수 있다. */
    fun setBadgeCount(count: Int)

    /** 시스템 설정의 이 앱 알림 화면. */
    fun openSystemSettings()

    /** 권한 설명 시트 띄우기 · 내리기(셸이 `NotificationPrimerSheet` 로 그린다). */
    fun presentPermissionPrimer()
    fun dismissPermissionPrimer()

    /** **우리가 띄우지 않은** 시스템 화면(로그인 직후 자동 채우기 저장 창)이 떠 있는가. 알 수 없는 플랫폼은 false. */
    val isSystemOverlayPresented: Boolean get() = false

    /** 그 화면이 뜨고 사라질 때 알려 달라(값이 바뀔 때만). 조정자가 필요한 동안만 켠다. */
    fun startObservingSystemOverlay(onChange: (Boolean) -> Unit) {}
    fun stopObservingSystemOverlay() {}
}

/** 푸시 화면 문구(Swift `PushText` — 설명 시트 · 나 탭 설정). */
object PhonePushText {
    const val acceptAction = "수락"

    const val primerTitle = "알림을 켜 둘까요?"
    const val primerBody = "앱을 닫아 두어도 이런 소식을 바로 알려 드려요."
    const val primerMacNote = "맥에서 근무 중이고 방금 입력이 있었다면 메시지·오목 신청 알림은 폰에 보내지 않아요."
    const val primerSettingsNote = "종류별로 끄는 것은 나 탭 설정에서 할 수 있어요."
    const val primerAllow = "알림 켜기"
    const val primerLater = "나중에"

    const val settingsAuthorized = "켜짐"
    const val settingsDenied = "꺼짐 — 설정에서 켤 수 있어요"
    const val settingsNotDetermined = "아직 켜지 않았어요"
    const val settingsUnknown = "확인 중"
    const val settingsOpenSystem = "설정 열기"
    const val settingsEnable = "알림 켜기"
    const val settingsSaveFailed = "알림 설정을 저장하지 못했어요. 잠시 후 다시 시도해 주세요"
}
