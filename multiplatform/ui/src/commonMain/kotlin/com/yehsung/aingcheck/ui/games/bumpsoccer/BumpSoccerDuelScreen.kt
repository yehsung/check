// 원본: 아이폰 Sources/CheckMobileKit/Games/GamesSoccerScreen.swift(로비 1:1 · 받은 신청 · 판돈 시트 · 판 화면 · 기권 시트 · 순위) ·
//       GamesSoccerStage.swift(GamesSoccerMatchModel.duel · GamesSoccerCoverView) @ ios-soccer-1206 · 렌더 .claude/minigames-1206/soccer/render-ios — Android
//
// 아잉 박치기 축구 **1:1 화면**(안드로이드). 연습 화면(BumpSoccerScreen)과 같은 입구 · 같은 판 그리기(BumpSoccerPainter)를 쓴다.
//   로비(문이 열렸을 때만): 알림 줄 · 받은 신청(수락 · 거절 — 남은 초) · 보낸 신청(취소) · 신청할 사람([신청] → 판돈 덮개) · 연습 · 내 전적 · 순위.
//   판: 머리 [‹ 게임 · 제목 · 기권] · 사람 줄(기기 · 연결 문제) · 캔버스(해질녘 · 밤 — 판 씨앗) + 덮개(준비 · 느린 연결 · 가림막 · 결과 확인) ·
//       단추 넷 또는 결과 두 단추([다시 신청] · [로비로]) · 아래 줄(판돈).
// 화면 모델([BumpSoccerDuelView])은 순수 값이다 — 시험이 스토어 상태 하나로 덮개 · 단추 · 결과 카드를 잰다. 어두운 · 밝은 모드는 색 · 질감만 다르다.
package com.yehsung.aingcheck.ui.games.bumpsoccer

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import com.yehsung.aingcheck.ui.games.gameBlockedDim
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWaitLevel
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerBackdrop
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerOutcome
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerPhase
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerButton
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerDuelPhoneText
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerDuelPicture
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerDuelScreen as DuelStage
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerDuelStore
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerDuelText
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerEndReason
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerNoticeText
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPhoneText
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPose
import com.yehsung.aingcheck.core.stores.bumpsoccer.curtainIsMine
import com.yehsung.aingcheck.core.stores.bumpsoccer.curtainSeconds
import com.yehsung.aingcheck.core.stores.bumpsoccer.picture
import com.yehsung.aingcheck.core.stores.bumpsoccer.pressJump
import com.yehsung.aingcheck.core.stores.bumpsoccer.pressKick
import com.yehsung.aingcheck.core.stores.bumpsoccer.pump
import com.yehsung.aingcheck.core.stores.bumpsoccer.screen
import com.yehsung.aingcheck.core.stores.bumpsoccer.setHeld
import com.yehsung.aingcheck.core.stores.bumpsoccer.takesKeys
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelInviteRow
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelUserRow
import com.yehsung.aingcheck.ui.components.RubyIcon
import com.yehsung.aingcheck.ui.components.rememberRubyArt
import com.yehsung.aingcheck.ui.games.bumpsoccer.BumpSoccerPainter.paintSoccer
import com.yehsung.aingcheck.ui.games.minigame.canvasFont
import com.yehsung.aingcheck.ui.games.minigame.kit.GamesHeaderBar
import com.yehsung.aingcheck.ui.games.minigame.kit.GroupRow
import com.yehsung.aingcheck.ui.games.minigame.kit.InlineNotice
import com.yehsung.aingcheck.ui.games.minigame.kit.InsetGroup
import com.yehsung.aingcheck.ui.games.minigame.kit.LoadFailureRow
import com.yehsung.aingcheck.ui.games.minigame.kit.NoticeKind
import com.yehsung.aingcheck.ui.games.minigame.kit.PersonAvatar
import com.yehsung.aingcheck.ui.games.minigame.kit.PillButton
import com.yehsung.aingcheck.ui.games.minigame.kit.PillKind
import com.yehsung.aingcheck.ui.games.minigame.kit.PillSize
import com.yehsung.aingcheck.ui.games.minigame.kit.SectionHeader
import com.yehsung.aingcheck.ui.games.minigame.kit.rowSubtitleStyle
import com.yehsung.aingcheck.ui.games.minigame.kit.rowTitleStyle
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.ceil

/** 시험 · 도구가 찾는 1:1 꼬리표. */
object BumpSoccerDuelTags {
    const val DUEL_SECTION = "bumpSoccer.duel"
    const val SOON = "bumpSoccer.duel.soon"
    const val PEOPLE = "bumpSoccer.duel.people"
    /** 〔판 14〕 그룹이 축구를 막았을 때 1:1 몫 맨 위 자물쇠 줄. */
    const val LOCKED = "bumpSoccer.duel.locked"
    /** 〔판 14〕 받은 신청 카드의 막힘 줄(자물쇠 + 까닭). */
    fun inviteBlocked(matchID: String): String = "bumpSoccer.duel.inviteBlocked.$matchID"
    const val RECORD = "bumpSoccer.duel.record"
    const val RANKING = "bumpSoccer.duel.ranking"
    const val CANCEL_OUTGOING = "bumpSoccer.duel.cancelOutgoing"
    const val STAKE_COVER = "bumpSoccer.duel.stakeCover"
    const val STAKE_SEND = "bumpSoccer.duel.stakeSend"
    const val STAKE_CLOSE = "bumpSoccer.duel.stakeClose"
    const val MATCH = "bumpSoccer.duel.match"
    const val CANVAS = "bumpSoccer.duel.canvas"
    const val COVER_WAITING = "bumpSoccer.duel.cover.waiting"
    const val COVER_SLOW = "bumpSoccer.duel.cover.slow"
    const val COVER_CURTAIN = "bumpSoccer.duel.cover.curtain"
    const val SLOW_CONTINUE = "bumpSoccer.duel.slowContinue"
    const val SLOW_QUIT = "bumpSoccer.duel.slowQuit"
    const val RESIGN = "bumpSoccer.duel.resign"
    const val RESIGN_SHEET = "bumpSoccer.duel.resignSheet"
    const val RESIGN_CONFIRM = "bumpSoccer.duel.resignConfirm"
    const val RESIGN_CANCEL = "bumpSoccer.duel.resignCancel"
    const val REMATCH = "bumpSoccer.duel.rematch"
    const val TO_LOBBY = "bumpSoccer.duel.toLobby"
    const val FOOTER = "bumpSoccer.duel.footer"

    fun challenge(userID: String): String = "bumpSoccer.duel.challenge.$userID"
    fun accept(matchID: String): String = "bumpSoccer.duel.accept.$matchID"
    fun decline(matchID: String): String = "bumpSoccer.duel.decline.$matchID"
    fun stake(stake: Long): String = "bumpSoccer.duel.stake.$stake"
}

/**
 * 화면에 1:1 을 잇는 재료(폰 조립이 넣는다 — null 이면 연습만). [entryVisible] = 서버 문이 열렸다(GamesStore.bumpSoccerEntryVisible) ·
 * [entryBlock] = 다른 대결 판이 흐르는 까닭 한 줄(신청 · 수락 단추가 꺼진다) · [rubyBalance] = 판돈 칸 · 수락 단추가 잔액을 본다.
 * 판돈 덮개 대상 · 기권 확인은 화면 상태다(시스템 뒤로 가기가 기권 확인을 여는 길 — 껍데기가 같은 값을 쥔다).
 */
class BumpSoccerDuelFacts(
    val store: BumpSoccerDuelStore,
    val entryVisible: () -> Boolean = { store.doorOpen },
    val entryBlock: () -> String? = { null },
    val rubyBalance: () -> Long? = { null },
    /** 1:1 대기방(아이폰 lobby 의 `GamesDuelRoomsSection(store: store.context.duelRooms, game: .bumpSoccer)` — 12-08). null 이면 방 절이 없다. */
    val duelRooms: com.yehsung.aingcheck.core.stores.rooms.DuelRoomStore? = null,
    /** 방장 신고 · 차단 길(대기방 절이 쓴다 — 다른 게임 로비와 같은 `messagesSafety`). */
    val messages: com.yehsung.aingcheck.core.stores.messages.MessagesStore? = null,
    /** 〔판 14 · 그룹 게임 잠그기〕 1:1 문이 그룹 막힘으로 잠겼으면 까닭 한 줄(GamesStore.groupLock(bumpSoccer) — 하던 판이 있으면 null). */
    val groupLock: () -> String? = { null },
) {
    var stakeTarget: BumpSoccerDuelUserRow? by mutableStateOf(null)
    var confirmingResign: Boolean by mutableStateOf(false)

    /** 3-2-1 · 판(뒤로 가기를 숨기고 나가는 길은 [기권] 하나 — RULES §2.6). */
    val isLive: Boolean
        get() {
            if (store.match == null) return false
            val s = store.screen
            return s == DuelStage.countdown || s == DuelStage.playing
        }

    /** [신청] — 판돈이 [0] 하나뿐이면 바로 신청, 여럿이면 판돈 덮개(아이폰 challenge(_:)). */
    fun challenge(user: BumpSoccerDuelUserRow) {
        val stakes = store.stakes
        if (stakes.size <= 1) {
            store.selectedStake = stakes.firstOrNull() ?: 0L
            store.scope.launch { store.challenge(user.id) }
        } else {
            stakeTarget = user
        }
    }

    fun sendStake(stake: Long) {
        val user = stakeTarget ?: return
        stakeTarget = null
        store.selectedStake = stake
        store.scope.launch { store.challenge(user.id) }
    }

    fun resign() {
        confirmingResign = false
        store.scope.launch { store.resign() }
    }
}

/** 1:1 판 화면 한 장(아이폰 GamesSoccerMatchModel.duel 과 같은 식) — 순수 값. */
data class BumpSoccerDuelView(
    val left: Person,
    val right: Person,
    val scene: BumpSoccerScene,
    val controls: Controls,
    val footer: String?,
    val cover: Cover,
) {
    data class Person(val name: String, val isMe: Boolean, val trouble: String? = null)

    sealed interface Controls {
        data class Buttons(val enabled: Boolean) : Controls
        data class Result(val primary: String, val secondary: String, val unlocked: Boolean, val primaryEnabled: Boolean) : Controls
    }

    sealed interface Cover {
        data object None : Cover
        data class Waiting(val line: String, val subline: String?) : Cover
        data class Slow(val rtt: String?, val opponent: String, val answered: String?, val deadlineSeconds: Int?) : Cover
        data class Curtain(val mine: Boolean, val seconds: Int, val score: String) : Cover
        data object Hint : Cover
        data object ResultChecking : Cover
    }

    companion object {
        /** 판 시작 전 · 세션 없을 때 두 아잉 자리(아이폰 kickoffPose). */
        val kickoffPose = BumpSoccerPose(146.0, 120.0, 62.0, 18.0, 230.0, 18.0)

        /** 결과 카드 점수 줄을 숨기는 끝 — 판이 열리지 않았다(준비 안 함 `no_show` · 느린 연결 `slow_link`). */
        fun hidesScore(reason: BumpSoccerEndReason?): Boolean = reason == BumpSoccerEndReason.noShow || reason == BumpSoccerEndReason.slowLink

        /** 그림 재료(화면 방향) → 판 그리기 장면. */
        fun scene(picture: BumpSoccerDuelPicture, opponentName: String): BumpSoccerScene = BumpSoccerScene(
            backdrop = picture.backdrop, pose = picture.pose, ballVX = picture.ballVX, ballVY = picture.ballVY,
            leftKicking = picture.leftKicking, rightKicking = picture.rightKicking, leftAirborne = picture.leftAirborne, rightAirborne = picture.rightAirborne,
            tick = picture.tick, phase = picture.phase, phaseLeft = picture.phaseLeft, introTicks = picture.introTicks,
            goal = picture.goal?.let { BumpSoccerScene.Goal(it.scorer, it.own, it.since) }, goldenSince = picture.goldenSince, effects = picture.effects,
            myGoals = picture.myGoals, theirGoals = picture.theirGoals,
            clockText = BumpSoccerPhoneText.clock(picture.secondsLeft, picture.golden), clockIsGolden = picture.golden,
            chipText = BumpSoccerNoticeText.duelChip, introCaption = BumpSoccerDuelText.introCaption(opponentName),
            showsMeMarker = picture.showsMeMarker, countdownDigit = picture.countdownDigit,
        )

        /** 지금 그릴 장면(아이폰 duelScene — '—' 점수판 · 결과 카드). */
        fun scene(store: BumpSoccerDuelStore, now: Double): BumpSoccerScene {
            val match = store.match ?: return BumpSoccerScene(BumpSoccerBackdrop.dusk, kickoffPose)
            val picture = store.picture(now)
            var scene = if (picture != null) {
                scene(picture, match.opponentName)
            } else {
                // 판 상태가 없다(시작 전 · 다시 켠 앱 · 다른 기기 판). 점수를 모르면 0:0 · 1:00 이 틀린 말이다 → '—'(코어 scoreUnknown 한 곳).
                BumpSoccerScene(
                    match.backdrop, kickoffPose, chipText = BumpSoccerNoticeText.duelChip, phase = BumpSoccerPhase.live,
                    scoreUnknown = store.scoreUnknown, clockText = if (store.scoreUnknown) BumpSoccerDuelText.unknownScore else "1:00",
                )
            }
            if (match.isFinished) {
                val outcome = match.outcome ?: BumpSoccerOutcome.draw
                val reason = BumpSoccerNoticeText.endReason(
                    match.endReason, match.outcome, meReady = match.meReady, opponentReady = match.opponentReady, stake = match.stake.toInt(),
                    resignReason = match.endNote, rules = match.engineRulesOrDuel,
                )
                val footnote = BumpSoccerDuelText.resultFootnote(match.isVoid, match.stake, match.rubyDelta ?: 0)
                scene = scene.copy(
                    goal = null, goldenSince = null, countdownDigit = null, showsMeMarker = false, scoreUnknown = false,
                    result = BumpSoccerScene.Result(
                        outcome, match.myFinalGoals ?: store.myGoals, match.theirFinalGoals ?: store.theirGoals, reason, footnote,
                        headline = if (match.isVoid) BumpSoccerDuelText.voidHeadline else null, theirsCaption = BumpSoccerDuelText.opponentShort,
                        hidesScore = hidesScore(match.endReason),
                    ),
                )
            }
            return scene
        }

        /** 1:1 한 장. 판이 없으면 null(로비). */
        fun of(store: BumpSoccerDuelStore, now: Double, myName: String = BumpSoccerDuelText.me): BumpSoccerDuelView? {
            val match = store.match ?: return null
            val stage = store.screen(now)
            var myTrouble: String? = null
            var theirTrouble: String? = null
            if ((stage == DuelStage.playing || stage == DuelStage.countdown) && store.waitLevel == LockstepWaitLevel.curtain) {
                if (store.curtainIsMine) myTrouble = BumpSoccerDuelPhoneText.disconnected else theirTrouble = BumpSoccerDuelPhoneText.disconnected
            } else if (stage == DuelStage.slowLink) {
                myTrouble = BumpSoccerDuelPhoneText.slow
            }
            val left = Person(BumpSoccerDuelPhoneText.nameWithDevice(myName, BumpSoccerDuelPhoneText.myPlatform), isMe = true, trouble = myTrouble)
            val right = Person(BumpSoccerDuelPhoneText.nameWithDevice(match.opponentName, match.opponentPlatform), isMe = false, trouble = theirTrouble)
            val controls: Controls = if (match.isFinished) {
                Controls.Result(
                    BumpSoccerDuelPhoneText.rematch(match.stake), BumpSoccerDuelText.backToLobby, store.resultUnlocked,
                    primaryEnabled = match.opponentID.isNotEmpty() && !match.otherDevice,
                )
            } else {
                Controls.Buttons(store.takesKeys)
            }
            val cover: Cover = when (stage) {
                DuelStage.lobby, DuelStage.finished -> Cover.None
                // 다시 켠 앱이 결과 · 기권 답을 기다리는 동안은 '곧 시작해요'가 아니라 '결과 확인 중…'(코어 awaitingResult — 12-08 세 기기 글 ①).
                DuelStage.waiting -> Cover.Waiting(
                    BumpSoccerDuelText.waitingLine(match, store.awaitingResult), BumpSoccerDuelText.waitingSubline(match, store.awaitingResult),
                )
                DuelStage.slowLink -> {
                    val slow = match.slowLink
                    val answered = when {
                        slow?.me == "no" || store.slowAnswer == false -> BumpSoccerDuelText.slowQuit
                        slow?.me != null || store.slowAnswer != null -> BumpSoccerDuelText.slowMineContinued
                        else -> null
                    }
                    val opponent = when (slow?.opponent) {
                        "ok" -> BumpSoccerDuelText.slowOpponentContinued
                        "no" -> BumpSoccerDuelText.slowOpponentQuit
                        else -> BumpSoccerDuelText.slowOpponentPicking
                    }
                    val left = slow?.deadlineMs?.let { ceil((it - store.estimatedServerNowMs) / 1000.0).toInt() }
                    Cover.Slow(BumpSoccerDuelText.slowRTTLine(slow?.rttMs ?: store.readyRTTMs), opponent, answered, left)
                }
                DuelStage.countdown, DuelStage.playing -> when {
                    store.waitLevel == LockstepWaitLevel.curtain ->
                        Cover.Curtain(store.curtainIsMine, store.curtainSeconds(now), "${store.myGoals} : ${store.theirGoals}")
                    store.finalSent || match.meFinalSent -> Cover.ResultChecking
                    store.waitLevel == LockstepWaitLevel.hint -> Cover.Hint
                    else -> Cover.None
                }
            }
            return BumpSoccerDuelView(left, right, scene(store, now), controls, BumpSoccerDuelPhoneText.stakeFooter(match.stake), cover)
        }
    }
}

// MARK: - 로비(1:1 칸)

/**
 * 로비의 1:1 몫(아이폰 lobby 의 showsDuel 갈래 — 알림 줄 · 받은 신청 · 보낸 신청 · 신청할 사람). 연습 칸 위에 선다.
 * [nowMs] 를 1초마다 다시 써 남은 초를 센다.
 */
@Composable
internal fun BumpSoccerDuelLobbyTop(facts: BumpSoccerDuelFacts) {
    val duel = facts.store
    val colors = AingTheme.colors
    val blocked = facts.entryBlock()
    // 〔판 14 · 그룹 게임 잠그기〕 1:1 문 잠김 = 자물쇠 + 까닭 한 줄 · 사람 목록 흐림(0.55) · [신청] 꺼짐 · 대기방 절 없음(언덕 로비와 같은 꼴).
    val locked = facts.groupLock()
    var nowMs by remember { mutableStateOf(duel.estimatedServerNowMs) }
    LaunchedEffect(duel) {
        while (true) {
            nowMs = duel.estimatedServerNowMs
            delay(1_000)
        }
    }
    Column(Modifier.testTag(BumpSoccerDuelTags.DUEL_SECTION)) {
        if (locked != null) {
            Row(
                Modifier.padding(top = 12.dp, start = 4.dp).testTag(BumpSoccerDuelTags.LOCKED).semantics(mergeDescendants = true) { },
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                com.yehsung.aingcheck.ui.icons.AingIcon(com.yehsung.aingcheck.ui.icons.AppIcon.LockFill, contentDescription = null, size = 14.dp, tint = colors.label2)
                Text(locked, style = rowSubtitleStyle(), color = colors.label2)
            }
        }
        duel.notice?.takeIf { it != locked }?.let { InlineNotice(it, Modifier.padding(top = 10.dp), NoticeKind.Info) }
        blocked?.let { InlineNotice(it, Modifier.padding(top = 10.dp), NoticeKind.Info) }
        if (duel.updateRequired) InlineNotice(BumpSoccerDuelText.updateRequired, Modifier.padding(top = 10.dp), NoticeKind.Error)
        val incoming = duel.visibleInvites
        if (incoming.isNotEmpty()) {
            SectionHeader(BumpSoccerDuelText.incomingHeading, Modifier.padding(top = 20.dp))
            for (row in incoming) {
                val affordable = facts.rubyBalance()?.let { it >= row.stake } ?: true
                val canAccept = blocked == null && !duel.isWorking && !duel.updateRequired && affordable
                // 〔판 14 · CONTRACT-GGL §4-2〕 내 그룹이 축구를 막았으면(아는 막힘 · 수락 때 서버 거절) 카드에 까닭 한 줄 + [거절]만.
                InviteRow(row, nowMs, incoming = true, enabled = canAccept, isWorking = duel.isWorking, blockReason = duel.inviteBlockReason(row.matchId),
                    onPrimary = { duel.scope.launch { duel.respond(row.matchId, accept = true) } },
                    onSecondary = { duel.scope.launch { duel.respond(row.matchId, accept = false) } })
            }
        }
        duel.outgoing?.let { out ->
            SectionHeader(BumpSoccerDuelText.outgoingHeading, Modifier.padding(top = 20.dp))
            InviteRow(out, nowMs, incoming = false, enabled = !duel.isWorking, isWorking = duel.isWorking,
                onPrimary = {}, onSecondary = { duel.scope.launch { duel.cancelChallenge() } })
        }
        // 1:1 대기방(12-08 — 아이폰과 같은 자리: 시간이 흐르는 신청 바로 아래 · 사람 목록 위). 방 문이 닫혀 있으면 절이 서지 않는다.
        // 〔판 14〕 그룹이 축구를 막았으면 방 절을 세우지 않는다(언덕 로비 `if (!locked)` 와 같다 — 대기방 스토어도 같은 키로 거절한다).
        if (locked == null) com.yehsung.aingcheck.ui.games.rooms.GamesDuelRoomsSection(facts.duelRooms, com.yehsung.aingcheck.core.wire.rooms.DuelRoomGame.bumpSoccer, messages = facts.messages, flushHeader = true)
        SectionHeader(BumpSoccerDuelText.peopleHeading, Modifier.padding(top = 20.dp))
        InsetGroup(Modifier.padding(top = 6.dp).gameBlockedDim(locked != null).testTag(BumpSoccerDuelTags.PEOPLE)) {
            val users = duel.visibleUsers
            when {
                users.isEmpty() && duel.lobbyLoadFailed ->
                    LoadFailureRow(BumpSoccerDuelText.checkConnection, isRetrying = duel.isWorking) { duel.scope.launch { duel.refreshLobby() } }
                users.isEmpty() -> Text(
                    BumpSoccerDuelText.noPeople, style = MaterialTheme.typography.bodySmall, color = colors.label2,
                    modifier = Modifier.fillMaxWidth().padding(AingDimens.cardPadding),
                )
                else -> users.forEachIndexed { index, user ->
                    val enabled = user.canBeChallenged && blocked == null && locked == null && duel.outgoing == null && !duel.isWorking && !duel.updateRequired && duel.match == null
                    val name = BumpSoccerDuelText.displayName(user.displayName)
                    // 〔판 14 · CONTRACT-GGL §6-1〕 이 게임을 못 하는 사람(`game_blocked`)은 줄째 흐리게 · 부제 '이 게임 못 함' · [신청] 꺼짐(스토어가 맨 뒤로 보낸다).
                    GroupRow(Modifier.gameBlockedDim(user.gameBlocked == true && locked == null), dividerInset = if (index == users.size - 1) null else AingDimens.cardPadding + 36.dp + 12.dp, minHeight = 56.dp) {
                        PersonAvatar(name, user.id, 36.dp, working = user.isWorking == true, url = user.avatarUrl, characterHint = user.character)
                        Column(Modifier.weight(1f).padding(start = 12.dp).semantics(mergeDescendants = true) { }) {
                            Text(name, style = rowTitleStyle(), color = colors.label, maxLines = 1)
                            Text(BumpSoccerDuelPhoneText.userStatus(user), style = rowSubtitleStyle(), color = colors.label2, maxLines = 1)
                        }
                        PillButton(
                            BumpSoccerDuelText.challenge, kind = if (enabled) PillKind.Tinted else PillKind.Gray, size = PillSize.Sm, enabled = enabled,
                            modifier = Modifier.testTag(BumpSoccerDuelTags.challenge(user.id)),
                        ) { facts.challenge(user) }
                    }
                }
            }
        }
    }
}

/** 내 전적 + 하는 법(아이폰: 1:1 이 보이면 머리가 '내 전적') · 순위. */
@Composable
internal fun BumpSoccerDuelLobbyBottom(facts: BumpSoccerDuelFacts) {
    val duel = facts.store
    val colors = AingTheme.colors
    LaunchedEffect(duel) { duel.loadRanking() }
    SectionHeader(BumpSoccerDuelText.recordHeading, Modifier.padding(top = 20.dp))
    InsetGroup(Modifier.padding(top = 6.dp).testTag(BumpSoccerDuelTags.RECORD)) {
        Column(Modifier.fillMaxWidth().padding(AingDimens.cardPadding), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            val me = duel.lobby?.me
            Text(
                BumpSoccerDuelPhoneText.recordLine(me?.wins ?: 0, me?.losses ?: 0, me?.draws ?: 0, duel.ranking?.me?.rank),
                style = rowTitleStyle().copy(fontWeight = FontWeight.SemiBold), color = colors.label,
            )
            Text(BumpSoccerPhoneText.howToHeading, style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold), color = colors.label2)
            for (line in BumpSoccerPhoneText.howTo) Text("· $line", style = rowSubtitleStyle(), color = colors.label2)
        }
    }
    SectionHeader(BumpSoccerDuelText.rankingHeading, Modifier.padding(top = 20.dp))
    InsetGroup(Modifier.padding(top = 6.dp).testTag(BumpSoccerDuelTags.RANKING)) {
        val rows = (duel.ranking?.rows ?: emptyList()).take(20)
        if (rows.isEmpty()) {
            Text(BumpSoccerDuelPhoneText.noRanking, style = MaterialTheme.typography.bodySmall, color = colors.label2,
                modifier = Modifier.fillMaxWidth().padding(AingDimens.cardPadding))
        } else {
            rows.forEachIndexed { index, entry ->
                val name = BumpSoccerDuelText.displayName(entry.displayName)
                GroupRow(dividerInset = if (index == rows.size - 1) null else AingDimens.cardPadding + 28.dp + 12.dp, minHeight = 48.dp) {
                    Text("${entry.rank}", style = rowTitleStyle().copy(fontWeight = FontWeight.Bold), color = colors.label2, modifier = Modifier.width(22.dp))
                    PersonAvatar(name, entry.id, 28.dp, url = entry.avatarUrl, characterHint = entry.character)
                    Text(name, style = rowTitleStyle(), color = colors.label, maxLines = 1, modifier = Modifier.weight(1f).padding(start = 12.dp))
                    Text(BumpSoccerDuelPhoneText.rankingLine(entry.wins, entry.losses, entry.draws, entry.points), style = rowSubtitleStyle(), color = colors.label2)
                }
            }
        }
    }
}

/** 받은 신청(수락 · 거절) · 보낸 신청(취소) 한 장. */
@Composable
private fun InviteRow(
    row: BumpSoccerDuelInviteRow, nowMs: Double, incoming: Boolean, enabled: Boolean, isWorking: Boolean,
    onPrimary: () -> Unit, onSecondary: () -> Unit, blockReason: String? = null,
) {
    val colors = AingTheme.colors
    val peer = row.peer
    val name = BumpSoccerDuelText.displayName(peer?.displayName)
    val left = (((row.expiresAtMs ?: nowMs) - nowMs) / 1000).toInt()
    InsetGroup(Modifier.padding(top = 6.dp)) {
        Row(Modifier.fillMaxWidth().padding(horizontal = AingDimens.cardPadding, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            PersonAvatar(name, peer?.id ?: row.matchId, 40.dp, url = peer?.avatarUrl, characterHint = peer?.character)
            Column(Modifier.weight(1f).padding(start = 12.dp, end = 6.dp).semantics(mergeDescendants = true) { }) {
                Text(BumpSoccerDuelPhoneText.nameWithDevice(name, peer?.platform), style = rowTitleStyle(), color = colors.label, maxLines = 1)
                Text(BumpSoccerDuelPhoneText.inviteLine(row.stake, left), style = rowSubtitleStyle(), color = colors.label2)
                if (incoming && blockReason != null) {
                    Row(
                        Modifier.padding(top = 2.dp).testTag(BumpSoccerDuelTags.inviteBlocked(row.matchId)),
                        horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically,
                    ) {
                        com.yehsung.aingcheck.ui.icons.AingIcon(com.yehsung.aingcheck.ui.icons.AppIcon.LockFill, contentDescription = null, size = 12.dp, tint = colors.label2)
                        Text(blockReason, style = rowSubtitleStyle(), color = colors.label2, maxLines = 2)
                    }
                }
            }
            if (incoming) {
                PillButton(BumpSoccerDuelText.decline, kind = PillKind.Gray, size = PillSize.Sm, enabled = !isWorking,
                    modifier = Modifier.testTag(BumpSoccerDuelTags.decline(row.matchId)), onClick = onSecondary)
                if (blockReason == null) {
                    Spacer(Modifier.width(8.dp))
                    PillButton(BumpSoccerDuelText.accept, kind = if (enabled) PillKind.Filled else PillKind.Gray, size = PillSize.Sm, enabled = enabled,
                        modifier = Modifier.testTag(BumpSoccerDuelTags.accept(row.matchId)), onClick = onPrimary)
                }
            } else {
                PillButton(BumpSoccerDuelText.cancel, kind = PillKind.Gray, size = PillSize.Sm, enabled = enabled,
                    modifier = Modifier.testTag(BumpSoccerDuelTags.CANCEL_OUTGOING), onClick = onSecondary)
            }
        }
    }
}

/** 판돈 덮개(아이폰 판돈 시트 — 불투명 카드가 아래에서 덮는다). 잔액이 모자라는 칸은 흐리다(서버도 막는다). */
@Composable
internal fun BumpSoccerStakeCover(facts: BumpSoccerDuelFacts, target: BumpSoccerDuelUserRow) {
    val colors = AingTheme.colors
    val duel = facts.store
    val balance = facts.rubyBalance()
    var selected by remember(target.id) { mutableStateOf<Long?>(null) }
    val ruby = rememberRubyArt(16f)
    Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.4f)).clickable(interactionSource = null, indication = null) { facts.stakeTarget = null }) {
        Column(
            Modifier.align(Alignment.BottomCenter).fillMaxWidth().clip(RoundedCornerShape(topStart = 20.dp, topEnd = 20.dp)).background(colors.background)
                .clickable(interactionSource = null, indication = null) { }.padding(AingDimens.sideMargin).testTag(BumpSoccerDuelTags.STAKE_COVER),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(BumpSoccerDuelText.stakeHeading, fontSize = 17.sp, fontWeight = FontWeight.Bold, color = colors.label)
                    Text(BumpSoccerDuelText.displayName(target.displayName), style = rowSubtitleStyle(), color = colors.label2)
                }
                PillButton(BumpSoccerDuelText.cancel, kind = PillKind.Gray, size = PillSize.Sm, modifier = Modifier.testTag(BumpSoccerDuelTags.STAKE_CLOSE)) {
                    facts.stakeTarget = null
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                for (stake in duel.stakes) {
                    val affordable = stake <= 0 || (balance?.let { it >= stake } ?: true)
                    val chosen = selected == stake
                    val shape = RoundedCornerShape(12.dp)
                    Box(
                        Modifier.weight(1f).heightIn(min = 64.dp).alpha(if (affordable) 1f else 0.45f).clip(shape)
                            .background(if (chosen) colors.accentTint else colors.surface, shape)
                            .border(1.5.dp, if (chosen) colors.accent else Color.Transparent, shape)
                            .clickable(enabled = affordable, role = Role.Button) { selected = stake }
                            .semantics(mergeDescendants = true) { contentDescription = BumpSoccerDuelPhoneText.stakeOption(stake) }
                            .testTag(BumpSoccerDuelTags.stake(stake)),
                        contentAlignment = Alignment.Center,
                    ) {
                        if (stake <= 0) {
                            Text(BumpSoccerDuelText.noStake, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = colors.label)
                        } else {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                                RubyIcon(ruby, 16.dp)
                                Text("$stake", fontSize = 19.sp, fontWeight = FontWeight.Bold, color = colors.label)
                            }
                        }
                    }
                }
            }
            PillButton(
                BumpSoccerDuelText.challenge, kind = PillKind.Filled, size = PillSize.Lg, fillsWidth = true,
                enabled = selected != null && facts.entryBlock() == null && !duel.isWorking, modifier = Modifier.testTag(BumpSoccerDuelTags.STAKE_SEND),
            ) { selected?.let { facts.sendStake(it) } }
        }
    }
}

// MARK: - 판 화면

/**
 * 1:1 판 화면(머리 · 사람 줄 · 캔버스 + 덮개 · 단추 · 아래 줄). [frameLoop] 거짓 = 프레임 시계를 돌리지 않는다(스냅숏 — 시험이 스토어를 직접 민다).
 * 판 중(3-2-1 · 판)에는 머리 뒤로 가기를 숨긴다 — 나가는 길은 [기권] 하나(손가락으로 밀다 나가면 자리 비움이 된다 · RULES §2.6).
 */
@Composable
internal fun BumpSoccerDuelMatchScreen(
    facts: BumpSoccerDuelFacts,
    art: BumpSoccerArt,
    me: ImageBitmap?,
    onBack: () -> Unit,
    frameLoop: Boolean,
) {
    val duel = facts.store
    val match = duel.match ?: return
    var frame by remember { mutableIntStateOf(0) }
    val live = facts.isLive
    if (frameLoop) {
        LaunchedEffect(match.id, live, match.isFinished) {
            if (match.isFinished) return@LaunchedEffect
            if (live) {
                while (true) withFrameNanos {
                    duel.pump(duel.uptime())
                    frame += 1
                }
            } else {
                while (true) {
                    delay(500)
                    frame += 1
                }
            }
        }
    }
    val haptics = LocalHapticFeedback.current
    val goalTick = duel.goalFlash?.tick
    LaunchedEffect(goalTick) { if (goalTick != null) haptics.performHapticFeedback(HapticFeedbackType.LongPress) }
    @Suppress("UNUSED_VARIABLE") val tick = frame // 판이 움직일 때마다 다시 그린다.
    val view = BumpSoccerDuelView.of(duel, duel.uptime()) ?: return
    BumpSoccerDuelMatchBody(view, facts, art.sprites(match.backdrop), BumpSoccerPlayers(me), live, onBack)
}

/** 판 화면 몸(모델 한 장 → 머리 · 몸통 · 기권 확인). 시험이 손으로 만든 모델(판 중 한 장)로도 그린다. */
@Composable
internal fun BumpSoccerDuelMatchBody(
    view: BumpSoccerDuelView,
    facts: BumpSoccerDuelFacts,
    sprites: BumpSoccerSprites,
    players: BumpSoccerPlayers,
    live: Boolean,
    onBack: () -> Unit,
) {
    val duel = facts.store
    Box(Modifier.fillMaxSize().background(AingTheme.colors.background).testTag(BumpSoccerDuelTags.MATCH)) {
        Column(Modifier.fillMaxSize()) {
            GamesHeaderBar(
                BumpSoccerPhoneText.title,
                onBack = if (live) null else onBack,
                trailingWidth = null,
                trailing = if (!duel.canResign) null else ({
                    PillButton(
                        BumpSoccerDuelText.resign, kind = PillKind.Destructive, size = PillSize.Sm, enabled = !duel.isWorking,
                        modifier = Modifier.testTag(BumpSoccerDuelTags.RESIGN),
                    ) { facts.confirmingResign = true }
                }),
            )
            DuelColumn(view, sprites, players, facts)
        }
        if (facts.confirmingResign) ResignSheet(duel.match?.stake ?: 0, onResign = { facts.resign() }, onCancel = { facts.confirmingResign = false })
    }
}

@Composable
private fun DuelColumn(view: BumpSoccerDuelView, sprites: BumpSoccerSprites, players: BumpSoccerPlayers, facts: BumpSoccerDuelFacts) {
    val duel = facts.store
    val measurer = rememberTextMeasurer()
    val font = canvasFont()
    val colors = AingTheme.colors
    val scene = view.scene
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val width = maxWidth - BumpSoccerLayout.sideMargin * 2
        val height = width * (BumpSoccerPainter.LOGICAL_H / BumpSoccerPainter.LOGICAL_W)
        Column(Modifier.fillMaxSize().padding(horizontal = BumpSoccerLayout.sideMargin)) {
            DuelPeopleRow(view.left, view.right, Modifier.padding(top = BumpSoccerLayout.topGap).height(BumpSoccerLayout.peopleRowHeight))
            Box(Modifier.padding(top = BumpSoccerLayout.canvasGap).size(width, height).clip(RoundedCornerShape(BumpSoccerLayout.canvasRadius))) {
                Canvas(
                    Modifier.fillMaxSize().testTag(BumpSoccerDuelTags.CANVAS).semantics {
                        contentDescription = scene.result?.let { r -> "${r.headline ?: BumpSoccerNoticeText.headline(r.outcome)} · 나 ${r.mine} 대 ${r.theirs}" }
                            ?: if (scene.scoreUnknown) BumpSoccerDuelText.resultChecking else "판 · 나 ${scene.myGoals} 대 ${scene.theirGoals} · ${scene.clockText}"
                    },
                ) {
                    with(BumpSoccerPainter) { paintSoccer(scene, sprites, players, BumpSoccerPainter.Pen(measurer, font)) }
                }
                CoverView(view.cover) { duel.answerSlowLink(it) }
            }
            Box(Modifier.padding(top = BumpSoccerLayout.buttonGap).fillMaxWidth().height(BumpSoccerLayout.buttonRowHeight)) {
                when (val c = view.controls) {
                    is BumpSoccerDuelView.Controls.Buttons -> ButtonRow(enabled = c.enabled) { b, pressed -> duelButton(duel, b, pressed) }
                    is BumpSoccerDuelView.Controls.Result -> Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        ResultButton(c.primary, filled = true, enabled = c.unlocked && c.primaryEnabled, tag = BumpSoccerDuelTags.REMATCH, modifier = Modifier.weight(1f)) {
                            duel.scope.launch { duel.rematch() }
                        }
                        ResultButton(c.secondary, filled = false, enabled = c.unlocked, tag = BumpSoccerDuelTags.TO_LOBBY, modifier = Modifier.weight(1f)) {
                            duel.leaveResult()
                        }
                    }
                }
            }
            Box(Modifier.padding(top = BumpSoccerLayout.footerGap).fillMaxWidth().height(BumpSoccerLayout.footerHeight), contentAlignment = Alignment.CenterStart) {
                view.footer?.let {
                    Text(it, style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold), color = colors.label2,
                        modifier = Modifier.testTag(BumpSoccerDuelTags.FOOTER))
                }
            }
        }
    }
}

/** 손 단추 → 코어(◀ ▶ 누르고 있기 · 점프 · 차기 닿는 순간). 단추마다 손가락 하나로 센다. */
internal fun duelButton(duel: BumpSoccerDuelStore, button: BumpSoccerButton, pressed: Boolean) {
    when (button) {
        BumpSoccerButton.left -> duel.setHeld(left = true, pointer = 0, down = pressed)
        BumpSoccerButton.right -> duel.setHeld(left = false, pointer = 0, down = pressed)
        BumpSoccerButton.jump -> if (pressed) duel.pressJump()
        BumpSoccerButton.kick -> if (pressed) duel.pressKick()
    }
}

/** 사람 줄(나 왼쪽 · 상대 오른쪽 — 판 안 색 점으로 잇는다). 연결 문제가 있을 때만 둘째 줄(노랑 '연결 느림' · 빨강 '연결 끊김'). */
@Composable
private fun DuelPeopleRow(left: BumpSoccerDuelView.Person, right: BumpSoccerDuelView.Person, modifier: Modifier) {
    val colors = AingTheme.colors
    @Composable
    fun trouble(text: String?, alignEnd: Boolean) {
        if (text == null) return
        Text(text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = if (text == BumpSoccerDuelPhoneText.slow) colors.pending else colors.danger,
            textAlign = if (alignEnd) TextAlign.End else TextAlign.Start)
    }
    Row(modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Box(Modifier.size(10.dp).clip(CircleShape).background(BumpSoccerInk.me))
        Column(Modifier.weight(1f)) {
            Text(left.name, style = rowTitleStyle(), color = colors.label, maxLines = 1)
            trouble(left.trouble, alignEnd = false)
        }
        Column(Modifier.weight(1f), horizontalAlignment = Alignment.End) {
            Text(right.name, style = rowTitleStyle(), color = colors.label, maxLines = 1)
            trouble(right.trouble, alignEnd = true)
        }
        Box(Modifier.size(10.dp).clip(CircleShape).background(BumpSoccerInk.opponent))
    }
}

/** 캔버스 위 덮개(아이폰 GamesSoccerCoverView) — 준비 기다림 · 느린 연결 · 두 화면 같이 멈춤 · 잠깐 · 결과 확인. 판 안 색은 시안 고정. */
@Composable
private fun CoverView(cover: BumpSoccerDuelView.Cover, onSlowAnswer: (Boolean) -> Unit) {
    val colors = AingTheme.colors
    when (cover) {
        BumpSoccerDuelView.Cover.None -> Unit
        is BumpSoccerDuelView.Cover.Waiting -> Box(
            Modifier.fillMaxSize().background(BumpSoccerInk.dim.copy(alpha = 0.55f)).testTag(BumpSoccerDuelTags.COVER_WAITING),
            contentAlignment = Alignment.Center,
        ) {
            Column(
                Modifier.padding(horizontal = 20.dp).clip(RoundedCornerShape(14.dp)).background(BumpSoccerInk.navy.copy(alpha = 0.92f))
                    .border(1.dp, BumpSoccerInk.me.copy(alpha = 0.5f), RoundedCornerShape(14.dp)).padding(horizontal = 20.dp, vertical = 16.dp),
                horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Spinner()
                Text(cover.line, fontSize = 15.sp, fontWeight = FontWeight.Bold, color = Color.White, textAlign = TextAlign.Center)
                cover.subline?.let { Text(it, fontSize = 12.sp, color = Color.White.copy(alpha = 0.72f), textAlign = TextAlign.Center) }
            }
        }
        is BumpSoccerDuelView.Cover.Slow -> Box(
            Modifier.fillMaxSize().background(BumpSoccerInk.dim.copy(alpha = 0.6f)).testTag(BumpSoccerDuelTags.COVER_SLOW),
            contentAlignment = Alignment.Center,
        ) {
            Column(
                Modifier.padding(horizontal = 16.dp).clip(RoundedCornerShape(14.dp)).background(BumpSoccerInk.navy.copy(alpha = 0.95f))
                    .border(1.dp, colors.pending.copy(alpha = 0.6f), RoundedCornerShape(14.dp)).padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(9.dp),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Box(Modifier.size(12.dp).clip(CircleShape).background(colors.pending))
                    Text(BumpSoccerDuelText.slowTitle, fontSize = 17.sp, fontWeight = FontWeight.Black, color = Color.White, modifier = Modifier.weight(1f))
                    cover.rtt?.let { Text(it, fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = Color.White.copy(alpha = 0.65f)) }
                }
                Text(BumpSoccerDuelText.slowBody, fontSize = 13.sp, fontWeight = FontWeight.Medium, color = Color.White.copy(alpha = 0.85f))
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(BumpSoccerDuelText.opponentHeading, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold, color = Color.White.copy(alpha = 0.6f))
                    Text(cover.opponent, fontSize = 12.sp, fontWeight = FontWeight.Bold,
                        color = if (cover.opponent == BumpSoccerDuelText.slowOpponentContinued) BumpSoccerInk.win else Color.White.copy(alpha = 0.85f))
                }
                if (cover.answered != null) {
                    Box(Modifier.fillMaxWidth().height(40.dp), contentAlignment = Alignment.Center) {
                        Text(cover.answered, fontSize = 13.sp, fontWeight = FontWeight.Bold, color = BumpSoccerInk.me)
                    }
                } else {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        SlowButton(BumpSoccerDuelText.slowQuit, prominent = false, tag = BumpSoccerDuelTags.SLOW_QUIT, modifier = Modifier.weight(1f)) { onSlowAnswer(false) }
                        SlowButton(BumpSoccerDuelText.slowContinue, prominent = true, tag = BumpSoccerDuelTags.SLOW_CONTINUE, modifier = Modifier.weight(1f)) { onSlowAnswer(true) }
                    }
                }
                cover.deadlineSeconds?.let { Text(BumpSoccerDuelText.slowDeadline(it), fontSize = 11.5.sp, color = Color.White.copy(alpha = 0.6f)) }
            }
        }
        is BumpSoccerDuelView.Cover.Curtain -> Box(
            Modifier.fillMaxSize().background(colors.background.copy(alpha = 0.94f)).testTag(BumpSoccerDuelTags.COVER_CURTAIN),
            contentAlignment = Alignment.Center,
        ) {
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Box(Modifier.size(38.dp).clip(CircleShape).background(colors.pendingTint), contentAlignment = Alignment.Center) {
                    Text(if (cover.mine) "!" else "…", fontSize = 18.sp, fontWeight = FontWeight.Black, color = colors.pending)
                }
                if (cover.seconds > 0) {
                    Text(BumpSoccerDuelText.curtainTitle(cover.mine), fontSize = 15.sp, fontWeight = FontWeight.Bold, color = colors.label)
                    Text("${cover.seconds}", fontSize = 36.sp, fontWeight = FontWeight.Black, color = colors.pending)
                    Text(BumpSoccerDuelText.curtainBudget, fontSize = 12.sp, color = colors.label2)
                } else {
                    Text(BumpSoccerDuelText.judging, fontSize = 16.sp, fontWeight = FontWeight.Bold, color = colors.label)
                }
                Text(cover.score, fontSize = 19.sp, fontWeight = FontWeight.Black, color = colors.label2)
            }
        }
        BumpSoccerDuelView.Cover.Hint -> Box(Modifier.fillMaxSize().padding(top = 56.dp), contentAlignment = Alignment.TopCenter) {
            CoverPill(BumpSoccerDuelText.curtainHint, 11.5f)
        }
        BumpSoccerDuelView.Cover.ResultChecking -> Box(Modifier.fillMaxSize().padding(bottom = 28.dp), contentAlignment = Alignment.BottomCenter) {
            CoverPill(BumpSoccerDuelText.resultChecking, 13f)
        }
    }
}

@Composable
private fun CoverPill(text: String, size: Float) {
    Box(Modifier.height(28.dp).clip(RoundedCornerShape(14.dp)).background(Color.Black.copy(alpha = 0.6f)).padding(horizontal = 14.dp), contentAlignment = Alignment.Center) {
        Text(text, fontSize = size.sp, fontWeight = FontWeight.Bold, color = Color.White)
    }
}

@Composable
private fun SlowButton(title: String, prominent: Boolean, tag: String, modifier: Modifier, onClick: () -> Unit) {
    val shape = RoundedCornerShape(10.dp)
    Box(
        modifier.height(40.dp).clip(shape).background(if (prominent) BumpSoccerInk.me.copy(alpha = 0.9f) else Color.White.copy(alpha = 0.12f), shape)
            .clickable(role = Role.Button, onClick = onClick).testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Text(title, fontSize = 15.sp, fontWeight = FontWeight.Bold, color = Color.White)
    }
}

/** 작은 돌아가는 고리(무한 애니메이션 대신 그린 고리 — 스냅숏 · 시험 시계가 멈추지 않게). */
@Composable
private fun Spinner() {
    Canvas(Modifier.size(22.dp)) {
        drawCircle(Color.White.copy(alpha = 0.2f), radius = size.minDimension / 2 - 1.5f, style = Stroke(3f))
        drawArc(Color.White, -90f, 110f, false, topLeft = Offset(1.5f, 1.5f), size = Size(size.width - 3f, size.height - 3f), style = Stroke(3f, cap = StrokeCap.Round))
    }
}

/** 기권 확인(불투명 시트 — RULES §2.6). */
@Composable
private fun ResignSheet(stake: Long, onResign: () -> Unit, onCancel: () -> Unit) {
    val colors = AingTheme.colors
    Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.4f)).clickable(interactionSource = null, indication = null, onClick = onCancel)) {
        Column(
            Modifier.align(Alignment.BottomCenter).fillMaxWidth().clip(RoundedCornerShape(topStart = 20.dp, topEnd = 20.dp)).background(colors.background)
                .clickable(interactionSource = null, indication = null) { }.padding(AingDimens.sideMargin).testTag(BumpSoccerDuelTags.RESIGN_SHEET),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(BumpSoccerDuelPhoneText.resignTitle, fontSize = 20.sp, fontWeight = FontWeight.Bold, color = colors.label)
            Text(if (stake > 0) BumpSoccerDuelPhoneText.resignNote else BumpSoccerDuelText.recordFootnote, style = rowSubtitleStyle(), color = colors.label2)
            Spacer(Modifier.height(8.dp))
            PillButton(BumpSoccerDuelText.resign, kind = PillKind.Destructive, size = PillSize.Lg, fillsWidth = true,
                modifier = Modifier.testTag(BumpSoccerDuelTags.RESIGN_CONFIRM), onClick = onResign)
            PillButton(BumpSoccerDuelText.cancel, kind = PillKind.Gray, size = PillSize.Lg, fillsWidth = true,
                modifier = Modifier.testTag(BumpSoccerDuelTags.RESIGN_CANCEL), onClick = onCancel)
        }
    }
}
