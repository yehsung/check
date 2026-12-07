// 계약: .claude/group-photo-1206/CONTRACT.md §8-2-3 (§8-3-1 · §8-3-2 로 덮은 값) — 세 기기 같은 글자
// 〔판 13 · 그룹 사진〕 바꾸기 · 지우기 · 자르기 · 신고 글자 한 곳(해요체). 정지 글자는 각 기기의 지금 문구(GroupManageText.suspended) 그대로다.
package com.yehsung.aingcheck.core.stores.groups

/** 그룹 사진 칸이 지금 하는 일(진행 글). */
enum class GroupPhotoWork { Uploading, Removing }

/**
 * 올리기가 끝난 꼴 — 자르기 화면을 닫을지 가른다(아이폰 1.0.24 · 맥 0.4.4 와 같음).
 * [Changed] 바뀜 → 닫음 · [Retry] 다시 할 수 있는 실패(올리기 실패 · 하루 한도 · 굽기 실패) → 화면 안 한 줄과 함께 남음 ·
 * [Closed] 더 할 수 있는 것이 없음(잠김 · 역할 거절 · 정지 · 서버가 닫음 · 계정 바뀜) → 닫음(한 줄은 칸 · 그룹 화면에).
 */
enum class GroupPhotoUploadEnd { Changed, Retry, Closed }

object GroupPhotoText {
    const val sectionTitle = "그룹 사진"
    const val change = "사진 바꾸기"
    const val remove = "지우기"

    const val changed = "그룹 사진을 바꿨어요"
    const val removed = "그룹 사진을 지웠어요"

    const val removeConfirmTitle = "그룹 사진을 지울까요?"
    const val removeConfirmBody = "첫 글자 표지로 돌아가요"
    const val removeConfirm = "지우기"

    const val uploading = "사진을 올리는 중…"
    const val removing = "사진을 지우는 중…"

    fun progress(work: GroupPhotoWork): String = when (work) {
        GroupPhotoWork.Uploading -> uploading
        GroupPhotoWork.Removing -> removing
    }

    /** 고른 파일을 못 읽거나 못 풂(굽기 실패 · 480KB 넘음은 [uploadFailed]). */
    const val unusable = "이 사진은 쓸 수 없어요. 다른 사진을 골라 주세요"
    const val forbiddenRole = "그룹장·부그룹장만 바꿀 수 있어요"
    const val locked = "운영자가 그룹 사진 바꾸기를 잠갔어요"
    const val hidden = "운영자가 그룹 사진을 가렸어요. 새 사진을 올릴 수 있어요"
    const val rateLimited = "오늘은 그룹 사진을 더 바꿀 수 없어요"

    /** 올리기 실패 — not_enabled · invalid_photo · Storage 403/413 · 연결 · 그 밖. */
    const val uploadFailed = "올리지 못했어요. 다시 시도해 주세요"

    /** 지우기 실패 — not_enabled · invalid · 연결 · 그 밖(CONTRACT §8-3-1 — 올리기 실패와 따로). */
    const val removeFailed = "지우지 못했어요. 다시 시도해 주세요"

    // ---------------------------------------------------------------- 자르기

    const val cropHint = "끌어서 옮기고, 두 손가락으로 크기를 맞춰요"
    const val cropName = "사진 맞추기"
    const val cropAccessibility = "$cropName, $cropHint"
    const val cropFill = "꽉 채우기"
    const val cropFit = "전체 보이기"
    const val cropCancel = "취소"
    const val cropDone = "완료"

    /** 그룹 화면 큰 표지를 누를 수 있을 때의 단추 말(이름이 아니라 할 일 — 옆 이름 글자와 겹치지 않게). */
    const val changeAction = "그룹 사진 바꾸기"

    // ---------------------------------------------------------------- 읽는 말 · 신고

    /** 표지가 홀로 있을 때 읽는 말(설정 '그룹 사진' 칸 하나 — CONTRACT §8-5-4). */
    fun iconDescription(name: String): String = "$name 그룹 사진"

    const val reportPickTitle = "무엇을 신고할까요?"
    const val reportPickName = "그룹 이름"
    const val reportPickPhoto = "그룹 사진"
    const val reportPhotoTitle = "그룹 사진을 신고할까요?"
    const val reportPhotoBody = "운영자가 살펴보고 필요하면 사진을 가려요 · 이유를 골라 주세요"

    /** 깃발 읽는 말 — 고를 것이 이름 · 사진 둘이면 [reportFlagGroup], 사진 하나면 [reportFlagPhoto](이름 하나면 지금 '그룹 이름 신고' 그대로). */
    const val reportFlagGroup = "그룹 신고"
    const val reportFlagPhoto = "그룹 사진 신고"
}
