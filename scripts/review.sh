#!/usr/bin/env bash
# PR 브리핑 · 승인 — 릴리스 담당용. qa · prod 로 올라온 열린 PR 을 모아 보여 주고, 고른 것만 승인(· 머지)한다.
# AI 작업 지침(docs/ai-work-guide.md) 3.10. 사람이 「PR 브리핑해」 → AI 가 list 로 브리핑 → 대상별 체크 목록으로 고르게 함
#   → 사람이 PR 마다 승인 · 머지 / 취소 / 보류 중 고르고 사유를 적음 → 그대로 실행. AI 가 스스로 고르지 않는다.
#
#   bash scripts/review.sh brief [qa|prod]               **브리핑 표 (고정 형식) — AI 는 출력을 그대로 보여 준다** (바꾸지 않음)
#   bash scripts/review.sh brief --dialog [questions|schema]   선택 창 정의 — 쓰는 AI 도구 형식으로 골라 그대로 넘긴다
#        questions: {questions:[{header, options:[{label, preview}]}]} (탭 · 미리보기 · 메모) · 창 하나 = 한 줄 · PR 4개까지
#        schema   : {message, requestedSchema:{properties:{<대상>_<이슈 번호>: enum + 카드(description), <대상>_<이슈 번호>_reason}}} · 대상 하나 = 한 줄
#   bash scripts/review.sh list [qa|prod]                 열린 PR 브리핑 (기본: qa · prod 둘 다) — 바꾸지 않음
#   bash scripts/review.sh show <PR 번호> [<번호> …]      브리핑 재료 — PR · 연결 이슈 본문 · 바뀐 파일 · 변경 내용 (바꾸지 않음)
#   bash scripts/review.sh approve <qa|prod> <이슈 번호> [<번호> …]   승인 (자기 PR 은 GitHub 이 승인을 막음 → 댓글로 기록)
#   bash scripts/review.sh reject <qa|prod> <이슈 번호> [<번호> …] --reason "사유"   취소 — PR 닫기 · 사유 댓글 (이슈 브랜치는 남김)
#   bash scripts/review.sh hold <qa|prod> <이슈 번호> [<번호> …] --reason "사유"     보류 — PR 열어 둠 · 사유 댓글 (다음 브리핑에 표시)
#   번호는 **이슈 번호**다 — 스크립트가 「이슈 + 대상」의 열린 PR 을 찾는다(conflict/ PR 이 있으면 그것 · 여럿이면 멈춤). PR 번호를 직접 줄 때만 pr:43
#   --reason    사유 — PR 리뷰 의견 칸(승인 = Approve · 취소 = Request changes · 보류 = Comment)에 남김 · 이슈 댓글에도.
#               자기 PR 은 GitHub 이 리뷰를 막아 PR 댓글로 남김 (approve 는 선택 · reject · hold 는 필수)
#   --merge     승인한 뒤 머지까지 — qa · prod 머지는 이 명령으로만 (Merge commit · 승인 뒤 상태를 다시 읽어 머지 가능일 때만 ·
#               브랜치 삭제: conflict/ · 이슈 → prod 는 켬 · 이슈 댓글). prod 머지 뒤 태그 · Release 는 release.sh PROD
#   --dry-run   GitHub 을 바꾸지 않음 — 할 일만 출력
#   예) bash scripts/review.sh list
#       bash scripts/review.sh approve qa 41 45 --merge --reason "검수 확인"
#
# list 한 줄: 대상 · PR 번호 · 연결 이슈 · 제목 · 작성자 · 작성일 · 머지 가능 · 리뷰 · 혼입 · 보안 · 빌드 결과(본문 줄)
# 브리핑은 list + 건별 show 를 읽고 지침 3.10 형식(PR 마다 표 · 배경 · 변경 · 확인)으로 쓴다.
# SHOW_LINES  show 의 변경 내용 최대 줄 수 (기본 120)
# prod PR 은 승인 = 운영 범위 지정이다 (지침 1장 6). 승인 권한은 실행한 사람의 gh 로그인 권한 — 없으면 GitHub 이 막는다.
# 종료 코드: 0 성공 · 1 승인 · 머지 실패(보고하고 멈춤) · 2 인자 · GitHub 오류
set -uo pipefail
# WSL 에서 실행하면 git 로그인 · 경로가 달라 엉뚱한 결과가 난다 → 멈춤 (Git Bash 로 실행)
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  printf 'ERROR: %s\n' "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요 — Git Bash 창에서 실행하거나, PowerShell · cmd 는 PATH 맨 앞에 C:\\Program Files\\Git\\bin 추가(README 「Windows 에서 실행」) 또는 scripts\\sh 사용" >&2; exit 2
fi

die()  { printf 'ERROR: %s\n' "$1" >&2; exit "${2:-2}"; }
usage() { sed -n '2,29p' "$0" | sed 's/^# \{0,1\}//'; }

CMD="${1:-}"; [ $# -gt 0 ] && shift
TGTS=() NUMS=() MERGE=0 DRY=0 REASON="" DIALOG=0 DFMT=questions
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --merge) MERGE=1; shift ;;
    --dry-run) DRY=1; shift ;;
    --dialog) DIALOG=1; shift; case "${1:-}" in questions|schema) DFMT="$1"; shift ;; esac ;;
    --reason) [ $# -ge 2 ] || die "--reason 뒤에 사유를 적으세요"; REASON="$2"; shift 2 ;;
    qa|prod) TGTS+=("$1"); shift ;;
    pr:[0-9]*) NUMS+=("$1"); shift ;;
    \#[0-9]*|[0-9]*) n="${1#\#}"; [[ "$n" =~ ^[0-9]+$ ]] || die "이슈 번호는 숫자만: $1"; NUMS+=("$n"); shift ;;
    *) die "알 수 없는 인자: $1 (-h 로 사용법)" ;;
  esac
done
case "$CMD" in list|show|brief|approve|reject|hold) ;; -h|--help|"") usage; exit 0 ;; *) die "명령은 list · show · brief · approve · reject · hold: $CMD" ;; esac
case "$CMD" in reject|hold) [ -n "$REASON" ] || die "$CMD 는 사유가 필요합니다 — --reason \"사유\"" ;; esac
[ "${#TGTS[@]}" -gt 0 ] || TGTS=(qa prod)

HERE="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
# shellcheck disable=SC1091
. "$HERE/gh-lib.sh" || die "GitHub 준비 실패"
gh_auth_check || exit 2
case "$CMD" in approve|reject|hold) [ "$DRY" = 1 ] || gh_need_perm maintain "qa · prod PR $CMD(릴리스 담당)" || exit 2 ;; esac
ME="$(gh_ api user --jq .login)" || die "로그인 계정을 읽지 못했습니다"

if [ "$CMD" = list ]; then
  echo "PR 브리핑 — $(date '+%Y-%m-%d %H:%M') · 승인 계정: $ME"
  for t in "${TGTS[@]}"; do
    echo; echo "## → $t"
    rows="$(gh_ pr list --base "$t" --state open --json number,title,author,createdAt,headRefName,body,mergeable,reviewDecision,comments,reviews \
      --jq 'sort_by(.number) | .[] | [ (.number|tostring), .headRefName, .title, .author.login, .createdAt[0:10], .mergeable, .reviewDecision,
                   ((.body // "") | [scan("(?:혼입 검사|보안 검사|빌드 확인): [^\n]*")] | join(" / ")),
                   ([.comments[]?, .reviews[]? | .body | select(startswith("릴리스 담당 보류")) | gsub("\n"; " ")] | last) ]
                 | map(if . == null or . == "" then "-" else . end) | @tsv')" || die "PR 목록을 읽지 못했습니다"
    if [ -z "$rows" ]; then echo "  (열린 PR 없음)"; continue; fi
    printf '%s\n' "$rows" | while IFS=$'\t' read -r num head title author since mg rv checks held; do
      iss="$(printf '%s' "$head" | sed -nE 's#^(issue|hotfix|conflict)/([0-9]+)-.*#\#\2#p')"
      [ -n "$iss" ] || iss="$(printf '%s' "$title" | grep -oE '#[0-9]+' | head -1)"
      printf '  - PR #%s · %s · %s · 작성 %s · %s · 머지 %s · 리뷰 %s\n' "$num" "${iss:-?}" "$title" "$author" "$since" \
        "$([ "$mg" = MERGEABLE ] && echo 가능 || echo "$mg")" "$([ "$rv" = APPROVED ] && echo 승인됨 || echo 아직)"
      [ "$checks" = - ] && checks=""
      [ "$held" = - ] || printf '      ⏸ %s\n' "$held"
      printf '      검사: %s\n' "${checks:-(본문에 검사 결과 없음 — scripts/pr.sh 로 올린 PR 이 아님)}"
    done
  done
  echo; echo "고를 때: 대상(qa · prod)별로 승인할 PR 번호를 고른다 → bash scripts/review.sh approve <번호…> [--merge]"
  exit 0
fi

if [ "$CMD" = show ]; then
  [ "${#NUMS[@]}" -gt 0 ] || die "볼 PR 번호를 적으세요"
  sfail=0
  for n in "${NUMS[@]}"; do
    gh_ pr view "$n" --json number,title,author,createdAt,baseRefName,headRefName,url,body,mergeable,reviewDecision,additions,deletions,files --jq '
      "PR #\(.number) · \(.title)",
      "대상: \(.headRefName) → \(.baseRefName) · 작성 \(.author.login) · \(.createdAt[0:10]) · 머지 \(.mergeable) · 리뷰 \(if (.reviewDecision // "") == "" then "아직" else .reviewDecision end) · +\(.additions) -\(.deletions)",
      "PR: \(.url)",
      "검사: \((.body // "") | [scan("(?:혼입 검사|보안 검사|빌드 확인): [^\n]*")] | join(" / "))",
      "@@files",
      (.files[] | "  \(.path)  +\(.additions) -\(.deletions)")' > "$TMP/pr.txt" || { echo "PR #$n: 읽지 못함" >&2; sfail=1; continue; }
    head="$(sed -n '2s/^대상: \([^ ]*\) .*/\1/p' "$TMP/pr.txt")"; title="$(sed -n '1s/^PR #[0-9]* · //p' "$TMP/pr.txt")"
    iss="$(printf '%s' "$head" | sed -nE 's#^(issue|hotfix|conflict)/([0-9]+)-.*#\2#p')"
    [ -n "$iss" ] || iss="$(printf '%s' "$title" | grep -oE '#[0-9]+' | head -1 | tr -d '#')"
    echo "=================================================================="
    sed '/^@@files$/,$d' "$TMP/pr.txt"
    if [ -n "$iss" ]; then
      echo; echo "--- 이슈 #$iss"
      gh_ issue view "$iss" --json title,url,body --jq '"제목: \(.title)\n주소: \(.url)\n\n\(.body // "(본문 없음)")"' 2>/dev/null || echo "(이슈를 읽지 못함)"
    fi
    echo; echo "--- 바뀐 파일"
    sed '1,/^@@files$/d' "$TMP/pr.txt"
    echo; echo "--- 변경 내용 (앞 ${SHOW_LINES:-120}줄)"
    gh_ pr diff "$n" 2>/dev/null | grep -vE '^(index |diff --git )' | head -n "${SHOW_LINES:-120}"
    echo
  done
  exit "$sfail"
fi

# ---- brief — 브리핑 표 · 선택 창을 고정 형식으로 만든다 (AI 가 다시 쓰지 않는다 · 지침 3.10) ----
if [ "$CMD" = brief ]; then
  export LC_ALL=C.UTF-8   # 한글을 글자 단위로 자르기
  git fetch --quiet origin 2>/dev/null || true
  LASTQ="$(git ls-remote --tags --refs origin 'refs/tags/QAS-*' | sed 's#.*refs/tags/##' | grep -E '^QAS-[0-9]{8}-[0-9]{2}$' | sort | tail -1)"
  [ -z "$LASTQ" ] || git fetch --quiet origin "refs/tags/$LASTQ:refs/tags/$LASTQ" 2>/dev/null || true
  cell() { printf '%s' "$1" | tr '\n\t' '  ' | sed 's/|/\\|/g'; }                     # 표 칸 (| 이스케이프)
  cut1() { local s; s="$(printf '%s' "$1" | tr '\n\t' '  ' | sed 's/  */ /g; s/^ //; s/ $//')"
           [ "${#s}" -le "$2" ] && printf '%s' "$s" || printf '%s…' "${s:0:$2}"; }
  wrapc() {  # wrapc <너비> <텍스트> — 카드용 줄바꿈 (이어지는 줄은 10칸 들여쓰기)
    local w="$1" t; t="$(printf '%s' "$2" | tr '\n\t' '  ' | sed 's/  */ /g; s/^ //; s/ $//')"; local out="" line=""
    for word in $t; do
      if [ -z "$line" ]; then line="$word"; elif [ $(( ${#line} + 1 + ${#word} )) -le "$w" ]; then line="$line $word"
      else out="$out${out:+$'\n'          }$line"; line="$word"; fi
    done
    printf '%s' "$out${out:+${line:+$'\n'          }}$line"
  }
  first1() { printf '%s' "$1" | tr '\n' ' ' | sed -E 's/([.。]|다\.)( |$).*/\1/'; }
  jesc() { local s="$1"; s="${s//\\/\\\\}"; s="${s//\"/\\\"}"; s="${s//$'\t'/ }"; s="${s//$'\r'/}"; s="${s//$'\n'/\\n}"; printf '%s' "$s"; }
  : > "$TMP/md"; : > "$TMP/dlg"; : > "$TMP/dlg-schema"; cnt_all=0; cnt_fail=0; cnt_warn=0; cnt_demo=0; summary_t=""
  for t in "${TGTS[@]}"; do
    nums="$(gh_ pr list --base "$t" --state open --limit 100 --json number --jq '.[].number' | sort -n)" || die "PR 목록을 읽지 못했습니다"
    n_t="$(printf '%s\n' "$nums" | grep -c '[0-9]')"
    summary_t="$summary_t${summary_t:+ · }$t ${n_t}건"
    if [ "$t" = qa ]; then { echo "### 🟡 qa · 검수 반영 (${n_t}건)"; echo; } >> "$TMP/md"
    else { echo "### 🔴 prod · 운영 범위 지정 (${n_t}건${LASTQ:+, 최신 검수 \`$LASTQ\`})"; echo; } >> "$TMP/md"; fi
    if [ "$n_t" = 0 ]; then { echo "(열린 PR 없음)"; echo; } >> "$TMP/md"; continue; fi
    ico="$([ "$t" = qa ] && echo 🟡 || echo 🔴)"; qs=""; nq=0
    for n in $nums; do
      cnt_all=$((cnt_all+1))
      gh_ pr view "$n" --json number,title,author,createdAt,headRefName,headRefOid,body,mergeable,isDraft,additions,deletions,files,labels,comments,reviews,commits,url --jq '
        "title=\(.title)", "author=\(.author.login)", "date=\(.createdAt[5:10] | sub("-"; "/"))", "head=\(.headRefName)",
        "sha=\(.headRefOid)", "mg=\(.mergeable)", "draft=\(.isDraft)", "add=\(.additions)", "del=\(.deletions)", "url=\(.url)",
        "demo=\([.labels[].name] | index("시연용") != null)",
        "mix=\((.body // "") | [scan("혼입 검사: [^\n]*")] | first // "")",
        "sec=\((.body // "") | [scan("보안 검사: [^\n]*")] | first // "")",
        "build=\((.body // "") | [scan("빌드 확인: [^\n]*")] | first // "")",
        "hold=\([.comments[]?, .reviews[]? | .body | select(startswith("릴리스 담당 보류")) | gsub("\n"; " ")] | last // "")",
        "commits=\([.commits[].messageHeadline | select(startswith("Merge ") | not) | sub("^#[0-9]+ "; "")] | join(" ¦ "))",
        (.files[] | "file=\(.path)")' > "$TMP/pr.kv" 2>/dev/null || { echo "PR #$n: 읽지 못함" >&2; continue; }
      kv() { sed -n "s/^$1=//p" "$TMP/pr.kv" | head -1; }
      title="$(kv title)"; author="$(kv author)"; date="$(kv date)"; head="$(kv head)"; sha="$(kv sha)"; mg="$(kv mg)"
      draft="$(kv draft)"; add="$(kv add)"; del="$(kv del)"; url="$(kv url)"; demo="$(kv demo)"; mix="$(kv mix)"; sec="$(kv sec)"
      build="$(kv build)"; hold="$(kv hold)"; commits="$(kv commits)"; files="$(sed -n 's/^file=//p' "$TMP/pr.kv")"
      nfile="$(printf '%s\n' "$files" | grep -c .)"
      iss="$(printf '%s' "$head" | sed -nE 's#^(issue|hotfix|conflict)/([0-9]+)-.*#\2#p')"
      [ -n "$iss" ] || iss="$(printf '%s' "$title" | grep -oE '#[0-9]+' | head -1 | tr -d '#')"
      ititle="" bg=""
      if [ -n "$iss" ]; then
        gh_ issue view "$iss" --json title,body --jq '"ititle=\(.title)", "@@", (.body // "")' > "$TMP/iss.txt" 2>/dev/null || true
        ititle="$(sed -n 's/^ititle=//p' "$TMP/iss.txt" | head -1)"
        bg="$(sed '1,/^@@$/d' "$TMP/iss.txt" | awk '/^## *배경/{f=1;next} /^## /{if(f)exit} f' | grep -v '^\s*$')"
        [ -n "$bg" ] || bg="$(sed '1,/^@@$/d' "$TMP/iss.txt" | grep -vE '^\s*$|^#' | head -2)"
      fi
      # 영향 아이콘
      area=""
      printf '%s\n' "$files" | grep -qE '^(docs/|README|.*\.md$)' && area="$area📄 문서 "
      printf '%s\n' "$files" | grep -q '^frontend/' && area="$area🖥 FE "
      printf '%s\n' "$files" | grep -q '^backend/src/main/' && area="$area⚙ BE "
      printf '%s\n' "$files" | grep -q '^backend/src/test/' && area="$area🧪 테스트 "
      printf '%s\n' "$files" | grep -qE '^(scripts/|\.github/|AGENTS\.md|.*\.gradle$|.*package(-lock)?\.json$|.*application.*\.ya?ml$)' && area="$area🔧 스크립트·설정 "
      sum="${area}· 파일 ${nfile}개 +${add} −${del}"
      # 검사
      ck=""; bad=0; warn=0
      case "$mix" in *생략*) ck="➖ 혼입 생략" ;; *통과*) ck="✅ 혼입" ;; *실패*) ck="❌ 혼입"; bad=1 ;; *) ck="❔ 혼입"; warn=1 ;; esac
      case "$sec" in *생략*) ck="$ck ➖ 보안 생략" ;; *실패\ 0건*확인\ 0건*|*통과*확인\ 0건*) ck="$ck ✅ 보안" ;; *실패\ [1-9]*|*보안\ 검사:\ 실패*) ck="$ck ❌ 보안"; bad=1 ;;
        *확인\ [1-9]*) ck="$ck ⚠ 보안"; warn=1 ;; *통과*) ck="$ck ✅ 보안" ;; *) ck="$ck ❔ 보안"; warn=1 ;; esac
      case "$build" in *성공*) ck="$ck ✅ 빌드" ;; *생략*) ck="$ck ➖ 빌드 생략" ;; *실패*) ck="$ck ❌ 빌드"; bad=1 ;; esac
      # 확인할 점 (규칙으로만)
      chk=""
      add_chk() { chk="$chk${chk:+ / }$1"; }
      [ "$demo" = true ] && add_chk "시연용 PR — 승인 · 머지하지 않음"
      [ -n "$hold" ] && { add_chk "⏸ 보류 중: $(printf '%s' "$hold" | sed 's/^릴리스 담당 보류 ([^)]*)//; s/^ — 사유: //; s/ — 자기 PR.*$//')"; warn=1; }
      [ "$draft" = true ] && { add_chk "❌ draft"; bad=1; }
      case "$mg" in CONFLICTING) add_chk "❌ 충돌 — conflict/ 임시 브랜치로"; bad=1 ;; UNKNOWN) add_chk "머지 가능 여부 계산 중(GitHub) — 머지할 때 다시 확인" ;; esac
      case "$sec" in *확인\ [1-9]*) add_chk "⚠ 보안 「확인」 항목 — PR 본문의 판단 확인" ;; esac
      printf '%s\n' "$files" | grep -qE '(^|/)build\.gradle$|(^|/)package(-lock)?\.json$' && { add_chk "⚠ 라이브러리 변경"; warn=1; }
      printf '%s\n' "$files" | grep -qE 'application.*\.ya?ml$' && { add_chk "⚠ 설정 변경"; warn=1; }
      if printf '%s\n' "$files" | grep -q '^backend/src/main/'; then
        ep="$(gh_ pr diff "$n" 2>/dev/null | grep -E '^\+.*@(Get|Post|Put|Delete|Patch)Mapping' | grep -oE '"[^"]*"' | tr -d '"' | paste -sd, -)"
        [ -z "$ep" ] || { add_chk "⚠ 새 API 주소: $ep — 외부 공개해도 되는지"; warn=1; }
      fi
      if [ "$t" = prod ] && [ -n "$LASTQ" ] && [ "${head#issue/}" != "$head" ]; then
        git cat-file -e "$sha^{commit}" 2>/dev/null || git fetch --quiet origin "refs/pull/$n/head" 2>/dev/null
        if ! git cat-file -e "$sha^{commit}" 2>/dev/null; then add_chk "❔ 최신 검수 포함 여부 확인 못 함 (커밋을 가져오지 못함)"; warn=1
        elif ! git merge-base --is-ancestor "$sha" "$LASTQ" 2>/dev/null; then add_chk "❌ 최신 검수 $LASTQ 에 없음 — 검수 먼저"; bad=1; fi
      fi
      [ -n "$chk" ] || chk="없음 — 검사 통과 · 규칙상 확인할 항목 없음"
      # 의견 (규칙)
      if [ "$demo" = true ]; then op="🔴 보류 (시연용)"; cnt_demo=$((cnt_demo+1))
      elif [ "$bad" = 1 ]; then op="🔴 보류"; cnt_fail=$((cnt_fail+1))
      elif [ "$warn" = 1 ]; then op="🟡 확인 후"; cnt_warn=$((cnt_warn+1))
      else op="🟢 승인 권장"; fi
      ttl="#${iss:-?} ${ititle:-$title}"
      bgc="$(cut1 "${bg:-(이슈 본문 없음)}" 160)"; chg="$(cut1 "$(printf "%s" "${commits:-(PR 본문에 변경 목록 없음)}" | sed "s/ ¦ / · /g")" 160)"
      links="${iss:+https://github.com/$(gh_repo)/issues/$iss · }$url (PR #$n)"
      {
        echo "| $ico 이슈 #${iss:-?} | $(cell "${ititle:-$title}") | 검사 | 의견 |"
        echo "|:-:|---|---|:-:|"
        echo "| ↳ 요약 | $(cell "$sum") | $ck | $op |"
        echo "| ↳ 작업자 | 👤 $author · $date 작성 | | |"
        echo "| ↳ 배경 | $(cell "$bgc") | | |"
        echo "| ↳ 변경 | $(cell "$chg") | | |"
        echo "| ↳ 확인 | $(cell "$chk") | | |"
        echo "| ↳ 링크 | $links | | |"
        echo
      } >> "$TMP/md"
      # 선택 창 카드 (모든 선택지에 같은 카드)
      chgl="$(printf '%s
' "$commits" | sed 's/ ¦ /\n/g' | head -4 | while IFS= read -r l; do cut1 "$l" 34; echo; done | sed '/^$/d')"
      chgc=""; while IFS= read -r l; do [ -n "$l" ] && chgc="$chgc${chgc:+$'\n'          }$l"; done <<<"${chgl:-(없음)}"
      chkc=""; while IFS= read -r l; do [ -n "$l" ] && chkc="$chkc${chkc:+$'\n'          }$(wrapc 34 "$l")"; done <<<"$(printf '%s' "$chk" | sed 's# / #\n#g')"
      card="$ico 이슈 #${iss:-?} · ${ititle:-$title}"$'\n\n'"↳ 요약   $sum"$'\n'"↳ 검사   $ck"$'\n'"↳ 의견   $op"$'\n'"↳ 작업자 👤 $author · $date"$'\n'"↳ 배경   $(wrapc 34 "$(first1 "${bg:-(이슈 본문 없음)}")")"$'\n'"↳ 변경   $chgc"$'\n'"↳ 확인   $chkc"$'\n'"↳ 링크   ${iss:+https://github.com/$(gh_repo)/issues/$iss}"$'\n'"          $url (PR #$n)"
      card="${card//\`/}"   # 코드 표시(`)는 선택 창에서 간격을 깨므로 뺀다
      c="$(jesc "$card")"
      case "$op" in "🟢"*) key=1 ;; "🟡"*) key=2 ;; "🔴 보류 (시연용)") key=4 ;; *) key=3 ;; esac
      sp="\"${t}_${iss:-pr$n}\":{\"type\":\"string\",\"title\":\"$(jesc "$t · #${iss:-?} ${ititle:-$title}")\",\"description\":\"$c\",\"enum\":[\"승인 · 머지\",\"취소\",\"보류\",\"건너뜀\"]},\"${t}_${iss:-pr$n}_reason\":{\"type\":\"string\",\"title\":\"#$n 사유\",\"description\":\"취소 · 보류는 필수 · 승인은 선택\"}"
      printf '%s\t%05d\t%s\t%s\n' "$key" "$n" "$sp" "${t}_${iss:-pr$n}" >> "$TMP/s-$t"
      q="{\"question\":\"$(jesc "$ico $t · 이슈 #${iss:-?} · ${ititle:-$title} (사유는 메모)")\",\"header\":\"$t · #${iss:-?}\",\"multiSelect\":false,\"options\":[{\"label\":\"✅ 승인 · 머지\",\"description\":\"$(jesc "$op")\",\"preview\":\"$c\"},{\"label\":\"❌ 취소\",\"description\":\"PR 닫기 · 사유는 메모\",\"preview\":\"$c\"},{\"label\":\"⏸ 보류\",\"description\":\"열어 둠 · 사유는 메모\",\"preview\":\"$c\"}]}"
      printf '%s\t%05d\t%s\n' "$key" "$n" "$q" >> "$TMP/q-$t"
    done
    if [ -s "$TMP/q-$t" ]; then
      sort -t$'\t' -k1,1n -k2,2n "$TMP/q-$t" | cut -f3- | while IFS= read -r q; do
        qs="$qs${qs:+,}$q"; nq=$((nq+1))
        if [ "$nq" = 4 ]; then echo "{\"questions\":[$qs]}" >> "$TMP/dlg"; qs=""; nq=0; fi
      done
      # while 이 subshell 이라 남은 것은 다시 계산
      tot="$(wc -l < "$TMP/q-$t")"; rest=$(( tot % 4 ))
      [ "$rest" = 0 ] || { qs="$(sort -t$'\t' -k1,1n -k2,2n "$TMP/q-$t" | cut -f3- | tail -n "$rest" | paste -sd, -)"; echo "{\"questions\":[$qs]}" >> "$TMP/dlg"; }
    fi
    if [ -s "$TMP/s-$t" ]; then   # requestedSchema 형식 — 대상 하나 = 창 하나
      props="$(sort -t$'\t' -k1,1n -k2,2n "$TMP/s-$t" | cut -f3 | paste -sd, -)"
      req="$(sort -t$'\t' -k1,1n -k2,2n "$TMP/s-$t" | cut -f4 | sed 's/.*/"&"/' | paste -sd, -)"
      echo "{\"message\":\"$(jesc "$ico $t · ${n_t}건 — 이슈마다 승인 · 머지 / 취소 / 보류 / 건너뜀을 고르고 사유를 적으세요")\",\"requestedSchema\":{\"type\":\"object\",\"properties\":{$props},\"required\":[$req]}}" >> "$TMP/dlg-schema"
    fi
  done
  if [ "$DIALOG" = 1 ]; then [ "$DFMT" = schema ] && cat "$TMP/dlg-schema" 2>/dev/null || cat "$TMP/dlg"; exit 0; fi
  echo "## 📋 PR 브리핑 · $(date '+%Y-%m-%d %H:%M')"
  echo "> $summary_t · 검사 실패·보류 $cnt_fail · 확인 필요 $cnt_warn · 시연용 $cnt_demo · 승인 권장 $((cnt_all-cnt_fail-cnt_warn-cnt_demo))"
  echo
  cat "$TMP/md"
  exit 0
fi

# ---- approve · reject · hold ----
[ "${#NUMS[@]}" -gt 0 ] || die "이슈 번호를 적으세요 — review.sh $CMD <qa|prod> <이슈 번호…>"
NOW="$(date '+%Y-%m-%d %H:%M')"; WHY="${REASON:+ — 사유: $REASON}"
issof() { local i; i="$(printf '%s' "$1" | sed -nE 's#^(issue|hotfix|conflict)/([0-9]+)-.*#\2#p')"
          [ -n "$i" ] || i="$(printf '%s' "$2" | grep -oE '#[0-9]+' | head -1 | tr -d '#')"; printf '%s' "$i"; }
fail=0
# 이슈 번호 → 그 대상(qa · prod)의 열린 PR. 사람은 PR 번호를 몰라도 된다
need_t=0; for x in "${NUMS[@]}"; do case "$x" in pr:*) ;; *) need_t=1 ;; esac; done
[ "$need_t" = 0 ] || [ "${#TGTS[@]}" = 1 ] || die "대상을 하나 적으세요 — review.sh $CMD <qa|prod> <이슈 번호…>"
PRS=()
for x in "${NUMS[@]}"; do
  case "$x" in pr:*) PRS+=("${x#pr:}"); continue ;; esac
  hits="$(gh_ pr list --base "${TGTS[0]}" --state open --limit 100 --json number,headRefName \
    --jq ".[] | select(.headRefName | test(\"^(issue|hotfix|conflict)/$x-\")) | \"\(.number) \(.headRefName)\"")"
  [ -n "$hits" ] || { echo "#$x → ${TGTS[0]}: 열린 PR 없음 — 건너뜀" >&2; fail=1; continue; }
  c="$(printf '%s\n' "$hits" | grep ' conflict/')"; [ -z "$c" ] || hits="$c"   # 충돌 해결 PR 이 원래 PR 을 대신한다
  [ "$(printf '%s\n' "$hits" | grep -c .)" = 1 ] || { echo "#$x → ${TGTS[0]}: 열린 PR 이 여럿 — 멈춤, 어느 것인지 확인: $(printf '%s\n' "$hits" | sed 's/^/PR #/' | paste -sd, -)" >&2; fail=1; continue; }
  PRS+=("${hits%% *}")
done
for n in "${PRS[@]}"; do
  info="$(gh_ pr view "$n" --json state,baseRefName,author,headRefName,headRefOid,title --jq '[.state,.baseRefName,.author.login,.headRefName,.headRefOid,.title]|@tsv')" \
    || { echo "PR #$n: 읽지 못함" >&2; fail=1; continue; }
  IFS=$'\t' read -r st base author hr sha title <<<"$info"
  [ "$st" = OPEN ] || { echo "PR #$n: 열려 있지 않음($st) — 건너뜀" >&2; fail=1; continue; }
  case "$base" in qa|prod) ;; *) echo "PR #$n: 대상이 $base — 승인 대상(qa · prod)이 아님, 건너뜀" >&2; fail=1; continue ;; esac
  iss="$(issof "$hr" "$title")"
  if [ "$DRY" = 1 ]; then echo "[--dry-run] #${iss:-?} → $base (PR #$n) · $title · $(case "$CMD" in approve) echo "승인$([ "$MERGE" = 1 ] && echo ' · 머지')" ;; reject) echo 취소 ;; hold) echo 보류 ;; esac)$WHY"; continue; fi
  if [ "$CMD" = reject ]; then
    # 리뷰 의견 칸(Request changes)에 사유 → 닫기. 자기 PR 은 GitHub 이 리뷰를 막아 닫기 댓글로
    if [ "$author" != "$ME" ]; then
      gh_ pr review "$n" --request-changes --body "릴리스 담당 취소 ($NOW)$WHY" >/dev/null || echo "주의: PR #$n 리뷰 의견 실패 — 닫기 댓글로 남김" >&2
      gh_ pr close "$n" >/dev/null || { echo "#${iss:-?} → $base (PR #$n): 닫기 실패" >&2; fail=1; continue; }
    else
      gh_ pr close "$n" --comment "릴리스 담당 취소 ($ME · $NOW)$WHY — 자기 PR 이라 리뷰 의견 대신 댓글" >/dev/null || { echo "#${iss:-?} → $base (PR #$n): 닫기 실패" >&2; fail=1; continue; }
    fi
    [ -z "$iss" ] || gh_ issue comment "$iss" --body "#$iss → $base 취소 (PR #$n · $hr) — 릴리스 담당$WHY" >/dev/null || echo "주의: #$iss 댓글 실패" >&2
    echo "#${iss:-?} → $base (PR #$n): 취소 (닫음) → $base$WHY"; continue
  fi
  if [ "$CMD" = hold ]; then
    # 리뷰 의견 칸(Comment 리뷰)에 사유. 자기 PR 은 리뷰를 막으므로 댓글
    if [ "$author" != "$ME" ]; then
      gh_ pr review "$n" --comment --body "릴리스 담당 보류 ($NOW)$WHY" >/dev/null || { echo "#${iss:-?} → $base (PR #$n): 리뷰 의견 실패" >&2; fail=1; continue; }
    else
      gh_ pr comment "$n" --body "릴리스 담당 보류 ($ME · $NOW)$WHY — 자기 PR 이라 리뷰 의견 대신 댓글" >/dev/null || { echo "#${iss:-?} → $base (PR #$n): 댓글 실패" >&2; fail=1; continue; }
    fi
    echo "#${iss:-?} → $base (PR #$n): 보류 (열어 둠) → $base$WHY"; continue
  fi
  if [ "$author" = "$ME" ]; then
    echo "#${iss:-?} → $base (PR #$n): 자기 PR 은 GitHub 이 승인을 막음 → 댓글로 승인 기록"
    gh_ pr comment "$n" --body "릴리스 담당 승인 ($ME · $NOW)$WHY — 자기 PR 이라 리뷰 승인 대신 기록" >/dev/null || true
  else
    gh_ pr review "$n" --approve --body "릴리스 담당 승인 ($NOW)$WHY" >/dev/null \
      || { echo "#${iss:-?} → $base (PR #$n): 승인 실패 (권한 확인)" >&2; fail=1; continue; }
    echo "#${iss:-?} → $base (PR #$n): 승인 완료 → $base"
  fi
  if [ "$MERGE" = 1 ]; then
    # 승인 뒤에 다시 읽는다 — 승인 전 상태로 판단하지 않음 · 확인한 커밋(sha)이 그대로일 때만
    mg="" now=""
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      IFS=$'\t' read -r mg now <<<"$(gh_ pr view "$n" --json mergeable,headRefOid --jq '[.mergeable,.headRefOid]|@tsv')"
      [ "$mg" = UNKNOWN ] || [ -z "$mg" ] || break; sleep 2
    done
    [ "$now" = "$sha" ] || { echo "#${iss:-?} → $base (PR #$n): 승인 뒤 새 커밋이 들어옴 — 머지하지 않음 (다시 브리핑)" >&2; fail=1; continue; }
    [ "$mg" = MERGEABLE ] || { echo "#${iss:-?} → $base (PR #$n): 머지할 수 없는 상태($mg) — 보고하고 멈춤 (충돌이면 conflict/ 임시 브랜치로)" >&2; fail=1; continue; }
    DEL=(); case "$hr" in conflict/*) DEL=(--delete-branch) ;; issue/*) [ "$base" = prod ] && DEL=(--delete-branch) ;; esac
    gh_ pr merge "$n" --merge --match-head-commit "$sha" "${DEL[@]}" >/dev/null 2>"$TMP/merge.err" \
      || { cat "$TMP/merge.err" >&2; echo "#${iss:-?} → $base (PR #$n): 머지 실패 — 보고하고 멈춤" >&2; fail=1; continue; }
    [ -z "$iss" ] || gh_ issue comment "$iss" --body "#$iss → $base 머지 (PR #$n · $hr) — 릴리스 담당 승인 ($ME · $NOW)$WHY$([ "$base" = prod ] && echo ' · 다음: 운영 릴리스(release.sh PROD)')" >/dev/null \
      || echo "주의: #$iss 댓글 실패" >&2
    echo "#${iss:-?} → $base (PR #$n): 머지 완료 → $base$([ "${#DEL[@]}" -gt 0 ] && echo " · 소스 브랜치 $hr 삭제")"
  fi
done
exit "$fail"
