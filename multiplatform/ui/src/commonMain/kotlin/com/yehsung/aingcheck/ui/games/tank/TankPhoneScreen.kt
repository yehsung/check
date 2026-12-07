// 원본: Sources/check/MiniGameTank.swift(시작 · 결과 카드 · 정지 · 상태 칸 글) @ feat/tank-1206 c486406c · 설계서 tank/SPEC-v0.1.md §6 · §7.2~7.3 · §8.1~8.4
//   · 꼴은 박치기 축구 안드로이드 BumpSoccerScreen(00dadc8e) · 조작 띠는 GamesMiniGameScreen TetrisControls 를 본으로.
//
// 아잉 탱크 폰 화면(안드로이드 혼자 판).
//   머리 [‹ 게임 · 아잉 탱크 · 일시정지/이어하기] · 캔버스(292:302 — 위 띠 · 판 · 아래 띠) · 조작 띠(캔버스 밖 아래 132: 이동 막대 104 · 지뢰 56 · 겨눔 막대 104) ·
//   그 아래 스크롤(내 기록 · 하는 법). 시작 카드 · 결과 카드 · 정지 카드 · 3-2-1 은 캔버스 위에 얹는다.
// 상금 줄은 없다(§8.4 — 탱크는 상금 없음, 거짓 안내 방지). 어두운 · 밝은 모드는 색 · 질감만 다르고 요소 · 위치 · 순서 · 글은 같다.
package com.yehsung.aingcheck.ui.games.tank

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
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
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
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
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.minigame.tank.TankResultText
import com.yehsung.aingcheck.core.rules.minigame.tank.TankScoreText
import com.yehsung.aingcheck.core.rules.minigame.tank.TankStartChoice
import com.yehsung.aingcheck.core.stores.tank.TankHaptic
import com.yehsung.aingcheck.core.stores.tank.TankPhoneText
import com.yehsung.aingcheck.core.stores.tank.TankPlayModel
import com.yehsung.aingcheck.ui.games.minigame.canvasFont
import com.yehsung.aingcheck.ui.games.minigame.kit.GamesHeaderBar
import com.yehsung.aingcheck.ui.games.minigame.kit.InsetGroup
import com.yehsung.aingcheck.ui.games.minigame.kit.PillButton
import com.yehsung.aingcheck.ui.games.minigame.kit.PillKind
import com.yehsung.aingcheck.ui.games.minigame.kit.PillSize
import com.yehsung.aingcheck.ui.games.minigame.kit.SectionHeader
import com.yehsung.aingcheck.ui.games.minigame.kit.rowSubtitleStyle
import com.yehsung.aingcheck.ui.games.minigame.kit.rowTitleStyle
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlin.math.ceil
import kotlin.math.hypot

/** 시험 · 도구가 찾는 꼬리표. */
object TankTags {
    const val SCREEN = "tank.screen"
    const val CANVAS = "tank.canvas"
    const val PAUSE = "tank.pause"
    const val START_CARD = "tank.startCard"
    const val RESULT_CARD = "tank.resultCard"
    const val PAUSE_CARD = "tank.pauseCard"
    const val COUNTDOWN = "tank.countdown"
    const val FROM_START = "tank.fromStart"
    const val FROM_CHECKPOINT = "tank.fromCheckpoint"
    const val RESUME = "tank.resume"
    const val QUIT = "tank.quit"
    const val CONTROLS = "tank.controls"
    const val MOVE_STICK = "tank.moveStick"
    const val AIM_STICK = "tank.aimStick"
    const val MINE = "tank.mine"
    const val RECORDS = "tank.records"
    const val CARD = "games.hub.tank"
}

/** 화면 치수(§2.2 · §7.2). */
object TankLayout {
    val sideMargin = 16.dp
    val canvasRadius = 14.dp
    val controlsHeight = 132.dp
    val stick = 104.dp
    val mine = 56.dp
}

/**
 * 아잉 탱크 화면 하나. [frameLoop] 거짓 = 프레임 시계를 돌리지 않는다(스냅숏 — 시험이 판을 직접 민다).
 */
@Composable
fun TankPhoneScreen(
    model: TankPlayModel,
    art: TankArt,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    frameLoop: Boolean = true,
) {
    LaunchedEffect(art) {
        art.prepare()
        art.refreshIfNeeded()
    }
    LaunchedEffect(model) { model.refreshAccount() }
    val phase = model.phase
    val active = model.isActive
    if (frameLoop) TankFrameLoop(model, phase == TankPlayModel.Phase.playing || phase == TankPlayModel.Phase.countdown)
    TankHaptics(model)
    Column(modifier.fillMaxSize().background(AingTheme.colors.background).testTag(TankTags.SCREEN)) {
        GamesHeaderBar(
            TankPhoneText.title,
            onBack = {
                model.quit()
                onBack()
            },
            trailingWidth = null,
            trailing = if (!active) null else ({
                PillButton(
                    if (phase == TankPlayModel.Phase.paused) TankPhoneText.resume else TankPhoneText.pause,
                    kind = PillKind.Plain, size = PillSize.Sm, modifier = Modifier.testTag(TankTags.PAUSE),
                ) { model.togglePause() }
            }),
        )
        BoxWithConstraints(Modifier.fillMaxWidth().padding(horizontal = TankLayout.sideMargin)) {
            val w = maxWidth
            val h = w * (TankCanvasGeometry.LOGICAL_H / TankCanvasGeometry.LOGICAL_W)
            TankBoard(model, art, Modifier.size(w, h))
        }
        TankControls(model, Modifier.fillMaxWidth().padding(horizontal = TankLayout.sideMargin).height(TankLayout.controlsHeight))
        TankRecords(model, Modifier.weight(1f))
    }
}

@Composable
private fun TankFrameLoop(model: TankPlayModel, running: Boolean) {
    LaunchedEffect(model, running) {
        if (!running) return@LaunchedEffect
        var last = -1L
        while (true) {
            withFrameNanos { now ->
                val dt = if (last < 0) 0.0 else (now - last) / 1_000_000_000.0
                last = now
                model.frame(dt)
            }
        }
    }
}

@Composable
private fun TankHaptics(model: TankPlayModel) {
    val haptics = LocalHapticFeedback.current
    val serial = model.hapticSerial
    LaunchedEffect(serial) {
        if (serial == 0L) return@LaunchedEffect
        when (model.haptic) {
            TankHaptic.fire, TankHaptic.hit -> haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
            TankHaptic.clear, TankHaptic.over -> haptics.performHapticFeedback(HapticFeedbackType.LongPress)
            null -> Unit
        }
    }
}

// MARK: 판(캔버스 + 얹는 카드)

@Composable
private fun TankBoard(model: TankPlayModel, art: TankArt, modifier: Modifier) {
    val colors = AingTheme.colors
    val palette = remember(colors.isDark) { TankPalette(colors.isDark) }
    val measurer = rememberTextMeasurer()
    val font = canvasFont()
    val phase = model.phase
    val blocked = model.lockReason()
    Box(
        modifier.clip(RoundedCornerShape(TankLayout.canvasRadius))
            .testTag(TankTags.CANVAS)
            .pointerInput(model) {
                // 판을 톡 = 시작 · 다시(놀이 중에는 아무것도 안 함 — §7.2). 카드 단추는 자기 누름을 먼저 먹는다.
                awaitEachGesture {
                    awaitFirstDown(requireUnconsumed = true)
                    model.tapBoard()
                }
            }
            .semantics { contentDescription = TankPhoneText.controlsHint },
    ) {
        Canvas(Modifier.fillMaxSize()) {
            model.revision
            art.installedCount
            TankPainter(model.screen, palette, { art[it] }, measurer, font).draw(this)
        }
        when (phase) {
            TankPlayModel.Phase.ready -> TankCard(
                TankTags.START_CARD, TankPhoneText.title, TankPhoneText.howToPlay, false, blocked,
                model.checkpoint, onPick = { model.start(it) },
            )
            TankPlayModel.Phase.result -> {
                val score = model.screen.engine.score
                TankCard(
                    TankTags.RESULT_CARD, TankResultText.title(score), TankResultText.subtitle(score, model.screen.bestAtStart),
                    TankResultText.isRecord(score, model.screen.bestAtStart), blocked, model.checkpoint, onPick = { model.start(it) },
                )
            }
            TankPlayModel.Phase.paused -> TankPauseCard(model)
            TankPlayModel.Phase.countdown -> Text(
                "${ceil(model.countdownLeft).toInt().coerceAtLeast(1)}",
                Modifier.align(Alignment.Center).testTag(TankTags.COUNTDOWN),
                style = MaterialTheme.typography.displayLarge.copy(fontWeight = FontWeight.Black), color = palette.text,
            )
            TankPlayModel.Phase.playing -> Unit
        }
    }
}

/** 시작 · 결과 카드(§6 — 공용 카드 틀: 제목 · 부제 · [처음부터] [N번째 판부터] — 열린 자리가 있을 때만 둘째, 기본은 이어하기). */
@Composable
private fun TankCardFrame(tag: String, content: @Composable () -> Unit) {
    val colors = AingTheme.colors
    val shape = RoundedCornerShape(18.dp)
    Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = if (colors.isDark) 0.28f else 0.10f)), contentAlignment = Alignment.Center) {
        Column(
            Modifier.widthIn(max = 280.dp).padding(horizontal = 20.dp).clip(shape).background(colors.surface, shape)
                .border(1.dp, colors.separator, shape).padding(horizontal = 18.dp, vertical = 16.dp).testTag(tag),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) { content() }
    }
}

@Composable
private fun TankCard(
    tag: String,
    title: String,
    subtitle: String,
    record: Boolean,
    blocked: String?,
    checkpoint: Int,
    onPick: (TankStartChoice.Button) -> Unit,
) {
    val colors = AingTheme.colors
    TankCardFrame(tag) {
        Text(title, style = MaterialTheme.typography.titleLarge.copy(fontWeight = FontWeight.Bold), color = colors.label, textAlign = TextAlign.Center)
        Text(subtitle, style = rowSubtitleStyle(), color = if (record) colors.working else colors.label2, textAlign = TextAlign.Center)
        if (blocked != null) Text(blocked, style = rowSubtitleStyle(), color = colors.label2, textAlign = TextAlign.Center)
        Row(Modifier.padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            val open = TankStartChoice.checkpoint(checkpoint)
            PillButton(
                TankStartChoice.fromStartTitle, Modifier.testTag(TankTags.FROM_START),
                kind = if (open > 1) PillKind.Tinted else PillKind.Filled, size = PillSize.Sm, enabled = blocked == null,
            ) { onPick(TankStartChoice.Button.FROM_START) }
            if (open > 1) {
                PillButton(
                    TankStartChoice.checkpointTitle(open), Modifier.testTag(TankTags.FROM_CHECKPOINT),
                    kind = PillKind.Filled, size = PillSize.Sm, enabled = blocked == null,
                ) { onPick(TankStartChoice.Button.FROM_CHECKPOINT) }
            }
        }
    }
}

@Composable
private fun TankPauseCard(model: TankPlayModel) {
    val colors = AingTheme.colors
    TankCardFrame(TankTags.PAUSE_CARD) {
        Text(TankPhoneText.pauseTitle, style = MaterialTheme.typography.titleLarge.copy(fontWeight = FontWeight.Bold), color = colors.label)
        Text(TankPhoneText.pauseSubtitle, style = rowSubtitleStyle(), color = colors.label2, textAlign = TextAlign.Center)
        Row(Modifier.padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            PillButton(TankPhoneText.quit, Modifier.testTag(TankTags.QUIT), kind = PillKind.Tinted, size = PillSize.Sm) { model.quit() }
            PillButton(TankPhoneText.resume, Modifier.testTag(TankTags.RESUME), kind = PillKind.Filled, size = PillSize.Sm) { model.resume() }
        }
    }
}

// MARK: 조작 띠(§7.2 — 이동 막대 · 지뢰 단추 · 겨눔 막대. 서로 다른 뷰의 제스처라 동시에 눌린다)

@Composable
private fun TankControls(model: TankPlayModel, modifier: Modifier) {
    val usable = model.phase == TankPlayModel.Phase.playing
    Box(
        modifier.testTag(TankTags.CONTROLS)
            .then(if (usable) Modifier else Modifier.alpha(0.35f)),
    ) {
        Row(Modifier.fillMaxSize(), verticalAlignment = Alignment.CenterVertically) {
            TankStick(
                TankTags.MOVE_STICK, TankPhoneText.moveStick, armed = model.moveBits != 0,
                onMove = { dx, dy, r -> model.moveStick(dx, dy, r) }, onEnd = { _, _, _ -> model.moveStickEnd() },
            )
            Spacer(Modifier.weight(1f))
            TankMineButton(model)
            Spacer(Modifier.weight(1f))
            TankStick(
                TankTags.AIM_STICK, TankPhoneText.aimStick, armed = model.aimOut,
                onMove = { dx, dy, r -> model.aimStick(dx, dy, r) }, onEnd = { dx, dy, r -> model.aimStickEnd(dx, dy, r) },
            )
        }
        if (!usable) {
            // 시작 · 결과 · 정지 중에는 띠가 죽어 있다(막대 · 단추로는 판을 켜지 않는다 — 판을 켜는 길은 판 톡 하나).
            Box(Modifier.matchParentSize().clearAndSetSemantics { }.pointerInput(Unit) { awaitEachGesture { awaitFirstDown(requireUnconsumed = false).consume() } })
        }
    }
}

/** 막대 하나 — 가운데에서 민 거리(px)와 반지름(px)을 모델에 넘긴다. 눌림은 접촉 하나에 묶는다(끝이 안 와도 다음 접촉은 새로 시작). */
@Composable
private fun TankStick(tag: String, label: String, armed: Boolean, onMove: (Double, Double, Double) -> Unit, onEnd: (Double, Double, Double) -> Unit) {
    val colors = AingTheme.colors
    var knob by remember { mutableStateOf(Offset.Zero) }
    Box(
        Modifier.size(TankLayout.stick).clip(CircleShape).background(colors.accentTint, CircleShape)
            .border(1.5.dp, if (armed) colors.accent else colors.separator, CircleShape)
            .testTag(tag)
            .semantics { contentDescription = label }
            .pointerInput(Unit) {
                awaitEachGesture {
                    val down = awaitFirstDown(requireUnconsumed = false)
                    val center = Offset(size.width / 2f, size.height / 2f)
                    val radius = size.width / 2.0
                    fun send(p: Offset, end: Boolean) {
                        var d = p - center
                        val len = hypot(d.x.toDouble(), d.y.toDouble())
                        if (len > radius) d = d * (radius / len).toFloat()
                        knob = if (end) Offset.Zero else d
                        if (end) onEnd(d.x.toDouble(), d.y.toDouble(), radius) else onMove(d.x.toDouble(), d.y.toDouble(), radius)
                    }
                    send(down.position, end = false)
                    down.consume()
                    var lastPos = down.position
                    try {
                        while (true) {
                            val event = awaitPointerEvent()
                            val change = event.changes.firstOrNull { it.id == down.id } ?: break
                            if (!change.pressed) {
                                lastPos = change.position
                                break
                            }
                            lastPos = change.position
                            change.consume()
                            send(lastPos, end = false)
                        }
                    } finally {
                        send(lastPos, end = true)
                    }
                }
            },
        contentAlignment = Alignment.Center,
    ) {
        Canvas(Modifier.fillMaxSize()) {
            drawCircle(colors.accent.copy(alpha = 0.10f), size.minDimension * 0.30f)
            drawCircle(colors.accent.copy(alpha = if (armed) 0.85f else 0.55f), size.minDimension * 0.20f, center + knob)
        }
    }
}

/** 지뢰 단추 — 누르는 순간(테트리스 firesOnTouchDown 꼴). */
@Composable
private fun TankMineButton(model: TankPlayModel) {
    val colors = AingTheme.colors
    var pressed by remember { mutableStateOf(false) }
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Box(
            Modifier.size(TankLayout.mine).clip(CircleShape).background(colors.accentTint, CircleShape)
                .alpha(if (pressed) 0.7f else 1f)
                .testTag(TankTags.MINE)
                .semantics {
                    contentDescription = TankPhoneText.mineButton
                    role = Role.Button
                    onClick { model.mineButton(); true }
                }
                .pointerInput(model) {
                    awaitEachGesture {
                        val down = awaitFirstDown(requireUnconsumed = false)
                        pressed = true
                        model.mineButton()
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
            contentAlignment = Alignment.Center,
        ) {
            Canvas(Modifier.size(26.dp)) {
                drawCircle(TankColors.mine)
                drawCircle(TankColors.cream, size.minDimension * 0.42f, style = androidx.compose.ui.graphics.drawscope.Stroke(size.minDimension * 0.08f))
                drawCircle(TankColors.cream, size.minDimension * 0.14f)
            }
        }
        Text(TankPhoneText.mineButton, style = MaterialTheme.typography.labelSmall, color = colors.label2)
    }
}

// MARK: 아래 스크롤(내 기록 · 하는 법 — 상금 줄 없음 §8.4)

@Composable
private fun TankRecords(model: TankPlayModel, modifier: Modifier) {
    val colors = AingTheme.colors
    Column(
        modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin).padding(top = 4.dp, bottom = 24.dp)
            .testTag(TankTags.RECORDS),
    ) {
        SectionHeader(TankPhoneText.recordHeading)
        InsetGroup(Modifier.padding(top = 6.dp)) {
            RecordRow(TankPhoneText.bestTitle, if (model.best > 0) TankScoreText.score(model.best) else TankPhoneText.noRecord)
            RecordRow(
                TankPhoneText.checkpointTitle,
                if (model.checkpoint > 1) TankStartChoice.checkpointTitle(model.checkpoint) else TankStartChoice.fromStartTitle,
            )
        }
        SectionHeader(TankPhoneText.howHeading, Modifier.padding(top = 16.dp))
        InsetGroup(Modifier.padding(top = 6.dp)) {
            Column(Modifier.padding(AingDimens.cardPadding), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                for (line in listOf(TankPhoneText.howMove, TankPhoneText.howAim, TankPhoneText.howMine)) {
                    Text(line, style = rowSubtitleStyle(), color = colors.label2)
                }
            }
        }
    }
}

@Composable
private fun RecordRow(title: String, value: String) {
    val colors = AingTheme.colors
    Row(Modifier.fillMaxWidth().padding(horizontal = AingDimens.cardPadding, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(title, style = rowTitleStyle(), color = colors.label, modifier = Modifier.weight(1f))
        Text(value, style = rowSubtitleStyle(), color = colors.label2)
    }
}

/** 게임 탭 카드 썸네일(60 · 둥글기 20% — 다른 카드와 같은 판). */
@Composable
fun TankTabThumbnail() {
    val dark = AingTheme.colors.isDark
    Box(Modifier.size(60.dp).clip(RoundedCornerShape(percent = 20)).clearAndSetSemantics { }) {
        Canvas(Modifier.fillMaxSize()) { drawTankThumbnail(dark) }
    }
}
