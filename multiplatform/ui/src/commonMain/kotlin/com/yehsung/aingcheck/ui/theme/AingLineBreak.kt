// 〔판 14 출시 전 R17〕 앱 글 단(AingTypeScale) 전체의 줄바꿈 — 한글 어절 가운데서 끊지 않는다('각자 정해 / 요' · '나 / 와 끝났어요').
package com.yehsung.aingcheck.ui.theme

import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.intl.LocaleList
import androidx.compose.ui.text.style.LineBreak

/**
 * 글 단 기본 줄바꿈. Android 는 말풍선 · 안내 한 줄과 같은 어구(Phrase) 단위(API 33+ — 그 아래는 문단 기본값). 데스크톱(Windows v1 동결)은
 * 지정 없음 그대로 — 데스크톱 기준 그림이 바뀌지 않는다(데스크톱 렌더러는 어절 줄바꿈을 못 한다).
 */
internal expect val AingLineBreak: LineBreak

/**
 * 글 단 기본 글 언어. Android 의 어구 줄바꿈은 **글 언어**가 한국어일 때만 어절 사이에서 끊는다 — 기기 언어가 영어인 폰(앱 글은 한국어 그대로)에서
 * '로그 / 인해요'처럼 꺾였다(12-12 에뮬레이터 실측). 앱 글은 한국어뿐이라 Android 는 ko-KR 로 못 박는다. 데스크톱은 null(지정 없음 — 기준 그림 그대로).
 */
internal expect val AingTextLocale: LocaleList?

/**
 * 〔판 14 출시 전 R17 마무리〕 글 단(AingTypeScale) 밖에서 `TextStyle(...)` 로 손수 만든 여러 줄 글에 글 단과 같은 줄바꿈 · 글 언어를 준다
 * (언덕 드라이브 1:1 경고 줄처럼 — 손수 만든 글은 글 단 기본값을 물려받지 못한다). 데스크톱은 둘 다 지정 없음이라 그대로다.
 */
internal fun TextStyle.withAingLineBreak(): TextStyle = copy(lineBreak = AingLineBreak, localeList = AingTextLocale)
