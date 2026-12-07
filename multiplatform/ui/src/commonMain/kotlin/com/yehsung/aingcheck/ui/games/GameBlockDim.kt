// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §6-1 — 로비에서 이 게임을 못 하는 사람(`users[].game_blocked`)은 흐리게.
package com.yehsung.aingcheck.ui.games

import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha

/** 흐림 정도(게임 탭의 잠긴 미니게임 칸과 같은 값). */
internal const val GAME_BLOCKED_ALPHA: Float = 0.55f

/** 〔판 14〕 로비 사람 줄 — 그 사람이 이 게임을 못 하면 줄째 흐리게(부제 · 버튼 글자가 '이 게임 못 함'을 말한다). */
internal fun Modifier.gameBlockedDim(blocked: Boolean): Modifier = if (blocked) this.alpha(GAME_BLOCKED_ALPHA) else this
