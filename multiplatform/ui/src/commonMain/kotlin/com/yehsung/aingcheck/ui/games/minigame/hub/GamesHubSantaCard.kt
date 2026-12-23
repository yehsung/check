// 원본: 없음 — 게임 고르기 맨 위 '산타 보스전' 카드(12-23 대표 #d_V4bzaYoVdSR2 "게임 화면 맨 위에 넣고, 이번 판에 담기" · 규칙 .iamceo/santa-entry-1223/SPEC.md).
//
// 미션 화면 산타 줄과 **같은 값 하나**(MeStore.santaBossRow)만 보고 같은 길(Dest.SantaBoss)을 연다 — 새 조건 · 새 글 없음(SantaBossCopy).
// 두 모드가 완전히 같다(게임 칸 그림처럼 모드를 안 따라간다). 폰 조립만 재료를 준다 — 데스크톱 · Windows 창에는 카드가 없다.
package com.yehsung.aingcheck.ui.games.minigame.hub

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.BiasAlignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.rules.santa.SantaBossCopy
import com.yehsung.aingcheck.core.stores.me.SantaBossRowModel
import com.yehsung.aingcheck.ui.components.CharacterArt
import com.yehsung.aingcheck.ui.theme.AingType

/** 산타 카드 재료(폰 조립이 준다). [row] = 미션 화면 산타 줄과 같은 값 · [readIfUnknown] = 값이 없을 때만 한 번 읽기 · [open] = 판 화면. */
class GamesHubSanta(
    val row: () -> SantaBossRowModel?,
    val readIfUnknown: () -> Unit,
    val open: () -> Unit,
)

/** 지금 화면에 손가락이 닿아 있나 — 카드가 생기거나 사라지며 아래 칸을 미는 것을 손을 뗄 때까지 미룬다. */
class HubFingers {
    var down: Boolean by mutableStateOf(false)
        internal set
}

fun Modifier.trackHubFingers(fingers: HubFingers): Modifier = pointerInput(fingers) {
    awaitPointerEventScope {
        while (true) fingers.down = awaitPointerEvent(PointerEventPass.Initial).changes.any { it.pressed }
    }
}

/**
 * 그릴 산타 줄. 화면이 처음 설 때 있던 값은 바로 그리고, **보는 중에 생기거나 사라지는 것**은 [busy](손가락이 닿음 · 목록이 움직임)가 아닐 때만 바꾼다
 * (누르려던 칸이 손가락 밑에서 밀려 다른 게임이 눌리지 않게). 글만 바뀌는 것(잡은 뒤)은 자리가 안 움직이니 곧바로 바꾼다.
 */
@Composable
internal fun rememberSettledSantaRow(row: SantaBossRowModel?, busy: Boolean): SantaBossRowModel? {
    var settled by remember { mutableStateOf(row) }
    LaunchedEffect(row, busy) { if (!busy) settled = row }
    return if ((row == null) == (settled == null)) row else settled
}

@Immutable
private object SantaCardColors {
    /** 그림이 아직 안 풀렸을 때의 바탕. */
    val base = Color(0xFF16294A)
    val shade = Color(0xFF0A142E)
    val pillInk = Color(0xFF1C2B52)
}

@Composable
private fun entryArt(name: String): ImageBitmap? {
    val art by produceState<ImageBitmap?>(null, name) { value = CharacterArt.decode("files/art/$name.webp") }
    return art
}

/** 카드 전체가 단추 하나(읽는 말 '산타 보스전 도전'). 높이 108 — 큰 글자에서는 아래로 늘어난다. */
@Composable
internal fun GamesHubSantaCard(row: SantaBossRowModel, modifier: Modifier = Modifier, onOpen: () -> Unit) {
    val shape = RoundedCornerShape(GamesHubLayout.tileRadius.dp)
    Box(
        modifier
            .fillMaxWidth()
            .padding(horizontal = GamesHubLayout.sideMargin.dp)
            .testTag(PhoneGamesHubTags.SANTA)
            .clip(shape)
            .background(SantaCardColors.base)
            .clickable(role = Role.Button, onClick = onOpen)
            .clearAndSetSemantics {
                contentDescription = SantaBossCopy.playAccessibility
                role = Role.Button
                onClick { onOpen(); true }
            },
    ) {
        entryArt("santa-entry-bg")?.let {
            // 세로 62% 자리(0.62 × 2 − 1).
            Image(it, contentDescription = null, modifier = Modifier.matchParentSize(), contentScale = ContentScale.Crop, alignment = BiasAlignment(0f, 0.24f))
        }
        Box(
            Modifier.matchParentSize().background(
                Brush.horizontalGradient(
                    0f to SantaCardColors.shade.copy(alpha = 0.86f), 0.52f to SantaCardColors.shade.copy(alpha = 0.55f), 1f to SantaCardColors.shade.copy(alpha = 0.05f),
                ),
            ),
        )
        entryArt("santa-entry-boss")?.let {
            Image(it, contentDescription = null, modifier = Modifier.align(Alignment.TopEnd).padding(top = 4.dp, end = 14.dp).height(100.dp), contentScale = ContentScale.FillHeight)
        }
        // 오른쪽 112 = 산타 자리 — 큰 글자가 산타 위로 겹치지 않게 그 앞에서 줄을 바꾼다.
        Column(Modifier.heightIn(min = 108.dp).padding(start = 16.dp, top = 18.dp, end = 112.dp, bottom = 12.dp)) {
            Text(SantaBossCopy.title, style = AingType.type17Bold.copy(fontSize = 19.sp, lineHeight = 23.sp), color = Color.White)
            Text(
                if (row.owned) SantaBossCopy.subtitleOwned else SantaBossCopy.subtitle,
                style = AingType.type13.copy(lineHeight = 16.sp), color = Color.White.copy(alpha = 0.84f), modifier = Modifier.padding(top = 3.dp),
            )
            Box(
                Modifier.padding(top = 8.dp).testTag(PhoneGamesHubTags.SANTA_PLAY).heightIn(min = 28.dp).clip(CircleShape).background(Color.White).padding(horizontal = 14.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(SantaBossCopy.play, style = AingType.type13.copy(fontWeight = FontWeight.Bold), color = SantaCardColors.pillInk, maxLines = 1)
            }
        }
        Box(Modifier.matchParentSize().border(1.dp, Color.White.copy(alpha = 0.14f), shape))
    }
}
