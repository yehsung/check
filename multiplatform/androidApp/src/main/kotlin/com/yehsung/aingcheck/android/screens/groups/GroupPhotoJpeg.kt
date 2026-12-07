// 계약: .claude/group-photo-1206/CONTRACT.md §2-1(384 정사각 · 480KB) · HANDOFF-android 4-6
// 〔판 13 · 그룹 사진〕 고른 원본 → 자르기용 비트맵 → 자른 자리대로 384×384 JPEG. 아이폰 · 맥 GroupPhotoRenderer.render 와 같은 품질 사다리.
// 바이트를 로그 · 디스크에 남기지 않는다(AndroidPhotoEncoder 약속과 같다). Bitmap.compress 는 EXIF(위치 등)를 쓰지 않는다.
package com.yehsung.aingcheck.android.screens.groups

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.graphics.Paint
import android.os.Build
import com.yehsung.aingcheck.android.photo.AndroidPhotoEncoder
import com.yehsung.aingcheck.core.stores.groups.GroupPhotoCrop
import com.yehsung.aingcheck.core.wire.messages.GroupPhotoPath
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import kotlin.math.max
import kotlin.math.roundToInt

/** 품질 고르기(순수 — 시험이 잰다). */
object GroupPhotoJpegRules {
    /** 방금 [triedQuality] 로 구운 결과가 [sizeBytes] 였다 → 다음에 해 볼 품질. null = 그만(맞았거나 · 사다리 끝 · 사다리에 없는 값). */
    fun next(sizeBytes: Int, triedQuality: Int): Int? {
        if (sizeBytes in 1..GroupPhotoPath.maxUploadBytes) return null
        val i = GroupPhotoPath.qualities.indexOf(triedQuality)
        return if (i < 0) null else GroupPhotoPath.qualities.getOrNull(i + 1)
    }

    /** 사다리를 차례로 굽고 480KB 이하인 첫 결과(넷 다 넘거나 굽기가 실패하면 null). */
    fun pick(encodeAt: (quality: Int) -> ByteArray?): ByteArray? {
        var q: Int? = GroupPhotoPath.qualities.first()
        while (q != null) {
            val bytes = encodeAt(q) ?: return null
            if (bytes.size in 1..GroupPhotoPath.maxUploadBytes) return bytes
            q = next(bytes.size, q)
        }
        return null
    }

    /** 자르기용 원본 긴 변 상한(**내 선택** — 2048×1536 ARGB ≈ 12MB). */
    const val DECODE_MAX_SIDE = 2048

    /** 긴 변을 [maxSide] 에 맞춘 크기(작으면 그대로 — 키우지 않는다). */
    fun decodeSize(width: Int, height: Int, maxSide: Int = DECODE_MAX_SIDE): Pair<Int, Int>? {
        if (width <= 0 || height <= 0) return null
        val long = max(width, height)
        if (long <= maxSide) return width to height
        val k = maxSide.toDouble() / long
        return max(1, (width * k).roundToInt()) to max(1, (height * k).roundToInt())
    }
}

object GroupPhotoJpeg {
    /**
     * 자르기용 비트맵(소프트웨어 · 방향 바로 세움 · 긴 변 2048 이하). 못 읽으면 null(→ "이 사진은 쓸 수 없어요…").
     * API 28+ 는 ImageDecoder 가 EXIF 방향 · HEIC 를 스스로 다룬다 — 여기서 rotateByExif 를 또 부르면 두 번 돈다.
     */
    fun decodeForCrop(bytes: ByteArray): Bitmap? {
        if (bytes.isEmpty()) return null
        return runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                ImageDecoder.decodeBitmap(ImageDecoder.createSource(ByteBuffer.wrap(bytes))) { decoder, info, _ ->
                    // 하드웨어 비트맵은 Canvas 에 그릴 수 없다 — 소프트웨어로.
                    decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                    GroupPhotoJpegRules.decodeSize(info.size.width, info.size.height)?.let { (w, h) -> decoder.setTargetSize(w, h) }
                }
            } else {
                val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
                if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
                var sample = 1
                while (max(bounds.outWidth, bounds.outHeight) / (sample * 2) >= GroupPhotoJpegRules.DECODE_MAX_SIDE) sample *= 2
                val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample })
                    ?: return null
                val (w, h) = GroupPhotoJpegRules.decodeSize(decoded.width, decoded.height) ?: return null
                val sized = if (w == decoded.width && h == decoded.height) decoded else Bitmap.createScaledBitmap(decoded, w, h, true)
                AndroidPhotoEncoder.rotateByExif(sized, bytes)
            }
        }.getOrNull()?.takeIf { it.width > 0 && it.height > 0 }
    }

    /**
     * 자른 자리대로 384×384 에 굽는다(메인 스레드 밖). [background] = 흰 바탕(팔레트 `AingColors.Light.surface` — 전체 보이기 여백 · 투명).
     * 줄이는 비율이 2배를 넘으면 쌍선형 한 번으로는 계단 무늬가 날 수 있어 먼저 반씩 줄인다. 품질은 85 → 80 → 75 → 70, 480KB 이하 첫 값.
     */
    fun render(src: Bitmap, frame: GroupPhotoCrop.Frame, viewportPx: Float, background: Int): ByteArray? = runCatching {
        if (viewportPx <= 0f || src.width <= 0 || src.height <= 0) return null
        val side = GroupPhotoPath.side
        val (s, tx, ty) = GroupPhotoCrop.outputTransform(frame, viewportPx, side)
        var cur = src
        while (s * src.width / cur.width < 0.5f && cur.width >= 2 && cur.height >= 2) {
            cur = Bitmap.createScaledBitmap(cur, cur.width / 2, cur.height / 2, true)
        }
        val sx = s * src.width / cur.width
        val sy = s * src.height / cur.height
        val out = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888)
        Canvas(out).apply {
            drawColor(background)
            drawBitmap(cur, Matrix().apply { postScale(sx, sy); postTranslate(tx, ty) }, Paint(Paint.FILTER_BITMAP_FLAG))
        }
        GroupPhotoJpegRules.pick { q ->
            ByteArrayOutputStream().use { o -> if (out.compress(Bitmap.CompressFormat.JPEG, q, o)) o.toByteArray() else null }
        }
    }.getOrNull()
}
