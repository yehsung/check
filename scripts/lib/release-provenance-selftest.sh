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
mkdir -p "$SRC/Sources/App" "$SRC/Tests/AppTests" "$SRC/scripts" "$SRC/docs" "$SRC/packaging/appicon" "$SRC/landing"
echo 'print("hi")' > "$SRC/Sources/App/main.swift"
echo 'func testA() {}' > "$SRC/Tests/AppTests/A.swift"
echo '// swift-tools-version: 6.0' > "$SRC/Package.swift"
echo '#!/bin/bash' > "$SRC/scripts/build-local.sh"
echo '#!/bin/bash' > "$SRC/scripts/package-notarized.sh"
printf 'icns-1' > "$SRC/packaging/appicon/AppIcon.icns"
echo 'doc' > "$SRC/docs/a.md"
echo 'page' > "$SRC/landing/page.tsx"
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
printf 'icns-uncommitted' > "$SRC/packaging/appicon/AppIcon.icns"
aing_read_source_state "$SRC" 2>/dev/null
check "packaging/appicon/AppIcon.icns 수정 → dirty=true (번들에 복사된다)" '[[ "$AING_SOURCE_DIRTY" == true ]]'
G checkout -q -- packaging/appicon/AppIcon.icns
echo 'x' >> "$SRC/scripts/package-notarized.sh"
aing_read_source_state "$SRC" 2>/dev/null
check "scripts/package-notarized.sh 수정 → dirty=true (서명 옵션)" '[[ "$AING_SOURCE_DIRTY" == true ]]'
G checkout -q -- scripts/package-notarized.sh
echo 'func testB() {}' >> "$SRC/Tests/AppTests/A.swift"
echo 'func testC() {}' > "$SRC/Tests/AppTests/C.swift"
aing_read_source_state "$SRC" 2>/dev/null
check "Tests 수정 · 새 시험 파일은 dirty 가 아니다(바이너리 입력 아님)" '[[ "$AING_SOURCE_DIRTY" == false ]]'
G checkout -q -- Tests/AppTests/A.swift
mv "$SRC/Tests/AppTests/C.swift" "$WORK/C.swift.moved"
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
# 패키징(C1) 뒤 출시 가지에 커밋이 더 들어온다 — 0.4.5 · 0.4.6.1(시험 커밋) · 0.4.7(main 문서 머지) 꼴. 가지 이름은 rel.
G checkout -q -b rel
echo 'more' > "$SRC/docs/b.md"; G add docs/b.md; G commit -q -m docs
C2="$(G rev-parse HEAD)"
check "관계: 같은 커밋 → same" '[[ "$(aing_commit_relation "$SRC" "$C1" "$C1")" == same ]]'
check "관계: 문서만 바뀐 후손 → descendant" '[[ "$(aing_commit_relation "$SRC" "$C1" "$C2")" == descendant ]]'
check "패키징 뒤 문서 커밋(HEAD 의 조상 · 바이너리 입력 같음) → 통과" 'problems "$A/aing-check.zip" "$A/build-provenance.json" 1 "$A/aing-check.dmg" >/dev/null'
echo 'func testD() {}' >> "$SRC/Tests/AppTests/A.swift"; G add Tests; G commit -q -m test-only
check "패키징 뒤 시험만 고친 커밋 → 통과(Tests 는 바이너리 입력 아님)" 'problems "$A/aing-check.zip" "$A/build-provenance.json" 1 >/dev/null'
# main 쪽: C1 에서 갈라져 문서·랜딩만 고친 가지를 출시 가지에 합친다(0.4.7: 958ea98c0 패키징 → a1f720d7b 머지).
G checkout -q -b side "$C1"
echo 'new domain' >> "$SRC/landing/page.tsx"; echo 'readme' > "$SRC/docs/c.md"; G add landing docs; G commit -q -m side-docs
G checkout -q rel
G merge -q --no-ff --no-edit side
CM="$(G rev-parse HEAD)"
check "main 문서를 합친 머지 커밋 HEAD → 통과(0.4.7 꼴)" 'problems "$A/aing-check.zip" "$A/build-provenance.json" 1 >/dev/null'
OUT="$(problems "$A/aing-check.zip" "$A/build-provenance.json" 1)"
check "통과면 아무것도 찍지 않는다(머지 HEAD)" '[[ -z "$OUT" ]]'
G checkout -q -b icon "$CM"
printf 'icns-2' > "$SRC/packaging/appicon/AppIcon.icns"; G add packaging; G commit -q -m icon
check "관계: 아이콘이 바뀐 후손 → inputs-changed" '[[ "$(aing_commit_relation "$SRC" "$C1" "$(G rev-parse HEAD)")" == inputs-changed ]]'
OUT="$(problems "$A/aing-check.zip" "$A/build-provenance.json" 1)"
check "패키징 뒤 AppIcon.icns 커밋 → 문제(바이너리 입력 · HEAD 언급)" '[[ "$OUT" == *"바이너리 입력"* && "$OUT" == *HEAD* ]]'
G checkout -q rel
echo 'print("y")' >> "$SRC/Sources/App/main.swift"; G add Sources; G commit -q -m code
OUT="$(problems "$A/aing-check.zip" "$A/build-provenance.json" 1)"
check "패키징 뒤 Sources 커밋 → 문제(바이너리 입력)" '[[ "$OUT" == *"바이너리 입력"* ]]'
G checkout -q -b back "$CM"
echo 'print("y")' >> "$SRC/Sources/App/main.swift"; G add Sources; G commit -q -m code-then
G revert --no-edit HEAD >/dev/null
check "관계: Sources 를 바꿨다 되돌린 후손 → descendant(git diff 는 끝 상태만 본다)" '[[ "$(aing_commit_relation "$SRC" "$C1" "$(G rev-parse HEAD)")" == descendant ]]'
G checkout -q --orphan orphan
G commit -q -m same-tree-other-history
check "관계: 같은 내용의 다른 역사(조상 아님) → not-ancestor" '[[ "$(aing_commit_relation "$SRC" "$C1" "$(G rev-parse HEAD)")" == not-ancestor ]]'
OUT="$(problems "$A/aing-check.zip" "$A/build-provenance.json" 1)"
check "zip 의 커밋이 HEAD 의 조상이 아니면 문제" '[[ "$OUT" == *"조상이 아니다"* ]]'
check "관계: 저장소에 없는 커밋 → unknown" '[[ "$(aing_commit_relation "$SRC" 0123456789abcdef0123456789abcdef01234567 "$C1")" == unknown ]]'
check "관계: 40자 커밋이 아니면 → unknown" '[[ "$(aing_commit_relation "$SRC" unknown "$C1")" == unknown && "$(aing_commit_relation "$SRC" "$C1" "")" == unknown ]]'
X="$WORK/foreign"; mkdir -p "$X"
make_app "$X" 0123456789abcdef0123456789abcdef01234567 false 9.9.9 999
aing_write_provenance "$X/build-provenance.json" "$X/aing-check.zip" 2>/dev/null
OUT="$(problems "$X/aing-check.zip" "$X/build-provenance.json" 1)"
check "zip 의 커밋이 이 저장소에 없으면 문제(견주지 못함)" '[[ "$OUT" == *"견주지 못했다"* ]]'
ORPHAN="$(G rev-parse HEAD)"
# set -e 셸(build-local.sh · release-brew.sh)에서 git 의 1(조상 아님 · 다름)이 셸을 끝내면 안 된다.
sete_relation() { /bin/bash -c 'set -euo pipefail; source "$1"; aing_commit_relation "$2" "$3" "$4"; echo after' _ "$HERE/release-provenance.sh" "$SRC" "$1" "$2"; }
check "set -e 셸에서도 관계 판정(not-ancestor · inputs-changed)이 셸을 끝내지 않는다" '[[ "$(sete_relation "$C1" "$ORPHAN" | tr "\n" " ")" == "not-ancestor after " && "$(sete_relation "$C1" "$(G rev-parse icon)" | tr "\n" " ")" == "inputs-changed after " ]]'
G checkout -q rel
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
PN_PRE="$(code_lines scripts/package-notarized.sh | grep -m1 'AING_SOURCE_DIRTY" == "true"' | cut -d: -f1)"
PN_IDENT="$(code_lines scripts/package-notarized.sh | grep -m1 'security find-identity' | cut -d: -f1)"
PN_RM="$(code_lines scripts/package-notarized.sh | grep -m1 'rm -f "$PROVENANCE_JSON"' | cut -d: -f1)"
PN_BUILD="$(code_lines scripts/package-notarized.sh | grep -m1 'scripts/build-local.sh" | tail' | cut -d: -f1)"
check "package-notarized.sh: 지난 출처 기록은 dirty 사전 확인 · 인증서 확인 뒤, 빌드 바로 앞에서 걷는다" '[[ -n "$PN_RM" && -n "$PN_PRE" && "$PN_PRE" -lt "$PN_IDENT" && "$PN_IDENT" -lt "$PN_RM" && "$PN_RM" -lt "$PN_BUILD" ]]'
check "package-notarized.sh: 출처 기록을 걷는 줄은 하나뿐" '[[ "$(code_lines scripts/package-notarized.sh | grep -c "rm -f \"\$PROVENANCE_JSON\"")" == 1 ]]'
has_build_relation() { has_code scripts/build-local.sh 'aing_commit_relation "$ROOT" "$BUILD_SOURCE_COMMIT" "$AING_SOURCE_COMMIT"'; }
check "build-local.sh: 빌드 중 HEAD 가 움직이면 관계로 판정한다(움직임만으로 dirty 아님)" 'has_build_relation'
check "출처 경로에 AppIcon.icns 가 있고 Tests 는 없다" '[[ " ${AING_PROVENANCE_PATHS[*]} " == *" packaging/appicon/AppIcon.icns "* && " ${AING_PROVENANCE_PATHS[*]} " != *" Tests "* ]]'
ICON_COPY="$(code_lines scripts/build-local.sh | grep -c 'cp "$ROOT/packaging/appicon/AppIcon.icns"')"
check "build-local.sh 가 번들에 복사하는 저장소 파일(아이콘)이 출처 경로에 있다" '[[ "$ICON_COPY" == 1 ]]'

echo "[7] 실제 저장소 재생 — 지난 출시(0.4.5 · 0.4.6.1 · 0.4.7)의 '패키징 뒤 커밋'"
# 커밋이 이 저장소에 없으면(얕은 클론 등) 건너뛴다 — 통과로도 실패로도 세지 않는다.
real_rel() {  # <기대> <설명> <from> <to>
  local want="$1" from to
  if ! from="$(git -C "$REPO_ROOT" rev-parse --verify -q "$3^{commit}" 2>/dev/null)" \
     || ! to="$(git -C "$REPO_ROOT" rev-parse --verify -q "$4^{commit}" 2>/dev/null)"; then
    echo "  건너뜀: $2 — 커밋 $3 / $4 이 이 저장소에 없다"
    return 0
  fi
  check "$2 → $want" '[[ "$(aing_commit_relation "$REPO_ROOT" "$from" "$to")" == "$want" ]]'
}
real_rel descendant "0.4.7: 패키징 958ea98c0 → 릴리스 HEAD a1f720d7b(main 문서 머지)" 958ea98c0 a1f720d7b
real_rel descendant "0.4.6.1 꼴: c07fdada4 → a6db35f0c(시험 커밋 둘)" c07fdada4 a6db35f0c
real_rel descendant "0.4.5 꼴: e2a00dd1f → ba6233f90(시험 게이트 커밋)" e2a00dd1f ba6233f90
real_rel inputs-changed "반례: 0.4.6.1(a6db35f0c) → 0.4.7(958ea98c0) 는 소스가 바뀌었다" a6db35f0c 958ea98c0
real_rel not-ancestor "반례: 거꾸로(a1f720d7b → 958ea98c0)" a1f720d7b 958ea98c0
if git -C "$REPO_ROOT" rev-parse --verify -q '958ea98c0^{commit}' >/dev/null 2>&1 && git -C "$REPO_ROOT" rev-parse --verify -q 'a1f720d7b^{commit}' >/dev/null 2>&1; then
  # 0.4.7 을 사전점검 그대로 재생: zip 의 커밋 = 958ea98c0, 릴리스하는 작업 트리의 HEAD = a1f720d7b(임시 워크트리 없이 —
  # 이 저장소 객체를 빌려 쓰는 가짜 클론을 만들고 HEAD 만 a1f720d7b 로 둔다).
  R="$WORK/replay-0407"
  git clone -q --no-checkout --shared "$REPO_ROOT" "$R" 2>/dev/null
  git -C "$R" update-ref --no-deref HEAD "$(git -C "$REPO_ROOT" rev-parse a1f720d7b)"
  Z="$WORK/z0407"; mkdir -p "$Z"
  make_app "$Z" "$(git -C "$REPO_ROOT" rev-parse 958ea98c0)" false 0.4.7 151
  aing_write_provenance "$Z/build-provenance.json" "$Z/aing-check.zip" "$Z/aing-check.dmg" 2>/dev/null
  OUT="$(aing_release_provenance_problems "$R" "$Z/aing-check.zip" "$Z/build-provenance.json" 0.4.7 151 v0.4.7-replay 1 "$Z/aing-check.dmg")"; RC=$?
  check "0.4.7 재생: 사전점검 통과(예전엔 'HEAD 와 다르다'로 멈췄다)" '[[ "$RC" == 0 && -z "$OUT" ]]'
  check "0.4.7 재생: 태그를 걸 커밋은 zip 의 소스 커밋 958ea98c0" '[[ "$(aing_zip_plist_value "$Z/aing-check.zip" AingSourceCommit)" == "$(git -C "$REPO_ROOT" rev-parse 958ea98c0)" ]]'
else
  echo "  건너뜀: 0.4.7 사전점검 재생 — 커밋이 이 저장소에 없다"
fi

echo
echo "통과 $PASS · 실패 $FAIL  (작업 폴더 $WORK)"
[[ "$FAIL" -eq 0 ]]
