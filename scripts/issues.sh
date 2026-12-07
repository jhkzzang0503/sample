#!/usr/bin/env bash
# 이슈 조회 범위 · 담당자 변경 (#204) — AI 작업 지침(docs/ai-work-guide.md) 3.1 · 3.11 · 3.12 를 그대로 실행한다.
#   요청자 = 지금 gh 로그인 계정(GET /user) · 릴리스 담당 = 레포 권한 maintain · admin · 멤버 = 레포 담당 가능자(assignees).
#   AI가 보여 주고 바꾸는 범위를 줄이는 규칙이다 — GitHub 화면에서는 레포 멤버가 여전히 모든 이슈를 본다(접근 통제 아님).
#
#   bash scripts/issues.sh list [mine|created|unassigned|all] [--done] [--period <기간>]
#        (구분 없음) 「이슈 목록」 — [내 담당 이슈] · [내가 만든 이슈] (+ 릴리스 담당은 [담당자 미지정])
#        mine        「내 이슈」 · 「내 담당 이슈」 — 내가 담당인 이슈만
#        created     「내가 만든 이슈」 — 내가 만든 이슈만 (담당자 무관 · 미지정 포함)
#        unassigned  「미지정 이슈」 — 담당자 없는 이슈 전체 (릴리스 담당만)
#        all         「전체 이슈」 — 모든 이슈 (릴리스 담당만)
#        --done      「완료 포함」 — 완료(운영 반영) · 닫힌 이슈도 보여 줌 (기본은 뺌)
#        --period    기간 조회 — this-week · last-week · this-month · last-month · YYYY-MM-DD~YYYY-MM-DD (한국 시간 · 주는 월~일)
#                    그 기간에 생성 · 수정 · 완료된 이슈, 완료 포함
#   bash scripts/issues.sh show <번호>                 「#<번호> 보여줘」 — 조회 범위 안일 때만 본문 · 댓글
#   bash scripts/issues.sh assign <번호> <로그인|none> [--yes]
#        「#<번호> 담당자 <사용자>로 바꿔」 · 「담당자 해제」(none). --yes 없으면 바뀔 내용만 보여 주고 멈춤(사람 확인 → --yes 로 다시)
#        변경하면 이슈 댓글: 담당자 변경: <이전> → <새 담당자> (요청: <요청자>)
#   bash scripts/issues.sh members [<검색어>]          담당자로 고를 수 있는 멤버 (로그인 · 이름 일부로 찾기)
#
# 상태 칸: 완료(운영 반영) — prod 에 그 이슈 커밋(#<번호>)이 들어감 · 닫힘 · qa 반영 · dev 반영 · 작업 중(이슈 브랜치 있음) · 미착수
# 종료 코드: 0 성공(확인 대기 포함) · 1 거부(조회 범위 밖 · 권한 없음 · 멤버 아님 · 후보 여럿) · 2 인자 · git · GitHub 오류
set -uo pipefail
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  printf 'ERROR: %s\n' "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요 — Git Bash 창에서 실행하거나, PowerShell · cmd 는 PATH 맨 앞에 C:\\Program Files\\Git\\bin 추가(README 「Windows 에서 실행」) 또는 scripts\\sh 사용" >&2; exit 2
fi
die()  { printf 'ERROR: %s\n' "$1" >&2; exit "${2:-2}"; }
usage() { sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//'; }

CMD="${1:-}"; [ $# -gt 0 ] && shift
case "$CMD" in -h|--help|"") usage; [ -n "$CMD" ]; exit $? ;; list|show|assign|members) ;; *) die "알 수 없는 명령: $CMD (-h 로 사용법)" ;; esac
SCOPE="" DONE=0 PERIOD="" NUM="" WHO="" YES=0 Q=""
while [ $# -gt 0 ]; do
  case "$1" in
    --done) DONE=1; shift ;;
    --period) [ $# -ge 2 ] || die "--period 뒤에 기간을 적으세요"; PERIOD="$2"; shift 2 ;;
    --yes) YES=1; shift ;;
    -*) die "알 수 없는 옵션: $1" ;;
    *) case "$CMD" in
         list) [ -z "$SCOPE" ] || die "인자가 너무 많습니다: $1"; SCOPE="$1" ;;
         show) [ -z "$NUM" ] || die "인자가 너무 많습니다: $1"; NUM="$1" ;;
         assign) if [ -z "$NUM" ]; then NUM="$1"; elif [ -z "$WHO" ]; then WHO="$1"; else die "인자가 너무 많습니다: $1"; fi ;;
         members) [ -z "$Q" ] || die "인자가 너무 많습니다: $1"; Q="$1" ;;
       esac; shift ;;
  esac
done
case "$CMD" in
  list) case "$SCOPE" in ""|mine|created|unassigned|all) ;; *) die "list 구분은 mine · created · unassigned · all 중 하나: $SCOPE" ;; esac ;;
  show) [[ "$NUM" =~ ^[0-9]+$ ]] || die "이슈 번호를 적으세요: ${NUM:-없음}" ;;
  assign) NUM="${NUM#\#}"; [[ "$NUM" =~ ^[0-9]+$ ]] && [ -n "$WHO" ] || die "assign <번호> <로그인|none> 형식으로 적으세요" ;;
esac
[ "$CMD" = show ] || [ "$CMD" = list ] || [ "$DONE$PERIOD" = 0 ] || die "--done · --period 는 list 에만 씁니다"
[ "$CMD" = assign ] || [ "$YES" = 0 ] || die "--yes 는 assign 에만 씁니다"

git rev-parse --show-toplevel >/dev/null 2>&1 || die "git 레포 안에서 실행하세요"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
. "$HERE/gh-lib.sh" || die "GitHub 준비 실패"
gh_auth_check || exit 2
REPO="$(gh_repo)" || die "origin 주소를 읽지 못했습니다"
TMP="$(mktemp -d)" || die "임시 폴더를 만들 수 없습니다"
trap 'rm -rf "$TMP"' EXIT

# ---- 요청자 · 릴리스 담당 (판별 못 하면 조회 · 변경하지 않음 — 요청서 3.5) ----
ME="$(gh_ api user --jq .login 2>/dev/null)"; ME="${ME//[$'\r\n']/}"
[ -n "$ME" ] || die "요청자를 판별하지 못했습니다(gh api user 실패) — 조회 · 변경하지 않고 멈춤"
PERM="$(gh_perm 2>/dev/null)"; PERM="${PERM//[$'\r\n']/}"
[ -n "$PERM" ] || die "레포 권한을 읽지 못했습니다 — 릴리스 담당 여부를 몰라 멈춤"
OWNER=0; case "$PERM" in maintain|admin) OWNER=1 ;; esac
ROLE="$([ "$OWNER" = 1 ] && echo 릴리스 담당 || echo 개발자)"

# 이슈 한 건 = 한 줄 (탭 구분): 번호 · 상태 · 생성자 · 담당자(,) · 라벨(,) · 마감 · 수정 · 생성 · 닫힘(초) · 수정일(한국) · 제목
#   마감 = 본문 「단계」의 마지막 종료일(9장) · 없으면 마일스톤 마감
ROW='[.number, .state, .user.login, ((.assignees // []) | map(.login) | join(",")), ((.labels // []) | map(.name) | join(",")),
  (([(.body // "") | scan("~ *([0-9]{4}-[0-9]{2}-[0-9]{2})")] | last | .[0]?) // ((.milestone.due_on // "")[0:10])),
  (.updated_at | fromdateiso8601), (.created_at | fromdateiso8601), (if .closed_at then (.closed_at | fromdateiso8601) else "" end),
  (.updated_at | fromdateiso8601 + 32400 | strftime("%Y-%m-%d")), (.title | gsub("[\t\r\n]"; " "))] | map(tostring) | join("\t")'

fetch_issues() {   # 모든 이슈(PR 제외) → $TMP/issues.tsv
  local p=1 out n
  : > "$TMP/issues.tsv"
  while :; do
    out="$(gh_ api "repos/$REPO/issues?state=all&per_page=100&page=$p" --jq ".[] | if .pull_request then \"PR\" else ($ROW) end")" \
      || die "이슈 목록을 읽지 못했습니다 (gh api repos/$REPO/issues)"
    [ -n "$out" ] || break
    printf '%s\n' "$out" | grep -v '^PR$' >> "$TMP/issues.tsv"
    n="$(printf '%s\n' "$out" | wc -l)"; [ "$n" -ge 100 ] || break
    p=$((p+1)); [ "$p" -le 50 ] || break
  done
}
fetch_one() {      # fetch_one <번호> → 한 줄 (PR 이면 실패)
  local r; r="$(gh_ api "repos/$REPO/issues/$1" --jq "if .pull_request then \"PR\" else ($ROW) end" 2>/dev/null)" || die "이슈 #$1 을 읽지 못했습니다" 2
  [ "$r" != PR ] || die "#$1 은 이슈가 아니라 PR 입니다" 2
  printf '%s\n' "$r"
}

# ---- 진행 단계 · 완료 판정 (git) ----
#   prod · qa · dev 에 「#<번호> …」 비머지 커밋이 들어갔는지로 본다 (2장 커밋 규칙 · 이름이 다른 동기화 PR 로 들어가도 잡힘).
#   운영 반영 날짜 = 그 커밋을 처음 prod 에 넣은 prod 첫 부모 머지 커밋의 날짜.
stages() {
  git fetch --quiet --prune origin 2>/dev/null || echo "주의: git fetch 실패 — 마지막으로 받은 브랜치 기준" >&2
  local b h d
  for b in prod qa dev; do
    if git rev-parse --verify --quiet "origin/$b" >/dev/null; then
      git log --no-merges --format=%s "origin/$b" | grep -oE '^#[0-9]+' | tr -d '#' | sort -u > "$TMP/in-$b"
    else : > "$TMP/in-$b"; fi
  done
  : > "$TMP/prod-date"
  if git rev-parse --verify --quiet origin/prod >/dev/null; then
    git log --first-parent --format='%H %ct %P' origin/prod | while read -r h d p1 rest; do
      if [ -n "$rest" ]; then git log --no-merges --format=%s "$p1..$h"; else git log -1 --format=%s "$h"; fi \
        | grep -oE '^#[0-9]+' | tr -d '#' | sort -u | sed "s/\$/ $d/"
    done | awk '{ last[$1] = $2 } END { for (k in last) print k "\t" last[k] }' > "$TMP/prod-date"   # 오래된 머지가 뒤에 나옴 → 마지막 값 = 처음 들어간 날
  fi
  git for-each-ref --format='%(refname:short)' 'refs/remotes/origin/issue/' | sed -nE 's#^origin/issue/([0-9]+)-.*#\1#p' | sort -u > "$TMP/branch"
}

# ---- 기간 (한국 시간) → 시작 · 끝 (유닉스 초, 끝은 포함 안 함) ----
kst() { TZ=Asia/Seoul date "$@"; }
utc_of() { date -d "$1 00:00:00 +0900" +%s; }
period_bounds() {
  local s e dow today
  today="$(kst +%Y-%m-%d)"; dow="$(kst +%u)"
  case "$1" in
    this-week)  s="$(date -d "$today -$((dow-1)) days" +%Y-%m-%d)"; e="$(date -d "$s +7 days" +%Y-%m-%d)" ;;
    last-week)  e="$(date -d "$today -$((dow-1)) days" +%Y-%m-%d)"; s="$(date -d "$e -7 days" +%Y-%m-%d)" ;;
    this-month) s="$(kst +%Y-%m-01)"; e="$(date -d "$s +1 month" +%Y-%m-%d)" ;;
    last-month) e="$(kst +%Y-%m-01)"; s="$(date -d "$e -1 month" +%Y-%m-%d)" ;;
    *~*) s="${1%%~*}"; e="${1#*~}"
         [[ "$s" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ && "$e" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || die "기간 형식: YYYY-MM-DD~YYYY-MM-DD ($1)"
         date -d "$s" >/dev/null 2>&1 && date -d "$e" >/dev/null 2>&1 || die "없는 날짜: $1"
         [[ ! "$e" < "$s" ]] || die "끝 날짜가 시작보다 앞입니다: $1"
         e="$(date -d "$e +1 day" +%Y-%m-%d)" ;;
    *) die "기간은 this-week · last-week · this-month · last-month · YYYY-MM-DD~YYYY-MM-DD: $1" ;;
  esac
  P_LABEL="$s ~ $(date -d "$e -1 day" +%Y-%m-%d)"
  P_FROM="$(utc_of "$s")"; P_TO="$(utc_of "$e")"
}

# ---- 이슈 줄 → 표시 줄 (awk) ----
#   입력: issues.tsv · 출력: 구역<TAB>정렬키<TAB>표시 줄
#   SCOPE: (빈칸) · mine · created · unassigned · all
render() {
  awk -F'\t' -v me="$ME" -v owner="$OWNER" -v scope="$SCOPE" -v done_="$DONE" -v pfrom="${P_FROM:-}" -v pto="${P_TO:-}" \
      -v fprod="$TMP/in-prod" -v fqa="$TMP/in-qa" -v fdev="$TMP/in-dev" -v fdate="$TMP/prod-date" -v fbr="$TMP/branch" '
    BEGIN {
      while ((getline l < fprod) > 0) prod[l] = 1
      while ((getline l < fqa) > 0) qa[l] = 1
      while ((getline l < fdev) > 0) dev[l] = 1
      while ((getline l < fbr) > 0) br[l] = 1
      while ((getline l < fdate) > 0) { split(l, a, "\t"); pd[a[1]] = a[2] }
    }
    function inp(t) { return (t != "" && t + 0 >= pfrom + 0 && t + 0 < pto + 0) }
    {
      n = $1; st = $2; au = $3; as = $4; lb = $5; due = $6; up = $7; cr = $8; cl = $9; ud = $10; ti = $11
      split(as, asa, ","); a1 = asa[1]; extra = (as ~ /,/) ? " 외" : ""
      mine = 0; for (i in asa) if (asa[i] == me) mine = 1
      made = (au == me)
      if (st == "closed") { s = "닫힘"; fin = 1 }
      else if (n in prod) { s = "완료(운영 반영)"; fin = 1 }
      else { fin = 0; s = (n in qa) ? "qa 반영" : (n in dev) ? "dev 반영" : (n in br) ? "작업 중" : "미착수" }
      if (pfrom != "") { if (!(inp(up) || inp(cr) || inp(cl) || inp(pd[n]))) next }
      else if (fin && !done_) next
      # 구역 정하기
      sec = ""
      if (scope == "mine")            { if (mine) sec = "1" }
      else if (scope == "created")    { if (made) sec = "2" }
      else if (scope == "unassigned") { if (as == "") sec = "3" }
      else if (scope == "all")        { sec = "4" }
      else { if (mine) sec = "1"; else if (made) sec = "2"; else if (owner && as == "") sec = "3" }
      if (sec == "") next
      tag = (mine && made && scope != "created") ? " (내가 만듦)" : ""
      line = sprintf("#%s %s%s · %s · 담당 %s · 생성 %s · 라벨 %s · 마감 %s · 수정 %s", n, ti, tag, s, (a1 == "" ? "미지정" : a1 extra), au, (lb == "" ? "-" : lb), (due == "" ? "-" : due), ud)
      printf "%s\t%d\t%08d\t%s\n", sec, fin, n, line
    }' "$TMP/issues.tsv"
}

in_scope() {       # in_scope <이슈 줄> — 요청자가 볼 수 있는 이슈인가 (릴리스 담당은 모두)
  local au as
  au="$(printf '%s' "$1" | cut -f3)"; as="$(printf '%s' "$1" | cut -f4)"
  [ "$OWNER" = 1 ] || [ "$au" = "$ME" ] || [[ ",$as," == *",$ME,"* ]]
}

# ---- 멤버(담당 가능자) 찾기 ----
#   resolve <입력> → 로그인 한 개를 출력하고 0 · 아니면 후보 · 사유를 stderr 에 내고 1
members_list() {
  local p=1 out n
  : > "$TMP/members"
  while :; do
    out="$(gh_ api "repos/$REPO/assignees?per_page=100&page=$p" --jq '.[].login')" || die "멤버 목록을 읽지 못했습니다 (gh api repos/$REPO/assignees)"
    [ -n "$out" ] || break
    printf '%s\n' "$out" >> "$TMP/members"
    n="$(printf '%s\n' "$out" | wc -l)"; [ "$n" -ge 100 ] || break; p=$((p+1))
  done
  local l nm
  while read -r l; do
    [ -n "$l" ] || continue
    nm="$(gh_ api "users/$l" --jq '.name // ""' 2>/dev/null)" || nm=""
    printf '%s\t%s\n' "$l" "${nm//[$'\r\n\t']/}"
  done < "$TMP/members" > "$TMP/members.tsv"
}
resolve() {
  local q="${1#@}" hits cnt
  if gh_ api "repos/$REPO/assignees/$q" >/dev/null 2>&1; then printf '%s' "$q"; return 0; fi
  members_list
  hits="$(awk -F'\t' -v q="$q" 'BEGIN { q = tolower(q) } index(tolower($1), q) || index(tolower($2), q)' "$TMP/members.tsv")"
  cnt="$(printf '%s' "$hits" | grep -c . || true)"
  if [ "$cnt" = 1 ]; then printf '%s' "${hits%%$'\t'*}"; return 0; fi
  if [ "$cnt" = 0 ]; then
    echo "「$q」 은(는) 이 레포 멤버(담당 가능자)가 아닙니다 — 멤버 중에서 고르세요:" >&2
    awk -F'\t' '{ printf "  - %s%s\n", $1, ($2 == "" ? "" : " (" $2 ")") }' "$TMP/members.tsv" >&2
  else
    echo "「$q」 와(과) 맞는 멤버가 여럿입니다 — 하나를 고르세요:" >&2
    printf '%s\n' "$hits" | awk -F'\t' '{ printf "  - %s%s\n", $1, ($2 == "" ? "" : " (" $2 ")") }' >&2
  fi
  return 1
}

# =========================================================== 명령
case "$CMD" in
members)
  members_list
  echo "[담당 가능 멤버] (레포 $REPO)"
  awk -F'\t' -v q="$Q" 'BEGIN { q = tolower(q) } q == "" || index(tolower($1), q) || index(tolower($2), q) { printf "  - %s%s\n", $1, ($2 == "" ? "" : " (" $2 ")"); c++ } END { if (!c) print "  (없음)" }' "$TMP/members.tsv"
  ;;

list)
  if [ "$SCOPE" = unassigned ] || [ "$SCOPE" = all ]; then
    [ "$OWNER" = 1 ] || die "릴리스 담당만 조회할 수 있음 — 「$([ "$SCOPE" = all ] && echo 전체 || echo 미지정) 이슈」 (지금 계정 $ME · $PERM)" 1
  fi
  [ -z "$PERIOD" ] || period_bounds "$PERIOD"
  fetch_issues; stages
  render | sort -t$'\t' -k1,1 -k2,2n -k3,3 > "$TMP/out"
  head="요청자 $ME($ROLE)"
  [ -n "$PERIOD" ] && head="$head · 기간 $P_LABEL (한국 시간 · 완료 포함)" || { [ "$DONE" = 1 ] && head="$head · 완료 포함" || head="$head · 완료 · 닫힘 제외"; }
  echo "$head"
  sect() {   # sect <구역 번호> <제목> [항상 표시 0/1]
    local c; c="$(awk -F'\t' -v s="$1" '$1 == s' "$TMP/out" | grep -c . || true)"
    echo; echo "[$2] ${c}건"
    awk -F'\t' -v s="$1" '$1 == s { print $4 }' "$TMP/out"
  }
  case "$SCOPE" in
    mine) sect 1 "내 담당 이슈" ;;
    created) sect 2 "내가 만든 이슈" ;;
    unassigned) sect 3 "담당자 미지정" ;;
    all) sect 4 "전체 이슈" ;;
    *) sect 1 "내 담당 이슈"; sect 2 "내가 만든 이슈"; if [ "$OWNER" = 1 ]; then sect 3 "담당자 미지정"; fi ;;
  esac
  ;;

show)
  row="$(fetch_one "$NUM")" || exit 2
  in_scope "$row" || die "조회 범위 밖 — #$NUM 은 요청자($ME)가 담당 · 생성한 이슈가 아닙니다" 1
  gh_ api "repos/$REPO/issues/$NUM" --jq '"#\(.number) \(.title)\n상태 \(.state) · 담당 \((.assignees // []) | map(.login) | join(",") | if . == "" then "미지정" else . end) · 생성 \(.user.login) · 라벨 \((.labels // []) | map(.name) | join(",")) · 마일스톤 \(.milestone.title // "-")\n\(.html_url)\n\n\(.body // "")"' || die "이슈 #$NUM 을 읽지 못했습니다"
  gh_ api "repos/$REPO/issues/$NUM/comments?per_page=100" --jq '.[] | "\n--- 댓글 · \(.user.login) · \(.created_at[0:10])\n\(.body)"' || echo "주의: 댓글을 읽지 못했습니다" >&2
  ;;

assign)
  row="$(fetch_one "$NUM")" || exit 2
  au="$(printf '%s' "$row" | cut -f3)"; old="$(printf '%s' "$row" | cut -f4)"; st="$(printf '%s' "$row" | cut -f2)"
  if ! { [ "$OWNER" = 1 ] || [ "$au" = "$ME" ] || [[ ",$old," == *",$ME,"* ]]; }; then
    die "담당자 · 생성자 · 릴리스 담당만 변경할 수 있음 — #$NUM 의 담당 ${old:-미지정} · 생성 $au · 요청자 $ME($ROLE)" 1
  fi
  case "$WHO" in none|미지정|해제) new="" ;; *) new="$(resolve "$WHO")" || exit 1 ;; esac
  oldv="${old:-미지정}"; newv="${new:-미지정}"
  [ "$old" != "$new" ] || { echo "변경 없음 — #$NUM 담당자는 이미 $oldv"; exit 0; }
  [ "$st" = open ] || echo "주의: #$NUM 은 닫힌 이슈입니다" >&2
  if [ "$YES" = 0 ]; then
    echo "[확인 필요] #$NUM 담당자 변경: $oldv → $newv (요청: $ME)"
    echo "사람이 확인하면: bash scripts/issues.sh assign $NUM ${new:-none} --yes"
    exit 0
  fi
  if [ -n "$new" ]; then body="{\"assignees\":[\"$new\"]}"; else body='{"assignees":[]}'; fi
  printf '%s' "$body" | gh_ api -X PATCH "repos/$REPO/issues/$NUM" --input - >/dev/null || die "담당자를 바꾸지 못했습니다 (#$NUM)"
  msg="담당자 변경: $oldv → $newv (요청: $ME)"
  gh_ api "repos/$REPO/issues/$NUM/comments" -f "body=$msg" >/dev/null || echo "주의: 이슈 댓글 실패 — 직접 남길 것: $msg" >&2
  echo "#$NUM $msg"
  ;;
esac
