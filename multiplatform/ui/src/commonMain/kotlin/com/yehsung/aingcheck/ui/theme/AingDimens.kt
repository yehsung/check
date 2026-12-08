// 원본: Sources/CheckMobileKit/Theme/MobileTheme.swift @ 862be0f (치수 — 4pt 계단)
// 원본: Sources/CheckMobileKit/Components/MobileComponentModels.swift @ 862be0f (AingButtonMetrics.minimumTarget)
//
// iOS pt = Compose dp. 모서리는 iOS `.continuous`(스쿼클)이지만 M3·Compose 는 원호 모서리다 — 같은 반지름 숫자를 쓴다(판단: 차이는 2px 안팎).
package com.yehsung.aingcheck.ui.theme

import androidx.compose.ui.unit.dp

object AingDimens {
    // 반지름(새 디자인 0단계 · TOKENS §4-2). 옛 이름 groupRadius · tileRadius · innerRadius 는 새 값의 별칭으로 남는다.
    /** 카드 · 목록 묶음 · 무대 판 · 시트 위 모서리. */
    val radiusCard = 24.dp
    /** 게임 칸 그림 · 캐릭터 타일. */
    val radiusTile = 22.dp
    /** 한 줄 띠 · 입력칸(대화 포함) · 멘션 목록. */
    val radiusBand = 18.dp
    /** 그룹 표지 · 사진 · 코드 칸. */
    val radiusSmall = 14.dp
    /** 작은 게임 그림(40) · 띠 안 그림(32). */
    val radiusThumb = 10.dp
    /** 인셋 그룹·카드 모서리(= [radiusCard]). */
    val groupRadius = radiusCard
    /** 캐릭터 타일 모서리(= [radiusTile]). */
    val tileRadius = radiusTile
    /** 카드 안 2차 상자 · 입력칸 모서리(= [radiusBand]). */
    val innerRadius = radiusBand
    /** 위젯 모서리. */
    val widgetRadius = 22.dp
    /** 카드 좌우 바깥 여백. */
    val sideMargin = 16.dp
    /** 큰 제목·섹션 머리 좌우 여백. */
    val titleMargin = 20.dp
    /** 카드 안쪽 여백. */
    val cardPadding = 16.dp
    /** 무대 판 안쪽 여백(TOKENS §4-1). */
    val stagePadding = 20.dp
    /** 카드 사이 · 카드 안 줄 사이. */
    val rowSpacing = 12.dp
    val space1 = 4.dp
    val space2 = 8.dp
    val space3 = 12.dp
    val space4 = 16.dp
    val space5 = 20.dp
    val space6 = 24.dp
    val space8 = 32.dp
    /** 행 높이: 한 줄 50 · 두 줄 56(새 디자인 — 줄 높이는 이 둘뿐, TOKENS §4-1). */
    val rowHeight = 50.dp
    val rowHeightTwoLine = 56.dp
    /** 구분선 · 테 두께(1pt — 새 디자인, TOKENS §4-3). */
    val hairline = 1.dp
    /** 목록 구분선 시작(줄 좌 16 + 앞 기호 22 + 사이 12). */
    val dividerInset = 50.dp
    /** 누름 영역 최소(작은 단추는 투명 여백으로 채운다). Android 권장 48 보다 작다 — iOS 값 그대로(판단: 같은 화면 밀도 유지). */
    val minimumTarget = 44.dp
}
