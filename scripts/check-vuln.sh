#!/usr/bin/env bash
# 라이브러리 취약점 확인 (#1254 · SEC-020 · 보안 개발 지침 3장) — OSV-Scanner 로 서버 · 화면의 실제 라이브러리 버전을 한 번에 본다.
# 검수 릴리스 전에 사람이 요청할 때 한 번 돌린다. PR · 머지 · 릴리스 스크립트에는 걸지 않는다.
#
#   bash scripts/check-vuln.sh [--offline]
#       서버: backend/gradle.lockfile(실행에 쓰는 라이브러리 · runtimeClasspath) · 화면: frontend/package-lock.json
#       --offline : 인터넷을 쓰지 않고 미리 받아 둔 취약점 목록으로만 본다(README 「취약점 확인」)
#   bash scripts/check-vuln.sh --get      실행 파일 받기(Windows) — 이 파일에 적힌 버전 · 주소 · 해시로만 받고, 해시가 맞을 때만 tools/osv-scanner/ 에 둔다 · 이미 있고 해시가 맞으면 받지 않는다
#   실행 파일: 레포 최상위 tools/osv-scanner/ 의 osv-scanner_windows_amd64.exe(git 에 올리지 않음 · 작업 폴더에서 돌리면 원래 레포 폴더의 tools/) → 없으면 PATH · 다른 것을 쓰려면 OSV_SCANNER_BIN=<경로>
# 종료 코드: 0 취약점 없음 · 1 취약점 있음(결과 표를 본다) · 2 검사하지 못함 — 「문제 없음」이 아니다
#   (실행 파일 없음(--get 으로 받기) · 실행 파일 해시가 다름 · 잠금 · 화면 파일이 없거나 비었음 · 잠금이 지금 푼 목록과 다름 · 인터넷 · 검사 실패 · 검사할 것이 없음)
set -u
HERE="$(cd "$(dirname "$0")" 2>/dev/null && pwd)" || exit 2
fail() { echo "❌ 검사하지 못함 — $*" >&2; echo "   이 결과는 「취약점 없음」이 아닙니다." >&2; exit 2; }

# 받을 실행 파일 — 버전 · 주소 · 해시는 이 파일에만 적는다(받는 쪽이 바꿀 수 없음). 올릴 때는 공식 릴리스의 osv-scanner_SHA256SUMS 와 맞춘다
OSV_VERSION="v2.7.1"
OSV_FILE="osv-scanner_windows_amd64.exe"
OSV_URL="https://github.com/google/osv-scanner/releases/download/$OSV_VERSION/$OSV_FILE"
OSV_SHA256="7121dcf420aefbbf89a7f0050c4d3094e079ff93afd334dfc96f16b02ec85800"
if [ "${GH_LIB_TEST:-}" = 1 ]; then   # 시험 모드(tests/common.sh)에서만 가짜 주소 · 해시를 쓴다 — 실제 실행에서는 환경 변수로 바꿀 수 없다
  OSV_URL="${CHECK_VULN_TEST_URL:-$OSV_URL}"; OSV_SHA256="${CHECK_VULN_TEST_SHA256:-$OSV_SHA256}"
fi

# --get : tools/osv-scanner/ 에 받는다 (원래 레포 폴더의 tools/ — 작업 폴더에서 해도 같은 자리)
get_bin() {
  local top common dir dest tmp got
  top="$(git -C "$HERE" rev-parse --show-toplevel 2>/dev/null)" || fail "레포 폴더를 찾지 못함"
  common="$(git -C "$top" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" && top="$(cd "$(dirname "$common")" 2>/dev/null && pwd)"
  dir="$top/tools/osv-scanner"; dest="$dir/$OSV_FILE"
  case "$(uname -s 2>/dev/null)" in
    MINGW*|MSYS*|CYGWIN*) ;;
    *) [ "${GH_LIB_TEST:-}" = 1 ] || fail "이 도구는 Windows 파일만 받습니다 — 다른 운영체제는 https://github.com/google/osv-scanner/releases/tag/$OSV_VERSION 에서 받아 해시를 직접 확인한 뒤, OSV_SCANNER_BIN=<경로> 로 주거나 PATH 에 두세요(README)" ;;
  esac
  if [ -f "$dest" ] && [ "$(sha256sum "$dest" | cut -d' ' -f1)" = "$OSV_SHA256" ]; then
    echo "이미 있음 — 해시가 맞아 다시 받지 않음: $dest"; exit 0
  fi
  mkdir -p "$dir" || fail "폴더를 만들지 못함: $dir"
  tmp="$dir/download.part"   # 찾는 이름(osv-scanner_windows_amd64.exe)과 다르게 — 받다 끊겨도 실행되지 않고, 끊기면(Ctrl-C 포함) 지움
  trap 'rm -f "$tmp"' EXIT INT TERM HUP
  echo "받는 중: $OSV_URL → $dest"
  curl -fL --silent --show-error -o "$tmp" "$OSV_URL" || { rm -f "$tmp"; fail "받지 못함(인터넷 · 주소) — 실행 파일을 두지 않음"; }
  got="$(sha256sum "$tmp" | cut -d' ' -f1)"
  if [ "$got" != "$OSV_SHA256" ]; then
    rm -f "$tmp"; fail "해시가 다름(받은 것 $got · 기대 $OSV_SHA256) — 받은 파일을 지웠고 실행하지 않음"
  fi
  mv -f "$tmp" "$dest" || { rm -f "$tmp"; fail "제자리에 두지 못함: $dest"; }
  echo "✅ 받음 · 해시 일치 ($OSV_VERSION · sha256 $got): $dest"; exit 0
}

OFFLINE=""
for a in "$@"; do
  case "$a" in
    -h|--help) awk 'NR>1 { if ($0 !~ /^#/) exit; sub(/^# ?/, ""); print }' "$0"; exit 0 ;;
    --get) get_bin ;;
    --offline) OFFLINE="--offline" ;;
    *) echo "알 수 없는 인자: $a (-h)" >&2; exit 2 ;;
  esac
done

ROOT="$(git -C "$HERE" rev-parse --show-toplevel 2>/dev/null)" || fail "레포 폴더를 찾지 못함"
# 실행 파일 — tools/osv-scanner/ 의 정해진 이름만 찾는다(이 폴더 → 원래 레포 폴더). 사람이 OSV_SCANNER_BIN · PATH 로 직접 준 것은 해시를 보지 않는다
BIN="${OSV_SCANNER_BIN:-}"; FROM_TOOLS=0
if [ -z "$BIN" ]; then
  tdirs="$ROOT/tools"
  common="$(git -C "$ROOT" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" \
    && tdirs="$tdirs $(cd "$(dirname "$common")" 2>/dev/null && pwd)/tools"
  for d in $tdirs; do
    [ -f "$d/osv-scanner/$OSV_FILE" ] && { BIN="$d/osv-scanner/$OSV_FILE"; FROM_TOOLS=1; break; }
  done
fi
[ -n "$BIN" ] || BIN="$(command -v osv-scanner 2>/dev/null || true)"   # tools/ 에 없으면 PATH
[ -n "$BIN" ] && [ -f "$BIN" ] || fail "osv-scanner 실행 파일이 없음 — 이 명령으로 받기: bash scripts/check-vuln.sh --get (PATH 에도 없음 · README 「취약점 확인」)"
if [ "$FROM_TOOLS" = 1 ] && [ "$(sha256sum "$BIN" | cut -d' ' -f1)" != "$OSV_SHA256" ]; then
  fail "tools/ 의 실행 파일 해시가 다름(바뀌었거나 받다 만 파일) — 실행하지 않음: $BIN — 지우고 다시: bash scripts/check-vuln.sh --get"
fi

LOCK="$ROOT/backend/gradle.lockfile"; NPM="$ROOT/frontend/package-lock.json"
[ -f "$LOCK" ] || fail "backend/gradle.lockfile 이 없음 (README 「취약점 확인」의 잠금 만들기)"
[ -f "$NPM" ] || fail "frontend/package-lock.json 이 없음"
# 안이 비어 있으면 「취약점 없음」이 거짓이 된다 — 양쪽 라이브러리 수를 세어 하나라도 0 이면 멈춘다
NSRV="$(tr -d '\r' < "$LOCK" | grep -c '=.*runtimeClasspath')"
NWEB="$(grep -c '^ *"node_modules/' "$NPM")"
[ "${NSRV:-0}" -gt 0 ] || fail "backend/gradle.lockfile 에 실행 라이브러리(=…runtimeClasspath)가 하나도 없음"
[ "${NWEB:-0}" -gt 0 ] || fail "frontend/package-lock.json 에 라이브러리(node_modules/ 항목)가 하나도 없음"

# 잠금이 지금 gradle 이 푼 실행 라이브러리와 같은지 — 다르면(버전을 바꾸고 잠금을 안 고침 · build.gradle 의 잠금 설정이 빠짐) 옛 버전을 검사하게 되므로 멈춘다
# shellcheck disable=SC1091
. "$HERE/use-tools.sh" "$ROOT" >/dev/null 2>&1 || true
GOUT="$(cd "$ROOT/backend" && ./gradlew printRuntimeLibs -q --console=plain 2>&1)" \
  || fail "서버 의존성을 읽지 못함(잠금이 build.gradle 과 다를 수 있음 — 고치려면 cd backend && ./gradlew dependencies --configuration runtimeClasspath --write-locks): $(printf '%s' "$GOUT" | tail -3 | tr '\n' ' ')"
RESOLVED="$(printf '%s\n' "$GOUT" | tr -d '\r' | sed -n 's/^LIB //p' | LC_ALL=C sort -u)"
LOCKED="$(tr -d '\r' < "$LOCK" | grep '=.*runtimeClasspath' | sed 's/=.*//' | LC_ALL=C sort -u)"
if [ -z "$RESOLVED" ] || [ "$RESOLVED" != "$LOCKED" ]; then
  fail "backend/gradle.lockfile 이 지금 gradle 이 푼 실행 라이브러리와 다름 — 다른 것: $(diff <(printf '%s\n' "$LOCKED") <(printf '%s\n' "$RESOLVED") | grep '^[<>]' | head -4 | tr '\n' ' ')— 고치려면: cd backend && ./gradlew dependencies --configuration runtimeClasspath --write-locks"
fi

echo "서버 ${NSRV}개(backend/gradle.lockfile) · 화면 ${NWEB}개(frontend/package-lock.json) — $([ -n "$OFFLINE" ] && echo '인터넷 없이(--offline)' || echo 'osv.dev 에 라이브러리 이름 · 버전을 물음')"
START=$SECONDS
cd "$ROOT" || fail "레포 폴더로 가지 못함"
# --no-resolve : 잠금 파일에 적힌 버전만 본다 — 버전을 따로 풀려고 다른 서비스에 묻지 않게
# shellcheck disable=SC2086
"$BIN" scan source --no-resolve $OFFLINE -L backend/gradle.lockfile -L frontend/package-lock.json
rc=$?
echo "걸린 시간: $((SECONDS - START))초"
case "$rc" in
  0) echo "✅ 취약점 없음 (서버 ${NSRV}개 · 화면 ${NWEB}개)"; exit 0 ;;
  1) echo "⚠️ 취약점이 있습니다 — 위 표를 확인하세요 (고치는 일은 이 이슈가 아님)"; exit 1 ;;
  *) fail "osv-scanner 종료 코드 $rc (127 실행 오류 — 인터넷이 막혀도 이 값이 나옴 · 128 검사할 것이 없음 · 129 취약점 목록 요청 실패)" ;;
esac
