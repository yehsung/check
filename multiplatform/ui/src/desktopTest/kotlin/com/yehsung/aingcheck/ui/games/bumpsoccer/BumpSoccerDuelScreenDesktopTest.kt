@file:OptIn(com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPreviewOnly::class)

// 원본: 아이폰 GamesSoccerStage.swift(GamesSoccerMatchModel.duel · hidesScore) · GamesSoccerScreen.swift(로비 1:1 · 판돈 시트) @ ios-soccer-1206 — Android 시험
//
// 박치기 축구 1:1 화면:
//  ① 화면 모델(순수) — 준비 · 느린 연결 · 결과(점수 / 준비 안 함 = 점수 줄 없음 · 무효 머리) · 모르는 점수 '—' · 사람 줄 기기 글자 · 판돈 아래 줄.
//  ② 결과 카드 그림 — 점수 줄을 숨기는 끝은 그 자리가 남색 바탕 그대로(빈칸 '0 : 0' 도 없다). 기준선: 같은 카드의 보통 끝은 숫자가 보인다.
//  ③ 로비 — 문이 열렸으면 1:1 칸(받은 신청 · 신청할 사람 · 내 전적 · 순위), 닫혔으면 '곧 열려요' 한 줄(입구 없음). 판돈이 여럿이면 [신청] → 판돈 덮개.
//  ④ 두 모드 — 로비 · 판돈 덮개 · 준비 · 느린 연결 · 판 · 결과 · 준비 안 함 결과의 의미 나무(꼬리표 · 글 · 자리)가 같다 · 렌더 PNG(사람이 본다).
package com.yehsung.aingcheck.ui.games.bumpsoccer

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerBackdrop
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerOutcome
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerSeat
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerDuelMatch
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerDuelPhoneText
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerDuelStore
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerDuelText
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerEndReason
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPose
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPracticeModel
import com.yehsung.aingcheck.core.stores.bumpsoccer.stagePreview
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelInviteRow
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelLobbyMe
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelLobbyResponse
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelPeerRow
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelRankingResponse
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelRankingRow
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelSlowLink
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelStatus
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelUserRow
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.components.PixelImage
import com.yehsung.aingcheck.ui.components.SnapshotCompare
import com.yehsung.aingcheck.ui.games.minigame.canvasFont
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import java.io.File
import kotlin.math.roundToInt
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class BumpSoccerDuelScreenDesktopTest {
    private companion object {
        const val W = 390
        const val H = 844
        const val NOW_MS = 1_789_621_500_000.0
        const val PEER = "bbbbbbbb-0000-4000-8000-000000000002"
        const val MATCH = "dddddddd-0000-4000-8000-0000000000d7"
    }

    /** 12-08: lobbyRooms = 1:1 대기방 절에 축구 방 · restartWait = 판 도중 다시 켜져 lost_state 기권 답을 기다리는 판(세 기기 글 ①). */
    /** 〔판 14 · 축구 합침〕 lobbyBlocked = 그룹이 축구를 막은 사람이 로비에(흐림 · 맨 뒤 · '이 게임 못 함') · lobbyRefused = 〔GGL v2〕 받은 신청을 수락했는데 서버가 같은 그룹 사람끼리라 거절(그 카드만 까닭 + [거절]) —
     *  1:1 문 · 연습 · 대기방 · 사람 목록은 그대로(내 그룹 막힘만으로는 잠그지 않는다). */
    private val REFUSAL = "구름 그룹 사람끼리는 할 수 없는 게임이에요"
    private val REFUSED_INVITE = "eeeeeeee-0000-4000-8000-000000000071"

    enum class Shot { lobby, lobbyClosed, stakeCover, waiting, slow, playing, result, noShow, lobbyRooms, restartWait, lobbyBlocked, lobbyRefused }

    /** 축구 방 둘(판돈 없음 · 3)이 열린 1:1 대기방 스토어(목록을 그리기 전에 받아 둔다 — 굳은 렌더). */
    private fun soccerRooms(): com.yehsung.aingcheck.core.stores.rooms.DuelRoomStore {
        val list = """{"status":"ok","stakes":[0,3,5,10],"door_open":true,"rooms":[""" +
            """{"id":"room-s1","game":"bump_soccer","stake":0,"status":"open","created_ms":${(NOW_MS - 120_000).toLong()},""" +
            """"host":{"user_id":"00000000-0000-4000-8000-0000000000b1","display_name":"달토끼"}},""" +
            """{"id":"room-s2","game":"bump_soccer","stake":3,"status":"open","created_ms":${(NOW_MS - 12_000).toLong()},""" +
            """"host":{"user_id":"00000000-0000-4000-8000-0000000000b2","display_name":"민수"}}]}"""
        val response = com.yehsung.aingcheck.core.wire.json.SwiftJson.decode(com.yehsung.aingcheck.core.wire.rooms.DuelRoomsResponse.serializer(), list)
        val store = com.yehsung.aingcheck.core.stores.rooms.DuelRoomStore(
            CoroutineScope(kotlinx.coroutines.SupervisorJob() + Dispatchers.Unconfined),
            object : com.yehsung.aingcheck.core.stores.rooms.DuelRoomServing {
                override suspend fun call(call: com.yehsung.aingcheck.core.wire.rooms.DuelRoomCall) = response
            },
            clockMs = { NOW_MS },
        )
        store.sleep = { kotlinx.coroutines.awaitCancellation() }
        store.rubyBalanceSource = { 10 }
        kotlinx.coroutines.runBlocking { store.refresh(com.yehsung.aingcheck.core.wire.rooms.DuelRoomGame.bumpSoccer) }
        return store
    }

    private fun store(): BumpSoccerDuelStore =
        BumpSoccerDuelStore(null, CoroutineScope(Dispatchers.Unconfined), clock = { SwiftDate(NOW_MS / 1000) })

    private fun lobby(blockedPerson: Boolean = false): BumpSoccerDuelLobbyResponse = BumpSoccerDuelLobbyResponse(
        status = BumpSoccerDuelStatus.ok, serverNowMs = NOW_MS, stakes = listOf(0, 3, 5, 10),
        me = BumpSoccerDuelLobbyMe(
            rubyBalance = 10, wins = 3, losses = 1, draws = 0,
            incoming = listOf(BumpSoccerDuelInviteRow("eeeeeeee-0000-4000-8000-000000000071", from = BumpSoccerDuelPeerRow(PEER, "구름빵", platform = "ios"), stake = 3, expiresAtMs = NOW_MS + 42_000)),
        ),
        users = (if (blockedPerson) listOf(BumpSoccerDuelUserRow("u4", "막힌사람", capable = true, gameBlocked = true, platform = "ios")) else emptyList()) + listOf(
            BumpSoccerDuelUserRow("u1", "받는사람", isWorking = true, capable = true, platform = "mac"),
            BumpSoccerDuelUserRow("u2", "콩이", capable = true, inMatch = true, platform = "android"),
            BumpSoccerDuelUserRow("u3", "옛날폰", capable = false),
        ),
    )

    private fun ranking() = BumpSoccerDuelRankingResponse(
        status = BumpSoccerDuelStatus.ok, serverNowMs = NOW_MS,
        rows = listOf(
            BumpSoccerDuelRankingRow(rank = 1, id = "u1", displayName = "받는사람", wins = 5, losses = 1, draws = 0, points = 15),
            BumpSoccerDuelRankingRow(rank = 2, id = "me", displayName = "나", wins = 3, losses = 1, draws = 0, points = 9),
        ),
    )

    private fun baseMatch() = BumpSoccerDuelMatch(
        id = MATCH, stake = 0, opponentID = PEER, opponentName = "받는사람", opponentPlatform = "mac", seed = 7, seat = BumpSoccerSeat.left,
    )

    /** 한 장면의 스토어(문 열림 · 로비 · 순위) + 판(있으면). */
    private fun facts(shot: Shot): BumpSoccerDuelFacts {
        val s = store()
        val match = when (shot) {
            Shot.lobby, Shot.lobbyClosed, Shot.stakeCover, Shot.lobbyRooms, Shot.lobbyBlocked, Shot.lobbyRefused -> null
            // 시작 20초 뒤 · 세션 없음 · 끝 보고 없음 — 다시 켠 앱이 lost_state 기권을 냈다(답 기다림).
            Shot.restartWait -> baseMatch().copy(meReady = true, opponentReady = true, startAtServerMs = NOW_MS - 20_000)
            Shot.waiting -> baseMatch().copy(meReady = true)
            Shot.slow -> baseMatch().copy(meReady = true, slowLink = BumpSoccerDuelSlowLink(rttMs = 666, deadlineMs = NOW_MS + 15_000))
            Shot.playing -> baseMatch().copy(stake = 5, meReady = true, opponentReady = true, startAtServerMs = NOW_MS - 20_000)
            Shot.result -> baseMatch().copy(stake = 5, isFinished = true, outcome = BumpSoccerOutcome.win, endReason = BumpSoccerEndReason.goals,
                goalsL = 3, goalsR = 1, rubyDelta = 5, meReady = true, opponentReady = true, startAtServerMs = NOW_MS - 60_000)
            Shot.noShow -> baseMatch().copy(isFinished = true, outcome = BumpSoccerOutcome.win, endReason = BumpSoccerEndReason.noShow,
                meReady = true, opponentReady = false)
        }
        s.stagePreview(match = match, lobby = lobby(blockedPerson = shot == Shot.lobbyBlocked), ranking = ranking(), doorOpen = shot != Shot.lobbyClosed, resignedLostState = shot == Shot.restartWait,
            acceptRefused = if (shot == Shot.lobbyRefused) setOf(REFUSED_INVITE) else emptySet())
        if (shot == Shot.lobbyRefused) s.gameBlockHook = object : com.yehsung.aingcheck.core.stores.games.GameBlockHook {
            override fun reason(key: String): String? = REFUSAL
            override fun serverRefused() {}
        }
        val f = BumpSoccerDuelFacts(
            s, rubyBalance = { 10L }, duelRooms = if (shot == Shot.lobbyRooms || shot == Shot.lobbyRefused) soccerRooms() else null,
        )
        if (shot == Shot.stakeCover) f.stakeTarget = lobby().users!!.first()
        return f
    }

    /** 판 중 한 장(세션 없이 손으로 — 2:1 · 0:42 · 밤 판 · 단추 켬 · 판돈 아래 줄). */
    private fun playingView() = BumpSoccerDuelView(
        left = BumpSoccerDuelView.Person(BumpSoccerDuelPhoneText.nameWithDevice(BumpSoccerDuelText.me, "android"), isMe = true),
        right = BumpSoccerDuelView.Person(BumpSoccerDuelPhoneText.nameWithDevice("받는사람", "mac"), isMe = false),
        scene = BumpSoccerScene(
            BumpSoccerBackdrop.night, BumpSoccerPose(150.0, 96.0, 112.0, 30.0, 196.0, 18.0), myGoals = 2, theirGoals = 1, clockText = "0:42",
            chipText = "1:1", tick = 3_000, introTicks = 60,
        ),
        controls = BumpSoccerDuelView.Controls.Buttons(true),
        footer = BumpSoccerDuelPhoneText.stakeFooter(5),
        cover = BumpSoccerDuelView.Cover.None,
    )

    @Composable
    private fun Screen(shot: Shot, f: BumpSoccerDuelFacts, dark: Boolean) {
        AingTheme(dark = dark) {
            Box(Modifier.size(W.dp, H.dp)) {
                val art = remember { BumpSoccerArt() }
                if (shot == Shot.playing) {
                    BumpSoccerDuelMatchBody(playingView(), f, BumpSoccerSprites.vector, BumpSoccerPlayers.vector, live = true, onBack = {})
                } else {
                    val model = remember { BumpSoccerPracticeModel(null) { 11u } }
                    BumpSoccerScreen(model, art, null, onBack = {}, frameLoop = false, duel = f)
                }
            }
        }
    }

    // MARK: ① 화면 모델

    /**
     * 12-08 세 기기 글 ①: 다시 켠 앱이 lost_state 기권 답을 기다리는 판 — 가운데 카드는 '곧 시작해요'가 아니라 '결과 확인 중…' + '판이 끝났어요 ·
     * 결과가 곧 나와요', 점수판 · 시계는 '—'. 같은 판에서 기권 표시만 뺀 기준선은 '곧 시작해요'(다른 입력 · 다른 답).
     */
    @Test
    fun restartedAppWaitingForResignAnswerSaysResultChecking() {
        val f = facts(Shot.restartWait)
        val view = assertNotNull(BumpSoccerDuelView.of(f.store, 0.0))
        assertEquals(BumpSoccerDuelView.Cover.Waiting(BumpSoccerDuelText.resultChecking, BumpSoccerDuelText.resultSoon), view.cover)
        assertTrue(view.scene.scoreUnknown, "기권 답을 기다리는 동안 점수판 · 시계가 '—' 가 아니다")
        // 〔12-08 세 기기 같은 규칙〕 '판이 끝났어요 · 결과가 곧 나와요'인데 [기권]이 켜져 있으면 글과 어긋난다 — 답을 기다리는 동안은 끈다.
        assertFalse(f.store.canResign, "기권 답을 기다리는 동안 [기권]이 켜져 있다")
        val baseline = f.store
        baseline.stagePreview(resignedLostState = false)
        assertTrue(baseline.canResign, "기준선: 시작된 판(기권 안 냄)은 [기권]이 켜진다")
        val before = assertNotNull(BumpSoccerDuelView.of(baseline, 0.0))
        assertEquals(BumpSoccerDuelView.Cover.Waiting(BumpSoccerDuelText.getReady, BumpSoccerDuelText.matchStarted("받는사람")), before.cover)
    }

    /** stagePreview 는 시험 전용(오류 수준 opt-in) — main 소스가 부르거나 동의를 열지 않는다(정의 파일 하나만). */
    @Test
    fun stagePreviewStaysOutOfAppCode() {
        val mp = File(requireNotNull(System.getProperty("aingcheck.mpRoot")))
        val offenders = mp.walkTopDown()
            .onEnter { it.name != "build" && it.name != ".gradle" }
            .filter { it.isFile && it.extension == "kt" && it.path.contains("/src/") && it.path.substringAfter("/src/").substringBefore("/").let { set -> set == "main" || set.endsWith("Main") } }
            .filter { f -> f.readText().let { it.contains("stagePreview") || it.contains("BumpSoccerPreviewOnly") } }
            .map { it.relativeTo(mp).path }
            .toList()
        assertEquals(
            listOf(
                "core/stores/src/commonMain/kotlin/com/yehsung/aingcheck/core/stores/bumpsoccer/BumpSoccerDuelPreview.kt",
                // 〔12-18〕 탱크 1:1 도 같은 꼴의 시험 전용 장면 세우기(TankDuelPreviewOnly 동의)를 한 곳에 둔다.
                "core/stores/src/commonMain/kotlin/com/yehsung/aingcheck/core/stores/tankduel/TankDuelPreview.kt",
            ),
            offenders.sorted(),
        )
    }

    @Test
    fun viewModelCoversEachStage() {
        val now = 0.0
        val waiting = assertNotNull(BumpSoccerDuelView.of(facts(Shot.waiting).store, now))
        assertEquals(BumpSoccerDuelView.Cover.Waiting(BumpSoccerDuelText.waitingReady, BumpSoccerDuelText.matchStarted("받는사람")), waiting.cover)
        assertEquals(BumpSoccerDuelView.Controls.Buttons(false), waiting.controls, "준비 중에는 단추가 흐리다")
        assertEquals("나 · 안드로이드", waiting.left.name)
        assertEquals("받는사람 · 맥", waiting.right.name)
        assertNull(waiting.footer, "판돈 0 판은 아래 줄을 숨긴다")

        val slowFacts = facts(Shot.slow)
        val slow = assertNotNull(BumpSoccerDuelView.of(slowFacts.store, now))
        assertEquals(BumpSoccerDuelView.Cover.Slow("왕복 666ms", BumpSoccerDuelText.slowOpponentPicking, null, 15), slow.cover)
        assertEquals(BumpSoccerDuelPhoneText.slow, slow.left.trouble)
        slowFacts.store.stagePreview(slowAnswer = true)
        val answered = assertIs<BumpSoccerDuelView.Cover.Slow>(BumpSoccerDuelView.of(slowFacts.store, now)!!.cover)
        assertEquals(BumpSoccerDuelText.slowMineContinued, answered.answered, "[계속] 뒤에는 두 단추 대신 기다림 줄")

        val result = assertNotNull(BumpSoccerDuelView.of(facts(Shot.result).store, now))
        val card = assertNotNull(result.scene.result)
        assertFalse(card.hidesScore)
        assertEquals(3L to 1L, card.mine to card.theirs)
        assertEquals(BumpSoccerDuelText.opponentShort, card.theirsCaption)
        assertEquals(BumpSoccerDuelView.Controls.Result("같은 판돈으로 다시 신청", BumpSoccerDuelText.backToLobby, false, true), result.controls)
        assertEquals("판돈 5 · 이기면 +5", result.footer)
        assertEquals(BumpSoccerDuelView.Cover.None, result.cover)

        val noShow = assertNotNull(BumpSoccerDuelView.of(facts(Shot.noShow).store, now))
        assertTrue(assertNotNull(noShow.scene.result).hidesScore, "준비 안 함 결과는 점수 줄이 없다(0:0 은 둔 적 없는 판의 점수)")
        assertEquals(BumpSoccerDuelText.rematch, (noShow.controls as BumpSoccerDuelView.Controls.Result).primary)
        assertTrue(BumpSoccerDuelView.hidesScore(BumpSoccerEndReason.slowLink))
        assertFalse(BumpSoccerDuelView.hidesScore(BumpSoccerEndReason.resign))

        val voidFacts = facts(Shot.result)
        voidFacts.store.stagePreview(match = voidFacts.store.match!!.copy(endReason = BumpSoccerEndReason.voidDesync, outcome = BumpSoccerOutcome.draw, rubyDelta = 0))
        assertEquals(BumpSoccerDuelText.voidHeadline, BumpSoccerDuelView.of(voidFacts.store, now)!!.scene.result!!.headline)

        // 모르는 점수(내 최종 보고 뒤 다시 켠 앱): 점수판 · 시계 '—' · 덮개는 '결과 확인 중…'.
        val unknown = facts(Shot.playing)
        unknown.store.stagePreview(match = unknown.store.match!!.copy(meFinalSent = true))
        val u = BumpSoccerDuelView.of(unknown.store, now)!!
        assertTrue(u.scene.scoreUnknown)
        assertEquals(BumpSoccerDuelText.unknownScore, u.scene.clockText)
        assertEquals(BumpSoccerDuelText.resultChecking, (u.cover as BumpSoccerDuelView.Cover.Waiting).line)
    }

    // MARK: ② 결과 카드 그림

    @Test
    fun hiddenScoreLeavesNoScoreRowAndNoGap() {
        fun card(hides: Boolean) = paint(
            BumpSoccerScene(
                BumpSoccerBackdrop.dusk, BumpSoccerView.kickoff,
                result = BumpSoccerScene.Result(BumpSoccerOutcome.win, 0, 0, "상대가 준비하지 않았어요", "판돈 없는 판이에요",
                    theirsCaption = BumpSoccerDuelText.opponentShort, hidesScore = hides),
            ),
        )
        val shown = card(false)
        val hidden = card(true)
        // ① 점수 줄: 상대 숫자는 상대 색(카드 안쪽에서 그 색은 숫자뿐). 두 카드가 겹치는 띠(y 106~218)에서 센다.
        val ink = BumpSoccerInk.opponent
        val shownInk = shown.inkCount(ink, 27, 106, 265, 218)
        assertTrue(shownInk >= 40, "기준선: 보통 결과 카드는 상대 점수 숫자가 보인다(상대 색 $shownInk 점)")
        assertEquals(0, hidden.inkCount(ink, 27, 106, 265, 218), "점수 줄을 숨기는 끝인데 점수 숫자가 그려졌다('0 : 0' 빈칸)")
        // ② 빈칸 없음: 카드가 줄어든다 — 보통 카드의 아래 안쪽(250, 240)은 남색 안쪽, 줄인 카드는 거기가 카드 밖(어둑한 판).
        val navy = BumpSoccerInk.navy
        assertTrue(shown.near(250f, 240f, navy), "기준선: 보통 카드 아래 안쪽은 남색 ${shown.at(250f, 240f)}")
        assertFalse(hidden.near(250f, 240f, navy), "점수 줄을 숨겼는데 카드 키가 그대로다(빈칸이 남았다) ${hidden.at(250f, 240f)}")
        DesktopSnapshots.writePng(hidden, File(DesktopSnapshots.outDir(), "bump-soccer-duel-card-noshow.png"))
    }

    // MARK: ③ 로비

    /** 12-08: 1:1 대기방 절이 축구 방 줄과 함께 선다 — 받은 신청 아래 · 신청할 사람 위(아이폰 자리). 방 스토어가 없으면 절도 없다(기준선). */
    @Test
    fun lobbyShowsSoccerRoomsBetweenInvitesAndPeople() = runDesktopComposeUiTest {
        mainClock.autoAdvance = false
        var shot by mutableStateOf(Shot.lobby)
        val plain = facts(Shot.lobby)
        val rooms = facts(Shot.lobbyRooms)
        setContent { Screen(shot, if (shot == Shot.lobbyRooms) rooms else plain, dark = false) }
        mainClock.advanceTimeByFrame()
        assertFalse(com.yehsung.aingcheck.ui.games.rooms.DuelRoomsTags.SECTION in onAllTags(), "방 스토어 없이 대기방 절이 섰다")
        shot = Shot.lobbyRooms
        mainClock.advanceTimeByFrame()
        mainClock.advanceTimeByFrame()
        val section = onNodeWithTag(com.yehsung.aingcheck.ui.games.rooms.DuelRoomsTags.SECTION).fetchSemanticsNode().boundsInRoot
        val people = onNodeWithTag(BumpSoccerDuelTags.PEOPLE).fetchSemanticsNode().boundsInRoot
        assertTrue(section.bottom <= people.top, "대기방 절이 신청할 사람 아래에 섰다: $section / $people")
        assertTrue(texts().any { it.contains("달토끼") }, "축구 방 줄(달토끼)이 안 보인다")
    }

    @Test
    fun lobbyShowsDuelOnlyWhenTheDoorIsOpenAndStakeCoverOpensOnChallenge() = runDesktopComposeUiTest {
        mainClock.autoAdvance = false
        var shot by mutableStateOf(Shot.lobbyClosed)
        val open = facts(Shot.lobby)
        val closed = facts(Shot.lobbyClosed)
        setContent { Screen(shot, if (shot == Shot.lobbyClosed) closed else open, dark = false) }
        mainClock.advanceTimeByFrame()
        onNodeWithTag(BumpSoccerDuelTags.SOON).assertExistsCompat()
        assertTrue(onAllTags().none { it == BumpSoccerDuelTags.DUEL_SECTION }, "문이 닫혔는데 1:1 칸이 섰다")
        shot = Shot.lobby
        mainClock.advanceTimeByFrame()
        val tags = onAllTags()
        assertTrue(BumpSoccerDuelTags.DUEL_SECTION in tags && BumpSoccerDuelTags.RANKING in tags, "문이 열렸는데 1:1 칸이 없다: $tags")
        assertFalse(BumpSoccerDuelTags.SOON in tags)
        assertTrue(texts().any { it == "판돈 3루비 · 42초" }, "받은 신청 줄(판돈 · 남은 초)")
        // 판돈이 넷 → [신청] 은 판돈 덮개를 연다(바로 신청하지 않는다).
        onNodeWithTag(BumpSoccerDuelTags.challenge("u1")).performClick()
        mainClock.advanceTimeByFrame()
        assertEquals("u1", open.stakeTarget?.id)
        assertTrue(BumpSoccerDuelTags.STAKE_COVER in onAllTags())
        // 대결 중인 사람 · 옛 앱은 [신청] 이 꺼져 있다.
        assertTrue(disabled(BumpSoccerDuelTags.challenge("u2")) && disabled(BumpSoccerDuelTags.challenge("u3")))
    }

    // MARK: ④ 두 모드 · 렌더

    @Test
    fun bothModesShareOneLayoutAndRender() {
        val layouts = mutableMapOf<Pair<Shot, Boolean>, List<String>>()
        runDesktopComposeUiTest {
            mainClock.autoAdvance = false
            var shot by mutableStateOf(Shot.lobby)
            var dark by mutableStateOf(false)
            val all = Shot.entries.associateWith { facts(it) }
            setContent { Screen(shot, all.getValue(shot), dark) }
            for (s in Shot.entries) for (d in listOf(false, true)) {
                shot = s
                dark = d
                mainClock.advanceTimeByFrame()
                mainClock.advanceTimeByFrame()
                layouts[s to d] = layout()
            }
        }
        for (s in Shot.entries) assertEquals(layouts.getValue(s to false), layouts.getValue(s to true), "$s: 두 모드의 구성(꼬리표 · 글 · 자리)이 다르다")
        val out = DesktopSnapshots.outDir()
        for (s in Shot.entries) {
            val lightFacts = facts(s)
            val darkFacts = facts(s)
            val light = DesktopSnapshots.render(W, H) { Screen(s, lightFacts, false) }
            val dark = DesktopSnapshots.render(W, H) { Screen(s, darkFacts, true) }
            DesktopSnapshots.writePng(light, File(out, "bump-soccer-duel-$s-light.png"))
            DesktopSnapshots.writePng(dark, File(out, "bump-soccer-duel-$s-dark.png"))
            assertTrue(light.distinctColors() >= 64, "$s 밝음: 색이 ${light.distinctColors()}개 — 그려지지 않았다")
            assertFalse(SnapshotCompare.diff(light, dark).identical, "$s: 두 모드가 같은 픽셀 — 모드가 안 먹었다")
        }
    }

    // MARK: 도우미

    private object BumpSoccerView {
        val kickoff = BumpSoccerDuelView.kickoffPose
    }

    private fun paint(scene: BumpSoccerScene): PixelImage = DesktopSnapshots.render(292, 302) {
        val measurer = rememberTextMeasurer()
        val font = canvasFont()
        AingTheme(dark = false) {
            Canvas(Modifier.fillMaxSize()) {
                with(BumpSoccerPainter) { paintSoccer(scene, BumpSoccerSprites.vector, BumpSoccerPlayers.vector, BumpSoccerPainter.Pen(measurer, font)) }
            }
        }
    }

    private fun PixelImage.at(x: Float, y: Float): Triple<Int, Int, Int> {
        val c = argb[(y * 2).toInt() * width + (x * 2).toInt()]
        return Triple((c shr 16) and 0xFF, (c shr 8) and 0xFF, c and 0xFF)
    }

    private fun PixelImage.near(x: Float, y: Float, color: androidx.compose.ui.graphics.Color): Boolean {
        val (r, g, b) = at(x, y)
        return kotlin.math.abs(r - (color.red * 255).roundToInt()) <= 12 && kotlin.math.abs(g - (color.green * 255).roundToInt()) <= 12 &&
            kotlin.math.abs(b - (color.blue * 255).roundToInt()) <= 12
    }

    /** 논리 판 네모 안에서 [color] 에 가까운(각 채널 ±24) 점 수(밀도 2). */
    private fun PixelImage.inkCount(color: androidx.compose.ui.graphics.Color, x0: Int, y0: Int, x1: Int, y1: Int): Int {
        val cr = (color.red * 255).roundToInt()
        val cg = (color.green * 255).roundToInt()
        val cb = (color.blue * 255).roundToInt()
        var n = 0
        for (y in y0 * 2 until y1 * 2) for (x in x0 * 2 until x1 * 2) {
            val c = argb[y * width + x]
            if (kotlin.math.abs(((c shr 16) and 0xFF) - cr) <= 24 && kotlin.math.abs(((c shr 8) and 0xFF) - cg) <= 24 &&
                kotlin.math.abs((c and 0xFF) - cb) <= 24) n += 1
        }
        return n
    }

    /** 논리 판 네모 안 서로 다른 색 수(DesktopSnapshots 밀도 2). */
    private fun PixelImage.colorsIn(x0: Int, y0: Int, x1: Int, y1: Int): Int {
        val seen = HashSet<Int>()
        for (y in y0 * 2 until y1 * 2) for (x in x0 * 2 until x1 * 2) seen += argb[y * width + x]
        return seen.size
    }

    private fun androidx.compose.ui.test.SemanticsNodeInteraction.assertExistsCompat() {
        fetchSemanticsNode()
    }

    private fun DesktopComposeUiTest.disabled(tag: String): Boolean =
        onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode().config.contains(SemanticsProperties.Disabled)

    private fun DesktopComposeUiTest.onAllTags(): List<String> {
        val out = mutableListOf<String>()
        fun walk(n: SemanticsNode) {
            n.config.getOrNull(SemanticsProperties.TestTag)?.let { out += it }
            for (child in n.children) walk(child)
        }
        walk(onRoot(useUnmergedTree = true).fetchSemanticsNode())
        return out
    }

    private fun DesktopComposeUiTest.texts(): List<String> {
        val out = mutableListOf<String>()
        fun walk(n: SemanticsNode) {
            n.config.getOrNull(SemanticsProperties.Text)?.forEach { out += it.text }
            for (child in n.children) walk(child)
        }
        walk(onRoot(useUnmergedTree = true).fetchSemanticsNode())
        return out
    }

    /** 의미 나무 한 줄씩: 깊이 · 꼬리표 · 글 · 설명 · 꺼짐 · 자리(px). 색은 넣지 않는다(두 모드가 달라도 되는 것). */
    private fun DesktopComposeUiTest.layout(): List<String> {
        val out = mutableListOf<String>()
        fun walk(n: SemanticsNode, depth: Int) {
            val c = n.config
            val text = c.getOrNull(SemanticsProperties.Text)?.joinToString("|") { it.text }
            val desc = c.getOrNull(SemanticsProperties.ContentDescription)?.joinToString("|")
            val tag = c.getOrNull(SemanticsProperties.TestTag)
            val off = c.contains(SemanticsProperties.Disabled)
            val b = n.boundsInRoot
            out += "$depth ${tag ?: "-"} t=${text ?: "-"} d=${desc ?: "-"} off=$off " +
                "[${b.left.roundToInt()},${b.top.roundToInt()},${b.right.roundToInt()},${b.bottom.roundToInt()}]"
            for (child in n.children) walk(child, depth + 1)
        }
        walk(onRoot(useUnmergedTree = true).fetchSemanticsNode(), 0)
        return out
    }
}
