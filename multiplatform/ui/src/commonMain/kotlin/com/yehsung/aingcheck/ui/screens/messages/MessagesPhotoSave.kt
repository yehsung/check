// 〔판 13 · B03 "받은 사진을 크게 볼 때 두 손가락으로 키우고 저장도 되게" — 대표 #d_KHHsREmO0EVL "추천한 11가지부터 하기"〕
// 크게 보기의 [저장] 길. 기기 사진첩에 **권한 창 없이** 쓸 수 있는 기기에서만 단추가 선다(안드로이드 10 이상 — 앱이 만든 사진은 권한이
// 없어도 사진첩에 넣을 수 있다). 그 아래 기기와 Windows 는 null — 단추가 없다(사진 권한을 묻지 않는다는 판 9 약속은 그대로).
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.runtime.Composable

/** 받은 사진(JPEG 바이트)을 기기 사진첩에 넣는다. 넣었으면 true. 사진 · 경로는 로그에 남기지 않는다. */
fun interface PhotoSaver {
    suspend fun save(jpeg: ByteArray): Boolean
}

/** 이 기기의 저장 길(없으면 null — 크게 보기에 [저장]이 없다). */
@Composable
internal expect fun rememberPhotoSaver(): PhotoSaver?
