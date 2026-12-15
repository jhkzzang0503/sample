#!/usr/bin/env bash
# scripts/ 를 바꾼 AI 도구 변경의 스크립트 시험을 도구가 직접 돌려 PR 본문 줄을 만든다 (#334 · 지침 3.4-7 · 3.18).
# 바꾼 스크립트를 부르는 묶음을 이슈 브랜치와 기준(prod) 각각에서 돌리고(레포 밖 임시 폴더에 내려받아 · 작업 폴더는 건드리지 않음),
# 묶음마다 한 줄을 출력한다 — 이 형식 하나만 prod 머지 조건으로 받는다(gh-lib.sh tool_tests_ok):
#   스크립트 시험: <묶음> 통과 N · 실패 M · 새 실패 K (기준 prod <커밋>)
# 통과 · 실패는 이슈 브랜치 쪽 · 새 실패 = 이슈 브랜치에서 실패했는데 기준에서는 실패하지 않은 사례(이름으로 비교).
#
#   bash scripts/tool-tests.sh <이슈 브랜치> [--base <기준>] [--bundles "<묶음…>"]
#   --base      기준 (기본 origin/prod)
#   --bundles   묶음을 직접 지정(시험 · 시간 줄이기용) — 기본은 바꾼 스크립트로 고름
#   TOOL_TESTS_JOBS  동시에 돌릴 시험 수 (기본 4)
# 종료 코드: 0 줄을 만듦(새 실패가 있어도 0 — 판정은 tool_tests_ok) · 2 인자 · git · 시험 실행 오류
set -uo pipefail
die() { printf 'ERROR: %s\n' "$1" >&2; exit 2; }
B="" BASE="origin/prod" BUNDLES=""
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    --base) [ $# -ge 2 ] || die "--base 뒤에 기준을 적으세요"; BASE="$2"; shift 2 ;;
    --bundles) [ $# -ge 2 ] || die "--bundles 뒤에 묶음을 적으세요"; BUNDLES="$2"; shift 2 ;;
    -*) die "알 수 없는 옵션: $1" ;;
    *) [ -z "$B" ] || die "인자가 너무 많습니다: $1"; B="${1#origin/}"; shift ;;
  esac
done
[ -n "$B" ] || die "이슈 브랜치가 필요합니다"
git rev-parse --verify --quiet "origin/$B" >/dev/null || die "origin/$B 를 찾을 수 없습니다 (push 먼저)"
git rev-parse --verify --quiet "$BASE" >/dev/null || die "기준 $BASE 를 찾을 수 없습니다"
ALL="judge check release brief wiki issues conflict handoff thread"

# 바꾼 스크립트 → 부르는 묶음 (test-scripts.sh 가 그 스크립트를 부르는 묶음 · 지침 3.18). 새 스크립트는 여기에 더한다.
bundles_for() {
  case "$1" in
    build.sh) echo "judge check brief" ;;
    check-build.sh) echo "judge check" ;;
    check-mix.sh|check-security.sh) echo "check thread" ;;
    conflict-merge.sh) echo "conflict" ;;
    gh-lib.sh) echo "release brief wiki issues" ;;
    issues.sh) echo "issues handoff brief" ;;
    next-tag.sh|release.sh) echo "release" ;;
    pr.sh) echo "brief conflict handoff" ;;
    review.sh) echo "brief" ;;
    start.sh) echo "handoff brief" ;;
    thread.sh) echo "thread" ;;
    tool-tests.sh) echo "brief" ;;
    test-scripts.sh) echo "$ALL" ;;
    *) echo "judge" ;;   # sh.cmd · use-tools.sh 처럼 시험이 부르지 않는 파일 — 가장 가벼운 묶음으로 시험 도구가 도는지만 본다
  esac
}
if [ -z "$BUNDLES" ]; then
  changed="$(git diff --name-only "$BASE...origin/$B" -- scripts/ 2>/dev/null)" || die "바뀐 파일을 읽지 못했습니다"
  [ -n "$changed" ] || die "scripts/ 를 바꾼 것이 없습니다"
  while IFS= read -r f; do for b in $(bundles_for "$(basename "$f")"); do BUNDLES="$BUNDLES $b"; done; done <<< "$changed"
  BUNDLES="$(for b in $ALL; do case " $BUNDLES " in *" $b "*) echo "$b" ;; esac; done | tr '\n' ' ')"
fi
for b in $BUNDLES; do case " $ALL " in *" $b "*) ;; *) die "알 수 없는 묶음: $b" ;; esac; done
[ -n "${BUNDLES// /}" ] || die "시험할 묶음이 없습니다"

BSHA="$(git rev-parse --short=9 "$BASE")"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
# 기준 · 이슈 브랜치를 레포 밖 폴더에 내려받아 각자의 test-scripts.sh 로 돌린다
for side in base branch; do
  ref="$BASE"; [ "$side" = branch ] && ref="origin/$B"
  mkdir -p "$TMP/$side"
  git archive "$ref" | tar -x -C "$TMP/$side" || die "$ref 를 내려받지 못했습니다"
  [ -f "$TMP/$side/scripts/test-scripts.sh" ] || die "$ref 에 scripts/test-scripts.sh 가 없습니다"
done
echo "스크립트 시험을 돌립니다 — 묶음:${BUNDLES% } · 기준 prod $BSHA · 이슈 브랜치와 기준 각각 (몇 분 걸릴 수 있음)" >&2
JOBS="${TOOL_TESTS_JOBS:-4}"
for b in $BUNDLES; do
  for side in branch base; do
    while [ "$(jobs -rp | wc -l)" -ge "$JOBS" ]; do wait -n 2>/dev/null || true; done
    ( cd "$TMP/$side" && bash scripts/test-scripts.sh "$b" > "$TMP/$side.$b.log" 2>&1; echo "$?" > "$TMP/$side.$b.rc" ) &
  done
done
wait

# 묶음 안에서 하위 셸이 센 합계는 실패가 있으면 사라지므로(결과 줄 신뢰 불가) ✅ · ❌ 줄을 직접 센다
fails_of() { grep -E '^  ❌ ' "$1" | sed 's/^  ❌ //' | sort -u; }
for b in $BUNDLES; do
  for side in branch base; do
    lg="$TMP/$side.$b.log"
    if ! grep -qE '^  (✅|❌) ' "$lg" 2>/dev/null; then
      echo "시험 실행 오류 — $side · $b 묶음 결과 줄이 없음:" >&2; tail -5 "$lg" 2>/dev/null | sed 's/^/  /' >&2; exit 2
    fi
  done
  pass="$(grep -cE '^  ✅ ' "$TMP/branch.$b.log")"
  fails_of "$TMP/branch.$b.log" > "$TMP/bf"; fails_of "$TMP/base.$b.log" > "$TMP/pf"
  nf="$(grep -c . "$TMP/bf")"
  newf="$(grep -vxFf "$TMP/pf" "$TMP/bf" || true)"; nn="$(printf '%s' "$newf" | grep -c . || true)"
  echo "스크립트 시험: $b 통과 $pass · 실패 $nf · 새 실패 $nn (기준 prod $BSHA)"
  if [ "$nn" -gt 0 ]; then printf '%s\n' "$newf" | sed "s/^/  새 실패 [$b]: /" >&2; fi
  if [ "$nf" -gt "$nn" ]; then grep -xFf "$TMP/pf" "$TMP/bf" | sed "s/^/  기존 실패 [$b](기준에서도 실패): /" >&2; fi
done
exit 0
