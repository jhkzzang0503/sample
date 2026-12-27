#!/usr/bin/env bash
# 혼입 검사 — PR 머지 전에 이슈 브랜치에 다른 이슈 · dev · qa 커밋이 섞이지 않았는지 본다.
# 형상관리 AI 작업 지침(docs/ai-work-guide.md) 4장의 ①~⑥을 그대로 실행한다.
#
#   bash scripts/check-mix.sh <이슈 브랜치> <이슈 번호>                           이슈 브랜치 PR (4.1)
#   bash scripts/check-mix.sh <이슈 브랜치> <이슈 번호> --temp <임시 브랜치> --target <dev|qa>
#                                                                                   임시 브랜치 PR (4.2)
#   --base <기준>   ①~③의 기준 (기본 origin/prod · 핫픽스는 분기한 PROD- 태그)
#   예) bash scripts/check-mix.sh issue/81-save-error 81
#       bash scripts/check-mix.sh issue/81-save-error 81 --temp conflict/81-qa --target qa
#       bash scripts/check-mix.sh hotfix/90-login-fail 90 --base PROD-20261204-01 --temp conflict/90-qa --target qa
#
# 브랜치는 origin 기준으로 본다 (push 된 것만 · 시작할 때 git fetch). NO_FETCH=1 이면 fetch 생략.
# 출력 마지막 줄은 PR 본문에 붙일 「혼입 검사: …」 한 줄 (지침 4장).
# 종료 코드: 0 통과 · 1 실패(머지하지 않음) · 2 인자 · git 오류
# 종류: 검사
set -euo pipefail

die()  { printf 'ERROR: %s\n' "$1" >&2; exit 2; }
# WSL 에서 실행하면 git 로그인 · 경로가 달라 엉뚱한 결과가 난다 → 멈춤 (Git Bash 로 실행)
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  die "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요 — Git Bash 창에서 실행하거나, PowerShell · cmd 는 PATH 맨 앞에 C:\\Program Files\\Git\\bin 추가(README 「Windows 에서 실행」) 또는 scripts\\sh 사용"
fi
usage() { sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; }

ARGV=("$@")   # 복사본에서 돌릴 때 같은 인자로 (#1404)
B="" N="" BASE="origin/prod" T="" TGT=""
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --base)   [ $# -ge 2 ] || die "--base 뒤에 기준을 적으세요"; BASE="$2"; shift 2 ;;
    --temp)   [ $# -ge 2 ] || die "--temp 뒤에 임시 브랜치를 적으세요"; T="${2#origin/}"; shift 2 ;;
    --target) [ $# -ge 2 ] || die "--target 뒤에 dev 또는 qa 를 적으세요"; TGT="${2#origin/}"; shift 2 ;;
    -*) die "알 수 없는 옵션: $1 (-h 로 사용법)" ;;
    *) if [ -z "$B" ]; then B="${1#origin/}"; elif [ -z "$N" ]; then N="$1"; else die "인자가 너무 많습니다: $1"; fi; shift ;;
  esac
done
[ -n "$B" ] && [ -n "$N" ] || { usage; die "이슈 브랜치와 이슈 번호가 필요합니다"; }
[[ "$N" =~ ^[0-9]+$ ]] || die "이슈 번호는 숫자만: $N"
if [ -n "$T$TGT" ]; then
  [ -n "$T" ] && [ -n "$TGT" ] || die "--temp 와 --target 은 같이 적습니다"
  case "$TGT" in dev|qa) ;; *) die "--target 은 dev 또는 qa: $TGT" ;; esac
fi

git rev-parse --git-dir >/dev/null 2>&1 || die "git 레포 안에서 실행하세요"
git remote get-url origin >/dev/null 2>&1 || die "origin 원격이 없습니다"
if [ "${NO_FETCH:-}" != 1 ]; then
  git fetch --quiet --prune origin || die "git fetch 실패 (GitHub 연결 확인)"
  # 태그는 따로 — 로컬에만 있는 다른 태그 하나 때문에 멈추지 않게 (기준 태그는 아래에서 확인)
  git fetch --quiet --tags origin 2>/dev/null || printf '주의: 일부 태그를 받지 못했습니다 (로컬 태그가 origin 과 다름)
' >&2
fi
# WSL 디스크의 복사본에서 돌리기 (#1404 · wsl-run.sh) — 판정은 origin 에 올라간 것만 보므로 옮긴다. 기준이 origin · 릴리스 태그가 아니면(로컬에만 있을 수 있음) 지금처럼.
# 위의 받기는 옮기기 전에 지금처럼 이 레포에 한다 — 부른 쪽(pr.sh 의 충돌 사전 확인 · 선행 확인 등)이 이 레포의 origin/… 을 이어 읽기 때문이다.
# 못 옮기면 까닭 한 줄 뒤 아래로 이어진다(Git Bash). 복사본은 실행기가 방금 받았으므로 안쪽은 다시 받지 않는다. 기준이 태그면 복사본의 그 태그가 이 레포와 같을 때만.
if [ -f "$(dirname "$0")/wsl-run.sh" ]; then
  _tg="" _go=0
  case "$BASE" in
    origin/*) _go=1 ;;
    PROD-[0-9]*|QAS-[0-9]*) _tg="$(git rev-parse --verify --quiet "refs/tags/$BASE^{commit}" 2>/dev/null || true)"; [ -z "$_tg" ] || _go=1 ;;
  esac
  if [ "$_go" = 1 ]; then
    # shellcheck disable=SC1091
    . "$(dirname "$0")/wsl-run.sh"
    WSL_COPY_ENV=(NO_FETCH=1); WSL_COPY_NEED="$(git rev-parse --verify --quiet "origin/$B^{commit}" 2>/dev/null || true)"
    [ -z "$_tg" ] || { WSL_COPY_TAGS=must; WSL_COPY_TAG="$BASE=$_tg"; }
    wsl_copy_dispatch "$0" ${ARGV[@]+"${ARGV[@]}"} || :
  fi
fi
. "$(dirname "$0")/gh-lib.sh" || die "GitHub 준비 실패"

ref_ok() { git rev-parse --verify --quiet "$1^{commit}" >/dev/null; }
ref_ok "$BASE"          || die "기준을 찾을 수 없습니다: $BASE"
ref_ok "origin/$B"      || die "origin 에 이슈 브랜치가 없습니다: $B (push 했는지 확인)"
[ -z "$T" ] || ref_ok "origin/$T"   || die "origin 에 임시 브랜치가 없습니다: $T"
[ -z "$T" ] || ref_ok "origin/$TGT" || die "origin 에 대상 브랜치가 없습니다: $TGT"

FAIL=0
bad() { printf '  ✗ %s\n' "$1"; FAIL=1; }
ok()  { printf '  ✓ %s\n' "$1"; }

echo "[혼입 검사] 이슈 브랜치 origin/$B · #$N · 기준 $BASE"

# ①~③ 판정 — 이어 쌓기(#1141)로 허용한 선행 브랜치 끝(EX)은 기준처럼 취급한다. 처음에는 EX 가 비어 있어 지금과 같다
EX=() ; TIPS=()
mixeval() {
  # ① 머지가 아닌 커밋은 전부 이 이슈 번호 (#81 이 #810 과 섞이지 않게 숫자 경계)
  # 판정에 쓰는 git 이 실패하면 빈 출력을 「문제 없음」으로 읽지 않고 git 오류(2)로 끝낸다(#1236)
  L1="$(git log --format='%h %s' --no-merges "origin/$B" "^$BASE" "${EX[@]}")" || die "커밋 목록을 읽지 못했습니다(git 오류): origin/$B"
  O1="$(printf '%s\n' "$L1" | { grep -vE "#$N([^0-9]|$)" || true; })"
  C1=0; [ -z "$O1" ] || C1="$(printf '%s\n' "$O1" | wc -l | tr -d ' ')"
  # ② 머지 커밋은 기준(이어 쌓기면 허용한 선행 끝도)을 받아 온 것만
  O2=""
  M2="$(git log --merges --format='%H %P' "origin/$B" "^$BASE" "${EX[@]}")" || die "머지 목록을 읽지 못했습니다(git 오류): origin/$B"
  while read -r c p1 p2 rest; do
    [ -n "${c:-}" ] || continue
    arc=0; anc_in "$p2" "$BASE" "${TIPS[@]}" || arc=$?
    [ "$arc" != 2 ] || die "머지의 부모를 받은 커밋 관계에서 찾지 못했습니다(git 오류): origin/$B"
    if [ -n "${rest:-}" ] || [ "$arc" != 0 ]; then O2="$O2$(git log -1 --format='%h %s' "$c")"$'\n'; fi
  done <<< "$M2"
  O2="${O2%$'\n'}"
  C2=0; [ -z "$O2" ] || C2="$(printf '%s\n' "$O2" | wc -l | tr -d ' ')"
  # ③ 시작점 — 첫 커밋의 부모가 기준(또는 허용한 선행 끝) 안 · 선행을 받은 머지는 첫째 부모로 건너 본다(#1160 · gh-lib.sh stack_start_ok)
  # 목록을 다 받은 뒤 첫 줄 — 「| head -1」 은 git 이 SIGPIPE(141)로 멈춤 (#469). 「-n 1」 은 --reverse 보다 먼저 적용돼 쓰지 않음
  RL="$(git rev-list --reverse --no-merges "origin/$B" "^$BASE" "${EX[@]}")" || die "시작점을 읽지 못했습니다(git 오류): origin/$B"
  F="${RL%%$'\n'*}"
  if [ -z "$F" ]; then R3="커밋 없음"
  elif stack_start_ok "$F^" "$BASE" "${TIPS[@]}"; then R3="OK"
  else R3="기준 밖"; fi
}
# 조상 · 시작점 판정은 받은 커밋 관계(gh-lib.sh)에서 한다 — 검사할 브랜치 끝을 먼저 받는다(이슈 브랜치가 아닌 핫픽스 · 임시 브랜치도). 못 받으면 통과로 읽지 않고 멈춘다(#1246)
stack_load_branch "$BASE" "origin/$B" || die "커밋 관계를 읽지 못했습니다(git 오류): origin/$B · 기준 $BASE"
mixeval
STACKLINE=""
if [ "$C1" != 0 ] || [ "$C2" != 0 ] || [ "$R3" != OK ]; then
  # 이어 쌓기 (#1141) — 본문 「선행: #n」 의 이슈 브랜치만 허용. 다른 이슈 커밋 · 기준 밖 머지가 나올 때만 본문을 읽는다(선행이 없는 이슈는 지금과 같은 결과)
  if true; then   # (선행을 읽지 못하면 아래 *) 에서 실패로 보임)
    src=0; stack_allow "$N" "$BASE" "origin/$B" || src=$?
    case "$src" in
      0) if [ -n "$STACK_TIPS" ]; then
           read -r -a TIPS <<< "$STACK_TIPS"; for t in "${TIPS[@]}"; do EX+=("^$t"); done
           mixeval; STACKLINE="이어 쌓기 허용 $STACK_INFO"
         fi ;;
      3) ;;
      *) STACKLINE="이어 쌓기 확인 실패: $STACK_ERR" ;;
    esac
  fi
fi
if [ -n "$STACKLINE" ]; then
  case "$STACKLINE" in "이어 쌓기 허용"*) printf '  ✓ %s (선행 브랜치 커밋은 ①~③ 에서 허용 — 선행마다 같은 검사를 통과)\n' "$STACKLINE" ;; *) bad "$STACKLINE" ;; esac
fi
if [ "$C1" = 0 ]; then ok "① 다른 이슈 커밋 0건"; else bad "① 다른 이슈 커밋 ${C1}건"; printf '%s\n' "$O1" | sed 's/^/      /'; fi
if [ "$C2" = 0 ]; then ok "② 기준이 아닌 머지 0건"; else bad "② 기준이 아닌 머지 ${C2}건 (dev · qa 를 머지했는지 확인)"; printf '%s\n' "$O2" | sed 's/^/      /'; fi
case "$R3" in OK) ok "③ 시작점 OK" ;; 커밋\ 없음) bad "③ 이 이슈의 커밋이 없습니다 — PR 하지 않고 보고" ;; *) bad "③ 시작점이 기준 밖 (dev · qa 에서 분기했는지 확인)" ;; esac

# ④ 바뀐 파일 — 판단은 사람이 (목록을 보고에 붙임) · 이어 쌓기면 이 이슈의 커밋이 바꾼 파일 + 선행을 받은 머지 커밋이 자동 머지와 다르게 만든 파일(앞 이슈의 변경은 뺌)
MERGEF=""; NM=0
if [ "${#EX[@]}" = 0 ]; then
  FILES="$(git diff --name-only "$BASE...origin/$B")" || die "바뀐 파일 목록을 읽지 못했습니다(git 오류): origin/$B"
else
  FILES="$(stack_commit_files "origin/$B" "$BASE" "${TIPS[@]}")" || die "이 이슈가 바꾼 파일 목록을 읽지 못했습니다(git 오류): origin/$B"
  MERGEF="$(stack_merge_files "origin/$B" "$BASE" "${TIPS[@]}")" || die "선행을 받은 머지의 파일 목록을 읽지 못했습니다(git 오류): origin/$B"
  [ -z "$MERGEF" ] || FILES="$(printf '%s\n%s\n' "$FILES" "$MERGEF" | sed '/^$/d' | sort -u)"
  [ -z "$MERGEF" ] || NM="$(printf '%s\n' "$MERGEF" | wc -l | tr -d ' ')"
fi
NF=0; [ -z "$FILES" ] || NF="$(printf '%s\n' "$FILES" | wc -l | tr -d ' ')"
if [ "${#EX[@]}" = 0 ]; then
  echo "  ④ 바뀐 파일 ${NF}개 — 이슈 내용과 맞는지 확인:"
  git diff --stat "$BASE...origin/$B" | sed 's/^/      /'
else
  echo "  ④ 이 이슈가 바꾼 파일 ${NF}개 (앞 이슈 변경은 뺌) — 이슈 내용과 맞는지 확인:"
  printf '%s\n' "$FILES" | sed 's/^/      /'
  if [ "$NM" != 0 ]; then
    printf '  🟡 확인 ④ 선행을 받은 머지 커밋이 자동 머지와 다르게 만든 파일 %s건 — 충돌 해결이면 직접 확인:\n' "$NM"
    printf '      %s\n' $MERGEF
  fi
fi

SUMMARY="이슈 브랜치 ① ${C1}건 · ② ${C2}건 · ③ ${R3} · 변경 파일 ${NF}개"
[ "${STACKLINE#이어 쌓기 허용}" = "$STACKLINE" ] || SUMMARY="$SUMMARY · $STACKLINE"
[ "$NM" = 0 ] || SUMMARY="$SUMMARY · 선행 머지 ${NM}(🟡 확인: $(printf '%s, ' $MERGEF | sed 's/, $//'))"

# ⑤ 임시 브랜치 (4.2)
if [ -n "$T" ]; then
  echo "[혼입 검사] 임시 브랜치 origin/$T → $TGT"
  R51="X"; R52="?"; R53="-"
  if git merge-base --is-ancestor "origin/$B" "origin/$T"; then R51="OK"; ok "⑤-1 임시 브랜치가 이슈 브랜치 전체를 담음"
  else bad "⑤-1 이슈 브랜치가 임시 브랜치를 만든 뒤 바뀜 — 임시 브랜치를 다시 만든다"; fi

  X="$(git rev-list "origin/$T" "^origin/$B" "^origin/$TGT")"
  R52=0; [ -z "$X" ] || R52="$(printf '%s\n' "$X" | wc -l | tr -d ' ')"
  if [ "$R52" = 1 ]; then ok "⑤-2 따로 들어간 커밋은 머지 1건"
  else bad "⑤-2 이슈 · 대상 브랜치에 없는 커밋 ${R52}건 (1이어야 함) — 충돌은 머지 커밋 안에서만 풀고 임시 브랜치를 다시 만든다"
    [ -z "$X" ] || git log --no-walk --format='%h %s' $X | sed 's/^/      /'
  fi

  if [ "$R52" = 1 ]; then
    BT="$(git rev-parse "origin/$B")"
    R53="$(for q in $(git log -1 --format='%P' "$X"); do
             if [ "$q" = "$BT" ]; then echo B
             elif git merge-base --is-ancestor "$q" "origin/$TGT"; then echo T; else echo X; fi
           done | sort | tr '\n' ' ' | sed 's/ $//')"
    if [ "$R53" = "B T" ]; then ok "⑤-3 머지의 두 부모: 이슈 브랜치 끝 · 대상 브랜치 안"
    else bad "⑤-3 머지의 부모가 「B T」가 아님 ($R53)"; fi
  fi
  # ⑤-4 머지 커밋 안의 새 내용 — 두 부모를 다시 자동 머지한 결과와 비교. 충돌이 없던 파일이 다르면 「확인」(🟡 알림 · 목록 · 실패 아님) · 충돌 파일의 해결 내용은 판정하지 않고 목록만
  R54="-"
  if [ "$R53" = "B T" ]; then
    read -r P1 P2 <<< "$(git log -1 --format='%P' "$X")"
    MT="$(mktemp)" || die "임시 파일을 만들지 못했습니다"
    DF="$(mktemp)" || die "임시 파일을 만들지 못했습니다"
    rc=0; git merge-tree --write-tree --name-only --no-messages -z "$P1" "$P2" > "$MT" || rc=$?
    [ "$rc" -le 1 ] || die "머지를 다시 계산하지 못했습니다: $X"
    declare -A CONFL=()
    CL=(); NEW=()
    { IFS= read -r -d '' TREE
      while IFS= read -r -d '' f; do [ -n "${CONFL["$f"]:-}" ] || CL+=("$f"); CONFL["$f"]=1; done
    } < "$MT"
    git diff --no-renames --name-only -z "$TREE" "$X" > "$DF" || die "머지 커밋을 비교하지 못했습니다: $X"
    while IFS= read -r -d '' f; do [ -n "${CONFL["$f"]:-}" ] || NEW+=("$f"); done < "$DF"
    rm -f "$MT" "$DF"
    R54="${#NEW[@]}"
    if [ "$R54" = 0 ]; then ok "⑤-4 머지 커밋에 충돌 밖의 새 내용 0건"
    else printf '  🟡 확인 ⑤-4 머지 커밋에 충돌이 없던 파일이 바뀜 %s건 — 해결에 필요한 수정인지 직접 확인 (아니면 conflict-merge.sh --remake 로 다시)\n' "$R54"
      printf '      %s\n' "${NEW[@]}"
    fi
    if [ "${#CL[@]}" -gt 0 ]; then
      echo "  ⑤ 충돌을 푼 파일 ${#CL[@]}개 — 해결 내용은 검사하지 않음, 직접 확인:"
      printf '      %s\n' "${CL[@]}"
    fi
  fi
  SUMMARY="$SUMMARY / 임시 브랜치 ⑤ ${R51} · ${R52} · ${R53} · 새 내용 ${R54}"
  # 파일 이름까지 마지막 줄에 — 승인 카드(review.sh)는 PR 본문의 이 줄만 읽는다
  case "$R54" in -|0) ;; *) NL="$(printf '%s, ' "${NEW[@]}")"; SUMMARY="$SUMMARY(🟡 확인: ${NL%, })" ;; esac
fi

# ⑥ 서명 줄 — 이 PR 이 들여오는 커밋(이슈 브랜치 · 임시 브랜치의 머지 포함)의 메시지에
#    AI 도구 기본 서명 줄(공동 작성자 트레일러 · 생성 도구 표시 줄 · 🤖 줄)이 없어야 한다 (지침 1장 13).
#    기준(prod · 분기 태그)에 이미 있는 커밋은 보지 않는다 — 이 PR 이 새로 들여오는 커밋만.
# 규칙은 gh-lib.sh 한 곳(GH_SIGRE) — 작업 폴더의 commit-msg 훅과 같다(#343)
SIGRE="$GH_SIGRE"
SIGC="$(git rev-list "origin/$B" "^$BASE" "${EX[@]}")" || die "커밋 목록을 읽지 못했습니다(git 오류): origin/$B"
if [ -n "$T" ]; then SIG2="$(git rev-list "origin/$T" "^origin/$B" "^origin/$TGT")" || die "임시 브랜치 커밋 목록을 읽지 못했습니다(git 오류): origin/$T"; SIGC="$SIGC $SIG2"; fi
O6=""
for c in $SIGC; do
  # 메시지를 다 받은 뒤 찾는다 — 파이프로 넘기면 SIGPIPE 로 서명 줄을 놓침 (#469)
  MSG="$(git log -1 --format=%B "$c")" || die "커밋 메시지를 읽지 못했습니다: $c"
  if grep -qiE "$SIGRE" <<< "$MSG"; then O6="$O6$(git log -1 --format='%h %s' "$c")"$'\n'; fi
done
O6="${O6%$'\n'}"
C6=0; [ -z "$O6" ] || C6="$(printf '%s\n' "$O6" | wc -l | tr -d ' ')"
if [ "$C6" = 0 ]; then ok "⑥ 서명 줄 0건"
else bad "⑥ 서명 줄(공동 작성자 · 생성 도구 표시) 있는 커밋 ${C6}건 — 메시지에서 빼고 커밋을 다시 만든다(push 된 커밋은 고치지 않고 새 브랜치로 · 지침 1장 4)"; printf '%s\n' "$O6" | sed 's/^/      /'; fi
SUMMARY="$SUMMARY · ⑥ 서명 ${C6}건"

echo
if [ "$FAIL" = 0 ]; then echo "혼입 검사: 통과 ($SUMMARY)"; exit 0
else echo "혼입 검사: 실패 ($SUMMARY) — 머지하지 않고 보고"; exit 1; fi
