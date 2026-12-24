// 목적지 전부(E§3 화면 지도 — 시트 포함). 타입 안전 라우트(@Serializable)라 인자가 프로세스 죽음 뒤에도 저장 상태로 돌아온다.
// 화면 본문은 갈래 폴더의 자리표시(screens/<갈래>/Placeholder.kt)가 그리고, 화면 갈래(W3·W4·W5)가 자기 화면을 내면
// 조정자가 NavGraph.kt 의 그 줄을 바꾼다(K11).
//
// 대국 안 위젯(오목 채팅 서랍·체스 승격 시트·무승부 제안)은 화면 안 상태라 목적지가 아니다(E§3: 오목·체스·테트리스는 "한 화면 안 탭" —
// 자식 화면을 push 하면 화면이 사라져 폴링이 죽는다).
package com.yehsung.aingcheck.android.nav

import kotlinx.serialization.Serializable

object Dest {
    // ---- 세션 단계(E§3.1). 실행 중·업데이트 필요는 단계 화면이라 목적지가 아니다(셸이 직접 그린다) ----
    @Serializable data object SessionGraph
    @Serializable data object Login
    @Serializable data object SignUp
    @Serializable data object PasswordReset

    // ---- 탭: 지금 ----
    @Serializable data object NowGraph
    @Serializable data object NowHome
    /** 주간 목표 시트. [teamId] = 그 그룹(〔판 10〕 null = legacy 지금 팀 — WP-06 이 고른 그룹을 넘긴다). */
    @Serializable data class TeamGoalSheet(val teamId: String? = null)
    @Serializable data object TeamJoinSheet
    /** 우리 팀 전체 명단(지금 탭 [팀 전체 보기] — 맥 TeamPanel). [teamId] = 그 그룹(〔판 10〕 null = legacy 지금 팀). */
    @Serializable data class TeamRoster(val teamId: String? = null)

    // ---- 〔판 10 · WP-03〕 그룹 화면(B안 — 지금 탭 칩 · 고른 그룹 카드에서 연다. 나 탭 '내 그룹' 줄도 [Groups] 로). 몸통은 WP 마다 자기 파일 ----
    /** 내 그룹 목록(+ 그룹 더하기 — WP-07 `GroupListEntries`). */
    @Serializable data object Groups
    /** 새 그룹 만들기(WP-07). */
    @Serializable data object GroupCreate
    /** 공개 그룹 찾기(WP-07). */
    @Serializable data object GroupFind
    /** 코드로 들어가기(WP-07). [code] = 미리 채울 초대 코드(링크 · 가입 초대 칸 — WP-13), 없으면 빈 칸. */
    @Serializable data class GroupJoin(val code: String? = null)
    /** 그룹 상세(정보 · 대화방 · 초대 · 순위 — WP-08 `GroupManageEntries`). */
    @Serializable data class GroupDetail(val teamId: String)
    /** 그룹 설정(톱니 — 나에게만 적용 + 그룹장·부그룹장 몫, WP-08). */
    @Serializable data class GroupSettings(val teamId: String)
    /** 받은 가입 요청(WP-08). */
    @Serializable data class GroupRequests(val teamId: String)
    /** 그룹원(역할 · 내보내기 · 넘기기 — WP-08). */
    @Serializable data class GroupMembers(val teamId: String)

    // ---- 탭: 메시지 ----
    @Serializable data object MessagesGraph
    @Serializable data object MessagesList
    @Serializable data class Conversation(val peerId: String)
    @Serializable data object NewConversationSheet
    @Serializable data object MegaphoneSheet
    /**
     * 신고(대화 ⋮ · 받은 말풍선 길게 누르기 · 오목 채팅 서랍 ⋮ — 세 입구가 같은 시트). [subjectId] = 신고 대상(사람 또는 메시지).
     * 〔판 10 · WP-17〕 넓힌 대상(report_target — group 모드): [kind] · [ref] · [teamId](없으면 지금처럼 사람 · 메시지 신고).
     */
    @Serializable data class ReportSheet(val subjectId: String, val kind: String? = null, val ref: String? = null, val teamId: String? = null)
    @Serializable data class BlockConfirm(val peerId: String)
    /** 〔판 10 · WP-03〕 그룹 대화방 한 방(메시지 탭 맨 위 '그룹 대화방' — WP-12 `TeamChatEntries`). 1:1 대화처럼 탭 막대를 숨긴다. */
    @Serializable data class TeamChat(val teamId: String)

    // ---- 탭: 순위 ----
    @Serializable data object RankingsGraph
    /** 세그먼트 셋(league·tokens·minigame) — RankingsBoard.raw. */
    @Serializable data class RankingsHome(val board: String = "league")

    // ---- 탭: 게임 ----
    @Serializable data object GamesGraph
    @Serializable data object GamesHome
    /** 게임 고르기 무리 전체 화면(새 디자인 1단계 — 무리 머리를 누름). [group] = GamesHubGroup.rawValue(solo · duel · multi). core GamesDestination 은 건드리지 않는다. */
    @Serializable data class GamesGroup(val group: String)
    /** AingMiniGame.raw(timing·flappy·tetris·crossy·hill). */
    @Serializable data class MiniGame(val game: String)
    /** 오목 한 화면(로비·신청·대국·관전·순위·AI 를 화면 안 탭으로). [section] = GameSection.raw. */
    @Serializable data class Gomoku(val section: String, val matchId: String? = null)
    /** 체스 한 화면(오목과 같은 구조, 로봇 포함). */
    @Serializable data class Chess(val section: String, val matchId: String? = null)
    /** 테트리스 1:1(로비·대결·결과 한 화면). */
    @Serializable data object TetrisDuel
    /** 아잉 큐브(로비·방·판·결과 한 화면). 테트리스처럼 딥링크 글자가 없다(받은 초대는 푸시가 아니라 탭 배지·허브 칩·로비 카드로 안다). */
    @Serializable data object Rummy
    /** 아잉 뒤집기(판 7 — 로비·신청·판·AI 연습·관전·순위·결과 한 화면). 딥링크·푸시 글자가 없다(결정 "채팅·푸시 없음" — 받은 신청은 탭 배지·허브 칩·로비 카드로 안다). */
    @Serializable data object Reversi
    /** 1:1 길건너(판 8 — 로비·신청·판·결과·순위 한 화면). 딥링크·푸시 글자가 없다(받은 신청은 탭 배지·허브 카드·로비 카드로 안다). */
    @Serializable data object CrossyDuel
    /** 1:1 알까기(판 8 — 로비·판·결과·관전·순위·연습 한 화면). */
    @Serializable data object Alkkagi
    /** 아잉 마작(판 8 — 로비 · 방 · 혼자 연습 · 판(가로) · 결과 · 순위 한 화면). */
    @Serializable data object Mahjong
    /** 아잉 줄다리기(로비 · 연습 · 판 · 결과 · 순위 한 화면). 딥링크 · 푸시 글자가 없다(받은 신청은 탭 배지 · 허브 카드 · 로비 카드로 안다). */
    @Serializable data object Tug

    /** 아잉 윷놀이(로비 · 방 · 연습 · 판 · 결과 · 순위 한 화면). 딥링크 · 푸시 글자가 없다(받은 초대는 탭 배지 · 허브 카드 · 로비 줄로 안다). */
    @Serializable data object Yut

    /** 아잉 언덕 드라이브 1:1(2026-12-06 — 로비 · 판(유령 경주) · 결과 · 순위 한 화면). 딥링크 · 푸시 글자가 없다(받은 신청은 탭 배지 · 허브 카드 · 로비로 안다). */
    @Serializable data object HillDuel
    /** 아잉 박치기 축구(2026-12-06 — 로비 · 컴퓨터와 연습 판 한 화면. 1:1 은 다음 물결). 딥링크 · 푸시 글자가 없다. */
    @Serializable data object BumpSoccer
    /** 아잉 탱크(12-07 — 혼자 20판 깨기 · 시작 카드 · 판 · 결과 한 화면). 딥링크 · 푸시 글자가 없다. */
    @Serializable data object Tank
    /** 아잉 탱크 1:1(12-18 · #d_n2D4WxXkAbNo — 로비 · 판 · 결과 한 화면, 연습 없음). 딥링크 · 푸시 글자가 없다. */
    @Serializable data object TankDuel
    /** 판돈 고르기(오목·체스·테트리스 — 판돈 목록은 서버값). [game] = gomoku·chess·tetris. */
    @Serializable data class StakeSheet(val game: String)

    // ---- 탭: 나 ----
    @Serializable data object MeGraph
    @Serializable data object MeHome
    @Serializable data object Shop
    /** 〔판 13 · A02〕 본인 루비 내역(상점에서 연다). */
    @Serializable data object RubyLedger
    @Serializable data object GachaOddsSheet
    @Serializable data object GachaMachine
    /** 〔12-21 · #d_DsRR0MIxBrlY〕 산타 보스전 판 화면(미션 화면 '크리스마스 이벤트' 산타 줄의 [도전] — 전체 화면 · 가로 · 웹뷰). 딥링크 · 푸시 글자가 없다. */
    @Serializable data object SantaBoss
    @Serializable data object CharacterPicker
    @Serializable data object Profile
    /** null = 제보 목록. */
    @Serializable data class Feedback(val reportId: String? = null)
    @Serializable data object Settings
    @Serializable data object BlockedPeople
    /** 〔판 22 · 설정 줄이기〕 설정 안쪽 화면 셋 · 초대 시트(그룹 화면의 [초대]와 같은 한 벌을 나 탭 위에 연다). 딥링크 · 푸시 글자가 없다. */
    @Serializable data object NotificationSettings
    @Serializable data object RankVisibility
    @Serializable data object AppearanceSettings
    @Serializable data class SettingsInvite(val teamId: String)
    /** 〔판 14 · A45〕 설정 > 로그인한 기기. */
    @Serializable data object SignedInDevices
    /** 〔판 14 · A48〕 설정 > 내 주간 목표. */
    @Serializable data object WeeklyGoal

    /** 〔판 16 다음 · A11〕 설정 > 집중 모드 '시간 정해 두기'. */
    @Serializable data object FocusSchedule
    @Serializable data object AccountDeletion
    /** 잔디 상세(축: work·tokens …). */
    @Serializable data class GrassDetail(val axis: String)
    /** 미션(iOS MeDestination.missions — 딥링크 없음, 7차 조립 K11 · W4-c MissionsRoute). */
    @Serializable data object Missions

    // ---- 공통 ----
    @Serializable data object NotificationPrimerSheet
}

/** 오목·체스 화면 안 탭(목적지 인자). */
enum class GameSection(val raw: String) {
    LOBBY("lobby"),
    INVITE("invite"),
    MATCH("match"),
    WATCH("watch"),
    RANKING("ranking"),
    AI("ai"),
}
