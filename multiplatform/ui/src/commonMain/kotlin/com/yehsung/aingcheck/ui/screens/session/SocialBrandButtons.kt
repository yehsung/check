// 〔판 14 출시 전 R07〕 로그인 · 가입 화면의 구글 · 애플 단추 — 각 회사 공식 단추 지침의 로고 · 색(SCREENS §9 '애플 공식 모양 + 구글 단추').
//
//  - 구글: Google Identity 'Sign in with Google' 지침 — 네 색 'G' 로고 그대로(색 · 모양을 바꾸지 않는다) · 밝은 모드 흰 바탕 + #747775 테 + #1F1F1F 글 ·
//    어두운 모드 #131314 바탕 + #8E918F 테 + #E3E3E3 글. 글은 지침의 한국어 문구 꼴 'Google로 계속하기'.
//  - 애플: Sign in with Apple 지침(다른 플랫폼 단추) — 애플 로고 + 'Apple로 계속하기' · 밝은 모드 검정 바탕 + 흰 로고 · 글, 어두운 모드 흰 바탕 + 검정
//    (아이폰 시스템 단추 SignInWithAppleButton(.continue) 의 .black · .white 와 같은 갈래).
//  두 모드는 색만 다르고 자리 · 크기 · 글은 같다(대표 상시 규칙 #r_HxsSbcUerv2o). 높이 50 · 알약 꼴은 아이폰 단추와 같다.
package com.yehsung.aingcheck.ui.screens.session

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.theme.AingType

/** 공식 단추 글(각 회사 지침의 한국어 문구 꼴). */
object SocialBrandText {
    const val google = "Google로 계속하기"
    const val apple = "Apple로 계속하기"
}

/** 공식 단추 색(지침 값 그대로 — 앱 토큰이 아니다). */
internal object SocialBrandColors {
    val googleLightFill = Color(0xFFFFFFFF)
    val googleLightStroke = Color(0xFF747775)
    val googleLightText = Color(0xFF1F1F1F)
    val googleDarkFill = Color(0xFF131314)
    val googleDarkStroke = Color(0xFF8E918F)
    val googleDarkText = Color(0xFFE3E3E3)
    val appleLightFill = Color(0xFF000000)
    val appleLightInk = Color(0xFFFFFFFF)
    val appleDarkFill = Color(0xFFFFFFFF)
    val appleDarkInk = Color(0xFF000000)
}

private fun vector(name: String, viewport: Float, paths: List<Pair<Color, String>>): ImageVector {
    val builder = ImageVector.Builder(name = name, defaultWidth = viewport.dp, defaultHeight = viewport.dp, viewportWidth = viewport, viewportHeight = viewport)
    for ((color, d) in paths) builder.addPath(pathData = PathParser().parsePathString(d).toNodes(), fill = SolidColor(color))
    return builder.build()
}

/** 구글 'G' 로고(공식 네 색 — 바꾸지 않는다). */
internal val GoogleGLogo: ImageVector by lazy {
    vector(
        "GoogleG", 48f,
        listOf(
            Color(0xFFEA4335) to "M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z",
            Color(0xFF4285F4) to "M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z",
            Color(0xFFFBBC05) to "M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z",
            Color(0xFF34A853) to "M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z",
        ),
    )
}

/** 애플 로고(한 색 — 단추 글과 같은 색으로 칠한다). */
internal fun appleLogo(ink: Color): ImageVector = vector(
    "AppleLogo", 24f,
    listOf(
        ink to "M12.152 6.896c-.948 0-2.415-1.078-3.96-1.04-2.04.027-3.91 1.183-4.961 3.014-2.117 3.675-.546 9.103 1.519 12.09 1.013 1.454 2.208 3.09 3.792 3.039 1.52-.065 2.09-.987 3.935-.987 1.831 0 2.35.987 3.96.948 1.637-.026 2.676-1.48 3.676-2.948 1.156-1.688 1.636-3.325 1.662-3.415-.039-.013-3.182-1.221-3.22-4.857-.026-3.04 2.48-4.494 2.597-4.559-1.429-2.09-3.623-2.324-4.39-2.376-2-.156-3.675 1.09-4.61 1.09zM15.53 3.83c.843-1.012 1.4-2.427 1.245-3.83-1.207.052-2.662.805-3.532 1.818-.78.896-1.454 2.338-1.273 3.714 1.338.104 2.715-.688 3.559-1.701",
    ),
)

/** 소셜 단추 높이(아이폰 단추 50 과 같다). */
internal val SocialButtonHeight: Dp = 50.dp

@Composable
private fun BrandButton(
    label: String,
    fill: Color,
    ink: Color,
    stroke: Color?,
    enabled: Boolean,
    onClick: () -> Unit,
    modifier: Modifier,
    logo: @Composable () -> Unit,
) {
    Row(
        modifier.fillMaxWidth().height(SocialButtonHeight)
            .alpha(if (enabled) 1f else 0.45f)
            .clip(CircleShape)
            .background(fill, CircleShape)
            .then(if (stroke != null) Modifier.border(1.dp, stroke, CircleShape) else Modifier)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick),
        horizontalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        logo()
        Text(label, style = AingType.type16.copy(fontWeight = FontWeight.SemiBold), color = ink, maxLines = 1)
    }
}

/** 구글 단추(공식 'G' + 'Google로 계속하기'). */
@Composable
internal fun GoogleBrandButton(enabled: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val dark = AingTheme.colors.isDark
    BrandButton(
        SocialBrandText.google,
        fill = if (dark) SocialBrandColors.googleDarkFill else SocialBrandColors.googleLightFill,
        ink = if (dark) SocialBrandColors.googleDarkText else SocialBrandColors.googleLightText,
        stroke = if (dark) SocialBrandColors.googleDarkStroke else SocialBrandColors.googleLightStroke,
        enabled = enabled, onClick = onClick, modifier = modifier,
    ) { Image(GoogleGLogo, contentDescription = null, modifier = Modifier.size(20.dp)) }
}

/** 애플 단추(애플 로고 + 'Apple로 계속하기' · 밝은 = 검정 · 어두운 = 흰). */
@Composable
internal fun AppleBrandButton(enabled: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val dark = AingTheme.colors.isDark
    val ink = if (dark) SocialBrandColors.appleDarkInk else SocialBrandColors.appleLightInk
    BrandButton(
        SocialBrandText.apple,
        fill = if (dark) SocialBrandColors.appleDarkFill else SocialBrandColors.appleLightFill,
        ink = ink, stroke = null,
        enabled = enabled, onClick = onClick, modifier = modifier,
    ) { Image(appleLogo(ink), contentDescription = null, modifier = Modifier.size(20.dp)) }
}
