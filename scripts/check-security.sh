#!/usr/bin/env bash
# 보안 검사 — PR 머지 전에 이 브랜치에서 추가된 줄만 보고 보안 개발 지침 위반 · 확인 대상을 찾는다.
# 보안 개발 지침(docs/secure-coding.md) 2장. 항목 번호는 SEC-001 ~ 021 (보안 개발 지침).
#
#   bash scripts/check-security.sh <브랜치>                 origin/<브랜치> 를 기준(origin/prod)과 비교
#   bash scripts/check-security.sh <브랜치> --base <기준>   핫픽스는 분기한 PROD- 태그
#   bash scripts/check-security.sh HEAD                    push 전에 지금 커밋(HEAD)으로 미리 보기
#   bash scripts/check-security.sh <브랜치> --prior "<커밋…>"  앞 이슈 위에 쌓은 이슈 — 「확인」 가운데 앞 이슈 끝(그 커밋들)에 같은 파일 · 같은 글로 이미 있던 줄은 「앞 이슈에서 본 것」으로 따로 센다(#1284 · pr.sh 가 넘김 · 「실패」는 나누지 않음 · 나눌 수 없으면 이 이슈 것)
#                                                           앞 이슈 끝이 둘 이상으로 갈라졌으면 한 끝이 넣었고 다른 끝이 지우지 않은 줄만 앞 이슈 것(서로 충돌해도 같은 길 · 라이브러리 파일은 한 끝의 내용과 같고 다른 끝이 건드리지 않았을 때만), 커밋 이력에만 남은 「확인」은 그 커밋이 앞 이슈 끝의 조상일 때 앞 이슈 것(#1291)
#
# 실패: 비밀값 · 키 파일 · 로그에 비밀값 · printStackTrace → 머지하지 않는다
#   비밀값(SEC-010)은 커밋마다 추가된 줄도 본다 — 넣었다 지운 값은 토큰 · 키 형식이면 실패, password 류면 확인
#   키 파일(SEC-010)도 커밋마다 추가된 파일 이름을 본다 — 넣었다 지운 키 파일은 실패
# 확인: 사람이 보고 판단해 PR 본문에 적는다 (실패 아님)
# 비밀값으로 잡힌 줄은 내용을 출력하지 않는다 (파일:줄만).
# 브랜치는 origin 기준으로 본다 (시작할 때 git fetch). NO_FETCH=1 이면 fetch 생략.
# 출력 마지막 줄은 PR 본문에 붙일 「보안 검사: …」 한 줄.
# 종료 코드: 0 통과 · 1 실패(머지하지 않음) · 2 인자 · git 오류
# 종류: 검사
set -euo pipefail

die()  { printf 'ERROR: %s\n' "$1" >&2; exit 2; }
# WSL 에서 실행하면 git 로그인 · 경로가 달라 엉뚱한 결과가 난다 → 멈춤 (Git Bash 로 실행)
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  die "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요 — Git Bash 창에서 실행하거나, PowerShell · cmd 는 PATH 맨 앞에 C:\\Program Files\\Git\\bin 추가(README 「Windows 에서 실행」) 또는 scripts\\sh 사용"
fi
usage() { sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'; }

ARGV=("$@")   # 복사본에서 돌릴 때 같은 인자로 (#1404)
B="" BASE="origin/prod" PRIOR=()
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --base) [ $# -ge 2 ] || die "--base 뒤에 기준을 적으세요"; BASE="$2"; shift 2 ;;
    --prior) [ $# -ge 2 ] || die "--prior 뒤에 앞 이슈 끝 커밋을 적으세요"; read -r -a _pr <<< "$2"; PRIOR+=("${_pr[@]+"${_pr[@]}"}"); shift 2 ;;
    -*) die "알 수 없는 옵션: $1 (-h 로 사용법)" ;;
    *) [ -z "$B" ] || die "인자가 너무 많습니다: $1"; B="${1#origin/}"; shift ;;
  esac
done
[ -n "$B" ] || { usage; die "검사할 브랜치가 필요합니다"; }

git rev-parse --git-dir >/dev/null 2>&1 || die "git 레포 안에서 실행하세요"
git remote get-url origin >/dev/null 2>&1 || die "origin 원격이 없습니다"
if [ "${NO_FETCH:-}" != 1 ]; then
  git fetch --quiet --prune origin || die "git fetch 실패 (GitHub 연결 확인)"
  git fetch --quiet --tags origin 2>/dev/null || printf '주의: 일부 태그를 받지 못했습니다 (로컬 태그가 origin 과 다름)\n' >&2
fi
# WSL 디스크의 복사본에서 돌리기 (#1404 · wsl-run.sh) — origin 에 올라간 브랜치를 볼 때만. HEAD(올리지 않은 커밋) · 기준이 origin · 릴리스 태그가 아닌 호출은 지금처럼.
# 위의 받기는 옮기기 전에 지금처럼 이 레포에 한다(부른 쪽이 이 레포의 origin/… 을 이어 읽을 수 있다). 못 옮기면 까닭 한 줄 뒤 아래로 이어진다(Git Bash).
# 앞 이슈 끝 커밋(--prior)이 복사본에 없으면 옮기지 않는다(나누지 않고 조용히 달라지지 않게). 기준이 태그면 복사본의 그 태그가 이 레포와 같을 때만.
if [ "$B" != HEAD ] && [ -f "$(dirname "$0")/wsl-run.sh" ]; then
  _tg="" _go=0
  case "$BASE" in
    origin/*) _go=1 ;;
    PROD-[0-9]*|QAS-[0-9]*) _tg="$(git rev-parse --verify --quiet "refs/tags/$BASE^{commit}" 2>/dev/null || true)"; [ -z "$_tg" ] || _go=1 ;;
  esac
  if [ "$_go" = 1 ]; then
    # shellcheck disable=SC1091
    . "$(dirname "$0")/wsl-run.sh"
    WSL_COPY_ENV=(NO_FETCH=1); WSL_COPY_NEED="$(git rev-parse --verify --quiet "origin/$B^{commit}" 2>/dev/null || true) ${PRIOR[*]+"${PRIOR[*]}"}"
    [ -z "$_tg" ] || { WSL_COPY_TAGS=must; WSL_COPY_TAG="$BASE=$_tg"; }
    wsl_copy_dispatch "$0" ${ARGV[@]+"${ARGV[@]}"} || :
  fi
fi

ref_ok() { git rev-parse --verify --quiet "$1^{commit}" >/dev/null; }
if [ "$B" = HEAD ]; then REF=HEAD; else REF="origin/$B"; fi
ref_ok "$BASE" || die "기준을 찾을 수 없습니다: $BASE"
ref_ok "$REF"  || die "origin 에 브랜치가 없습니다: $B (push 했는지 확인 · push 전이면 HEAD)"

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
ADDED="$TMP/added"   # 파일<TAB>줄<TAB>내용 — 기준에서 갈라진 뒤 추가된 줄만
git -c core.quotePath=false diff -U0 --no-color --no-ext-diff "$BASE...$REF" | awk '
  /^\+\+\+ /   { f = ($0 == "+++ /dev/null") ? "" : substr($0, 7); next }
  /^@@/        { match($0, /\+[0-9]+/); n = substr($0, RSTART + 1, RLENGTH - 1) + 0; next }
  /^\+/        { if (f != "") printf "%s\t%d\t%s\n", f, n, substr($0, 2); n++; next }
' > "$ADDED"
# 커밋마다 추가된 줄 중 위(최종 차이)에 없는 것 — 넣었다가 지운 값. 줄 칸은 「줄 (커밋 해시)」
# 머지 커밋은 손으로 푼 부분만(remerge) — 받아 온 기준 내용은 다시 보지 않는다
# git 2.36 미만은 remerge 를 못 쓴다 → 커밋별 검사만 건너뛰고 「확인」 1건 (모든 PR 이 막히지 않게)
HIST="$TMP/hist" HIST_SKIP=""
if git log -1 -p --diff-merges=remerge --format= "$REF" >/dev/null 2>&1; then
git -c core.quotePath=false log --reverse -p -U0 --no-color --no-ext-diff --diff-merges=remerge --format='%x01%h' "$BASE..$REF" > "$TMP/log" || die "git log 실패 (커밋별 검사)"
awk '
  FILENAME == ARGV[1] { f = $0; sub(/\t.*/, "", f); t = $0; sub(/^[^\t]*\t[^\t]*\t/, "", t); seen[f "\t" t] = 1; next }
  /^\001/      { c = substr($0, 2); f = ""; next }
  /^diff /     { f = ""; next }
  /^\+\+\+ /   { f = ($0 == "+++ /dev/null") ? "" : substr($0, 7); next }
  /^@@/        { match($0, /\+[0-9]+/); n = substr($0, RSTART + 1, RLENGTH - 1) + 0; next }
  /^\+/        { if (f != "") { t = substr($0, 2); if (!((f "\t" t) in seen)) { seen[f "\t" t] = 1; printf "%s\t%d (커밋 %s)\t%s\n", f, n, c, t } } n++; next }
' "$ADDED" "$TMP/log" > "$HIST"
else
  HIST_SKIP="$(git --version)"; : > "$HIST"
fi
NEWFILES="$(git -c core.quotePath=false diff --name-only --diff-filter=AR "$BASE...$REF")"
CHANGED="$(git -c core.quotePath=false diff --name-only "$BASE...$REF")"

# 앞 이슈에서 본 「확인」 나누기 (#1284) — 앞 이슈 끝(하나로 정한 것)이 기준에서 갈라진 뒤 추가한 줄(파일<TAB>내용)을 센다.
# PRIORMAX: 「개수<TAB>파일<TAB>내용」. 끝 커밋을 읽지 못하면 나누지 않는다(PRIOR_ON=0 — 모두 이 이슈 것으로 셈).
PRIOR_ON=0 PRIORMAX="$TMP/prior-max" NPRIOR=0 PRIOR_ALL=()
if [ "${#PRIOR[@]}" -gt 0 ]; then
  PRIOR_ON=1; : > "$TMP/prior-all"
  # 끝마다 이 브랜치가 실제로 받은 데까지(merge-base)로 바꾸고(앞 이슈가 나중에 받은 커밋은 이 브랜치에 없다), 그 가운데 맨 위 것만 남긴다(merge-base --independent).
  # 아래 단까지 견주면 앞 이슈가 지운 줄을 이 이슈가 되살려도 「앞 이슈에서 본 것」이 된다. 끝을 읽지 못하면 나누지 않는다.
  # 한계: 줄의 글로만 견준다 — 같은 파일에서 앞 이슈 줄을 지우고 같은 글을 다른 자리에 넣으면 앞 이슈 것으로 센다.
  # 앞 이슈 끝이 이 브랜치의 끝을 품고 있으면(공통 조상 = 이 브랜치 끝 · 앞 이슈가 이 이슈를 받았거나 같은 커밋) 이 이슈의 줄이 모두 「앞 이슈 것」이 되므로 나누지 않는다(#1291 · pr.sh 가 보통 막지만 여기서도).
  _head="$(git rev-parse --verify --quiet "$REF^{commit}" 2>/dev/null)" || _head=""
  _eff=(); for p in "${PRIOR[@]}"; do ref_ok "$p" && p="$(git merge-base "$p" "$REF" 2>/dev/null)" && [ -n "$p" ] && [ -n "$_head" ] && [ "$p" != "$_head" ] || { PRIOR_ON=0; break; }; _eff+=("$p"); done
  # PRIOR_ALL — 이 브랜치가 받은 앞 이슈 끝 전부(모두 읽었을 때만). 커밋 이력에만 남은 「확인」을 넣은 커밋이 이 가운데 하나의 조상이면 앞 이슈의 커밋이다(#1291).
  [ "$PRIOR_ON" = 0 ] || PRIOR_ALL=("${_eff[@]}")
  # 맨 위 끝(서로 품지 않는 것)만 남긴다. 둘 이상이면(앞 이슈가 갈라짐 · #1291) 「다른 끝이 지운 줄」을 모아 둔다 — 줄(파일 · 글)이 두 끝의 공통 조상에 있었는데 한 끝에서 없어졌으면 지움이다
  # (파일을 통째로 지움 · 이름 바꿈도 옛 자리에서는 지움 — --no-renames). 지운 끝이 하나라도 있는 줄은 이 이슈가 되살린 것일 수 있어 앞 이슈 것으로 세지 않는다.
  # 공통 조상이 여럿이면(두 끝이 같은 이슈들을 따로 받음) 전부 본다 — 어느 공통 조상에서든 한 끝으로 오며 없어진 줄은 지움이다(지움이 늘 뿐이라 이 이슈 쪽으로만 기운다).
  # 공통 조상을 읽지 못하면 나누지 않는다. 끝이 하나면 지움 목록이 비어 전과 같은 결과다(같은 길).
  : > "$TMP/prior-del"
  if [ "$PRIOR_ON" = 1 ]; then
    p="$(git merge-base --independent "${_eff[@]}" 2>/dev/null)" && [ -n "$p" ] && mapfile -t PRIOR <<< "$p" || PRIOR_ON=0
  fi
  if [ "$PRIOR_ON" = 1 ] && [ "${#PRIOR[@]}" -gt 1 ]; then
    for ((_i = 0; _i < ${#PRIOR[@]} && PRIOR_ON == 1; _i++)); do for ((_j = _i + 1; _j < ${#PRIOR[@]}; _j++)); do
      _all="$(git merge-base --all "${PRIOR[_i]}" "${PRIOR[_j]}" 2>/dev/null)" && [ -n "$_all" ] || { PRIOR_ON=0; break; }
      for _a in $_all; do for t in "${PRIOR[_i]}" "${PRIOR[_j]}"; do
        { git -c core.quotePath=false diff -U0 --no-color --no-ext-diff --no-renames "$_a" "$t" | awk '
            /^diff /         { h = 1; next }
            h && /^--- /     { f = ($0 == "--- /dev/null") ? "" : substr($0, 7); next }
            h && /^\+\+\+ / { h = 0; next }
            /^@@/            { next }
            /^-/             { if (f != "") printf "%s\t%s\n", f, substr($0, 2) }'; [ "${PIPESTATUS[0]}" = 0 ]; } >> "$TMP/prior-del" || { PRIOR_ON=0; break 4; }
      done; done
    done; done
  fi
  for p in "${PRIOR[@]}"; do
    [ "$PRIOR_ON" = 1 ] || break
    { echo "@@TIP"; git -c core.quotePath=false diff -U0 --no-color --no-ext-diff "$BASE...$p" | awk '
        /^\+\+\+ /   { f = ($0 == "+++ /dev/null") ? "" : substr($0, 7); next }
        /^@@/        { next }
        /^\+/        { if (f != "") printf "%s\t%s\n", f, substr($0, 2) }'; [ "${PIPESTATUS[0]}" = 0 ]; } >> "$TMP/prior-all" || { PRIOR_ON=0; break; }
  done
  if [ "$PRIOR_ON" = 1 ]; then
    # 같은 줄이 여러 끝에 있으면 가장 많은 쪽 개수까지만(더하지 않음 — 이 이슈 쪽으로 기움) · 다른 끝이 지운 줄은 뺀다
    awk 'FILENAME == ARGV[1] { del[$0] = 1; next }
         $0 == "@@TIP" { for (k in c) { if (c[k] > m[k]) m[k] = c[k] } split("", c); next } { c[$0]++ }
         END { for (k in c) { if (c[k] > m[k]) m[k] = c[k] } for (k in m) if (!(k in del)) printf "%d\t%s\n", m[k], k }' "$TMP/prior-del" "$TMP/prior-all" > "$PRIORMAX" || PRIOR_ON=0
  fi
  [ "$PRIOR_ON" = 1 ] || printf '주의: 앞 이슈 끝 커밋을 읽지 못했거나 갈라진 끝의 공통 조상을 읽지 못했거나 앞 이슈 끝이 이 브랜치의 끝을 품고 있어 「확인」을 나누지 않음 — 커밋 이력에만 남은 것 말고는 모두 이 이슈 것으로 셈\n' >&2
fi
# split_prior <걸린 줄(파일<TAB>줄<TAB>내용)> → OWN_HITS(이 이슈 것) · PRIOR_HITS(앞 이슈에서 본 것) — 같은 줄은 앞 이슈에 있던 개수만큼만 앞 이슈 것
split_prior() {
  OWN_HITS="$1" PRIOR_HITS=""
  [ "$PRIOR_ON" = 1 ] && [ -n "$1" ] || return 0
  printf '%s\n' "$1" | awk -F'\t' -v out="$TMP/prior-hit" '
    FILENAME == ARGV[1] { n = $1; k = $0; sub(/^[^\t]*\t/, "", k); mx[k] = n + 0; next }
    { t = $0; sub(/^[^\t]*\t[^\t]*\t/, "", t); k = $1 "\t" t
      if (used[k] < mx[k]) { used[k]++; print > out } else print }
  ' "$PRIORMAX" - > "$TMP/own-hit" || { OWN_HITS="$1"; PRIOR_HITS=""; rm -f "$TMP/prior-hit"; return 0; }
  OWN_HITS="$(cat "$TMP/own-hit")"; PRIOR_HITS="$(cat "$TMP/prior-hit" 2>/dev/null || true)"; rm -f "$TMP/prior-hit" "$TMP/own-hit"
}

# 이 검사 자체와 지침 문서는 패턴 설명이 들어 있어 제외 — 비밀값(SEC-010)은 이 두 파일도 본다
SELF='^(scripts/check-security\.sh|docs/secure-coding\.md)$'
TEST='(^backend/src/test/|\.test\.(ts|tsx|js)$|\.spec\.(ts|tsx|js)$|/__tests__/|(^|/)tests?/|(^|/)test_[^/]*\.py$|_test\.py$)'
MAIN='^(backend/src/main/|frontend/src/|frontend/public/)'

NFAIL=0 NCHK=0 SCC_LIST=""
note_scc() { case " $SCC_LIST " in *" $1 "*) ;; *) SCC_LIST="$SCC_LIST $1" ;; esac; }

# scan <실패|확인> <SCC> <제목> <파일 정규식> <제외 파일 정규식> <줄 정규식> [<제외 줄 정규식>] [ci] [hide]
#   ci   : 대소문자 무시 (정규식은 소문자로 적는다)
#   hide : 줄 내용을 출력하지 않는다 (비밀값)
scan() {
  local level="$1" scc="$2" title="$3" fre="$4" xre="$5" lre="$6" nre="${7:-}" ci="${8:-}" hide="${9:-}" hits
  # 정규식은 환경 변수로 넘긴다 (awk -v 는 \. \$ 같은 역슬래시를 풀어 버림)
  hits="$(FRE="$fre" XRE="$xre" LRE="$lre" NRE="$nre" CI="$ci" SELFRE="$SELF" awk -F'\t' '
    BEGIN { fre = ENVIRON["FRE"]; xre = ENVIRON["XRE"]; lre = ENVIRON["LRE"]; nre = ENVIRON["NRE"]; ci = ENVIRON["CI"]; self = ENVIRON["SELFRE"] }
    { f = $1; t = $0; sub(/^[^\t]*\t[^\t]*\t/, "", t); s = (ci == "ci") ? tolower(t) : t }
    f ~ self { next }
    fre != "" && f !~ fre { next }
    xre != "" && f ~ xre { next }
    s ~ lre && (nre == "" || s !~ nre) { print f "\t" $2 "\t" t }
  ' "$ADDED")"
  report "$level" "$scc" "$title" "$hits" "$hide"
}

# report <실패|확인> <SCC> <제목> <걸린 줄(파일<TAB>줄<TAB>내용)> [hide]
#   hist : 커밋 이력에서 온 줄(줄 칸이 「줄 (커밋 해시)」) — 줄의 글로 견주지 않고, 그 줄을 넣은 커밋이 앞 이슈 끝의 조상일 때만 앞 이슈 것(#1291 · 확인하지 못하면 이 이슈 것)
split_hist() {   # split_hist <걸린 줄> → OWN_HITS · PRIOR_HITS
  OWN_HITS="$1" PRIOR_HITS=""
  [ "${#PRIOR_ALL[@]}" -gt 0 ] && [ -n "$1" ] || return 0
  local line c t own="" pri="" isp
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    c="$(printf '%s\n' "$line" | cut -f2 | sed -nE 's/.*\(커밋 ([0-9a-f]+)\).*/\1/p')"; isp=0
    if [ -n "$c" ]; then for t in "${PRIOR_ALL[@]}"; do if git merge-base --is-ancestor "$c" "$t" 2>/dev/null; then isp=1; break; fi; done; fi
    if [ "$isp" = 1 ]; then pri="$pri${pri:+$'\n'}$line"; else own="$own${own:+$'\n'}$line"; fi
  done <<< "$1"
  OWN_HITS="$own" PRIOR_HITS="$pri"
}
report() {
  local level="$1" scc="$2" title="$3" hits="$4" hide="${5:-}" n pn
  [ -n "$hits" ] || return 0
  if [ "$level" = 확인 ]; then
    if [ "${6:-}" = hist ]; then split_hist "$hits"; else split_prior "$hits"; fi; hits="$OWN_HITS"
    if [ -n "$PRIOR_HITS" ]; then
      pn="$(printf '%s\n' "$PRIOR_HITS" | wc -l | tr -d ' ')"; NPRIOR=$((NPRIOR + pn))
      printf '  · [앞 이슈에서 본 것] %s %s — %s건\n' "$scc" "$title" "$pn"
      printf '%s\n' "$PRIOR_HITS" | awk -F'\t' '{ printf "      %s:%s\n", $1, $2 }'
    fi
    [ -n "$hits" ] || return 0
  fi
  n="$(printf '%s\n' "$hits" | wc -l | tr -d ' ')"
  if [ "$level" = 실패 ]; then NFAIL=$((NFAIL + n)); printf '  ✗ [실패] %s %s — %s건\n' "$scc" "$title" "$n"
  else NCHK=$((NCHK + n)); note_scc "$scc"; printf '  ? [확인] %s %s — %s건\n' "$scc" "$title" "$n"; fi
  if [ "$hide" = hide ]; then
    printf '%s\n' "$hits" | awk -F'\t' '{ printf "      %s:%s (내용은 출력하지 않음)\n", $1, $2 }'
  else
    printf '%s\n' "$hits" | awk -F'\t' '{ t = $3; gsub(/^[ \t]+/, "", t); if (length(t) > 140) t = substr(t, 1, 140) "…"; printf "      %s:%s  %s\n", $1, $2, t }'
  fi
}

echo "[보안 검사] $REF · 기준 $BASE · 추가된 줄 $(wc -l < "$ADDED" | tr -d ' ')줄"

# ---- 실패 ----
# SEC-010 비밀값 — 한 줄이 아래 중 하나라도 맞으면 1건
#   ① 따옴표 안 값 · 설정 기본값 · 키 · 토큰 형식 (걸린 값에 sample 등 자리표시 낱말이 있으면 제외 — 줄의 다른 곳은 보지 않음)
#   ② GitHub 토큰 형식 — 모든 파일. 형식이 정해져 있어 줄의 낱말로 제외하지 않는다 (x 만 채운 자리표시는 제외)
#   ③ yml · properties 의 따옴표 없는 값 · ${이름:기본값} 의 기본값 — 키가 password 등으로 끝날 때. 값 전체가 자리표시면 제외
#     공백이 든 값은 키가 password · passwd · pwd 로 끝날 때만
QUOTED='(password|passwd|pwd|secret|api[_-]?key|access[_-]?key|auth[_-]?token|private[_-]?key)["'"'"']?[ \t]*[:=][ \t]*["'"'"'][^"'"'"' \t$<{]{6,}["'"'"']|(password|passwd|secret|token)[a-z_.-]*[ \t]*:[ \t]*\$\{[a-z0-9_.]+:[^}]{4,}\}|-----begin [a-z ]*private key-----|akia[0-9a-z]{16}|glpat-[0-9a-z_-]{20}|_auth[t]oken=[^$ \t]'
QUOTED_SKIP='(example|sample|dummy|changeme|placeholder|<[^>]*>|\$\{[a-z0-9_.]+\}|\*\*\*)'
GHTOKEN='gh[pousr]_[a-z0-9]{36,}|github_pat_[a-z0-9_]{22,}'
CONFKEY='^[ \t]*(-[ \t]+)?(export[ \t]+)?[a-z0-9_.-]*(password|passwd|pwd|secret|token|api[_.-]?key|access[_.-]?key|private[_.-]?key)[ \t]*[:=][ \t]*'
PLACEHOLDER='^(changeme|change-me|example|sample|dummy|placeholder|null|none|true|false|x+|\*+)$|^your[-_]|^<.*>$|^\{.*\}$|^enc\(|^!vault'
secret_scan() {   # secret_scan <실패|확인> <제목> <파일 정규식> <제외 파일 정규식> [<입력>] [strong|weak]
  local hits
  #   strong : 형식이 정해진 토큰 · 키만   weak : password 류(키=값 모양)만
  hits="$(FRE="$3" XRE="$4" WANT="${6:-}" QUOTED="$QUOTED" QSKIP="$QUOTED_SKIP" GHTOKEN="$GHTOKEN" CONFKEY="$CONFKEY" PH="$PLACEHOLDER" awk -F'\t' '
    BEGIN { fre = ENVIRON["FRE"]; xre = ENVIRON["XRE"]; want = ENVIRON["WANT"]; quoted = ENVIRON["QUOTED"]; qskip = ENVIRON["QSKIP"]
            ghtoken = ENVIRON["GHTOKEN"]; confkey = ENVIRON["CONFKEY"]; ph = ENVIRON["PH"] }
    function github_token(s) { gsub(/(gh[pousr]|github_pat)_x+/, "", s); return s ~ ghtoken }
    # 걸린 곳마다 값만 떼어 자리표시인지 본다 → 2 토큰 · 키 형식 · 1 password 류 · 0 없음
    function quoted_kind(s,   m, v, kind, found) {
      found = 0
      while (match(s, quoted)) {
        m = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH); v = m; kind = 1
        if (m ~ /^(-----|akia|glpat-)/) kind = 2
        else if (m ~ /^_auth/) { kind = 2; sub(/^[^=]*=/, "", v); if (match(s, /^[^ \t]*/)) v = v substr(s, 1, RLENGTH) }
        else if (m ~ /\}$/) { sub(/^[^{]*\{[a-z0-9_.]+:/, "", v); sub(/\}$/, "", v) }
        else { sub(/["\047]$/, "", v); sub(/^.*["\047]/, "", v) }
        if (v !~ qskip && kind > found) found = kind
      }
      return found
    }
    function plain_value(f, s,   v, k, spaced) {
      if (f !~ /\.(yml|yaml|properties)$/ || !match(s, confkey)) return 0
      k = substr(s, 1, RLENGTH); sub(/[ \t]*[:=][ \t]*$/, "", k)
      v = substr(s, RLENGTH + 1); sub(/[ \t]+#.*$/, "", v); sub(/[ \t\r]+$/, "", v)
      if (v ~ /^\$\{[a-z0-9_.-]+:.*\}$/) { v = substr(v, index(v, ":") + 1); v = substr(v, 1, length(v) - 1); sub(/^-/, "", v) }
      if (v ~ /^["\047]/ || v ~ /^\$\{.*\}$/ || v ~ /^\$[a-z_][a-z0-9_]*$/) return 0
      spaced = (k ~ /(password|passwd|pwd)$/ && v ~ / / && v !~ /^your /)
      if (spaced) return v ~ /^[ -~]{6,}$/ && v !~ ph
      return v ~ /^[!-~]{6,}$/ && v !~ ph
    }
    { f = $1; t = $0; sub(/^[^\t]*\t[^\t]*\t/, "", t); s = tolower(t) }
    fre != "" && f !~ fre { next }
    xre != "" && f ~ xre { next }
    {
      kind = quoted_kind(s)
      if (github_token(s)) kind = 2
      if (!kind && plain_value(tolower(f), s)) kind = 1
      if (kind && (want == "" || (want == "strong" && kind == 2) || (want == "weak" && kind == 1))) print f "\t" $2 "\t" t
    }
  ' "${5:-$ADDED}")"
  report "$1" SEC-010 "$2" "$hits" hide "$([ -z "${5:-}" ] || echo hist)"
}
secret_scan 실패 "비밀값으로 보이는 문자열" "" "$TEST"
# 시험 코드의 가짜 값은 흔하다 → 확인 (진짜 값이면 지운다)
secret_scan 확인 "시험 코드의 비밀값 형태 (가짜 값인지 확인)" "$TEST" ""
# 넣었다 지운 값 — 이력에 남아 머지하면 함께 들어간다
secret_scan 실패 "커밋 이력에만 남은 토큰 · 키 (값을 바꾸고 새 브랜치로)" "" "$TEST" "$HIST" strong
secret_scan 확인 "커밋 이력에만 남은 비밀값 형태 (진짜 값이면 바꾼다)" "" "$TEST" "$HIST" weak
secret_scan 확인 "커밋 이력에만 남은 시험 코드의 비밀값 형태" "$TEST" "" "$HIST"
if [ -n "$HIST_SKIP" ]; then
  NCHK=$((NCHK + 1)); note_scc SEC-010
  printf '  ? [확인] SEC-010 커밋별 검사 건너뜀 — git 2.36 이상 필요 (지금 %s) · 넣었다 지운 비밀값은 직접 확인 — 1건\n' "$HIST_SKIP"
fi
# SEC-010 키 · 비밀 파일 추가 — 최종 diff 뿐 아니라 커밋마다 추가된 파일 이름도 본다 (넣었다 지운 키 파일 · #619)
#   머지 커밋은 remerge 로 손으로 푼 부분만 · git 2.36 미만은 머지 커밋만 빼고 본다 (파일 이름 검사는 remerge 없이도 됨)
KEYRE='(^|/)(\.env(\.[a-z]+)?|id_rsa[^/]*|[^/]*\.(pem|key|p12|pfx|jks|keystore))$'
KEYF="$(printf '%s\n' "$NEWFILES" | grep -E "$KEYRE" | grep -vE '\.example$' || true)"
if [ -n "$HIST_SKIP" ]; then KEYLOG=(--no-merges); else KEYLOG=(--diff-merges=remerge); fi
KEYH="$(git -c core.quotePath=false log --diff-filter=A --name-only --no-color --no-ext-diff "${KEYLOG[@]}" --format= "$BASE..$REF" \
  | grep -E "$KEYRE" | grep -vE '\.example$' | sort -u || true)"
if [ -n "$KEYH" ] && [ -n "$KEYF" ]; then KEYH="$(printf '%s\n' "$KEYH" | grep -vxFf <(printf '%s\n' "$KEYF") || true)"; fi
if [ -n "$KEYF" ]; then
  n="$(printf '%s\n' "$KEYF" | wc -l | tr -d ' ')"; NFAIL=$((NFAIL + n))
  printf '  ✗ [실패] SEC-010 키 · 비밀 파일 추가 — %s건\n' "$n"; printf '%s\n' "$KEYF" | sed 's/^/      /'
fi
if [ -n "$KEYH" ]; then
  n="$(printf '%s\n' "$KEYH" | wc -l | tr -d ' ')"; NFAIL=$((NFAIL + n))
  printf '  ✗ [실패] SEC-010 커밋 이력에만 남은 키 · 비밀 파일 (값을 바꾸고 새 브랜치로) — %s건\n' "$n"; printf '%s\n' "$KEYH" | sed 's/^/      /'
fi
# SEC-021 로그에 비밀값
scan 실패 SEC-021 "로그에 비밀번호 · 토큰" '\.(java|kt|ts|tsx|js)$' "" \
  '(log|logger)\.(trace|debug|info|warn|error)\(.*(password|passwd|secret|token|authorization)' "" ci hide
# SEC-015 스택 출력
scan 실패 SEC-015 "printStackTrace" '\.java$' "$TEST" 'printStackTrace\('

# ---- 확인 ----
scan 확인 SEC-002 "MyBatis \${} 문자열 치환 (사용자 입력이 닿지 않는지)" '\.xml$' "" '\$\{' '^[ \t]*(<!--|[-*])'
scan 확인 SEC-002 "SQL 문자열 연결" '\.java$' "$TEST" '"[ \t]*(SELECT|INSERT|UPDATE|DELETE|EXEC|MERGE)[ \t][^"]*"[ \t]*\+|\+[ \t]*"[^"]*[ \t](WHERE|AND|OR|SET|VALUES|FROM)[ \t]'
scan 확인 SEC-002 "HTML 직접 삽입 · eval" '\.(ts|tsx|js|jsx)$' "$TEST" 'dangerouslySetInnerHTML|\.innerHTML[ \t]*=|(^|[^.a-zA-Z_])eval\(|new Function\('
scan 확인 SEC-001 "@Valid 없는 @RequestBody" '\.java$' "$TEST" '@RequestBody' '@Valid'
scan 확인 SEC-003 "파일 업로드 처리" '\.java$' "$TEST" 'MultipartFile'
scan 확인 SEC-015 "응답에 예외 메시지" '\.java$' "$TEST" '(ResponseEntity|ApiErrorResponse|\.body\().*(getMessage\(|getLocalizedMessage\(|rootMessage\()'
scan 확인 SEC-017 "운영 코드에 개발 · 로컬 주소" "$MAIN" "$TEST" 'localhost|127\.0\.0\.1|amazonaws\.com|nip\.io|//10\.[0-9]+\.[0-9]+\.[0-9]+' '^[ \t]*(//|\*|#)'
scan 확인 SEC-017 "디버그 출력" "$MAIN" "$TEST" 'System\.(out|err)\.print|console\.(log|debug)\('
scan 확인 SEC-018 "브라우저로 내려가는 config.js 주석" '(^|/)config\.js$' "" '^[ \t]*(//|/\*|\*)'
DEPF="$(printf '%s\n' "$CHANGED" | grep -E '(^|/)(build\.gradle(\.kts)?|settings\.gradle(\.kts)?|package\.json|gradle/libs\.versions\.toml)$' || true)"
# 앞 이슈 끝의 그 파일과 내용이 같으면(이 이슈가 바꾸지 않음) 앞 이슈에서 본 것 (#1284) — 끝이 둘 이상이면 한 끝의 내용과 같고 다른 끝들은 그 파일을 건드리지 않았을 때만(#1291 · 다른 끝의 그 파일이 모든 공통 조상의 것과 같아야 함 · 둘이 모두 건드렸으면 이 이슈 것)
blob_at() { git rev-parse --verify --quiet "$1:$2" 2>/dev/null || echo -; }
if [ -n "$DEPF" ] && [ "$PRIOR_ON" = 1 ]; then
  DEPOWN="" DEPPRI=""
  while IFS= read -r f; do
    [ -n "$f" ] || continue; same=0; cur="$(git rev-parse --verify --quiet "$REF:$f" 2>/dev/null)" || cur=""
    if [ -n "$cur" ]; then
      for p in "${PRIOR[@]}"; do
        [ "$(blob_at "$p" "$f")" = "$cur" ] || continue
        same=1
        for q in "${PRIOR[@]}"; do
          [ "$q" != "$p" ] || continue
          _all="$(git merge-base --all "$p" "$q" 2>/dev/null)" && [ -n "$_all" ] || { same=0; break; }
          for _a in $_all; do [ "$(blob_at "$q" "$f")" = "$(blob_at "$_a" "$f")" ] || { same=0; break; }; done
          [ "$same" = 1 ] || break
        done
        [ "$same" = 0 ] || break
      done
    fi
    if [ "$same" = 1 ]; then DEPPRI="$DEPPRI${DEPPRI:+$'\n'}$f"; else DEPOWN="$DEPOWN${DEPOWN:+$'\n'}$f"; fi
  done <<< "$DEPF"
  if [ -n "$DEPPRI" ]; then
    n="$(printf '%s\n' "$DEPPRI" | wc -l | tr -d ' ')"; NPRIOR=$((NPRIOR + n))
    printf '  · [앞 이슈에서 본 것] SEC-020 라이브러리 설정 변경 — %s건\n' "$n"; printf '%s\n' "$DEPPRI" | sed 's/^/      /'
  fi
  DEPF="$DEPOWN"
fi
if [ -n "$DEPF" ]; then
  n="$(printf '%s\n' "$DEPF" | wc -l | tr -d ' ')"; NCHK=$((NCHK + n)); note_scc SEC-020
  printf '  ? [확인] SEC-020 라이브러리 설정 변경 (추가 · 버전 변경이면 PR 에 적고 QAS 전 스캔) — %s건\n' "$n"
  printf '%s\n' "$DEPF" | sed 's/^/      /'
fi

[ "$NFAIL$NCHK$NPRIOR" = 000 ] && echo "  ✓ 걸린 항목 없음"
SCC_LIST="${SCC_LIST# }"; SCC_LIST="${SCC_LIST// / · }"
DETAIL="실패 ${NFAIL}건 · 확인 ${NCHK}건${SCC_LIST:+: $SCC_LIST}"
[ "$NPRIOR" = 0 ] || DETAIL="$DETAIL · 앞 이슈에서 본 것 ${NPRIOR}건"
echo
if [ "$NFAIL" = 0 ]; then
  echo "보안 검사: 통과 ($DETAIL)"; exit 0
else
  echo "보안 검사: 실패 ($DETAIL)"; exit 1
fi
