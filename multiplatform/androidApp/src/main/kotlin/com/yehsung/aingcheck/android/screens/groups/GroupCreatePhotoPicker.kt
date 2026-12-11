// 계약: .claude/group-photo-required-1211/HANDOFF-common.md §1 · HANDOFF-android-v14.md 1 — 결재 #d_m5z8s2VhxRtW
// 〔판 14 · 그룹 만들 때 사진 필수〕 만들기 사진 칸의 안드로이드 껍데기 — 설정 [사진 바꾸기]([rememberGroupPhotoEditor])와 같은 고르기 · 자르기 · 굽기.
// 다른 점 하나: [완료]는 올리지 않고 384 JPEG 을 스토어에 **들고만 있다**(그룹 id 가 없어 begin 을 부를 수 없다 — 올리기는 만든 뒤 스토어가 한다).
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
import com.yehsung.aingcheck.core.stores.groups.GroupCreateStore
import com.yehsung.aingcheck.core.wire.messages.GroupPhotoPath
import com.yehsung.aingcheck.ui.components.ModalPresenceMark
import com.yehsung.aingcheck.ui.screens.groups.GroupPhotoCropScreen
import com.yehsung.aingcheck.ui.theme.AingColors
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * 만들기 사진 칸 입구. 돌려주는 람다 = `pickPhoto`(칸을 누르면).
 * - 시스템 사진 고르기(권한 묻지 않음 · 카메라 없음) → 못 읽거나 못 풀면 자르기 없이 "이 사진은 쓸 수 없어요…"(칸은 앞 상태 그대로).
 * - 자르기 [취소] · 뒤로 = 칸은 앞 상태 그대로. [완료] = Default 에서 384 JPEG 을 굽고 [GroupCreateStore.setPhoto] 로 든다(굽는 동안 두 번 누름을 막는다).
 *   굽기 실패 · 크기 넘음이면 창 안에 "이 사진은 쓸 수 없어요…"를 두고 남는다(다른 자리를 골라 다시 [완료]).
 * - 화면을 떠나면(만들지 않고) 스토어와 함께 고른 사진을 버린다.
 */
@Composable
internal fun rememberGroupCreatePhotoPicker(store: GroupCreateStore): () -> Unit {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    // 흰 바탕 = 라이트 카드 면(설정 사진 바꾸기와 같은 값 — 투명 부분을 채운다).
    val background = AingColors.Light.surface.toArgb()
    var picked by remember(store) { mutableStateOf<Bitmap?>(null) }
    var rendering by remember(store) { mutableStateOf(false) }
    var cropNotice by remember(store) { mutableStateOf<String?>(null) }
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
                cropNotice = null
                picked = bitmap
            }
        }
    }
    picked?.let { source ->
        val image = remember(source) { source.asImageBitmap() }
        Dialog(
            onDismissRequest = { if (!rendering) picked = null },
            properties = DialogProperties(usePlatformDefaultWidth = false, dismissOnClickOutside = false, decorFitsSystemWindows = false),
        ) {
            ModalPresenceMark()
            GroupPhotoCropScreen(
                image,
                onCancel = { if (!rendering) picked = null },
                onDone = { frame, viewport ->
                    if (rendering) return@GroupPhotoCropScreen
                    rendering = true
                    cropNotice = null
                    scope.launch {
                        val jpeg = withContext(Dispatchers.Default) {
                            runCatching { GroupPhotoJpeg.render(source, frame, viewport, background) }.getOrNull()
                        }
                        rendering = false
                        if (jpeg == null || jpeg.isEmpty() || jpeg.size > GroupPhotoPath.maxUploadBytes) {
                            cropNotice = com.yehsung.aingcheck.core.stores.groups.GroupPhotoText.unusable
                        } else {
                            store.setPhoto(jpeg)
                            picked = null
                        }
                    }
                },
                // 굽기는 짧다(1초 안) — '사진을 올리는 중…'(올리기 글)을 띄우지 않고 두 번 누름만 막는다(위 rendering).
                notice = cropNotice,
            )
        }
    }
    return remember(launcher) { { launcher.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) } }
}
