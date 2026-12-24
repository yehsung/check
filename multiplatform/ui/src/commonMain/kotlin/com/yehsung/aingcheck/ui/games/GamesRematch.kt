// 원본: Sources/CheckMobileKit/Games/GamesRematch.swift @ f3c16f68b(아이폰 1.0.32)
package com.yehsung.aingcheck.ui.games

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.games.DuelRematchInvite
import com.yehsung.aingcheck.core.stores.games.DuelRematchRules
import com.yehsung.aingcheck.core.stores.games.DuelRematching
import com.yehsung.aingcheck.core.stores.games.requestRematch
import com.yehsung.aingcheck.ui.components.kit.AingButton
import com.yehsung.aingcheck.ui.components.kit.AingCard
import com.yehsung.aingcheck.ui.components.kit.ButtonKind
import com.yehsung.aingcheck.ui.components.kit.ButtonSize
import com.yehsung.aingcheck.ui.components.kit.InlineNotice
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.theme.AingType
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

object GamesRematchTags {
    const val AGAIN: String = "duel.rematch"
    const val INVITE: String = "duel.rematch.invite"
    const val ACCEPT: String = "duel.rematch.accept"
    const val DECLINE: String = "duel.rematch.decline"
    const val NOTICE: String = "duel.rematch.notice"
}

object GamesRematchText {
    const val accept: String = "수락"
    const val decline: String = "거절"
}

/**
 * 〔판 22 · 대표 #d_TmoiTK7DxlUL "폰과 맥에 모두 넣기"〕 1:1 판이 끝난 자리의 아래 단추 줄 — [로비로] 옆 [다시 신청], 그 위에 결과를 보는 동안 온 신청 한 장.
 *
 * 누르면 같은 상대에게 그 판의 판돈으로 신청이 가고(규칙 [DuelRematchRules] — 와 있는 같은 신청은 받는다) 로비로 돌아가 '보낸 신청' 줄이 선다.
 * 결과가 뜬 뒤 1초는 흐리다. AI · 연습 · 다른 기기 · 꺼진 게임이면 단추가 없다.
 * [isBlocked] = 이 게임에 들어갈 수 없다(다른 판이 열림 등 `GamesStore.…EntryBlock`).
 */
@Composable
internal fun GamesRematchBar(
    duel: DuelRematching,
    isBlocked: Boolean,
    balance: Long?,
    onLobby: () -> Unit,
    lobbyTitle: String = GamesResultText.backToLobby,
    lobbyTag: String = GamesFrameTags.LOBBY,
    /** 받은 신청 띠(뒤집기 · 언덕은 제 띠가 이미 있다). */
    showsInvite: Boolean = true,
    /** 거절 · 실패 한 줄(이 화면이 스토어 안내를 다른 자리에 이미 그리면 false). */
    showsNotice: Boolean = false,
) {
    // 이 화면에서 누른 뒤에만 거절 · 실패 한 줄을 보인다(판 중에 남은 안내가 서지 않게).
    var acted by remember(duel.finishedMatchID) { mutableStateOf(false) }
    val offer = duel.rematchOffer
    val unlocked = rememberRematchUnlocked(duel)
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        if (showsInvite) GamesRematchInviteBand(duel, isBlocked, balance) { acted = true }
        if (showsNotice && acted) duel.rematchNotice?.let { InlineNotice(it, Modifier.testTag(GamesRematchTags.NOTICE)) }
        GamesResultActions(
            againTitle = offer?.let { DuelRematchRules.title(it.stake) },
            againEnabled = unlocked && !isBlocked && !duel.isRematchBusy,
            lobbyTitle = lobbyTitle, lobbyTag = lobbyTag, againTag = GamesRematchTags.AGAIN, onLobby = onLobby,
            onAgain = {
                acted = true
                duel.scope.launch { duel.requestRematch() }
            },
        )
    }
}

/** 결과가 뜬 뒤 1초가 지났는가(흐림만 — 누름은 스토어가 시각으로 다시 잰다). */
@Composable
internal fun rememberRematchUnlocked(duel: DuelRematching): Boolean {
    val id = duel.finishedMatchID
    var unlocked by remember(id) { mutableStateOf(duel.rematchLockMillis <= 0) }
    LaunchedEffect(id) {
        if (id == null || unlocked) return@LaunchedEffect
        delay(duel.rematchLockMillis)
        unlocked = true
    }
    return unlocked
}

/**
 * '구름빵님이 다시 하자고 해요 · 판돈 3 · 48초 [거절] [수락]'. 판 화면은 탭 막대가 숨어 여기 없으면 60초가 모르는 채 지난다.
 * [compact] = 자리가 좁은 화면(탱크 조작 띠 자리)용 — 안쪽만 줄인다.
 */
@Composable
internal fun GamesRematchInviteBand(
    duel: DuelRematching, isBlocked: Boolean, balance: Long?, modifier: Modifier = Modifier, compact: Boolean = false, onAct: () -> Unit = {},
) {
    // 〔판 15 · 게임 스위치〕 쉬는 중인 게임은 새 판이 없다.
    if (LocalGamesNewRoundsOff.current || duel.finishedMatchID == null) return
    val opponent = duel.rematchOffer?.opponentID
    val invite = DuelRematchRules.shownInvite(duel.rematchInvites, opponent) ?: return
    // 남은 초가 흐르게 — 신청이 서 있는 동안만 1초마다 다시 읽는다(걷는 일은 스토어 타이머 몫).
    var tick by remember(invite.id) { mutableIntStateOf(0) }
    LaunchedEffect(invite.id) {
        while (true) {
            delay(1_000)
            tick += 1
        }
    }
    @Suppress("UNUSED_VARIABLE") val redraw = tick
    fun answer(target: DuelRematchInvite, accept: Boolean) {
        // 끝나는 순간의 두드림이 수락이 되지 않게 — [다시 신청]과 같은 1초.
        if (duel.rematchLockMillis > 0) return
        onAct()
        duel.scope.launch { duel.answerRematch(target.id, accept) }
    }
    AingCard(modifier.fillMaxWidth().testTag(GamesRematchTags.INVITE), padding = if (compact) 10.dp else 14.dp, spacing = if (compact) 8.dp else 10.dp) {
        Text(
            DuelRematchRules.inviteLine(invite, opponent), color = AingTheme.colors.label,
            style = AingType.type15Strong.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"),
        )
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            AingButton(GamesRematchText.decline, { answer(invite, accept = false) }, Modifier.weight(1f).testTag(GamesRematchTags.DECLINE),
                kind = ButtonKind.Secondary, size = ButtonSize.Md, fillsWidth = true, enabled = !duel.isRematchBusyAnswering, maxLines = 1)
            AingButton(GamesRematchText.accept, { answer(invite, accept = true) }, Modifier.weight(1f).testTag(GamesRematchTags.ACCEPT),
                kind = ButtonKind.Primary, size = ButtonSize.Md, fillsWidth = true,
                enabled = !isBlocked && !duel.isRematchBusyAnswering && (balance == null || balance >= invite.stake), maxLines = 1)
        }
    }
}
