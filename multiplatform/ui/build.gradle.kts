// ui — Compose 공용: theme·components·icons·fonts(W1-e) · screens/*(W3-a·b, §8-4) · games/*(W4) · shop·gacha·missions·weekly(W4-c).
// 스냅숏: Android 는 Robolectric + Roborazzi(호스트 시험), 데스크톱은 오프스크린 렌더(창 없음, java.awt.headless=true).
plugins {
    id("aingcheck.kmp-library")
    id("aingcheck.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
    id("io.github.takahirom.roborazzi")
}

kotlin {
    android {
        // Compose 리소스(글꼴·아이콘·캐릭터 그림)를 Android 자산으로 싣는다(W1-e). KMP 라이브러리는 기본이 꺼짐이라
        // 끄면 앱·호스트 시험에 composeResources 가 빠져 "Missing resource … Android context is not initialized" 로 죽는다(실측).
        androidResources { enable = true }
    }
    sourceSets {
        commonMain.dependencies {
            api(project(":core:stores"))
            api(libs.compose.runtime)
            api(libs.compose.foundation)
            api(libs.compose.ui)
            api(libs.compose.material3)
            api(libs.compose.components.resources)
            api(libs.jetbrains.lifecycle.runtime.compose)
        }
        getByName("desktopTest").dependencies {
            implementation(compose.desktop.currentOs)
            implementation(libs.compose.ui.test)
            implementation(libs.roborazzi.compose.desktop)
        }
        getByName("androidHostTest").dependencies {
            implementation(libs.roborazzi)
            implementation(libs.roborazzi.compose)
            implementation(libs.roborazzi.junit.rule)
            implementation(libs.androidx.compose.ui.test.junit4)
            implementation(libs.androidx.compose.ui.test.manifest)
            implementation(libs.androidx.test.core)
        }
    }
}

// --- 캐릭터·루비 그림: 맥 원본을 git 사본 없이 Compose 리소스로(A-X18, W1-e) ---
// src/commonMain/composeResources(글꼴·아이콘·라이선스) + 맥 원본 그림을 빌드 폴더 하나로 모으고 그 폴더를 commonMain 리소스 자리로 쓴다.
//   Sources/check/Characters/<id>/{manifest.json, portrait-*.png}           → files/characters/<id>/…
//   Sources/check/Resources/<aing·aing_gold·aing_rainbow·aing_cake_strawberry·aing_cake_choco>-<표정>.png → files/characters/<id>/portrait-<표정>.png
//     (케이크 둘은 0.3.66 생일 선물 전용 — 상점 번호 4(K9 · ShopProtocol.cakeProtocol)는 두 장이 그림 집합에 다 있어야 선다. 5차 int-d)
//   Sources/CheckMobileKit/Resources/Art/{ruby,ruby-48,ruby-96,stage-*-neutral}.png → files/art/…
//   Sources/CheckCore/Resources/Stickers/sticker-*.png(0.3.62 아잉이 이모티콘, G §8-2) → files/stickers/…
//   Sources/CheckCore/Resources/GachaMachine/gacha_*.png(0.3.54 캡슐 뽑기 기계 다섯 장, W4-c) → files/gacha/…
//   Sources/check/Resources/rummy-{rack,table}.png(0.3.69 아잉 큐브 받침대·펠트 폴백 사본, 합쳐 1.05MB) → files/art/…
//   Sources/check/Resources/aing_isul-<표정>.png(맥 0.3.74 이슬 아잉이 — '술 한잔' 선물 전용, 판 7) → files/characters/aing_isul/portrait-<표정>.png
//     (상점 번호 5(ShopProtocol.isulProtocol)는 이 두 장 + 케이크 둘까지 다 실려야 선다. Windows v1 은 CharacterArt.takesDrinkGift 로 번호 4 그대로)
// 아틀라스(atlas.png)는 싣지 않는다(살아 있는 캐릭터는 구운 자산 — W0-d·W5).
val repoDir = rootDir.parentFile
val aingFamily = listOf("aing", "aing_gold", "aing_rainbow", "aing_cake_strawberry", "aing_cake_choco")
// 이슬 초상 원본 폴더 — **그림을 갈아 끼우는 자리는 여기 하나다**(대표 결정 대기: 폰 그림의 '참이슬' 상표 글자 — 추천 '맥과 같이 그대로 +
// 대체 그림 준비'). 지금은 맥 그림(scripts/make-isul-aing.swift 산출) 그대로. 대체 그림으로 바꿀 때는 같은 이름(aing_isul-<표정>.png)
// 두 장이 든 폴더를 이 값으로 준다(속성 -Paingcheck.isulPortraitDir=<저장소 뿌리 기준 폴더> 로도 덮을 수 있다).
// ★ 맞바꿈(검토 ISUL-4): 맥 IsulArt 는 운영 Storage game-art/isul/{neutral,negative}.png 를 조건부로 받아 번들을 덮지만 Android 는 여기서
//   **굽는다** — Storage 로 그림을 바꾸면 맥만 바뀌고 Android 는 Play 판을 새로 내야 바뀐다('참이슬' 결정과 묶어 보고 · 받기 길은 그 뒤).
val isulPortraitSource: File = repoDir.resolve(
    (findProperty("aingcheck.isulPortraitDir") as String?) ?: "Sources/check/Resources",
)
val composeResourcesSynced = layout.buildDirectory.dir("generated/aingcheck/composeResources/commonMain")
val syncCharacterArt = tasks.register<Sync>("aingcheckSyncCharacterArt") {
    val leavesOutHiddenGames = project.aingcheckLeavesOutHiddenGames()
    inputs.property("aingcheck.leaveOutHiddenGames", leavesOutHiddenGames)
    description = "맥 원본 캐릭터·루비·이모티콘·뽑기 기계 그림과 ui 리소스를 Compose 리소스 폴더 하나로 모은다(git 사본 0, A-X18)."
    into(composeResourcesSynced)
    from("src/commonMain/composeResources")
    from(repoDir.resolve("Sources/check/Characters")) {
        include("*/manifest.json", "*/portrait-neutral.png", "*/portrait-negative.png")
        into("files/characters")
    }
    for (id in aingFamily) {
        from(repoDir.resolve("Sources/check/Resources")) {
            include("$id-neutral.png", "$id-negative.png")
            rename("^$id-(neutral|negative)\\.png$", "portrait-$1.png")
            into("files/characters/$id")
        }
    }
    from(isulPortraitSource) {
        include("aing_isul-neutral.png", "aing_isul-negative.png")
        rename("^aing_isul-(neutral|negative)\\.png$", "portrait-$1.png")
        into("files/characters/aing_isul")
    }
    // 판 8(아이폰 1.0.18 맞추기): 흑우(조각 교환 전용) · 루비(상점 1000) · 개발에 찌든 아잉이(누적 근무 100시간 미션 보상) — 맥 원본 그대로
    //   (폰 Portraits 와 바이트까지 같다). 빼빼로만 폰 판(상자에 글자 없는 그림 — 기억 pepero-aing-decisions '폰은 상자에 글자 없는 판')을 싣는다.
    //   상점 번호는 그림 집합에서 파생된다(ShopWire.protocolVersion) — 넷이 다 실려야 9.
    // 판 9(아이폰 1.0.19 맞추기): 지역 아잉이 둘(부산 갈매기 · 서울의 밤 — 우리 센터 선물, 번호 10) · 산타 아잉이(크리스마스 선물, 번호 11)도
    //   맥 원본 그대로(아이폰 1.0.19 의 폰 Portraits 와 바이트까지 같다 — 11-23 cmp). 다섯이 다 실려야 11.
    // 판 13(기능 조사 #d_KHHsREmO0EVL A01): 순록 아잉이(크리스마스 근무 미션 보상, 번호 12) — 맥 0.4.0 원본 그대로(b72e9bc0 의
    //   Sources/check/Resources/aing_reindeer-{neutral,negative}.png 를 이 가지로 가져옴). 산타까지 다 실리고 순록이 실려야 12.
    for (id in listOf("aing_hwoo", "aing_ruby", "aing_dev", "aing_busan", "aing_seoul", "aing_santa", "aing_reindeer")) {
        from(repoDir.resolve("Sources/check/Resources")) {
            include("$id-neutral.png", "$id-negative.png")
            rename("^$id-(neutral|negative)\\.png$", "portrait-$1.png")
            into("files/characters/$id")
        }
    }
    from(repoDir.resolve("Sources/CheckMobileShared/Resources/Portraits")) {
        include("aing_pepero-neutral.png", "aing_pepero-negative.png")
        rename("^aing_pepero-(neutral|negative)\\.png$", "portrait-$1.png")
        into("files/characters/aing_pepero")
    }
    from(repoDir.resolve("Sources/CheckMobileKit/Resources/Art")) {
        // aing-side.png: 플래피 아잉 옆모습(W4-b — 미니게임 캐릭터는 아잉 고정, MiniGameArt.FLAPPY_SIDE_PATH). 없으면 캔버스가 초록 원으로 폴백한다.
        // hub-*.webp: 새 디자인 게임 고르기 칸 그림 15장(앱 안 예비 — GAMES-HUB §6-3 · §6-4 C, 640 WebP). 빠지면 칸이 바탕 단색만 그린다.
        include("ruby.png", "ruby-48.png", "ruby-96.png", "stage-*-neutral.png", "aing-side.png", "hub-*.webp", "santa-entry-*.webp")
        // 내는 앱에 안 싣는 게임의 칸 그림(출시 스크립트만 켠다 — 빠져도 읽는 쪽은 바탕 단색이다).
        if (leavesOutHiddenGames.get()) exclude(AingcheckHiddenGames.artFiles)
        into("files/art")
    }
    from(repoDir.resolve("Sources/CheckCore/Resources/Stickers")) {
        include("sticker-*.png")
        into("files/stickers")
    }
    // 아잉 큐브 받침대·펠트 번들 사본(GamesRummyArt.bundlePath). 운영 그림은 Storage 에서 받아 캐시가 덮는다. 빠지면 Compose 폴백을 그린다.
    from(repoDir.resolve("Sources/check/Resources")) {
        include("rummy-rack.png", "rummy-table.png")
        into("files/art")
    }
    // 0.3.54 캡슐 뽑기 기계 그림 다섯 장(W4-c 패치 0001 — 맥 뽑기 창 · 폰 덮개와 같은 그림 `.bundled`). 빠지면 기계가 벡터로 그린다.
    from(repoDir.resolve("Sources/CheckCore/Resources/GachaMachine")) {
        include("gacha_*.png")
        into("files/gacha")
    }
    // K9(W2-c): 실제로 실린 초상 파일 목록 → files/characters/portraits.txt(한 줄에 `<id>-<표정>`). 상점 능력 번호는 손 목록이 아니라
    // 이 목록(= APK·데스크톱 jar 에 들어간 그림)에서 파생한다 — 초상 한 장을 빼고 빌드하면 번호가 저절로 내려간다(ShopWire.drawableCharacterIDs).
    doLast {
        val characters = destinationDir.resolve("files/characters")
        val portrait = Regex("^portrait-(.+)\\.png$")
        val names = characters.listFiles().orEmpty().filter { it.isDirectory }.flatMap { dir ->
            dir.listFiles().orEmpty().mapNotNull { f -> portrait.find(f.name)?.let { "${dir.name}-${it.groupValues[1]}" } }
        }.sorted()
        characters.mkdirs()
        characters.resolve("portraits.txt").writeText(names.joinToString("\n", postfix = "\n"))
    }
    // 〔판 14 · #d_5JD3HtxWKRDU〕 출시 판(release-android.sh 가 -Paingcheck.webpArt=true)만 files/ 아래 PNG 를 무손실 WebP 로 바꾼다 —
    // 목록(portraits.txt)은 위에서 PNG 이름으로 먼저 만든다. 읽는 쪽은 CharacterArt.readBytesOrNull → PackagedArt(PNG 이름 → 없으면 .webp).
    val webpArt = project.aingcheckWebpArt()
    inputs.property("aingcheck.webpArt", webpArt)
    doLast {
        if (webpArt.get()) {
            val n = AingcheckWebpArt.convertTree(destinationDir.resolve("files"))
            logger.lifecycle("aingcheck: 그림 $n 장을 무손실 WebP 로 바꿨다(files/)")
        }
    }
}

// 〔판 14 · #d_5JD3HtxWKRDU〕 compose 의 Android 자산 복사(copyAndroidMainComposeResourcesToAndroidAssets)는 앞 빌드의 낡은 파일을 지우지 않는다 —
// PNG ↔ WebP 를 오가면 두 벌이 실린다(12-08 dryrun 실측: 그림 63장이 PNG · WebP 두 벌 · 보편 APK 가 오히려 커졌다). 복사 전에 그 출력 폴더를 비운다.
tasks.matching { it.name.endsWith("ComposeResourcesToAndroidAssets") }.configureEach {
    val staleOutputs = outputs.files
    doFirst { staleOutputs.files.forEach { it.deleteRecursively() } }
}

compose.resources {
    packageOfResClass = "com.yehsung.aingcheck.ui.resources"
    publicResClass = true
    customDirectory(sourceSetName = "commonMain", directoryProvider = layout.dir(syncCharacterArt.map { it.destinationDir }))
}
