#!/usr/bin/env bash
# 빌드 — origin 의 브랜치 · 태그를 임시 작업 폴더(worktree)에 꺼내 BE jar · FE 묶음을 만든다.
# 정책 위키 3장(빌드) · AI 작업 지침(docs/ai-work-guide.md) 3.6.
#
#   bash scripts/build.sh <브랜치 또는 태그>      dev → build/dev/ · QAS-* → build/qas/ · PROD-* → build/prod/
#   OUT_DIR=<폴더> bash scripts/build.sh <브랜치>   결과 폴더 지정 (qa 빌드 확인용 · build/ 를 건드리지 않음)
#   bash scripts/build.sh refs/pull/<PR 번호>/merge   GitHub 가 계산한 PR 머지 결과를 빌드 (qa 빌드 확인 · #56)
#   bash scripts/build.sh <커밋 40자리>   태그를 만들기 전에 그 커밋을 빌드 (release.sh · #165 — 성공해야 태그)
#   BUILD_ENV=<qas|prod>   결과 폴더 종류를 지정 (커밋으로 빌드할 때) · BUILD_LABEL=<이름>   build-info 의 ref (예: 만들 태그 이름)
#   --be · --fe   한쪽만 빌드
#
# 로컬 브랜치를 바꾸지 않는다(git checkout 하지 않음). push 되지 않은 커밋은 빌드되지 않는다.
# 라이브러리는 미리 받아 둔 것만 쓴다 (Gradle --offline · npm 캐시). 처음 한 번은 OFFLINE=0 으로.
# 결과: board-demo-backend.jar · board-demo-frontend.tar.gz · build-info.txt · SHA256SUMS.txt
# 레포 최상위 tools/ 에 JDK · Node 가 있으면 먼저 쓴다 (scripts/use-tools.sh · 작업 폴더에서도 원래 레포 폴더의 것).
# 실패하면 직전 결과 폴더는 그대로 남는다. 결과 파일 교체 중 실패하면 직전 결과로 되돌린다.
# 결과 폴더에 산출물이 아닌 파일이 있으면 경고만 한다(지우지 않음).
# 종료 코드: 0 성공 · 1 준비 단계 오류 · 2 빌드 · 검증 실패
# 종류: 일하는 명령
set -euo pipefail
# WSL 에서 실행하면 git 로그인 · 경로가 달라 엉뚱한 결과가 난다 → 멈춤 (Git Bash 로 실행)
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  printf 'ERROR: %s\n' "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요 — Git Bash 창에서 실행하거나, PowerShell · cmd 는 PATH 맨 앞에 C:\\Program Files\\Git\\bin 추가(README 「Windows 에서 실행」) 또는 scripts\\sh 사용" >&2; exit 2
fi

die()  { printf 'ERROR: %s\n' "$1" >&2; exit "${2:-1}"; }
usage() { sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'; }

REF="" BE=1 FE=1
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --be) FE=0; shift ;;
    --fe) BE=0; shift ;;
    -*) die "알 수 없는 옵션: $1 (-h 로 사용법)" ;;
    *) [ -z "$REF" ] || die "인자가 너무 많습니다: $1"; REF="${1#origin/}"; shift ;;
  esac
done
[ -n "$REF" ] || { usage; die "빌드할 브랜치 또는 태그가 필요합니다"; }

ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || die "git 레포 안에서 실행하세요"
MAIN="$(cd "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")" && pwd)"   # 원래 레포 폴더
case "$REF" in QAS-*) ENV=qas ;; PROD-*) ENV=prod ;; *) ENV=dev ;; esac
case "${BUILD_ENV:-}" in ""|dev|qas|prod) ENV="${BUILD_ENV:-$ENV}" ;; *) die "BUILD_ENV 는 dev · qas · prod: $BUILD_ENV" ;; esac
OUT="${OUT_DIR:-$MAIN/build/$ENV}"

git fetch --quiet --prune origin || die "git fetch 실패 (GitHub 연결 확인)"
git fetch --quiet --tags origin 2>/dev/null || true
if [ "${REF#refs/}" != "$REF" ]; then   # refs/pull/N/merge 등 — 서버가 계산한 ref 를 가져와 빌드
  git fetch --quiet origin "+$REF:refs/build-check/head" || die "origin 에서 $REF 를 가져오지 못했습니다"
  SRC="refs/build-check/head"
elif [[ "$REF" =~ ^[0-9a-f]{40}$ ]] && git cat-file -e "$REF^{commit}" 2>/dev/null; then SRC="$REF"
elif git rev-parse --verify --quiet "refs/tags/$REF" >/dev/null; then SRC="refs/tags/$REF"
elif git rev-parse --verify --quiet "origin/$REF" >/dev/null; then SRC="origin/$REF"
else die "origin 에 $REF 브랜치 · 태그가 없습니다 (push 했는지 확인)"; fi
COMMIT="$(git rev-parse "$SRC^{commit}")"

WT="$(mktemp -d)/src"; STAGE="$(mktemp -d)"
cleanup() { git worktree remove --force "$WT" >/dev/null 2>&1 || true; rm -rf "$(dirname "$WT")" "$STAGE"; }
trap cleanup EXIT
git worktree add --quiet --detach "$WT" "$COMMIT" || die "작업 폴더를 만들지 못했습니다"
echo "[빌드] $REF ($(git rev-parse --short=8 "$COMMIT")) → $OUT"

# shellcheck disable=SC1091
. "$(dirname "$0")/use-tools.sh" "$MAIN"
OFF="--offline"; [ "${OFFLINE:-1}" = 0 ] && OFF=""
if [ "$BE" = 1 ]; then
  ( cd "$WT/backend" && ./gradlew -q $OFF build ) || die "Backend 빌드 실패" 2
  cp "$(ls "$WT"/backend/build/libs/*.jar | grep -v -- '-plain\.jar$' | head -1)" "$STAGE/board-demo-backend.jar"
fi
if [ "$FE" = 1 ]; then
  NPMOFF="--prefer-offline"; [ "${OFFLINE:-1}" = 0 ] && NPMOFF=""
  ( cd "$WT/frontend" && npm ci $NPMOFF --no-audit --no-fund --loglevel=error >/dev/null && npm run -s build >/dev/null ) || die "Frontend 빌드 실패" 2
  tar -czf "$STAGE/board-demo-frontend.tar.gz" -C "$WT/frontend/dist" .
fi

{
  echo "env=$ENV"
  echo "ref=${BUILD_LABEL:-$REF}"
  echo "commit=$COMMIT"
  echo "builtAt=$(date '+%Y-%m-%dT%H:%M:%S%z')"
  echo "java=$(java -version 2>&1 | head -1)"
  echo "node=$(node -v 2>/dev/null || echo -)"
  echo "parts=$([ "$BE" = 1 ] && printf be)$([ "$FE" = 1 ] && printf ' fe')"
} > "$STAGE/build-info.txt"
( cd "$STAGE" && sha256sum board-demo-* > SHA256SUMS.txt && sha256sum -c --quiet SHA256SUMS.txt ) || die "SHA-256 검증 실패" 2

# ---- 결과 폴더 교체 — 같은 이름의 직전 파일은 임시 폴더로 옮겨 두고 새 파일을 넣는다. 중간에 실패하면 되돌린다 ----
mkdir -p "$OUT" || die "결과 폴더를 만들 수 없습니다: $OUT" 2
PREV="$(mktemp -d)"; KEEP_PREV=0; BACKED=(); PLACED=()
trap 'cleanup; [ "$KEEP_PREV" = 1 ] || rm -rf "$PREV"' EXIT
rollback_swap() {
  local f ok=0
  for f in "${PLACED[@]+"${PLACED[@]}"}"; do rm -f "$OUT/$f"; done
  for f in "${BACKED[@]+"${BACKED[@]}"}"; do mv -f "$PREV/$f" "$OUT/$f" || ok=1; done
  [ "$ok" = 0 ] || { KEEP_PREV=1; echo "주의: 직전 결과 파일을 되돌리지 못했습니다 · 임시 폴더에 남겨 둡니다: $PREV" >&2; }
}
swap_fail() { rollback_swap; die "$1" 2; }
for p in "$STAGE"/*; do
  f="${p##*/}"
  if [ -e "$OUT/$f" ]; then
    mv -f "$OUT/$f" "$PREV/$f" || swap_fail "직전 결과 파일을 옮기지 못했습니다 (다른 프로그램이 이 파일을 열고 있는지 확인): $OUT/$f"
    BACKED+=("$f")
  fi
  mv -f "$p" "$OUT/$f" || swap_fail "결과 파일을 넣지 못했습니다: $OUT/$f"
  PLACED+=("$f")
done
EXTRA=()
for p in "$OUT"/*; do
  [ -e "$p" ] || continue
  case "${p##*/}" in board-demo-backend.jar|board-demo-frontend.tar.gz|build-info.txt|SHA256SUMS.txt) ;; *) EXTRA+=("${p##*/}") ;; esac
done
[ "${#EXTRA[@]}" = 0 ] || echo "주의: 결과 폴더에 산출물이 아닌 것이 있습니다 (스크립트는 지우지 않음 · 반영 대상 아님): ${EXTRA[*]}" >&2
echo "빌드 성공: $OUT"
( cd "$OUT" && for f in board-demo-*; do printf '  %s · %s KB\n' "$f" "$(( $(wc -c < "$f") / 1024 ))"; done )
