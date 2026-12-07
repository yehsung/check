// 원본: 없음 — 〔판 14 · 12-08 대표 #d_5JD3HtxWKRDU "그림도 화질 그대로 작은 형식으로 바꾸기"〕
package com.yehsung.aingcheck.ui.components

/**
 * 앱에 실린 그림 이름 고르기. Android 출시 판은 PNG 그림(캐릭터 · 무대 · 이모티콘 · 뽑기 · 후광)을 무손실 WebP 로 바꿔 싣는다 — 픽셀은 같고 이름만 `.webp`
 * (빌드 build-logic `AingcheckWebpArt`). 읽는 쪽은 지금처럼 PNG 이름을 부르고, 없으면 같은 자리의 `.webp` 를 읽는다. 개발 빌드 · 시험 · 데스크톱은 PNG 그대로다.
 */
object PackagedArt {
    /** 읽어 볼 이름(앞에서부터). `.png` 이면 그 이름 다음에 같은 이름의 `.webp`. */
    fun candidates(path: String): List<String> =
        if (path.endsWith(PNG)) listOf(path, path.dropLast(PNG.length) + WEBP) else listOf(path)

    /** [candidates] 를 차례로 [read] 해서 처음 나온 값(모두 없으면 null). */
    inline fun <T : Any> firstOrNull(path: String, read: (String) -> T?): T? = candidates(path).firstNotNullOfOrNull { read(it) }

    const val PNG = ".png"
    const val WEBP = ".webp"
}
