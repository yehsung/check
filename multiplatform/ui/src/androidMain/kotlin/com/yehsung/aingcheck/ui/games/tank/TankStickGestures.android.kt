// 원본 없음 — 막대 자리 시스템 몸짓 빼기(안드로이드). 머리말은 commonMain TankStickGestures.kt.
package com.yehsung.aingcheck.ui.games.tank

import androidx.compose.foundation.systemGestureExclusion
import androidx.compose.ui.Modifier

internal actual fun Modifier.tankStickGestureExclusion(): Modifier = systemGestureExclusion()
