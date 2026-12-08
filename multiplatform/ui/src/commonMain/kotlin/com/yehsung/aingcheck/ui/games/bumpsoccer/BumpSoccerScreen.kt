// 원본: 아이폰 Sources/CheckMobileKit/Games/GamesSoccerScreen.swift · GamesSoccerStage.swift(ios-soccer-1206 작업 중) · 시안 .claude/minigames-1206/soccer/mock-phone.png
//
// 아잉 박치기 축구 폰 화면(안드로이드 — 연습 + 1:1). 1:1 몫(로비 칸 · 판돈 덮개 · 판 · 결과)은 BumpSoccerDuelScreen.kt — 판이 있으면 그 화면이 이 자리를 갈아 낀다.
//   문(서버 `bump_soccer_android_min_build`)이 닫혔거나 1:1 재료가 없으면 로비의 1:1 칸은 '1:1 · 곧 열려요' 한 줄(입구 없음)이다.
//   로비: 머리 [‹ 게임 · 아잉 박치기 축구] · 규칙 한 줄 · 1:1 자리('1:1' · '곧 열려요') · 컴퓨터와 연습(세기 셋 = 하늘 셋 · 잠금 줄 · [연습 시작]) · 하는 법.
//   판: 머리 [‹ 게임 · 제목 · 일시정지/이어하기] · 사람 줄 · 캔버스(292:302) · 단추 넷(◀ ▶ 누르고 있기 · 점프 · 차기 닿는 순간) 또는 결과 두 단추 ·
//       아래 줄('연습 · 기록 없음' · [그만하기]).
// 어두운 · 밝은 모드는 색 · 질감만 다르고 요소 · 위치 · 순서 · 글은 같다(대표 상시 규칙 — 판 캔버스 안은 시안 색 고정).
package com.yehsung.aingcheck.ui.games.bumpsoccer

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerBackdrop
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerPracticeLevel
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerButton
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerLock
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerNoticeText
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPhoneText
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPracticeModel
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPracticeRun
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPracticeText
import com.yehsung.aingcheck.ui.games.bumpsoccer.BumpSoccerPainter.paintSoccer
import com.yehsung.aingcheck.ui.games.minigame.canvasFont
import com.yehsung.aingcheck.ui.games.minigame.kit.GamesHeaderBar
import com.yehsung.aingcheck.ui.games.minigame.kit.InsetGroup
import com.yehsung.aingcheck.ui.games.minigame.kit.PillButton
import com.yehsung.aingcheck.ui.games.minigame.kit.PillKind
import com.yehsung.aingcheck.ui.games.minigame.kit.PillSize
import com.yehsung.aingcheck.ui.games.minigame.kit.SectionHeader
import com.yehsung.aingcheck.ui.games.minigame.kit.rowSubtitleStyle
import com.yehsung.aingcheck.ui.games.minigame.kit.rowTitleStyle
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.delay

/** 시험 · 도구가 찾는 꼬리표. */
object BumpSoccerTags {
    const val LOBBY = "bumpSoccer.lobby"
    const val START = "bumpSoccer.practiceStart"
    const val LOCK = "bumpSoccer.lock"
    const val CANVAS = "bumpSoccer.canvas"
    const val PAUSE = "bumpSoccer.pause"
    const val QUIT = "bumpSoccer.quit"
    const val AGAIN = "bumpSoccer.again"
    const val TO_LOBBY = "bumpSoccer.toLobby"
    const val RESUME = "bumpSoccer.resume"
    const val CARD = "games.hub.bumpSoccer"

    fun level(level: BumpSoccerPracticeLevel): String = "bumpSoccer.level.${level.rawValue}"

    fun button(button: BumpSoccerButton): String = "bumpSoccer.button.${button.name}"
}

/** 화면 치수(아이폰 GamesSoccerLayout 과 같은 값). */
object BumpSoccerLayout {
    val sideMargin = 16.dp
    val topGap = 4.dp
    val peopleRowHeight = 52.dp
    val canvasGap = 8.dp
    val buttonGap = 12.dp
    val buttonRowHeight = 58.dp
    val footerGap = 14.dp
    val footerHeight = 34.dp
    val moveButtonWidth = 64.dp
    val actionButtonWidth = 78.dp
    val buttonRadius = 16.dp
    val canvasRadius = 18.dp
}

/**
 * 박치기 축구 화면 하나(로비 ↔ 연습 판). [frameLoop] 거짓 = 프레임 시계를 돌리지 않는다(스냅숏 — 시험이 판을 직접 민다).
 * [me] = 미니게임 공통 옆모습(없으면 벡터 아잉). [deviceName] = 내 칸 이름 옆 기기 글자.
 */
@Composable
fun BumpSoccerScreen(
    model: BumpSoccerPracticeModel,
    art: BumpSoccerArt,
    me: ImageBitmap?,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    myName: String = BumpSoccerPracticeText.meShort,
    deviceName: String = "안드로이드",
    frameLoop: Boolean = true,
    duel: BumpSoccerDuelFacts? = null,
) {
    LaunchedEffect(art) {
        art.prepare()
        art.refreshIfNeeded()
    }
    val run = model.run
    val stakeTarget = duel?.stakeTarget
    Box(modifier.fillMaxSize().background(AingTheme.colors.background)) {
    Column(Modifier.fillMaxSize()) {
        if (duel != null && duel.store.match != null) {
            // 1:1 판 · 결과가 있으면 그 화면이 자리를 갈아 낀다(아이폰 GamesSoccerScreen — match 가 연습보다 앞선다).
            BumpSoccerDuelMatchScreen(duel, art, me, onBack, frameLoop)
        } else if (run == null) {
            GamesHeaderBar(BumpSoccerPhoneText.title, onBack = onBack)
            BumpSoccerLobby(model, duel?.takeIf { it.entryVisible() })
        } else {
            val phase = model.phase
            GamesHeaderBar(
                BumpSoccerPhoneText.title,
                onBack = {
                    model.quit()
                    onBack()
                },
                trailingWidth = null,
                trailing = if (phase == BumpSoccerPracticeModel.Phase.finished) null else ({
                    PillButton(
                        if (phase == BumpSoccerPracticeModel.Phase.paused) BumpSoccerPracticeText.resume else BumpSoccerPhoneText.pause,
                        kind = PillKind.Plain, size = PillSize.Sm, modifier = Modifier.testTag(BumpSoccerTags.PAUSE),
                    ) { model.togglePause() }
                }),
            )
            BumpSoccerPlay(model, run, art, me, myName, deviceName, frameLoop)
        }
    }
    if (stakeTarget != null && duel.store.match == null) BumpSoccerStakeCover(duel, stakeTarget)
    }
}

// MARK: - 로비

@Composable
private fun BumpSoccerLobby(model: BumpSoccerPracticeModel, duel: BumpSoccerDuelFacts?) {
    val colors = AingTheme.colors
    val lock = model.lockReason()
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin).padding(bottom = 24.dp)
            .testTag(BumpSoccerTags.LOBBY),
    ) {
        // 맨 위 줄 = 규칙 한 줄(아이폰 GamesSoccerScreen 머리 줄 `BumpSoccerDuelText.tagline` 과 같은 글 · 같은 자리). 게임 탭 카드 부제
        // '1:1 대결 · 컴퓨터와 연습도 돼요'는 카드에만 쓴다 — 1:1 이 아직 '곧 열려요'인 이 화면 위에 두면 바로 아래 줄과 말이 어긋난다(12-07 검토).
        Text(BumpSoccerPracticeText.lobbyRules, style = MaterialTheme.typography.bodyMedium, color = colors.label2, modifier = Modifier.padding(top = 4.dp, start = 4.dp))
        if (duel != null) {
            BumpSoccerDuelLobbyTop(duel)
        } else {
            InsetGroup(Modifier.padding(top = 12.dp).testTag(BumpSoccerDuelTags.SOON)) {
                Row(Modifier.fillMaxWidth().padding(horizontal = AingDimens.cardPadding, vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(BumpSoccerNoticeText.duelChip, style = rowTitleStyle(), color = colors.label, modifier = Modifier.width(36.dp))
                    Text(BumpSoccerPracticeText.duelSoon, style = rowSubtitleStyle(), color = colors.label2)
                }
            }
        }
        SectionHeader(BumpSoccerPhoneText.practiceHeading, Modifier.padding(top = 20.dp))
        InsetGroup(Modifier.padding(top = 6.dp)) {
            Column(Modifier.padding(AingDimens.cardPadding), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(BumpSoccerPracticeText.lobbyLine, style = rowSubtitleStyle(), color = colors.label2)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (level in BumpSoccerPracticeLevel.entries) {
                        val chosen = model.level == level
                        val shape = RoundedCornerShape(12.dp)
                        Column(
                            Modifier.weight(1f).height(52.dp).clip(shape).background(if (chosen) colors.accentTint else colors.fill, shape)
                                .border(1.5.dp, if (chosen) colors.accent else Color.Transparent, shape)
                                .clickable(role = Role.Button, onClickLabel = BumpSoccerPhoneText.levelOption(level)) { model.choose(level) }
                                .semantics(mergeDescendants = true) { contentDescription = BumpSoccerPhoneText.levelOption(level) }
                                .testTag(BumpSoccerTags.level(level)),
                            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center,
                        ) {
                            Text(BumpSoccerNoticeText.levelName(level), style = rowTitleStyle().copy(fontWeight = FontWeight.Bold), color = colors.label)
                            Text(BumpSoccerPracticeText.skyName(level), style = MaterialTheme.typography.labelSmall, color = colors.label2)
                        }
                    }
                }
                if (lock != null) {
                    Row(Modifier.testTag(BumpSoccerTags.LOCK), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        AingIcon(AppIcon.LockFill, contentDescription = null, size = 14.dp, tint = colors.label2)
                        Text(lock, style = MaterialTheme.typography.bodySmall, color = colors.label2)
                    }
                }
                PillButton(
                    BumpSoccerPhoneText.practiceStart, kind = PillKind.Filled, size = PillSize.Lg, fillsWidth = true, enabled = lock == null,
                    modifier = Modifier.testTag(BumpSoccerTags.START),
                ) { model.start() }
            }
        }
        if (duel != null) {
            BumpSoccerDuelLobbyBottom(duel)
        } else {
            SectionHeader(BumpSoccerPhoneText.howToHeading, Modifier.padding(top = 20.dp))
            InsetGroup(Modifier.padding(top = 6.dp)) {
                Column(Modifier.padding(AingDimens.cardPadding), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    for (line in BumpSoccerPhoneText.howTo) Text("· $line", style = rowSubtitleStyle(), color = colors.label2)
                }
            }
        }
    }
}

// MARK: - 판

@Composable
private fun BumpSoccerPlay(
    model: BumpSoccerPracticeModel,
    run: BumpSoccerPracticeRun,
    art: BumpSoccerArt,
    me: ImageBitmap?,
    myName: String,
    deviceName: String,
    frameLoop: Boolean,
) {
    val phase = model.phase
    val running = model.runsFrameLoop
    if (frameLoop) {
        LaunchedEffect(run, running) {
            while (running && model.runsFrameLoop) withFrameNanos { model.frame(it) }
        }
    }
    val finished = phase == BumpSoccerPracticeModel.Phase.finished
    LaunchedEffect(run, finished) {
        if (finished && !model.resultUnlocked) {
            delay(BumpSoccerPracticeModel.RESULT_LOCK_MILLIS)
            model.unlockResult()
        }
    }
    val haptics = LocalHapticFeedback.current
    val goalSerial = model.goalSerial
    LaunchedEffect(goalSerial) { if (goalSerial > 0) haptics.performHapticFeedback(HapticFeedbackType.LongPress) }
    @Suppress("UNUSED_VARIABLE") val version = model.version // 판이 움직일 때마다 다시 그린다.
    val scene = BumpSoccerScene.of(run, paused = phase == BumpSoccerPracticeModel.Phase.paused)
    val sprites = art.sprites(BumpSoccerBackdrop.practice(run.level))
    val players = BumpSoccerPlayers(me)
    val measurer = rememberTextMeasurer()
    val font = canvasFont()
    val colors = AingTheme.colors
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val width = maxWidth - BumpSoccerLayout.sideMargin * 2
        val height = width * (BumpSoccerPainter.LOGICAL_H / BumpSoccerPainter.LOGICAL_W)
        Column(Modifier.fillMaxSize().padding(horizontal = BumpSoccerLayout.sideMargin)) {
            PeopleRow(
                left = "$myName · $deviceName", right = BumpSoccerPhoneText.cpuLine(run.level),
                modifier = Modifier.padding(top = BumpSoccerLayout.topGap).height(BumpSoccerLayout.peopleRowHeight),
            )
            Box(
                Modifier.padding(top = BumpSoccerLayout.canvasGap).size(width, height).clip(RoundedCornerShape(BumpSoccerLayout.canvasRadius)),
            ) {
                Canvas(
                    Modifier.fillMaxSize().testTag(BumpSoccerTags.CANVAS)
                        .semantics { contentDescription = "판 · 나 ${scene.myGoals} 대 ${scene.theirGoals} · ${scene.clockText}" },
                ) {
                    with(BumpSoccerPainter) { paintSoccer(scene, sprites, players, BumpSoccerPainter.Pen(measurer, font)) }
                }
                if (phase == BumpSoccerPracticeModel.Phase.paused) PausedCover { model.resume() }
            }
            Box(Modifier.padding(top = BumpSoccerLayout.buttonGap).fillMaxWidth().height(BumpSoccerLayout.buttonRowHeight)) {
                if (finished) {
                    ResultRow(model.resultUnlocked, onAgain = { model.again() }, onLobby = { model.toLobby() })
                } else {
                    ButtonRow(enabled = phase == BumpSoccerPracticeModel.Phase.playing) { b, pressed -> model.setButton(b, pressed) }
                }
            }
            Row(
                Modifier.padding(top = BumpSoccerLayout.footerGap).fillMaxWidth().height(BumpSoccerLayout.footerHeight),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(BumpSoccerPracticeText.headerChip, style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold), color = colors.label2,
                    modifier = Modifier.weight(1f))
                PillButton(BumpSoccerPracticeText.quit, kind = PillKind.Gray, size = PillSize.Sm, modifier = Modifier.testTag(BumpSoccerTags.QUIT)) { model.quit() }
            }
        }
    }
}

@Composable
private fun PeopleRow(left: String, right: String, modifier: Modifier) {
    val colors = AingTheme.colors
    Row(modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Box(Modifier.size(10.dp).clip(CircleShape).background(BumpSoccerInk.me))
        Text(left, style = rowTitleStyle(), color = colors.label, maxLines = 1)
        Spacer(Modifier.weight(1f))
        Text(right, style = rowTitleStyle(), color = colors.label, maxLines = 1)
        Box(Modifier.size(10.dp).clip(CircleShape).background(BumpSoccerInk.opponent))
    }
}

/** 단추 넷 — ◀ ▶ 는 누르고 있는 동안, 점프 · 차기는 닿는 순간 한 번. 손가락이 취소되면 놓음이 간다(눌린 채 남지 않는다). */
@Composable
internal fun ButtonRow(enabled: Boolean, onChange: (BumpSoccerButton, Boolean) -> Unit) {
    Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        PadButton(BumpSoccerButton.left, BumpSoccerLayout.moveButtonWidth, enabled, onChange)
        PadButton(BumpSoccerButton.right, BumpSoccerLayout.moveButtonWidth, enabled, onChange)
        Spacer(Modifier.weight(1f))
        PadButton(BumpSoccerButton.jump, BumpSoccerLayout.actionButtonWidth, enabled, onChange)
        PadButton(BumpSoccerButton.kick, BumpSoccerLayout.actionButtonWidth, enabled, onChange)
    }
}

@Composable
private fun PadButton(button: BumpSoccerButton, width: androidx.compose.ui.unit.Dp, enabled: Boolean, onChange: (BumpSoccerButton, Boolean) -> Unit) {
    val colors = AingTheme.colors
    var down by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(BumpSoccerLayout.buttonRadius)
    val name = when (button) {
        BumpSoccerButton.left -> BumpSoccerPhoneText.moveLeft
        BumpSoccerButton.right -> BumpSoccerPhoneText.moveRight
        BumpSoccerButton.jump -> BumpSoccerPhoneText.jump
        BumpSoccerButton.kick -> BumpSoccerPhoneText.kick
    }
    Box(
        Modifier.width(width).fillMaxHeight().scale(if (down) 0.96f else 1f).alpha(if (enabled) 1f else 0.45f)
            .clip(shape).background(if (down) colors.surface2 else colors.surface, shape).border(0.8.dp, colors.separator, shape)
            .pointerInput(enabled) {
                if (!enabled) return@pointerInput
                awaitEachGesture {
                    awaitFirstDown(requireUnconsumed = false)
                    down = true
                    onChange(button, true)
                    // 누른 채 단추가 꺼지면(정지 · 3-2-1 · 결과 — pointerInput 이 다시 시작된다) 이 코루틴은 취소된다. 그때도 눌린 모양 ·
                    // 눌림을 놓는다(안 그러면 이어하기 뒤에도 단추가 눌린 모양으로 남는다).
                    try {
                        waitForUpOrCancellation()
                    } finally {
                        down = false
                        onChange(button, false)
                    }
                }
            }
            // 꼬리표는 clearAndSetSemantics 앞에 — 뒤(안쪽)에 두면 지워져 시험 · 도구가 단추를 못 찾는다.
            .testTag(BumpSoccerTags.button(button))
            .clearAndSetSemantics {
                contentDescription = name
                role = Role.Button
                onClick {
                    onChange(button, true)
                    onChange(button, false)
                    true
                }
            },
        contentAlignment = Alignment.Center,
    ) {
        when (button) {
            BumpSoccerButton.left, BumpSoccerButton.right -> Text(
                if (button == BumpSoccerButton.left) "◀" else "▶", fontSize = 20.sp, fontWeight = FontWeight.Bold, color = colors.label,
            )
            BumpSoccerButton.jump, BumpSoccerButton.kick -> Text(
                if (button == BumpSoccerButton.jump) BumpSoccerPhoneText.jump else BumpSoccerPhoneText.kick,
                fontSize = 17.sp, fontWeight = FontWeight.Bold, color = colors.label,
            )
        }
    }
}

/** 결과 뒤 두 단추(뜬 뒤 1초는 누름을 받지 않는다 — RULES §2.7). */
@Composable
private fun ResultRow(unlocked: Boolean, onAgain: () -> Unit, onLobby: () -> Unit) {
    Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        ResultButton(BumpSoccerPracticeText.again, filled = true, enabled = unlocked, tag = BumpSoccerTags.AGAIN, modifier = Modifier.weight(1f), onClick = onAgain)
        ResultButton(BumpSoccerPracticeText.toLobby, filled = false, enabled = unlocked, tag = BumpSoccerTags.TO_LOBBY, modifier = Modifier.weight(1f), onClick = onLobby)
    }
}

@Composable
internal fun ResultButton(title: String, filled: Boolean, enabled: Boolean, tag: String, modifier: Modifier, onClick: () -> Unit) {
    val colors = AingTheme.colors
    val shape = RoundedCornerShape(BumpSoccerLayout.buttonRadius)
    Box(
        modifier.fillMaxHeight().alpha(if (enabled) 1f else 0.5f).clip(shape).background(if (filled) colors.accentFill else colors.fill, shape)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick).testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Text(title, fontSize = 16.sp, fontWeight = FontWeight.Bold, color = if (filled) colors.onAccentFill else colors.label, maxLines = 1)
    }
}

/** 정지 가림막(불투명에 가깝게 — 멈춘 판을 보며 단추를 누르지 않게). */
@Composable
private fun PausedCover(onResume: () -> Unit) {
    val colors = AingTheme.colors
    Box(Modifier.fillMaxSize().background(colors.background.copy(alpha = 0.96f)), contentAlignment = Alignment.Center) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(Modifier.size(40.dp).clip(CircleShape).background(colors.accentTint), contentAlignment = Alignment.Center) {
                AingIcon(AppIcon.PauseFill, contentDescription = null, size = 18.dp, tint = colors.accent)
            }
            Text(BumpSoccerPracticeText.pausedTitle, fontSize = 18.sp, fontWeight = FontWeight.Bold, color = colors.label)
            Text(BumpSoccerPhoneText.pausedHint, fontSize = 13.sp, color = colors.label2)
            PillButton(BumpSoccerPracticeText.resume, kind = PillKind.Filled, size = PillSize.Md, modifier = Modifier.padding(top = 4.dp).testTag(BumpSoccerTags.RESUME), onClick = onResume)
        }
    }
}

// MARK: - 게임 탭 카드 그림

/** 게임 탭 1:1 카드 썸네일(60) — 해질녘 판 한 조각(벡터). */
@Composable
fun BumpSoccerTabThumbnail(me: ImageBitmap? = null) {
    val measurer = rememberTextMeasurer()
    val font = canvasFont()
    val scene = remember {
        BumpSoccerScene(
            backdrop = BumpSoccerBackdrop.dusk,
            pose = com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPose(146.0, 70.0, 118.0, 18.0, 186.0, 18.0),
        )
    }
    // 판 가운데 아래쪽만 크게(논리 판 x 86~206 · y 168~292) — 머리 띠 · 골대는 잘려 나간다.
    // 다른 카드 썸네일과 같은 판(60 · 둥글기 20% — GamesHubArt Thumbnail).
    Box(Modifier.size(60.dp).clip(RoundedCornerShape(percent = 20)).clearAndSetSemantics { }) {
        Canvas(
            Modifier.wrapContentSize(Alignment.TopStart, unbounded = true).requiredSize(146.dp, 151.dp).offset((-43).dp, (-84).dp),
        ) {
            with(BumpSoccerPainter) { paintSoccer(scene, BumpSoccerSprites.vector, BumpSoccerPlayers(me), BumpSoccerPainter.Pen(measurer, font)) }
        }
    }
}

/** 카드 잠금 한 줄 표지(잠김). */
@Composable
fun BumpSoccerLockBadge(reason: String) {
    val colors = AingTheme.colors
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        AingIcon(AppIcon.LockFill, contentDescription = null, size = 12.dp, tint = colors.label2)
        Text("${BumpSoccerLock.badge} · $reason", style = rowSubtitleStyle(), color = colors.label2, maxLines = 2)
    }
}
