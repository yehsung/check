// 원본: 아이폰 Sources/CheckMobileKit/Games/GamesTankDuelScreen.swift(로비 · 판돈 시트 · 판 화면 · 기권) ·
//       GamesTankDuelStage.swift(GamesTankDuelMatchModel · 사람 줄 · 캔버스 · 결과 카드 · 조작 띠) @ games/tank-duel-3dev-1218 — Android
//
// 아잉 탱크 1:1 화면(안드로이드 · 12-18 #d_n2D4WxXkAbNo 세 기기 넓히기). 한 판에서 서로 쏘는 1:1 · 경쟁만(연습 칸 없음 — #d_ykh6WskGW6Vy).
//   로비: 규칙 한 줄 → 알림 → 받은 신청 → 보낸 신청 → 대기방 → 신청할 사람 → 내 전적 · 하는 법(아이폰과 같은 차례 · 순위 절 없음).
//   판: 머리 [‹ 게임 · 제목 · 기권] · 사람 줄(얼굴 · 이름 | 점수 · 시계 | 이름 · 얼굴) · 캔버스(판 292×248 + 덮개) ·
//       조작 띠(왼쪽 이동 막대 · 가운데 지뢰 · 오른쪽 겨눔 막대 — 떼면 발사) 또는 결과 두 단추 · 판돈 줄.
// 덮개 · 결과 단추는 축구 1:1 과 같은 부품(아이폰도 GamesSoccerCoverView · GamesSoccerResultRow 를 같이 쓴다). 판 그림은 혼자 판 탱크와 같은 붓.
// 화면 모델([TankDuelView])은 순수 값이다 — 시험이 스토어 상태 하나로 덮개 · 조작 · 결과를 잰다. 어두운 · 밝은 모드는 색 · 질감만 다르다.
package com.yehsung.aingcheck.ui.games.tankduel

import com.yehsung.aingcheck.ui.games.GamesRematchInviteBand
import com.yehsung.aingcheck.core.stores.games.requestRematch
import com.yehsung.aingcheck.core.stores.games.rematching
import com.yehsung.aingcheck.ui.games.duel.RESIGN_NOTICE_MS
import com.yehsung.aingcheck.ui.games.duel.DuelLeaveLayer
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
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
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWaitLevel
import com.yehsung.aingcheck.core.rules.minigame.tank.TankBoardGeometry
import com.yehsung.aingcheck.core.rules.minigame.tank.TankInput
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelOutcome
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.rooms.DuelRoomStore
import com.yehsung.aingcheck.core.stores.tank.TankArtKind
import com.yehsung.aingcheck.core.stores.tank.TankPhoneText
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelNoticeText
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelPhoneText
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelScene
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelScreen as DuelStage
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelStore
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelText
import com.yehsung.aingcheck.core.stores.tankduel.aim
import com.yehsung.aingcheck.core.stores.tankduel.curtainIsMine
import com.yehsung.aingcheck.core.stores.tankduel.curtainSeconds
import com.yehsung.aingcheck.core.stores.tankduel.pressFire
import com.yehsung.aingcheck.core.stores.tankduel.pressMine
import com.yehsung.aingcheck.core.stores.tankduel.pump
import com.yehsung.aingcheck.core.stores.tankduel.releaseHeldMoves
import com.yehsung.aingcheck.core.stores.tankduel.scene
import com.yehsung.aingcheck.core.stores.tankduel.screen
import com.yehsung.aingcheck.core.stores.tankduel.setMove
import com.yehsung.aingcheck.core.stores.tankduel.syncMoves
import com.yehsung.aingcheck.core.stores.tankduel.takesKeys
import com.yehsung.aingcheck.core.wire.games.TankDuelInviteRow
import com.yehsung.aingcheck.core.wire.games.TankDuelUserRow
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomGame
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.components.PortraitSubject
import com.yehsung.aingcheck.ui.components.RubyIcon
import com.yehsung.aingcheck.ui.components.rememberRubyArt
import com.yehsung.aingcheck.ui.games.bumpsoccer.BumpSoccerDuelView
import com.yehsung.aingcheck.ui.games.bumpsoccer.CoverView
import com.yehsung.aingcheck.ui.games.bumpsoccer.ResultButton
import com.yehsung.aingcheck.ui.games.gameBlockedDim
import com.yehsung.aingcheck.ui.games.gomoku.GameConfirmBox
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
import com.yehsung.aingcheck.ui.games.tank.TankArt
import com.yehsung.aingcheck.ui.games.tank.TankBlockedWhen
import com.yehsung.aingcheck.ui.games.tank.TankColors
import com.yehsung.aingcheck.ui.games.tank.TankLayout
import com.yehsung.aingcheck.ui.games.tank.TankPalette
import com.yehsung.aingcheck.ui.games.tank.TankStick
import com.yehsung.aingcheck.ui.games.tetris.GamesPortrait
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.ceil

/** 시험 · 도구가 찾는 탱크 1:1 꼬리표. */
object TankDuelTags {
    const val SCREEN = "tankDuel.screen"
    const val LOBBY = "tankDuel.lobby"
    const val PEOPLE = "tankDuel.people"
    const val RECORD = "tankDuel.record"
    const val CANCEL_OUTGOING = "tankDuel.cancelOutgoing"
    const val STAKE_COVER = "tankDuel.stakeCover"
    const val STAKE_SEND = "tankDuel.stakeSend"
    const val STAKE_CLOSE = "tankDuel.stakeClose"
    const val MATCH = "tankDuel.match"
    const val PEOPLE_ROW = "tankDuel.peopleRow"
    const val CANVAS = "tankDuel.canvas"
    const val POINT = "tankDuel.point"
    const val COUNTDOWN = "tankDuel.countdown"
    const val RESULT_CARD = "tankDuel.resultCard"
    const val CONTROLS = "tankDuel.controls"
    const val MOVE_STICK = "tankDuel.moveStick"
    const val AIM_STICK = "tankDuel.aimStick"
    const val MINE = "tankDuel.mine"
    const val RESIGN = "tankDuel.resign"
    const val RESIGN_SHEET = "tankDuel.resignSheet"
    const val RESIGN_CONFIRM = "tankDuel.resignConfirm"
    const val RESIGN_CANCEL = "tankDuel.resignCancel"
    const val REMATCH = "tankDuel.rematch"
    const val TO_LOBBY = "tankDuel.toLobby"
    const val FOOTER = "tankDuel.footer"

    fun challenge(userID: String): String = "tankDuel.challenge.$userID"
    fun accept(matchID: String): String = "tankDuel.accept.$matchID"
    fun decline(matchID: String): String = "tankDuel.decline.$matchID"
    fun inviteBlocked(matchID: String): String = "tankDuel.inviteBlocked.$matchID"
    fun stake(stake: Long): String = "tankDuel.stake.$stake"
}

/** 판 화면 치수(아이폰 GamesTankDuelLayout 과 같은 수). */
object TankDuelLayout {
    val sideMargin = 16.dp
    val topGap = 8.dp
    val peopleRowHeight = 56.dp
    val canvasGap = 10.dp
    val canvasRadius = 16.dp
    val controlGap = 12.dp
    val footerGap = 8.dp
    val footerHeight = 20.dp
    val faceSize = 40.dp
    /** 결과 두 단추 줄(축구 1:1 과 같은 높이 — 조작 띠 자리 위에 붙고 아래는 비운다). */
    val resultRowHeight = 58.dp
}

/**
 * 화면에 1:1 을 잇는 재료(폰 조립이 넣는다). [entryBlock] = 다른 대결 판이 흐르는 까닭 한 줄(신청 · 수락 단추가 꺼진다) ·
 * [rubyBalance] = 판돈 칸 · 수락 단추가 잔액을 본다. 판돈 덮개 대상 · 기권 확인은 화면 상태다(시스템 뒤로 가기가 기권 확인을 여는 길).
 */
class TankDuelFacts(
    val store: TankDuelStore,
    val entryBlock: () -> String? = { null },
    val rubyBalance: () -> Long? = { null },
    /** 1:1 대기방(아이폰 lobby 의 `GamesDuelRoomsSection(store: …duelRooms, game: .tankDuel)`). null 이면 방 절이 없다. */
    val duelRooms: DuelRoomStore? = null,
    /** 방장 신고 · 차단 길(대기방 절이 쓴다). */
    val messages: MessagesStore? = null,
    /** 판 사람 줄 내 얼굴(장착 캐릭터 — 모르면 아잉). */
    val myCharacterID: () -> String? = { null },
    val myUserID: () -> String? = { null },
) {
    var stakeTarget: TankDuelUserRow? by mutableStateOf(null)
    var confirmingResign: Boolean by mutableStateOf(false)

    /** 〔판 20〕 판 중 뒤로 → '판을 나갈까요?'(1:1 테트리스 · 길건너와 같은 물음). 서버에 닿지 않아도 나갈 수 있다. */
    var askingLeave: Boolean by mutableStateOf(false)

    /** 〔판 20〕 [기권]이 서버에 닿지 못한 까닭 한 줄(몇 초 뒤 걷힌다). */
    var resignNotice: String? by mutableStateOf(null)
        internal set

    /**
     * 손가락이 쥔 이동 비트(화면 방향). 코어가 키를 듣기 전(준비 기다림 · 느린 연결 · 결과 확인 중)에는 흐린 이동 막대도 손가락을 따라가 여기에만
     * 적고, 듣기 시작하면(3-2-1 첫 장) [resyncMoves] 가 코어에 누른다 — 12-22 입력 연결 검토 F1: 전에는 흐린 띠 덮개가 손가락을 먹어 이 길에 닿지 않았다.
     */
    var heldMoves: Int = 0
        private set

    /** 3-2-1 · 판(뒤로는 먼저 묻는다 — [back]). */
    val isLive: Boolean
        get() {
            if (store.match == null) return false
            val s = store.screen
            return s == DuelStage.countdown || s == DuelStage.playing
        }

    /**
     * 〔판 20〕 내 최종 점수를 보내고 결과만 기다린다 — 더 둘 것이 없어 [기권]이 없는 때다. 인터넷이 끊기면 이 화면이 이어지므로 뒤로 가기를 연다
     * (나가도 판은 그대로 — 닫기는 기권이 아니다).
     */
    val awaitsResult: Boolean get() = store.playedOut

    /** [신청] — 판돈이 [0] 하나뿐이면 바로 신청, 여럿이면 판돈 덮개(아이폰 challenge(_:)). */
    fun challenge(user: TankDuelUserRow) {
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

    /**
     * 〔판 20〕 뒤로 한 번(머리 단추 · 시스템 뒤로가 함께 쓴다). 덮개를 먼저 닫는다 · 3-2-1 · 판 중에는 '판을 나갈까요?'를 묻는다 · 그 밖(준비 · 느린 연결 ·
     * 결과 확인 중 · 결과 · 로비)은 나간다. 묻고 나가면 진다([leave]).
     */
    fun back(leave: () -> Unit, live: Boolean = isLive) {
        when {
            confirmingResign -> confirmingResign = false
            askingLeave -> askingLeave = false
            stakeTarget != null -> stakeTarget = null
            store.match != null && live && !awaitsResult -> askingLeave = true
            else -> leave()
        }
    }

    /** '판을 나갈까요?'의 [나가기] — 뒤에서 기권을 한 번 보내고 화면은 바로 떠난다(서버에 닿지 않아도). */
    fun leave(onLeft: () -> Unit) {
        askingLeave = false
        store.leaveMatch()
        onLeft()
    }

    fun resign() {
        confirmingResign = false
        resignNotice = null
        store.scope.launch {
            if (store.resign()) return@launch
            resignNotice = TankDuelText.checkConnection
            delay(RESIGN_NOTICE_MS)
            resignNotice = null
        }
    }

    /** 이동 막대 → 쥔 비트(아이폰 setTankDuelMoves). 놓음(0)은 언제나 건넨다. */
    fun setMoves(bits: Int) {
        heldMoves = bits
        if (bits == 0 || store.takesKeys) pushHeldMoves()
    }

    /** 쥔 이동을 코어에 다시 건넨다(키를 듣기 시작한 3-2-1 첫 장 — 아이폰 syncTankDuelMoves). 이미 같으면 코어가 아무것도 안 한다. */
    fun resyncMoves() {
        if (heldMoves != 0 && store.takesKeys) pushHeldMoves()
    }

    /**
     * 쥔 비트를 코어 걸쇠와 맞춘다 — 안 쥔 비트는 놓고(`syncMoves`) **쥔 비트는 누른다**(`setMove(bit, down = true)` — 맥 키보드와 같은 길).
     * 12-21 고장: `syncMoves` 는 안전망이라 놓기만 하고 새로 누르지 않는다(TankMoveLatch.sync) — 그것만 불러 판 17 · 18 폰 탱크 1:1 이 안 움직였다.
     * 이미 눌린 비트는 다시 누르지 않는다(매 장 resync 가 누른 차례를 흔들지 않게 — 막대 하나라 반대 방향이 함께 눌릴 일은 없다).
     */
    private fun pushHeldMoves() {
        val bits = heldMoves
        store.syncMoves(bits)
        if (bits == 0) return
        val pressed = store.latch.move.held
        for (bit in MOVE_BITS) if (bits and bit != 0 && bit !in pressed) store.setMove(bit, down = true)
    }

    private companion object {
        val MOVE_BITS = intArrayOf(TankInput.up, TankInput.down, TankInput.left, TankInput.right)
    }

    /** 앱 내림 · 창 초점 잃음 — 쥔 이동을 놓는다(놓음 소식이 안 올 수 있는 길). */
    fun releaseMoves() {
        heldMoves = 0
        store.releaseHeldMoves()
    }
}

/** 1:1 판 화면 한 장(아이폰 GamesTankDuelMatchModel.duel 과 같은 식) — 순수 값. */
data class TankDuelView(
    val left: Person,
    val right: Person,
    /** 사람 줄 점수(모르면 null → '—'). */
    val myScore: Long?,
    val theirScore: Long?,
    val scene: TankDuelScene,
    val controls: Controls,
    val footer: String?,
    val cover: BumpSoccerDuelView.Cover,
) {
    data class Person(val name: String, val isMe: Boolean, val userID: String? = null, val characterID: String? = null, val trouble: String? = null)

    sealed interface Controls {
        /** 조작 띠. [enabled] 거짓 = 흐리게(준비 · 느린 연결 · 결과 기다림 — 이동 막대는 손가락을 따라 쥔 값만 적고, 겨눔 · 지뢰는 막힌다). */
        data class Sticks(val enabled: Boolean) : Controls
        data class Result(val primary: String, val secondary: String, val unlocked: Boolean, val primaryEnabled: Boolean) : Controls
    }

    companion object {
        /** 1:1 한 장. 판이 없으면 null(로비). */
        fun of(store: TankDuelStore, now: Double, myName: String = TankDuelText.me, myUserID: String? = null, myCharacterID: String? = null): TankDuelView? {
            val match = store.match ?: return null
            val stage = store.screen(now)
            val scene = store.scene(now)
            var myTrouble: String? = null
            var theirTrouble: String? = null
            if ((stage == DuelStage.playing || stage == DuelStage.countdown) && store.waitLevel == LockstepWaitLevel.curtain) {
                if (store.curtainIsMine) myTrouble = TankDuelPhoneText.disconnected else theirTrouble = TankDuelPhoneText.disconnected
            } else if (stage == DuelStage.slowLink) {
                myTrouble = TankDuelPhoneText.slow
            }
            val left = Person(TankDuelPhoneText.nameWithDevice(myName, TankDuelPhoneText.myPlatform), isMe = true, userID = myUserID, characterID = myCharacterID, trouble = myTrouble)
            val right = Person(
                TankDuelPhoneText.nameWithDevice(match.opponentName, match.opponentPlatform), isMe = false,
                userID = match.opponentID.ifEmpty { null }, characterID = match.opponentCharacter, trouble = theirTrouble,
            )
            val controls: Controls = if (match.isFinished) {
                Controls.Result(
                    TankDuelPhoneText.rematch(match.stake), TankDuelText.backToLobby, store.resultUnlocked,
                    primaryEnabled = match.opponentID.isNotEmpty() && !match.otherDevice && !store.isWorking && store.outgoing == null,
                )
            } else {
                Controls.Sticks(store.takesKeys)
            }
            val cover: BumpSoccerDuelView.Cover = when (stage) {
                DuelStage.lobby, DuelStage.finished -> BumpSoccerDuelView.Cover.None
                DuelStage.waiting -> BumpSoccerDuelView.Cover.Waiting(
                    TankDuelText.waitingLine(match, store.awaitingResult), TankDuelText.waitingSubline(match, store.awaitingResult),
                )
                DuelStage.slowLink -> {
                    val slow = match.slowLink
                    val answered = when {
                        slow?.me == "no" || store.slowAnswer == false -> TankDuelText.slowQuit
                        slow?.me != null || store.slowAnswer != null -> TankDuelText.slowMineContinued
                        else -> null
                    }
                    val opponent = when (slow?.opponent) {
                        "ok" -> TankDuelText.slowOpponentContinued
                        "no" -> TankDuelText.slowOpponentQuit
                        else -> TankDuelText.slowOpponentPicking
                    }
                    val left = slow?.deadlineMs?.let { ceil((it - store.estimatedServerNowMs) / 1000.0).toInt() }
                    BumpSoccerDuelView.Cover.Slow(TankDuelText.slowRTTLine(slow?.rttMs ?: store.readyRTTMs), opponent, answered, left)
                }
                DuelStage.countdown, DuelStage.playing -> when {
                    store.waitLevel == LockstepWaitLevel.curtain ->
                        BumpSoccerDuelView.Cover.Curtain(store.curtainIsMine, store.curtainSeconds(now), "${store.myScore} : ${store.theirScore}")
                    store.playedOut -> BumpSoccerDuelView.Cover.ResultChecking
                    store.waitLevel == LockstepWaitLevel.hint -> BumpSoccerDuelView.Cover.Hint
                    else -> BumpSoccerDuelView.Cover.None
                }
            }
            val unknown = store.scoreUnknown
            val mine: Long? = if (unknown) null else if (match.isFinished) (match.myFinalGoals ?: store.myScore) else store.myScore
            val theirs: Long? = if (unknown) null else if (match.isFinished) (match.theirFinalGoals ?: store.theirScore) else store.theirScore
            return TankDuelView(left, right, mine, theirs, scene, controls, TankDuelPhoneText.stakeFooter(match.stake), cover)
        }

        /** 캔버스 읽는 말(아이폰 GamesTankDuelCanvas.accessibility). */
        fun accessibility(scene: TankDuelScene): String {
            val result = scene.result
            if (result != null) {
                val headline = result.headline ?: TankDuelNoticeText.headline(result.outcome)
                if (result.hidesScore || result.scoreUnknown) return headline
                return "$headline · 나 ${result.mine} 대 ${result.theirs}"
            }
            return "${TankDuelNoticeText.gameName} 판 · ${scene.clockText ?: ""}"
        }
    }
}

// MARK: - 화면 하나(로비 ↔ 판)

/**
 * 아잉 탱크 1:1 화면 하나. 판(또는 결과)이 있으면 판 화면이 자리를 갈아 낀다(아이폰 GamesTankDuelScreen — match 가 로비보다 앞선다).
 * [frameLoop] 거짓 = 프레임 시계를 돌리지 않는다(스냅숏 — 시험이 스토어를 직접 민다).
 */
@Composable
fun TankDuelPhoneScreen(
    facts: TankDuelFacts,
    art: TankArt,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    frameLoop: Boolean = true,
) {
    LaunchedEffect(art) {
        art.prepare()
        art.refreshIfNeeded()
    }
    val stakeTarget = facts.stakeTarget
    Box(modifier.fillMaxSize().background(AingTheme.colors.background).testTag(TankDuelTags.SCREEN)) {
        if (facts.store.match != null) {
            TankDuelMatchScreen(facts, art, onBack, frameLoop)
        } else {
            Column(Modifier.fillMaxSize()) {
                GamesHeaderBar(TankDuelNoticeText.gameName, onBack = onBack)
                TankDuelLobby(facts)
            }
        }
        if (stakeTarget != null && facts.store.match == null) TankDuelStakeCover(facts, stakeTarget)
    }
}

// MARK: - 로비

@Composable
internal fun TankDuelLobby(facts: TankDuelFacts) {
    val duel = facts.store
    val colors = AingTheme.colors
    val blocked = facts.entryBlock()
    var nowMs by remember { mutableStateOf(duel.estimatedServerNowMs) }
    LaunchedEffect(duel) {
        while (true) {
            nowMs = duel.estimatedServerNowMs
            delay(1_000)
        }
    }
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin).padding(bottom = 24.dp)
            .testTag(TankDuelTags.LOBBY),
    ) {
        // 맨 위 줄 = 규칙 한 줄(먼저 5점 · 90초 · 같으면 30초 더) — 판 안 시계 · 끝 사유와 같은 코어 글.
        Text(TankDuelText.tagline, style = MaterialTheme.typography.bodyMedium, color = colors.label2, modifier = Modifier.padding(top = 4.dp, start = 4.dp))
        duel.notice?.let { InlineNotice(it, Modifier.padding(top = 10.dp), NoticeKind.Info) }
        blocked?.let { InlineNotice(it, Modifier.padding(top = 10.dp), NoticeKind.Info) }
        if (duel.updateRequired) InlineNotice(TankDuelText.updateRequired, Modifier.padding(top = 10.dp), NoticeKind.Error)
        val incoming = duel.visibleInvites
        if (incoming.isNotEmpty()) {
            SectionHeader(TankDuelText.incomingHeading, Modifier.padding(top = 20.dp))
            for (row in incoming) {
                val affordable = facts.rubyBalance()?.let { it >= row.stake } ?: true
                val canAccept = blocked == null && !duel.isWorking && !duel.updateRequired && affordable
                InviteRow(row, nowMs, incoming = true, enabled = canAccept, isWorking = duel.isWorking, blockReason = duel.inviteBlockReason(row.matchId),
                    onPrimary = { duel.scope.launch { duel.respond(row.matchId, accept = true) } },
                    onSecondary = { duel.scope.launch { duel.respond(row.matchId, accept = false) } })
            }
        }
        duel.outgoing?.let { out ->
            SectionHeader(TankDuelText.outgoingHeading, Modifier.padding(top = 20.dp))
            InviteRow(out, nowMs, incoming = false, enabled = !duel.isWorking, isWorking = duel.isWorking,
                onPrimary = {}, onSecondary = { duel.scope.launch { duel.cancelChallenge() } })
        }
        // 1:1 대기방(아이폰과 같은 자리: 시간이 흐르는 신청 바로 아래 · 사람 목록 위). 방 문이 닫혀 있으면 절이 서지 않는다.
        com.yehsung.aingcheck.ui.games.rooms.GamesDuelRoomsSection(facts.duelRooms, DuelRoomGame.tankDuel, messages = facts.messages, flushHeader = true)
        SectionHeader(TankDuelText.peopleHeading, Modifier.padding(top = 20.dp))
        InsetGroup(Modifier.padding(top = 6.dp).testTag(TankDuelTags.PEOPLE)) {
            val users = duel.visibleUsers
            when {
                users.isEmpty() && duel.lobbyLoadFailed ->
                    LoadFailureRow(TankDuelText.checkConnection, isRetrying = duel.isWorking) { duel.scope.launch { duel.refreshLobby() } }
                users.isEmpty() -> Text(
                    TankDuelText.noPeople, style = MaterialTheme.typography.bodySmall, color = colors.label2,
                    modifier = Modifier.fillMaxWidth().padding(AingDimens.cardPadding),
                )
                else -> users.forEachIndexed { index, user ->
                    val enabled = user.canBeChallenged && blocked == null && duel.outgoing == null && !duel.isWorking && !duel.updateRequired && duel.match == null
                    val name = TankDuelText.displayName(user.displayName)
                    GroupRow(Modifier.gameBlockedDim(user.gameBlocked == true), dividerInset = if (index == users.size - 1) null else AingDimens.cardPadding + 36.dp + 12.dp, minHeight = 56.dp) {
                        PersonAvatar(name, user.id, 36.dp, working = user.isWorking == true, url = user.avatarUrl, characterHint = user.character)
                        Column(Modifier.weight(1f).padding(start = 12.dp).semantics(mergeDescendants = true) { }) {
                            Text(name, style = rowTitleStyle(), color = colors.label, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(TankDuelPhoneText.userStatus(user), style = rowSubtitleStyle(), color = colors.label2, maxLines = 1)
                        }
                        PillButton(
                            TankDuelText.challenge, kind = if (enabled) PillKind.Tinted else PillKind.Gray, size = PillSize.Sm, enabled = enabled,
                            modifier = Modifier.testTag(TankDuelTags.challenge(user.id)),
                        ) { facts.challenge(user) }
                    }
                }
            }
        }
        SectionHeader(TankDuelText.recordHeading, Modifier.padding(top = 20.dp))
        InsetGroup(Modifier.padding(top = 6.dp).testTag(TankDuelTags.RECORD)) {
            Column(Modifier.fillMaxWidth().padding(AingDimens.cardPadding), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                val me = duel.lobby?.me
                Text(
                    TankDuelText.record(me?.wins ?: 0, me?.losses ?: 0, me?.draws ?: 0),
                    style = rowTitleStyle().copy(fontWeight = FontWeight.SemiBold), color = colors.label,
                )
                Text(TankDuelPhoneText.howToHeading, style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold), color = colors.label2)
                for (line in TankDuelPhoneText.howTo) Text("· $line", style = rowSubtitleStyle(), color = colors.label2)
            }
        }
    }
}

/** 받은 신청(수락 · 거절) · 보낸 신청(취소) 한 장. 얼굴은 사진(목록이다). */
@Composable
private fun InviteRow(
    row: TankDuelInviteRow, nowMs: Double, incoming: Boolean, enabled: Boolean, isWorking: Boolean,
    onPrimary: () -> Unit, onSecondary: () -> Unit, blockReason: String? = null,
) {
    val colors = AingTheme.colors
    val peer = row.peer
    val name = TankDuelText.displayName(peer?.displayName)
    val left = (((row.expiresAtMs ?: nowMs) - nowMs) / 1000).toInt()
    InsetGroup(Modifier.padding(top = 6.dp)) {
        Row(Modifier.fillMaxWidth().padding(horizontal = AingDimens.cardPadding, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            PersonAvatar(name, peer?.id ?: row.matchId, 40.dp, url = peer?.avatarUrl, characterHint = peer?.character)
            Column(Modifier.weight(1f).padding(start = 12.dp, end = 6.dp).semantics(mergeDescendants = true) { }) {
                Text(TankDuelPhoneText.nameWithDevice(name, peer?.platform), style = rowTitleStyle(), color = colors.label, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(TankDuelPhoneText.inviteLine(row.stake, left), style = rowSubtitleStyle(), color = colors.label2)
                if (incoming && blockReason != null) {
                    Row(
                        Modifier.padding(top = 2.dp).testTag(TankDuelTags.inviteBlocked(row.matchId)),
                        horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically,
                    ) {
                        com.yehsung.aingcheck.ui.icons.AingIcon(com.yehsung.aingcheck.ui.icons.AppIcon.LockFill, contentDescription = null, size = 12.dp, tint = colors.label2)
                        Text(blockReason, style = rowSubtitleStyle(), color = colors.label2, maxLines = 2)
                    }
                }
            }
            if (incoming) {
                PillButton(TankDuelText.decline, kind = PillKind.Gray, size = PillSize.Sm, enabled = !isWorking,
                    modifier = Modifier.testTag(TankDuelTags.decline(row.matchId)), onClick = onSecondary)
                if (blockReason == null) {
                    Spacer(Modifier.width(8.dp))
                    PillButton(TankDuelText.accept, kind = if (enabled) PillKind.Filled else PillKind.Gray, size = PillSize.Sm, enabled = enabled,
                        modifier = Modifier.testTag(TankDuelTags.accept(row.matchId)), onClick = onPrimary)
                }
            } else {
                PillButton(TankDuelText.cancel, kind = PillKind.Gray, size = PillSize.Sm, enabled = enabled,
                    modifier = Modifier.testTag(TankDuelTags.CANCEL_OUTGOING), onClick = onSecondary)
            }
        }
    }
}

/** 판돈 덮개(아이폰 판돈 시트 — 불투명 카드가 아래에서 덮는다). 잔액이 모자라는 칸은 흐리다(서버도 막는다). */
@Composable
internal fun TankDuelStakeCover(facts: TankDuelFacts, target: TankDuelUserRow) {
    val colors = AingTheme.colors
    val duel = facts.store
    val balance = facts.rubyBalance()
    var selected by remember(target.id) { mutableStateOf<Long?>(null) }
    val ruby = rememberRubyArt(16f)
    Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.4f)).clickable(interactionSource = null, indication = null) { facts.stakeTarget = null }) {
        Column(
            Modifier.align(Alignment.BottomCenter).fillMaxWidth().clip(RoundedCornerShape(topStart = 20.dp, topEnd = 20.dp)).background(colors.background)
                .clickable(interactionSource = null, indication = null) { }.padding(AingDimens.sideMargin).testTag(TankDuelTags.STAKE_COVER),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(TankDuelText.stakeHeading, fontSize = 17.sp, fontWeight = FontWeight.Bold, color = colors.label)
                    Text(TankDuelText.displayName(target.displayName), style = rowSubtitleStyle(), color = colors.label2)
                }
                PillButton(TankDuelText.cancel, kind = PillKind.Gray, size = PillSize.Sm, modifier = Modifier.testTag(TankDuelTags.STAKE_CLOSE)) {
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
                            .semantics(mergeDescendants = true) { contentDescription = TankDuelPhoneText.stakeOption(stake) }
                            .testTag(TankDuelTags.stake(stake)),
                        contentAlignment = Alignment.Center,
                    ) {
                        if (stake <= 0) {
                            Text(TankDuelText.noStake, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = colors.label)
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
                TankDuelText.challenge, kind = PillKind.Filled, size = PillSize.Lg, fillsWidth = true,
                enabled = selected != null && facts.entryBlock() == null && !duel.isWorking, modifier = Modifier.testTag(TankDuelTags.STAKE_SEND),
            ) { selected?.let { facts.sendStake(it) } }
        }
    }
}

// MARK: - 판 화면

/**
 * 1:1 판 화면(머리 · 사람 줄 · 캔버스 + 덮개 · 조작 띠 · 아래 줄). [frameLoop] 거짓 = 프레임 시계를 돌리지 않는다(스냅숏).
 * 판 중(3-2-1 · 판)에는 머리 뒤로 가기를 숨긴다 — 나가는 길은 [기권] 하나(손가락으로 밀다 나가면 자리 비움이 된다).
 */
@Composable
internal fun TankDuelMatchScreen(facts: TankDuelFacts, art: TankArt, onBack: () -> Unit, frameLoop: Boolean) {
    val duel = facts.store
    val match = duel.match ?: return
    var frame by remember { mutableIntStateOf(0) }
    val live = facts.isLive
    if (frameLoop) {
        LaunchedEffect(match.id, live, match.isFinished) {
            if (match.isFinished) return@LaunchedEffect
            if (live) {
                while (true) withFrameNanos {
                    facts.resyncMoves()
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
    // 맞힘 햅틱 — 내가 맞힐 때 · 맞을 때 한 번씩, 확정 뒤에만(코어 `pointFlash` 는 확정 걸음에서만 선다).
    val haptics = LocalHapticFeedback.current
    val pointTick = duel.pointFlash?.tick
    LaunchedEffect(pointTick) { if (pointTick != null) haptics.performHapticFeedback(HapticFeedbackType.LongPress) }
    @Suppress("UNUSED_VARIABLE") val tick = frame // 판이 움직일 때마다 다시 그린다.
    val view = TankDuelView.of(duel, duel.uptime(), myUserID = facts.myUserID(), myCharacterID = facts.myCharacterID()) ?: return
    TankDuelMatchBody(view, facts, art, live, onBack)
}

/** 판 화면 몸(모델 한 장 → 머리 · 몸통 · 기권 확인). 시험이 손으로 만든 모델로도 그린다. */
@Composable
internal fun TankDuelMatchBody(view: TankDuelView, facts: TankDuelFacts, art: TankArt, live: Boolean, onBack: () -> Unit) {
    val duel = facts.store
    Box(Modifier.fillMaxSize().background(AingTheme.colors.background).testTag(TankDuelTags.MATCH)) {
        Column(Modifier.fillMaxSize()) {
            GamesHeaderBar(
                TankDuelNoticeText.gameName,
                // 〔판 20〕 판 중에도 뒤로가 있다(누르면 먼저 묻는다) — 전에는 인터넷이 끊기면 나갈 길이 [기권] 하나뿐이고 그마저 말없이 실패했다.
                onBack = { facts.back(onBack, live) },
                trailingWidth = null,
                trailing = if (!duel.canResign) null else ({
                    PillButton(
                        TankDuelText.resign, kind = PillKind.Destructive, size = PillSize.Sm, enabled = !duel.isWorking,
                        modifier = Modifier.testTag(TankDuelTags.RESIGN),
                    ) { facts.confirmingResign = true }
                }),
            )
            TankDuelColumn(view, facts, art)
        }
        // 〔판 22〕 결과를 보는 동안 온 신청 — 탱크는 신청 알림이 없어 여기 없으면 60초가 모르는 채 지난다. 조작 띠가 있던 빈자리(결과 단추 아래)에 선다.
        if (duel.match?.isFinished == true) {
            Column(Modifier.align(Alignment.BottomCenter).padding(horizontal = AingDimens.sideMargin).padding(bottom = 4.dp)) {
                var acted by remember(duel.match?.id) { mutableStateOf(false) }
                if (acted) duel.notice?.let { InlineNotice(it, Modifier.padding(bottom = 6.dp), NoticeKind.Info) }
                GamesRematchInviteBand(remember(duel) { duel.rematching() }, facts.entryBlock() != null, facts.rubyBalance(), compact = true) { acted = true }
            }
        }
        DuelLeaveLayer(facts.resignNotice, facts.askingLeave, stillLive = live && !facts.awaitsResult,
            onLeave = { facts.leave(onBack) }, onDismiss = { facts.askingLeave = false })
        if (facts.confirmingResign) {
            val stake = duel.match?.stake ?: 0
            GameConfirmBox(
                title = TankDuelPhoneText.resignTitle,
                message = if (stake > 0) TankDuelPhoneText.resignNote else TankDuelText.recordFootnote,
                confirmTitle = TankDuelText.resign,
                cancelTitle = TankDuelText.cancel,
                onConfirm = { facts.resign() },
                onCancel = { facts.confirmingResign = false },
                testTag = TankDuelTags.RESIGN_SHEET,
                confirmTag = TankDuelTags.RESIGN_CONFIRM,
                cancelTag = TankDuelTags.RESIGN_CANCEL,
            )
        }
    }
}

@Composable
private fun TankDuelColumn(view: TankDuelView, facts: TankDuelFacts, art: TankArt) {
    val duel = facts.store
    val colors = AingTheme.colors
    val palette = remember(colors.isDark, colors.accent, colors.working) { TankPalette(colors.isDark, colors.accent, colors.working) }
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val board = TankDuelBoardSize.of(maxWidth, maxHeight)
        Column(Modifier.fillMaxSize().padding(horizontal = TankDuelLayout.sideMargin)) {
            TankDuelPeopleRow(
                view.left, view.right, view.myScore, view.theirScore, clock = if (view.scene.result == null) view.scene.clockText else null,
                modifier = Modifier.padding(top = TankDuelLayout.topGap).height(TankDuelLayout.peopleRowHeight),
            )
            Box(
                Modifier.padding(top = TankDuelLayout.canvasGap).align(Alignment.CenterHorizontally).size(board.width, board.height)
                    .clip(RoundedCornerShape(TankDuelLayout.canvasRadius)).background(palette.floor),
            ) {
                TankDuelCanvas(view.scene, art, palette, board.width)
                CoverView(view.cover) { duel.answerSlowLink(it) }
            }
            Box(Modifier.padding(top = TankDuelLayout.controlGap).fillMaxWidth().height(TankLayout.controlsHeight)) {
                when (val c = view.controls) {
                    is TankDuelView.Controls.Sticks -> TankDuelControls(facts, palette, c.enabled, Modifier.fillMaxSize())
                    is TankDuelView.Controls.Result -> Row(
                        Modifier.fillMaxWidth().height(TankDuelLayout.resultRowHeight), horizontalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        ResultButton(c.primary, filled = true, enabled = c.unlocked && c.primaryEnabled && facts.entryBlock() == null, tag = TankDuelTags.REMATCH, modifier = Modifier.weight(1f)) {
                            duel.scope.launch { duel.rematching().requestRematch() }
                        }
                        ResultButton(c.secondary, filled = false, enabled = c.unlocked, tag = TankDuelTags.TO_LOBBY, modifier = Modifier.weight(1f)) {
                            duel.leaveResult()
                        }
                    }
                }
            }
            Box(Modifier.padding(top = TankDuelLayout.footerGap).fillMaxWidth().height(TankDuelLayout.footerHeight), contentAlignment = Alignment.CenterStart) {
                view.footer?.let {
                    Text(it, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = colors.label2, modifier = Modifier.testTag(TankDuelTags.FOOTER))
                }
            }
        }
    }
}

/**
 * 판 캔버스 크기. **폭이 정한다**(화면 폭 − 좌우 16 · 비율 292:248 — 아이폰과 같다). 다만 그 높이로는 사람 줄 · 조작 띠 · 아래 줄이 다 안 들어가는
 * 화면(큰 화면을 가로로 든 태블릿 — 최소 폭 600 이상은 세로로 묶지 않는다, RummyOrientationDriver)에서는 남는 높이가 판 높이를 정하고 폭은 비율대로
 * 줄여 가운데 둔다. 12-22 입력 연결 검토 3: 전에는 판이 남은 높이를 다 먹어 조작 띠가 0 높이로 눌려 막대 · 지뢰가 화면에 없었다.
 * 폰 세로는 폭이 정한 높이가 늘 들어가므로 전과 글자 그대로다(조작 띠 · 사람 줄 · 아래 줄은 크기가 정해져 있다). 두 모드 같은 자리.
 */
internal object TankDuelBoardSize {
    /** 판 밖 세로 몫 — 사람 줄 위 틈 · 사람 줄 · 판 위 틈 · 띠 위 틈 · 조작 띠 · 아래 줄 위 틈 · 아래 줄. */
    val chrome: Dp
        get() = TankDuelLayout.topGap + TankDuelLayout.peopleRowHeight + TankDuelLayout.canvasGap + TankDuelLayout.controlGap +
            TankLayout.controlsHeight + TankDuelLayout.footerGap + TankDuelLayout.footerHeight

    /** 머리 아래 판 화면 몸의 [maxWidth] × [maxHeight] → 판 크기(높이가 끝없으면 폭이 정한다). */
    fun of(maxWidth: Dp, maxHeight: Dp): DpSize {
        val width = (maxWidth - TankDuelLayout.sideMargin * 2).coerceAtLeast(0.dp)
        val byWidth = width * (TankDuelCanvasGeometry.LOGICAL_H / TankDuelCanvasGeometry.LOGICAL_W)
        if (maxHeight == Dp.Infinity || byWidth + chrome <= maxHeight) return DpSize(width, byWidth)
        val height = (maxHeight - chrome).coerceAtLeast(0.dp)
        return DpSize(height * (TankDuelCanvasGeometry.LOGICAL_W / TankDuelCanvasGeometry.LOGICAL_H), height)
    }
}

/** 사람 줄 — [얼굴 · 이름 | 점수 · 시계 | 이름 · 얼굴]. 판 안 색 점으로 탱크와 잇는다. 연결 문제가 있을 때만 이름 밑 둘째 줄. */
@Composable
private fun TankDuelPeopleRow(
    left: TankDuelView.Person, right: TankDuelView.Person, myScore: Long?, theirScore: Long?, clock: String?, modifier: Modifier,
) {
    val colors = AingTheme.colors
    @Composable
    fun label(person: TankDuelView.Person, ink: Color, alignEnd: Boolean, mod: Modifier) {
        Column(mod, horizontalAlignment = if (alignEnd) Alignment.End else Alignment.Start, verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                if (!alignEnd) Box(Modifier.size(8.dp).clip(CircleShape).background(ink))
                Text(person.name, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = colors.label, maxLines = 1, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false))
                if (alignEnd) Box(Modifier.size(8.dp).clip(CircleShape).background(ink))
            }
            person.trouble?.let { t ->
                Text(t, fontSize = 11.sp, fontWeight = FontWeight.Bold, color = if (t == TankDuelPhoneText.slow) colors.pending else colors.danger,
                    textAlign = if (alignEnd) TextAlign.End else TextAlign.Start)
            }
        }
    }
    @Composable
    fun face(person: TankDuelView.Person) {
        GamesPortrait(
            person.characterID, CharacterMood.Plain, TankDuelLayout.faceSize, userID = person.userID,
            subject = if (person.isMe) PortraitSubject.MINE else PortraitSubject.OPPONENT,
        )
    }
    Row(
        modifier.fillMaxWidth().testTag(TankDuelTags.PEOPLE_ROW).semantics(mergeDescendants = true) { },
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        face(left)
        label(left, TankColors.meHull, alignEnd = false, Modifier.weight(1f))
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(1.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(myScore?.toString() ?: TankDuelText.unknownScore, fontSize = 22.sp, fontWeight = FontWeight.Black, color = TankColors.meHull)
                Text(":", fontSize = 22.sp, fontWeight = FontWeight.Black, color = colors.label2)
                Text(theirScore?.toString() ?: TankDuelText.unknownScore, fontSize = 22.sp, fontWeight = FontWeight.Black, color = TankColors.shellEn)
            }
            Text(clock ?: " ", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = colors.label2)
        }
        label(right, TankColors.shellEn, alignEnd = true, Modifier.weight(1f))
        face(right)
    }
}

/** 판 캔버스 — 논리 판(292 × 248)을 폭에 맞춰 키운다. 판 위 글(점수 띠 · 3-2-1 · 결과 카드)은 누름을 받지 않는다. */
@Composable
private fun TankDuelCanvas(scene: TankDuelScene, art: TankArt, palette: TankPalette, width: Dp) {
    val k = width / TankDuelCanvasGeometry.LOGICAL_W
    Box(
        Modifier.fillMaxSize().clearAndSetSemantics {
            contentDescription = TankDuelView.accessibility(scene)
            testTag = TankDuelTags.CANVAS
        },
    ) {
        Canvas(Modifier.fillMaxSize()) {
            art.installedCount
            val picture = scene.picture ?: return@Canvas
            TankDuelPainter(picture, palette, { kind: TankArtKind -> art[kind] }).draw(this)
        }
        val result = scene.result
        if (result == null) {
            scene.pointText?.let { point ->
                Box(
                    Modifier.align(Alignment.TopCenter).padding(top = k * 4f).height(k * 22f).clip(CircleShape)
                        .background(TankColors.meHull.copy(alpha = 0.9f)).padding(horizontal = k * 10f).testTag(TankDuelTags.POINT),
                    contentAlignment = Alignment.Center,
                ) { Text(point, fontSize = logicalSp(11f, k), fontWeight = FontWeight.Bold, color = Color.White) }
            }
            scene.countdownDigit?.let { digit ->
                Text(
                    "$digit", fontSize = logicalSp(64f, k), fontWeight = FontWeight.Black, color = Color.White,
                    modifier = Modifier.align(Alignment.Center).testTag(TankDuelTags.COUNTDOWN),
                )
            }
        } else {
            TankDuelResultCard(result, k)
        }
    }
}

/** 결과 카드(판 가운데 — 논리pt). 이김/짐/비김(또는 무효) · 점수 · 까닭 · 아랫줄. */
@Composable
private fun TankDuelResultCard(result: TankDuelScene.Result, k: Dp) {
    val ink = when {
        result.headline != null -> Color(0xFF94ADCC)
        result.outcome == TankDuelOutcome.win -> Color(0xFF59E0A1)
        result.outcome == TankDuelOutcome.loss -> Color(0xFFFF7375)
        else -> Color(0xFF94ADCC)
    }
    val shape = RoundedCornerShape(k * 14f)
    Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.42f)).testTag(TankDuelTags.RESULT_CARD), contentAlignment = Alignment.Center) {
        Column(
            Modifier.widthIn(max = k * 230f).clip(shape).background(Color(0xF51F2142), shape).border(1.dp, ink.copy(alpha = 0.6f), shape)
                .padding(horizontal = k * 16f, vertical = k * 12f),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(k * 5f),
        ) {
            Text(result.headline ?: TankDuelNoticeText.headline(result.outcome), fontSize = logicalSp(20f, k), fontWeight = FontWeight.Black, color = ink)
            if (!result.hidesScore) {
                Text(
                    if (result.scoreUnknown) TankDuelText.unknownScore else "${result.mine} : ${result.theirs}",
                    fontSize = logicalSp(24f, k), fontWeight = FontWeight.Black, color = Color.White,
                )
            }
            if (result.reason.isNotEmpty()) {
                Text(result.reason, fontSize = logicalSp(11f, k), fontWeight = FontWeight.SemiBold, color = Color.White.copy(alpha = 0.88f), textAlign = TextAlign.Center)
            }
            Text(result.footnote, fontSize = logicalSp(9.5f, k), color = Color.White.copy(alpha = 0.65f), textAlign = TextAlign.Center)
        }
    }
}

/** 논리 pt → 글자 크기(판과 같이 커지고 시스템 글자 배율은 따르지 않는다 — 혼자 판 탱크와 같은 뜻). */
@Composable
private fun logicalSp(pt: Float, k: Dp) = with(androidx.compose.ui.platform.LocalDensity.current) { (k * pt).toSp() / fontScale }

/**
 * 조작 띠 — 혼자 판 탱크와 같은 모양 · 같은 손짓(왼쪽 이동 막대 · 가운데 지뢰 · 오른쪽 겨눔 막대 — 떼면 발사).
 * 겨눔: 25% 밖으로 끌면 그 방향으로 포탑을 돌리고, 떼는 순간 발사. 끌지 않은 톡도 지금 포탑으로 발사. 밖에 나갔다 가운데로 돌아와 떼면 취소.
 * [enabled] 거짓이면 흐리다(준비 · 느린 연결 · 결과 기다림 — 아이폰 opacity 0.45). 이때 **이동 막대는 손가락을 그대로 받는다** — 쥔 비트는
 * [TankDuelFacts.setMoves] 가 화면에만 적고 3-2-1 첫 장에 [TankDuelFacts.resyncMoves] 가 코어에 누른다(엄지를 올려 둔 채 판이 열려도 간다 —
 * 12-22 입력 연결 검토 F1). 겨눔 막대 · 지뢰 단추만 덮개로 막는다(코어도 [takesKeys] 로 쏘기 · 지뢰를 버린다).
 */
@Composable
private fun TankDuelControls(facts: TankDuelFacts, palette: TankPalette, enabled: Boolean, modifier: Modifier) {
    val duel = facts.store
    val shape = RoundedCornerShape(14.dp)
    var aimWentOut by remember { mutableStateOf(false) }
    Box(
        modifier.testTag(TankDuelTags.CONTROLS)
            .then(if (enabled) Modifier else Modifier.alpha(0.45f))
            .clip(shape).background(palette.panel, shape).border(1.dp, palette.panelStroke, shape)
            .padding(horizontal = 6.dp)
            .semantics { contentDescription = TankPhoneText.controlsHint },
    ) {
        Row(Modifier.fillMaxSize(), verticalAlignment = Alignment.CenterVertically) {
            // 이동 막대는 흐려도 손가락을 받는다(위 머리말) — 덮지 않는다.
            TankStick(
                TankDuelTags.MOVE_STICK, TankPhoneText.moveStick, TankColors.meHull, palette,
                onMove = { dx, dy, r -> facts.setMoves(TankBoardGeometry.stickMoveBits(dx, dy, r)) },
                onEnd = { _, _, _ -> facts.setMoves(0) },
            )
            Spacer(Modifier.weight(1f).widthIn(min = 8.dp))
            TankBlockedWhen(!enabled) { TankDuelMineButton(palette) { duel.pressMine() } }
            Spacer(Modifier.weight(1f).widthIn(min = 8.dp))
            TankBlockedWhen(!enabled) {
                TankStick(
                    TankDuelTags.AIM_STICK, TankPhoneText.aimStick, TankColors.shellEn, palette,
                    onMove = { dx, dy, r ->
                        val k = TankBoardGeometry.stickAim(dx, dy, r)
                        if (k != null) {
                            aimWentOut = true
                            duel.aim(k)
                        }
                    },
                    onEnd = { dx, dy, r ->
                        val k = TankBoardGeometry.stickAim(dx, dy, r)
                        if (k != null) duel.aim(k)
                        if (k != null || !aimWentOut) duel.pressFire()
                        aimWentOut = false
                    },
                )
            }
        }
    }
}

/** 지뢰 단추(56 — 빨강 원 · 크림 고리 · 가운데 점, 아래 '지뢰') — 누르는 순간. */
@Composable
private fun TankDuelMineButton(palette: TankPalette, onPress: () -> Unit) {
    var pressed by remember { mutableStateOf(false) }
    // 손짓 고리는 처음 한 번만 선다 — 늘 지금 콜백으로(12-22 입력 연결 검토 ⑤).
    val currentOnPress by rememberUpdatedState(onPress)
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Box(
            Modifier.size(TankLayout.mine).scale(if (pressed) 0.94f else 1f).clip(CircleShape)
                .testTag(TankDuelTags.MINE)
                .semantics {
                    contentDescription = TankPhoneText.mineButton
                    role = Role.Button
                    onClick { currentOnPress(); true }
                }
                .pointerInput(Unit) {
                    awaitEachGesture {
                        val down = awaitFirstDown(requireUnconsumed = false)
                        pressed = true
                        currentOnPress()
                        down.consume()
                        try {
                            while (true) {
                                val event = awaitPointerEvent()
                                val change = event.changes.firstOrNull { it.id == down.id } ?: break
                                if (!change.pressed) break
                            }
                        } finally {
                            pressed = false
                        }
                    }
                },
        ) {
            Canvas(Modifier.fillMaxSize()) {
                val r = size.minDimension / 2
                drawCircle(TankColors.mine.copy(alpha = if (pressed) 1f else 0.88f), r)
                drawCircle(TankColors.cream, r - 3.dp.toPx() - 1.5.dp.toPx(), style = Stroke(3.dp.toPx()))
                drawCircle(TankColors.cream, 5.dp.toPx())
            }
        }
        Text(TankPhoneText.mineButton, style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Bold), color = palette.subtext)
    }
}
