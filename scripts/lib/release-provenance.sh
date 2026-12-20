#!/usr/bin/env bash
# 맥 배포 산출물의 소스 출처(provenance) 공용 함수 — build-local.sh · package-notarized.sh · release-brew.sh 가 source 한다.
#
# 왜: 여러 세션이 한 체크아웃을 같이 쓴다. 남의 미커밋 소스가 섞인 바이너리가 태그와 다른 내용으로 나가거나, 같은 판 자산이
#     다른 바이너리로 조용히 바뀌어도(brew cask sha256 은 마지막 업로드에 맞춰지므로) 겉으로는 정상이었다. '깨끗한 워크트리에서
#     낸다'는 사람의 약속을 스크립트가 강제하고, 배포된 파일이 어느 커밋인지 거꾸로 추적할 근거를 남긴다(codex 리뷰 O01).
#
# 기록 위치
#   앱 Info.plist  AingSourceCommit(string, git rev-parse HEAD) · AingSourceDirty(bool) — build-local.sh 가 **서명 전에** 적는다.
#   dist/build-provenance.json  판 · build · commit · dirty · zip/dmg sha256 · 시각 — package-notarized.sh 가 적는다.
#   릴리스 자산  build-provenance.json · SHA256SUMS — release-brew.sh 가 zip · dmg 와 함께 올린다.
#
# 모든 함수는 진단을 stderr 로만 낸다(호출 스크립트의 stdout 계약 — 마지막 줄 = 경로 — 을 깨지 않는다).
# macOS 기본 /bin/bash 3.2 에서도 돈다(연관 배열 · mapfile 없음).

# 바이너리 입력 — 앱 번들에 들어가거나 번들의 내용을 정하는 경로(출처 경로). 두 군데서 쓴다.
#   1) 미커밋 판정: 여기에 미커밋 변경(추적 안 된 새 파일 포함)이 있으면 그 빌드는 dirty 다 —
#      SwiftPM 은 Sources 아래 추적 안 된 .swift 도 그대로 컴파일한다.
#   2) 커밋 사이 판정(aing_commit_relation): 빌드한 커밋과 지금 HEAD 사이에 여기가 하나도 안 바뀌었으면 같은 바이너리다.
# 들어간 것: Sources(코드·SwiftPM 리소스 번들) · Package.swift · Package.resolved · Resources ·
#   packaging/appicon/AppIcon.icns(build-local.sh 가 번들에 복사) · scripts/build-local.sh(Info.plist heredoc · 복사 목록) ·
#   scripts/package-notarized.sh(서명 옵션) · scripts/lib/release-provenance.sh(Info.plist 출처 키).
# 뺀 것: Tests — 어떤 제품(products)도 시험 타깃을 링크하지 않는다(CheckRenderTestSupport 도 시험 타깃만 쓴다). 시험·문서·랜딩만
#   바뀐 커밋이 패키징 뒤에 들어와도 바이너리는 같다(codex 리뷰 O01 둘째 판). CheckConfig.plist 는 git 이 아니라 .env.local 에서
#   오므로 여기서 잴 수 없다. DMG 껍데기(scripts/package-dmg.sh · packaging/dmg)는 앱 번들이 아니다 — DMG 안 앱은
#   release-brew.sh 가 zip 의 커밋과 따로 대조한다.
AING_PROVENANCE_PATHS=(Sources Package.swift Package.resolved Resources packaging/appicon/AppIcon.icns
  scripts/build-local.sh scripts/package-notarized.sh scripts/lib/release-provenance.sh)
AING_ZIP_APP_PLIST="aing-check/aing-check.app/Contents/Info.plist"
AING_PROVENANCE_PY="${AING_PROVENANCE_PY:-/usr/bin/python3}"
[[ -x "$AING_PROVENANCE_PY" ]] || AING_PROVENANCE_PY="$(command -v python3 || echo python3)"

# <root> 의 HEAD 커밋(40자). git 작업 트리가 아니면 1.
aing_source_commit() {
  git --no-optional-locks -C "$1" rev-parse --verify -q 'HEAD^{commit}'
}

# <root> 의 출처 경로 미커밋 목록(git status --porcelain 꼴). 깨끗하면 빈 출력. git 이 실패하면 1.
aing_source_dirty_paths() {
  git --no-optional-locks -C "$1" status --porcelain --untracked-files=normal -- "${AING_PROVENANCE_PATHS[@]}"
}

# <root> 의 지금 상태를 전역 AING_SOURCE_COMMIT · AING_SOURCE_DIRTY(true|false) 에 담는다. 늘 0.
# 출처를 모르면(git 아님 · status 실패) commit=unknown · dirty=true 로 친다 — 모르는 것은 깨끗한 것이 아니다.
aing_read_source_state() {
  local root="$1" dirty_paths
  AING_SOURCE_COMMIT="unknown"
  AING_SOURCE_DIRTY="true"
  if ! AING_SOURCE_COMMIT="$(aing_source_commit "$root" 2>/dev/null)" || [[ -z "$AING_SOURCE_COMMIT" ]]; then
    AING_SOURCE_COMMIT="unknown"
    echo "provenance: $root 의 git HEAD 를 읽지 못했다 — 출처 unknown · dirty 로 적는다" >&2
    return 0
  fi
  if ! dirty_paths="$(aing_source_dirty_paths "$root" 2>/dev/null)"; then
    echo "provenance: $root 의 git status 가 실패했다 — dirty 로 적는다" >&2
    return 0
  fi
  if [[ -n "$dirty_paths" ]]; then
    printf '%s\n' "$dirty_paths" | sed 's/^/provenance: 미커밋 /' >&2
    AING_SOURCE_DIRTY="true"
  else
    AING_SOURCE_DIRTY="false"
  fi
  return 0
}

# <root> 저장소에서 커밋 <from> 과 <to> 의 관계를 한 낱말로 stdout 에 찍는다. 늘 0.
#   same            같은 커밋
#   descendant      <from> 이 <to> 의 조상이고(git merge-base --is-ancestor) 그 사이 바이너리 입력(AING_PROVENANCE_PATHS)이
#                   하나도 다르지 않다(git diff --quiet) — 같은 바이너리다. 시험·문서·랜딩 커밋, main 을 합친 머지가 이 경우다.
#   inputs-changed  조상이지만 바이너리 입력이 다르다
#   not-ancestor    <from> 이 <to> 의 조상이 아니다(다른 가지 · 되감김)
#   unknown         판정하지 못했다(40자 커밋이 아님 · 이 저장소에 없는 커밋 · git 실패)
# set -e 인 스크립트에서 불려도 git 의 1 이 스크립트를 끝내지 않게 if 로 받는다.
aing_commit_relation() {
  local root="$1" from="$2" to="$3" rc
  if [[ ! "$from" =~ ^[0-9a-f]{40}$ || ! "$to" =~ ^[0-9a-f]{40}$ ]]; then echo unknown; return 0; fi
  if [[ "$from" == "$to" ]]; then echo same; return 0; fi
  if git --no-optional-locks -C "$root" merge-base --is-ancestor "$from" "$to" 2>/dev/null; then rc=0; else rc=$?; fi
  case "$rc" in
    0) ;;
    1) echo not-ancestor; return 0 ;;
    *) echo unknown; return 0 ;;
  esac
  if git --no-optional-locks -C "$root" diff --quiet --no-ext-diff --no-textconv "$from" "$to" -- "${AING_PROVENANCE_PATHS[@]}" 2>/dev/null; then
    rc=0
  else
    rc=$?
  fi
  case "$rc" in
    0) echo descendant ;;
    1) echo inputs-changed ;;
    *) echo unknown ;;
  esac
  return 0
}

# <Info.plist> 에 출처 두 키를 적고(있으면 바꾼다) 되읽어 확인한다. 서명 **전에** 불러야 한다(Info.plist 는 서명이 봉인한다).
aing_stamp_plist() {
  local plist="$1" commit="$2" dirty="$3" got_commit got_dirty
  case "$dirty" in true|false) ;; *) echo "provenance: dirty 값이 true/false 가 아니다: '$dirty'" >&2; return 1 ;; esac
  plutil -replace AingSourceCommit -string "$commit" "$plist" || return 1
  plutil -replace AingSourceDirty -bool "$dirty" "$plist" || return 1
  got_commit="$(aing_plist_value "$plist" AingSourceCommit)" || return 1
  got_dirty="$(aing_plist_value "$plist" AingSourceDirty)" || return 1
  if [[ "$got_commit" != "$commit" || "$got_dirty" != "$dirty" ]]; then
    echo "provenance: $plist 에 적은 값이 되읽히지 않는다(commit '$got_commit' dirty '$got_dirty')" >&2
    return 1
  fi
}

# <plist 파일 | -> 의 키 하나(raw). 없으면 1.
aing_plist_value() {
  plutil -extract "$2" raw -o - "$1" 2>/dev/null
}

# zip 안 aing-check/aing-check.app 의 Info.plist 키 하나. 없으면 1.
aing_zip_plist_value() {
  local out
  out="$(unzip -p "$1" "$AING_ZIP_APP_PLIST" 2>/dev/null | plutil -extract "$2" raw -o - - 2>/dev/null)" || return 1
  [[ -n "$out" ]] || return 1
  printf '%s' "$out"
}

aing_sha256() {
  local line
  line="$(shasum -a 256 "$1")" || return 1
  printf '%s' "${line%% *}"
}

# dist/build-provenance.json 을 (다시) 쓴다. 판 · build · 커밋 · dirty 는 **zip 안** 앱에서 읽는다(배포되는 그 파일이 기준).
# 인자: <out.json> <zip> [<dmg>]. 임시 파일에 쓰고 옮겨, 중간에 끊겨도 반쪽 파일이 남지 않는다.
aing_write_provenance() {
  local out="$1" zip="$2" dmg="${3:-}" version build commit dirty zip_sha zip_bytes dmg_name="" dmg_sha="" dmg_bytes=""
  version="$(aing_zip_plist_value "$zip" CFBundleShortVersionString)" || { echo "provenance: $zip 에서 버전을 못 읽었다" >&2; return 1; }
  build="$(aing_zip_plist_value "$zip" CFBundleVersion)" || { echo "provenance: $zip 에서 build 를 못 읽었다" >&2; return 1; }
  commit="$(aing_zip_plist_value "$zip" AingSourceCommit)" || { echo "provenance: $zip 안 앱에 AingSourceCommit 이 없다 — 출처 기록 전 build-local.sh 로 만든 앱이다" >&2; return 1; }
  dirty="$(aing_zip_plist_value "$zip" AingSourceDirty)" || { echo "provenance: $zip 안 앱에 AingSourceDirty 가 없다" >&2; return 1; }
  zip_sha="$(aing_sha256 "$zip")" || return 1
  zip_bytes="$(wc -c < "$zip" | tr -d ' ')"
  if [[ -n "$dmg" ]]; then
    dmg_name="$(basename "$dmg")"
    dmg_sha="$(aing_sha256 "$dmg")" || return 1
    dmg_bytes="$(wc -c < "$dmg" | tr -d ' ')"
  fi
  "$AING_PROVENANCE_PY" -I - "$out.tmp" "$version" "$build" "$commit" "$dirty" "${ALLOW_DIRTY_BUILD:-0}" \
      "$(basename "$zip")" "$zip_sha" "$zip_bytes" "$dmg_name" "$dmg_sha" "$dmg_bytes" <<'PY' || return 1
import json, sys, time
(out, version, build, commit, dirty, allow_dirty,
 zip_name, zip_sha, zip_bytes, dmg_name, dmg_sha, dmg_bytes) = sys.argv[1:13]
doc = {
    "schema": 1,
    "app": "aing-check",
    "version": version,
    "build": int(build) if build.isdigit() else build,
    "commit": commit,
    "dirty": dirty == "true",
    "allow_dirty_build": allow_dirty == "1",
    "zip": {"name": zip_name, "sha256": zip_sha, "bytes": int(zip_bytes)},
    "dmg": ({"name": dmg_name, "sha256": dmg_sha, "bytes": int(dmg_bytes)} if dmg_name else None),
    "created_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
}
with open(out, "w", encoding="utf-8") as f:
    json.dump(doc, f, ensure_ascii=False, indent=1, sort_keys=True)
    f.write("\n")
PY
  mv -f "$out.tmp" "$out"
  echo "provenance: $out — $version (build $build) commit ${commit:0:12} dirty=$dirty zip ${zip_sha:0:12}${dmg_sha:+ dmg ${dmg_sha:0:12}}" >&2
}

# provenance JSON 의 값 하나(점 경로: commit · zip.sha256 …). 없거나 null 이면 빈 출력. bool 은 true/false. 해석 실패면 1.
aing_provenance_field() {
  "$AING_PROVENANCE_PY" -I -c '
import json, sys
try:
    v = json.load(open(sys.argv[1], encoding="utf-8"))
except (OSError, ValueError):
    sys.exit(1)
for k in sys.argv[2].split("."):
    v = v.get(k) if isinstance(v, dict) else None
if v is None:
    v = ""
elif isinstance(v, bool):
    v = "true" if v else "false"
sys.stdout.write(str(v))
' "$1" "$2"
}

# release-brew.sh 사전점검 — 어긋난 점을 한 줄에 하나씩 stdout 에 찍고, 하나라도 있으면 1(없으면 0).
# 인자: <root> <zip> <provenance.json> <version> <build> <tag> <require_head 0|1> [<dmg>]
#   require_head=1: zip 의 소스 커밋이 <root> 의 HEAD 와 같거나, HEAD 의 조상이면서 그 사이 바이너리 입력이 하나도 안 바뀌어야
#   한다(aing_commit_relation same|descendant). 패키징 뒤 시험·문서 커밋이나 main 머지가 들어와도 다시 서명·공증하지 않고 낸다 —
#   태그는 그래도 zip 의 소스 커밋에 건다(release-brew.sh). 태그가 이미 있으면 그 커밋과 같아야 한다.
#   dirty 는 늘 false 여야 한다(ALLOW_DIRTY_BUILD 빌드는 릴리스할 수 없다).
aing_release_provenance_problems() {
  local root="$1" zip="$2" prov="$3" version="$4" build="$5" tag="$6" require_head="$7" dmg="${8:-}"
  local n=0 commit dirty head tag_commit got want pair relation
  commit="$(aing_zip_plist_value "$zip" AingSourceCommit || true)"
  dirty="$(aing_zip_plist_value "$zip" AingSourceDirty || true)"
  if [[ ! "$commit" =~ ^[0-9a-f]{40}$ ]]; then
    echo "zip 안 앱에 소스 커밋(AingSourceCommit)이 없다('${commit:-없음}') — 출처 기록 전 빌드다. './scripts/package-notarized.sh' 로 다시 만들어라."
    n=$((n + 1))
  fi
  if [[ "$dirty" != "false" ]]; then
    echo "zip 안 앱이 미커밋 소스가 있는 작업 트리에서 빌드됐다(AingSourceDirty=${dirty:-없음}) — 깨끗한 워크트리에서 다시 패키징해라. ALLOW_DIRTY_BUILD=1 빌드는 릴리스할 수 없다."
    n=$((n + 1))
  fi
  if [[ "$require_head" == "1" ]]; then
    head="$(git --no-optional-locks -C "$root" rev-parse --verify -q 'HEAD^{commit}' 2>/dev/null || true)"
    relation="$(aing_commit_relation "$root" "$commit" "$head")"
    case "$relation" in
      same|descendant) ;;
      inputs-changed)
        echo "zip 의 소스 커밋(${commit:0:12})과 이 작업 트리의 HEAD(${head:0:12}) 사이에 바이너리 입력(${AING_PROVENANCE_PATHS[*]})이 바뀌었다 — 지금 HEAD 로 다시 패키징하거나 빌드한 그 커밋(워크트리)에서 릴리스해라."
        n=$((n + 1)) ;;
      not-ancestor)
        echo "zip 의 소스 커밋(${commit:0:12})이 이 작업 트리의 HEAD(${head:0:12})의 조상이 아니다(다른 가지) — 빌드한 그 커밋(워크트리)에서 릴리스하거나 지금 HEAD 로 다시 패키징해라."
        n=$((n + 1)) ;;
      *)
        echo "zip 의 소스 커밋(${commit:0:12})과 이 작업 트리의 HEAD(${head:0:12})를 견주지 못했다(이 저장소에 없는 커밋?) — 빌드한 그 커밋(워크트리)에서 릴리스해라."
        n=$((n + 1)) ;;
    esac
  fi
  if tag_commit="$(git --no-optional-locks -C "$root" rev-parse --verify -q "refs/tags/$tag^{commit}" 2>/dev/null)"; then
    if [[ "$commit" != "$tag_commit" ]]; then
      echo "태그 $tag 가 이미 ${tag_commit:0:12} 를 가리킨다 — zip 의 소스 커밋(${commit:0:12})과 다르다. 태그를 옮기지 않는다(같은 판 다른 소스)."
      n=$((n + 1))
    fi
  fi
  if [[ ! -f "$prov" ]]; then
    echo "출처 기록 $prov 이 없다 — './scripts/package-notarized.sh' 가 zip 과 함께 쓴다."
    n=$((n + 1))
  elif ! aing_provenance_field "$prov" commit >/dev/null; then
    echo "출처 기록 $prov 을 해석하지 못했다."
    n=$((n + 1))
  else
    for pair in "commit=$commit" "version=$version" "build=$build" "dirty=false"; do
      want="${pair#*=}"
      got="$(aing_provenance_field "$prov" "${pair%%=*}")"
      if [[ "$got" != "$want" ]]; then
        echo "출처 기록의 ${pair%%=*} 가 '$got' 다(기대 '$want') — zip 과 다른 패키징의 기록이다."
        n=$((n + 1))
      fi
    done
    want="$(aing_sha256 "$zip" || true)"
    got="$(aing_provenance_field "$prov" zip.sha256)"
    if [[ -z "$want" || "$got" != "$want" ]]; then
      echo "zip sha256(${want:0:12})이 출처 기록(${got:0:12})과 다르다 — 패키징 뒤 zip 이 바뀌었다."
      n=$((n + 1))
    fi
    if [[ -n "$dmg" ]]; then
      want="$(aing_sha256 "$dmg" || true)"
      got="$(aing_provenance_field "$prov" dmg.sha256)"
      if [[ -z "$want" || "$got" != "$want" ]]; then
        echo "DMG sha256(${want:0:12})이 출처 기록(${got:0:12})과 다르다 — DMG 만 다시 만들었다면 출처 기록도 다시 써라(docs/release.md '소스 출처')."
        n=$((n + 1))
      fi
    fi
  fi
  [[ "$n" -eq 0 ]]
}

# SHA256SUMS(shasum -c 꼴, 이름만)를 <out> 에 쓴다. 인자: <out> <파일...>
aing_write_sha256sums() {
  local out="$1" f sha
  shift
  : > "$out" || return 1
  for f in "$@"; do
    sha="$(aing_sha256 "$f")" || return 1
    printf '%s  %s\n' "$sha" "$(basename "$f")" >> "$out"
  done
}

# 이미 있는 GitHub 릴리스의 자산과 이번 자산을 견준다(읽기 전용 — 원격 자산을 표준출력으로 받아 sha256 만 잰다).
# 인자: <tag> <repo> <파일...>
# 출력: 파일마다 한 줄 "<상태>\t<경로>\t<원격 sha256 | ->\t<로컬 sha256>"   상태 = new(원격에 없음) | same | differ
# gh 가 실패하면 1(부분 결과를 믿지 않는다).
aing_release_asset_plan() {
  local tag="$1" repo="$2" names f name local_sha remote_sha
  shift 2
  names="$(gh release view "$tag" --repo "$repo" --json assets --jq '.assets[].name')" || return 1
  for f in "$@"; do
    name="$(basename "$f")"
    local_sha="$(aing_sha256 "$f")" || return 1
    if printf '%s\n' "$names" | grep -Fx -- "$name" >/dev/null; then
      remote_sha="$(aing_remote_asset_sha256 "$tag" "$repo" "$name")" || return 1
      if [[ "$remote_sha" == "$local_sha" ]]; then
        printf 'same\t%s\t%s\t%s\n' "$f" "$remote_sha" "$local_sha"
      else
        printf 'differ\t%s\t%s\t%s\n' "$f" "$remote_sha" "$local_sha"
      fi
    else
      printf 'new\t%s\t-\t%s\n' "$f" "$local_sha"
    fi
  done
}

# 릴리스 자산 하나의 sha256(받아서 잰다 — 파일로 남기지 않는다). 받기가 실패하면 1.
aing_remote_asset_sha256() {
  local tag="$1" repo="$2" name="$3" out rc
  out="$(gh release download "$tag" --repo "$repo" --pattern "$name" --output - | shasum -a 256; echo "rc=${PIPESTATUS[0]}")"
  rc="${out##*rc=}"
  [[ "$rc" == "0" ]] || return 1
  out="${out%%$'\n'rc=*}"
  printf '%s' "${out%% *}"
}
