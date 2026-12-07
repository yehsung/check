// 계약: .claude/group-photo-1206/CONTRACT.md §2-1 · §2-2 (버킷 team-photos · 경로 <uuid v4 소문자>.jpg · 384 정사각 · 480KB)
// 〔판 13 · 그룹 사진〕 그룹 사진 경로 규칙 — 순수. 아이폰·맥 GroupPhotoPath 와 같은 꼴 · 같은 수.
package com.yehsung.aingcheck.core.wire.messages

/**
 * 그룹 사진 경로 규칙 한 곳.
 *
 * - 경로는 서버가 `team_photo_begin` 으로 내준다(앱이 짓지 않는다). 꼴은 소문자 uuid v4 + `.jpg` 하나(폴더 없음).
 * - **대문자로 바꾸지 않는다.** 서버 꼴이 소문자만 받는다 — 대문자가 오면 사진 없음이다([AvatarPath] 의 소문자 내리기를 따라 하지 않는다).
 * - 평평한 경로라 [PrivateStorage.isSafeObjectPath](폴더 둘 이상)를 타지 않는다. 올리기는 `uploadGroupPhoto` 가 이 꼴로만 잰다.
 */
object GroupPhotoPath {
    const val bucket: String = "team-photos"
    const val contentType: String = PrivateStorage.jpegContentType

    private const val PUBLIC_MARKER: String = "/storage/v1/object/public/team-photos/"

    /** 계약 §2-1 꼴. 앵커 없이 [Regex.matches](전체 일치)로 잰다 — java 정규식의 `$` 는 끝 줄바꿈 앞에서도 맞기 때문이다. */
    private val SHAPE = Regex("[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\\.jpg")

    fun isServerShaped(path: String?): Boolean = path != null && SHAPE.matches(path)

    /** Storage 객체 주소(올리기 — 앞에 프로젝트 주소가 붙는다). */
    fun objectEndpoint(path: String): String = "/storage/v1/object/$bucket/$path"

    /** 공개 주소. 꼴이 틀리거나 [projectURL] 이 없으면 null(지어내지 않는다 — 계약 §2-1). */
    fun publicURL(projectURL: String?, path: String?): String? =
        if (projectURL.isNullOrEmpty() || !isServerShaped(path)) null else "$projectURL$PUBLIC_MARKER$path"

    /** 정사각 한 변(px). */
    const val side: Int = 384

    /** JPEG 품질 사다리 — 아이폰·맥 `GroupPhotoRenderer.render` 의 [0.85, 0.80, 0.75, 0.70] 과 같다. 480KB 이하인 첫 값, 넷 다 넘으면 실패. */
    val qualities: List<Int> = listOf(85, 80, 75, 70)

    /** 앱이 올리는 상한(= 491_520 — 아이폰·맥 maxBytes 와 같다). */
    const val maxUploadBytes: Int = 480 * 1024

    /** 버킷 한도 512KB(서버). */
    const val bucketLimitBytes: Int = 524_288
}
