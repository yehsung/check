// 원본: 아이폰 Sources/CheckMobileKit/Games/GamesSoccerStage.swift(GamesSoccerCoverView · GamesSoccerResultRow — 아이폰도 두 게임이 같이 쓴다) — Android
//
// 두 화면을 맞추는 1:1 판이 같이 쓰는 부품 둘: 캔버스 위 덮개([DuelCoverView])와 결과 단추([DuelResultButton]). 게임을 모른다 — 글과 값만 받는다.
package com.yehsung.aingcheck.ui.games.duel

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.stores.games.DuelCoverText
import com.yehsung.aingcheck.ui.theme.AingTheme

/** 덮개의 꼬리표(시험 · 도구). */
object DuelCoverTags {
    const val COVER_WAITING = "duel.cover.waiting"
    const val COVER_SLOW = "duel.cover.slow"
    const val COVER_CURTAIN = "duel.cover.curtain"
    const val SLOW_CONTINUE = "duel.cover.slowContinue"
    const val SLOW_QUIT = "duel.cover.slowQuit"
}

/** 판 위에 덮는 것 — 순수 값(시험이 스토어 상태 하나로 잰다). */
sealed interface DuelCover {
    data object None : DuelCover
    data class Waiting(val line: String, val subline: String?) : DuelCover
    data class Slow(val rtt: String?, val opponent: String, val answered: String?, val deadlineSeconds: Int?) : DuelCover
    data class Curtain(val mine: Boolean, val seconds: Int, val score: String) : DuelCover
    data object Hint : DuelCover
    data object ResultChecking : DuelCover
}

/** 덮개 색(판 안이라 어두운 · 밝은 모드가 같다). */
private object DuelCoverInk {
    val me = Color(0xFFBAA3FF)
    val navy = Color(0xFF1E2142)
    val dim = Color(0xFF191A33)
    val win = Color(0xFF59E0A1)
}

private val DUEL_RESULT_BUTTON_RADIUS = 16.dp

/** 캔버스 위 덮개(아이폰 GamesSoccerCoverView) — 준비 기다림 · 느린 연결 · 두 화면 같이 멈춤 · 잠깐 · 결과 확인. 판 안 색은 시안 고정. */
@Composable
internal fun DuelCoverView(cover: DuelCover, onSlowAnswer: (Boolean) -> Unit) {
    val colors = AingTheme.colors
    when (cover) {
        DuelCover.None -> Unit
        is DuelCover.Waiting -> Box(
            Modifier.fillMaxSize().background(DuelCoverInk.dim.copy(alpha = 0.55f)).testTag(DuelCoverTags.COVER_WAITING),
            contentAlignment = Alignment.Center,
        ) {
            Column(
                Modifier.padding(horizontal = 20.dp).clip(RoundedCornerShape(14.dp)).background(DuelCoverInk.navy.copy(alpha = 0.92f))
                    .border(1.dp, DuelCoverInk.me.copy(alpha = 0.5f), RoundedCornerShape(14.dp)).padding(horizontal = 20.dp, vertical = 16.dp),
                horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Spinner()
                Text(cover.line, fontSize = 15.sp, fontWeight = FontWeight.Bold, color = Color.White, textAlign = TextAlign.Center)
                cover.subline?.let { Text(it, fontSize = 12.sp, color = Color.White.copy(alpha = 0.72f), textAlign = TextAlign.Center) }
            }
        }
        is DuelCover.Slow -> Box(
            Modifier.fillMaxSize().background(DuelCoverInk.dim.copy(alpha = 0.6f)).testTag(DuelCoverTags.COVER_SLOW),
            contentAlignment = Alignment.Center,
        ) {
            Column(
                Modifier.padding(horizontal = 16.dp).clip(RoundedCornerShape(14.dp)).background(DuelCoverInk.navy.copy(alpha = 0.95f))
                    .border(1.dp, colors.pending.copy(alpha = 0.6f), RoundedCornerShape(14.dp)).padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(9.dp),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Box(Modifier.size(12.dp).clip(CircleShape).background(colors.pending))
                    Text(DuelCoverText.slowTitle, fontSize = 17.sp, fontWeight = FontWeight.Black, color = Color.White, modifier = Modifier.weight(1f))
                    cover.rtt?.let { Text(it, fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = Color.White.copy(alpha = 0.65f)) }
                }
                Text(DuelCoverText.slowBody, fontSize = 13.sp, fontWeight = FontWeight.Medium, color = Color.White.copy(alpha = 0.85f))
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(DuelCoverText.opponentHeading, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold, color = Color.White.copy(alpha = 0.6f))
                    Text(cover.opponent, fontSize = 12.sp, fontWeight = FontWeight.Bold,
                        color = if (cover.opponent == DuelCoverText.slowOpponentContinued) DuelCoverInk.win else Color.White.copy(alpha = 0.85f))
                }
                if (cover.answered != null) {
                    Box(Modifier.fillMaxWidth().height(40.dp), contentAlignment = Alignment.Center) {
                        Text(cover.answered, fontSize = 13.sp, fontWeight = FontWeight.Bold, color = DuelCoverInk.me)
                    }
                } else {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        SlowButton(DuelCoverText.slowQuit, prominent = false, tag = DuelCoverTags.SLOW_QUIT, modifier = Modifier.weight(1f)) { onSlowAnswer(false) }
                        SlowButton(DuelCoverText.slowContinue, prominent = true, tag = DuelCoverTags.SLOW_CONTINUE, modifier = Modifier.weight(1f)) { onSlowAnswer(true) }
                    }
                }
                cover.deadlineSeconds?.let { Text(DuelCoverText.slowDeadline(it), fontSize = 11.5.sp, color = Color.White.copy(alpha = 0.6f)) }
            }
        }
        is DuelCover.Curtain -> Box(
            Modifier.fillMaxSize().background(colors.background.copy(alpha = 0.94f)).testTag(DuelCoverTags.COVER_CURTAIN),
            contentAlignment = Alignment.Center,
        ) {
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Box(Modifier.size(38.dp).clip(CircleShape).background(colors.pendingTint), contentAlignment = Alignment.Center) {
                    Text(if (cover.mine) "!" else "…", fontSize = 18.sp, fontWeight = FontWeight.Black, color = colors.pending)
                }
                if (cover.seconds > 0) {
                    Text(DuelCoverText.curtainTitle(cover.mine), fontSize = 15.sp, fontWeight = FontWeight.Bold, color = colors.label)
                    Text("${cover.seconds}", fontSize = 36.sp, fontWeight = FontWeight.Black, color = colors.pending)
                    Text(DuelCoverText.curtainBudget, fontSize = 12.sp, color = colors.label2)
                } else {
                    Text(DuelCoverText.judging, fontSize = 16.sp, fontWeight = FontWeight.Bold, color = colors.label)
                }
                Text(cover.score, fontSize = 19.sp, fontWeight = FontWeight.Black, color = colors.label2)
            }
        }
        DuelCover.Hint -> Box(Modifier.fillMaxSize().padding(top = 56.dp), contentAlignment = Alignment.TopCenter) {
            CoverPill(DuelCoverText.curtainHint, 11.5f)
        }
        DuelCover.ResultChecking -> Box(Modifier.fillMaxSize().padding(bottom = 28.dp), contentAlignment = Alignment.BottomCenter) {
            CoverPill(DuelCoverText.resultChecking, 13f)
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
        modifier.height(40.dp).clip(shape).background(if (prominent) DuelCoverInk.me.copy(alpha = 0.9f) else Color.White.copy(alpha = 0.12f), shape)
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

/** 결과 단추 하나(뜬 뒤 1초는 누름을 받지 않는다 — [enabled]). */
@Composable
internal fun DuelResultButton(title: String, filled: Boolean, enabled: Boolean, tag: String, modifier: Modifier, onClick: () -> Unit) {
    val colors = AingTheme.colors
    val shape = RoundedCornerShape(DUEL_RESULT_BUTTON_RADIUS)
    Box(
        modifier.fillMaxHeight().alpha(if (enabled) 1f else 0.5f).clip(shape).background(if (filled) colors.accentFill else colors.fill, shape)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick).testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Text(title, fontSize = 16.sp, fontWeight = FontWeight.Bold, color = if (filled) colors.onAccentFill else colors.label, maxLines = 1)
    }
}
