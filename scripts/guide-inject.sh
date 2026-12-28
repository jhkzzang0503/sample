#!/usr/bin/env bash
# 명령 직전 지침 절 보여 주기 (#560) · 직접 명령 막기 · 알리기 (#644) — 명령을 실행하려는 순간 그 명령에 맞는 동작을 판정한다 (지침 내용은 복사해 두지 않음).
# 어떤 AI 도구의 「명령 실행 직전」 · 「압축 직후」 연결(훅 등)에서든 부른다 — 연결 설정은 PC 쪽에 두고 레포에는 이 스크립트 · 목록만 둔다. 도구의 JSON 은 연결 조각이 풀어 아래 인자로 넘긴다.
#
#   bash scripts/guide-inject.sh show --session <ID> --cmd "<실행하려는 명령 줄>" [--role origin|issue]
#       명령 줄을 && || ; | & ( ) 줄바꿈으로 나눈 조각마다 「앞머리」만 본다 — 따옴표 · heredoc 안의 글은 보지 않는다.
#       `bash scripts/…` 처럼 스크립트로 시작하는 조각은 그 스크립트 이름만 본다(스크립트 안의 gh 는 보지 않음). 조각 앞의 NAME=값 은 무시한다.
#       출력 첫 줄이 동작 이름이다 — 종료 코드:
#         10 [show]  이 세션에서 처음 보는 절 — 절을 출력(연결 쪽이 명령을 한 번 멈춰 보이고, 다시 실행하면 종료 0 으로 통과) (#560)
#          2 [block] 직접 명령 막기 — 대신 쓸 명령을 출력(항상 막음) · need 조건(같은 세션의 선행 기록)이 없을 때도 같음
#         11 [note]  막지 않고 한 줄만 알림(연결 쪽이 맥락에 넣음)
#          0         통과(출력 없음) — 목록에 없음 · 이미 본 절 · 이 세션에 안 쓰는 줄
#   bash scripts/guide-inject.sh reset --session <ID> [--role origin|issue]
#       본 절 기록을 지우고 다시 읽을 파일 안내(AGENTS 17)를 출력 — 압축 직후에 부른다. 종료 0 (선행 기록 rec: 은 남긴다)
#   bash scripts/guide-inject.sh check
#       목록의 줄 모양 · 근거 파일 · 절이 지침에 실제 있는지 점검 — 없는 줄을 출력하고 종료 1 (없으면 0). 연결과 무관한 점검용
#   bash scripts/guide-inject.sh msg-in  [--session <ID>] [--role origin|issue]
#   bash scripts/guide-inject.sh msg-out [--session <ID>] [--role origin|issue]
#       세션 간 메시지를 받았을 때(msg-in · 🟦) · 보낸 직후(msg-out · 🟧) 목록의 @msg-in · @msg-out 줄 안내를 출력하고 종료 11 (#679).
#       연결이 「세션 간 메시지가 들어올 때만」 · 「메시지를 보낸 뒤」에 부른다 — 사람 입력에는 부르지 않는다(이 스크립트는 입력을 가리지 않음).
#   bash scripts/guide-inject.sh turn-human --session <ID>
#   bash scripts/guide-inject.sh open-check  --session <ID> [--role origin|issue]
#       세션 열기 막기(#919): 연결이 「사람 입력으로 새 턴이 시작될 때」 turn-human 을 부르면 그 세션의 「메시지로 시작한 턴」 기록을 지운다(종료 0).
#       msg-in(--session 을 주면) 은 그 기록을 남긴다. 세션을 열려고 하기 직전 open-check 를 부르면 기록이 남아 있을 때 [block] 종료 2 +
#       @open-block 안내(「다음 메시지로 『열어』」). 기록은 새 사람 턴 시작 때만 지운다 — 중간에 끼어든 사람 말로는 지우지 않는다(앱은 턴이 무엇으로 시작했는지만 보고 거절하므로).
#       기록이 없거나 --session 이 없거나 읽을 수 없으면 통과(종료 0).
#       msg-in · turn-human 에 --text-file <들어온 글> 을 함께 주면(#1385) 그 글의 첫 줄이 start.sh 가 만든 지시 글일 때 이 세션을 이슈 세션으로 기록한다(없으면 전과 같음).
#   bash scripts/guide-inject.sh send-check --role issue (--text-file <파일> | --text "<보내려는 글>")
#       보내기 전 검사(C3): 글에 @report-shape 의 낱말이 모두 있으면 보고 모양 — 이때 @report-need 의 낱말(「스스로 정한 것」 · 「지우거나 합친 것」 등)이 하나라도 없으면 [block] 종료 2. 「없음」만 적어도 칸 이름이 있으면 통과.
#   bash scripts/guide-inject.sh ask-check --role origin (--text-file <파일> | --text "<질문 글>")
#       질문 창 검사(C6): 글에 @ask-block 의 낱말이 모두 있으면(예: 「릴리스」 · 「만들까요」) [block] 종료 2. 하나만 있으면 통과.
#   --role 을 안 쓰면 이슈 · 핫픽스 브랜치(issue/… · hotfix/…)에서 실행 중이면 issue, 아니면 역할 기록(#1385)이 있을 때 issue, 그 밖은 origin. 줄의 역할(origin · issue · all)이 맞지 않으면 그 줄은 건너뛴다.
#   역할 기록(#1385 · 폴더 이동이 거절돼 원래 레포 폴더에 남은 이슈 세션용): 세션마다 role-<세션> 파일 한 줄(issue · 번호 · 지시 파일 경로 — 글 전문은 남기지 않음).
#     들어온 글의 첫 줄(첫 줄이 「원래 세션 확인(」이면 그다음 줄)이 「#<번호> 이슈 세션 (첫 )지시 — … 이 파일을 읽고 그대로 따를 것: <경로>」이고 그 파일(first-<번호>.txt · prompt-<번호>.txt)이 있을 때만 쓴다.
#     원래 세션 표시(목록의 record:origin — start.sh · epic.sh start 로 이슈를 열거나 지시한 세션 · 브리핑 기록 rec:brief 도 같음)가 있는 세션에는 쓰지 않는다. reset 은 둘 다 지우지 않는다. 없거나 깨지면 브랜치로만 정한다.
#     글은 앞부분(8000바이트 · 6줄)만 읽는다 — 연결도 앞부분만 넘긴다. GUIDE_INJECT_OFF=1 이면 적지 않는다. send-check · ask-check 도 --session 을 주면 이 기록으로 역할을 정한다.
#     잘못 봤을 때 푸는 것은 사람뿐이다 — 터미널에서 그 role-<세션> 파일을 지운다.
#   본 기록은 레포 밖(GUIDE_INJECT_STATE · 없으면 ~/.local/state/sample-guide-inject)에 세션마다 한 파일로 둔다.
#   판정은 awk 한 번(GNU awk · #704)으로 빠르게 하고, GNU awk 가 아니면 예전 줄별 grep 판정으로 돌아간다(같은 결과 · 느림). GUIDE_INJECT_SLOW=1 이면 일부러 그 느린 길(시험용).
#   절 = 「3.10」 · 「3.16-1」 · 머리 단락 「공통」(issue-admin). 절 길이는 9500자(글자 · 로캘 무관)까지 — 넘으면 줄여서 보이고 원문 위치를 붙인다(도구의 넣는 글 한도 10000자).
# 막기를 푸는 길은 사람뿐이다: 사람이 터미널에서 직접 실행하거나, 도구 앱을 시작하는 환경에 GUIDE_INJECT_OFF=1 을 둔다(이 스크립트가 받은 환경에서만 읽는다 — 명령 줄 앞에 붙인 변수는 무효). AI 가 쓰는 한 번 통과는 없다.
# 막지 않는다(실패는 통과): 목록 · 지침 파일 · 절 · 본 기록 · 판정이 오류이거나 읽지 못하면 조용히 종료 0 으로 통과한다 (종료 10 은 보여 줄 글을 실제로 만들고 본 기록을 남긴 뒤에만).
# 종료 코드: show 0 · 2 · 10 · 11 / msg-in · msg-out 0 · 11 / turn-human 0 / open-check 0 · 2 / send-check · ask-check 0 · 2 / check 0 · 1 / 그 밖 0 (오류도 0)
# 종류: 안쪽
set -u
# 명령마다 도는 길이라 바깥 프로그램을 띄우지 않고 자리를 구한다(#1465). 역슬래시로 불러도 목록을 찾아야 막을 명령이 통과하지 않는다.
s="${0//\\//}"
case "$s" in */*) HERE="${s%/*}" ;; *) HERE=. ;; esac
case "$HERE" in /*|[A-Za-z]:*) ;; *) HERE="${PWD%/}/$HERE" ;; esac   # PWD 가 / 일 때 //… 가 되지 않게
ROOT="$HERE/.."
LIST="${GUIDE_INJECT_LIST:-$HERE/guide-inject.list}"
MAXC=9500

sub="${1:-}"; [ $# -gt 0 ] && shift
SESSION="" CMD="" ROLE="" TEXT="" TEXTFILE="" ROLE_BY="" R_N="" R_PATH=""
while [ $# -gt 0 ]; do
  case "$1" in
    --session) SESSION="${2:-}"; shift; [ $# -gt 0 ] && shift ;;
    --cmd)     CMD="${2:-}";     shift; [ $# -gt 0 ] && shift ;;
    --role)    ROLE="${2:-}";    shift; [ $# -gt 0 ] && shift ;;
    --text)      TEXT="${2:-}";     shift; [ $# -gt 0 ] && shift ;;
    --text-file) TEXTFILE="${2:-}"; shift; [ $# -gt 0 ] && shift ;;
    *) shift ;;
  esac
done

head_branch() {   # 지금 브랜치를 BR 에 담음(#1465) — HEAD 파일을 직접 읽고, 읽지 못하거나 모양이 다르면(분리된 HEAD · reftable 의 .invalid) · GIT_DIR 이 있으면 git symbolic-ref
  local g="$ROOT/.git" l=""
  if [ -f "$g" ]; then   # 작업 폴더는 .git 이 「gitdir: …」 한 줄짜리 파일
    IFS= read -r l 2>/dev/null < "$g"; l="${l%$'\r'}"
    case "$l" in 'gitdir: '*) g="${l#gitdir: }"; case "$g" in /*|[A-Za-z]:*) ;; *) g="$ROOT/$g" ;; esac ;; esac
    l=""
  fi
  if [ -z "${GIT_DIR:-}" ] && [ -f "$g/HEAD" ]; then IFS= read -r l 2>/dev/null < "$g/HEAD"; l="${l%$'\r'}"; fi
  case "$l" in
    'ref: refs/heads/.invalid') ;;
    'ref: refs/heads/'?*) BR="${l#ref: refs/heads/}"; return 0 ;;
  esac
  BR="$(git -C "$ROOT" symbolic-ref --short -q HEAD 2>/dev/null)"
}
role_of() {   # 이슈 · 핫픽스 브랜치면 issue(#1291) · 아니면 역할 기록이 있을 때 issue(#1385) · 그 밖은 origin
  case "$ROLE" in origin|issue) return 0 ;; esac
  head_branch
  case "$BR" in
    issue/*|hotfix/*) ROLE=issue ;;
    *) ROLE=origin; if role_rec; then ROLE=issue ROLE_BY=rec; fi ;;
  esac
}
ilog() {   # ilog <검사> <막음|확인 필요> <사유> — 잡은 것 기록 (#891) · 출력 · 종료 코드를 바꾸지 않음(모두 버림 · 실패는 통과)
  [ -f "$HERE/gate-log.sh" ] || return 0
  local iss=""; head_branch
  case "$BR" in issue/[0-9]*|conflict/[0-9]*|hotfix/[0-9]*) iss="${BR#*/}"; iss="${iss%%-*}" ;; *) [ "$ROLE_BY" != rec ] || iss="$R_N" ;; esac
  bash "$HERE/gate-log.sh" add guide-inject.sh "$1" "$iss" "$2" "$3" >/dev/null 2>&1 || true
}
state_file() {   # 세션 ID 를 파일 이름으로 쓸 수 있게 바꿈
  local d="${GUIDE_INJECT_STATE:-${HOME:-/tmp}/.local/state/sample-guide-inject}" s
  local LC_ALL=C   # 글자가 아니라 바이트마다 바꾼다 — 전에 만든 기록 파일 이름(tr)과 같게(#1465)
  s="${SESSION//[!A-Za-z0-9_.-]/_}"
  [ -n "$s" ] || return 1
  [ -d "$d" ] || mkdir -p "$d" 2>/dev/null || return 1
  printf '%s/seen-%s' "$d" "$s"
}
turn_file() {   # 「메시지로 시작한 턴」 기록 파일 — 세션마다 하나 (본 절 기록 seen-<세션> 과 따로 · reset 이 지우지 않음)
  local f; f="$(state_file)" || return 1
  printf '%s' "${f%/seen-*}/msgturn-${f##*/seen-}"
}
role_file() {   # 역할 기록 파일 (#1385) — 세션마다 하나 · reset 이 지우지 않음
  local f; f="$(state_file)" || return 1
  printf '%s' "${f%/seen-*}/role-${f##*/seen-}"
}
role_rec() {   # 역할 기록을 읽어 R_N(번호) · R_PATH(지시 파일 경로)에 담음 — 없거나 모양이 다르면 1(전과 같게)
  local f k rest
  R_N="" R_PATH=""
  [ -n "$SESSION" ] || return 1
  f="$(role_file)" && [ -r "$f" ] || return 1
  IFS=$'\t' read -r k R_N rest < "$f" 2>/dev/null || [ -n "${k:-}" ] || return 1
  R_PATH="${rest%$'\r'}"
  [ "$k" = issue ] && [ -n "$R_PATH" ] || { R_N="" R_PATH=""; return 1; }
  case "$R_N" in ''|*[!0-9]*) R_N="" R_PATH=""; return 1 ;; esac
  return 0
}
role_mark() {   # 들어온 글(--text-file · --text)의 첫 줄이 start.sh 가 만든 지시 글이면 이 세션을 이슈 세션으로 기록 (#1385) — 어느 하나라도 어긋나면 아무것도 하지 않음
  local l="" x i=0 n p base sf rf
  [ -n "$SESSION" ] || return 0
  [ -n "$TEXTFILE$TEXT" ] || return 0
  while IFS= read -r x || [ -n "$x" ]; do   # 첫 줄만 — 빈 줄은 건너뛰고, 「원래 세션 확인(」 줄이면 그다음 줄
    x="${x%$'\r'}"; i=$((i+1)); [ "$i" -le 6 ] || break
    [ -n "${x//[[:space:]]/}" ] || continue
    case "$x" in '원래 세션 확인('*) [ -z "$l" ] || break; l=skip; continue ;; esac
    l="$x"; break
  done < <(text_head 2>/dev/null)
  case "$l" in '#'[0-9]*) ;; *) return 0 ;; esac
  n="${l#\#}"; n="${n%% *}"
  case "$n" in ''|*[!0-9]*) return 0 ;; esac
  case "$l" in "#$n 이슈 세션 첫 지시 — "*'이 파일을 읽고 그대로 따를 것: '*|"#$n 이슈 세션 지시 — "*'이 파일을 읽고 그대로 따를 것: '*) ;; *) return 0 ;; esac
  p="${l##*이 파일을 읽고 그대로 따를 것: }"
  p="${p%"${p##*[![:space:]]}"}"; p="${p% (이미 읽고 진행 중이면 이 지시는 무시)}"; p="${p%"${p##*[![:space:]]}"}"   # 꼬리 빈칸 · CR 을 먼저 떼고 꼬리 글을 뗀다
  base="${p##*[/\\]}"
  [ "$base" = "first-$n.txt" ] || [ "$base" = "prompt-$n.txt" ] || return 0
  [ -f "$p" ] || return 0
  sf="$(state_file)" || return 0
  ! grep -qxE -- "rec:(origin|brief)" "$sf" 2>/dev/null || return 0   # 원래 세션 표시(브리핑 기록 포함)가 있는 세션은 이슈 세션으로 보지 않는다
  rf="$(role_file)" || return 0
  printf 'issue\t%s\t%s\n' "$n" "$p" > "$rf" 2>/dev/null || true
}
cut_section() {   # cut_section <파일> <절> → 그 절 본문 (없으면 빈 출력)
  local f="$ROOT/$1" key="$2" num sub=""
  [ -f "$f" ] || return 0
  num="${key%%-*}"; [ "$num" != "$key" ] && sub="${key#*-}"
  awk -v num="$num" -v sub_="$sub" -v key="$key" '
    { sub(/\r$/, "") }
    key == "공통" && !on && index($0, "**") == 1 { on = 1 }   # 머리 단락(#1049) — 첫 ** 줄부터 첫 ### 앞까지
    key == "공통" { if (on && /^(# |## |### )/) exit; if (on) print; next }
    !on && sub_ == "" && index($0, "### " num " ") == 1 { on = 1; print; next }
    !on && sub_ != "" && index($0, "### " num " ") == 1 { inpar = 1; next }
    inpar && !on && index($0, "**" sub_ ". ") == 1 { on = 1; print; next }
    on && sub_ == "" && /^(# |## |### )/ { exit }
    on && sub_ != "" && (/^(# |## |### )/ || /^\*\*[0-9]+\. /) { exit }
    on { print }
  ' "$f" 2>/dev/null
}
trim_text() {   # 9500자(글자)를 넘으면 줄 단위로 줄임 — 로캘과 무관하게 글자로 센다(#1049): 바이트로 읽고 UTF-8 이어짐 바이트를 뺀다
  LC_ALL=C awk -v max="$MAXC" -v src="$1" '
    { t = $0; l = length(t) - gsub(/[\200-\277]/, "", t) + 1; if (n + l > max) { cut = 1; exit } n += l; print }
    END { if (cut) print "…(길어서 여기까지 — 나머지는 원문: " src ")" }'
}
fragments() {   # 명령 줄(표준 입력) → 조각마다 한 줄. 따옴표 · heredoc 안 글 제거 · 앞머리 NAME=값 제거
  awk '
    function flush() { sub(/^[ \t]+/, "", cur); while (match(cur, /^[A-Za-z_][A-Za-z_0-9]*=[^ \t]*[ \t]+/)) cur = substr(cur, RLENGTH + 1); sub(/[ \t]+$/, "", cur); if (cur != "") print cur; cur = "" }
    BEGIN { q = ""; hd = ""; cur = "" }
    {
      line = $0; sub(/\r$/, "", line)
      if (hd != "") { t = line; sub(/^\t+/, "", t); if (t == hd) hd = ""; next }
      n = length(line); cont = 0
      for (i = 1; i <= n; i++) {
        c = substr(line, i, 1)
        if (q == "\047") { if (c == "\047") q = ""; continue }
        if (q == "\"")   { if (c == "\\") { i++; continue } if (c == "\"") q = ""; continue }
        if (c == "\\")  { if (i == n) cont = 1; i++; continue }
        if (c == "\047" || c == "\"") { q = c; continue }
        if (c == "#" && (i == 1 || substr(line, i - 1, 1) ~ /[ \t]/)) break
        if (c == "<" && substr(line, i, 2) == "<<" && substr(line, i, 3) != "<<<") {
          if (match(substr(line, i), /^<<-?[ \t]*[\047"]?[A-Za-z_0-9]+[\047"]?/)) {
            w = substr(line, i, RLENGTH); gsub(/^<<-?[ \t]*[\047"]?/, "", w); gsub(/[\047"]$/, "", w); hd = w; i += RLENGTH - 1; continue
          }
        }
        if (c == "&" && i > 1 && substr(line, i - 1, 1) ~ /[<>]/) continue
        if (c == ";" || c == "|" || c == "&" || c == "(" || c == ")" || c == "`") { flush(); if ((c == "&" || c == "|") && substr(line, i + 1, 1) == c) i++; continue }
        cur = cur c
      }
      if (!cont && q == "") flush()
    }
    END { flush() }'
}
issue_no() {   # 이슈 · 핫픽스 브랜치의 번호 · 브랜치에 없으면 역할 기록의 번호(#1385)
  local n; head_branch; n="$(sed -nE 's#^(issue|hotfix)/([0-9]+).*#\2#p' <<< "$BR")"
  [ -n "$n" ] || [ "$ROLE_BY" != rec ] || n="$R_N"
  printf '%s' "$n"
}

at_line() {   # at_line <@종류> → 쓰는 세션이 맞는 첫 줄의 칸을 A_WORDS · A_ALT · A_WHY 에 담음(없으면 1) — 줄 모양: @종류 :: 역할 :: 낱말(' · ' 로 나눔 · 없으면 -) :: 안내 :: 근거
  local kind="$1" line rest who r2 r3
  [ -r "$LIST" ] || return 1
  A_WORDS="" A_ALT="" A_WHY=""
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    case "$line" in "$kind :: "*) ;; *) continue ;; esac
    rest="${line#* :: }"; who="${rest%% :: *}"; r2="${rest#* :: }"
    [ "$r2" != "$rest" ] || continue
    [ "$who" = all ] || [ "$who" = "$ROLE" ] || continue
    A_WORDS="${r2%% :: *}"; r3="${r2#* :: }"
    [ "$r3" != "$r2" ] || { A_ALT=""; return 0; }
    A_ALT="${r3%% :: *}"; [ "$r3" = "$A_ALT" ] || A_WHY="${r3#* :: }"
    [ "$A_WORDS" != "-" ] || A_WORDS=""
    return 0
  done < "$LIST"
  return 1
}
words_all() {   # words_all <글> <낱말들> — 낱말(' · ' 로 나눔)이 글에 모두 있으면 0 · 낱말이 비었으면 1
  local text="$1" words="$2" w n=0
  [ -n "$words" ] || return 1
  while IFS= read -r w; do
    [ -n "$w" ] || continue; n=$((n+1))
    grep -qF -- "$w" <<< "$text" 2>/dev/null || return 1
  done <<< "${words// · /$'\n'}"
  [ "$n" -gt 0 ]
}
text_head() {   # 글의 앞부분만 — 한 줄이 아주 길어도 느려지지 않게 (#1385)
  if [ -n "$TEXTFILE" ] && [ -r "$TEXTFILE" ]; then head -c 8000 "$TEXTFILE" 2>/dev/null; else printf '%s' "${TEXT:0:2000}"; fi
}
text_in() {   # 글 가져오기 — --text-file 이 먼저
  if [ -n "$TEXTFILE" ] && [ -r "$TEXTFILE" ]; then cat "$TEXTFILE" 2>/dev/null; else printf '%s' "$TEXT"; fi
}

case "$sub" in
  show)
    [ -n "$CMD" ] && [ -r "$LIST" ] || exit 0
    [ "${GUIDE_INJECT_OFF:-}" = 1 ] && exit 0
    role_of
    note=""
    frags="$(fragments <<< "$CMD" 2>/dev/null)" || exit 0
    # 판정은 awk 한 번(#704) — 조각마다 목록 줄마다 grep 을 띄우지 않는다. 맞은 줄만 조각 순서 · 목록 순서대로 뽑고(조각이 바뀌면 \001 한 줄), 동작 처리는 아래 셸이 그대로 한다.
    matched=""
    if [ "${GUIDE_INJECT_SLOW:-}" != 1 ]; then
      matched="$(printf '%s\n' "$frags" | awk '
        BEGIN { if (!("a b" ~ /\yb/)) { print "\002"; exit } }   # GNU awk 가 아니면(\y 를 모름) 신호만 — 아래에서 예전 판정으로
        FNR == NR { sub(/\r$/, ""); if ($0 == "" || $0 ~ /^[#@]/) next
                    i = index($0, " :: "); if (i == 0) next
                    n++; raw[n] = $0; p = substr($0, 1, i - 1); gsub(/\\b/, "\\y", p); re[n] = "^((bash|sh) +)?([^ ]*/)?(" p ")"; next }
        $0 == "" { next }
        { print "\001"; for (k = 1; k <= n; k++) if ($0 ~ re[k]) print raw[k] }
      ' "$LIST" - 2>/dev/null)" || matched=$'\002'
    else matched=$'\002'; fi
    if [ "${matched:0:1}" = $'\002' ]; then   # 느린 길(예전 판정) — 조각마다 목록 줄마다 grep. 막을 명령이 조용히 통과하지 않게 한다
      matched=""
      while IFS= read -r frag; do
        [ -n "$frag" ] || continue
        matched+=$'\001\n'
        while IFS= read -r line || [ -n "$line" ]; do
          line="${line%$'\r'}"
          case "$line" in ''|'#'*|'@'*) continue ;; esac
          pat="${line%% :: *}"; [ "${line#* :: }" != "$line" ] || continue
          grep -Eq -- "^((bash|sh) +)?([^ ]*/)?($pat)" <<< "$frag" 2>/dev/null && matched+="$line"$'\n'
        done < "$LIST"
      done <<< "$frags"
    fi
    skip=0 shown=0   # shown: 이 조각에서 이미 본 절의 show 줄을 만남 — 뒤 note · block 줄은 보되 다른 show 줄은 겹쳐 뜨지 않게(#1049)
    while IFS= read -r line || [ -n "$line" ]; do
      if [ "$line" = $'\001' ]; then skip=0 shown=0; continue; fi
      [ "$skip" = 0 ] || continue
      line="${line%$'\r'}"
      rest="${line#* :: }"
      act="${rest%% :: *}"
        case "$act" in
          block|note|pass|need:*|record:*)   # 동작 줄 — 패턴 :: 동작 :: 역할 :: 대신 안내 :: 근거
            r2="${rest#* :: }"; who="${r2%% :: *}"; alt=""; why=""
            if [ "$r2" != "$who" ]; then r3="${r2#* :: }"; alt="${r3%% :: *}"; [ "$r3" = "$alt" ] || why="${r3#* :: }"; fi
            [ "$who" = all ] || [ "$who" = "$ROLE" ] || continue
            case "$act" in
              record:*) sf="$(state_file)" && printf 'rec:%s\n' "${act#record:}" >> "$sf" 2>/dev/null; continue ;;
              pass) skip=1; continue ;;
              note) [ -n "$note" ] || note="[note] $alt (근거: $why)"; skip=1; continue ;;
              need:*)
                sf="$(state_file)" || { skip=1; continue; }
                grep -qxF -- "rec:${act#need:}" "$sf" 2>/dev/null && { skip=1; continue; } ;;
            esac
            ilog "block ${line%% :: *}" 막음 "$alt"
            echo "[block] $alt"
            echo "근거: $why"
            if [ "${act#need:}" != "$act" ]; then echo "먼저 필요한 일($(printf '%s' "${act#need:}")) 기록이 이 세션에 없다."; fi
            echo "막힘을 푸는 것은 사람만 한다 — 다른 길로 피하지 않고 막힌 명령을 보고한다."
            if [ "$ROLE_BY" = rec ] && [ "$who" = issue ]; then echo "이 세션을 #$R_N 이슈 세션으로 본 기록: $(role_file) — 잘못 본 것이면 사람이 터미널에서 이 파일을 지운다."; fi
            exit 2 ;;
          *)   # 지침 절 보이기(#560) — 패턴 :: 파일 :: 절 :: 역할
            file="$act"; rest="${rest#* :: }"
            sec="${rest%% :: *}"; who="${rest#* :: }"
            [ "$who" = all ] || [ "$who" = "$ROLE" ] || continue
            [ "$shown" = 0 ] || continue
            sf="$(state_file)" || { skip=1; continue; }
            key="$file#$sec"
            ! grep -qxF -- "$key" "$sf" 2>/dev/null || { shown=1; continue; }
            body="$(cut_section "$file" "$sec")"
            [ -n "$body" ] || { skip=1; continue; }
            printf '%s\n' "$key" >> "$sf" 2>/dev/null || { skip=1; continue; }
            grep -qxF -- "$key" "$sf" 2>/dev/null || { skip=1; continue; }
            ilog "show $key" "확인 필요" "처음 보는 절을 보임"
            echo "[show] 지침 $sec (명령을 실행하기 직전에 볼 절 · 이 세션에서 한 번만 · 다시 실행하면 통과) — 원문 $file"
            printf '%s\n' "$body" | trim_text "$file $sec"
            exit 10 ;;
        esac
    done <<< "$matched"
    [ -n "$note" ] && { echo "$note"; exit 11; }
    exit 0 ;;
  msg-in|msg-out)
    [ "${GUIDE_INJECT_OFF:-}" = 1 ] && exit 0
    [ "$sub" != msg-in ] || role_mark
    role_of
    [ "$sub" = msg-in ] && [ -n "$SESSION" ] && { tf="$(turn_file)" && : > "$tf" 2>/dev/null; }   # 이 턴은 메시지로 시작했다 (#919)
    at_line "@$sub" && [ -n "$A_ALT" ] || exit 0
    echo "[note] $A_ALT${A_WHY:+ (근거: $A_WHY)}"
    exit 11 ;;
  turn-human)
    [ -n "$SESSION" ] || exit 0
    tf="$(turn_file)" && rm -f "$tf" 2>/dev/null
    [ "${GUIDE_INJECT_OFF:-}" = 1 ] || role_mark   # 첫 지시가 세션 간 메시지가 아니라 프롬프트로 온 때 (#1385) — 기록 지우기 뒤에
    exit 0 ;;
  open-check)
    [ "${GUIDE_INJECT_OFF:-}" = 1 ] && exit 0
    [ -n "$SESSION" ] || exit 0
    tf="$(turn_file)" && [ -e "$tf" ] || exit 0
    role_of
    at_line "@open-block" && [ -n "$A_ALT" ] || exit 0
    ilog "세션 열기 검사" 막음 "메시지로 시작한 턴에서 열기 시도"
    echo "[block] $A_ALT"
    [ -z "$A_WHY" ] || echo "근거: $A_WHY"
    echo "막힘을 푸는 것은 사람만 한다 — 다른 길로 피하지 않고 사람의 다음 메시지(「열어」)를 기다린다."
    exit 2 ;;
  send-check|ask-check)
    [ "${GUIDE_INJECT_OFF:-}" = 1 ] && exit 0
    role_of
    txt="$(text_in)" || exit 0
    [ -n "$txt" ] || exit 0
    if [ "$sub" = send-check ]; then
      at_line "@report-shape" && words_all "$txt" "$A_WORDS" || exit 0   # 보고 모양이 아니면 통과
      at_line "@report-need" && [ -n "$A_WORDS" ] || exit 0
      words_all "$txt" "$A_WORDS" && exit 0
      missing=""
      while IFS= read -r w; do [ -n "$w" ] && ! grep -qF -- "$w" <<< "$txt" && missing="$missing 「$w」"; done <<< "${A_WORDS// · /$'\n'}"
      ilog "보고 칸 검사" 막음 "보고에 빠진 칸:$missing"
      echo "[block] $A_ALT — 빠진 칸:$missing"
    else
      at_line "@ask-block" && words_all "$txt" "$A_WORDS" || exit 0
      ilog "질문 창 검사" 막음 "$A_ALT"
      echo "[block] $A_ALT"
    fi
    [ -z "$A_WHY" ] || echo "근거: $A_WHY"
    echo "막힘을 푸는 것은 사람만 한다 — 다른 길로 피하지 않고 글을 고쳐 다시 보낸다."
    exit 2 ;;
  reset)
    [ -n "$SESSION" ] || exit 0
    if sf="$(state_file)"; then   # 본 절 기록만 지운다 — 선행 기록(rec:)은 남긴다
      keep="$(grep '^rec:' "$sf" 2>/dev/null)"; rm -f "$sf" 2>/dev/null
      [ -z "$keep" ] || printf '%s\n' "$keep" > "$sf" 2>/dev/null
    fi
    [ -r "$LIST" ] || exit 0
    role_of
    n="$(issue_no)"
    while IFS= read -r line || [ -n "$line" ]; do
      line="${line%$'\r'}"
      case "$line" in '@compact :: '*) ;; *) continue ;; esac
      rest="${line#@compact :: }"; who="${rest%% :: *}"; files="${rest#* :: }"
      [ "$who" = "$ROLE" ] || continue
      [ -z "$n" ] || files="${files//<번호>/$n}"
      # 첫 지시 파일이 없는 세션(start.sh 로 열지 않은 핫픽스 작업 폴더 등 · #1291)에는 없는 파일을 가리키지 않고 읽을 지침을 바로 안내한다 — 첫 지시 파일은 작업 폴더 자리(작업 폴더의 위)에 있다
      fdir="$ROOT/.."; [ "$ROLE_BY" != rec ] || fdir="${R_PATH%[/\\]*}"   # 원래 레포 폴더에 남은 이슈 세션은 기록의 지시 파일 자리(#1385)
      if [ "$ROLE" = issue ] && [ -n "$n" ] && [ ! -e "$fdir/first-$n.txt" ]; then files="docs/ai-work-guide.md · docs/guide/issue-session.md (첫 지시 파일 first-$n.txt 없음)"; fi
      echo "대화가 압축됐다 — 지침을 다시 읽고 일을 잇는다(AGENTS 17): $files"
      break
    done < "$LIST"
    exit 0 ;;
  check)
    bad=0
    [ -r "$LIST" ] || { echo "목록을 읽을 수 없음: $LIST"; exit 1; }
    while IFS= read -r line || [ -n "$line" ]; do
      line="${line%$'\r'}"
      case "$line" in
        ''|'#'*|'@compact :: '*) continue ;;
        '@msg-in :: '*|'@msg-out :: '*|'@report-shape :: '*|'@report-need :: '*|'@ask-block :: '*|'@open-block :: '*)
          rest="${line#* :: }"; who="${rest%% :: *}"; r2="${rest#* :: }"; words="${r2%% :: *}"; r3="${r2#* :: }"; alt="${r3%% :: *}"; why=""; [ "$r3" = "$alt" ] || why="${r3#* :: }"
          case "$who" in all|origin|issue) ;; *) echo "역할 칸 오류: $line"; bad=$((bad+1)) ;; esac
          case "${line%% :: *}" in @report-*|@ask-block) [ -n "$words" ] && [ "$words" != "-" ] || { echo "낱말 칸 없음: $line"; bad=$((bad+1)); } ;; esac
          if [ -z "$alt" ] || [ -z "$why" ]; then echo "안내 · 근거 칸 없음: $line"; bad=$((bad+1))
          elif [ ! -f "$ROOT/${why%% *}" ]; then echo "없는 근거 파일: ${why%% *}  ← $line"; bad=$((bad+1)); fi
          continue ;;
        '@'*) continue ;;
      esac
      pat="${line%% :: *}"; rest="${line#* :: }"; act="${rest%% :: *}"
      if [ "$rest" = "$line" ]; then echo "줄 모양 오류: $line"; bad=$((bad+1)); continue; fi
      case "$act" in
        block|note|pass|need:?*|record:?*)
          r2="${rest#* :: }"; who="${r2%% :: *}"; alt=""; why=""
          if [ "$r2" != "$who" ]; then r3="${r2#* :: }"; alt="${r3%% :: *}"; [ "$r3" = "$alt" ] || why="${r3#* :: }"; fi
          case "$who" in all|origin|issue) ;; *) echo "역할 칸 오류: $line"; bad=$((bad+1)) ;; esac
          case "$act" in
            block|note|need:*)
              if [ -z "$alt" ] || [ -z "$why" ]; then echo "안내 · 근거 칸 없음: $line"; bad=$((bad+1))
              elif [ ! -f "$ROOT/${why%% *}" ]; then echo "없는 근거 파일: ${why%% *}  ← $line"; bad=$((bad+1)); fi ;;
          esac ;;
        *)
          file="$act"; rest="${rest#* :: }"; sec="${rest%% :: *}"; who="${rest#* :: }"
          case "$who" in all|origin|issue) ;; *) echo "역할 칸 오류: $line"; bad=$((bad+1)) ;; esac
          if [ -z "$(cut_section "$file" "$sec")" ]; then echo "없는 절: $file $sec  ← $line"; bad=$((bad+1)); fi ;;
      esac
    done < "$LIST"
    [ "$bad" = 0 ] && { echo "목록 점검: 이상 없음"; exit 0; }
    echo "목록 점검: ${bad}건 — 고치기 전까지 그 줄은 지침 없이 통과한다"; exit 1 ;;
  -h|--help|'') sed -n '2,31p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) exit 0 ;;
esac
