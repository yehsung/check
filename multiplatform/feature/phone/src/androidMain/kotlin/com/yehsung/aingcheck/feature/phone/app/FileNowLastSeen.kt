package com.yehsung.aingcheck.feature.phone.app

import com.yehsung.aingcheck.core.stores.now.NowLastSeenStorage
import com.yehsung.aingcheck.feature.phone.widget.FileWidgetSnapshotFile
import java.io.File

/** 〔판 22〕 마지막에 본 '지금' 파일(앱 전용 폴더). 읽기 · 원자적 쓰기 · 지우기는 위젯 스냅숏과 같은 창구다([FileWidgetSnapshotFile]). */
class FileNowLastSeen(target: File) : NowLastSeenStorage {
    private val file = FileWidgetSnapshotFile(target)

    override fun read(): String? = file.read()?.decodeToString()
    override fun write(text: String) = file.writeAtomically(text.encodeToByteArray())
    override fun remove() = file.remove()
}
