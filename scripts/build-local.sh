#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# 단독 실행 시에도 anon key가 번들에 주입되도록 .env.local을 읽는다 (package-local.sh와 동일 패턴).
if [[ -z "${CHECK_SUPABASE_ANON_KEY:-}" && -f "$ROOT/.env.local" ]]; then
  set -a
  source "$ROOT/.env.local"
  set +a
fi

# 소스 출처(provenance) — 이 앱이 **이 작업 트리(워크트리)** 의 어느 커밋에서, 미커밋 소스 없이 만들어졌는지를 아래에서
# Info.plist 에 적는다(AingSourceCommit · AingSourceDirty). 빌드 **전** 상태를 재고, 빌드 뒤 한 번 더 재서 바이너리 입력이
# 바뀌었으면 dirty 로 친다(HEAD 가 움직인 것만으로는 아니다 — 아래). package-notarized.sh 는 dirty 면 멈추고, release-brew.sh 는
# 커밋이 HEAD 와 같거나 바이너리 입력이 같은 조상이고 태그와 같고 dirty 가 아니어야 낸다.
source "$ROOT/scripts/lib/release-provenance.sh"
aing_read_source_state "$ROOT"
BUILD_SOURCE_COMMIT="$AING_SOURCE_COMMIT"
BUILD_SOURCE_DIRTY="$AING_SOURCE_DIRTY"

# 유니버설(arm64+x86_64) 빌드 — 인텔 맥 팀원도 실행 가능해야 한다.
swift build -c release --arch arm64 --arch x86_64 >&2
# 산출물 경로는 **SwiftPM 이 말해 준 값**을 쓴다. 예전엔 .build/apple/Products/Release 를 적어 두었는데, Xcode 27 의
# 빌드 시스템은 같은 명령의 산출물을 .build/out/Products/Release 에 둔다 — 적어 둔 경로에는 옛 빌드가 그대로 남아 있어
# 0.3.23 패키지에 0.3.22 바이너리와 리소스가 **조용히** 들어갔다(Info.plist 버전은 이 스크립트가 쓰니 0.3.23 으로 보였다,
# 2026-09-15 nm 으로 발견). 경로를 묻고, 아래에서 산출물이 소스보다 새것인지까지 확인한다.
BUILD_PRODUCTS="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
if [[ ! -f "$BUILD_PRODUCTS/check" ]]; then
  echo "error: 빌드 산출물이 없다: $BUILD_PRODUCTS/check" >&2
  exit 1
fi
# 캐시 빌드(소스 변경 없음)는 바이너리를 다시 쓰지 않으므로 '빌드 시작보다 새것'으로는 못 잰다. 대신 **어떤 소스보다도
# 새것**이어야 한다 — 소스 하나라도 산출물보다 새로우면 그 산출물은 이번 소스로 만든 것이 아니다.
STALE_SOURCE="$(find "$ROOT/Sources" "$ROOT/Package.swift" -type f -newer "$BUILD_PRODUCTS/check" | head -n 1)"
if [[ -n "$STALE_SOURCE" ]]; then
  echo "error: $BUILD_PRODUCTS/check 가 소스보다 오래됐다(예: $STALE_SOURCE) — 옛 산출물을 복사하려 한다" >&2
  exit 1
fi

APP_DIR="$ROOT/dist/aing-check.app"
BIN_DIR="$APP_DIR/Contents/MacOS"
RES_DIR="$APP_DIR/Contents/Resources"

rm -rf "$APP_DIR"
mkdir -p "$BIN_DIR" "$RES_DIR"
cp "$BUILD_PRODUCTS/check" "$BIN_DIR/check"

# ★ 링크 SDK 스탬프를 **빌드한 SDK 로 고쳐 적는다.** Xcode 27 의 기본 빌드 시스템은 27.0 SDK 로 컴파일하면서 바이너리의
# LC_BUILD_VERSION 에 sdk 를 배포 최소 버전(14.0)으로 적는다(빈 패키지로도 재현, SDKROOT 로도 안 고쳐진다). AppKit·SwiftUI 는
# 그 숫자로 "옛 SDK 로 만든 앱"이라 판정해 호환 동작으로 돌아가고, 거기서는 MenuBarExtra 창이 콘텐츠가 줄어도 따라 줄지
# 않는다 — 0.3.23 에서 팝오버 위쪽이 비어 보이고 내용이 아래로 내려앉았다(2026-09-15 여러 사용자 신고. 최소 재현 앱의
# 스탬프만 14.0/26.5/27.0 으로 바꿔 14.0 에서만 재현되고 고친 사본은 정상임을 확인).
# `--build-system native` 는 답이 아니다 — `--arch` 를 둘 주면 native 를 줘도 기본 빌드 시스템으로 넘어가 똑같이 14.0 이다.
# 공증·버전·심볼 검사는 이 숫자를 안 보므로 고친 뒤 여기서 다시 잰다. vtool 이 무효화한 서명은 아래 codesign 이 새로 한다.
SDK_VERSION="$(xcrun --sdk macosx --show-sdk-version)"
MIN_OS="$(vtool -show-build "$BIN_DIR/check" | awk '$1 == "minos" { print $2 }' | sort -u)"
if [[ -z "$MIN_OS" || "$MIN_OS" == *$'\n'* ]]; then
  echo "error: $BIN_DIR/check 의 minos 를 하나로 읽지 못했다: [$MIN_OS]" >&2
  exit 1
fi
vtool -set-build-version macos "$MIN_OS" "$SDK_VERSION" -replace -output "$BIN_DIR/check.stamped" "$BIN_DIR/check" >&2
mv "$BIN_DIR/check.stamped" "$BIN_DIR/check"
SDK_STAMPS="$(vtool -show-build "$BIN_DIR/check" | awk '$1 == "sdk" { print $2 }' | sort -u | tr '\n' ' ')"
MIN_STAMPS="$(vtool -show-build "$BIN_DIR/check" | awk '$1 == "minos" { print $2 }' | sort -u | tr '\n' ' ')"
if [[ "$SDK_STAMPS" != "$SDK_VERSION " || "$MIN_STAMPS" != "$MIN_OS " ]]; then
  echo "error: $BIN_DIR/check 스탬프가 sdk [${SDK_STAMPS% }] minos [${MIN_STAMPS% }] 이다 — 기대값 sdk $SDK_VERSION minos $MIN_OS" >&2
  exit 1
fi
lipo -info "$BIN_DIR/check" >&2

# SwiftPM 리소스 번들을 앱 번들 Resources로 복사한다.
# Bundle.module(과 CheckCore 의 자체 탐색기)이 Bundle.main.resourceURL 후보를 보므로
# codesign 이전에 Contents/Resources/ 아래에 있어야 한다.
#   · check_check.bundle     — 캐릭터 이미지(실행파일 타깃)
#   · check_CheckCore.bundle — 제공자 마크 그림(v0.3.46 안티그래비티 실물 캡처). 맥·폰·위젯이 다 링크하는
#     모듈은 CheckCore 하나뿐이라 거기 실었다. 폰·위젯은 Xcode 가 알아서 넣어 주지만 맥은 이 줄이 전부다.
for BUNDLE_NAME in check_check.bundle check_CheckCore.bundle; do
  RESOURCE_BUNDLE="$BUILD_PRODUCTS/$BUNDLE_NAME"
  if [[ -d "$RESOURCE_BUNDLE" ]]; then
    cp -R "$RESOURCE_BUNDLE" "$RES_DIR/"
  else
    # 경고로 넘기면 그림 없는 앱이 공증까지 통과해 나간다 — 멈춘다.
    echo "error: resource bundle not found at $RESOURCE_BUNDLE" >&2
    exit 1
  fi
done
# 뽑기 기계 그림 다섯 장이 앱 안에 실렸는가(v0.3.54). 빠지면 기계가 조용히 벡터로 그리고 공증·버전·스탬프 검사는 다 통과한다.
GACHA_ART_DIR="$RES_DIR/check_CheckCore.bundle/Contents/Resources/GachaMachine"
for GACHA_PNG in gacha_body gacha_knob gacha_capsule gacha_capsule_gold gacha_cap; do
  if [[ ! -s "$GACHA_ART_DIR/$GACHA_PNG.png" ]]; then
    echo "error: 뽑기 기계 그림이 앱에 없다: $GACHA_ART_DIR/$GACHA_PNG.png" >&2
    exit 1
  fi
done
# 황금 아잉이 후광 각도 칸 36장이 앱 안에 실렸는가(v0.3.55). 빠진 칸은 앱이 정면 후광으로 접어 — 옆모습 뒤에 날개 모양 빛 —
# 공증·버전·스탬프 검사는 다 통과한다. 이름은 GoldAingArt.haloResourceName(cell:) 와 같다(0° aing_gold-halo, 그다음 -010 … -350).
GOLD_ART_DIR="$RES_DIR/check_check.bundle/Contents/Resources"
for HALO_DEG in $(seq 0 10 350); do
  if [[ "$HALO_DEG" == 0 ]]; then HALO_PNG="aing_gold-halo"; else HALO_PNG="$(printf 'aing_gold-halo-%03d' "$HALO_DEG")"; fi
  if [[ ! -s "$GOLD_ART_DIR/$HALO_PNG.png" ]]; then
    echo "error: 황금 아잉이 후광 칸이 앱에 없다: $GOLD_ART_DIR/$HALO_PNG.png" >&2
    exit 1
  fi
done
# 무지개 아잉이 후광 각도 칸 36장도 같은 규약이다(v0.3.59). 이름은 RainbowAingArt.haloResourceName(cell:) 와 같다
# (0° aing_rainbow-halo, 그다음 -010 … -350). 빠지면 정면 후광으로 접혀 옆모습 뒤에 날개 모양 빛이 선다.
RAINBOW_ART_DIR="$RES_DIR/check_check.bundle/Contents/Resources"
for HALO_DEG in $(seq 0 10 350); do
  if [[ "$HALO_DEG" == 0 ]]; then HALO_PNG="aing_rainbow-halo"; else HALO_PNG="$(printf 'aing_rainbow-halo-%03d' "$HALO_DEG")"; fi
  if [[ ! -s "$RAINBOW_ART_DIR/$HALO_PNG.png" ]]; then
    echo "error: 무지개 아잉이 후광 칸이 앱에 없다: $RAINBOW_ART_DIR/$HALO_PNG.png" >&2
    exit 1
  fi
done
# 빼빼로 아잉이 그림 세 장이 앱 안에 실렸는가(v0.3.77). 하나라도 빠지면 앱이 빼빼로를 못 그린다고 보고(PeperoAingFinish.isDrawable)
# 상점 능력 번호를 5 로 조용히 내린다 — 빼빼로 선물이 안 오고 공증·버전·스탬프 검사는 다 통과한다. 이름은 PeperoArt.Kind.bundleName 과 같다.
PEPERO_ART_DIR="$RES_DIR/check_check.bundle/Contents/Resources"
for PEPERO_PNG in aing_pepero-box aing_pepero-neutral aing_pepero-negative; do
  if [[ ! -s "$PEPERO_ART_DIR/$PEPERO_PNG.png" ]]; then
    echo "error: 빼빼로 아잉이 그림이 앱에 없다: $PEPERO_ART_DIR/$PEPERO_PNG.png" >&2
    exit 1
  fi
done
# 흑우 · 루비 아잉이 초상이 앱 안에 실렸는가(v0.3.78). 하나라도 빠지면 HwooAingArt/RubyAingArt.isDrawable 이 거짓이라 상점 능력 번호가
# 6 으로 조용히 내려간다 — 흑우 조각 교환 · 루비 1000 구매가 안 보이고 공증·버전·스탬프 검사는 다 통과한다. 이름은 <id>-<표정> 이다.
NEW_AING_ART_DIR="$RES_DIR/check_check.bundle/Contents/Resources"
for NEW_AING_PNG in aing_hwoo-neutral aing_hwoo-negative aing_ruby-neutral aing_ruby-negative; do
  if [[ ! -s "$NEW_AING_ART_DIR/$NEW_AING_PNG.png" ]]; then
    echo "error: 흑우·루비 아잉이 그림이 앱에 없다: $NEW_AING_ART_DIR/$NEW_AING_PNG.png" >&2
    exit 1
  fi
done
# 산타 보스전 게임 파일이 앱 안에 실렸는가(0.4.11). 빠지면 [도전]이 빈 창을 띄우고 공증·버전·스탬프 검사는 다 통과한다(입력 연결 검토 C5).
# 이름은 SantaBoss.resourceName(.html) 과 같다. 웹 다리 이름(window.SantaBoss)까지 보아 빈 파일 · 엉뚱한 파일도 거른다.
SANTA_HTML="$RES_DIR/check_check.bundle/Contents/Resources/santa-boss.html"
if [[ ! -s "$SANTA_HTML" ]] || ! grep -q "window.SantaBoss=" "$SANTA_HTML"; then
  echo "error: 산타 보스전 게임 파일이 앱에 없다: $SANTA_HTML" >&2
  exit 1
fi
# 맥은 맥용 파일이다(0.4.12). 폰용 파일이 이름이 같아 바뀌어 들어가면 겉으로는 안 보이고 마우스 · 키보드만 옛 빠르기로 돈다.
if ! grep -qF "pl.vx=Math.max(-SPD,Math.min(SPD,pl.vx))" "$SANTA_HTML" || ! grep -qF "const SPD=240;" "$SANTA_HTML"; then
  echo "error: 앱에 든 산타 보스전 파일이 맥용(빠르기 240)이 아니다: $SANTA_HTML" >&2
  exit 1
fi

if [[ -n "${CHECK_SUPABASE_ANON_KEY:-}" ]]; then
  CONFIG_PLIST="$RES_DIR/CheckConfig.plist"
  plutil -create xml1 "$CONFIG_PLIST"
  plutil -insert CHECK_SUPABASE_ANON_KEY -string "$CHECK_SUPABASE_ANON_KEY" "$CONFIG_PLIST"
fi

# 앱 아이콘 (원본: packaging/appicon/icon-1024.png → iconutil 산출물 커밋본)
cp "$ROOT/packaging/appicon/AppIcon.icns" "$RES_DIR/AppIcon.icns"

cat > "$APP_DIR/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>check</string>
  <key>CFBundleIdentifier</key>
  <string>kingcheck</string>
  <key>CFBundleName</key>
  <string>aing-check</string>
  <key>CFBundleDisplayName</key>
  <string>aing-check</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleShortVersionString</key>
  <string>0.4.12</string>
  <key>CFBundleVersion</key>
  <string>156</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>LSUIElement</key>
  <true/>
</dict>
</plist>
PLIST

# 소스 출처를 Info.plist 에 적는다 — **서명 전**이어야 한다(Info.plist 는 서명이 봉인한다). 출처 경로에 미커밋이 생겼으면
# 이 앱은 그 커밋 그대로가 아니다 — dirty 로 적는다. 빌드 중에 HEAD 가 움직였어도(메인 체크아웃에서 다른 세션이 문서·시험을
# 커밋하는 일은 흔하다) 빌드 시작 커밋이 새 HEAD 의 조상이고 그 사이 바이너리 입력이 하나도 안 바뀌었으면 같은 바이너리다 —
# 빌드 시작 커밋을 적고 dirty 로 치지 않는다. 다른 가지로 갔거나 입력이 바뀌었거나 판정을 못 하면 dirty 다.
aing_read_source_state "$ROOT"
if [[ "$AING_SOURCE_COMMIT" != "$BUILD_SOURCE_COMMIT" ]]; then
  HEAD_MOVE="$(aing_commit_relation "$ROOT" "$BUILD_SOURCE_COMMIT" "$AING_SOURCE_COMMIT")"
  if [[ "$HEAD_MOVE" == "descendant" ]]; then
    echo "알림: 빌드하는 동안 HEAD 가 ${BUILD_SOURCE_COMMIT:0:12} → ${AING_SOURCE_COMMIT:0:12} 로 앞서 갔지만 바이너리 입력은 같다 — 빌드 시작 커밋을 적는다" >&2
  else
    echo "경고: 빌드하는 동안 HEAD 가 ${BUILD_SOURCE_COMMIT:0:12} → ${AING_SOURCE_COMMIT:0:12} 로 바뀌었다($HEAD_MOVE) — dirty 로 적는다" >&2
    BUILD_SOURCE_DIRTY="true"
  fi
fi
if [[ "$AING_SOURCE_DIRTY" == "true" ]]; then
  BUILD_SOURCE_DIRTY="true"
fi
aing_stamp_plist "$APP_DIR/Contents/Info.plist" "$BUILD_SOURCE_COMMIT" "$BUILD_SOURCE_DIRTY"
echo "소스 출처: commit $BUILD_SOURCE_COMMIT dirty=$BUILD_SOURCE_DIRTY" >&2

# Apple Silicon에서 미서명 번들은 실행이 막히거나 Gatekeeper 경험이 나빠지므로
# ad-hoc 서명(--sign -)을 남긴다. Developer ID 서명/공증은 범위 밖(README 참고).
codesign --force --deep --sign - "$APP_DIR" >&2
codesign --verify --deep --strict "$APP_DIR" >&2

echo "$APP_DIR"
