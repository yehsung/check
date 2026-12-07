// 원본: 없음 — 〔판 14 · B44 · 대표 #d_xxaXcoQz8DFj〕 끊긴 동안 모든 화면 위에 보이는 '연결 끊김' 한 줄(세 기기 같은 글자 — ConnectivityText).
// 셸이 위 막대 자리에 둔다(정지 띠와 같은 자리 — 화면을 그 높이만큼 내려 내용을 가리지 않는다). 손을 받지 않는다(누를 것이 없다 — 돌아오면 저절로 사라진다).
// 밝은 · 어두운 모드는 색만 다르고 구성이 같다(#r_HxsSbcUerv2o).
package com.yehsung.aingcheck.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.theme.AingTheme

object ConnectionLostTags {
    const val LINE = "connection-lost-line"
}

/** 한 줄: 구름 끊김 기호 + 글자. 화면 읽기는 뜨는 순간 한 번 읽는다(polite). */
@Composable
fun ConnectionLostLine(text: String, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    Row(
        modifier
            .fillMaxWidth()
            .background(colors.fill, RoundedCornerShape(12.dp))
            .padding(horizontal = 14.dp, vertical = 9.dp)
            .semantics(mergeDescendants = true) {
                contentDescription = text
                liveRegion = LiveRegionMode.Polite
            }
            .testTag(ConnectionLostTags.LINE),
        horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        AingIcon(AppIcon.CloudOffFill, contentDescription = null, size = 16.dp, tint = colors.label2)
        Text(text, style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold), color = colors.label, maxLines = 1)
    }
}
