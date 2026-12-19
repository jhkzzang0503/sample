#!/usr/bin/env bash
# 에픽 도구 (#724) — 에픽(큰 기능 하나를 설명하는 이슈)을 읽고 · 모으고(이 파일) · 만들고 · 묶고 · 줄을 더한다. 지침 3.1-6.
#   정본은 글이다 — 하위 이슈 본문의 「에픽: #n」 줄과 에픽 본문의 표. 서비스의 하위 이슈 연결 · 보드는 보이기 전용.
#
#   bash scripts/epic.sh list                       열린 에픽과 에픽마다 「남은 일」 줄 수 · 종류 (읽기만)
#   bash scripts/epic.sh show <에픽>                「남은 일」(순번) · 「정해야 할 것」 · 하위 이슈 (읽기만)
#   bash scripts/epic.sh gather <이슈…>             묶을 이슈의 요점을 한 장으로 (읽기만): 제목 · 목적 첫 문단 · 하지 않는 것 ·
#   bash scripts/epic.sh gather --epic <에픽>         결정 · 범위 변경 사유 · 사람이 쓴 댓글 첫 줄 · 운영에 들어간 날 · 본문 · 댓글에 나온 다른 이슈.
#                                                   --epic 은 그 에픽의 하위를 닫힌 것까지. 결정 · 사유는 날짜순 한 표.
#   bash scripts/epic.sh new --title "제목" --body-file <파일> [--yes]
#                                                   틀(.github/ISSUE_TEMPLATE/epic.md)의 절 제목 · 차례가 맞으면 에픽을 만든다(라벨 에픽 · 마일스톤 없음 · 브랜치 없음)
#   bash scripts/epic.sh link <에픽> <이슈…> [--row <순번>] [--yes]
#                                                   이미 있는 이슈를 묶는다 — 하위 본문 맨 위 「에픽: #n」 · 에픽 표의 줄 · 서비스의 하위 이슈 연결.
#                                                   닫힌 이슈는 「끝난 일」에 바로(「운영 반영」 칸 = 닫힌 날 · 다시 열지 않음). --row 는 이슈 하나일 때 「남은 일」의 그 순번 줄에 붙임
#   bash scripts/epic.sh add <에픽> --row "할 일 | 왜" --by human [--candidate] [--yes]
#                                                   「남은 일」 끝에 한 줄 + 「경과」 한 줄(--candidate 면 「후보」에). 사람이 말했을 때만 — --by human 이 없으면 멈춘다
# 쓰는 명령(new · link · add)은 --yes 가 없으면 미리보기만 하고 종료 4 로 끝난다.
#
# 종료 코드: 0 성공 · 1 사용법 · 입력 오류 · 2 GitHub 조회 · 변경 실패 · 4 확인 필요(미리보기만)
set -uo pipefail
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  printf 'ERROR: %s\n' "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요 (README 「Windows 에서 실행」)" >&2; exit 2
fi
die()  { printf 'ERROR: %s\n' "$1" >&2; exit "${2:-1}"; }
conn() { printf 'ERROR: %s\n' "$1" >&2; exit 2; }
usage() { sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; }

CMD="${1:-}"; [ $# -gt 0 ] && shift
case "$CMD" in -h|--help|"") usage; [ -n "$CMD" ]; exit $? ;; list|show|gather|new|link|add) ;; *) die "알 수 없는 명령: $CMD (-h 로 사용법)" ;; esac
ARGS=() BYEPIC="" TITLE="" BODYF="" ROW="" BY="" CAND=0 YES=0
while [ $# -gt 0 ]; do
  case "$1" in
    --epic) [ $# -ge 2 ] || die "--epic 뒤에 에픽 번호를 적으세요"; BYEPIC="${2#\#}"; shift 2 ;;
    --title) [ $# -ge 2 ] || die "--title 뒤에 제목을 적으세요"; TITLE="$2"; shift 2 ;;
    --body-file) [ $# -ge 2 ] || die "--body-file 뒤에 파일을 적으세요"; BODYF="$2"; shift 2 ;;
    --row) [ $# -ge 2 ] || die "--row 뒤에 값을 적으세요"; ROW="$2"; shift 2 ;;
    --by) [ $# -ge 2 ] || die "--by 뒤에 human 을 적으세요"; BY="$2"; shift 2 ;;
    --candidate) CAND=1; shift ;;
    --yes) YES=1; shift ;;
    -*) die "알 수 없는 옵션: $1" ;;
    *) ARGS+=("${1#\#}"); shift ;;
  esac
done
for a in "${ARGS[@]:-}" ${BYEPIC:+"$BYEPIC"}; do [ -z "$a" ] || [[ "$a" =~ ^[0-9]+$ ]] || die "이슈 번호는 숫자: $a"; done
[ -z "$BYEPIC" ] || [ "$CMD" = gather ] || die "--epic 은 gather 에만 씁니다"
[ -z "$TITLE$BODYF" ] || [ "$CMD" = new ] || die "--title · --body-file 은 new 에만 씁니다"
[ -z "$ROW" ] || [ "$CMD" = link ] || [ "$CMD" = add ] || die "--row 는 link · add 에만 씁니다"
[ -z "$BY$([ "$CAND" = 1 ] && echo c)" ] || [ "$CMD" = add ] || die "--by · --candidate 는 add 에만 씁니다"
[ "$YES" = 0 ] || case "$CMD" in new|link|add) ;; *) die "--yes 는 new · link · add 에만 씁니다" ;; esac
case "$CMD" in
  list) [ "${#ARGS[@]}" = 0 ] || die "list 는 인자가 없습니다" ;;
  show) [ "${#ARGS[@]}" = 1 ] || die "show <에픽> 형식으로 적으세요" ;;
  gather) { [ "${#ARGS[@]}" -ge 1 ] || [ -n "$BYEPIC" ]; } && { [ "${#ARGS[@]}" = 0 ] || [ -z "$BYEPIC" ]; } || die "gather <이슈…> 또는 gather --epic <에픽> 형식으로 적으세요" ;;
  new) [ "${#ARGS[@]}" = 0 ] && [ -n "$TITLE" ] && [ -n "$BODYF" ] || die "new --title \"제목\" --body-file <파일> 형식으로 적으세요"
       [ -s "$BODYF" ] || die "본문 파일이 없거나 비어 있습니다: $BODYF" ;;
  link) [ "${#ARGS[@]}" -ge 2 ] || die "link <에픽> <이슈…> [--row <순번>] 형식으로 적으세요"
        [ -z "$ROW" ] || { [[ "$ROW" =~ ^[0-9]+$ ]] && [ "$ROW" -ge 1 ] && [ "${#ARGS[@]}" = 2 ]; } || die "--row 는 1 이상의 순번이고 이슈가 하나일 때만 씁니다" ;;
  add) [ "${#ARGS[@]}" = 1 ] && [ -n "$ROW" ] || die "add <에픽> --row \"할 일 | 왜\" --by human 형식으로 적으세요"
       [ "$BY" = human ] || die "add 는 사람이 말했을 때만 합니다 — --by human 이 없으면 멈춥니다(AI 가 필요하다고 본 줄은 --candidate 로 「후보」에 적거나 제안만 한다)"
       case "$ROW" in *"|"*) ;; *) die "--row 는 \"할 일 | 왜\" 처럼 | 로 두 칸을 나눠 적으세요" ;; esac ;;
esac

git rev-parse --show-toplevel >/dev/null 2>&1 || die "git 레포 안에서 실행하세요"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
. "$HERE/gh-lib.sh" || conn "GitHub 준비 실패"
gh_auth_check || exit 2
REPO="$(gh_repo)" || conn "origin 주소를 읽지 못했습니다"
TMP="$(mktemp -d)" || conn "임시 폴더를 만들 수 없습니다"
trap 'rm -rf "$TMP"' EXIT

# ---- 읽기 도우미 ----
# 모든 이슈 한 번에 (PR 제외) — 번호 \t 상태 \t 닫힌 날 \t 에픽 번호(본문 「에픽: #n」) \t 라벨 \t 제목
all_issues() {
  [ -s "$TMP/all.tsv" ] && return 0
  gh_ api "repos/$REPO/issues?state=all&per_page=100" --paginate --jq '.[] | select(.pull_request|not) | [.number,.state,((.closed_at//"-")|.[0:10]),(try (((.body // "")|[match("(^|\\n)에픽:[ \\t]*#([0-9]+)").captures[1].string][0]) // "-") catch "-"),((.labels|map(.name)|join(","))|if .=="" then "-" else . end),.title]|@tsv' > "$TMP/all.tsv.part" 2>"$TMP/err" \
    || { cat "$TMP/err" >&2; return 1; }
  tr -d '\r' < "$TMP/all.tsv.part" > "$TMP/all.tsv"
}
# 이슈 본문 → $TMP/body.<n>
read_body() { [ -f "$TMP/body.$1" ] && return 0; local t; t="$(gh_ api "repos/$REPO/issues/$1" --jq '.body // ""' 2>/dev/null)" || return 1; printf '%s\n' "$t" | tr -d '\r' > "$TMP/body.$1"; }
# 에픽 본문 읽기 · 에픽 라벨 확인
read_epic() {
  all_issues || conn "이슈 목록을 읽지 못했습니다"
  local row; row="$(awk -F'\t' -v n="$1" '$1==n' "$TMP/all.tsv")"
  [ -n "$row" ] || die "#$1 이슈가 없습니다"
  case ",$(printf '%s' "$row" | cut -f5)," in *,에픽,*) ;; *) die "#$1 은 에픽(라벨 「에픽」)이 아닙니다" ;; esac
  read_body "$1" || conn "#$1 본문을 읽지 못했습니다"
}
# sec <본문파일> <절 이름 앞부분> — 그 「## 」 절의 줄들(제목 줄 제외)
sec() { awk -v h="## $2" '/^## / { on = (index($0, h) == 1); next } on' "$1"; }
# 남은 일 표의 줄들 (머리 · 구분선 제외)
remain_rows() { sec "$1" "남은 일" | awk '/^\|/ { n++; if (n > 2) print }'; }
# 정해야 할 것 목록 — 「남은 일」 안의 「정해야 할 것 · 정하지 않은 것」 표시 줄 아래 「- 」 줄
undecided() { sec "$1" "남은 일" | awk '/정해야 할 것|정하지 않은 것/ { on = 1; next } on && /^[[:space:]]*[-*] / { print }'; }
cdt() { [ "$1" = - ] || printf " %s" "$1"; }
kind_of() { sed -n 's/^종류:[[:space:]]*//p' "$1" | head -1; }
# 표 칸 — cell <줄> <번호(1부터)>
cell() { printf '%s' "$1" | awk -F'|' -v c="$(($2 + 1))" '{ x = $c; gsub(/^[ \t]+|[ \t]+$/, "", x); print x }'; }

children_of() { awk -F'\t' -v e="$1" '$4==e' "$TMP/all.tsv"; }   # 번호 \t 상태 \t 닫힌 날 \t 에픽 \t 라벨 \t 제목

do_list() {
  all_issues || conn "이슈 목록을 읽지 못했습니다"
  local n st cd ep lb ti body cnt any=0
  while IFS=$'\t' read -r n st cd ep lb ti; do
    [ "$st" = open ] || continue
    case ",$lb," in *,에픽,*) ;; *) continue ;; esac
    any=1
    read_body "$n" || { printf '#%s %s — 본문을 읽지 못함\n' "$n" "$ti"; continue; }
    cnt="$(remain_rows "$TMP/body.$n" | grep -c .)"
    printf '#%s [%s] 남은 일 %s줄 · 하위 %s건 — %s\n' "$n" "$(kind_of "$TMP/body.$n")" "$cnt" "$(children_of "$n" | grep -c .)" "$ti"
  done < "$TMP/all.tsv"
  [ "$any" = 1 ] || echo "열린 에픽이 없습니다"
}

do_show() {
  local e="${ARGS[0]}"; read_epic "$e"
  local b="$TMP/body.$e" title; title="$(awk -F'\t' -v n="$e" '$1==n {print $6}' "$TMP/all.tsv")"
  printf '# 에픽 #%s — %s\n종류: %s\n\n[남은 일]\n' "$e" "$title" "$(kind_of "$b")"
  local i=0 line rows; rows="$(remain_rows "$b")"
  if [ -z "$rows" ]; then echo "  (없음)"; else
    while IFS= read -r line; do i=$((i+1)); printf '  %s. %s | %s | 지금: %s | 이슈: %s\n' "$i" "$(cell "$line" 1)" "$(cell "$line" 2)" "$(cell "$line" 3)" "$(cell "$line" 4)"; done <<< "$rows"
  fi
  local u; u="$(undecided "$b")"
  if [ -n "$u" ]; then printf '\n[정해야 할 것]\n%s\n' "$u"; fi
  printf '\n[하위 이슈 — 하위 본문의 「에픽: #%s」 줄]\n' "$e"
  local ch; ch="$(children_of "$e")"
  if [ -z "$ch" ]; then echo "  (없음)"; else
    while IFS=$'\t' read -r n st cd ep lb ti; do printf '  #%s %s%s — %s\n' "$n" "$([ "$st" = open ] && echo 열림 || echo 닫힘)" "$(cdt "$cd")" "$ti"; done <<< "$ch"
  fi
}

# ---- gather ----
# 스크립트가 남기는 진행 댓글 머리말 (start · pr · review · issues · release) — 요점에서 뺀다
progress_comment() {
  case "$1" in
    "작업 시작 — "*|"PR #"*|"검수 릴리스 "*|"prod 반영 완료"*|"운영 반영 완료"*|"마일스톤 변경:"*|"담당자 변경:"*) return 0 ;;
  esac
  printf '%s' "$1" | head -1 | grep -qE '^#[0-9]+ → (dev|qa|prod) (머지|취소)' && return 0
  printf '%s' "$1" | head -1 | grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2} 완료 조건 체크' && return 0
  return 1
}
# 목적 첫 문단 (한 줄로)
first_para() { { sec "$1" "목적"; sec "$1" "개요"; } | awk 'NF { p = p (p ? " " : "") $0; next } p { exit } END { print p }' | cut -c1-300; }
# 절의 앞 몇 줄
sec_head() { sec "$1" "$2" | awk -v m="$3" 'NF { print; if (++n >= m) exit }' | cut -c1-200; }

gather_one() {   # gather_one <번호> → $TMP/g.<번호>.head · $TMP/rows (결정 · 사유 줄 추가) · $TMP/refs (나온 번호)
  local n="$1" row st cd ti
  row="$(awk -F'\t' -v n="$n" '$1==n' "$TMP/all.tsv")"
  if [ -z "$row" ] || ! read_body "$n" || ! gh_ api "repos/$REPO/issues/$n/comments?per_page=100" --paginate --jq '.[] | [.created_at[0:10], (.body|@base64)] | @tsv' > "$TMP/c.$n" 2>/dev/null; then
    echo "$n" >> "$TMP/unread"; return 0
  fi
  st="$(printf '%s' "$row" | cut -f2)"; cd="$(printf '%s' "$row" | cut -f3)"; ti="$(printf '%s' "$row" | cut -f6)"
  local b="$TMP/body.$n" prod="" human=""
  local d enc txt first raw why
  {
    printf '## #%s %s — %s%s\n' "$n" "$ti" "$([ "$st" = open ] && echo 열림 || echo 닫힘)" "$(cdt "$cd")"
    printf -- '- 목적: %s\n' "$(first_para "$b")"
    local nots; nots="$(sec_head "$b" "하지 않는 것" 4)"
    [ -z "$nots" ] || printf '%s\n' "- 하지 않는 것:" "$(printf '%s\n' "$nots" | sed 's/^/    /')"
  } > "$TMP/g.$n"
  while IFS=$'\t' read -r d enc; do
    [ -n "$d" ] || continue
    txt="$(printf '%s' "$enc" | base64 -d 2>/dev/null | tr -d '\r')"; raw="$(printf '%s\n' "$txt" | awk 'NF { print; exit }')"; first="$(printf '%s\n' "$txt" | awk 'NF { print; exit }' | sed 's/^[#> ]*//' | cut -c1-200)"
    printf '%s\n' "$txt" | grep -oE '#[0-9]+' >> "$TMP/refs.raw" 2>/dev/null || true
    if printf '%s' "$raw" | grep -qE '^#[0-9]+ → prod 머지|^prod 반영 완료|^운영 반영 완료'; then [ -n "$prod" ] || prod="$d"; fi
    if progress_comment "$txt"; then continue; fi
    case "$first" in
      "원래 세션 결정 ("*) printf '%s\t#%s\t결정\t%s\n' "$d" "$n" "$(printf '%s\n' "$txt" | tr '\n' ' ' | sed 's/^원래 세션 결정 ([^)]*): *//' | cut -c1-200)" >> "$TMP/rows" ;;
      [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]" 범위 변경") why="$(printf '%s\n' "$txt" | sed -n 's/^- 사유: *//p' | head -1 | cut -c1-200)"
        [ -n "$why" ] || why="(사유 줄 없음 · $(printf '%s\n' "$txt" | sed -n 's/^- 바뀐 절: *//p' | head -1 | cut -c1-80))"
        printf '%s\t#%s\t범위 변경\t%s\n' "$d" "$n" "$why" >> "$TMP/rows" ;;
      *) human="$human"$'\n'"$(printf '    - %s %s' "$d" "$first")" ;;
    esac
  done < "$TMP/c.$n"
  { printf '%s\n' "- 운영에 들어간 날: ${prod:-(댓글에서 못 찾음)}"
    if [ -n "$human" ]; then echo "- 사람이 쓴 댓글 첫 줄:"; printf '%s\n' "$human" | sed '/^$/d'; fi; } >> "$TMP/g.$n"
  printf '%s\n' "$(printf '%s' "$b" | grep -oE '#[0-9]+')" >> "$TMP/refs.raw" 2>/dev/null || true
}

do_gather() {
  all_issues || conn "이슈 목록을 읽지 못했습니다"
  local list=() n
  if [ -n "$BYEPIC" ]; then
    read_epic "$BYEPIC"
    while IFS=$'\t' read -r n _; do [ -n "$n" ] && list+=("$n"); done < <(children_of "$BYEPIC" | sort -n)
    [ "${#list[@]}" -gt 0 ] || { echo "에픽 #$BYEPIC 의 하위 이슈가 없습니다"; return 0; }
  else list=("${ARGS[@]}"); fi
  : > "$TMP/rows"; : > "$TMP/refs.raw"; : > "$TMP/unread"
  for n in "${list[@]}"; do gather_one "$n"; done
  for n in "${list[@]}"; do [ -s "$TMP/g.$n" ] && { cat "$TMP/g.$n"; echo; }; done
  if [ -s "$TMP/rows" ]; then
    echo "## 결정 · 사유 (날짜순)"; echo "| 날짜 | 이슈 | 종류 | 내용 |"; echo "|---|---|---|---|"
    sort -s -t$'\t' -k1,1 "$TMP/rows" | awk -F'\t' '{ printf "| %s | %s | %s | %s |\n", $1, $2, $3, $4 }'; echo
  fi
  # 본문 · 댓글에 나온 다른 이슈 — 묶는 이슈 · 자기 에픽은 뺀다
  local r st ti mine=" ${list[*]} ${BYEPIC} " seen=""
  while read -r r; do
    r="${r#\#}"; [ -n "$r" ] || continue; case "$mine$seen" in *" $r "*) continue ;; esac; seen="$seen $r "
    st="$(awk -F'\t' -v n="$r" '$1==n {print $2}' "$TMP/all.tsv")"; ti="$(awk -F'\t' -v n="$r" '$1==n {print $6}' "$TMP/all.tsv")"
    [ -n "$st" ] || continue   # 이슈가 아니면(PR 번호 등) 뺀다
    printf '%s\n' "- #$r — $([ "$st" = open ] && echo 열림 || echo 닫힘) · $ti"
  done < <(sort -u "$TMP/refs.raw" | tr -d ' ' | sort -t'#' -k2,2n) > "$TMP/refs.out"
  if [ -s "$TMP/refs.out" ]; then echo "## 본문 · 댓글에 나온 다른 이슈"; cat "$TMP/refs.out"; echo; fi
  if [ -s "$TMP/unread" ]; then echo "읽지 못함: $(sed 's/^/#/' "$TMP/unread" | tr '\n' ' ')"; fi
}

# ---- 쓰기: 본문 편집 (awk) ----
# epic_edit <동작> <절 앞부분> <입력파일> <출력파일> [값…] — 본문을 읽어 고친 본문을 출력파일에. 종료 코드: 0 고침 · 3 그 절에 표(또는 목록 자리)가 없어 지나감 · 4 절이 없음 · 5 순번이 없음
#   row_add   <절> 표의 끝에 줄 하나(값1 = 줄 전체)        make_table <절> 표가 없는 절에 머리 · 구분선 · 줄(값1 머리 · 값2 줄) — 「없음」 안내 줄은 지움
#   row_cell  <절> n 번째 줄의 c 번째 칸(값1 n · 값2 c · 값3 내용 — 비었으면 바꾸고 아니면 쉼표로 덧붙임)
#   bullet_add <절> 목록 끝에 줄 하나(절이 표면 지나감 · 값1 = 줄 전체)
epic_edit() {
  awk -v op="$1" -v sec="$2" -v v1="${5:-}" -v v2="${6:-}" -v v3="${7:-}" '
    function trim(x) { gsub(/^[ \t]+|[ \t]+$/, "", x); return x }
    { L[NR] = $0 }
    END {
      n = NR; s = 0
      for (i = 1; i <= n; i++) if (L[i] ~ /^## / && index(L[i], "## " sec) == 1) { s = i; break }
      if (!s) exit 4
      e = n + 1; for (i = s + 1; i <= n; i++) if (L[i] ~ /^## /) { e = i; break }
      ts = 0; te = 0
      for (i = s + 1; i < e; i++) if (L[i] ~ /^\|/) { ts = i; break }
      if (ts) { te = ts; while (te + 1 < e && L[te + 1] ~ /^\|/) te++ }
      ins = 0; rm_from = 0
      if (op == "row_add") { if (!ts) exit 3; ins = te; txt = v1 }
      else if (op == "make_table") { if (ts) exit 3; for (i = s + 1; i < e; i++) if (L[i] ~ /^(아직 없다|지금 없음|없음)[.]?$/) L[i] = "\001" }
      else if (op == "row_cell") {
        if (!ts) exit 3; r = ts + 1 + v1; if (r > te) exit 5
        m = split(L[r], f, "|"); c = v2 + 1; if (c >= m) exit 5
        cur = trim(f[c]); if (cur == "" || cur == "—" || cur == "-") nv = v3; else if (index(cur, v3) == 0) nv = cur ", " v3; else nv = cur
        f[c] = " " nv " "; out = ""; for (k = 2; k < m; k++) out = out "|" f[k]; L[r] = out "|"; ins = 0
      }
      else if (op == "bullet_add") {
        if (ts) exit 3
        last = 0; for (i = s + 1; i < e; i++) if (L[i] ~ /[^ \t]/ && L[i] !~ /^(아직 없다|지금 없음|없음)[.]?$/) last = i
        # 안내용 「없음」 줄은 지운다
        for (i = s + 1; i < e; i++) if (L[i] ~ /^(아직 없다|지금 없음|없음)[.]?$/) L[i] = "\001"
        ins = last ? last : s; first = last ? 0 : 1; txt = v1
      }
      for (i = 1; i <= n; i++) {
        if (L[i] == "\001") continue
        print L[i]
        if (op == "make_table" && i == s) {   # 제목 줄 바로 뒤
          print ""; print v1; k = split(v1, h, "|"); sep = "|"; for (q = 2; q < k; q++) sep = sep "---|"; print sep; print v2
          # 표 뒤에 이어질 본문 앞에 빈 줄 하나
          print ""
        }
        if (i == ins && (op == "row_add" || op == "bullet_add")) { if (op == "bullet_add" && first) print ""; print txt }
      }
    }' "$3" > "$4"
}
# 표의 머리 줄 (절의 첫 표)
table_header() { sec "$1" "$2" | awk '/^\|/ { print; exit }'; }
ncols() { printf '%s' "$1" | awk -F'|' '{ print NF - 2 }'; }
today() { TZ=Asia/Seoul date +%F; }
edit_issue() { gh_ issue edit "$1" --body-file "$2" >/dev/null || return 1; }

# 에픽 번호 확인 — 열린 에픽이어야 한다 (read_epic 이 에픽 라벨 · 본문을 읽음)
need_open_epic() {
  read_epic "$1"
  [ "$(awk -F'\t' -v n="$1" '$1==n {print $2}' "$TMP/all.tsv")" = open ] || die "#$1 은 닫힌 에픽입니다"
}
show_diff() { diff -u "$1" "$2" | sed '1,2d' | grep -E '^[+-]' | cut -c1-200 | sed 's/^/    /'; }

# ---- new ----
epic_check_body() {   # epic_check_body <파일> — 틀(.github/ISSUE_TEMPLATE/epic.md)의 첫 줄 · 절 제목 · 차례 확인. 어긋난 곳을 모두 출력하고 어긋나면 1
  awk '
    BEGIN { split("개요|배경|동작 방식|남은 일|후보|끝난 일|주요 결정|경과|어떻게 만들었나|완료 조건", N, "|"); for (i = 1; i <= 10; i++) idx[N[i]] = i
            req["개요"] = req["배경"] = req["동작 방식"] = req["남은 일"] = req["끝난 일"] = req["주요 결정"] = req["경과"] = req["어떻게 만들었나"] = req["완료 조건"] = 1; last = 0; bad = 0 }
    { sub(/\r$/, "") }
    /^```/ { fence = !fence }
    !seen && NF { seen = 1; if ($0 !~ /^종류: (끝이 있는 기능|계속 가는 묶음)[ \t]*$/) { print "첫 줄이 「종류: 끝이 있는 기능」 또는 「종류: 계속 가는 묶음」이 아님: " $0; bad = 1 } }
    !fence && /^에픽:[ \t]*#/ { print "에픽 본문에 「에픽: #n」 줄이 있음 — 에픽 아래 에픽은 두지 않는다(층은 하나)"; bad = 1 }
    !fence && /^## / { h = substr($0, 4); sub(/[ \t]+$/, "", h); name = ""
      for (i = 1; i <= 10; i++) if (h == N[i] || index(h, N[i] " ") == 1) { name = N[i]; break }
      if (name == "") { print "틀에 없는 절 제목: ## " h; bad = 1; next }
      if (got[name]) { print "절이 두 번 나옴: " name; bad = 1; next }
      got[name] = 1
      if (idx[name] < last) { print "절 차례가 틀과 다름: 「" name "」 이(가) 「" N[last] "」 뒤에 있음"; bad = 1 } else last = idx[name] }
    END { if (!seen) { print "본문이 비어 있음"; bad = 1 }
          for (r in req) if (!got[r]) { print "빠진 절: " r; bad = 1 }
          exit bad }' "$1" | sort
  [ "${PIPESTATUS[0]}" = 0 ]
}
do_new() {
  local msg
  if ! msg="$(epic_check_body "$BODYF")"; then
    printf '틀(.github/ISSUE_TEMPLATE/epic.md)과 다름 — 에픽을 만들지 않음:\n%s\n' "$(printf '%s\n' "$msg" | sed 's/^/  - /')" >&2; exit 1
  fi
  echo "[에픽 만들기 미리보기] 제목: $TITLE · 라벨 에픽 · 마일스톤 없음 · 브랜치 없음 · 본문 $(wc -l < "$BODYF" | tr -d ' ')줄(틀과 절 제목 · 차례 일치)"
  if [ "$YES" = 0 ]; then echo "확인 뒤 같은 명령에 --yes 를 붙여 실행"; exit 4; fi
  local url; url="$(gh_ issue create --title "$TITLE" --body-file "$BODYF" --label 에픽)" || conn "에픽을 만들지 못했습니다"
  echo "에픽 만듦: $url"
}

# ---- link ----
do_link() {
  local e="${ARGS[0]}" kids=("${ARGS[@]:1}") k row st cd ti ep lb
  need_open_epic "$e"
  local nb="$TMP/nb"; cp "$TMP/body.$e" "$nb"
  local seen=" " notes=() skiplines=() plan=() applied=()
  for k in "${kids[@]}"; do
    case "$seen" in *" $k "*) die "#$k 이(가) 두 번 적혔습니다" ;; esac; seen="$seen$k "
    [ "$k" != "$e" ] || die "에픽 #$e 자신을 묶을 수 없습니다"
    row="$(awk -F'\t' -v n="$k" '$1==n' "$TMP/all.tsv")"; [ -n "$row" ] || die "#$k 이슈가 없습니다"
    IFS=$'\t' read -r _ st cd ep lb ti <<< "$row"
    case ",$lb," in *,에픽,*) die "#$k 는 에픽입니다 — 에픽을 다른 에픽에 묶을 수 없습니다(층은 하나)" ;; esac
    if [ "$ep" != "-" ] && [ "$ep" != "$e" ]; then die "#$k 는 에픽 #$ep 에 있음 — 다른 에픽으로 옮기는 일은 이 명령이 아닙니다"; fi
    read_body "$k" || conn "#$k 본문을 읽지 못했습니다"
    # 1) 하위 본문 맨 위 「에픽: #e」
    if [ "$ep" = "$e" ]; then plan+=("#$k 본문에 이미 「에픽: #$e」 있음 — 본문은 그대로"); else
      { printf '에픽: #%s\n\n' "$e"; cat "$TMP/body.$k"; } > "$TMP/cb.$k"; applied+=("$k"); plan+=("#$k 본문 맨 위에 「에픽: #$e」 줄을 더함")
    fi
    # 2) 에픽 표의 줄
    local sectxt; sectxt="$(sec "$nb" "끝난 일")"
    if [ "$st" = closed ]; then
      if printf '%s\n' "$sectxt" | grep -qE "#$k([^0-9]|\$)"; then plan+=("#$k 는 「끝난 일」에 이미 있음 — 표는 그대로")
      elif [ -z "$(awk '/^## 끝난 일/ { f = 1 } f { print; exit }' "$nb")" ]; then plan+=("⚠ 에픽에 「끝난 일」 절이 없어 표를 건드리지 않음")
      else
        local hd cols cells hdr
        hd="$(table_header "$nb" "끝난 일")"
        if [ -z "$hd" ]; then hdr='| 기능 | 어디서 보이나 | 이슈 | 운영 반영 |'; cols=4; else hdr="$hd"; cols="$(ncols "$hd")"; fi
        local r="| $ti | — | #$k |" c
        for ((c = 4; c <= cols; c++)); do
          if printf '%s' "$hdr" | awk -F'|' -v c="$((c+1))" '{ x = $c; exit !(x ~ /운영 반영/) }'; then r="$r ${cd/#-/—} |"; else r="$r — |"; fi
        done
        if [ -z "$hd" ]; then epic_edit make_table "끝난 일" "$nb" "$nb.n" "$hdr" "$r"; else epic_edit row_add "끝난 일" "$nb" "$nb.n" "$r"; fi
        mv "$nb.n" "$nb"; plan+=("#$k 닫힌 이슈 — 「끝난 일」에 줄을 더함(운영 반영 칸은 닫힌 날 ${cd/#-/없음})")
      fi
    else
      local rows; rows="$(sec "$nb" "남은 일" | awk '/^\|/ { n++; if (n > 2) print }')"
      if [ -n "$ROW" ]; then
        if epic_edit row_cell "남은 일" "$nb" "$nb.n" "$ROW" 4 "#$k"; then mv "$nb.n" "$nb"; plan+=("#$k 「남은 일」 ${ROW}번 줄의 이슈 칸에 넣음")
        else die "「남은 일」에 ${ROW}번 줄(또는 이슈 칸)이 없습니다 — show $e 로 순번을 확인하세요"; fi
      elif printf '%s\n' "$rows" | grep -qE "#$k([^0-9]|\$)"; then plan+=("#$k 는 「남은 일」 표에 이미 있음 — 표는 그대로")
      else plan+=("⚠ #$k 가 「남은 일」 표 어느 줄에도 없음 — 표는 그대로. 줄에 붙이려면 --row <순번> · 새 줄이면 사람이 말한 뒤 add")
      fi
    fi
    # 3) 경과
    local line; line="- $(today) $([ "$st" = closed ] && echo '끝난 이슈를 묶음' || echo '이슈를 묶음')(#$k)"
    if epic_edit bullet_add "경과" "$nb" "$nb.n" "$line"; then mv "$nb.n" "$nb"; else
      rm -f "$nb.n"; plan+=("「경과」가 표이거나 없어 한 줄을 더하지 않음")
    fi
  done
  echo "[묶기 미리보기] 에픽 #$e ← ${kids[*]/#/#}"; printf '  - %s\n' "${plan[@]}"
  if ! cmp -s "$nb" "$TMP/body.$e"; then echo "  에픽 본문 바뀜:"; show_diff "$TMP/body.$e" "$nb"; fi
  echo "  서비스의 하위 이슈 연결: 각 이슈마다 시도(실패해도 글은 남음)"
  if [ "$YES" = 0 ]; then echo "확인 뒤 같은 명령에 --yes 를 붙여 실행"; exit 4; fi
  local fail=0 rc
  for k in "${applied[@]:-}"; do [ -n "$k" ] || continue; edit_issue "$k" "$TMP/cb.$k" && echo "#$k 본문에 「에픽: #$e」 줄을 더함" || { echo "ERROR: #$k 본문을 바꾸지 못했습니다" >&2; fail=1; }; done
  if ! cmp -s "$nb" "$TMP/body.$e"; then edit_issue "$e" "$nb" && echo "에픽 #$e 본문을 고침" || { echo "ERROR: 에픽 #$e 본문을 바꾸지 못했습니다" >&2; fail=1; }; fi
  for k in "${kids[@]}"; do
    if gh_sub_link "$REPO" "$e" "$k"; then echo "#$k 서비스의 하위 이슈로 연결함"
    else echo "연결 못 함 · 다시 할 명령: gh api -X POST repos/$REPO/issues/$e/sub_issues -F sub_issue_id=\$(gh api repos/$REPO/issues/$k --jq .id)   (글은 남음 — 서비스 연결은 보이기 전용)"; fi
  done
  [ "$fail" = 0 ] || exit 2
}

# ---- add ----
do_add() {
  local e="${ARGS[0]}" what why sect line
  need_open_epic "$e"
  what="$(printf '%s' "${ROW%%|*}" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"; why="$(printf '%s' "${ROW#*|}" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
  [ -n "$what" ] && [ -n "$why" ] || die "--row 의 할 일 · 왜 가 비었습니다"
  local nb="$TMP/nb"; cp "$TMP/body.$e" "$nb"
  local lines=()
  if [ "$CAND" = 1 ]; then
    [ -n "$(awk '/^## 후보/ { print "y"; exit }' "$nb")" ] || die "에픽 #$e 에 「후보」 절이 없습니다 — 후보를 더하려면 먼저 사람이 절을 만드세요"
    epic_edit bullet_add "후보" "$nb" "$nb.n" "- $what — $why" || die "「후보」 절이 표라 줄을 더하지 못합니다"
    mv "$nb.n" "$nb"; line="- $(today) 「후보」에 한 줄 더함(사람이 말함): $what"; lines+=("「후보」 끝에 「$what — $why」")
  else
    local hd cols r c; hd="$(table_header "$nb" "남은 일")"
    if [ -z "$hd" ]; then
      r="| $what | $why | 시작 전 | — |"
      epic_edit make_table "남은 일" "$nb" "$nb.n" "| 할 일 | 왜 | 지금 | 이슈 |" "$r" || die "에픽 #$e 에 「남은 일」 절이 없습니다"
    else
      cols="$(ncols "$hd")"; [ "$cols" -ge 2 ] || die "「남은 일」 표가 두 칸보다 적습니다"
      r="| $what | $why |"; for ((c = 3; c <= cols; c++)); do if [ "$c" = 3 ]; then r="$r 시작 전 |"; else r="$r — |"; fi; done
      epic_edit row_add "남은 일" "$nb" "$nb.n" "$r" || die "「남은 일」 표에 줄을 더하지 못했습니다"
    fi
    mv "$nb.n" "$nb"; line="- $(today) 「남은 일」에 한 줄 더함(사람이 말함): $what"; lines+=("「남은 일」 끝에 「$what | $why」")
  fi
  if epic_edit bullet_add "경과" "$nb" "$nb.n" "$line"; then mv "$nb.n" "$nb"; lines+=("「경과」에 한 줄"); else rm -f "$nb.n"; lines+=("「경과」가 표이거나 없어 한 줄을 더하지 않음"); fi
  echo "[줄 더하기 미리보기] 에픽 #$e"; printf '  - %s\n' "${lines[@]}"; echo "  에픽 본문 바뀜:"; show_diff "$TMP/body.$e" "$nb"
  if [ "$YES" = 0 ]; then echo "확인 뒤 같은 명령에 --yes 를 붙여 실행"; exit 4; fi
  edit_issue "$e" "$nb" || conn "에픽 #$e 본문을 바꾸지 못했습니다"
  echo "에픽 #$e 에 줄을 더함"
}

case "$CMD" in list) do_list ;; show) do_show ;; gather) do_gather ;; new) do_new ;; link) do_link ;; add) do_add ;; esac
