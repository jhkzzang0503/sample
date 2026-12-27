#!/usr/bin/env bash
# scripts/ 를 바꾼 AI 도구 변경의 스크립트 시험을 도구가 직접 돌려 PR 본문 줄을 만든다 (#334 · 지침 3.4-7 · 3.18).
# 바꾼 스크립트를 부르는 묶음을 이슈 브랜치에서 먼저 돌리고, 실패가 있는 묶음만 기준(prod)에서도 돌린다 (#402 · 레포 밖 임시 폴더에 내려받아 · 작업 폴더는 건드리지 않음).
# 묶음마다 한 줄을 출력한다 — 이 형식 하나만 prod 머지 조건으로 받는다(gh-lib.sh tool_tests_ok):
#   스크립트 시험: <묶음> 통과 N · 실패 M · 새 실패 K (기준 prod <커밋>)
# 통과 · 실패는 이슈 브랜치 쪽 · 새 실패 = 이슈 브랜치에서 실패했는데 기준에서는 실패하지 않은 사례(이름으로 비교).
#
#   bash scripts/tool-tests.sh <이슈 브랜치> [--base <기준>] [--bundles "<묶음…>"] [--print-bundles]
#   --base      기준 (기본 origin/prod)
#   --bundles   묶음을 직접 지정(시험 · 시간 줄이기용) — 기본은 바꾼 스크립트로 고름
#   --print-bundles  돌릴 묶음만 출력하고 끝냄
#   --dev-version  dev 판 시험 (#920) — 묶음은 이슈 브랜치가 바꾼 scripts 로 고르되 돌리는 코드는 dev 판의 AI 도구 경로만(scripts · docs · AGENTS.md · README.md · 이슈 · PR 틀 — 앱 파일은 내려받지 않음). 한 줄만 출력:
#               dev 판 시험(dev <커밋>): 묶음 n · 통과 n · 새 실패 n   (새 실패 = dev 판에서만 실패 · 기준 prod 와 이름 비교)
#               막지 않음 — 못 읽거나 못 돌면 「dev 판 시험 확인 못 함 (이유)」 한 줄 · 종료 코드는 0 (이슈 브랜치 · 기준을 못 찾는 등 인자 오류만 2)
#   --dev-ref   dev 판 시험의 dev 위치 (기본 origin/dev)
#   TOOL_TESTS_JOBS  동시에 돌릴 시험 수 (기본 4 · 코어가 적으면 코어 수 · 1 이상의 숫자가 아니면 기본)
#   TOOL_TESTS_NO_CACHE=1  저장해 둔 결과를 쓰지 않고 다시 돌림 (우연한 실패가 저장됐을 때)
# 결과 재사용 (#385): 묶음 결과를 git 공용 폴더(tool-tests-cache/)에 저장 — 이슈 브랜치 쪽은 scripts/ 트리 해시, 기준 쪽은 기준 커밋별.
#   같으면 다시 돌리지 않고 「(재사용)」을 stderr 에 표시(PR 본문 줄의 형식은 그대로). 다르거나 저장 파일이 깨졌으면 다시 돌린다.
# 열쇠 · 장부 (#1012): 열쇠 = 형식 번호 + 실행 환경(WSL/Git Bash) + 코드 열쇠(이슈 브랜치는 scripts 트리 + docs · AGENTS.md · README.md · 기준은 기준 커밋) — scripts/test-cache.sh.
#   저장 파일의 주인(사용자 · 레포)이 다르면 쓰지 않는다. 시험 장부(gate-log.sh ledger)에는 묶음마다 한 줄(부른 곳은 TEST_CALLER · 기본 tool-tests · 재사용이면 「예」)을 이 스크립트가 남긴다 — test-scripts.sh 는 TEST_SCRIPTS_INNER=1 로 불려 장부를 또 쓰지 않는다.
# 직전 새 실패 먼저 (#406): 새 실패가 난 묶음을 브랜치별로 기록(tool-tests-cache/newfail-<브랜치>)해 다음 실행에서 먼저 돌린다.
#   또 새 실패면 나머지를 돌리지 않고 「스크립트 시험:」 줄 없이 종료 1 (pr.sh 는 PR 을 만들지 않음). 기준에서도 실패하는 사례만이면 멈추지 않는다.
# 실패 로그 보존 (#472): 실패한 사례가 있거나 끝까지 못 돈 묶음의 로그를 git 공용 폴더(tool-tests-logs/)에 남기고 경로를 stderr 에 출력 — 최근 20개만(TOOL_TESTS_LOG_KEEP) · PR 본문에는 넣지 않음.
# 종료 코드: 0 줄을 만듦(처음 난 새 실패는 있어도 0 — 판정은 tool_tests_ok) · 1 직전 새 실패 묶음이 또 새 실패 · 2 인자 · git · 시험 실행 오류
set -uo pipefail
# 종류: 시험
die() { printf 'ERROR: %s\n' "$1" >&2; exit 2; }
B="" BASE="origin/prod" BUNDLES="" PRINT=0 DEVVER=0 DEVREF="origin/dev"
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) sed -n '2,26p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    --base) [ $# -ge 2 ] || die "--base 뒤에 기준을 적으세요"; BASE="$2"; shift 2 ;;
    --bundles) [ $# -ge 2 ] || die "--bundles 뒤에 묶음을 적으세요"; BUNDLES="$2"; shift 2 ;;
    --print-bundles) PRINT=1; shift ;;
    --dev-version) DEVVER=1; shift ;;
    --dev-ref) [ $# -ge 2 ] || die "--dev-ref 뒤에 위치를 적으세요"; DEVREF="$2"; shift 2 ;;
    -*) die "알 수 없는 옵션: $1" ;;
    *) [ -z "$B" ] || die "인자가 너무 많습니다: $1"; B="${1#origin/}"; shift ;;
  esac
done
[ -n "$B" ] || die "이슈 브랜치가 필요합니다"
git rev-parse --verify --quiet "origin/$B" >/dev/null || die "origin/$B 를 찾을 수 없습니다 (push 먼저)"
git rev-parse --verify --quiet "$BASE" >/dev/null || die "기준 $BASE 를 찾을 수 없습니다"
# dev 판 시험 (#920) — 돌리는 코드는 dev 판 · 막지 않는다(읽거나 돌리지 못하면 한 줄로 알리고 종료 0)
SRCREF="origin/$B"; TOOLPATHS="scripts docs AGENTS.md README.md .github/ISSUE_TEMPLATE .github/pull_request_template.md"; PATHS_IN=""
unknown() { printf 'dev 판 시험 확인 못 함 (%s)\n' "$1"; exit 0; }
if [ "$DEVVER" = 1 ]; then
  [ "$PRINT" = 0 ] || die "--dev-version 과 --print-bundles 는 함께 쓰지 않습니다"
  SRCREF="$DEVREF"
  git rev-parse --verify --quiet "$DEVREF^{commit}" >/dev/null || unknown "$DEVREF 를 읽지 못함"
  git merge-base --is-ancestor "origin/$B" "$DEVREF" 2>/dev/null || unknown "이슈 브랜치가 아직 $DEVREF 에 없음"
  for p in $TOOLPATHS; do [ -z "$(git ls-tree --name-only "$SRCREF" -- "$p")" ] || PATHS_IN="$PATHS_IN $p"; done
  [ -n "$(git ls-tree --name-only "$SRCREF" -- scripts/test-scripts.sh)" ] || unknown "$DEVREF 에 scripts/test-scripts.sh 가 없음"
fi
# dev 판 시험에서는 이 아래의 읽기 · 내려받기 오류도 종료 2 가 아니라 「확인 못 함 (이유)」 한 줄 + 종료 0 (막지 않음 — 이유가 한 줄에 보임)
die() { [ "$DEVVER" = 0 ] || unknown "$1"; printf 'ERROR: %s\n' "$1" >&2; exit 2; }
# 전체 묶음 = 이슈 브랜치의 scripts/tests/*.sh (common.sh 제외) · 「묶음순서」 순 — test-scripts.sh 와 같은 규칙 (#470)
ALL="$(git ls-tree --name-only "$SRCREF" scripts/tests/ | while IFS= read -r f; do
    b="${f##*/}"; case "$b" in common.sh) continue ;; *.sh) ;; *) continue ;; esac
    n="$(git show "$SRCREF:$f" | sed -n 's/^# 묶음순서: *\([0-9][0-9]*\).*/\1/p')"; n="${n%%$'\n'*}"
    echo "${n:-999999} ${b%.sh}"
  done | LC_ALL=C sort -k1,1n -k2,2 | cut -d' ' -f2 | tr '\n' ' ')"
ALL="${ALL% }"
[ -n "$ALL" ] || { [ "$DEVVER" = 0 ] || unknown "$SRCREF 의 scripts/tests/ 에 시험 묶음이 없음"; die "origin/$B 의 scripts/tests/ 에 시험 묶음이 없습니다"; }

# 바꾼 스크립트(scripts/ 아래 경로) → 부르는 묶음 (test-scripts.sh 가 그 스크립트를 부르는 묶음 · 지침 3.18). 새 스크립트는 여기에 더한다.
bundles_for() {
  case "$1" in
    build.sh) echo "judge check brief" ;;
    check-build.sh) echo "judge check" ;;
    check-mix.sh) echo "check thread stack" ;;
    check-security.sh) echo "check thread" ;;
    conflict-merge.sh) echo "conflict stack" ;;
    gate-log.sh) echo "gatelog" ;;
    guide-inject.sh) echo "inject gatelog" ;;
    gh-lib.sh) echo "release releasedry brief wiki issues prepush epic init stack" ;;
    epic.sh) echo "epic init" ;;
    install-hooks.sh) echo "prepush pccheck" ;;
    shellcheck-grep.sh) echo "shellcheck" ;;
    issues.sh) echo "issues handoff brief stack" ;;
    next-tag.sh|release.sh) echo "release releasedry" ;;
    pr.sh) echo "brief conflict handoff stack" ;;
    review.sh) echo "brief stack" ;;
    start.sh) echo "handoff brief stack" ;;
    thread.sh) echo "thread" ;;
    card-ready.sh) echo "cardready" ;;
    test-cache.sh) echo "brief gatelog" ;;
    tool-tests.sh|test-change.sh) echo "brief" ;;
    wsl-run.sh) echo "runner" ;;
    pc-check.sh) echo "pccheck init" ;;
    init.sh|init.list) echo "init" ;;
    guide-check.sh) echo "guide" ;;
    test-scripts.sh|tests/common.sh) echo "$ALL" ;;
    tests/*.sh) local t="${1#tests/}"; echo "${t%.sh}" ;;   # 묶음 파일 → 그 묶음
    search/*) echo "search" ;;
    *) echo "judge" ;;   # sh.cmd · use-tools.sh 처럼 시험이 부르지 않는 파일 — 가장 가벼운 묶음으로 시험 도구가 도는지만 본다
  esac
}
if [ -z "$BUNDLES" ]; then
  changed="$(git diff --name-only "$BASE...origin/$B" -- scripts/ 2>/dev/null)" || die "바뀐 파일을 읽지 못했습니다"
  [ -n "$changed" ] || die "scripts/ 를 바꾼 것이 없습니다"
  while IFS= read -r f; do for b in $(bundles_for "${f#scripts/}"); do BUNDLES="$BUNDLES $b"; done; done <<< "$changed"
  BUNDLES="$(for b in $ALL; do case " $BUNDLES " in *" $b "*) echo "$b" ;; esac; done | tr '\n' ' ')"
fi
if [ "$DEVVER" = 1 ]; then   # dev 에서 없어진 묶음은 건너뜀
  BUNDLES="$(for b in $BUNDLES; do case " $ALL " in *" $b "*) echo "$b" ;; esac; done | tr '\n' ' ')"
  [ -n "${BUNDLES// /}" ] || unknown "dev 판에 시험할 묶음이 없음"
else for b in $BUNDLES; do case " $ALL " in *" $b "*) ;; *) die "알 수 없는 묶음: $b" ;; esac; done; fi
[ -n "${BUNDLES// /}" ] || die "시험할 묶음이 없습니다"
[ "$PRINT" = 0 ] || { echo ${BUNDLES}; exit 0; }

# shellcheck disable=SC1091
. "$(dirname "$0")/test-cache.sh" || die "test-cache.sh 를 읽지 못했습니다"
CALLER="${TEST_CALLER:-tool-tests}"; [ "$DEVVER" = 0 ] || CALLER="$CALLER(dev)"
BSHA="$(git rev-parse --short=9 "$BASE")"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
BKEY="$(git rev-parse --verify --quiet "$BASE^{commit}")" || die "기준 $BASE 의 커밋을 읽지 못했습니다"
if [ "$DEVVER" = 1 ]; then   # 재사용 열쇠 — AI 도구 경로의 트리 목록만(앱 파일이 바뀌어도 같음)
  # shellcheck disable=SC2086
  IKEY="$(git ls-tree "$SRCREF" -- $PATHS_IN | git hash-object --stdin)" || unknown "$SRCREF 의 도구 파일 목록을 읽지 못함"
else IKEY="$(tc_tree_key "origin/$B")" || die "origin/$B 에 scripts/ 가 없습니다"; fi
GITCOMMON="$(git rev-parse --git-common-dir)" || die "git 공용 폴더를 찾지 못했습니다"
CACHE="$GITCOMMON/tool-tests-cache"
LOGDIR="$(cd "$GITCOMMON" && pwd)/tool-tests-logs"
# 레포 밖에 풀어 돌리는 시험에서도 원래 레포 폴더의 tools/(shellcheck 등)를 찾게 알린다 — TOOL_TESTS_ 로 시작해 WSL 실행기도 넘긴다(#1260)
TOOL_TESTS_TOOLS_DIR="$(cd "$GITCOMMON/.." 2>/dev/null && { pwd -W 2>/dev/null || pwd; })/tools"; export TOOL_TESTS_TOOLS_DIR
LOGKEEP="${TOOL_TESTS_LOG_KEEP:-20}"; [[ "$LOGKEEP" =~ ^[1-9][0-9]*$ ]] || LOGKEEP=20
save_log() {   # save_log <side> <묶음> — 임시 폴더가 지워지기 전에 복사 · 실패해도 시험 결과에는 영향 없음
  local f old
  f="$LOGDIR/$(date +%Y%m%d-%H%M%S)-$1-${B//\//_}-$2.log"
  mkdir -p "$LOGDIR" 2>/dev/null && cp "$TMP/$1.$2.log" "$f" 2>/dev/null || { echo "주의: $1 · $2 로그를 남기지 못함" >&2; return 0; }
  echo "실패 로그 ($1 · $2): $f" >&2
  while IFS= read -r old; do rm -f "$LOGDIR/$old"; done < <(ls -1 "$LOGDIR" | grep '^[0-9]\{8\}-[0-9]\{6\}-.*\.log$' | LC_ALL=C sort -r | tail -n +"$((LOGKEEP + 1))")
}
cache_file() { local k="$BKEY"; [ "$1" = branch ] && k="$IKEY"; tc_file "$CACHE" "$1" "$k" "$2"; }
cache_read() { tc_read "$(cache_file "$1" "$2")" "$TMP/$1.$2.pass" "$TMP/$1.$2.fails"; }   # cache_read <side> <묶음> — 1 = 없음 · 깨짐 · 열쇠 · 주인이 다름
cache_write() { tc_write "$(cache_file "$1" "$2")" "$TMP/$1.$2.pass" "$TMP/$1.$2.fails"; }

# 묶음 안에서 하위 셸이 센 합계는 실패가 있으면 사라지므로(결과 줄 신뢰 불가) ✅ · ❌ 줄을 직접 센다
fails_of() { grep -E '^  ❌ ' "$1" | sed 's/^  ❌ //' | sort -u; }
# 동시 수 (#1395) — 아래 함수 줄은 test-scripts.sh 에도 똑같이 있다 — 함께 고친다(다르면 brief 묶음이 실패)
default_jobs() { local n; if [[ "${1:-}" =~ ^[1-9][0-9]*$ ]]; then echo "$1"; else n="$(nproc 2>/dev/null || echo "${NUMBER_OF_PROCESSORS:-4}")"; if [ "$n" -lt 4 ]; then echo "$n"; else echo 4; fi; fi; }
JOBS="$(default_jobs "${TOOL_TESTS_JOBS:-}")"
run_side() {   # run_side <branch|base> <묶음…> — 묶음마다 $TMP/<side>.<묶음>.pass · .fails 를 만든다 (저장해 둔 결과가 없는 것만 돌림)
  local side="$1" b lg ref="$BASE" run="" what="기준 prod $BSHA · 실패한 묶음만"
  shift
  for b in "$@"; do
    if cache_read "$side" "$b"; then
      tc_ledger "$CALLER$([ "$side" = branch ] || echo '(기준)')" "$b" 0 "$([ -s "$TMP/$side.$b.fails" ] && echo 실패 || echo 통과)" "$(tc_env "$b")" 예
      if [ "$side" = branch ]; then if [ "$DEVVER" = 1 ]; then echo "(재사용) dev 판 · $b — 도구 경로 열쇠 ${IKEY:0:9}" >&2; else echo "(재사용) 이슈 브랜치 · $b — scripts 트리 ${IKEY:0:9}" >&2; fi
      else echo "(재사용) 기준 · $b — prod $BSHA" >&2; fi
    else run="$run $b"; fi
  done
  [ -n "$run" ] || return 0
  local ap=""
  if [ "$side" = branch ]; then ref="$SRCREF"; what="이슈 브랜치"; [ "$DEVVER" = 0 ] || { what="dev 판(도구 경로만)"; ap="$PATHS_IN"; }; fi
  # 레포 밖 폴더에 내려받아 그쪽의 test-scripts.sh 로 돌린다
  mkdir -p "$TMP/$side"
  # shellcheck disable=SC2086
  git archive "$ref" ${ap:+-- $ap} | tar -x -C "$TMP/$side" || { [ "$DEVVER" = 0 ] || [ "$side" != branch ] || unknown "$ref 를 내려받지 못함"; die "$ref 를 내려받지 못했습니다"; }
  [ -f "$TMP/$side/scripts/test-scripts.sh" ] || die "$ref 에 scripts/test-scripts.sh 가 없습니다"
  if [ "$side" = base ]; then   # 기준에 아직 없는 새 묶음은 돌릴 것이 없음 — 기준 실패 0
    local have=""
    for b in $run; do
      if [ -f "$TMP/base/scripts/tests/$b.sh" ]; then have="$have $b"
      else echo 0 > "$TMP/base.$b.pass"; : > "$TMP/base.$b.fails"; echo "기준에 없는 새 묶음 · $b — 기준 실패 없음" >&2; fi
    done
    run="$have"; [ -n "$run" ] || return 0
  fi
  echo "스크립트 시험을 돌립니다 — $what · 묶음:$run (몇 분 걸릴 수 있음)" >&2
  for b in $run; do
    while [ "$(jobs -rp | wc -l)" -ge "$JOBS" ]; do wait -n 2>/dev/null || true; done
    ( s0=$SECONDS; cd "$TMP/$side" && TEST_SCRIPTS_INNER=1 bash scripts/test-scripts.sh "$b" > "$TMP/$side.$b.log" 2>&1; echo "$?" > "$TMP/$side.$b.rc"; echo "$((SECONDS - s0))" > "$TMP/$side.$b.sec" ) &
  done
  wait
  for b in $run; do
    lg="$TMP/$side.$b.log"
    if ! grep -qE '^  (✅|❌) ' "$lg" 2>/dev/null; then
      echo "시험 실행 오류 — $side · $b 묶음 결과 줄이 없음:" >&2; tail -5 "$lg" 2>/dev/null | sed 's/^/  /' >&2; save_log "$side" "$b"; [ "$DEVVER" = 0 ] || unknown "$side · $b 묶음 결과 줄이 없음"; exit 2
    fi
    grep -cE '^  ✅ ' "$lg" > "$TMP/$side.$b.pass"
    fails_of "$lg" > "$TMP/$side.$b.fails"
    tc_ledger "$CALLER$([ "$side" = branch ] || echo '(기준)')" "$b" "$(cat "$TMP/$side.$b.sec" 2>/dev/null || echo 0)" "$([ -s "$TMP/$side.$b.fails" ] && echo 실패 || echo 통과)" "$(tc_log_env "$lg")" 아니오
    if [ -s "$TMP/$side.$b.fails" ] || ! grep -q '^결과: ' "$lg" || ! grep -qx 0 "$TMP/$side.$b.rc" 2>/dev/null; then save_log "$side" "$b"; fi
    # 끝까지 돈 것(마지막 「결과:」 줄 · 종료 0 또는 1)만 저장 — 중간에 끊긴 실행을 통과로 재사용하지 않는다
    if grep -q '^결과: ' "$lg" && grep -qx '[01]' "$TMP/$side.$b.rc" 2>/dev/null; then cache_write "$side" "$b"; fi
  done
}

run_bundles() {   # run_bundles <묶음…> — 이슈 브랜치에서 돌리고, 실패가 있는 묶음만 기준에서도 (기준 결과는 판정에 그때만 쓰임)
  local b failed=""
  run_side branch "$@"
  for b in "$@"; do [ ! -s "$TMP/branch.$b.fails" ] || failed="$failed $b"; done
  [ -z "$failed" ] || run_side base $failed
}
new_fails() {   # new_fails <묶음> — 이슈 브랜치에서만 실패한 사례 이름
  [ -s "$TMP/branch.$1.fails" ] || return 0
  grep -vxFf "$TMP/base.$1.fails" "$TMP/branch.$1.fails" || true
}
report_new() { new_fails "$1" | sed "s/^/  새 실패 [$1]: /" >&2; }

# dev 판 시험 (#920) — 새 실패 기록(#406)은 쓰지 않고 한 줄만 낸다. 새 실패가 있어도 막지 않음(종료 0 · 판정은 PR 카드 🟡)
if [ "$DEVVER" = 1 ]; then
  run_bundles $BUNDLES
  TP=0 TN=0 NB=0
  for b in $BUNDLES; do
    TP=$((TP + $(cat "$TMP/branch.$b.pass"))); nn="$(new_fails "$b" | grep -c . || true)"; TN=$((TN + nn)); NB=$((NB + 1))
    [ "$nn" = 0 ] || report_new "$b"
  done
  echo "dev 판 시험(dev $(git rev-parse --short=9 "$SRCREF")): 묶음 $NB · 통과 $TP · 새 실패 $TN"
  exit 0
fi

# 직전에 새 실패가 난 묶음 먼저 (#406)
REC="$CACHE/newfail-${B//\//_}"
FIRST="" REST=""
for b in $BUNDLES; do
  if [ -f "$REC" ] && grep -qx "$b" "$REC"; then FIRST="$FIRST $b"; else REST="$REST $b"; fi
done
if [ -n "$FIRST" ]; then
  echo "직전에 새 실패가 난 묶음 먼저:$FIRST" >&2
  run_bundles $FIRST
  AGAIN=""
  for b in $FIRST; do [ -z "$(new_fails "$b")" ] || { AGAIN="$AGAIN $b"; report_new "$b"; }; done
  if [ -n "$AGAIN" ]; then
    echo "또 새 실패:$AGAIN — 나머지 묶음은 돌리지 않고 멈춥니다. 고친 뒤 다시 실행하세요 (우연한 실패가 저장된 것이면 TOOL_TESTS_NO_CACHE=1)" >&2
    exit 1
  fi
fi
run_bundles $REST

NEWBAD=""
for b in $BUNDLES; do
  pass="$(cat "$TMP/branch.$b.pass")"
  nf="$(grep -c . "$TMP/branch.$b.fails")"
  nn="$(new_fails "$b" | grep -c . || true)"
  echo "스크립트 시험: $b 통과 $pass · 실패 $nf · 새 실패 $nn (기준 prod $BSHA)"
  if [ "$nn" -gt 0 ]; then NEWBAD="$NEWBAD $b"; report_new "$b"; fi
  if [ "$nf" -gt "$nn" ]; then grep -xFf "$TMP/base.$b.fails" "$TMP/branch.$b.fails" | sed "s/^/  기존 실패 [$b](기준에서도 실패): /" >&2; fi
done
# 기록 갱신 — 이번에 돌리지 않은 묶음(--bundles)의 기록은 남긴다. 실패해도 시험 결과에는 영향 없음
KEEP=""
[ ! -f "$REC" ] || while IFS= read -r b; do case " $BUNDLES " in *" $b "*) ;; *) KEEP="$KEEP $b" ;; esac; done < "$REC"
if [ -z "$KEEP$NEWBAD" ]; then rm -f "$REC"
elif mkdir -p "$CACHE" 2>/dev/null; then printf '%s\n' $KEEP $NEWBAD > "$REC" 2>/dev/null; fi
exit 0
