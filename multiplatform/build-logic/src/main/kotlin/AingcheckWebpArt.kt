// 〔판 14 · 12-08 대표 #d_5JD3HtxWKRDU "그림도 화질 그대로 작은 형식으로 바꾸기"〕 Android 출시 판 그림을 무손실 WebP 로 바꾼다.
//
// 그림 원본은 맥 · 아이폰 PNG 그대로 둔다(git 사본 0 — A-X18). 출시 스크립트가 `-Paingcheck.webpArt=true` 를 줄 때만
// 빌드 폴더 사본에서 PNG → 무손실 WebP(`cwebp -lossless -exact`)로 바꾸고, 바꾼 그림을 다시 풀어 **픽셀(RGBA)이 원본과 한 점도 다르지 않은지**
// 잰 뒤에 PNG 를 지운다(다르면 빌드가 멈춘다). 읽는 쪽은 PNG 이름을 그대로 부르고 없으면 같은 이름의 `.webp` 를 읽는다(ui `PackagedArt`).
// 도구는 이 맥의 cwebp · dwebp(libwebp — brew install webp). 출시 빌드는 이 맥에서만 만든다(release-android.sh).

import org.gradle.api.GradleException
import org.gradle.api.Project
import org.gradle.api.provider.Provider
import java.io.File
import javax.imageio.ImageIO

/** 출시 스크립트가 켜는 스위치(기본 꺼짐 — 개발 빌드 · 시험은 PNG 그대로). */
fun Project.aingcheckWebpArt(): Provider<Boolean> =
    providers.gradleProperty("aingcheck.webpArt").map { it.trim() == "true" }.orElse(false)

object AingcheckWebpArt {
    /** [root] 아래 PNG 를 모두 무손실 WebP 로 바꾼다(같은 자리 · 이름만 `.webp`). 바꾼 수를 돌려준다. */
    fun convertTree(root: File): Int {
        val pngs = root.walkTopDown().filter { it.isFile && it.name.endsWith(".png") }.sortedBy { it.path }.toList()
        if (pngs.isEmpty()) return 0
        val cwebp = tool("cwebp")
        val dwebp = tool("dwebp")
        for (png in pngs) {
            val webp = File(png.parentFile, png.name.removeSuffix(".png") + ".webp")
            run(listOf(cwebp, "-quiet", "-lossless", "-exact", "-z", "9", "-metadata", "none", png.path, "-o", webp.path))
            val pam = File(png.parentFile, png.name + ".check.pam")
            run(listOf(dwebp, "-quiet", "-pam", webp.path, "-o", pam.path))
            val same = samePixels(png, pam)
            pam.delete()
            if (!same) throw GradleException("WebP 가 원본과 픽셀이 다르다(무손실이 아니다): ${png.path}")
            png.delete()
        }
        return pngs.size
    }

    private fun tool(name: String): String =
        listOf("/opt/homebrew/bin/$name", "/usr/local/bin/$name").firstOrNull { File(it).canExecute() }
            ?: throw GradleException("$name 이 없다 — 출시 판 그림을 WebP 로 바꾸려면 libwebp 가 필요하다(brew install webp)")

    private fun run(cmd: List<String>) {
        val p = ProcessBuilder(cmd).redirectErrorStream(true).start()
        val out = p.inputStream.bufferedReader().readText()
        if (p.waitFor() != 0) throw GradleException("${cmd.first()} 실패(${p.exitValue()}): ${out.take(400)}")
    }

    /** PNG(ImageIO — 감마 등 색 보정 없이 그대로)와 dwebp 가 푼 PAM(RGB_ALPHA 8비트)의 RGBA 를 점마다 견준다. */
    private fun samePixels(png: File, pam: File): Boolean {
        val image = ImageIO.read(png) ?: return false
        val bytes = pam.readBytes()
        var pos = 0
        val header = HashMap<String, String>()
        while (true) {
            val end = bytes.indexOfFirst(pos) { it == '\n'.code.toByte() }
            val line = String(bytes, pos, end - pos, Charsets.US_ASCII).trim()
            pos = end + 1
            if (line == "ENDHDR") break
            line.split(' ', limit = 2).takeIf { it.size == 2 }?.let { header[it[0]] = it[1] }
        }
        val w = header["WIDTH"]?.toInt() ?: return false
        val h = header["HEIGHT"]?.toInt() ?: return false
        if (w != image.width || h != image.height || header["DEPTH"] != "4" || header["MAXVAL"] != "255") return false
        if (bytes.size - pos != w * h * 4) return false
        for (y in 0 until h) for (x in 0 until w) {
            val argb = image.getRGB(x, y)
            val i = pos + (y * w + x) * 4
            val r = bytes[i].toInt() and 0xFF
            val g = bytes[i + 1].toInt() and 0xFF
            val b = bytes[i + 2].toInt() and 0xFF
            val a = bytes[i + 3].toInt() and 0xFF
            if (argb != ((a shl 24) or (r shl 16) or (g shl 8) or b)) return false
        }
        return true
    }

    private inline fun ByteArray.indexOfFirst(from: Int, pred: (Byte) -> Boolean): Int {
        for (i in from until size) if (pred(this[i])) return i
        throw GradleException("PAM 머리가 끝나지 않는다")
    }
}
