// 〔판 13 · B03〕 안드로이드 [저장] — 사진첩의 '사진/아잉체크' 폴더에 JPEG 한 장을 넣는다(MediaStore).
// 안드로이드 10(API 29) 이상만: 앱이 만드는 사진은 권한 없이 넣을 수 있다. 9 이하는 쓰기 권한이 있어야 해서 단추를 세우지 않는다(권한 창을 띄우지 않는다).
// 다 쓰기 전에는 '쓰는 중'으로 두어 사진 앱에 반쯤 쓴 그림이 보이지 않게 하고, 못 쓰면 만든 자리를 지운다. 사진 · 경로는 로그에 남기지 않는다.
package com.yehsung.aingcheck.ui.screens.messages

import android.content.ContentValues
import android.content.Context
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.annotation.RequiresApi
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.UUID

@Composable
internal actual fun rememberPhotoSaver(): PhotoSaver? {
    val context = LocalContext.current.applicationContext
    return remember(context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) PhotoSaver { jpeg -> withContext(Dispatchers.IO) { saveToPictures(context, jpeg) } } else null
    }
}

/** 사진첩에 넣을 폴더(사진/아잉체크). */
internal const val PHOTO_ALBUM = "아잉체크"

@RequiresApi(Build.VERSION_CODES.Q)
private fun saveToPictures(context: Context, jpeg: ByteArray): Boolean {
    if (jpeg.isEmpty()) return false
    val resolver = context.contentResolver
    val values = ContentValues().apply {
        put(MediaStore.Images.Media.DISPLAY_NAME, "아잉체크-${UUID.randomUUID().toString().take(8)}.jpg")
        put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
        put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/$PHOTO_ALBUM")
        put(MediaStore.Images.Media.IS_PENDING, 1)
    }
    val uri = runCatching { resolver.insert(MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), values) }.getOrNull() ?: return false
    return try {
        val stream = resolver.openOutputStream(uri) ?: error("열 수 없음")
        stream.use { it.write(jpeg) }
        resolver.update(uri, ContentValues().apply { put(MediaStore.Images.Media.IS_PENDING, 0) }, null, null)
        true
    } catch (e: Exception) {
        runCatching { resolver.delete(uri, null, null) }
        false
    }
}
