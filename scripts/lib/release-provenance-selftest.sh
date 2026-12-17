#!/usr/bin/env bash
# release-provenance.sh 자기 시험 — Developer ID · 공증 · 네트워크 없이 돈다.
#   가짜 git 저장소 · 가짜 .app/.zip/.dmg · 가짜 gh(원격 릴리스를 폴더로 흉내)로 출처 기록 · 릴리스 사전점검 · 자산 비교를 잰다.
#   release-brew.sh · package-notarized.sh · build-local.sh 는 실행하지 않고(서명·공증·빌드가 필요) 문법과 순서만 본다.
# 사용: bash scripts/lib/release-provenance-selftest.sh      (끝에 '통과 N · 실패 M', 실패가 있으면 종료 코드 1)
# 작업 폴더는 ${TMPDIR:-/tmp} 아래 새로 만들고 지우지 않는다(경로를 찍는다).
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$HERE/../.." && pwd)"
# shellcheck source=release-provenance.sh
source "$HERE/release-provenance.sh"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/aing-provenance-selftest.XXXXXX")"
echo "작업 폴더: $WORK"
PASS=0
FAIL=0
ok()   { PASS=$((PASS + 1)); echo "  통과: $1"; }
bad()  { FAIL=$((FAIL + 1)); echo "  실패: $1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
G() { git -C "$SRC" -c user.name=selftest -c user.email=selftest@example.invalid -c commit.gpgsign=false -c tag.gpgsign=false "$@"; }

# ---- 1. 가짜 소스 저장소
SRC="$WORK/src"
mkdir -p "$SRC/Sources/App" "$SRC/scripts" "$SRC/docs"
echo 'print("hi")' > "$SRC/Sources/App/main.swift"
echo '// swift-tools-version: 6.0' > "$SRC/Package.swift"
echo '#!/bin/bash' > "$SRC/scripts/build-local.sh"
echo 'doc' > "$SRC/docs/a.md"
git init -q "$SRC"
G add -A && G commit -q -m init
C1="$(G rev-parse HEAD)"

echo "[1] 작업 트리 상태 읽기"
aing_read_source_state "$SRC" 2>/dev/null
check "깨끗한 트리 → commit=HEAD · dirty=false" '[[ "$AING_SOURCE_COMMIT" == "$C1" && "$AING_SOURCE_DIRTY" == false ]]'
echo 'doc2' >> "$SRC/docs/a.md"
aing_read_source_state "$SRC" 2>/dev/null
check "출처 밖(docs) 변경은 dirty 가 아니다" '[[ "$AING_SOURCE_DIRTY" == false ]]'
G checkout -q -- docs/a.md
echo 'print("x")' >> "$SRC/Sources/App/main.swift"
aing_read_source_state "$SRC" 2>/dev/null
check "Sources 수정 → dirty=true" '[[ "$AING_SOURCE_DIRTY" == true ]]'
G checkout -q -- Sources/App/main.swift
echo 'let y = 1' > "$SRC/Sources/App/new.swift"
aing_read_source_state "$SRC" 2>/dev/null
check "Sources 에 추적 안 된 새 파일 → dirty=true (SwiftPM 이 컴파일한다)" '[[ "$AING_SOURCE_DIRTY" == true ]]'
mv "$SRC/Sources/App/new.swift" "$WORK/new.swift.moved"
echo 'x' >> "$SRC/scripts/build-local.sh"
aing_read_source_state "$SRC" 2>/dev/null
check "scripts/build-local.sh 수정 → dirty=true" '[[ "$AING_SOURCE_DIRTY" == true ]]'
G checkout -q -- scripts/build-local.sh
echo 'x' > "$SRC/Package.resolved"
aing_read_source_state "$SRC" 2>/dev/null
check "Package.resolved 새 파일 → dirty=true" '[[ "$AING_SOURCE_DIRTY" == true ]]'
mv "$SRC/Package.resolved" "$WORK/Package.resolved.moved"
aing_read_source_state "$SRC" 2>/dev/null
check "되돌린 뒤 다시 깨끗" '[[ "$AING_SOURCE_DIRTY" == false ]]'
mkdir -p "$WORK/not-git"
aing_read_source_state "$WORK/not-git" 2>/dev/null
check "git 이 아닌 폴더 → commit=unknown · dirty=true" '[[ "$AING_SOURCE_COMMIT" == unknown && "$AING_SOURCE_DIRTY" == true ]]'

# ---- 2. 가짜 앱 · zip · dmg
make_app() {  # <폴더> <commit> <dirty|none> <version> <build>
  local dir="$1" app
  app="$dir/stage/aing-check/aing-check.app"
  mkdir -p "$app/Contents/MacOS"
  echo "binary-$2-$3" > "$app/Contents/MacOS/check"
  cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleShortVersionString</key>
  <string>$4</string>
  <key>CFBundleVersion</key>
  <string>$5</string>
</dict>
</plist>
PLIST
  if [[ "$3" != none ]]; then aing_stamp_plist "$app/Contents/Info.plist" "$2" "$3" || return 1; fi
  ditto -c -k --keepParent "$dir/stage/aing-check" "$dir/aing-check.zip"
  printf 'fake-dmg-%s\n' "$2" > "$dir/aing-check.dmg"
}

echo "[2] 앱에 출처 적기 · zip 에서 읽기 · 출처 기록"
A="$WORK/a"; mkdir -p "$A"
make_app "$A" "$C1" false 9.9.9 999
check "zip 안 AingSourceCommit 을 읽는다" '[[ "$(aing_zip_plist_value "$A/aing-check.zip" AingSourceCommit)" == "$C1" ]]'
check "zip 안 AingSourceDirty(bool) 를 false 로 읽는다" '[[ "$(aing_zip_plist_value "$A/aing-check.zip" AingSourceDirty)" == false ]]'
check "잘못된 dirty 값은 적지 않는다" '! aing_stamp_plist "$A/stage/aing-check/aing-check.app/Contents/Info.plist" "$C1" maybe 2>/dev/null'
aing_write_provenance "$A/build-provenance.json" "$A/aing-check.zip" 2>/dev/null
check "zip 만의 출처 기록 — dmg 는 비어 있다" '[[ "$(aing_provenance_field "$A/build-provenance.json" dmg.sha256)" == "" && "$(aing_provenance_field "$A/build-provenance.json" zip.sha256)" == "$(aing_sha256 "$A/aing-check.zip")" ]]'
aing_write_provenance "$A/build-provenance.json" "$A/aing-check.zip" "$A/aing-check.dmg" 2>/dev/null
check "출처 기록: version · build · commit · dirty · dmg sha256" '[[ "$(aing_provenance_field "$A/build-provenance.json" version)" == 9.9.9 && "$(aing_provenance_field "$A/build-provenance.json" build)" == 999 && "$(aing_provenance_field "$A/build-provenance.json" commit)" == "$C1" && "$(aing_provenance_field "$A/build-provenance.json" dirty)" == false && "$(aing_provenance_field "$A/build-provenance.json" dmg.sha256)" == "$(aing_sha256 "$A/aing-check.dmg")" ]]'
check "임시 파일(.tmp)이 남지 않는다" '[[ ! -e "$A/build-provenance.json.tmp" ]]'
N="$WORK/none"; mkdir -p "$N"
make_app "$N" "$C1" none 9.9.9 999
check "출처 키가 없는 zip 은 기록을 쓰지 않는다" '! aing_write_provenance "$N/build-provenance.json" "$N/aing-check.zip" 2>/dev/null && [[ ! -e "$N/build-provenance.json" ]]'

echo "[3] 릴리스 사전점검(aing_release_provenance_problems)"
problems() { aing_release_provenance_problems "$SRC" "$1" "$2" 9.9.9 999 "${5:-v9.9.9}" "${3:-1}" "${4:-}"; }
check "깨끗 · HEAD 같음 · sha 같음 → 문제 0" 'problems "$A/aing-check.zip" "$A/build-provenance.json" 1 "$A/aing-check.dmg" >/dev/null'
OUT="$(problems "$A/aing-check.zip" "$A/build-provenance.json" 1 "$A/aing-check.dmg")"
check "문제 0 이면 아무것도 찍지 않는다" '[[ -z "$OUT" ]]'
check "판이 다르면 문제" '! aing_release_provenance_problems "$SRC" "$A/aing-check.zip" "$A/build-provenance.json" 9.9.8 999 v9.9.8 1 >/dev/null'
check "build 가 다르면 문제" '! aing_release_provenance_problems "$SRC" "$A/aing-check.zip" "$A/build-provenance.json" 9.9.9 998 v9.9.9 1 >/dev/null'
echo 'more' > "$SRC/docs/b.md"; G add docs/b.md; G commit -q -m second
C2="$(G rev-parse HEAD)"
OUT="$(problems "$A/aing-check.zip" "$A/build-provenance.json" 1)"
check "HEAD 가 앞서 가면(다른 커밋) 문제 — HEAD 언급" '[[ "$OUT" == *HEAD* ]]'
check "--server-only(require_head=0)는 HEAD 를 안 본다" 'problems "$A/aing-check.zip" "$A/build-provenance.json" 0 >/dev/null'
# 태그 이름은 시나리오마다 따로 만든다(가짜 저장소에서도 태그를 지우지 않는다).
G tag -a v9.9.9-other "$C2" -m other
OUT="$(problems "$A/aing-check.zip" "$A/build-provenance.json" 0 "" v9.9.9-other)"
check "이미 있는 태그가 다른 커밋이면 문제(require_head=0 이어도)" '[[ "$OUT" == *"v9.9.9-other"* ]]'
G tag -a v9.9.9-same "$C1" -m same
check "이미 있는 태그가 zip 의 커밋이면 통과" 'problems "$A/aing-check.zip" "$A/build-provenance.json" 0 "" v9.9.9-same >/dev/null'
G checkout -q "$C1"
check "HEAD 를 그 커밋으로 되돌리면 통과" 'problems "$A/aing-check.zip" "$A/build-provenance.json" 1 >/dev/null'

D="$WORK/dirty"; mkdir -p "$D"
make_app "$D" "$C1" true 9.9.9 999
ALLOW_DIRTY_BUILD=1 aing_write_provenance "$D/build-provenance.json" "$D/aing-check.zip" 2>/dev/null
OUT="$(problems "$D/aing-check.zip" "$D/build-provenance.json" 1)"
check "dirty 빌드는 ALLOW_DIRTY_BUILD 기록이 있어도 거절" '[[ "$OUT" == *AingSourceDirty* ]]'
check "출처 기록에 allow_dirty_build=true 가 남는다" '[[ "$(aing_provenance_field "$D/build-provenance.json" allow_dirty_build)" == true ]]'
OUT="$(problems "$N/aing-check.zip" "$A/build-provenance.json" 1)"
check "출처 키 없는 zip 은 거절" '[[ "$OUT" == *AingSourceCommit* ]]'
OUT="$(problems "$A/aing-check.zip" "$A/missing.json" 1)"
check "출처 기록이 없으면 거절" '[[ "$OUT" == *"출처 기록"* ]]'
cp "$A/aing-check.zip" "$WORK/tampered.zip"; printf 'x' >> "$WORK/tampered.zip"
OUT="$(problems "$WORK/tampered.zip" "$A/build-provenance.json" 1)"
check "패키징 뒤 zip 이 바뀌면(sha256) 거절" '[[ "$OUT" == *"zip sha256"* ]]'
printf 'other-dmg\n' > "$WORK/other.dmg"
OUT="$(problems "$A/aing-check.zip" "$A/build-provenance.json" 1 "$WORK/other.dmg")"
check "DMG sha256 이 기록과 다르면 거절" '[[ "$OUT" == *"DMG sha256"* ]]'
aing_write_provenance "$WORK/zip-only.json" "$A/aing-check.zip" 2>/dev/null
OUT="$(problems "$A/aing-check.zip" "$WORK/zip-only.json" 1 "$A/aing-check.dmg")"
check "기록에 DMG 가 없는데 DMG 를 올리려 하면 거절" '[[ "$OUT" == *"DMG sha256"* ]]'
check "SKIP_DMG(dmg 인자 없음)면 zip 만의 기록으로 통과" 'problems "$A/aing-check.zip" "$WORK/zip-only.json" 1 >/dev/null'
printf '{not json' > "$WORK/broken.json"
OUT="$(problems "$A/aing-check.zip" "$WORK/broken.json" 1)"
check "깨진 출처 기록은 거절" '[[ "$OUT" == *"해석하지 못했다"* ]]'

echo "[4] SHA256SUMS"
aing_write_sha256sums "$A/SHA256SUMS" "$A/aing-check.zip" "$A/aing-check.dmg" "$A/build-provenance.json"
check "shasum -c 로 검증된다(이름만, 세 줄)" '( cd "$A" && shasum -a 256 -c --quiet SHA256SUMS ) && [[ "$(wc -l < "$A/SHA256SUMS" | tr -d " ")" == 3 ]]'

echo "[5] 이미 있는 릴리스의 자산 비교(가짜 gh)"
FAKEBIN="$WORK/fakebin"; REMOTE="$WORK/remote"
mkdir -p "$FAKEBIN" "$REMOTE"
cat > "$FAKEBIN/gh" <<'GH'
#!/bin/bash
# 가짜 gh — $FAKE_GH_REMOTE 폴더가 원격 릴리스 자산이다. 네트워크에 닿지 않는다.
echo "$*" >> "$FAKE_GH_REMOTE.calls"
case "$1 $2" in
  "release view")
    [[ -n "${FAKE_GH_FAIL_VIEW:-}" ]] && exit 1
    ls -1 "$FAKE_GH_REMOTE" ;;
  "release download")
    shift 2; name=""
    while [[ $# -gt 0 ]]; do case "$1" in --pattern) name="$2"; shift 2;; *) shift;; esac; done
    [[ -n "${FAKE_GH_FAIL_DOWNLOAD:-}" ]] && exit 1
    cat "$FAKE_GH_REMOTE/$name" ;;
  *) echo "fake gh: 모르는 명령 $*" >&2; exit 2 ;;
esac
GH
chmod +x "$FAKEBIN/gh"
export FAKE_GH_REMOTE="$REMOTE"
cp "$A/aing-check.zip" "$REMOTE/aing-check.zip"            # 같은 zip
printf 'old-dmg\n' > "$REMOTE/aing-check.dmg"               # 다른 dmg
PLAN="$(PATH="$FAKEBIN:$PATH" aing_release_asset_plan v9.9.9 o/check "$A/aing-check.zip" "$A/aing-check.dmg" "$A/build-provenance.json")"
check "같음 · 다름 · 없음을 가른다" '[[ "$(printf "%s\n" "$PLAN" | cut -f1 | tr "\n" " ")" == "same differ new " ]]'
check "다름 줄에 이전 · 새 sha256 이 있다" '[[ "$(printf "%s\n" "$PLAN" | awk -F "\t" "\$1==\"differ\"{print \$3\" \"\$4}")" == "$(aing_sha256 "$REMOTE/aing-check.dmg") $(aing_sha256 "$A/aing-check.dmg")" ]]'
check "gh view 실패면 1(부분 결과를 안 믿는다)" '! FAKE_GH_FAIL_VIEW=1 PATH="$FAKEBIN:$PATH" aing_release_asset_plan v9.9.9 o/check "$A/aing-check.zip" >/dev/null'
check "원격 받기 실패면 1" '! FAKE_GH_FAIL_DOWNLOAD=1 PATH="$FAKEBIN:$PATH" aing_release_asset_plan v9.9.9 o/check "$A/aing-check.zip" >/dev/null'
check "aing_remote_asset_sha256 은 원격 파일의 sha256" '[[ "$(PATH="$FAKEBIN:$PATH" aing_remote_asset_sha256 v9.9.9 o/check aing-check.zip)" == "$(aing_sha256 "$A/aing-check.zip")" ]]'
check "자산 비교는 --clobber 를 쓰지 않는다(읽기만)" '! grep -q -- "--clobber" "$REMOTE.calls"'

echo "[6] 저장소 스크립트 — 문법(/bin/bash 3.2) · 순서 · 덮어쓰기 게이트"
for s in scripts/build-local.sh scripts/package-notarized.sh scripts/release-brew.sh scripts/lib/release-provenance.sh scripts/lib/release-provenance-selftest.sh; do
  check "/bin/bash -n $s" '/bin/bash -n "$REPO_ROOT/$s"'
done
code_lines() { grep -n -v '^[[:space:]]*#' "$REPO_ROOT/$1"; }
BL_STAMP="$(code_lines scripts/build-local.sh | grep -m1 'aing_stamp_plist' | cut -d: -f1)"
BL_PLIST="$(code_lines scripts/build-local.sh | grep -m1 'Contents/Info.plist" <<' | cut -d: -f1)"
BL_SIGN="$(code_lines scripts/build-local.sh | grep -m1 'codesign --force' | cut -d: -f1)"
check "build-local.sh: Info.plist 생성 뒤 · ad-hoc 서명 전에 출처를 적는다" '[[ -n "$BL_STAMP" && "$BL_PLIST" -lt "$BL_STAMP" && "$BL_STAMP" -lt "$BL_SIGN" ]]'
PN_GATE="$(code_lines scripts/package-notarized.sh | grep -m1 'APP_SOURCE_DIRTY" != "false"' | cut -d: -f1)"
PN_SIGN="$(code_lines scripts/package-notarized.sh | grep -m1 'codesign --force --deep --options runtime' | cut -d: -f1)"
check "package-notarized.sh: dirty 판정이 Developer ID 서명보다 앞" '[[ -n "$PN_GATE" && "$PN_GATE" -lt "$PN_SIGN" ]]'
check "package-notarized.sh: 출처 기록을 zip · DMG 뒤에 쓴다" '[[ "$(code_lines scripts/package-notarized.sh | grep -c aing_write_provenance)" == 2 ]]'
CLOBBER="$(code_lines scripts/release-brew.sh | grep -e '--clobber')"
check "release-brew.sh: --clobber 는 한 곳(교체 자산만)" '[[ "$(printf "%s\n" "$CLOBBER" | grep -c .)" == 1 && "$CLOBBER" == *RELEASE_REPLACE* ]]'
RB_CLOB="$(printf '%s\n' "$CLOBBER" | cut -d: -f1)"
RB_GATE="$(code_lines scripts/release-brew.sh | awk -F: -v c="$RB_CLOB" '$1 < c && /REPLACE_ASSETS:-0}" != "1"/ { n = $1 } END { print n }')"
check "release-brew.sh: --clobber 앞에 REPLACE_ASSETS=1 게이트" '[[ -n "$RB_GATE" ]]'
# grep -q 를 파이프 끝에 두지 않는다 — 일찍 끝나면 앞 단계가 SIGPIPE 로 죽고 pipefail 이 그걸 실패로 바꾼다(간헐 빨강·거짓 초록).
has_code() { code_lines "$1" | grep -F -- "$2" >/dev/null; }
tag_on_source() { has_code scripts/release-brew.sh 'git tag -a "$TAG" "${SOURCE_COMMIT:-'; }
assets_added() { has_code scripts/release-brew.sh 'RELEASE_ASSETS+=("$PROVENANCE")' && has_code scripts/release-brew.sh 'RELEASE_ASSETS+=("$SUMS_DIR/SHA256SUMS")'; }
check "release-brew.sh: 태그를 zip 의 소스 커밋에 건다" 'tag_on_source'
check "release-brew.sh: 출처 기록 · SHA256SUMS 를 자산에 붙인다" 'assets_added'
check "MAS 플래그를 모른다(V0351MASPackagingTests 와 같은 규칙)" '[[ "$(grep -v "^[[:space:]]*#" "$REPO_ROOT/scripts/lib/release-provenance.sh" | grep -c -e CHECK_MAS -e .build-mas -e dist/mas)" == 0 ]]'

echo
echo "통과 $PASS · 실패 $FAIL  (작업 폴더 $WORK)"
[[ "$FAIL" -eq 0 ]]
