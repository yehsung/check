package com.yehsung.aingcheck.ui.games.santa

import androidx.compose.ui.graphics.Color
import com.yehsung.aingcheck.core.rules.santa.SantaBoss

/**
 * 산타 보스전 판 화면 색(12-21). 웹 판(santa-boss.html)의 바탕 #0e1030 과 같은 남색 — 웹이 그리기 전 · 안전 영역 둘레가 같은 색이라 이음매가 없다.
 * 두 모드 같은 색이다(판 화면은 웹 그림 하나 — 대표 규칙 r_HxsS: 모드는 색만 다르고 구성은 같다. 판은 그림이라 색도 같다).
 */
object SantaBossPalette {
    val backdrop: Color = Color(SantaBoss.backgroundArgb)
}
