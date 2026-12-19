#!/usr/bin/env bash
# 에픽 도구 (#724) — 에픽(큰 기능 하나를 설명하는 이슈)을 읽고 · 모으고(이 파일) · 만들고 · 묶고 · 줄을 더한다. 지침 3.1-6.
#   정본은 글이다 — 하위 이슈 본문의 「에픽: #n」 줄과 에픽 본문의 표. 서비스의 하위 이슈 연결 · 보드는 보이기 전용.
#
#   bash scripts/epic.sh list                       열린 에픽과 에픽마다 「남은 일」 줄 수 · 종류 (읽기만)
#   bash scripts/epic.sh show <에픽>                「남은 일」(순번) · 「정해야 할 것」 · 하위 이슈 (읽기만)
#   bash scripts/epic.sh gather <이슈…>             묶을 이슈의 요점을 한 장으로 (읽기만): 제목 · 목적 첫 문단 · 하지 않는 것 ·
#   bash scripts/epic.sh gather --epic <에픽>         결정 · 범위 변경 사유 · 사람이 쓴 댓글 첫 줄 · 운영에 들어간 날 · 본문 · 댓글에 나온 다른 이슈.
#                                                   --epic 은 그 에픽의 하위를 닫힌 것까지. 결정 · 사유는 날짜순 한 표.
#   (new · link · add 는 아직 없음)
#
# 종료 코드: 0 성공 · 1 사용법 · 입력 오류 · 2 GitHub 조회 실패
set -uo pipefail
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  printf 'ERROR: %s\n' "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요 (README 「Windows 에서 실행」)" >&2; exit 2
fi
die()  { printf 'ERROR: %s\n' "$1" >&2; exit "${2:-1}"; }
conn() { printf 'ERROR: %s\n' "$1" >&2; exit 2; }
usage() { sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; }

CMD="${1:-}"; [ $# -gt 0 ] && shift
case "$CMD" in -h|--help|"") usage; [ -n "$CMD" ]; exit $? ;; list|show|gather) ;; new|link|add) die "$CMD 는 아직 없습니다" ;; *) die "알 수 없는 명령: $CMD (-h 로 사용법)" ;; esac
ARGS=() BYEPIC=""
while [ $# -gt 0 ]; do
  case "$1" in
    --epic) [ $# -ge 2 ] || die "--epic 뒤에 에픽 번호를 적으세요"; BYEPIC="${2#\#}"; shift 2 ;;
    -*) die "알 수 없는 옵션: $1" ;;
    *) ARGS+=("${1#\#}"); shift ;;
  esac
done
for a in "${ARGS[@]:-}" ${BYEPIC:+"$BYEPIC"}; do [ -z "$a" ] || [[ "$a" =~ ^[0-9]+$ ]] || die "이슈 번호는 숫자: $a"; done
[ -z "$BYEPIC" ] || [ "$CMD" = gather ] || die "--epic 은 gather 에만 씁니다"
case "$CMD" in
  list) [ "${#ARGS[@]}" = 0 ] || die "list 는 인자가 없습니다" ;;
  show) [ "${#ARGS[@]}" = 1 ] || die "show <에픽> 형식으로 적으세요" ;;
  gather) { [ "${#ARGS[@]}" -ge 1 ] || [ -n "$BYEPIC" ]; } && { [ "${#ARGS[@]}" = 0 ] || [ -z "$BYEPIC" ]; } || die "gather <이슈…> 또는 gather --epic <에픽> 형식으로 적으세요" ;;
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

case "$CMD" in list) do_list ;; show) do_show ;; gather) do_gather ;; esac
