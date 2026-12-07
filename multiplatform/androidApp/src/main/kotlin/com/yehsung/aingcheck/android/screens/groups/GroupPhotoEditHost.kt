// 계약: .claude/group-photo-1206/CONTRACT.md §4 · HANDOFF-android 4-4 · 4-5
// 〔판 13 · 그룹 사진〕 안드로이드 껍데기 — 사진 고르기(권한 묻지 않음 · 카메라 없음) → 자르기 창 → 굽기를 스토어 올리기에 넘긴다.
package com.yehsung.aingcheck.android.screens.groups

import android.graphics.Bitmap
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.yehsung.aingcheck.core.stores.groups.GroupPhotoUploadEnd
import com.yehsung.aingcheck.core.stores.groups.GroupPhotoWork
import com.yehsung.aingcheck.core.stores.groups.GroupSettingsStore
import com.yehsung.aingcheck.ui.components.ModalPresenceMark
import com.yehsung.aingcheck.ui.screens.groups.GroupPhotoCropScreen
import com.yehsung.aingcheck.ui.theme.AingColors
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * 그룹 사진 바꾸기 입구. 돌려주는 람다 = `pickGroupPhoto`(상세 큰 표지 · 설정 [사진 바꾸기]가 같이 쓴다).
 * - 사진 고르기: 시스템 사진 고르기(`PickVisualMedia` · ImageOnly) — 사진 권한을 묻지 않는다.
 * - 고른 파일은 IO 에서 읽고(지운 사진 · 끊긴 권한은 던지므로 runCatching) Default 에서 푼다. 못 읽거나 못 풀면 자르기 창 없이
 *   "이 사진은 쓸 수 없어요. 다른 사진을 골라 주세요".
 * - 자르기 창(Dialog — 뒤로 = 취소 · 바깥 누름으로 닫히지 않음 · 확성기 배너가 뚫지 않게 ModalPresenceMark).
 * - [완료] → 스토어 [GroupSettingsStore.uploadPhoto] 에 '굽기'를 넘긴다(Default 에서 384 JPEG). 〔아이폰 1.0.24 · 맥 0.4.4 맞춤〕 올리는 동안 창을 연 채
 *   단추를 끄고, 바뀌었거나 더 할 수 있는 것이 없으면(잠김 · 역할 · 정지 · 서버가 닫음) 닫는다. 다시 할 수 있는 실패(올리기 실패 · 하루 한도)면
 *   창 안 한 줄과 함께 남는다(다시 [완료]).
 * - 프로세스가 죽으면 고른 사진과 자르기 창은 사라진다(되살리지 않음 · **내 선택**).
 */
@Composable
internal fun rememberGroupPhotoEditor(store: GroupSettingsStore): () -> Unit {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    // 흰 바탕 = 라이트 카드 면(팔레트 #FFFFFF) — 색을 손으로 만들지 않는다(D5).
    val background = AingColors.Light.surface.toArgb()
    var picked by remember(store) { mutableStateOf<Bitmap?>(null) }
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            val bytes = withContext(Dispatchers.IO) {
                runCatching { context.contentResolver.openInputStream(uri)?.use { it.readBytes() } }.getOrNull()
            }
            val bitmap = bytes?.let { withContext(Dispatchers.Default) { GroupPhotoJpeg.decodeForCrop(it) } }
            if (bitmap == null) {
                store.sayPhotoUnusable()
            } else {
                store.clearPhotoNotice()
                picked = bitmap
            }
        }
    }
    picked?.let { source ->
        val image = remember(source) { source.asImageBitmap() }
        val sending = store.photoWork == GroupPhotoWork.Uploading
        Dialog(
            // 올리는 동안 뒤로는 먹지 않는다(올리기는 스토어 범위에서 끝까지 간다 — 닫으면 결과를 볼 자리가 사라진다).
            onDismissRequest = { if (!store.photoBusy) picked = null },
            // 상태 막대 · 아래 막대 뒤까지 검게(자르기 화면이 statusBars · navigationBars 여백을 스스로 둔다).
            properties = DialogProperties(usePlatformDefaultWidth = false, dismissOnClickOutside = false, decorFitsSystemWindows = false),
        ) {
            ModalPresenceMark()
            GroupPhotoCropScreen(
                image,
                onCancel = { picked = null },
                onDone = { frame, viewport ->
                    val job = store.uploadPhoto(onEnd = { end -> if (end != GroupPhotoUploadEnd.Retry) picked = null }) {
                        withContext(Dispatchers.Default) { GroupPhotoJpeg.render(source, frame, viewport, background) }
                    }
                    if (job == null) picked = null
                },
                sending = sending,
                notice = store.photoNotice.takeIf { store.photoNoticeIsError },
            )
        }
    }
    return remember(launcher) { { launcher.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) } }
}
