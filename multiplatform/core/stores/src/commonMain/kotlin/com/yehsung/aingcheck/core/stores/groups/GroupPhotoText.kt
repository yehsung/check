// 계약: .claude/group-photo-1206/CONTRACT.md §8-2-3 (§8-3-1 · §8-3-2 로 덮은 값) — 세 기기 같은 글자
// 〔판 13 · 그룹 사진〕 바꾸기 · 자르기 · 신고 글자 한 곳(해요체). 정지 글자는 각 기기의 지금 문구(GroupManageText.suspended) 그대로다.
// 〔판 14 · 그룹 만들 때 사진 필수 — .claude/group-photo-required-1211/HANDOFF-common.md §1 · §3 · §4 · §7〕 [지우기]를 뺐다(서버 함수는 옛 앱용 그대로).
package com.yehsung.aingcheck.core.stores.groups

/** 그룹 사진 칸이 지금 하는 일(진행 글). 〔판 14〕 [지우기]를 빼 올리기 하나다. */
enum class GroupPhotoWork { Uploading }

/**
 * 〔판 14 · 공통 §3〕 그룹 화면 맨 위 띠 — 그룹장 · 부그룹장에게만, 사진 문이 열렸고 **보이는 사진이 없을 때만**. 판정은
 * [GroupSettingsStore.photoBand] 한 곳(맥 0.4.5 `groupPhotoBand` 와 같은 차례: 잠금 → 가림 → 만든 직후 실패 → 사진 없음).
 */
enum class GroupPhotoBand {
    /** ① 사진 없음(지금 사진 없는 그룹 · 옛 앱으로 만든 그룹) — [올리기]. */
    Prompt,

    /** ② 만든 직후 올리기 실패 — [다시 올리기](들고 있던 JPEG 을 고르기 없이 올린다). */
    Failed,

    /** ③ 운영자가 가림 — [올리기]. */
    Hidden,

    /** ④ 운영자가 잠금 — 단추 없음. */
    Locked;

    val title: String get() = when (this) {
        Prompt -> GroupPhotoText.bandPromptTitle
        Failed -> GroupPhotoText.bandFailedTitle
        Hidden -> GroupPhotoText.bandHiddenTitle
        Locked -> GroupPhotoText.locked
    }

    val detail: String? get() = when (this) {
        Prompt -> GroupPhotoText.bandPromptDetail
        Failed -> GroupPhotoText.bandFailedDetail
        Hidden -> GroupPhotoText.bandHiddenDetail
        Locked -> null
    }

    val button: String? get() = when (this) {
        Prompt, Hidden -> GroupPhotoText.bandUpload
        Failed -> GroupPhotoText.bandRetry
        Locked -> null
    }

    /** 실패 띠는 빨간 결(공통 §3 '실패는 danger 옅은 바탕'). */
    val isError: Boolean get() = this == Failed
}

/**
 * 올리기가 끝난 꼴 — 자르기 화면을 닫을지 가른다(아이폰 1.0.24 · 맥 0.4.4 와 같음).
 * [Changed] 바뀜 → 닫음 · [Retry] 다시 할 수 있는 실패(올리기 실패 · 하루 한도 · 굽기 실패) → 화면 안 한 줄과 함께 남음 ·
 * [Closed] 더 할 수 있는 것이 없음(잠김 · 역할 거절 · 정지 · 서버가 닫음 · 계정 바뀜) → 닫음(한 줄은 칸 · 그룹 화면에).
 */
enum class GroupPhotoUploadEnd { Changed, Retry, Closed }

object GroupPhotoText {
    const val sectionTitle = "그룹 사진"
    const val change = "사진 바꾸기"

    const val changed = "그룹 사진을 바꿨어요"

    const val uploading = "사진을 올리는 중…"

    fun progress(work: GroupPhotoWork): String = when (work) {
        GroupPhotoWork.Uploading -> uploading
    }

    /** 고른 파일을 못 읽거나 못 풂(굽기 실패 · 480KB 넘음은 [uploadFailed]). */
    const val unusable = "이 사진은 쓸 수 없어요. 다른 사진을 골라 주세요"
    const val forbiddenRole = "그룹장·부그룹장만 바꿀 수 있어요"
    const val locked = "운영자가 그룹 사진 바꾸기를 잠갔어요"
    const val hidden = "운영자가 그룹 사진을 가렸어요. 새 사진을 올릴 수 있어요"
    const val rateLimited = "오늘은 그룹 사진을 더 바꿀 수 없어요"

    /** 올리기 실패 — not_enabled · invalid_photo · Storage 403/413 · 연결 · 그 밖. */
    const val uploadFailed = "올리지 못했어요. 다시 시도해 주세요"

    // ---------------------------------------------------------------- 〔판 14〕 만들기 사진 칸(공통 §1 · §6)

    /** 빈 칸 아래 글 · 읽는 말. */
    const val createPick = "그룹 사진 고르기"

    /** 고른 뒤 칸 아래 글. */
    const val createPicked = "그룹 사진 · 눌러서 바꾸기"

    /** 고른 뒤 읽는 말. */
    const val createPickedSpoken = "그룹 사진, 눌러서 바꾸기"

    /** 사진 없이 [만들기]를 눌렀다 — 칸 아래 빨간 글 · 읽는 말. */
    const val createNeedPhoto = "그룹 사진을 올려 주세요"

    /** [만들기]가 꺼져 있을 때 단추 아래 한 줄(사진 칸이 있을 때만). */
    const val createHint = "사진과 이름을 넣으면 만들 수 있어요"

    // ---------------------------------------------------------------- 〔판 14〕 그룹 화면 띠(공통 §3)

    const val bandPromptTitle = "그룹 사진을 올려 주세요"
    const val bandPromptDetail = "그룹장·부그룹장에게만 보여요"
    const val bandFailedTitle = "그룹 사진을 올리지 못했어요"
    const val bandFailedDetail = "고른 사진을 다시 올릴 수 있어요"
    const val bandHiddenTitle = "운영자가 그룹 사진을 가렸어요"
    const val bandHiddenDetail = "새 사진을 올릴 수 있어요"
    const val bandUpload = "올리기"
    const val bandRetry = "다시 올리기"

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

    /** 〔판 14 · 공통 §7〕 홀로 읽히는 자리의 사진 없는 표지(아잉이 그림). */
    const val noPhotoSpoken = "그룹 사진 없음"

    const val reportPickTitle = "무엇을 신고할까요?"
    const val reportPickName = "그룹 이름"
    const val reportPickPhoto = "그룹 사진"
    const val reportPhotoTitle = "그룹 사진을 신고할까요?"
    const val reportPhotoBody = "운영자가 살펴보고 필요하면 사진을 가려요 · 이유를 골라 주세요"

    /** 깃발 읽는 말 — 고를 것이 이름 · 사진 둘이면 [reportFlagGroup], 사진 하나면 [reportFlagPhoto](이름 하나면 지금 '그룹 이름 신고' 그대로). */
    const val reportFlagGroup = "그룹 신고"
    const val reportFlagPhoto = "그룹 사진 신고"
}
