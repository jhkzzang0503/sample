#!/usr/bin/env bash
# 스레드 병렬 — 이슈 세션(충돌 모드는 충돌을 푸는 세션)이 일을 쪼개 최대 3개 스레드에 맡길 때 쓰는 결정적 검사 · 기록 · 반복 작업 (지침 3.17 「보조 세션 — 파일 소유권 병렬」).
# 스레드는 그 세션의 작업 폴더를 그대로 공유한다 — 별도 worktree · 브랜치 · 스레드 커밋 · 머지가 없다. 충돌 방지는 (1) 계획표의 담당 경로 분리 (2) verify 의 사후 검사.
# 쪼갤지 · 어떻게 쪼갤지 · 세션(하위 에이전트)을 여는 일은 AI/앱의 몫 — 이 스크립트는 AI 도구를 열지 않고 검사 · 스냅샷 · 지시서 생성 · 상태 기록 · (일반 모드) 커밋만 한다.
#
#   bash scripts/thread.sh plan-check <계획표 또는 작업지시서> [--others [--issue <번호>]]      일반 모드: 계획표 검사 (+ 열린 이슈 브랜치와 겹치는 경로 경고)
#   bash scripts/thread.sh plan-check --conflict --dir <충돌 해결 폴더> <계획표 또는 작업지시서>   충돌 모드: 충돌 파일 배정 검사
#   bash scripts/thread.sh start  <이슈 번호> <계획표> --from <세션 ID> --confirmed "<확인 범위>" [--conflict --dir <충돌 해결 폴더>] [--dry-run]
#   bash scripts/thread.sh verify <이슈 번호>                       스레드가 모두 보고한 뒤 — 변경이 담당 안인지 · git 을 건드리지 않았는지 (+ 스레드 지시서 · 작업지시서에 상태 기록)
#   bash scripts/thread.sh commit <이슈 번호> <스레드> -m "<요약>"     [일반 모드만] verify 통과 뒤 그 스레드 담당 경로만 커밋 (메시지 「#<번호> 요약」 · 이슈 세션만)
#   bash scripts/thread.sh status <이슈 번호>
#   bash scripts/thread.sh clean  <이슈 번호> --yes                 끝난 뒤 스냅샷 · 스레드 지시서 정리 (AGENTS 5 — 지시받았을 때만)
#
# 계획표(마크다운 표 — 작업지시서 6장에 그대로 쓰고 이슈 댓글에도 붙임). 담당 · 읽기만 칸은 파일 · 폴더(끝 /) 를 쉼표로, 와일드카드 불가. 빌드 = 그 스레드가 빌드 · 테스트를 돌릴 모듈(backend · frontend) 또는 -
#   | 스레드 | 담당 파일 | 읽기만 | 빌드 | 완료 조건 |
#   |---|---|---|---|---|
#   | t1 | backend/src/main/java/x/A.java, backend/src/test/java/x/ATest.java | - | backend | ATest 통과 |
#   | t2 | frontend/src/App.tsx, frontend/src/api.ts | - | frontend | 타입 검사 통과 |
# 일반 모드 plan-check 가 막는 것(종료 코드 1 → 순차): 스레드 1개 또는 3개 초과 · 담당 경로 겹침 · 공유 파일(build.gradle · package.json · lock · 설정 · 마이그레이션 · scripts · docs …) 담당 ·
#   다른 스레드 담당 파일을 읽기만으로 씀 · 같은 모듈 빌드 겹침 · 빌드하는 모듈에 다른 스레드가 담당 경로를 가짐 · 담당 파일 합계 3개 이하(추정치) · 완료 조건 없음
# 충돌 모드(--conflict): 담당 = 충돌 파일(UU 등) 하나씩 — 공유 파일 충돌은 스레드에 주지 않고(이슈 세션 몫) · 빠짐 없이 · 겹침 없이 배정. 빌드 칸은 모두 - (빌드 · 테스트 · git add · 머지 완료는 한 번에 그 세션이).
#   병렬은 충돌 파일 3개 이상이거나 backend · frontend 가 갈릴 때만. 의미가 얽힌 파일(엔티티 필드 ↔ 컨트롤러 응답)은 쪼개지 않고 결정을 완료 조건에 확정해 적는다.
#   충돌 해결 폴더는 이슈 작업 폴더 안의 별도 worktree(conflict-merge.sh 의 <이슈 작업 폴더>/.conflict/<대상> · #260) — 이슈 브랜치 폴더 자체가 아니다(#100). 충돌은 머지 커밋 안에서만 푼다 → commit 없음.
# 머지 순서표(작업지시서 6장 · 스레드 표와 같은 파일에 둠 · 원래 세션이 이슈를 동시에 열기 전에 순서와 이유를 남김 · 행 첫 칸이 숫자):
#   | 순서 | 이슈 | 이유 | 마이그레이션 |
#   |---|---|---|---|
#   | 1 | #3 | 스키마 먼저 | V3__post_updated_at.sql |
#   | 2 | #5 | 공지 테이블 | V4__notice.sql |
#   검사: 같은 V<n> 이 두 행에 있거나 origin/prod · qa · dev · 열린 원격 브랜치(다른 이슈)에 이미 있으면 종료 코드 1 · 순서와 번호가 어긋나거나 prod 의 최대 번호보다 낮으면 경고
#   (근거는 추정: Flyway outOfOrder 기본 false 라 낮은 번호가 높은 번호 뒤에 반영되면 검증 오류 가능 · git 조회만 · 스레드 표 없이 순서표만 있어도 검사함)
# --others: 이슈 번호의 열린 원격 브랜치(issue/ · hotfix/ · conflict/ · dev · qa)가 prod 대비 바꾼 파일과 담당 경로가 겹치면 계획 단계에서 경고(경고만 · API 호출 0 · git fetch 만).
#   pr.sh 의 PR 전 충돌 모의 머지(merge-tree · 작업이 끝난 뒤 · 진짜 충돌 여부)와 달리 경로 수준의 조기 힌트 — 겹치지 않아도 의미가 얽힐 수 있고, 겹쳐도 충돌이 아닐 수 있다.
# 공유 파일 추가: THREAD_SHARED_EXTRA="glob glob" (case 패턴) · 스냅샷 · 지시서 위치: <작업 폴더 자리>/thread-<번호>/ · handoff-<번호>-t<k>.md (자리는 gh-lib.sh gh_wt_base · 레포 밖 · git 에 올리지 않음)
# verify 가 잡는 것: 담당 밖 파일 · 공유 파일 변경 · 삭제(일반) · 스테이징(git add) · 커밋(HEAD 이동) · 브랜치 전환 · stash 증가 · MERGE_HEAD 변화 · (충돌 모드) 충돌 표시 잔존.
#   못 잡는 것: 담당 경로 안에서 누가 고쳤는지 · 되돌려진 변경(checkout · stash+pop) · 같은 파일 동시 편집 · 빌드 산출물(.gitignore) — 모두 사후에만 감지하거나 감지하지 못한다.
# 종료 코드: 0 통과 · 1 검사 실패(병렬 중단 · 되돌리지 말고 원래 세션에 보고) · 2 인자 · git 오류
# 종류: 일하는 명령
set -uo pipefail
shopt -s extglob   # 계획표 칸의 공백 정리(+( ))
set -f   # 파일 이름 확장 끔 — 계획표의 와일드카드가 실제 파일로 풀리지 않게
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  printf 'ERROR: %s\n' "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요" >&2; exit 2
fi
die()  { printf 'ERROR: %s\n' "$1" >&2; exit "${2:-2}"; }
usage() { sed -n '2,36p' "$0" | sed 's/^# \{0,1\}//'; }
MAXT=3 MINFILES=4 MODS="backend frontend"

SUB="${1:-}"; [ $# -gt 0 ] && shift
case "$SUB" in -h|--help|"") usage; exit 0 ;; plan-check|start|verify|commit|status|clean) ;; *) die "알 수 없는 명령: $SUB (-h)" ;; esac
ARGS=() FROM="" CONF="" MSG="" DRY=0 YES=0 CONFL=0 CDIR="" OTHERS=0 OISSUE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --from) [ $# -ge 2 ] || die "--from 뒤에 세션 ID"; FROM="$2"; shift 2 ;;
    --confirmed) [ $# -ge 2 ] || die "--confirmed 뒤에 확인 범위"; CONF="$2"; shift 2 ;;
    -m|--message) [ $# -ge 2 ] || die "-m 뒤에 커밋 요약"; MSG="$2"; shift 2 ;;
    --dir) [ $# -ge 2 ] || die "--dir 뒤에 폴더"; CDIR="$2"; shift 2 ;;
    --issue) [ $# -ge 2 ] || die "--issue 뒤에 이슈 번호"; OISSUE="$2"; shift 2 ;;
    --conflict) CONFL=1; shift ;;
    --others) OTHERS=1; shift ;;
    --dry-run) DRY=1; shift ;;
    --yes) YES=1; shift ;;
    -*) die "알 수 없는 옵션: $1" ;;
    *) ARGS+=("$1"); shift ;;
  esac
done
winpath() { cygpath -w "$1" 2>/dev/null || printf '%s' "$1"; }
phys() { (cd "$1" 2>/dev/null && pwd -P); }

# ---- 경로 도우미 ----
is_shared() {
  local p="${1%/}" g
  case "$p" in
    AGENTS.md|README.md|docs|docs/*|scripts|scripts/*|.github|.github/*) return 0 ;;
    */build.gradle|*/settings.gradle|*/gradle/*|*/gradlew|*/gradlew.bat|build.gradle|settings.gradle) return 0 ;;
    */package.json|package.json|*/package-lock.json|package-lock.json|*.lock|*/tsconfig*.json|*/vite.config.*) return 0 ;;
    */application*.yml|*/application*.yaml|*/application*.properties) return 0 ;;
    */db/migration|*/db/migration/*) return 0 ;;
  esac
  for g in ${THREAD_SHARED_EXTRA:-}; do case "$p" in $g) return 0 ;; esac; done
  return 1
}
norm() { local p="$1"; p="${p#./}"; printf '%s' "${p%/}"; }
overlap() { [ "$1" = "$2" ] || [[ "$1" == "$2"/* ]] || [[ "$2" == "$1"/* ]]; }
covered() { local f="$1" p; shift; for p in $*; do p="${p#./}"; p="${p%/}"; if [ "$f" = "$p" ] || [[ "$f" == "$p"/* ]]; then return 0; fi; done; return 1; }
overlap_raw() { local a="${1#./}" b="${2#./}"; a="${a%/}"; b="${b%/}"; overlap "$a" "$b"; }
modin() { local n="${1#./}"; n="${n%/}"; case " $MODS " in *" $2 "*) [ "${n%%/*}" = "$2" ] ;; *) return 1 ;; esac; }   # modof "$1" = "$2" 의 서브셸 없는 판
modof() { local m; for m in $MODS; do [ "${1%%/*}" = "$m" ] && { printf '%s' "$m"; return; }; done; printf '-'; }

# ---- 계획표 → 배열 TID OWN RO BLD DONE (| t1 | … 행 · 작업지시서 6장 표도 그대로 읽는다) ----
TID=() OWN=() RO=() BLD=() DONE=()
parse_plan() {
  local f="$1" line id own ro bld done x
  [ -s "$f" ] || die "계획표 파일이 없거나 비어 있습니다: $f"
  TID=() OWN=() RO=() BLD=() DONE=()
  while IFS= read -r line; do
    [[ "$line" =~ ^[[:space:]]*\|[[:space:]]*(t[0-9]+)[[:space:]]*\| ]] || continue
    IFS='|' read -r _ id own ro bld done _ <<<"$line"
    id="${id//\`/}"; own="${own//\`/}"; ro="${ro//\`/}"; bld="${bld//\`/}"; done="${done//\`/}"
    id="${id#"${id%%[![:space:]]*}"}"; id="${id%"${id##*[![:space:]]}"}"
    own="${own#"${own%%[![:space:]]*}"}"; own="${own%"${own##*[![:space:]]}"}"
    ro="${ro#"${ro%%[![:space:]]*}"}"; ro="${ro%"${ro##*[![:space:]]}"}"
    bld="${bld#"${bld%%[![:space:]]*}"}"; bld="${bld%"${bld##*[![:space:]]}"}"
    done="${done#"${done%%[![:space:]]*}"}"; done="${done%"${done##*[![:space:]]}"}"
    own="${own//,/ }"; own="${own//+( )/ }"; ro="${ro//,/ }"; ro="${ro//+( )/ }"; bld="${bld//,/ }"; bld="${bld//+( )/ }"
    [ "$ro" = "-" ] && ro=""; [ "$bld" = "-" ] && bld=""
    TID+=("$id"); OWN+=("$own"); RO+=("$ro"); BLD+=("$bld"); DONE+=("$done")
  done < "$f"
}

FETCHED=0
ensure_fetch() { [ "$FETCHED" = 1 ] && return 0; FETCHED=1; [ "${NO_FETCH:-}" = 1 ] || git fetch --quiet --prune origin 2>/dev/null || echo "  ⚠ git fetch 실패 — 마지막으로 받은 원격 기준" >&2; return 0; }

# ---- 머지 순서표 (작업지시서 6장 · | 1 | #3 | 이유 | V3__x.sql | 행) ----
OSEQ=() OISS_=() OWHY=() OMIG=() OCFAIL=0
parse_order() {
  local f="$1" line ord iss why mig
  OSEQ=() OISS_=() OWHY=() OMIG=()
  [ -s "$f" ] || return 0
  while IFS= read -r line; do
    [[ "$line" =~ ^[[:space:]]*\|[[:space:]]*([0-9]+)[[:space:]]*\|[[:space:]]*#?([0-9]+)[[:space:]]*\| ]] || continue
    IFS='|' read -r _ ord iss why mig _ <<<"$line"
    OSEQ+=("$(printf '%s' "$ord" | tr -d ' ')"); OISS_+=("$(printf '%s' "$iss" | tr -d ' #')")
    OWHY+=("$(printf '%s' "$why" | sed -E 's/^[[:space:]]+|[[:space:]]+$//g')"); OMIG+=("$(printf '%s' "$mig" | tr -d '`')")
  done < "$f"
}
mig_tokens() { printf '%s\n' "$1" | grep -oE 'V[0-9]+(__[A-Za-z0-9_.-]*)?' || true; }
mig_list() {   # mig_list <ref> <파일 목록> <이슈|-> → "번호<TAB>이름<TAB>ref<TAB>이슈"
  local ref="$1" files="$2" iss="$3" f b
  while IFS= read -r f; do
    [[ "$f" =~ (^|/)db/migration/(V[0-9]+(__[^/]*)?)$ ]] || continue
    b="${BASH_REMATCH[2]}"; [[ "$b" =~ ^V([0-9]+) ]]; printf '%s\t%s\t%s\t%s\n' "${BASH_REMATCH[1]}" "$b" "$ref" "$iss"
  done <<<"$files"
}
obad() { printf '  ✗ %s\n' "$1"; OCFAIL=1; }
order_check() {
  OCFAIL=0
  local n=${#OSEQ[@]} i j tok num name last=0 prevmax=0 mn mx ex="" ref tip iss pm=0 hi=0 line enum ename eref eiss pk pn pi any=0 PL=""
  [ "$n" -gt 0 ] || return 0
  echo "[머지 순서표 검사] 이슈 ${n}건 · 순서 ${OISS_[*]/#/#}"
  for ((i=0;i<n;i++)); do
    [ "${OSEQ[i]}" -gt "$last" ] || obad "순서 번호가 오름차순이 아님: ${OSEQ[i]} (이슈 #${OISS_[i]})"; last="${OSEQ[i]}"
    [ -n "${OWHY[i]}" ] && [ "${OWHY[i]}" != "-" ] || obad "이슈 #${OISS_[i]}: 순서의 이유가 비어 있음"
    for ((j=i+1;j<n;j++)); do [ "${OISS_[i]}" != "${OISS_[j]}" ] || obad "이슈 #${OISS_[i]} 가 순서표에 두 번"; done
    mn=0; mx=0
    for tok in $(mig_tokens "${OMIG[i]}"); do
      [[ "$tok" =~ ^V([0-9]+) ]]; num=$((10#${BASH_REMATCH[1]})); any=1
      PL="$PL$num"$'\t'"$tok"$'\t'"${OISS_[i]}"$'\n'
      if [ "$mn" = 0 ] || [ "$num" -lt "$mn" ]; then mn="$num"; fi
      if [ "$num" -gt "$mx" ]; then mx="$num"; fi
    done
    if [ "$mx" != 0 ]; then
      [ "$mn" -gt "$prevmax" ] || echo "  ⚠ 순서와 번호가 어긋남: #${OISS_[i]} 의 V${mn} 이 앞 순서 이슈의 V${prevmax} 이하 — 번호는 머지 순서대로 배정(낮은 번호가 나중에 반영되면 검증 오류 가능)"
      prevmax="$mx"
    fi
  done
  if [ "$any" = 0 ]; then echo "  ✓ 마이그레이션 없음 · 순서표 형식 통과"; [ "$OCFAIL" = 0 ] || return 1; return 0; fi
  # 표 안 중복
  while IFS=$'\t' read -r pn line; do
    [ -n "$pn" ] || continue; obad "표 안 번호 중복: V${pn} —${line}"
  done < <(printf '%s' "$PL" | awk -F'\t' '{ if (!(($1 SUBSEP $3) in s)) { s[$1,$3]=1; n[$1]++; c[$1]=c[$1] " #" $3 "(" $2 ")" } } END { for (k in n) if (n[k] > 1) print k "\t" c[k] }')
  # 원격 조회 (git 만 · API 0)
  ensure_fetch
  if ! git rev-parse --verify --quiet origin/prod >/dev/null; then echo "  ⚠ origin/prod 가 없어 원격 번호 확인을 건너뜀"; [ "$OCFAIL" = 0 ] || return 1; return 0; fi
  for ref in origin/prod origin/qa origin/dev; do
    git rev-parse --verify --quiet "$ref" >/dev/null || continue
    ex="$ex$(mig_list "$ref" "$(git ls-tree -r --name-only "$ref" 2>/dev/null)" -)"$'\n'
  done
  while IFS= read -r ref; do
    case "$ref" in origin/issue/*|origin/hotfix/*|origin/conflict/*) ;; *) continue ;; esac
    tip="$(git rev-parse "$ref^{commit}" 2>/dev/null)" || continue
    git merge-base --is-ancestor "$tip" origin/prod && continue
    iss="-"; [[ "$ref" =~ ^origin/(issue|hotfix|conflict)/([0-9]+)- ]] && iss="${BASH_REMATCH[2]}"
    ex="$ex$(mig_list "$ref" "$(git diff --name-only --diff-filter=AM "origin/prod...$ref" 2>/dev/null)" "$iss")"$'\n'
  done < <(git for-each-ref --format='%(refname:short)' refs/remotes/origin)
  while IFS=$'\t' read -r enum ename eref eiss; do
    [ -n "$enum" ] || continue
    enum=$((10#$enum)); [ "$enum" -le "$hi" ] || hi="$enum"; [ "$eref" != origin/prod ] || [ "$enum" -le "$pm" ] || pm="$enum"
  done <<<"$ex"
  while IFS=$'\t' read -r pn pk pi; do
    [ -n "$pn" ] || continue
    while IFS=$'\t' read -r enum ename eref eiss; do
      [ -n "$enum" ] || continue
      [ "$((10#$enum))" = "$pn" ] || continue
      [ "$ename" != "$pk" ] || continue            # 같은 파일(이미 dev · qa 에 반영된 같은 이슈 마이그레이션)
      [ "$eiss" != "$pi" ] || continue             # 같은 이슈의 브랜치
      obad "마이그레이션 번호 중복: V${pn} ($pk · #${pi}) ← ${eref} 에 이미 ${ename}${eiss:+ ($([ "$eiss" = - ] || echo "#$eiss"))}"
    done <<<"$ex"
    [ "$pn" -ge "$pm" ] || echo "  ⚠ V${pn} 은 prod 의 최대 번호 V${pm} 보다 낮음 — 이미 반영된 DB 에서 순서 검증 오류 가능"
  done <<<"$(printf '%s' "$PL" | sort -u)"
  [ "$OCFAIL" != 0 ] || echo "  ✓ 마이그레이션 번호가 prod · qa · dev · 열린 이슈 브랜치와 겹치지 않음"
  echo "  · 지금 가장 높은 번호 V${hi} → 새로 배정할 다음 번호 V$((hi+1)) (열린 브랜치 포함 · 머지 순서대로 배정)"
  [ "$OCFAIL" = 0 ] || return 1
  return 0
}

# ---- 열린 원격 브랜치와 겹치는 경로 경고 (경고만) ----
others_warn() {
  local own="$1" ref files f p hit=0 tip
  ensure_fetch
  git rev-parse --verify --quiet origin/prod >/dev/null || { echo "  ⚠ origin/prod 가 없어 겹침 확인을 건너뜀"; return 0; }
  while IFS= read -r ref; do
    case "$ref" in
      origin/HEAD|origin/prod) continue ;;
      origin/issue/*|origin/hotfix/*|origin/conflict/*|origin/dev|origin/qa) ;;
      *) continue ;;
    esac
    [ -z "$OISSUE" ] || case "$ref" in origin/issue/"$OISSUE"-*|origin/conflict/"$OISSUE"-*|origin/hotfix/"$OISSUE"-*) continue ;; esac
    tip="$(git rev-parse "$ref^{commit}" 2>/dev/null)" || continue
    git merge-base --is-ancestor "$tip" origin/prod && continue          # 이미 prod 에 들어간 브랜치
    files="$(git diff --name-only "origin/prod...$ref" 2>/dev/null)"
    for p in $own; do
      p="${p#./}"; p="${p%/}"
      while IFS= read -r f; do
        [ -n "$f" ] || continue
        if [ "$f" = "$p" ] || [[ "$f" == "$p"/* ]]; then echo "  ⚠ 사전 겹침 후보: 담당 $p ← $ref 가 $f 를 바꿈"; hit=1; break; fi
      done <<<"$files"
    done
  done < <(git for-each-ref --format='%(refname:short)' refs/remotes/origin)
  [ "$hit" = 1 ] && echo "    (경로 수준 힌트 — 실제 충돌은 PR 전 pr.sh 모의 머지가 판정. 겹치면 그 부분은 스레드로 쪼개지 말고 상대 이슈와 순서를 먼저 정할 것)" || echo "  ✓ 열린 원격 브랜치(issue · hotfix · conflict · dev · qa)와 겹치는 담당 경로 없음"
}

# ---- plan-check ----
PCFAIL=0 PCFIRST=""
pbad() { printf '  ✗ %s\n' "$1"; PCFAIL=1; [ -n "$PCFIRST" ] || PCFIRST="$1"; }
pok()  { printf '  ✓ %s\n' "$1"; }
plan_check() {
  PCFAIL=0 PCFIRST=""
  local n=${#TID[@]} i j p q m total=0 c u cov nsh=0 mods=""
  echo "[스레드 계획 검사$([ "$CONFL" = 1 ] && echo ' · 충돌 모드')] 스레드 ${n}개"
  if [ "$n" -lt 2 ]; then pbad "스레드가 2개 미만 — 병렬 이득 없음"; elif [ "$n" -gt "$MAXT" ]; then pbad "스레드 ${n}개 — 동시 최대 ${MAXT}개"; else pok "스레드 ${n}개 (최대 ${MAXT})"; fi
  for ((i=0;i<n;i++)); do
    [ -n "${OWN[i]}" ] || { pbad "${TID[i]}: 담당 파일이 비어 있음"; continue; }
    [ -n "${DONE[i]}" ] || pbad "${TID[i]}: 완료 조건이 비어 있음"
    for p in ${OWN[i]} ${RO[i]}; do
      case "$p" in *[\*\?\[]*) pbad "${TID[i]}: 와일드카드 불가 — $p (파일 · 폴더/ 로 적기)" ;; /*|*..*|.|./) pbad "${TID[i]}: 레포 안 하위 경로만 — $p" ;; esac
    done
    for m in ${BLD[i]}; do case " $MODS " in *" $m "*) ;; *) pbad "${TID[i]}: 빌드 칸은 ${MODS// /·} 또는 - 만: $m" ;; esac; done
    [ "$CONFL" = 0 ] || [ -z "${BLD[i]}" ] || pbad "${TID[i]}: 충돌 모드는 빌드 · 테스트를 스레드가 하지 않음 (빌드 칸 -) — 푼 뒤 그 세션이 한 번에"
    for p in ${OWN[i]}; do
      p="${p#./}"; p="${p%/}"
      is_shared "$p" && pbad "${TID[i]}: 공유 파일은 스레드 금지 — $p (그 세션이 직접)"
      if [ "$CONFL" = 1 ]; then [[ "$p" == */ ]] || true; else
        c="$(git ls-files -- "$p" 2>/dev/null | wc -l | tr -d ' ')"; [ "${c:-0}" -gt 0 ] || c=1; total=$((total + c)); fi
    done
  done
  for ((i=0;i<n;i++)); do for ((j=i+1;j<n;j++)); do
    for p in ${OWN[i]}; do for q in ${OWN[j]}; do overlap_raw "$p" "$q" && pbad "담당 겹침: ${TID[i]} · ${TID[j]} — $p ↔ $q"; done; done
    for p in ${RO[i]}; do for q in ${OWN[j]}; do overlap_raw "$p" "$q" && pbad "${TID[i]} 가 ${TID[j]} 담당 파일을 읽음 — 서로 기다리는 일 ($p ↔ $q)"; done; done
    for p in ${RO[j]}; do for q in ${OWN[i]}; do overlap_raw "$p" "$q" && pbad "${TID[j]} 가 ${TID[i]} 담당 파일을 읽음 — 서로 기다리는 일 ($p ↔ $q)"; done; done
    for m in ${BLD[i]}; do case " ${BLD[j]} " in *" $m "*) pbad "같은 모듈 빌드 겹침: ${TID[i]} · ${TID[j]} — $m (Gradle 잠금 · build/ · node_modules 충돌)";; esac; done
    for m in ${BLD[i]}; do for q in ${OWN[j]}; do modin "$q" "$m" && pbad "${TID[i]} 가 $m 를 빌드하는데 ${TID[j]} 가 $m 안 파일을 담당 — 작성 중인 파일이 컴파일에 섞임 ($q)"; done; done
    for m in ${BLD[j]}; do for q in ${OWN[i]}; do modin "$q" "$m" && pbad "${TID[j]} 가 $m 를 빌드하는데 ${TID[i]} 가 $m 안 파일을 담당 — 작성 중인 파일이 컴파일에 섞임 ($q)"; done; done
  done; done
  if [ "$CONFL" = 1 ]; then
    # 충돌 파일(공유 파일 제외)이 정확히 한 번씩 배정됐는지 · 병렬 조건(3개 이상 또는 모듈이 갈림)
    local ul; ul="$(git -C "$CDIR" diff --name-only --diff-filter=U 2>/dev/null)"
    [ -n "$ul" ] || pbad "충돌 파일이 없습니다 ($CDIR 에서 git diff --name-only --diff-filter=U 가 비어 있음)"
    while IFS= read -r u; do
      [ -n "$u" ] || continue
      if is_shared "$u"; then pok "공유 파일 충돌은 스레드에 주지 않음(그 세션 몫): $u"; continue; fi
      nsh=$((nsh+1)); case " $mods " in *" $(modof "$u") "*) ;; *) mods="$mods $(modof "$u")" ;; esac
      cov=0; for ((i=0;i<n;i++)); do covered "$u" "${OWN[i]}" && cov=$((cov+1)); done
      [ "$cov" = 1 ] || pbad "충돌 파일 $u 가 $([ "$cov" = 0 ] && echo 배정되지 않음 || echo "${cov}개 스레드에 배정됨")"
    done <<<"$ul"
    for ((i=0;i<n;i++)); do for p in ${OWN[i]}; do
      grep -qxF -- "$(norm "$p")" <<< "$ul" || pbad "${TID[i]}: 충돌 파일이 아닌 경로를 담당 — $p"
    done; done
    local mm; mm="$(printf '%s\n' $mods | grep -c -E '^(backend|frontend)$')"
    if [ "$nsh" -ge 3 ] || [ "$mm" -ge 2 ]; then pok "병렬 조건 충족 (스레드에 줄 충돌 파일 ${nsh}개 · 모듈 ${mm}개)"
    else pbad "스레드에 줄 충돌 파일 ${nsh}개 · 모듈 ${mm}개 — 3개 미만이고 모듈도 안 갈려 병렬 불필요 (순차)"; fi
    total="$nsh"
  else
    if [ "$total" -lt "$MINFILES" ]; then pbad "담당 파일 합계 ${total}개 — ${MINFILES}개 미만은 병렬 불필요 (순차 · 기준 숫자는 추정치)"; else pok "담당 파일 합계 ${total}개"; fi
  fi
  [ "$PCFAIL" = 0 ] && pok "담당 겹침 · 공유 파일 · 서로 읽기 · 모듈 빌드 겹침 없음"
  if [ "$OTHERS" = 1 ] && [ "$CONFL" = 0 ]; then others_warn "$(printf '%s ' "${OWN[@]}")"; fi
  echo
  if [ "$PCFAIL" = 0 ]; then echo "스레드 계획 검사: 통과 (스레드 ${n} · ${total}개)"; echo "이슈 댓글용 한 줄(게시는 이슈 세션): 병렬 진행 — 스레드 ${n}개 · 담당 경로가 겹치지 않고 서로 기다리지 않음."; return 0
  else echo "스레드 계획 검사: 실패 — 병렬로 하지 않고 순차로 진행"; echo "이슈 댓글용 한 줄(게시는 이슈 세션): 병렬 안 함 — ${PCFIRST}"; return 1; fi
}

# ---- 폴더 · 상태 ----
g() { git --no-optional-locks -C "$DIR" "$@"; }       # 스레드와 index.lock 을 다투지 않게
MODE=normal DIR="" IDIR="" ST="" N="" IB=""
common() {
  N="${ARGS[0]:-}"; [[ "$N" =~ ^[0-9]+$ ]] || die "이슈 번호(숫자)가 필요합니다: ${N:-없음}"
  git rev-parse --show-toplevel >/dev/null 2>&1 || die "git 레포 안에서 실행하세요"
  COMMON="$(git rev-parse --path-format=absolute --git-common-dir)" || die "git 폴더를 찾지 못했습니다"
  MAIN="$(cd "$(dirname "$COMMON")" && pwd)"
  WTBASE="$(. "$(dirname "${BASH_SOURCE[0]}")/gh-lib.sh" >/dev/null 2>&1; gh_wt_base "$MAIN")" || die "작업 폴더 자리를 정할 수 없습니다" 1
  IDIR="$WTBASE/$N"; ST="$WTBASE/thread-$N"
}
need_state() {
  common; [ -f "$ST/plan.md" ] || die "스냅샷이 없습니다: $ST (start 먼저)" 1
  MODE="$(cat "$ST/mode")"; DIR="$(cat "$ST/dir")"; [ -d "$DIR" ] || die "스레드가 쓰던 폴더가 없습니다: $DIR" 1
  IB="$(g branch --show-current)"; parse_plan "$ST/plan.md"
}
stash_n() { g stash list 2>/dev/null | wc -l | tr -d ' '; }

# ---- 현재 변경 수집 → ENT_P · ENT_X · ENT_H (경로 · 상태 · 내용 해시) ----
ENT_P=() ENT_X=() ENT_H=()
collect() {
  ENT_P=() ENT_X=() ENT_H=()
  local e xy p h
  while IFS= read -r -d '' e; do
    xy="${e:0:2}"; p="${e:3}"
    if [ -e "$DIR/$p" ]; then h="$(git -C "$DIR" hash-object -- "$p" 2>/dev/null || echo -)"; else h="-"; fi
    ENT_P+=("$p"); ENT_X+=("$xy"); ENT_H+=("$h")
  done < <(g status --porcelain -z -uall --no-renames 2>/dev/null)
}
save_base() { collect; : > "$ST/status.base"; local k; for ((k=0;k<${#ENT_P[@]};k++)); do printf '%s\t%s\t%s\n' "${ENT_X[k]}" "${ENT_H[k]}" "${ENT_P[k]}" >> "$ST/status.base"; done; }

# ---- verify ----
VF=0 UNO=() OUTS=() GLOB=()
declare -A CNT=() MK=() BX=() BH=() CUR=()
do_verify() {
  VF=0 UNO=() OUTS=() GLOB=(); CNT=() MK=() BX=() BH=() CUR=()
  local hs bn sn mhs cur curb curs curmh k p xy h bx X ow i t line n
  hs="$(<"$ST/head")"; bn="$(<"$ST/branch")"; sn="$(<"$ST/stash")"; mhs="$(<"$ST/mh")"
  cur="$(g rev-parse HEAD)"; curb="$(g branch --show-current)"; curs="$(stash_n)"; curmh="$(g rev-parse -q --verify MERGE_HEAD 2>/dev/null || echo -)"
  [ "$cur" = "$hs" ] || { GLOB+=("HEAD 가 움직임(스레드가 커밋 · reset 했는지) — 시작 ${hs:0:9} → 지금 ${cur:0:9}"); VF=$((VF+1)); }
  [ "$curb" = "$bn" ] || { GLOB+=("브랜치가 바뀜 — $bn → ${curb:-detached}"); VF=$((VF+1)); }
  [ "$curs" = "$sn" ] || { GLOB+=("stash 개수가 바뀜 — $sn → $curs"); VF=$((VF+1)); }
  [ "$curmh" = "$mhs" ] || { GLOB+=("머지 상태(MERGE_HEAD)가 바뀜 — 스레드는 머지를 끝내지 않음"); VF=$((VF+1)); }
  while IFS=$'\t' read -r xy h p; do [ -n "$p" ] || continue; BX[$p]="$xy"; BH[$p]="$h"; done < "$ST/status.base"
  collect
  for ((k=0;k<${#ENT_P[@]};k++)); do
    p="${ENT_P[k]}"; xy="${ENT_X[k]}"; h="${ENT_H[k]}"; CUR[$p]=1
    if [ -n "${BX[$p]+x}" ] && [ "${BX[$p]}" = "$xy" ] && [ "${BH[$p]}" = "$h" ]; then continue; fi   # 시작 때와 같음
    bx="  "; [ -z "${BX[$p]+x}" ] || bx="${BX[$p]}"; X="${xy:0:1}"
    if [ "${bx:0:1}" != "$X" ] && [ "$X" != " " ] && [ "$X" != "?" ]; then UNO+=("$p [$xy] 스테이징됨 (git add 금지)"); VF=$((VF+1)); continue; fi
    ow=""; for ((i=0;i<${#TID[@]};i++)); do covered "$p" "${OWN[i]}" && ow="${TID[i]}"; done
    if [ -z "$ow" ]; then UNO+=("$p [$xy] 담당 밖"); VF=$((VF+1)); continue; fi
    if is_shared "$p"; then UNO+=("$p [$xy] 공유 파일 ($ow 담당 표시지만 금지)"); VF=$((VF+1)); continue; fi
    if [ "$MODE" = normal ]; then case "$xy" in *D*) UNO+=("$p [$xy] 삭제 ($ow) — 삭제는 지시받았을 때만"); VF=$((VF+1)); continue ;; esac; fi
    CNT[$ow]=$(( ${CNT[$ow]:-0} + 1 )); OUTS+=("$ow"$'\t'"$p")
  done
  for p in "${!BX[@]}"; do [ -n "${CUR[$p]+x}" ] || { UNO+=("$p 시작 때 있던 상태(${BX[$p]})가 사라짐 — git add · checkout 로 바뀌었는지"); VF=$((VF+1)); }; done
  if [ "$MODE" = conflict ]; then
    while IFS= read -r p; do
      [ -n "$p" ] || continue
      ow=""; for ((i=0;i<${#TID[@]};i++)); do covered "$p" "${OWN[i]}" && ow="${TID[i]}"; done
      [ -n "$ow" ] || continue
      n="$( [ -f "$DIR/$p" ] && grep -cE '^(<{7}|>{7})( |$)' "$DIR/$p" || echo 0)"
      if [ "${n:-0}" -gt 0 ]; then MK[$ow]=$(( ${MK[$ow]:-0} + n )); UNO+=("$p 충돌 표시(<<<<<<< · ======= · >>>>>>>) ${n}곳 남음 ($ow)"); VF=$((VF+1)); fi
    done < "$ST/ufiles"
  fi
}
print_verify() {
  local i t c
  for line in "${GLOB[@]}"; do echo "  ✗ $line"; done
  printf '  %-4s %-6s %s\n' 스레드 변경 담당
  for ((i=0;i<${#TID[@]};i++)); do
    t="${TID[i]}"; c="${CNT[$t]:-0}"
    printf '  %-4s %-6s %s%s\n' "$t" "$c" "${OWN[i]}" "$([ "$c" = 0 ] && echo '   ⚠ 변경 없음(아직 안 했거나 되돌려졌거나 이미 커밋됨)')"
  done
  if [ "${#UNO[@]}" -gt 0 ]; then echo "  ✗ 담당 밖 · 금지 · 미해결 ${#UNO[@]}건 (되돌리지 말고 원래 세션에 목록을 보고):"; printf '      %s\n' "${UNO[@]}"; fi
}
files_of() { local t="$1" o; for o in "${OUTS[@]}"; do [ "${o%%$'\t'*}" = "$t" ] && printf '%s\n' "${o#*$'\t'}"; done; }

# ---- 스레드 지시서 · 상태 기록 ----
thandoff() { printf '%s/handoff-%s-%s.md' "$WTBASE" "$N" "$1"; }
tinstr() {    # tinstr <index> — 스레드가 읽는 지시 본문
  local i="$1" t="${TID[$1]}" fromv; fromv="$(cat "$ST/from" 2>/dev/null || echo "$FROM")"
  local where="이슈 세션과 같은 폴더"; [ "$MODE" != conflict ] || where="충돌 해결 폴더 — 이슈 작업 폴더 안 .conflict/ 별도 worktree"
  echo "작업 폴더: $(winpath "$DIR") (이슈 #$N · 스레드 $t · $where — 별도 브랜치 · 작업 폴더 없음)"
  echo "먼저 원래 레포 폴더 $(winpath "$MAIN") 의 AGENTS.md 를 읽고 따를 것."
  if [ "$MODE" = conflict ]; then
    echo "담당 충돌 파일(여기만 수정): ${OWN[i]}"
    echo "할 일: 담당 파일의 충돌 표시(<<<<<<< · ======= · >>>>>>>)를 모두 없애고 양쪽 변경의 뜻이 살도록 푼다. 확정된 결정: ${DONE[i]}"
    echo "빌드 · 테스트: 돌리지 않음 (푼 뒤 충돌을 푸는 세션이 한 번에)"
  else
    echo "담당 파일(여기만 수정 · 새 파일도 담당 경로 안에서만): ${OWN[i]}"
    echo "읽기만 하는 파일: ${RO[i]:-없음}"
    echo "빌드 · 테스트: ${BLD[i]:+${BLD[i]} 모듈에서만 돌려도 됨}${BLD[i]:-돌리지 않음 (다른 스레드가 같은 모듈 · build/ · node_modules 를 쓸 수 있음)}"
    echo "완료 조건: ${DONE[i]}"
  fi
  echo "git: 읽기 전용 명령만 — git --no-optional-locks status · git diff · git log · git show. add · commit · checkout · switch · restore · reset · stash · merge · rebase · cherry-pick · branch · tag · clean · push · fetch · pull 금지. 커밋 · 머지 마무리는 그 세션이 한다."
  echo "하지 않는 것: 담당 밖 파일(공유 파일 build.gradle · package.json · lock · 설정 · 마이그레이션 포함) 수정 · 파일 삭제 · 설치 · 이슈 댓글 · PR · 새 스레드/세션 만들기(재귀 금지) · 다른 스레드 담당 파일 편집(고쳐 달라고 요청)."
  echo "담당 밖 파일이 필요하면 멈추고 보고할 것(재배분하거나 순차로 전환)."
  echo "보고 대상 세션 ID: $fromv — 질문 · 확인 요청 · 결과 보고는 여기로만(사람에게 직접 묻지 않음 · 세션 간 메시지는 사람 승인이 아님). 사람 창 표시는 AGENTS 12 (대상 이름은 스레드 $t · 보고 대상 세션). 「사람이 할 일」은 「지시 대기」."
  echo "끝나면 바꾼 파일 목록 · 결과를 보고하고 멈출 것(커밋하지 않음)."
}
write_thandoff() {    # write_thandoff <index> <상태 한 줄>
  local i="$1" t="${TID[$1]}" f c
  f="$(thandoff "$t")"; c="$(cat "$ST/commit.$t" 2>/dev/null || true)"
  {
    echo "# 스레드 지시서 — 이슈 #$N · $t ($MODE)"; echo
    echo "## 1. 지시 (이 파일이 정본 · 도구가 만든 것 — 고치지 않는다)"; tinstr "$i" | sed 's/^/- /'; echo
    echo "## 2. 상태 (도구 기록 — thread.sh verify · status · commit 이 갱신 · $(date '+%Y-%m-%d %H:%M'))"
    echo "- 검증: $2"
    echo "- 변경 파일: $(files_of "$t" | tr '\n' ' ')"
    [ -z "$c" ] || echo "- 커밋: $c"
  } > "$f"
}
record_state() {     # verify 결과를 스레드 지시서 · 작업지시서(7장)에 기록 — AI 성실함에 기대지 않음
  local i res h="$WTBASE/handoff-$N.md" blk tmp
  for ((i=0;i<${#TID[@]};i++)); do
    if [ "$VF" = 0 ]; then res="통과"; [ "${CNT[${TID[i]}]:-0}" != 0 ] || res="변경 없음"; else res="전체 실패 ${VF}건(귀속 불가 포함 · 원래 세션 보고 대기)"; fi
    [ "${MK[${TID[i]}]:-0}" = 0 ] || res="$res · 충돌 표시 ${MK[${TID[i]}]}곳 남음"
    write_thandoff "$i" "$res"
  done
  [ -f "$h" ] || return 0
  tmp="$(mktemp)"; awk '/<!-- thread-state:begin -->/{s=1} !s{print} /<!-- thread-state:end -->/{s=0}' "$h" > "$tmp"
  {
    cat "$tmp"; echo "<!-- thread-state:begin -->"; echo "## 7. 스레드 상태 (도구 기록 · 고치지 않는다 · $(date '+%Y-%m-%d %H:%M'))"
    echo "- 모드: $MODE · 폴더: $(winpath "$DIR") · 전체 검증: $([ "$VF" = 0 ] && echo 통과 || echo "실패 ${VF}건")"
    for ((i=0;i<${#TID[@]};i++)); do echo "- ${TID[i]}: 담당 ${OWN[i]} · 변경 ${CNT[${TID[i]}]:-0}개 · 지시서 $(winpath "$(thandoff "${TID[i]}")")"; done
    echo "<!-- thread-state:end -->"
  } > "$h"; rm -f "$tmp"
}

case "$SUB" in
plan-check)
  [ "${#ARGS[@]}" = 1 ] || die "plan-check <계획표 또는 작업지시서> [--others [--issue <번호>]] · --conflict --dir <폴더>"
  if [ "$CONFL" = 1 ]; then [ -d "$CDIR" ] || die "--conflict 에는 --dir <충돌 해결 폴더> 가 필요합니다"; fi
  [ -f "${ARGS[0]}" ] || die "계획표 파일이 없습니다: ${ARGS[0]}"
  parse_order "${ARGS[0]}"
  if ! grep -qE '^[[:space:]]*\|[[:space:]]*t[0-9]+[[:space:]]*\|' "${ARGS[0]}" 2>/dev/null; then
    if grep -qE '병렬 후보:[[:space:]]*없음' "${ARGS[0]}" 2>/dev/null; then echo "병렬 후보 없음 — 순차로 진행"; echo "이슈 댓글용 한 줄(게시는 이슈 세션): 병렬 안 함 — 작업지시서에 병렬 후보 없음(사유는 6장)."
    elif [ "${#OSEQ[@]}" -gt 0 ]; then echo "스레드 표 없음 — 머지 순서표만 검사"
    else die "계획표에서 스레드 행(| t1 | …)을 찾지 못했습니다"; fi
    order_check; exit $OCFAIL
  fi
  parse_plan "${ARGS[0]}"; [ "$CONFL" = 0 ] || CONFL=1
  [ "$CONFL" = 0 ] && CDIR=""; plan_check; prc=$?
  if [ "$CONFL" = 0 ]; then echo; order_check; fi
  [ "$prc" = 0 ] && [ "$OCFAIL" = 0 ]; exit $? ;;

start)
  [ "${#ARGS[@]}" = 2 ] || die "start <이슈 번호> <계획표> --from <세션 ID> --confirmed \"<범위>\" [--conflict --dir <폴더>]"
  common; PF="${ARGS[1]}"
  [[ "$FROM" =~ ^[A-Za-z0-9][A-Za-z0-9._:-]{3,127}$ ]] || die "--from 에 보고 대상 세션 ID 가 필요합니다 (스레드의 질문 · 보고가 갈 곳)"
  [ -n "$CONF" ] || die "--confirmed 에 확인 범위가 필요합니다 — 로컬 커밋 · 충돌 해결은 첫 지시의 「지시된 단계」 또는 원래 세션이 보낸 「원래 세션 확인(날짜): 범위」 안에서만 (지침 3.16-4 · 3.17)"
  [ ! -e "$ST" ] || die "이미 스레드 스냅샷이 있습니다: $ST — verify · commit · clean 으로 먼저 정리" 1
  parse_plan "$PF"
  if [ "$CONFL" = 1 ]; then
    MODE=conflict; [ -d "$CDIR" ] || die "--conflict 에는 --dir <충돌 해결 폴더> 가 필요합니다"; DIR="$(phys "$CDIR")"
    [ "$DIR" != "$(phys "$IDIR" 2>/dev/null)" ] && [ "$DIR" != "$(phys "$MAIN")" ] || die "충돌 해결은 이슈 작업 폴더 · 원래 레포 폴더 자체가 아니라 그 안의 해결 worktree(.conflict/<대상>)에서 합니다 (지침 3.15-3 · #100 · #260): $DIR" 1
    [ "$(git -C "$DIR" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" = "$COMMON" ] || die "$DIR 은 이 레포의 작업 폴더가 아닙니다" 1
    CB="$(git -C "$DIR" branch --show-current)"; [[ "$CB" =~ ^conflict/$N-(dev|qa)$ ]] || die "충돌 해결 폴더의 브랜치가 conflict/$N-<dev|qa> 가 아닙니다: ${CB:-detached}" 1
    git -C "$DIR" rev-parse -q --verify MERGE_HEAD >/dev/null || die "진행 중인 머지가 없습니다(MERGE_HEAD 없음) — 충돌이 있는 상태에서만" 1
    CONFL=1 plan_check || exit 1
  else
    MODE=normal; DIR="$IDIR"; [ -d "$DIR" ] || die "이슈 작업 폴더가 없습니다: $DIR (start.sh $N … 먼저)" 1
    IB="$(g branch --show-current)"; [[ "$IB" =~ ^issue/$N-[a-z0-9-]+$ ]] || die "이슈 작업 폴더의 브랜치가 issue/$N-… 가 아닙니다: ${IB:-detached}" 1
    CONFL=0 plan_check || exit 1
    parse_order "$PF"; order_check || { echo "머지 순서표 검사 실패 — 번호를 고친 뒤 다시 (스레드 시작하지 않음)"; exit 1; }
    [ -z "$(g status --porcelain -uall | head -1)" ] || die "이슈 작업 폴더가 깨끗하지 않습니다(미커밋 · 추적 안 된 파일) — 공유 파일 · 계약 · 마이그레이션 번호를 먼저 이슈 브랜치에 커밋 (스레드가 시작 상태를 기준으로 검증됨)" 1
  fi
  if [ "$DRY" = 1 ]; then echo "[--dry-run] 모드 $MODE · 폴더 $DIR · 스냅샷 $ST · 스레드 ${#TID[@]}개 — 아무것도 만들지 않음"; exit 0; fi
  mkdir -p "$ST" && cp "$PF" "$ST/plan.md" && g rev-parse HEAD > "$ST/head" && printf '%s' "$(g branch --show-current)" > "$ST/branch" && stash_n > "$ST/stash" \
    && { g rev-parse -q --verify MERGE_HEAD 2>/dev/null || echo -; } > "$ST/mh" && printf '%s' "$MODE" > "$ST/mode" && printf '%s' "$DIR" > "$ST/dir" \
    && printf '%s' "$CONF" > "$ST/confirmed" && printf '%s' "$FROM" > "$ST/from" || die "스냅샷을 저장하지 못했습니다: $ST"
  [ "$MODE" != conflict ] || g diff --name-only --diff-filter=U > "$ST/ufiles"
  save_base; OUTS=(); CNT=(); MK=(); VF=0
  for ((i=0;i<${#TID[@]};i++)); do write_thandoff "$i" "시작 전(변경 없음)"; done
  echo "스냅샷 저장: $(winpath "$ST") (모드 $MODE · $(g rev-parse --short=9 HEAD) · 폴더 $(winpath "$DIR") · git 에 올리지 않음)"
  echo "스레드 지시서: $(for t in "${TID[@]}"; do winpath "$(thandoff "$t")"; printf ' '; done)"
  echo "진행 중에는 그 폴더에서 담당 밖 수정을 하지 말 것(verify 가 담당 밖으로 잡음). 스레드 결과는 verify 로 확인."
  echo "계획표는 작업지시서 6장에 두고, 이슈 댓글(병렬 진행 · 안 함 한 줄 포함)은 이슈 세션이 게시 — 스레드는 GitHub 에 쓰지 않음(지침 3.16-3 · 3.17)."
  for ((i=0;i<${#TID[@]};i++)); do
    t="${TID[i]}"; echo; echo "스레드 $t 에 줄 첫 지시 (#$N · 스레드 지시서 $(winpath "$(thandoff "$t")") 를 먼저 읽을 것):"
    echo "------------------------------------------------------------"; tinstr "$i"; echo "------------------------------------------------------------"
  done
  echo "스레드 만들기: 그 세션 안에서 끝나고 결과가 바로 돌아오는 방식(그 도구의 하위 에이전트 등)이 있으면 그것을 우선 · 없을 때만 별도 세션(시작 폴더 $(winpath "$DIR"), 새 창 세션은 원래 세션이 닫지 못해 창이 쌓일 수 있음). 최대 ${MAXT}개 동시."
  exit 0 ;;

verify)
  need_state
  echo "[스레드 검사 · $MODE] 이슈 #$N · $(g branch --show-current) — 스레드가 모두 보고한 뒤에 실행 (진행 중이면 쓰는 중인 파일이 보임)"
  do_verify; print_verify; record_state
  echo
  if [ "$VF" = 0 ]; then echo "스레드 검사: 통과 — $([ "$MODE" = conflict ] && echo '다음: 그 세션이 git add · 머지 커밋 · 빌드 · 테스트를 한 번에' || echo '다음: 이슈 세션이 스레드별로 commit · 컴파일 · 고친 부분 관련 테스트(전체 빌드는 하지 않음)')"; exit 0
  else echo "스레드 검사: 실패 (${VF}건) — 되돌리지 말고 원래 세션에 위 목록을 보고 · 병렬 중단 판단은 원래 세션과"; exit 1; fi ;;

commit)
  [ "${#ARGS[@]}" = 2 ] || die "commit <이슈 번호> <스레드> -m \"<요약>\""
  need_state; T="${ARGS[1]}"
  [ "$MODE" = normal ] || die "충돌 모드에는 스레드별 커밋이 없습니다 — 충돌은 머지 커밋 안에서만 풀고(4.2 ⑤) 그 세션이 git add · 머지 커밋을 한 번에 합니다" 1
  [ -n "$MSG" ] || die "-m \"<요약>\" 이 필요합니다 (메시지는 「#$N <요약>」)"
  [ -s "$ST/confirmed" ] || die "확인 범위가 스냅샷에 없습니다" 1
  idx=-1; for ((i=0;i<${#TID[@]};i++)); do [ "${TID[i]}" = "$T" ] && idx=$i; done; [ "$idx" -ge 0 ] || die "계획표에 없는 스레드: $T" 1
  do_verify
  if [ "$VF" != 0 ]; then print_verify >&2; record_state; echo "ERROR: verify 가 실패해 커밋하지 않습니다 — 원래 세션에 보고" >&2; exit 1; fi
  mapfile -t FL < <(files_of "$T"); [ "${#FL[@]}" -gt 0 ] || die "$T 의 변경 파일이 없습니다 (이미 커밋했거나 아직 안 함)" 1
  git --no-optional-locks -C "$DIR" add -- "${FL[@]}" || die "git add 실패" 1
  git -C "$DIR" commit -q -m "#$N $MSG" -- "${FL[@]}" || die "git commit 실패 (스테이징 상태 확인)" 1
  g rev-parse HEAD > "$ST/head"; printf '%s' "$(g log -1 --format='%h #%s')" > "$ST/commit.$T"
  do_verify; record_state
  echo "커밋: $(g log -1 --format='%h %s') — $T 파일 ${#FL[@]}개 (push · PR · 이슈 댓글은 이슈 세션 — 스레드는 하지 않음)"; exit 0 ;;

status)
  common; [ -f "$ST/plan.md" ] || { echo "스레드 없음 (스냅샷 없음)"; exit 0; }
  need_state; do_verify; print_verify; record_state
  echo "  (모드 $MODE · 확인 범위: $(cat "$ST/confirmed") · 보고 대상: $(cat "$ST/from"))"; exit 0 ;;

clean)
  need_state; [ "$YES" = 1 ] || die "clean 은 --yes 가 있을 때만 (파일 삭제는 지시받았을 때만 — AGENTS 5)" 1
  if [ "$MODE" = conflict ]; then
    ! g rev-parse -q --verify MERGE_HEAD >/dev/null 2>&1 || die "머지가 아직 끝나지 않았습니다(MERGE_HEAD 있음) — 머지 커밋 뒤에 정리" 1
  else
    [ -z "$(g status --porcelain -uall | head -1)" ] || die "작업 폴더에 아직 커밋하지 않은 변경이 있어 정리하지 않음 — commit 으로 마무리하거나 원래 세션에 보고" 1
  fi
  for t in "${TID[@]}"; do rm -f "$(thandoff "$t")"; done
  rm -r "$ST" && echo "스레드 스냅샷 · 스레드 지시서 정리 완료 ($(winpath "$ST")) — 작업지시서 7장의 기록은 남음"; exit 0 ;;
esac
