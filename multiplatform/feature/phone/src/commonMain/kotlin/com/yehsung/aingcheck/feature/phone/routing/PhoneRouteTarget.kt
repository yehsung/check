// 원본: Sources/CheckMobileShared/AingRoute.swift:3-36·165-190(라우트 값 · tab) · Sources/CheckMobileKit/Push/PushPayload.swift:116-124(route) @ 3bd04bd
package com.yehsung.aingcheck.feature.phone.routing

import com.yehsung.aingcheck.core.stores.games.GamesRouteRequest
import com.yehsung.aingcheck.core.stores.me.MeRoute
import com.yehsung.aingcheck.core.stores.rankings.RankingsBoard

/**
 * 딥링크(푸시 · 위젯 · `aingcheck://`)가 여는 **스토어 쪽 대상**. URL 문법(`AingRoute` — Android 셸 W1-g, androidApp 의 routing 패키지)은 셸이
 * 풀고, 조립의 빠짐없는 when 이 이 값으로 옮긴다(feature/phone 은 앱 모듈을 볼 수 없다 — 의존 방향 app → feature).
 *
 * 탭마다 그 탭 스토어가 이미 가진 요청 모양을 그대로 싣는다: 게임 = W2-e [GamesRouteRequest], 나 = W2-c [MeRoute], 순위 = W2-b [RankingsBoard].
 * 체스 셋은 Android 에만 있다(E§6.1 — 체스 신청 푸시를 처리한다). iOS 열거를 넓힐 때 같은 글자를 쓴다.
 */
sealed interface PhoneRouteTarget {
    data object Now : PhoneRouteTarget

    /** 메시지 탭 목록. */
    data object Messages : PhoneRouteTarget

    /** 그 상대와의 대화. */
    data class Message(val peerID: String) : PhoneRouteTarget

    data class Rankings(val board: RankingsBoard) : PhoneRouteTarget

    /** 게임 탭(첫 화면 · 미니게임 · 오목 셋). */
    data class Games(val request: GamesRouteRequest) : PhoneRouteTarget

    data object ChessLobby : PhoneRouteTarget
    data class ChessInvite(val matchID: String) : PhoneRouteTarget

    /** null = 지금 진행 중인 판. */
    data class ChessMatch(val matchID: String?) : PhoneRouteTarget

    /** 나 탭(나 · 상점 · 설정 · 제보). */
    data class Me(val route: MeRoute) : PhoneRouteTarget

    // ---- 〔판 10 · WP-13〕 그룹(그룹 화면 문 — `mode == group ∧ groups_ui` — 이 닫혀 있으면 앱 모델이 지금 탭으로 접는다)

    /** 초대 링크(`/g/<코드>`). [code] 는 정규화한 코드(대문자 · 공백 · 하이픈 뺌 — 조립 변환이 `normalizeInviteCode` 로). 로그인 전이면 앱 모델이 쥐고 간다. */
    data class GroupInvite(val code: String) : PhoneRouteTarget

    /** 내 그룹 목록. */
    data object Groups : PhoneRouteTarget

    /** 그룹 상세. */
    data class Group(val teamID: String) : PhoneRouteTarget

    /** 받은 가입 요청(그룹 상세 위). */
    data class GroupRequests(val teamID: String) : PhoneRouteTarget

    /** 그룹 대화방(메시지 탭 — 대화방 문 `team_chat` 까지 열려야). 보고 있는 방은 `TeamChatStore.openTeamID` 가 쥔다(라우터에 따로 두지 않는다). */
    data class TeamChat(val teamID: String) : PhoneRouteTarget

    /**
     * 〔WP-18〕 공개 그룹 찾기(가입 거절 푸시 `team_join_result` approved=false · 없음을 누르면). **안쪽 대상** — 제 글자가 없다: 그 알림의 글자는 아이폰과
     * 같은 `teams` 이고, 알림 표식이 있는 탭만 이 대상이 된다(셸 조립 변환).
     */
    data object GroupFind : PhoneRouteTarget

    /**
     * 〔WP-18〕 지금 탭에서 그 그룹을 고른다(가입 승인 푸시 `team_join_result` approved=true 를 누르면). 내 목록에 아직 없으면 소속을 다시 읽고 고른다.
     * **안쪽 대상** — 그 알림의 글자는 아이폰과 같은 `team/<id>` 이고, 알림 표식이 있는 탭만 이 대상이 된다(딥링크로 온 `team/<id>` 는 [Group]).
     */
    data class GroupOnNow(val teamID: String) : PhoneRouteTarget

    /** 이 대상이 속한 탭. */
    val tab: PhoneTab
        get() = when (this) {
            Now, is GroupInvite, Groups, is Group, is GroupRequests, GroupFind, is GroupOnNow -> PhoneTab.now
            Messages, is Message, is TeamChat -> PhoneTab.messages
            is Rankings -> PhoneTab.rankings
            is Games, ChessLobby, is ChessInvite, is ChessMatch -> PhoneTab.games
            is Me -> PhoneTab.me
        }
}
