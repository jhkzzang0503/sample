#!/usr/bin/env bash
# qa 빠른 검사 — 「깨지는지」만 본다. 배포용 전체 빌드는 release.sh (build.sh) 에서만 (#165).
# 바뀐 쪽만: BE 바뀜 → compileJava(데몬 · 증분) · FE 바뀜 → tsc --incremental · 앱 소스 안 바뀜(문서 · 스크립트만) → 건너뜀.
# 레포 밖 고정 검사 폴더를 재사용한다(매번 새로 만들지 않음 · clean 하지 않음). BE · FE 는 동시에 돌리고 둘 다 끝날 때까지 기다린다.
#
#   bash scripts/check-build.sh <ref> [<기준>]     ref: refs/pull/<N>/merge · origin/<브랜치> · 태그 · 커밋  기준 기본: origin/qa
#   bash scripts/check-build.sh --judge [<기준> <ref>]   바뀐 쪽 판단만 출력(be · fe · none) — 파일 목록은 표준입력에서 읽으면 --judge 만
#   CHECK_DIR=<폴더>   고정 검사 폴더 (기본: 원래 레포 폴더 옆 .check-<레포 폴더 이름>)
#
# 검사 폴더가 깨졌으면(git 작업 폴더가 아니거나 체크아웃 실패) 멈추고 보고한다 — 지우지 않는다(사람이 확인).
# 라이브러리는 미리 받아 둔 것만 쓴다 (Gradle --offline · npm 캐시). 처음 한 번은 OFFLINE=0 으로.
# 종료 코드: 0 통과(건너뜀 포함) · 1 컴파일 실패 · 타입 오류 · 검사 폴더 오류 (보고하고 멈춤) · 2 인자 · git 오류
set -uo pipefail
# 종류: 검사
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  printf 'ERROR: %s\n' "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요" >&2; exit 2
fi
die()  { printf 'ERROR: %s\n' "$1" >&2; exit "${2:-2}"; }
usage() { sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; }

# 바뀐 파일 목록(표준입력) → be · fe · none (백엔드 폴더 · 프론트엔드 폴더 안이 바뀌었는지)
judge() {
  local f be=0 fe=0
  while IFS= read -r f; do
    case "$f" in backend/*) be=1 ;; frontend/*) fe=1 ;; esac
  done
  if [ "$be$fe" = 00 ]; then echo none; else echo "$([ "$be" = 1 ] && printf be)$([ "$be$fe" = 11 ] && printf ' ')$([ "$fe" = 1 ] && printf fe)"; fi
}

REF="" BASE="" JUDGE=0
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --judge) JUDGE=1; shift ;;
    -*) die "알 수 없는 옵션: $1 (-h 로 사용법)" ;;
    *) if [ -z "$REF" ]; then REF="$1"; elif [ -z "$BASE" ]; then BASE="$1"; else die "인자가 너무 많습니다: $1"; fi; shift ;;
  esac
done
if [ "$JUDGE" = 1 ] && [ -z "$REF" ]; then judge; exit 0; fi   # 표준입력의 파일 목록만 판단 (시험용)
[ -n "$REF" ] || { usage; die "검사할 ref 가 필요합니다"; }
BASE="${BASE:-origin/qa}"

git rev-parse --show-toplevel >/dev/null 2>&1 || die "git 레포 안에서 실행하세요"
MAIN="$(cd "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")" && pwd)"
CK="${CHECK_DIR:-$(dirname "$MAIN")/.check-$(basename "$MAIN")}"
HERE="$(cd "$(dirname "$0")" && pwd)"

git fetch --quiet --prune origin || die "git fetch 실패 (GitHub 연결 확인)"
if [ "${REF#refs/}" != "$REF" ]; then
  git fetch --quiet origin "+$REF:refs/build-check/head" || die "origin 에서 $REF 를 가져오지 못했습니다"
  SRC=refs/build-check/head
else SRC="$REF"; [ "${REF#origin/}" != "$REF" ] || git rev-parse --verify --quiet "$REF^{commit}" >/dev/null || SRC="origin/$REF"; fi
COMMIT="$(git rev-parse --verify --quiet "$SRC^{commit}")" || die "$REF 를 찾을 수 없습니다"
BASEC="$(git rev-parse --verify --quiet "$BASE^{commit}")" || die "기준 $BASE 를 찾을 수 없습니다"

PARTS="$(git diff --name-only "$BASEC" "$COMMIT" | judge)" || die "바뀐 파일을 읽지 못했습니다"
if [ "$JUDGE" = 1 ]; then echo "$PARTS"; exit 0; fi
echo "[검사] $REF ($(git rev-parse --short=8 "$COMMIT")) · 기준 $BASE · 바뀐 쪽: $PARTS"
if [ "$PARTS" = none ]; then echo "검사 결과: 앱 소스(backend · frontend) 안 바뀜 — 건너뜀"; exit 0; fi

# ---- 고정 검사 폴더 준비 (git 작업 폴더 · 없을 때만 만든다) ----
START=$SECONDS
if [ ! -e "$CK" ]; then
  git worktree add --quiet --detach "$CK" "$COMMIT" || die "검사 폴더를 만들지 못했습니다: $CK" 1
  echo "검사 폴더 새로 만듦: $CK (다음부터 재사용)"
fi
git -C "$CK" rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "검사 폴더가 깨졌습니다: $CK — 확인 후 사람이 지우고 다시 (스크립트는 지우지 않음)" 1
git -C "$CK" checkout --quiet --detach "$COMMIT" 2>"$CK.err" || { cat "$CK.err" >&2; rm -f "$CK.err"; die "검사 폴더를 $COMMIT 로 옮기지 못했습니다: $CK — 변경이 남아 있으면 사람이 확인" 1; }
rm -f "$CK.err"

# shellcheck disable=SC1091
. "$HERE/use-tools.sh" "$MAIN"
OFF="--offline"; [ "${OFFLINE:-1}" = 0 ] && OFF=""
LOG="$(mktemp -d)"; trap 'rm -rf "$LOG"' EXIT

# CHECK_BE_CMD · CHECK_FE_CMD — 시험용: 정해 두면 컴파일 · 타입 검사 대신 그 명령을 backend · frontend 폴더에서 실행 (scripts/test-scripts.sh)
be_check() { ( cd "$CK/backend" && if [ -n "${CHECK_BE_CMD:-}" ]; then bash -c "$CHECK_BE_CMD"; else ./gradlew -q $OFF compileJava; fi ) > "$LOG/be.log" 2>&1; }
fe_check() {
  cd "$CK/frontend" || return 1
  if [ -n "${CHECK_FE_CMD:-}" ]; then bash -c "$CHECK_FE_CMD"; return; fi
  local lock; lock="$(sha256sum package-lock.json | cut -d' ' -f1)"
  if [ ! -d node_modules ] || [ "$(cat "$CK/.lock-sha" 2>/dev/null)" != "$lock" ]; then
    local o="--prefer-offline"; [ "${OFFLINE:-1}" = 0 ] && o=""
    npm ci $o --no-audit --no-fund --loglevel=error > /dev/null || return 1
    printf '%s' "$lock" > "$CK/.lock-sha"
  fi
  npx --no-install tsc -p tsconfig.json --incremental --tsBuildInfoFile "$CK/.tsbuildinfo" --noEmit
}
PB="" PF=""
case " $PARTS " in *" be "*) be_check & PB=$! ;; esac
case " $PARTS " in *" fe "*) fe_check > "$LOG/fe.log" 2>&1 & PF=$! ;; esac
RB=0 RF=0
[ -z "$PB" ] || { wait "$PB" || RB=1; }
[ -z "$PF" ] || { wait "$PF" || RF=1; }

SEC=$(( SECONDS - START ))
FAIL=0
if [ -n "$PB" ]; then if [ "$RB" = 0 ]; then echo "BE compileJava: 통과"; else FAIL=1; echo "BE compileJava: 실패" >&2; tail -30 "$LOG/be.log" >&2; fi; fi
if [ -n "$PF" ]; then if [ "$RF" = 0 ]; then echo "FE tsc: 통과"; else FAIL=1; echo "FE tsc: 실패" >&2; tail -30 "$LOG/fe.log" >&2; fi; fi
[ "$FAIL" = 0 ] || { echo "검사 결과: 실패 (${SEC}초)" >&2; exit 1; }
echo "검사 결과: 통과 · 바뀐 쪽($PARTS) · ${SEC}초"
