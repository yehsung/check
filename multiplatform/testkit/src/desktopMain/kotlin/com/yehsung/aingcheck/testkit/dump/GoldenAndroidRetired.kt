// 원본: 없음 — 안드로이드가 세 기기 가운데 먼저 걷은 서비스 호출을 Swift 골든 '미이식' 판정에서만 뺀다.
package com.yehsung.aingcheck.testkit.dump

/**
 * 〔판 14 · B18 · #d_xhSLyCa56MZr〕 옛 운영자 제보 처리 호출(상태 바꾸기 · 답장 · 미처리 수)은 운영자가 웹 관리 화면에서 처리하게 되어
 * **안드로이드가 먼저** 걷었다(안드로이드에는 그 화면이 처음부터 없었다). 골든을 뽑는 Swift(맥 공용 층)는 아직 이 함수를 갖고 있어
 * 골든에 case 가 남는다. 그래서 골든 대조는 이 이름의 case 를 '미이식'이 아니라 '걷음'으로 센다.
 * 맥이 같은 함수를 걷고 골든을 다시 뽑으면 이 목록을 걷는다(걷지 않으면 대조 시험이 빨강으로 알린다). [GoldenAndroidAhead] 의 반대 방향.
 */
object GoldenAndroidRetired {
    val names: Set<String> = setOf("setFeedbackStatus", "replyFeedback", "fetchFeedbackOpenCount")

    /** case id(`이름(변형)#응답`)의 이름 부분. */
    fun base(id: String): String = id.substringBefore('(').substringBefore('#')

    fun covers(id: String): Boolean = base(id) in names
}
