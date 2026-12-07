// 원본: 없음 — G5 요청 골든 대조(G §2-3 W1-d ①). 골든: Tests/CheckMobileKitTests/GoldenExport/wire/GoldenExportWireRequests.swift
//       6차 c-fold(G §8-17 4): core/net 에서 core/stores 로 옮겼다 — net 과 rules 를 둘 다 보는 가장 낮은 모듈이라, 시험용 글자 규칙 근사 대신
//       실제 RulesWireTextRules 를 꽂고 resultOtherLanes case 의 결과를 core/stores `service` 의 앱 함수로 대조한다(빠지는 case 0).
//       그 case 들은 실제 응답(데모 픽스처 · 경계 본문)을 싣는다 — 응답이 `{}` 뿐이면 rules 디코드 · 합성이 틀려도 초록이다(c-fold 검증 지적).
package com.yehsung.aingcheck.core.stores.wiregolden

import com.yehsung.aingcheck.core.net.*
import com.yehsung.aingcheck.core.wire.games.CrossyDuelReportBody
import com.yehsung.aingcheck.core.stores.mahjong.mahjongLobby
import com.yehsung.aingcheck.core.stores.mahjong.mahjongCreate
import com.yehsung.aingcheck.core.stores.mahjong.mahjongInvite
import com.yehsung.aingcheck.core.stores.mahjong.mahjongJoin
import com.yehsung.aingcheck.core.stores.mahjong.mahjongDecline
import com.yehsung.aingcheck.core.stores.mahjong.mahjongLeave
import com.yehsung.aingcheck.core.stores.mahjong.mahjongStart
import com.yehsung.aingcheck.core.stores.mahjong.mahjongState
import com.yehsung.aingcheck.core.stores.mahjong.mahjongAct
import com.yehsung.aingcheck.core.stores.mahjong.mahjongCallAnswer
import com.yehsung.aingcheck.core.stores.mahjong.mahjongBack
import com.yehsung.aingcheck.core.stores.mahjong.mahjongReact
import com.yehsung.aingcheck.core.stores.mahjong.mahjongRanking
import com.yehsung.aingcheck.core.rules.format.SwiftDecodingError
import com.yehsung.aingcheck.core.rules.text.RulesWireTextRules
import com.yehsung.aingcheck.core.stores.service.achievementClaim
import com.yehsung.aingcheck.core.stores.service.achievementsStatus
import com.yehsung.aingcheck.core.stores.service.dailyMissionClaim
import com.yehsung.aingcheck.core.stores.service.fetchMegaphoneInbox
import com.yehsung.aingcheck.core.stores.service.fetchMyAILimits
import com.yehsung.aingcheck.core.stores.service.megaphoneInfo
import com.yehsung.aingcheck.core.stores.service.sendMegaphone
import com.yehsung.aingcheck.core.stores.service.setStatusMessageOutcome
import com.yehsung.aingcheck.core.stores.service.weeklyWorkClaim
import com.yehsung.aingcheck.core.stores.service.weeklyWorkStatus
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.SwiftURL
import com.yehsung.aingcheck.core.wire.SwiftUUID
import com.yehsung.aingcheck.core.wire.games.RummyFace
import com.yehsung.aingcheck.core.wire.games.RummyLayout
import com.yehsung.aingcheck.core.wire.games.RummyPoint
import com.yehsung.aingcheck.core.wire.models.CharacterSyncFetchError
import com.yehsung.aingcheck.core.wire.models.MessageHistoryEntry
import com.yehsung.aingcheck.core.wire.models.TeamLeaderboardEntry
import com.yehsung.aingcheck.core.wire.models.MessageHistoryWithPokes
import com.yehsung.aingcheck.core.wire.models.MessagePokeLogEntry
import com.yehsung.aingcheck.core.wire.models.TeamMemberStatus
import com.yehsung.aingcheck.core.stores.messages.MessageEntry
import com.yehsung.aingcheck.core.stores.messages.MessagesReachRules
import com.yehsung.aingcheck.core.stores.messages.MessagesReachText
import com.yehsung.aingcheck.core.stores.messages.MessagesSendBlock
import com.yehsung.aingcheck.testkit.dump.GoldenAndroidAhead
import com.yehsung.aingcheck.testkit.dump.GoldenAndroidRetired
import com.yehsung.aingcheck.testkit.dump.GoldenDump
import com.yehsung.aingcheck.testkit.dump.GoldenScrub
import kotlinx.serialization.SerializationException
import com.yehsung.aingcheck.core.wire.games.GomokuChatKind
import com.yehsung.aingcheck.core.wire.games.TetrisReportRequest
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.ContentReportReason
import com.yehsung.aingcheck.core.wire.models.AppBootstrapRequest
import com.yehsung.aingcheck.core.wire.models.PKCEGrantResponse
import com.yehsung.aingcheck.core.wire.SupabaseSession
import com.yehsung.aingcheck.core.wire.models.GroupPatch
import com.yehsung.aingcheck.core.wire.models.GroupPrefs
import com.yehsung.aingcheck.core.wire.models.GroupRole
import com.yehsung.aingcheck.core.wire.models.ReportTargetKind
import com.yehsung.aingcheck.core.wire.models.FeedbackKind
import com.yehsung.aingcheck.core.wire.models.FeedbackStatus
import com.yehsung.aingcheck.core.wire.models.PushPrefs
import com.yehsung.aingcheck.core.wire.models.TodoSyncRequest
import com.yehsung.aingcheck.core.wire.models.TodoSyncWireItem
import com.yehsung.aingcheck.testkit.golden.Golden
import com.yehsung.aingcheck.testkit.golden.GoldenCanonical
import com.yehsung.aingcheck.testkit.golden.array
import com.yehsung.aingcheck.testkit.golden.int
import com.yehsung.aingcheck.testkit.golden.obj
import com.yehsung.aingcheck.testkit.golden.string
import io.ktor.client.HttpClient
import io.ktor.client.engine.mock.MockEngine
import io.ktor.client.engine.mock.respond
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.http.content.OutgoingContent
import io.ktor.http.decodeURLQueryComponent
import io.ktor.http.headersOf
import io.ktor.client.request.get
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import java.util.Base64
import kotlin.coroutines.cancellation.CancellationException
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.test.fail
import com.yehsung.aingcheck.core.rules.achievements.OmokStoneSkin
import com.yehsung.aingcheck.core.stores.service.achievementCharacterClaim
import com.yehsung.aingcheck.core.stores.service.buyOmokSkin
import com.yehsung.aingcheck.core.stores.service.omokSkinsState
import com.yehsung.aingcheck.core.stores.service.setOmokSkin



private const val SEND_KEY = "ee000000-0000-4000-8000-0000000000e5"

/** Swift `GoldenExportWireRequests.groupTeam` 과 같다(판 10 다시 뽑기 2 의 그룹 id — `p_team_id` 는 글자 그대로). */
private const val GROUP_TEAM = "ef000000-0000-4000-8000-0000000000ef"

/** Swift `GoldenExportWireRequests.photoID` 와 같다(판 10 다시 뽑기의 사진 · 메시지 id — 서버 경로 모양은 소문자 uuid). */
private const val PHOTO_ID = "dd000000-0000-4000-8000-0000000000d4"

/** Swift `GoldenExportWireRequests.megaphoneBodies` 와 같은 본문(빈 · 상한+1 은 요청 없이 즉답, 나머지는 정규화한 글자로 RPC). */
private val MEGAPHONE_BODIES = listOf(
    " \n\u200B ", "가".repeat(199), "가".repeat(198), "  오늘 3시\r\n라운지에서  간식 나눠요\u0007 ", "다들", "다들",
)

/**
 * Kotlin 이 이 가지의 Swift 보다 앞선 칸 — `AchievementStatus.streakDays`(iOS 1ca907fa · ios-next-bits, 이 가지에 아직 없다). 골든은 이 가지의 Swift 로 만들어 그 칸이 없다.
 * **골든에 키가 없고 Kotlin 값이 null 일 때만** 뺀다 — 값이 있으면 그대로 빨강이고, iOS 가 들어와 골든에 키가 생기면 이 거름은 저절로 아무 일도 안 한다.
 * 〔판 10 · WP-10〕 `team_league` 봉투 칸(checkcore-group-layer.md §3-4 — Swift `TeamLeaderboardEntry` 에 `isMine` · `rank` · `visibleMembers` ·
 * `avgSeconds` 를 더하는 판, `TeamLeaderboardPage` 의 봉투 주 · `min_visible`). 옛 길(team_weekly_leaderboard) 결과에서는 늘 null 이다.
 * 〔판 10 · WP-10 검토〕 봉투 줄의 `nameHidden`(서버 `name_hidden` — 가린 이름 판정의 정본). 옛 길 결과에서는 늘 null.
 * 〔WP-20〕 배너 `quiet` 는 공용 층 07977584 의 Swift 가 싣는다(Bool, 기본 false) — Kotlin 도 같은 꼴로 맞추고 이 목록에서 뺐다.
 * 〔WP-20 · D5〕 확성기 그룹 대기 칸(`MegaphoneInfoResponse` 의 `teamId` · `teamCooldownSeconds` · `teamCooldownRemainingSeconds`)은 공용 층 72fecd73 의
 * Swift 가 같은 이름으로 싣는다 — 이 목록에서 뺐다.
 * 〔판 13 · A01〕 `AchievementStatus.eventMissions`(기간 이벤트 미션 — 맥 0.4.0 b72e9bc0 의 Swift 에는 있고, 골든을 만든 이 가지의 Swift 에는 없다).
 * 이 칸은 null 이 아니라 **빈 목록**이 '없음'이다 — 골든에 키가 없고 Kotlin 값이 빈 배열일 때만 뺀다(항목이 있으면 그대로 빨강).
 */
private val AHEAD_OF_SWIFT_KEYS = setOf(
    "streakDays", "isMine", "rank", "visibleMembers", "avgSeconds", "envelopeWeekStart", "minVisible", "nameHidden", "eventMissions",
)

/** 빈 목록이 '없음'인 앞선 칸(위 목록의 부분집합). */
private val AHEAD_OF_SWIFT_EMPTY_LIST_KEYS = setOf("eventMissions")

private fun withoutAheadOfSwiftKeys(got: JsonElement, want: JsonElement?): JsonElement = when (got) {
    is JsonObject -> JsonObject(
        got.filterNot { (k, v) ->
            k in AHEAD_OF_SWIFT_KEYS && (v is JsonNull || (k in AHEAD_OF_SWIFT_EMPTY_LIST_KEYS && v is JsonArray && v.isEmpty())) &&
                (want as? JsonObject)?.containsKey(k) != true
        }
            .mapValues { (k, v) -> withoutAheadOfSwiftKeys(v, (want as? JsonObject)?.get(k)) },
    )
    is JsonArray -> JsonArray(got.mapIndexed { i, v -> withoutAheadOfSwiftKeys(v, (want as? JsonArray)?.getOrNull(i)) })
    else -> got
}

class WireRequestsGoldenTest {
    private val u = "aa000000-0000-4000-8000-0000000000a1"
    private val p = "bb000000-0000-4000-8000-0000000000b2"
    private val m = "cc000000-0000-4000-8000-0000000000c3"
    private val rid = "dd000000-0000-4000-8000-0000000000d4"
    private val now = SwiftDate(1_789_621_500.0)
    private val t = ACCESS
    // Swift `uuidUpper` 와 같다 — 요청 본문이 소문자로 접히는지 재려고 대문자에서 만든다.
    private val mu = SwiftUUID.parse(m.uppercase())!!
    private val pu = SwiftUUID.parse(p.uppercase())!!
    private val rummyTable = listOf(
        listOf(RummyFace.joker, RummyFace(0, 7), RummyFace(1, 7)),
        listOf(RummyFace(3, 11), RummyFace(3, 12), RummyFace(3, 13)),
    )
    private val rummyLayout = RummyLayout(listOf(RummyPoint(0, 640), null))

    /**
     * 결과 타입이 rules·stores 에 있는 case(골든 spec.resultOtherLanes — 받는 갈래 이름이 적혀 있다). Swift 서비스 함수 하나 =
     * Kotlin core/stores `service` 의 **앱 함수**(net 요청 + rules 디코드 · 합성 — 스토어가 부르는 그 함수). 시험 안에서 따로 합성하지 않는다
     * (그러면 앱이 다르게 합성해도 초록이다 — 6차 c-fold 검증 지적). 이 집합이 spec.resultOtherLanes 와 **정확히** 같아야 한다.
     */
    private val rulesComposed: Map<String, suspend (SupabaseWorkService) -> Any?> = linkedMapOf(
        // 상태메시지 저장 결과(Swift setStatusMessage → StatusMessageSaveOutcome): 함수 없음은 serverNotReady, 나머지는 응답 세 칸.
        "setStatusMessage" to { s -> s.setStatusMessageOutcome(t, "집중 중") },
        "setStatusMessage(nil)" to { s -> s.setStatusMessageOutcome(t, null) },
        "setStatusMessage#outcomes" to { s -> (1..11).map { s.setStatusMessageOutcome(t, "집중 중") } },
        // 업적 · 일일 미션(AchievementStatus — 관대한 디코드, 최상위가 객체가 아닐 때만 throw).
        "achievementsStatus" to { s -> s.achievementsStatus(t) },
        "achievementsStatus#data" to { s -> s.achievementsStatus(t) },
        "achievementsStatus#lossy" to { s -> s.achievementsStatus(t) },
        "achievementsStatus#notObject" to { s -> s.achievementsStatus(t) },
        "achievementsStatus#missing" to { s -> s.achievementsStatus(t) },
        "achievementClaim" to { s -> s.achievementClaim(t, "poke10") },
        "achievementClaim#data" to { s -> s.achievementClaim(t, "poke10") },
        "achievementClaim(nil)" to { s -> s.achievementClaim(t, null) },
        "achievementClaim(nil)#data" to { s -> s.achievementClaim(t, null) },
        // 판 8(아이폰 1.0.18 맞추기): 캐릭터 보상 미션 · 오목알 스킨.
        "achievementCharacterClaim" to { s -> s.achievementCharacterClaim(t, "work100", 9) },
        "omokSkinsState" to { s -> s.omokSkinsState(t) },
        "buyOmokSkin" to { s -> s.buyOmokSkin(t, OmokStoneSkin.dice) },
        "setOmokSkin" to { s -> s.setOmokSkin(t, OmokStoneSkin.cat) },
        "setOmokSkin(nil)" to { s -> s.setOmokSkin(t, null) },
        "dailyMissionClaim" to { s -> s.dailyMissionClaim(t, "daily_gomoku") },
        "dailyMissionClaim#data" to { s -> s.dailyMissionClaim(t, "daily_gomoku") },
        "dailyMissionClaim(nil)" to { s -> s.dailyMissionClaim(t, null) },
        // 주간 근무 보상(WeeklyWorkStatus — 받기 응답도 같은 모양).
        "weeklyWorkStatus" to { s -> s.weeklyWorkStatus(t) },
        "weeklyWorkStatus#data" to { s -> s.weeklyWorkStatus(t) },
        "weeklyWorkStatus#lossy" to { s -> s.weeklyWorkStatus(t) },
        "weeklyWorkClaim" to { s -> s.weeklyWorkClaim(t) },
        "weeklyWorkClaim#data" to { s -> s.weeklyWorkClaim(t) },
        "weeklyWorkClaim(args)" to { s -> s.weeklyWorkClaim(t, "2026-09-14", 40) },
        // 확성기(Swift sendMegaphone: 본문 사전 판정 → 정규화한 글자로 RPC → MegaphoneSendResponse · megaphoneInfo → MegaphoneInfoResponse).
        "sendMegaphone" to { s -> s.sendMegaphone(t, "다들 화이팅", rid) },
        "sendMegaphone#outcomes" to { s -> MEGAPHONE_BODIES.map { body -> s.sendMegaphone(t, body, rid) } },
        "sendMegaphone#missing" to { s -> s.sendMegaphone(t, "다들 화이팅", rid) },
        "sendMegaphone#badType" to { s -> s.sendMegaphone(t, "다들 화이팅", rid) },
        "megaphoneInfo" to { s -> s.megaphoneInfo(t) },
        "megaphoneInfo#data" to { s -> listOf(s.megaphoneInfo(t), s.megaphoneInfo(t)) },
        "megaphoneInfo#badType" to { s -> s.megaphoneInfo(t) },
        // 확성기 배너(Swift fetchMegaphoneInbox → [MegaphoneBanner] — 줄 해석은 rules MegaphoneInboxItem).
        "fetchMegaphoneInbox" to { s -> s.fetchMegaphoneInbox(t) },
        "fetchMegaphoneInbox#data" to { s -> s.fetchMegaphoneInbox(t, 6) },
        "fetchMegaphoneInbox#missing" to { s -> s.fetchMegaphoneInbox(t) },
        // 내 AI 리밋(Swift fetchMyAILimits → [AILimitFetchedRow] — 행 거르기 · 라벨 정규화 AILimitDeviceLabelContract · AILimitPlanLabelContract).
        "fetchMyAILimits" to { s -> s.fetchMyAILimits(t, u) },
        "fetchMyAILimits#data" to { s -> s.fetchMyAILimits(t, u) },
        "fetchMyAILimits#filters" to { s -> s.fetchMyAILimits(t, u) },
        "fetchMyAILimits#labels" to { s -> s.fetchMyAILimits(t, u) },
    )

    /** Swift `GoldenExportWireRequests.calls` 와 같은 id · 같은 인자. 여기 없는 id 가 골든에 있으면 "미이식". */
    private val registry: Map<String, suspend (SupabaseWorkService) -> Any?> = rulesComposed + linkedMapOf(
        // ---- 인증 ----
        "signIn" to { s -> s.signIn("a@b.invalid", "pw-123456") },
        "signUp" to { s -> s.signUp("a@b.invalid", "pw-123456", "아잉") },
        "signUp(center)" to { s -> s.signUp("a@b.invalid", "pw", "아잉", "busan") },
        "refreshSession" to { s -> s.refreshSession("refresh-1") },
        "signOut" to { s -> s.signOut(t) },
        "logoutLocalScope" to { s -> s.logoutLocalScope(t) },
        "deleteMyAccount" to { s -> s.deleteMyAccount(t) },
        "sendPasswordResetCode" to { s -> s.sendPasswordResetCode("a@b.invalid") },
        "verifyPasswordResetCode" to { s -> s.verifyPasswordResetCode("a@b.invalid", "123456") },
        "updatePassword" to { s -> s.updatePassword(t, "new-pw-1") },
        "verifySignUpCode" to { s -> s.verifySignUpCode("a@b.invalid", "654321") },
        "resendSignUpCode" to { s -> s.resendSignUpCode("a@b.invalid") },
        // ---- 팀 ----
        "lookupTeamByCode" to { s -> s.lookupTeamByCode(" ab-c 12 ") },
        "fetchMyInviteCode" to { s -> s.fetchMyInviteCode(t) },
        "setTeamWeeklyGoal" to { s -> s.setTeamWeeklyGoal(t, 40) },
        "joinTeam" to { s -> s.joinTeam(t, "xyz-789") },
        "createTeam" to { s -> s.createTeam(t, "새 팀", 60) },
        "fetchTeamLeaderboard" to { s -> s.fetchTeamLeaderboard(t) },
        "fetchTeamLeaderboard(weekOffset)" to { s -> s.fetchTeamLeaderboard(t, 3L) },
        "fetchTeamLeaderboard(weekOffset)#clamp" to { s -> s.fetchTeamLeaderboard(t, 99L) },
        "fetchTeamLeaderboard(weekOffset)#fallback" to { s -> s.fetchTeamLeaderboard(t, 2L) },
        "fetchOwnMembership" to { s -> s.fetchOwnMembership(t, u) },
        "fetchTeamStatuses" to { s -> s.fetchTeamStatuses(t, "team-1", now) },
        // ---- 기록 · 토큰 · 프로필 ----
        "fetchMySessions" to { s -> s.fetchMySessions(t, u, now.addingTimeInterval(-86_400.0 * 30)) },
        "fetchMyTokenDaily" to { s -> s.fetchMyTokenDaily(t, u, "2026-08-01") },
        "fetchTokenBoard" to { s -> s.fetchTokenBoard(t, "2026-09") },
        "fetchMiniGamePublic" to { s -> s.fetchMiniGamePublic(t, u) },
        "updateMiniGamePublic" to { s -> s.updateMiniGamePublic(t, u, false) },
        "fetchMyCenter" to { s -> s.fetchMyCenter(t, u) },
        "fetchMyStatusMessage" to { s -> s.fetchMyStatusMessage(t, u) },
        "fetchTokenUsageSettings" to { s -> s.fetchTokenUsageSettings(t, u) },
        // 내 집중 한 행 GET(판 7 — 폰 메시지 게이트가 읽기만 한다). 집중을 바꾸는 updateFocusMode 는 'H'(맥 전용) 그대로다.
        "fetchMyFocusMode" to { s -> s.fetchMyFocusMode(t, u) },
        "updateTokenUsagePublic" to { s -> s.updateTokenUsagePublic(t, u, true) },
        "setDisplayName" to { s -> s.setDisplayName(t, "새이름") },
        "fetchDisplayNameChangedAt" to { s -> s.fetchDisplayNameChangedAt(t, u) },
        "setCharacter" to { s -> s.setCharacter(t, "aing_cake_choco") },
        "setCharacter(nil)" to { s -> s.setCharacter(t, null) },
        "fetchEquippedCharacter" to { s -> s.fetchEquippedCharacter(t, u) },
        "fetchMyProfileCard" to { s -> s.fetchMyProfileCard(t, u) },
        // ---- 사진 ----
        "uploadAvatar" to { s -> s.uploadAvatar(t, u, "JPEG-BYTES".encodeToByteArray()) },
        "removeAvatar" to { s -> s.removeAvatar(t, u) },
        "deleteAvatarFile" to { s -> s.deleteAvatarFile(t, u) },
        "deleteAvatarIfAny" to { s -> s.deleteAvatarIfAny(t, u) },
        // ---- 미니게임 ----
        "startMiniGameRound" to { s -> s.startMiniGameRound(t, "flappy") },
        "submitMiniGameScore" to { s -> s.submitMiniGameScore(t, "tetris", 3_000_000_000, "tok") },
        "fetchMiniGameBoard" to { s -> s.fetchMiniGameBoard(t, "timing_bar") },
        "fetchMiniGameBoard(day)" to { s -> s.fetchMiniGameBoard(t, "crossy", "2026-09-16") },
        "fetchMiniGameYesterdayWinner" to { s -> s.fetchMiniGameYesterdayWinner(t, "flappy") },
        "fetchMiniGameAllTimeBoard" to { s -> s.fetchMiniGameAllTimeBoard(t, "crossy") },
        // ---- 상점 ----
        "fetchShopState" to { s -> s.fetchShopState(t) },
        "fetchShopState(protocol)" to { s -> s.fetchShopState(t, 4) },
        "fetchShopState(protocol)#fallback" to { s -> listOf(s.fetchShopState(t, 4), s.fetchShopState(t, 4)) },
        "fetchShopState(protocol)#plain404" to { s ->
            try { s.fetchShopState(t, 4) } catch (e: SupabaseWorkServiceError) { /* authMessage("nope") — 되묻기 없음 */ }
            s.fetchShopState(t, 4)
        },
        "buyCharacter" to { s -> s.buyCharacter(t, "robot") },
        "buyCharacter(protocol)" to { s -> s.buyCharacter(t, "robot", 3) },
        "buyCharacter(protocol)#fallback" to { s -> s.buyCharacter(t, "fox", 3) },
        // ---- 메시지 ----
        "sendMessage" to { s -> s.sendMessage(t, p, "  안녕하세요\n") },
        "sendMessage#empty" to { s -> s.sendMessage(t, p, " \n ") },
        "sendMessage#tooLong" to { s -> s.sendMessage(t, p, "가".repeat(201)) },
        "fetchMessageHistory" to { s -> s.fetchMessageHistory(t) },
        "fetchMessageHistory#clamp" to { s -> s.fetchMessageHistory(t, 99, 0) },
        "fetchPokeDirectory" to { s -> s.fetchPokeDirectory(t) },
        "fetchMessageHistoryWithReads" to { s -> s.fetchMessageHistoryWithReads(t, 24, 600) },
        "fetchMessageUnreadSummary" to { s -> s.fetchMessageUnreadSummary(t) },
        "markMessagesRead" to { s -> s.markMessagesRead(t, p, "msg-9") },
        "markMessagesRead(nil)" to { s -> s.markMessagesRead(t, p, null) },
        "fetchMessageHistoryWithPokes" to { s -> s.fetchMessageHistoryWithPokes(t, 0, 50) },
        "markConversationRead" to { s -> s.markConversationRead(t, p, "msg-9", "poke-3") },
        "markConversationRead(nil)" to { s -> s.markConversationRead(t, p, null, null) },
        // ---- 릴리스 · 공지 ----
        "fetchLatestRelease" to { s -> s.fetchLatestRelease() },
        "appCurrentNotice" to { s -> s.appCurrentNotice() },
        // ---- 제보 ----
        "submitFeedback" to { s -> s.submitFeedback(t, FeedbackKind.bug, "버튼이 안 눌려요", "1.0.14", "17.6") },
        "fetchFeedbackList" to { s -> s.fetchFeedbackList(t, null, 50) },
        "fetchFeedbackList(status)" to { s -> s.fetchFeedbackList(t, FeedbackStatus.InProgress, 20) },
        "fetchFeedbackReplyLatest" to { s -> s.fetchFeedbackReplyLatest(t) },
        // ---- 차단 · 신고 ----
        "blockUser" to { s -> s.blockUser(t, p) },
        "unblockUser" to { s -> s.unblockUser(t, p) },
        "fetchBlocks" to { s -> s.fetchBlocks(t) },
        // 〔판 10 · WP-17〕 Kotlin 은 응답 status 를 읽어 돌려준다(Swift 는 아직 본문을 버린다 — 결과 "$void"). 이 골든은 **요청 바이트**를 재므로
        // 결과는 버려 Swift 와 같은 Void 로 견준다. status 읽기는 core/net WP17ReportContentStatusTest 가 잰다.
        // 〔WP-20 · D4〕 Swift `reportContent` 도 응답(`ContentReportResponse`)을 돌려준다(공용 층 49f678f6) — 결과 버리기를 걷었다.
        "reportContent" to { s -> s.reportContent(t, p, ContentReportReason.harassment, "욕설", "msg-1", true) },
        "reportContent#empty" to { s -> s.reportContent(t, p, ContentReportReason.spam, "", null, false) },
        // ---- 캐릭터 · 선물 · 뽑기 ----
        "fetchAppUserCharacters" to { s -> s.fetchAppUserCharacters(t) },
        "fetchCharacterGiftPending" to { s -> s.fetchCharacterGiftPending(t, 4) },
        "claimCharacterGift" to { s -> s.claimCharacterGift(t, "gift-1", "aing_cake_strawberry", 4) },
        "gachaPull" to { s -> s.gachaPull(t, 4, rid.uppercase()) },
        "gachaExchange" to { s -> s.gachaExchange(t, "aing_rainbow", 4, rid.uppercase()) },
        // ---- 할 일 ----
        "todoSync" to { s -> s.todoSync(t, TodoSyncRequest(emptyList(), null)) },
        "todoSync(changes)" to { s ->
            val item = TodoSyncWireItem("0000000a-0000-4000-8000-00000000000a", "할 일", 1_726_500_000_000, 1_726_500_005_000, null, null, "20240917")
            s.todoSync(t, TodoSyncRequest(listOf(item), 1_726_400_000_000))
        },
        // ---- 기기 · 폰 근무 ----
        "fetchClientRelease" to { s -> s.fetchClientRelease("ios") },
        "registerDevice" to { s -> s.registerDevice(t, "ios", "11111111-2222-4333-8444-555555555555", 2_147_483_648, "1.0.14", "tok", "production") },
        "registerDevice#tokenOnly" to { s -> s.registerDevice(t, "ios", "i", 7, null, "tok", null) },
        "unregisterDevice" to { s -> s.unregisterDevice(t, "i") },
        "setPushPrefs" to { s -> s.setPushPrefs(t, "i", PushPrefs(message = false)) },
        "startPhoneWork" to { s -> s.startPhoneWork(t) },
        "stopPhoneWork" to { s -> s.stopPhoneWork(t, "ABCDEF00-0000-4000-8000-000000000001") },
        "stopPhoneWork(nil)" to { s -> s.stopPhoneWork(t, null) },
        "touchPhoneWork" to { s -> s.touchPhoneWork(t) },
        // ---- 오목 ----
        "gomokuLobby" to { s -> s.gomokuLobby(t) },
        "gomokuChallenge" to { s -> s.gomokuChallenge(t, p, 10) },
        "gomokuCancel" to { s -> s.gomokuCancel(t, m) },
        "gomokuRespond" to { s -> s.gomokuRespond(t, m, true) },
        "gomokuMove" to { s -> s.gomokuMove(t, m, 4, 7, 8) },
        "gomokuMove#deadlock" to { s -> s.gomokuMove(t, m, 4, 7, 8) },
        "gomokuResign" to { s -> s.gomokuResign(t, m) },
        "gomokuState" to { s -> s.gomokuState(t, m, 3, 1) },
        "gomokuState#deadlock" to { s -> s.gomokuState(t, m, 0, 0) },
        "gomokuInbox" to { s -> s.gomokuInbox(t) },
        "gomokuChatSend" to { s -> s.gomokuChatSend(t, m, GomokuChatKind.quick, "잘 부탁해요") },
        "gomokuLeave" to { s -> s.gomokuLeave(t, m) },
        "gomokuChatMute" to { s -> s.gomokuChatMute(t, m, true) },
        "gomokuRanking" to { s -> s.gomokuRanking(t) },
        "gomokuWatch" to { s -> s.gomokuWatch(t, m, 12) },
        "gomokuWatchLive" to { s -> s.gomokuWatchLive(t, m, 12) },
        // ---- 체스 ----
        "chessLobby" to { s -> s.chessLobby(t) },
        "chessChallenge" to { s -> s.chessChallenge(t, p, 5) },
        "chessCancel" to { s -> s.chessCancel(t, m) },
        "chessRespond" to { s -> s.chessRespond(t, m, false) },
        "chessMove" to { s -> s.chessMove(t, m, 2, "e7e8q") },
        "chessMove#deadlock" to { s -> s.chessMove(t, m, 2, "e2e4") },
        "chessResign" to { s -> s.chessResign(t, m) },
        "chessOfferDraw" to { s -> s.chessOfferDraw(t, m) },
        "chessRespondDraw" to { s -> s.chessRespondDraw(t, m, true) },
        "chessState" to { s -> s.chessState(t, m, 9) },
        "chessRanking" to { s -> s.chessRanking(t) },
        "chessWatch" to { s -> s.chessWatch(t, m, 0) },
        "chessWatchLive" to { s -> s.chessWatchLive(t, m, 0) },
        // ---- 테트리스 ----
        "tetrisLobby" to { s -> s.tetrisLobby(t) },
        "tetrisChallenge" to { s -> s.tetrisChallenge(t, p, 3) },
        "tetrisCancel" to { s -> s.tetrisCancel(t, m) },
        "tetrisRespond" to { s -> s.tetrisRespond(t, m, true) },
        "tetrisReport" to { s ->
            s.tetrisReport(t, TetrisReportRequest(pMatchId = m, pSeq = 12, pBoard = ".".repeat(200), pLines = 4, pGarbageSent = 2, pGarbageApplied = 1, pPending = 3, pToppedOut = false))
        },
        "tetrisState" to { s -> s.tetrisState(t, m) },
        "tetrisResign" to { s -> s.tetrisResign(t, m) },
        "tetrisRanking" to { s -> s.tetrisRanking(t) },
        // 1:1 길건너(판 8 — iOS 1.0.18 맞추기). 보고의 55P03 은 공용 duelRPC 가 SQLSTATE 를 잃어 몸통을 따로 둔다(CrossyDuelLockNotAvailable).
        "crossyDuelLobby" to { s -> s.crossyDuelLobby(t) },
        "crossyDuelLobby(light)" to { s -> s.crossyDuelLobby(t, users = false) },
        "crossyDuelChallenge" to { s -> s.crossyDuelChallenge(t, p, 3) },
        "crossyDuelCancel" to { s -> s.crossyDuelCancel(t, m) },
        "crossyDuelRespond" to { s -> s.crossyDuelRespond(t, m, true) },
        "crossyDuelReport" to { s -> s.crossyDuelReport(t, m, CrossyDuelReportBody(seq = 12, score = 37, deaths = 2)) },
        "crossyDuelReport#lockTimeout" to { s -> s.crossyDuelReport(t, m, CrossyDuelReportBody(seq = 13, score = 100, deaths = 2)) },
        "crossyDuelState" to { s -> s.crossyDuelState(t, m) },
        "crossyDuelResign" to { s -> s.crossyDuelResign(t, m) },
        "crossyDuelRanking" to { s -> s.crossyDuelRanking(t) },
        // 아잉 마작(판 8 — iOS 1.0.18 맞추기). 몸통은 공용 duelRPC(교착 재시도는 쓰기 · state 만). 패는 물리 id(적5 = 16).
        "mahjongLobby" to { s -> s.mahjongLobby(t) },
        "mahjongCreate" to { s -> s.mahjongCreate(t, 5, true, "hanchan") },
        "mahjongInvite" to { s -> s.mahjongInvite(t, m, p) },
        "mahjongJoin" to { s -> s.mahjongJoin(t, m) },
        "mahjongDecline" to { s -> s.mahjongDecline(t, m) },
        "mahjongLeave" to { s -> s.mahjongLeave(t, m) },
        "mahjongStart" to { s -> s.mahjongStart(t, m) },
        "mahjongState" to { s -> s.mahjongState(t, m, 7) },
        "mahjongAct" to { s -> s.mahjongAct(t, m, 12, "discard", listOf(com.yehsung.aingcheck.core.rules.mahjong.MahjongTile.of(16)!!)) },
        "mahjongAct(tsumo)" to { s -> s.mahjongAct(t, m, 13, "tsumo", emptyList()) },
        "mahjongCallAnswer" to { s ->
            s.mahjongCallAnswer(t, m, 3, "chi", listOf(com.yehsung.aingcheck.core.rules.mahjong.MahjongTile.of(9)!!, com.yehsung.aingcheck.core.rules.mahjong.MahjongTile.of(13)!!))
        },
        "mahjongBack" to { s -> s.mahjongBack(t, m) },
        "mahjongReact" to { s -> s.mahjongReact(t, m, "aing_heart") },
        "mahjongRanking" to { s -> s.mahjongRanking(t) },
        "tetrisWatchLive" to { s -> s.tetrisWatchLive(t, m) },
        "tetrisWatch" to { s -> s.tetrisWatch(t, m) },
        // ---- 결과 대조(서비스 후처리) ----
        "signIn#data" to { s -> s.signIn("a@b.invalid", "pw-123456") },
        "signUp#session" to { s -> s.signUp("a@b.invalid", "pw-123456", "아잉") },
        "signUp#confirm" to { s -> s.signUp("a@b.invalid", "pw-123456", "아잉") },
        "signUp#exists" to { s -> s.signUp("a@b.invalid", "pw-123456", "아잉") },
        "signUp#noIdentitiesKey" to { s -> s.signUp("a@b.invalid", "pw-123456", "아잉") },
        "verifySignUpCode#expired" to { s -> s.verifySignUpCode("a@b.invalid", "654321") },
        "sendPasswordResetCode#rateLimited" to { s -> s.sendPasswordResetCode("a@b.invalid") },
        "updatePassword#same" to { s -> s.updatePassword(t, "new-pw-1") },
        "lookupTeamByCode#data" to { s -> s.lookupTeamByCode("abc-123") },
        "lookupTeamByCode#none" to { s -> s.lookupTeamByCode("abc-123") },
        "fetchMyInviteCode#data" to { s -> s.fetchMyInviteCode(t) },
        "joinTeam#data" to { s -> s.joinTeam(t, "xyz-789") },
        "joinTeam#none" to { s -> s.joinTeam(t, "xyz-789") },
        "createTeam#data" to { s -> s.createTeam(t, "새 팀", 60) },
        "fetchTeamLeaderboard#data" to { s -> s.fetchTeamLeaderboard(t) },
        "fetchOwnMembership#data" to { s -> s.fetchOwnMembership(t, u) },
        "fetchOwnMembership#defaults" to { s -> s.fetchOwnMembership(t, u) },
        "fetchOwnMembership#none" to { s -> s.fetchOwnMembership(t, u) },
        "fetchTeamStatuses#data" to { s -> s.fetchTeamStatuses(t, "team-1", now) },
        "fetchTeamStatuses#devicesFail" to { s -> s.fetchTeamStatuses(t, "team-1", now) },
        "fetchMySessions#data" to { s -> s.fetchMySessions(t, u, now.addingTimeInterval(-86_400.0)) },
        "fetchMiniGamePublic#data" to { s -> s.fetchMiniGamePublic(t, u) },
        "fetchMyCenter#data" to { s -> s.fetchMyCenter(t, u) },
        "fetchMyStatusMessage#data" to { s -> s.fetchMyStatusMessage(t, u) },
        "fetchTokenUsageSettings#data" to { s -> s.fetchTokenUsageSettings(t, u) },
        "fetchTokenUsageSettings#none" to { s -> s.fetchTokenUsageSettings(t, u) },
        "fetchMyFocusMode#data" to { s -> s.fetchMyFocusMode(t, u) },
        // 〔판 10 · WP-20〕 공용 층 07977584 로 다시 뽑은 골든: 폰 1.0.19 가 부르기 시작해 Swift 가 case 로 옮긴 여덟(판 9 에서 같은 이름으로 옮긴 함수).
        "ensureRegionGift" to { s -> s.ensureRegionGift(t, 10) },
        "ensureRegionGift#missing" to { s -> s.ensureRegionGift(t, 10) },
        "uploadMessagePhoto" to { s -> s.uploadMessagePhoto(t, "$u/$PHOTO_ID.jpg", "JPEG-BYTES".encodeToByteArray()) },
        "sendPhotoMessage" to { s ->
            s.sendPhotoMessage(t, com.yehsung.aingcheck.core.wire.messages.SendPhotoMessageRequest(p, "$u/$PHOTO_ID.jpg", 1_600, 1_200, "주말 사진", PHOTO_ID))
        },
        "fetchMessagePhotoData" to { s -> s.fetchMessagePhotoData(t, "$p/$PHOTO_ID.jpg") },
        "fetchMessagePage" to { s -> s.fetchMessagePage(t, p, u, null, com.yehsung.aingcheck.core.rules.text.MessageNoticeText.olderPageLimit) },
        "uploadFeedbackShot" to { s -> s.uploadFeedbackShot(t, "$u/fb-1/1.jpg", "JPEG-BYTES".encodeToByteArray()) },
        "attachFeedbackShot" to { s -> s.attachFeedbackShot(t, "fb-1", "$u/fb-1/1.jpg", 1_280, 720) },
        "fetchFeedbackShots" to { s -> s.fetchFeedbackShots(t, listOf("FB-1", "fb-2")) },
        // ---- 〔WP-20 다시 뽑기 2〕 아이폰 1.0.20 이 부르기 시작한 그룹 층 스물여덟(Swift 'g1' 태그 → case). 응답은 '함수 없음' → null.
        //      합본 둘(joinGroupOrTeam · setWeeklyGoal)은 Kotlin 스토어가 모드를 가르므로 group 갈래의 같은 RPC 함수를 부르고 Swift 합본과 같은 값만 돌려준다 ----
        "fetchAppBootstrap" to { s -> s.fetchAppBootstrap(t, AppBootstrapRequest("ios", 36, "1.0.20")) },
        "fetchGroups" to { s -> s.fetchGroups(t) },
        "previewGroup" to { s -> s.previewGroup("ABCD12", t) },
        "fetchPublicGroups" to { s -> s.fetchPublicGroups(t, "소마", 20, JsonPrimitive(12)) },
        "createGroup" to { s -> s.createGroup(t, "우리", 40, "private", "approval", rid.lowercase()) },
        "joinGroupOrTeam" to { s -> s.joinGroup(t, "ABCD12")?.teamId },
        "joinPublicGroup" to { s -> s.joinPublicGroup(t, GROUP_TEAM) },
        "cancelJoinRequest" to { s -> s.cancelJoinRequest(t, GROUP_TEAM) },
        "fetchJoinRequests" to { s -> s.fetchJoinRequests(t, GROUP_TEAM) },
        "decideJoinRequest" to { s -> s.decideJoinRequest(t, rid.lowercase(), true) },
        "leaveGroup" to { s -> s.leaveGroup(t, GROUP_TEAM) },
        "kickMember" to { s -> s.kickMember(t, GROUP_TEAM, p) },
        "setMemberRole" to { s -> s.setMemberRole(t, GROUP_TEAM, p, GroupRole.deputy) },
        "transferOwnership" to { s -> s.transferOwnership(t, GROUP_TEAM, p) },
        "disbandGroup" to { s -> s.disbandGroup(t, GROUP_TEAM) },
        "updateGroup" to { s -> s.updateGroup(t, GROUP_TEAM, GroupPatch(name = "새 이름", visibility = "private", joinPolicy = "approval", inviteByMembers = true)) },
        "setWeeklyGoal" to { s ->
            // Swift 합본 `setWeeklyGoal(mode: .group)`: ok 면 응답 팀의 목표(없으면 보낸 값), 아니면 null.
            s.updateGroup(t, GROUP_TEAM, GroupPatch(weeklyGoalHours = 40))?.let { r -> if (r.status == "ok") (r.team?.weeklyGoalHours ?: 40L) else null }
        },
        "rotateInviteCode" to { s -> s.rotateInviteCode(t, GROUP_TEAM, SwiftDate(1_796_083_200.0), 5) },
        "setMyGroupPrefs" to { s -> s.setMyGroupPrefs(t, GROUP_TEAM, GroupPrefs(chatMuted = true)) },
        "fetchGroupBoard" to { s -> s.fetchGroupBoard(t, GROUP_TEAM) },
        "fetchLeague" to { s -> s.fetchLeague(t, 0) },
        "fetchLeague#week" to { s -> s.fetchLeague(t, 2) },
        "fetchPersonRanking" to { s -> s.fetchPersonRanking(t, GROUP_TEAM, 0) },
        "fetchPersonRanking#week" to { s -> s.fetchPersonRanking(t, GROUP_TEAM, 2) },
        "sendGroupChat" to { s -> s.sendGroupChat(t, GROUP_TEAM, "안녕", PHOTO_ID) },
        "fetchGroupChatPage" to { s -> s.fetchGroupChatPage(t, GROUP_TEAM, 120, 30) },
        "markGroupChatRead" to { s -> s.markGroupChatRead(t, GROUP_TEAM, 9_007_199_254_740_993L) },
        "fetchGroupChatUnread" to { s -> s.fetchGroupChatUnread(t) },
        "confirmAge" to { s -> s.confirmAge(t, "2026-12-01") },
        "reportTarget" to { s -> s.reportTarget(t, ReportTargetKind.teamChat, ref = "123", teamID = GROUP_TEAM, reason = "spam") },
        // ---- 〔WP-20 다시 뽑기 3〕 아이폰 1.0.20(e2d51ab4)이 더 부르기 시작한 열(Swift 'g1' 태그 → case). RPC 넷 · 사진 보내기는 '함수 없음' → null,
        //      GoTrue 교환 둘은 토큰 응답 → 세션, 사진 올리기 · 받기는 1:1 사진 case 와 같은 꼴, 로그인 주소는 요청 없음(결과 = 주소) ----
        "checkDisplayName" to { s -> s.checkDisplayName(" 새봄 ") },
        "checkDisplayName(token)" to { s -> s.checkDisplayName("새봄", t) },
        "completeProfile" to { s -> s.completeProfile(t, "새봄", true, "2026-12-01") },
        "fetchMyAccount" to { s -> s.fetchMyAccount(t) },
        "setRankVisibility" to { s -> s.setRankVisibility(t, "minigame", "global", false) },
        "socialAuthorizeURL" to { s ->
            // 〔남은 갈림 · WP-16 검토에서 받아들임〕 Kotlin 은 redirect_to 값의 `:` · `/` 를 %3A · %2F 로 싸고(인계 android-social-login-handoff.md §2
            // 글자 — SocialAuthRequestTest 가 그 바이트를 잠근다), CheckCore 는 URLComponents 라 싸지 않는다. GoTrue 는 질의를 풀어(Go url.Query)
            // 같은 aingcheck://auth/callback 으로 허용 목록과 견준다 — 여기서는 그 두 글자만 풀어 나머지(경로 · 질의 이름 · 차례 · s256)를 대조한다.
            val url = s.socialAuthorizeURL(SocialProvider.GOOGLE, SocialAuthPaths.androidRedirect, "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
            SwiftURL.parse(url.replace("%3A", ":").replace("%2F", "/"))
        },
        "exchangePKCE" to { s -> s.exchangePKCE("code-1", "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk").session },
        "exchangeIDToken" to { s ->
            // 안드로이드에는 기기 안 id_token 로그인이 없다(§13-6 M — 구글 · 애플 모두 브라우저 PKCE). 앱 함수 없이, PKCE 교환과 같은 바탕
            // (공개 `send` · [SocialAuthPaths.token] · 같은 토큰 응답 디코드)으로 아이폰 요청 바이트를 짓는다 — 이 길을 쓰게 되면 core/net 함수로 옮긴다.
            val body = JsonObject(mapOf("provider" to JsonPrimitive("apple"), "id_token" to JsonPrimitive("id-token-1"), "nonce" to JsonPrimitive("nonce-1")))
            val data = s.send(SocialAuthPaths.token, "POST", listOf("grant_type" to "id_token"), s.encode(body), accessToken = null, prefer = null)
            val r = s.decode(PKCEGrantResponse.serializer(), data)
            SupabaseSession(r.accessToken, r.refreshToken, r.user.id)
        },
        "uploadGroupChatPhoto" to { s -> s.uploadGroupChatPhoto(t, GROUP_TEAM, u, "JPEG-BYTES".encodeToByteArray(), PHOTO_ID) },
        "sendGroupChatPhoto" to { s -> s.sendGroupChatPhoto(t, GROUP_TEAM, "$GROUP_TEAM/$u/$PHOTO_ID.jpg", 1_600, 1_200, null, PHOTO_ID) },
        "sendGroupChatPhoto(body)" to { s -> s.sendGroupChatPhoto(t, GROUP_TEAM, "$GROUP_TEAM/$u/$PHOTO_ID.jpg", 1_600, 1_200, "주말 사진", PHOTO_ID) },
        "fetchGroupChatPhotoData" to { s -> s.fetchGroupChatPhotoData(t, "$GROUP_TEAM/$p/$PHOTO_ID.jpg") },
        // 아이폰 계정 삭제의 애플 연결 끊기 — 안드로이드 함수에 아이폰 자리(코드 · client id)를 넘겨 같은 바이트를 낸다(앱은 코드가 없어 `{}`).
        // 결과 이름: 아이폰 MobileAppleRevokeResult 는 셋(deleted · revoked · notRevoked), Kotlin 은 404 를 NOT_DEPLOYED 로 따로 둔다 — 둘 다
        // '철회 못 함 → delete_my_account 로 그대로'라 아이폰 이름으로 접어 대조한다.
        "revokeAppleBeforeDeletion" to { s -> appleRevokeName(s.revokeAppleBeforeDeletion(t, "apple-code-1", "golden.invalid.client")) },
        "revokeAppleBeforeDeletion#missing" to { s -> appleRevokeName(s.revokeAppleBeforeDeletion(t, "apple-code-1", "golden.invalid.client")) },
        // ---- 〔골든 4부 · 공용 층 0312dba4 8물결〕 계정 삭제 '다시 확인'(계약 §13-7 G11 줄 · Swift `Group/AccountDeletionReauth.swift`) — 앱 함수 그대로:
        //      discard_reauth_account = RpcSocialAuth `discardReauthAccount`(경로 · 본문 `{}` · 다시 확인 세션 토큰) · 세션 닫기 = 같은 앱 함수 둘을
        //      세션 스토어 deleteSocialAccount 의 차례로 · 다시 확인 주소 = 세션 SocialSignInStore 와 같이 `SocialReauthURL.forProvider(socialAuthorizeURL(…))` ----
        "discardReauthAccount" to { s -> reauthDiscardStatus(s, t) },
        "discardReauthAccount#kept" to { s -> reauthDiscardStatus(s, t) },
        "discardReauthAccount#missing" to { s -> reauthDiscardStatus(s, t) },
        "closeDeletionReauth" to { s -> closeDeletionReauth(s, SupabaseSession(t, "reauth-refresh", p), u) },
        "closeDeletionReauth(same)" to { s -> closeDeletionReauth(s, SupabaseSession(t, "reauth-refresh", u), u) },
        "socialAuthorizeURL(reauth)" to { s -> reauthAuthorizeURL(s, SocialProvider.GOOGLE) },
        "socialAuthorizeURL(reauth-apple)" to { s -> reauthAuthorizeURL(s, SocialProvider.APPLE) },
        "setDisplayName#data" to { s -> s.setDisplayName(t, "새이름") },
        "fetchDisplayNameChangedAt#data" to { s -> s.fetchDisplayNameChangedAt(t, u) },
        "fetchEquippedCharacter#data" to { s -> s.fetchEquippedCharacter(t, u) },
        "fetchEquippedCharacter#noRow" to { s -> s.fetchEquippedCharacter(t, u) },
        "fetchAILimitMainDeviceID" to { s -> s.fetchAILimitMainDeviceID(t, u) },
        "fetchAILimitMainDeviceID#blank" to { s -> s.fetchAILimitMainDeviceID(t, u) },
        "fetchAILimitMainDeviceID#none" to { s -> s.fetchAILimitMainDeviceID(t, u) },
        "fetchAILimitMainDeviceID#null" to { s -> s.fetchAILimitMainDeviceID(t, u) },
        "removeAvatar#gone404" to { s -> s.removeAvatar(t, u) },
        "removeAvatar#left" to { s -> s.removeAvatar(t, u) },
        "deleteAvatarFile#notFoundBody" to { s -> s.deleteAvatarFile(t, u) },
        "fetchMiniGameBoard#data" to { s -> s.fetchMiniGameBoard(t, "flappy") },
        "fetchMiniGameYesterdayWinner#data" to { s -> s.fetchMiniGameYesterdayWinner(t, "crossy") },
        "fetchMiniGameYesterdayWinner#none" to { s -> s.fetchMiniGameYesterdayWinner(t, "crossy") },
        "fetchMiniGameAllTimeBoard#data" to { s -> s.fetchMiniGameAllTimeBoard(t, "crossy") },
        "sendMessage#data" to { s -> s.sendMessage(t, p, "안녕") },
        "fetchMessageHistory#data" to { s -> s.fetchMessageHistory(t) },
        "fetchMessageHistoryWithReads#data" to { s -> s.fetchMessageHistoryWithReads(t, 24, 600) },
        "fetchMessageHistoryWithPokes#data" to { s -> s.fetchMessageHistoryWithPokes(t, 24, 500) },
        // 〔9물결 · 골든 3부 ②〕 탈퇴한 상대 — Swift 는 전송 층에서 이름 · 사진을 바꾸고 Kotlin 은 스토어가 바꾼다(층 차이). 스토어 생산 함수로 같은 끝 결과를 잰다(storeNamed).
        "fetchMessageHistory#peerDeleted" to { s -> storeNamed(s.fetchMessageHistory(t)) },
        "fetchMessageHistoryWithReads#peerDeleted" to { s -> storeNamed(s.fetchMessageHistoryWithReads(t, 24, 600)) },
        "fetchMessageHistoryWithPokes#peerDeleted" to { s -> storeNamed(s.fetchMessageHistoryWithPokes(t, 24, 500)) },
        "appCurrentNotice#error" to { s -> s.appCurrentNotice() },
        "submitFeedback#data" to { s -> s.submitFeedback(t, FeedbackKind.request, "기능 요청", "1.0.14", "17.6") },
        "fetchFeedbackList#data" to { s -> s.fetchFeedbackList(t, null, 50) },
        "signOut#serverError" to { s -> s.signOut(t) },
        "fetchFeedbackReplyLatest#data" to { s -> s.fetchFeedbackReplyLatest(t) },
        "fetchBlocks#data" to { s -> s.fetchBlocks(t) },
        "fetchAppUserCharacters#data" to { s -> s.fetchAppUserCharacters(t) },
        "fetchAppUserCharacters#missing" to { s -> s.fetchAppUserCharacters(t) },
        "fetchAppUserCharacters#plain404" to { s -> s.fetchAppUserCharacters(t) },
        "fetchAppUserCharacters#serverError" to { s -> s.fetchAppUserCharacters(t) },
        "fetchCharacterGiftPending#missing" to { s -> s.fetchCharacterGiftPending(t, 4) },
        "startPhoneWork#data" to { s -> s.startPhoneWork(t) },
        // ---- 아잉 큐브 ----
        "rummyLobby" to { s -> s.rummyLobby(t) },
        "rummyLobby#data" to { s -> s.rummyLobby(t) },
        "rummyLobby#deadlock" to { s -> s.rummyLobby(t) },
        "rummyCreate" to { s -> s.rummyCreate(t, 5, true) },
        "rummyCreate#data" to { s -> s.rummyCreate(t, 5, false) },
        "rummyInvite" to { s -> s.rummyInvite(t, mu, pu) },
        "rummyJoin" to { s -> s.rummyJoin(t, mu) },
        "rummyDecline" to { s -> s.rummyDecline(t, mu) },
        "rummyLeave" to { s -> s.rummyLeave(t, mu) },
        "rummyStart" to { s -> s.rummyStart(t, mu) },
        "rummyState" to { s -> s.rummyState(t, mu) },
        "rummyState#data" to { s -> s.rummyState(t, mu) },
        "rummyState#finished" to { s -> s.rummyState(t, mu) },
        "rummyDraft" to { s -> s.rummyDraft(t, mu, 7, rummyTable) },
        "rummyDraft(layout)" to { s -> s.rummyDraft(t, mu, 7, rummyTable, rummyLayout) },
        "rummyPlay" to { s -> s.rummyPlay(t, mu, 8, rummyTable) },
        "rummyPlay(layout)" to { s -> s.rummyPlay(t, mu, 8, rummyTable, rummyLayout) },
        "rummyPlay#deadlock" to { s -> s.rummyPlay(t, mu, 8, rummyTable) },
        "rummyHeartbeat" to { s -> s.rummyHeartbeat(t, mu) },
        "rummyReact" to { s -> s.rummyReact(t, mu, "joy") },
        "rummyDraw" to { s -> s.rummyDraw(t, mu, 9) },
        "rummyRanking" to { s -> s.rummyRanking(t) },
        "rummyRanking#data" to { s -> s.rummyRanking(t) },
        // ---- 아잉 뒤집기(판 7 — core/net RpcReversi.kt) ----
        "reversiLobby" to { s -> s.reversiLobby(t) },
        "reversiLobby#data" to { s -> s.reversiLobby(t) },
        "reversiChallenge" to { s -> s.reversiChallenge(t, p, 5) },
        "reversiCancel" to { s -> s.reversiCancel(t, m) },
        "reversiRespond" to { s -> s.reversiRespond(t, m, true) },
        "reversiState" to { s -> s.reversiState(t, m, 3) },
        "reversiState#data" to { s -> s.reversiState(t, m, 0) },
        "reversiMove" to { s -> s.reversiMove(t, m, 4, 19) },
        "reversiResign" to { s -> s.reversiResign(t, m) },
        "reversiRanking" to { s -> s.reversiRanking(t) },
        "reversiWatch" to { s -> s.reversiWatch(t, m, 2) },
        "reversiWatchLive" to { s -> s.reversiWatchLive(t, m, 2) },
        // ---- 안 읽음 요약 v2 · 전송 멱등 키 ----
        "fetchMessageUnreadSummary(v2)" to { s -> s.fetchMessageUnreadSummary(t, "message_unread_summary_v2") },
        "sendMessage(key)" to { s -> s.sendMessage(t, p, "  안녕\n세상 ", SEND_KEY) },
        "sendMessage(key)#duplicate" to { s -> s.sendMessage(t, p, "안녕", SEND_KEY) },
        "sendMessage(key)#missing" to { s -> s.sendMessage(t, p, "안녕", SEND_KEY) },
        "sendMessage(key)#missingTwice" to { s -> s.sendMessage(t, p, "안녕", SEND_KEY) },
        // ---- 상점 번호 깃발(C§4 #9) ----
        "fetchShopState(protocol)#html404" to { s -> listOf(s.fetchShopState(t, 4), s.fetchShopState(t, 4)) },
        "fetchShopState(protocol)#recheck" to { s ->
            val first = s.fetchShopState(t, 4)
            clockNow = now.addingTimeInterval(299.999)
            val second = s.fetchShopState(t, 4)
            clockNow = now.addingTimeInterval(300.0)
            val third = s.fetchShopState(t, 4)
            listOf(first, second, third)
        },
    )

    /** Kotlin [AppleRevokeResult] → 아이폰 `MobileAppleRevokeResult` 갈래 이름(404 · 그 밖 실패 = notRevoked). */
    private fun appleRevokeName(r: AppleRevokeResult): String = when (r) {
        AppleRevokeResult.DELETED -> "deleted"
        AppleRevokeResult.REVOKED -> "revoked"
        AppleRevokeResult.NOT_DEPLOYED, AppleRevokeResult.NOT_REVOKED -> "notRevoked"
    }

    /**
     * 〔골든 4부〕 Swift `discardReauthAccount(accessToken:)?.status` 와 같은 값 — Kotlin 앱 함수의 세 갈래를 status 글자로 접는다.
     * Swift 는 함수 없음(PGRST202)을 nil 로 돌려주고(optionalRPC), Kotlin 은 던진다(세션 스토어가 FAILED 로 접는다 — 앱 길은 같다).
     * 여기서는 **함수 없음만** null 로 접고 그 밖 실패는 그대로 던져 결과 대조에 남긴다. FAILED(2xx 의 unauthorized · 모르는 답)는 Swift 가 글자를
     * 그대로 두므로 접지 않는다(어느 Swift 글자와도 같지 않은 표지 — 그런 case 가 생기면 빨갛다).
     */
    private suspend fun reauthDiscardStatus(s: SupabaseWorkService, accessToken: String): String? {
        val r = try {
            s.discardReauthAccount(accessToken)
        } catch (e: SupabaseWorkServiceError) {
            if (ServiceErrorClassifier.isMissingFunction(e)) return null
            throw e
        }
        return when (r) {
            ReauthDiscardResult.DISCARDED -> "discarded"
            ReauthDiscardResult.KEPT -> "kept"
            ReauthDiscardResult.FAILED -> "\$failed"
        }
    }

    /**
     * 〔골든 4부〕 Swift 공용 `closeDeletionReauth(_:accountUserID:)` 의 차례: 다른 사람이면 discard(던짐도 삼킨다 — 세션 스토어
     * `discardReauthAccountBestEffort` 와 같다) → 답과 상관없이 그 세션만 `signOut`(`logout?scope=local`), 같은 사람이면 로그아웃만.
     * 안드로이드 앱에서 이 차례는 SessionStore.deleteSocialAccount 한 곳(다른 사람 갈래)이고 AccountDeletionAndroidPathTest 가 잠근다 — 여기서는 같은
     * 앱 함수 둘로 Swift 와 요청 바이트 · 차례를 대조한다. 같은 사람 갈래는 안드로이드가 이어서 지우므로(로그아웃만으로 끝나는 길은 세대가 바뀐 때뿐)
     * 로그아웃 한 줄의 바이트만 대조하는 셈이다.
     */
    private suspend fun closeDeletionReauth(s: SupabaseWorkService, reauth: SupabaseSession, accountUserID: String): String? {
        val answer = if (reauth.userID != accountUserID) {
            try {
                reauthDiscardStatus(s, reauth.accessToken)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                null
            }
        } else {
            null
        }
        s.signOut(reauth.accessToken)
        return answer
    }

    /**
     * 〔골든 4부〕 다시 확인 로그인 주소 — 세션 SocialSignInStore.begin 과 같은 조립(평소 주소 → `SocialReauthURL.forProvider`). 구글은 끝에
     * `prompt=select_account` 를 붙이고(Swift `extraQueryItems` 도 끝에 붙인다 — 차례가 같다), 애플은 그대로. 평소 주소 case 와 같은 남은 갈림
     * (redirect_to 의 `:` · `/` 싸기)만 풀어 대조한다.
     */
    private fun reauthAuthorizeURL(s: SupabaseWorkService, provider: SocialProvider): SwiftURL? {
        val authorize = s.socialAuthorizeURL(provider, SocialAuthPaths.androidRedirect, "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        return SwiftURL.parse(SocialReauthURL.forProvider(provider, authorize).replace("%3A", ":").replace("%2F", "/"))
    }

    /**
     * 〔9물결 · 골든 3부 ②〕 탈퇴한 상대(§13-7 `peer_deleted`)의 이름 · 사진. Swift 는 전송 층(`MessageNoticeText.peerName(_:peerDeleted:)` · 사진 nil)에서 바꾸고,
     * Kotlin 은 전선(RpcExtras · RpcCore)이 서버 이름 그대로(빈 이름 → '사용자')를 두고 메시지 스토어가 화면에 낼 때 바꾼다 — 층 차이(받아들임, 생산 코드 그대로).
     * 같은 끝 결과인지 재려고 **스토어가 쓰는 생산 함수 그대로** 건다: 탈퇴 판정 [MessagesReachRules.deletedPeers](스토어 `deletedPeerIDs` 의 줄 몫) →
     * 메시지 줄 [MessagesReachRules.asDeleted](스토어 `conversationItems`) · 찌르기 줄 [MessagesReachRules.namingDeleted](대화 목록 `MessagesThreadListRules.rows`).
     * 시험에 있는 것은 줄 → [MessagesReachRules.Row] 칸 옮기기([reachRows] — 스토어 `reachRows` 와 같은 칸)와 상대마다 고르기뿐이다.
     */
    private fun reachRows(messages: List<MessageHistoryEntry>, pokes: List<MessagePokeLogEntry>): List<MessagesReachRules.Row> =
        messages.map { MessagesReachRules.Row(it.peerUserID, it.createdAt.timeIntervalSince1970, it.canSend, it.fromDeleted == true, it.peerDeleted) } +
            pokes.map {
                MessagesReachRules.Row(it.peerUserID, it.createdAt.timeIntervalSince1970, it.canSend, it.fromDeleted == true, it.peerDeleted, isPoke = true)
            }

    private fun storeNamed(
        messages: List<MessageHistoryEntry>,
        deleted: Set<String> = MessagesReachRules.deletedPeers(reachRows(messages, emptyList())),
    ): List<MessageHistoryEntry> = messages.map { if (it.peerUserID in deleted) MessagesReachRules.asDeleted(MessageEntry(it)).wire else it }

    private fun storeNamed(combined: MessageHistoryWithPokes): MessageHistoryWithPokes {
        val deleted = MessagesReachRules.deletedPeers(reachRows(combined.messages, combined.pokes))
        return combined.copy(messages = storeNamed(combined.messages, deleted), pokes = MessagesReachRules.namingDeleted(combined.pokes, deleted))
    }

    /** 서비스 시계(Swift `WireClock`) — case 마다 [now] 로 되돌린다. */
    private var clockNow = now

    /** Swift `nowMarked`: 응답 시각을 못 읽어 시계로 떨어진 값 → "$now"(Swift = 벽시계 Date(), Kotlin = 주입 시계 — 앱 조립에서 시스템 시계). */
    private fun nowMarked(date: SwiftDate): Any = if (date == clockNow) "\$now" else date

    /** 날짜 · 주소 · uuid 잎만 아는 덤프(아래 칸 빼기 자리가 안쪽 값을 같은 규칙으로 덤프하려고 — 자기 자신을 부르지 않게). */
    private val baseDumper = GoldenDump(leaf = { v ->
        when (v) {
            is SwiftDate -> GoldenDump.date(v.timeIntervalSince1970)
            is SwiftURL -> JsonObject(mapOf("\$url" to JsonPrimitive(v.absoluteString)))
            is SwiftUUID -> JsonObject(mapOf("\$uuid" to JsonPrimitive(v.lowercased)))
            else -> null
        }
    })

    /**
     * 〔판 10 · WP-06〕 Swift 에 없는 Kotlin 칸 — 팀원 상태의 그룹 현황 칸(boardFetchedAt … — checkcore §3-4 '새 칸 — 맨 뒤, 기본값 있음').
     * Swift `TeamMemberStatus` 는 이 칸들을 싣지 않는다(맥은 `TeamMemberStatus(groupBoardMember:)` 로 옮겨 담기만 — 갈림 D6). Swift 덤프와 맞출 때
     * **이것만** 뺀다(칸 이름은 속성 참조 — 이름을 바꾸면 컴파일이 깨진다).
     * 〔WP-20〕 공용 층 72fecd73 · 아이폰 0e30cf38 로 다시 뽑아 걷은 것: 폰 근무 `resumed`(D7) · 팀원 `suspended`(서버 ③) · 1:1 줄 `canSend` ·
     * `fromDeleted` · `peerDeleted`(D3) · 명부 `teamIds`(D2) — Swift 가 같은 이름으로 싣는다.
     * 〔골든 3부 — 남김〕 공용 층 0966faf9 에도 Swift `TeamMemberStatus` 는 이 칸들이 없다(맥은 그룹 현황 줄을 `TeamMemberStatus(groupBoardMember:)` 로
     * 옮겨 담기만 하고 표시 칸은 따로 든다 — 갈림 D6 그대로).
     */
    private val teamMemberKotlinOnly: Set<String> = setOf(
        TeamMemberStatus::boardFetchedAt.name, TeamMemberStatus::serverStale.name, TeamMemberStatus::workVisible.name,
        TeamMemberStatus::role.name, TeamMemberStatus::character.name, TeamMemberStatus::statusMessage.name,
        TeamMemberStatus::center.name, TeamMemberStatus::focusMode.name, TeamMemberStatus::isOperator.name,
        TeamMemberStatus::isFromGroupBoard.name,
    )

    /**
     * 〔판 13 · 그룹 사진〕 리그 줄 `photoPath` — 공용 층 0a19a600(아이폰 1.0.24 · 맥 0.4.4)의 Swift `TeamLeaderboardEntry.photoPath` 가 같은 이름 ·
     * 같은 꼴(String? 맨 끝 기본 nil)로 싣는다. 지금 골든은 그보다 앞선 0966faf9 에서 뽑은 것이라 칸이 없다 — 골든을 다시 뽑으면 이 빼기를 걷는다.
     */
    private val leaderboardKotlinOnly: Set<String> = setOf(TeamLeaderboardEntry::photoPath.name)

    // 〔골든 3부〕 신고 응답 `messageAttached` 빼기 · 찌르기 줄 `canSend` · `fromDeleted` · `peerDeleted` 빼기는 걷었다 — 공용 층 0966faf9 의 Swift
    //   `ContentReportResponse.messageAttached` · `MessagePokeLogEntry` 세 칸(Bool?)이 같은 이름 · 꼴로 싣는다(Kotlin 찌르기 줄의 두 탈퇴 칸도 Boolean? 으로 맞췄다).

    private val dumper = GoldenDump(leaf = { v ->
        when (v) {
            is SwiftDate -> GoldenDump.date(v.timeIntervalSince1970)
            is SwiftURL -> JsonObject(mapOf("\$url" to JsonPrimitive(v.absoluteString)))
            is SwiftUUID -> JsonObject(mapOf("\$uuid" to JsonPrimitive(v.lowercased)))
            is TeamMemberStatus -> JsonObject((baseDumper.dump(v) as JsonObject) - teamMemberKotlinOnly)
            is TeamLeaderboardEntry -> JsonObject((baseDumper.dump(v) as JsonObject) - leaderboardKotlinOnly)
            // 〔판 10 · WP-20〕 ClientReleaseResponse 의 Kotlin 몫 칸 빼기는 걷었다 — 공용 층 07977584 의 Swift 가 같은 칸(판 10 계약 칸 포함)을 싣는다.
            else -> null
        }
    })

    /** Swift `WireResult` 와 같은 모양: {"ok": 덤프} · {"throws": …}. 글자 잎은 같은 자리표시로. */
    private fun resultOf(value: Any?): JsonElement = when (value) {
        null -> JsonObject(mapOf("ok" to JsonNull))
        Unit -> JsonObject(mapOf("ok" to JsonPrimitive("\$void")))
        // 〔판 14 · 그룹 게임 잠그기〕 로비 사람 줄 `game_blocked` 는 안드로이드가 먼저 읽는다 — Swift 골든에 칸이 생기면 걷는다(GoldenAndroidAhead).
        else -> JsonObject(mapOf("ok" to scrubLeaves(GoldenAndroidAhead.strip(dumper.dump(value)))))
    }

    private fun thrownOf(e: Throwable): JsonElement = JsonObject(
        mapOf(
            "throws" to when (e) {
                is SupabaseWorkServiceError -> dumpError(e)
                is SerializationException -> JsonPrimitive("\$decoding")
                is SwiftDecodingError -> JsonPrimitive("\$decoding")   // rules 의 관대한 디코드가 던지는 Swift DecodingError
                is com.yehsung.aingcheck.core.net.CrossyDuelLockNotAvailable ->
                    JsonObject(mapOf("\$dump" to JsonObject(emptyMap()), "\$type" to JsonPrimitive("CrossyDuelLockNotAvailable")))
                is CharacterSyncFetchError.NoProfileRow ->
                    JsonObject(mapOf("\$dump" to JsonPrimitive("noProfileRow"), "\$type" to JsonPrimitive("CharacterSyncFetchError")))
                else -> JsonObject(mapOf("\$type" to JsonPrimitive(e::class.qualifiedName ?: "?"), "\$message" to JsonPrimitive(e.message ?: "")))
            },
        ),
    )

    private fun scrubLeaves(e: JsonElement): JsonElement = when (e) {
        is JsonObject -> JsonObject(e.mapValues { scrubLeaves(it.value) })
        is JsonArray -> JsonArray(e.map { scrubLeaves(it) })
        is JsonPrimitive -> if (e.isString) JsonPrimitive(GoldenScrub.text(GoldenRecorder.scrub(e.content))) else e
        else -> e
    }

    private class Recorded(val requests: List<JsonObject>, val result: JsonElement)

    private fun record(
        script: List<Pair<Int, String>>,
        routes: List<GoldenRoute> = emptyList(),
        call: suspend (SupabaseWorkService) -> Any?,
    ): Recorded {
        clockNow = now
        val recorder = GoldenRecorder(script, routes)
        val client = HttpClient(recorder.engine) { SupabaseWorkService.clientConfig(this) }
        val service = SupabaseWorkService(
            projectURL = "https://golden.invalid", anonKey = ANON, client = client,
            clock = { clockNow }, text = RulesWireTextRules, newUUIDString = { "ABCDEF12-3456-4789-8ABC-DEF012345678" },
        )
        val result = runBlocking {
            try {
                resultOf(call(service))
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                thrownOf(e)
            }
        }
        client.close()
        return Recorded(recorder.requests.toList(), result)
    }

    private fun recordRequests(script: List<Pair<Int, String>>, call: suspend (SupabaseWorkService) -> Any?): List<JsonObject> =
        record(script, emptyList(), call).requests

    /** [record] 와 같은 서비스(같은 대본 · 시계 · 글자 규칙)로 부른 **날 반환값**(덤프하지 않는다 — 스토어 판정 함수에 그대로 넘기려고). */
    private fun <T> serviceValue(script: List<Pair<Int, String>>, call: suspend (SupabaseWorkService) -> T): T {
        clockNow = now
        val client = HttpClient(GoldenRecorder(script).engine) { SupabaseWorkService.clientConfig(this) }
        val service = SupabaseWorkService(
            projectURL = "https://golden.invalid", anonKey = ANON, client = client,
            clock = { clockNow }, text = RulesWireTextRules, newUUIDString = { "ABCDEF12-3456-4789-8ABC-DEF012345678" },
        )
        return try {
            runBlocking { call(service) }
        } finally {
            client.close()
        }
    }

    /**
     * 〔9물결 · 골든 3부 ②〕 탈퇴한 상대는 읽기만. Swift 는 이력 줄의 `peerDeleted`(위 결과 대조가 잠근 칸)를 스토어가 읽어(맥 `messagePeerReadOnlyBlock` —
     * 칸을 실은 가장 최근 줄) `MessageNoticeText.deletedPeerNotice` 를 띄운다. Kotlin 은 같은 응답 → 앱 서비스 함수 → 스토어 판정 함수 그대로
     * ([MessagesReachRules.deletedPeers] · [MessagesReachRules.latestCanSend] · [MessagesReachRules.canReach] · [MessagesReachRules.sendBlock])로 Swift 결과에서
     * `peerDeleted == true` 인 상대가 **정확히** 막히고(두 모드), 그 한 줄 · 이름 · 읽기만 글이 Swift 글자(text/message-rules `notices`)와 같은지 잰다.
     * 대조 상대(`peer_deleted:false` · 칸 없음 — 골든 입력은 `can_send` 가 true 이거나 칸이 없다)는 막히지 않는다(기준선이 다른 입력 — 두 무리 다 있어야 한다).
     */
    @Test
    fun deletedPeerIsReadOnlyThroughStoreRules() {
        val notices = Golden.load("text/message-rules").case("notices")
        assertEquals(notices.string("deletedPeerName"), MessagesReachText.deletedUser, "탈퇴한 상대 이름")
        assertEquals(notices.string("deletedPeerNotice"), MessagesSendBlock.deletedPeer.notice, "탈퇴한 상대 읽기만 한 줄")
        assertEquals(notices.string("readOnlyNotice"), MessagesSendBlock.notSameGroup.notice, "같은 그룹 아님 읽기만 한 줄")
        val golden = Golden.load("wire/requests")
        val calls: Map<String, suspend (SupabaseWorkService) -> Pair<List<MessageHistoryEntry>, List<MessagePokeLogEntry>>> = linkedMapOf(
            "fetchMessageHistory#peerDeleted" to { s -> s.fetchMessageHistory(t) to emptyList<MessagePokeLogEntry>() },
            "fetchMessageHistoryWithReads#peerDeleted" to { s -> s.fetchMessageHistoryWithReads(t, 24, 600) to emptyList<MessagePokeLogEntry>() },
            "fetchMessageHistoryWithPokes#peerDeleted" to { s -> s.fetchMessageHistoryWithPokes(t, 24, 500).let { it.messages to it.pokes } },
        )
        for ((id, call) in calls) {
            val c = golden.case(id)
            val ok = (c["result"] as JsonObject)["ok"]
            val swiftRows = when (ok) {
                is JsonArray -> ok
                is JsonObject -> JsonArray(ok.array("messages") + ok.array("pokes"))
                else -> fail("$id: Swift 결과가 목록이 아니다: $ok")
            }.map { it as JsonObject }
            val peers = swiftRows.map { it.string("peerUserID") }.toSet()
            val swiftDeleted = swiftRows.filter { it["peerDeleted"] == JsonPrimitive(true) }.map { it.string("peerUserID") }.toSet()
            assertTrue(swiftDeleted.isNotEmpty() && (peers - swiftDeleted).isNotEmpty(), "$id: 탈퇴 · 대조 상대가 둘 다 있어야 한다($swiftDeleted / $peers)")
            val (messages, pokes) = serviceValue(c.array("responses").map { (it as JsonObject).int("status") to it.string("body") }, call)
            val rows = reachRows(messages, pokes)
            val deleted = MessagesReachRules.deletedPeers(rows)
            assertEquals(swiftDeleted, deleted, "$id: 탈퇴한 상대 판정")
            val latest = MessagesReachRules.latestCanSend(rows)
            for (groupMode in listOf(true, false)) {
                for (peer in peers) {
                    val reachable = MessagesReachRules.canReach(groupMode, latest[peer], summaryCanSend = null, inDirectory = null)
                    val block = MessagesReachRules.sendBlock(suspended = false, peerDeleted = peer in deleted, reachable = reachable)
                    if (peer in swiftDeleted) {
                        assertEquals(MessagesSendBlock.deletedPeer, block, "$id · $peer · group=$groupMode: 탈퇴한 상대인데 읽기만이 아니다")
                        assertEquals(notices.string("deletedPeerNotice"), block?.notice, "$id · $peer: 읽기만 한 줄")
                    } else {
                        assertNull(block, "$id · $peer · group=$groupMode: 대조 상대가 막혔다")
                    }
                }
            }
        }
    }

    @Test
    fun everyGoldenRequestIsPortedAndMatches() {
        val golden = Golden.load("wire/requests")
        val problems = mutableListOf<String>()
        val missing = mutableListOf<String>()
        val retired = mutableListOf<String>()
        // 결과는 **모든** case 를 대조한다(빠지는 case 0). spec.resultOtherLanes 는 결과 타입이 rules·stores 에 있는 case 의 이름표다 —
        // 그 집합이 이 시험의 rules 합성(rulesComposed)과 정확히 같아야 한다(새 case 가 그 이름표로 오면 합성을 더할 때까지 빨강).
        val otherLaneResults = golden.spec.obj("resultOtherLanes").keys
        val skippedResults = mutableSetOf<String>()
        var comparedResults = 0
        var comparedOtherLane = 0
        for (c in golden.cases) {
            val id = c.string("id")
            val call = registry[id]
            if (call == null) {
                if (GoldenAndroidRetired.covers(id)) retired += id else missing += id
                continue
            }
            val script = c.array("responses").map { (it as JsonObject).int("status") to it.string("body") }
            val routes = c.array("routes").map {
                val o = it as JsonObject
                val q = o["query"] as? JsonArray
                GoldenRoute(o.string("path"), q?.let { p -> (p[0] as JsonPrimitive).content to (p[1] as JsonPrimitive).content }, o.int("status"), o.string("body"))
            }
            val recorded = record(script, routes, call)
            var got: List<JsonElement> = recorded.requests
            val unordered = (c["unordered"] as JsonPrimitive).booleanOrNull == true
            if (unordered) got = got.sortedWith { a, b -> GoldenCanonical.codePointOrder.compare(GoldenCanonical.text(a), GoldenCanonical.text(b)) }
            val want = c.array("requests")
            val wantText = GoldenCanonical.text(want)
            val gotText = GoldenCanonical.text(JsonArray(got))
            if (wantText != gotText) problems += golden.failure(id, "요청이 다르다\n  Swift : $wantText\n  Kotlin: $gotText")
            val wantResultElement = c["result"]
            if (wantResultElement == null) {
                skippedResults += id
            } else {
                comparedResults++
                if (id in otherLaneResults) comparedOtherLane++
                val wantResult = GoldenCanonical.text(wantResultElement)
                val gotResult = GoldenCanonical.text(withoutAheadOfSwiftKeys(recorded.result, wantResultElement))
                if (wantResult != gotResult) problems += golden.failure(id, "결과가 다르다\n  Swift : $wantResult\n  Kotlin: $gotResult")
            }
        }
        val extra = registry.keys - golden.cases.map { it.string("id") }.toSet()
        val excluded = golden.spec.obj("excluded")
        val wronglyPorted = registry.keys.map { it.substringBefore('(').substringBefore('#') }.filter { it in excluded.keys }
        println(
            "AINGCHECK-G5 cases=${golden.cases.size} ported=${golden.cases.size - missing.size} 미이식=${missing.size} 걷음=${retired.size} excluded=${excluded.size} " +
                "results=$comparedResults otherLaneCompared=$comparedOtherLane skipped=${skippedResults.size} text=RulesWireTextRules problems=${problems.size}",
        )
        assertEquals(otherLaneResults, rulesComposed.keys, "spec.resultOtherLanes 와 rules 합성 case 가 다르다")
        assertEquals(otherLaneResults.size, comparedOtherLane, "resultOtherLanes case 가 결과 대조에서 빠졌다")
        assertTrue(skippedResults.isEmpty(), "결과 칸이 없어 대조하지 못한 case: $skippedResults")
        assertEquals(golden.cases.size, comparedResults + missing.size + retired.size, "결과를 대조하지 않은 case 가 있다")
        // 〔판 14 · B18〕 걷은 이름이 골든에서 사라졌으면(맥이 같은 함수를 걷고 골든을 다시 뽑음) 목록을 걷을 때다 — 남겨 두면 다음에 걷는 이름을 가린다.
        val retiredStale = GoldenAndroidRetired.names - retired.map(GoldenAndroidRetired::base).toSet()
        assertTrue(retiredStale.isEmpty(), "골든에 없는 걷은 이름 — GoldenAndroidRetired 에서 빼라: $retiredStale")
        assertTrue(registry.keys.none(GoldenAndroidRetired::covers), "걷은 이름이 레지스트리에 다시 있다: ${registry.keys.filter(GoldenAndroidRetired::covers)}")
        assertTrue(comparedResults >= 214, "결과를 대조한 case 가 적다($comparedResults)")
        assertTrue(missing.isEmpty(), "미이식 ${missing.size}: $missing")
        assertTrue(extra.isEmpty(), "골든에 없는 Kotlin id(오타?): $extra")
        assertTrue(wronglyPorted.isEmpty(), "H·I·admin 태그 이름이 W1-d 레지스트리에 있다: $wronglyPorted")
        assertTrue(golden.cases.size >= 140, "G5 case 가 적다(${golden.cases.size})")
        if (problems.isNotEmpty()) fail("G5 불일치 ${problems.size}건(처음 12):\n" + problems.take(12).joinToString("\n\n"))
    }

    /**
     * 녹음기가 동시 요청을 하나도 잃지 않는다(팀 상태 4 GET 처럼 서비스가 요청을 병렬로 보낸다 — MockEngine 처리기는 IO 스레드에서 겹쳐 돈다).
     * 처리기 안 `synchronized(this)` 는 요청마다 새 scope 를 잠가 아무것도 막지 않았다(Windows CI 의 fetchTeamStatuses#devicesFail AIOOBE).
     */
    @Test
    fun recorderKeepsEveryConcurrentRequest() {
        val n = 512
        val recorder = GoldenRecorder(emptyList())
        val client = HttpClient(recorder.engine)
        try {
            runBlocking { (0 until n).map { i -> async(Dispatchers.IO) { client.get("https://golden.invalid/r?i=$i") } }.awaitAll() }
        } finally {
            client.close()
        }
        val seen = recorder.requests.map { ((it["query"] as JsonArray)[0] as JsonArray)[1].let { v -> (v as JsonPrimitive).content } }
        assertEquals(n, seen.size, "동시 요청 $n 개 중 ${seen.size} 개만 녹음했다")
        assertEquals((0 until n).map { it.toString() }.toSet(), seen.toSet(), "녹음한 요청이 겹치거나 빠졌다")
    }

    /** 경계(G §2-3 W1-d ⑥): 2^31 넘는 정수는 정밀도 그대로, 상점 번호 0 이면 키 생략, p_since_ms 는 null 이어도 싣는다. */
    @Test
    fun boundaryCases() {
        val big = recordRequests(emptyList()) { s -> s.submitMiniGameScore(t, "tetris", 3_000_000_000, "tok") }.single()
        assertEquals("3000000000", (big["body"] as JsonObject)["p_score"].toString())
        val legacy = recordRequests(emptyList()) { s -> s.fetchShopState(t, 0) }.single()
        assertEquals(JsonObject(emptyMap()), legacy["body"], "p_protocol 0 이면 키를 뺀다(옛 서명 `{}`)")
        val withProtocol = recordRequests(emptyList()) { s -> s.fetchShopState(t, 4) }.single()
        assertEquals("4", (withProtocol["body"] as JsonObject)["p_protocol"].toString())
        val todo = recordRequests(emptyList()) { s -> s.todoSync(t, TodoSyncRequest(emptyList(), null)) }.single()
        val body = todo["body"] as JsonObject
        assertTrue("p_since_ms" in body && body["p_since_ms"] is JsonNull, "p_since_ms 는 null 이어도 키가 있어야 한다: $body")
    }
}
