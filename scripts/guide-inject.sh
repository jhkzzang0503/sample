#!/usr/bin/env bash
# 명령 직전 지침 절 보여 주기 (#560) — 명령을 실행하려는 순간 그 명령에 필요한 지침 절만 지침 파일에서 잘라 낸다 (내용을 복사해 두지 않음).
# 어떤 AI 도구의 「명령 실행 직전」 · 「압축 직후」 연결(훅 등)에서든 부른다 — 연결 설정은 PC 쪽에 두고 레포에는 이 스크립트 · 목록만 둔다.
#
#   bash scripts/guide-inject.sh show --session <ID> --cmd "<실행하려는 명령 줄>" [--role origin|issue]
#       이 세션에서 처음 보는 절이면 그 절을 출력하고 종료 10 (연결 쪽이 이때 명령을 한 번 멈춰 보여 주고, 다시 실행하면 종료 0 으로 통과)
#       그 밖(목록에 없는 명령 · 이미 본 절 · 이 세션에 안 쓰는 절)은 아무것도 출력하지 않고 종료 0
#   bash scripts/guide-inject.sh reset --session <ID> [--role origin|issue]
#       본 기록을 지우고 다시 읽을 파일 안내(AGENTS 17)를 출력 — 압축 직후에 부른다. 종료 0
#   bash scripts/guide-inject.sh check
#       목록의 파일 · 절이 지침에 실제 있는지 점검 — 없는 줄을 출력하고 종료 1 (없으면 0). 연결과 무관한 점검용
#   --role 을 안 쓰면 이슈 브랜치(issue/…)에서 실행 중이면 issue, 아니면 origin. 이슈 세션에는 원래 세션 전용 절을 보이지 않는다.
#   본 기록은 레포 밖(GUIDE_INJECT_STATE · 없으면 ~/.local/state/sample-guide-inject)에 세션마다 한 파일로 둔다.
#   절 길이는 9500자까지 — 넘으면 줄여서 보이고 원문 위치를 붙인다(도구의 넣는 글 한도 10000자).
# 막지 않는다: 목록 · 지침 파일 · 절 · 본 기록을 못 읽거나 쓰지 못하거나 어떤 오류가 나도 조용히 종료 0 으로 통과한다 (종료 10 은 보여 줄 글을 실제로 만들고 본 기록을 남긴 뒤에만).
# 종료 코드: show 0 통과 · 10 보였음 / check 0 · 1 / 그 밖 0 (오류도 0)
set -u
HERE="$(cd "$(dirname "$0")" 2>/dev/null && pwd)" || exit 0
ROOT="$(cd "$HERE/.." 2>/dev/null && pwd)" || exit 0
LIST="${GUIDE_INJECT_LIST:-$HERE/guide-inject.list}"
MAXC=9500

sub="${1:-}"; [ $# -gt 0 ] && shift
SESSION="" CMD="" ROLE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --session) SESSION="${2:-}"; shift; [ $# -gt 0 ] && shift ;;
    --cmd)     CMD="${2:-}";     shift; [ $# -gt 0 ] && shift ;;
    --role)    ROLE="${2:-}";    shift; [ $# -gt 0 ] && shift ;;
    *) shift ;;
  esac
done

role_of() {   # 이슈 브랜치면 issue · 아니면 origin
  case "$ROLE" in origin|issue) return 0 ;; esac
  case "$(git -C "$ROOT" symbolic-ref --short -q HEAD 2>/dev/null)" in issue/*) ROLE=issue ;; *) ROLE=origin ;; esac
}
state_file() {   # 세션 ID 를 파일 이름으로 쓸 수 있게 바꿈
  local d="${GUIDE_INJECT_STATE:-${HOME:-/tmp}/.local/state/sample-guide-inject}" s
  s="$(printf '%s' "$SESSION" | tr -c 'A-Za-z0-9_.-' '_')"
  [ -n "$s" ] || return 1
  mkdir -p "$d" 2>/dev/null || return 1
  printf '%s/seen-%s' "$d" "$s"
}
cut_section() {   # cut_section <파일> <절> → 그 절 본문 (없으면 빈 출력)
  local f="$ROOT/$1" key="$2" num sub=""
  [ -f "$f" ] || return 0
  num="${key%%-*}"; [ "$num" != "$key" ] && sub="${key#*-}"
  awk -v num="$num" -v sub_="$sub" '
    { sub(/\r$/, "") }
    !on && sub_ == "" && index($0, "### " num " ") == 1 { on = 1; print; next }
    !on && sub_ != "" && index($0, "### " num " ") == 1 { inpar = 1; next }
    inpar && !on && index($0, "**" sub_ ". ") == 1 { on = 1; print; next }
    on && sub_ == "" && /^(# |## |### )/ { exit }
    on && sub_ != "" && (/^(# |## |### )/ || /^\*\*[0-9]+\. /) { exit }
    on { print }
  ' "$f" 2>/dev/null
}
trim_text() {   # 9500자(글자)를 넘으면 줄 단위로 줄임
  awk -v max="$MAXC" -v src="$1" '
    { l = length($0) + 1; if (n + l > max) { cut = 1; exit } n += l; print }
    END { if (cut) print "…(길어서 여기까지 — 나머지는 원문: " src ")" }'
}
issue_no() { git -C "$ROOT" symbolic-ref --short -q HEAD 2>/dev/null | sed -n 's|^issue/\([0-9][0-9]*\).*|\1|p'; }

case "$sub" in
  show)
    [ -n "$SESSION" ] && [ -n "$CMD" ] && [ -r "$LIST" ] || exit 0
    role_of
    while IFS= read -r line || [ -n "$line" ]; do
      line="${line%$'\r'}"
      case "$line" in ''|'#'*|'@'*) continue ;; esac
      pat="${line%% :: *}"; rest="${line#* :: }"
      [ "$rest" != "$line" ] || continue
      file="${rest%% :: *}"; rest="${rest#* :: }"
      sec="${rest%% :: *}"; who="${rest#* :: }"
      grep -Eq -- "$pat" <<< "$CMD" 2>/dev/null || continue
      # 처음 맞는 줄만 쓴다 — 이 세션에 안 쓰는 줄이면 아무것도 안 보이고 통과
      [ "$who" = all ] || [ "$who" = "$ROLE" ] || exit 0
      sf="$(state_file)" || exit 0
      key="$file#$sec"
      ! grep -qxF -- "$key" "$sf" 2>/dev/null || exit 0
      body="$(cut_section "$file" "$sec")"
      [ -n "$body" ] || exit 0
      printf '%s\n' "$key" >> "$sf" 2>/dev/null || exit 0
      grep -qxF -- "$key" "$sf" 2>/dev/null || exit 0
      echo "지침 $sec (명령을 실행하기 직전에 볼 절 · 이 세션에서 한 번만 · 다시 실행하면 통과) — 원문 $file"
      printf '%s\n' "$body" | trim_text "$file $sec"
      exit 10
    done < "$LIST"
    exit 0 ;;
  reset)
    [ -n "$SESSION" ] || exit 0
    sf="$(state_file)" && rm -f "$sf" 2>/dev/null
    [ -r "$LIST" ] || exit 0
    role_of
    n="$(issue_no)"
    while IFS= read -r line || [ -n "$line" ]; do
      line="${line%$'\r'}"
      case "$line" in '@compact :: '*) ;; *) continue ;; esac
      rest="${line#@compact :: }"; who="${rest%% :: *}"; files="${rest#* :: }"
      [ "$who" = "$ROLE" ] || continue
      [ -z "$n" ] || files="${files//<번호>/$n}"
      echo "대화가 압축됐다 — 지침을 다시 읽고 일을 잇는다(AGENTS 17): $files"
      break
    done < "$LIST"
    exit 0 ;;
  check)
    bad=0
    [ -r "$LIST" ] || { echo "목록을 읽을 수 없음: $LIST"; exit 1; }
    while IFS= read -r line || [ -n "$line" ]; do
      line="${line%$'\r'}"
      case "$line" in ''|'#'*|'@'*) continue ;; esac
      rest="${line#* :: }"; file="${rest%% :: *}"; rest="${rest#* :: }"; sec="${rest%% :: *}"
      if [ -z "$(cut_section "$file" "$sec")" ]; then echo "없는 절: $file $sec  ← $line"; bad=$((bad+1)); fi
    done < "$LIST"
    [ "$bad" = 0 ] && { echo "목록 점검: 이상 없음"; exit 0; }
    echo "목록 점검: ${bad}건 — 고치기 전까지 그 명령은 지침 없이 통과한다"; exit 1 ;;
  -h|--help|'') sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) exit 0 ;;
esac
