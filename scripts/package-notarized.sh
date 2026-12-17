#!/usr/bin/env bash
# Developer ID 서명 + 공증 + 스테이플 패키징.
# 선행 조건:
#   1) 키체인에 "Developer ID Application" 인증서 존재 (Xcode > Accounts > Manage Certificates)
#   2) xcrun notarytool store-credentials check-notary --apple-id <애플ID> --team-id <팀ID> --password <앱암호> 1회 실행
# 소스 출처: 출처 경로(바이너리 입력 — scripts/lib/release-provenance.sh 의 AING_PROVENANCE_PATHS: Sources · Package.swift ·
#   Package.resolved · Resources · packaging/appicon/AppIcon.icns · 패키징 스크립트)에 미커밋이 있으면 서명·공증 전에 멈춘다.
#   로컬 시험용으로만 ALLOW_DIRTY_BUILD=1 로 넘길 수 있다 — 그 산출물은 release-brew.sh 가 거절한다.
#   끝나면 dist/build-provenance.json(판 · build · 커밋 · dirty · zip/dmg sha256 · 시각)을 쓴다.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [[ -z "${CHECK_SUPABASE_ANON_KEY:-}" && -f "$ROOT/.env.local" ]]; then
  set -a; source "$ROOT/.env.local"; set +a
fi

source "$ROOT/scripts/lib/release-provenance.sh"
PROVENANCE_JSON="$ROOT/dist/build-provenance.json"

# 빠른 사전 확인 — 빌드(몇 분)·공증(몇 분) 전에 멈춘다. 정본 판정은 아래에서 build-local.sh 가 앱에 적은 값으로 한 번 더 한다.
aing_read_source_state "$ROOT"
if [[ "$AING_SOURCE_DIRTY" == "true" ]]; then
  if [[ "${ALLOW_DIRTY_BUILD:-0}" == "1" ]]; then
    echo "경고: 출처 경로에 미커밋 소스가 있다 — ALLOW_DIRTY_BUILD=1 이라 계속한다. 이 산출물은 릴리스할 수 없다(release-brew.sh 가 거절)." >&2
  else
    echo "오류: 출처 경로(${AING_PROVENANCE_PATHS[*]})에 미커밋 소스가 있다(위 목록) — 그대로 빌드하면 남의 변경이 바이너리에 들어간다." >&2
    echo "  깨끗한 워크트리에서 패키징하라(docs/release.md). 로컬 시험용이면 ALLOW_DIRTY_BUILD=1 (릴리스 불가)." >&2
    exit 1
  fi
fi

IDENTITY="$(security find-identity -v -p codesigning | grep "Developer ID Application" | head -1 | sed 's/.*"\(.*\)"/\1/')"
if [[ -z "$IDENTITY" ]]; then
  echo "Developer ID Application 인증서가 없습니다. Xcode > Settings > Accounts > Manage Certificates에서 발급하세요." >&2
  exit 1
fi
echo "서명 인증서: $IDENTITY" >&2

# 지난 패키징의 기록이 새 zip 의 기록처럼 읽히지 않게, 빌드(= dist/ 를 새로 쓰기) 바로 앞에서 걷는다. 위 사전 확인·인증서
# 확인에서 멈춘 실행은 기록을 건드리지 않는다 — 이미 공증된 zip 의 기록이 남아 release-brew 가 그대로 낼 수 있다(codex 리뷰 O01).
# 여기서부터 중간에 멈추면 기록이 없어 release-brew 가 멈춘다(새 zip 과 옛 기록이 섞이지 않는다).
rm -f "$PROVENANCE_JSON" "$PROVENANCE_JSON.tmp"
APP_PATH="$("$ROOT/scripts/build-local.sh" | tail -n 1)"

# 정본 판정: build-local.sh 가 서명 전에 앱에 적은 출처. 빌드 사이에 미커밋이 생겼어도 여기서 잡는다.
APP_SOURCE_COMMIT="$(aing_plist_value "$APP_PATH/Contents/Info.plist" AingSourceCommit || true)"
APP_SOURCE_DIRTY="$(aing_plist_value "$APP_PATH/Contents/Info.plist" AingSourceDirty || true)"
echo "소스 출처: commit ${APP_SOURCE_COMMIT:-없음} dirty=${APP_SOURCE_DIRTY:-없음}" >&2
if [[ ! "$APP_SOURCE_COMMIT" =~ ^[0-9a-f]{40}$ || "$APP_SOURCE_DIRTY" != "false" ]]; then
  if [[ "${ALLOW_DIRTY_BUILD:-0}" == "1" ]]; then
    echo "경고: 이 앱은 깨끗한 커밋의 빌드가 아니다 — ALLOW_DIRTY_BUILD=1 이라 계속한다(릴리스 불가)." >&2
  else
    echo "오류: 이 앱은 깨끗한 커밋의 빌드가 아니다(commit '${APP_SOURCE_COMMIT:-없음}' dirty '${APP_SOURCE_DIRTY:-없음}') — 서명·공증하지 않고 멈춘다." >&2
    exit 1
  fi
fi

# ad-hoc 서명을 Developer ID + hardened runtime으로 교체 (공증 필수 조건)
codesign --force --deep --options runtime --timestamp --sign "$IDENTITY" "$APP_PATH" >&2
codesign --verify --deep --strict "$APP_PATH" >&2

# 공증 제출용 zip → 제출 --wait → 앱에 스테이플
NOTARIZE_ZIP="$ROOT/dist/aing-check-notarize.zip"
rm -f "$NOTARIZE_ZIP"
ditto -c -k --keepParent "$APP_PATH" "$NOTARIZE_ZIP"
echo "공증 제출 중 (보통 2~10분)..." >&2
# 키체인을 **명시한다**. 기본 키체인이 login.keychain-db 인데도 인자 없이 저장하면
# notarytool 이 "Success" 만 찍고 실제로는 조회되지 않는 자리에 넣는다(2026-09-10 실측 —
# store-credentials 는 성공, 같은 셸의 history 는 "No Keychain password item found").
# `--keychain` 을 주면 저장·조회가 같은 파일을 본다. 프로파일이 사라졌을 때의 복구도 같은 인자로:
#   xcrun notarytool store-credentials check-notary --apple-id <애플ID> --team-id <팀ID> \
#     --password '<앱 전용 암호>' --keychain "$HOME/Library/Keychains/login.keychain-db"
NOTARY_KEYCHAIN="${NOTARY_KEYCHAIN:-$HOME/Library/Keychains/login.keychain-db}"
xcrun notarytool submit "$NOTARIZE_ZIP" --keychain-profile "${NOTARY_PROFILE:-check-notary}" --keychain "$NOTARY_KEYCHAIN" --wait >&2
xcrun stapler staple "$APP_PATH" >&2
rm -f "$NOTARIZE_ZIP"
spctl --assess --type execute -v "$APP_PATH" >&2 || true

# 배포 zip (공증된 앱은 도우미 불필요하지만, 구버전 macOS 대비 동봉 유지)
STAGE="$ROOT/dist/.stage"
rm -rf "$STAGE" "$ROOT/dist/aing-check.zip"
mkdir -p "$STAGE/aing-check"
cp -R "$APP_PATH" "$STAGE/aing-check/"
ditto -c -k --keepParent "$STAGE/aing-check" "$ROOT/dist/aing-check.zip"
rm -rf "$STAGE"
# zip 만의 출처 기록을 먼저 쓴다(DMG 가 실패해도 SKIP_DMG=1 릴리스가 zip 을 대조할 수 있게). DMG 가 되면 아래에서 다시 쓴다.
aing_write_provenance "$PROVENANCE_JSON" "$ROOT/dist/aing-check.zip"

# 배포 DMG — 같은 스테이플된 앱으로 만든다. package-dmg.sh 가 DMG 를 따로 서명·공증·스테이플·검증하고,
# 하나라도 어긋나면 DMG 를 남기지 않고 실패한다. 여기서도 그 실패를 삼키지 않는다(zip 은 이미 만들어져 있다).
# stdout 계약(마지막 줄 = zip 경로)을 지키려고 DMG 경로는 stderr 로만 알린다.
if ! DMG_PATH="$("$ROOT/scripts/package-dmg.sh" "$APP_PATH" "$ROOT/dist/aing-check.dmg" | tail -n 1)" || [[ ! -f "$DMG_PATH" ]]; then
  echo "오류: 배포 DMG 를 만들지 못했습니다(위 로그). zip 은 만들어졌습니다: $ROOT/dist/aing-check.zip" >&2
  echo "  원인을 고쳐 DMG 만 다시: ./scripts/package-dmg.sh \"$APP_PATH\"" >&2
  echo "  급하면 DMG 없이 릴리스: SKIP_DMG=1 ./scripts/release-brew.sh <버전>" >&2
  exit 1
fi
echo "배포 DMG: $DMG_PATH" >&2
aing_write_provenance "$PROVENANCE_JSON" "$ROOT/dist/aing-check.zip" "$DMG_PATH"
echo "$ROOT/dist/aing-check.zip"
