// 〔판 14 출시 전 R17〕 글 단 기본 줄바꿈 — Android 몫(말풍선 BubbleLineBreak 와 같은 값).
package com.yehsung.aingcheck.ui.theme

import androidx.compose.ui.text.intl.LocaleList
import androidx.compose.ui.text.style.LineBreak

internal actual val AingLineBreak: LineBreak =
    LineBreak(strategy = LineBreak.Strategy.HighQuality, strictness = LineBreak.Strictness.Strict, wordBreak = LineBreak.WordBreak.Phrase)

/** 어구 줄바꿈이 기기 언어와 상관없이 한국어 규칙으로 일하게(앱 글은 한국어뿐). */
internal actual val AingTextLocale: LocaleList? = LocaleList("ko-KR")
