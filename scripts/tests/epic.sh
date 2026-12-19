# 시험 묶음 epic — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh epic 으로
# shellcheck shell=bash
# 묶음순서: 95
# 설명: epic.sh — list · show · gather(진행 댓글 빼기 · 읽지 못함) · new(틀 확인) · link(닫힌 이슈 · 이미 다른 에픽 · 에픽끼리 · 서비스 연결 실패) · add(--by human) · gh-lib 의 body_hash 가 「에픽:」 줄을 무시 (#724)
# ============================================================ epic
# 가짜 gh — 이슈 · 본문 · 댓글을 파일로 흉내 낸다 (쓰기는 파일을 바꾸고 log 에 남김)
mkepic_stub() {   # mkepic_stub <폴더>
  local stub="$1"; mkdir -p "$stub"
  cat > "$stub/gh" <<'STUB'
#!/usr/bin/env bash
D="$(dirname "$0")"
echo "$*" >> "$D/calls"
case "$1 $2" in
  "auth status") exit 0 ;;
  "issue edit") cp "$5" "$D/body-$3.md"; echo "EDIT $3" >> "$D/log"; exit 0 ;;
  "issue create") t=""; l=""; f=""; a=("$@"); for ((i=0;i<${#a[@]};i++)); do case "${a[$i]}" in --title) t="${a[$((i+1))]}" ;; --label) l="${a[$((i+1))]}" ;; --body-file) f="${a[$((i+1))]}" ;; esac; done
    cp "$f" "$D/created.md"; echo "CREATE title=$t label=$l $*" >> "$D/log"; echo "https://github.com/test/sample/issues/99"; exit 0 ;;
esac
[ "$1" = api ] || { echo "가짜 gh: 모르는 호출 $*" >&2; exit 1; }
shift; m=GET; [ "$1" = -X ] && { m="$2"; shift 2; }
p="$1"; shift
case "$m $p" in
  "GET repos/test/sample/issues?state=all"*) cat "$D/all.tsv" ;;
  "GET repos/test/sample/issues/"*"/comments"*) n="${p#repos/test/sample/issues/}"; n="${n%%/*}"; [ ! -f "$D/comments-$n.tsv" ] || cat "$D/comments-$n.tsv" ;;
  "POST repos/test/sample/issues/"*"/sub_issues") [ "${STUB_SUB_FAIL:-0}" != 1 ] || { echo "sub-issues 실패" >&2; exit 1; }; echo "SUB $p $*" >> "$D/log" ;;
  "GET repos/test/sample/issues/"*)
    n="${p##*/}"; [ -f "$D/body-$n.md" ] || exit 1
    case "$*" in *.id*) echo "$((1000 + n))" ;; *) cat "$D/body-$n.md" ;; esac ;;
  *) echo "가짜 gh: 모르는 api $m $p" >&2; exit 1 ;;
esac
STUB
  chmod +x "$stub/gh"
  # 에픽 10 — 열림 · 표 둘 · 후보 없음 / 11 열린 이슈 / 12 닫힌 이슈 / 13 다른 에픽 / 14 그 하위 / 16 에픽 10 의 하위 / 20 옛 모양 에픽(끝난 일 표에 「운영 반영」 없음 · 경과 표 · 후보 있음)
  printf '10\topen\t-\t-\t에픽\t에픽 열림\n11\topen\t-\t-\t기능\t열린 이슈\n12\tclosed\t2026-12-10\t-\t기능\t닫힌 이슈\n13\topen\t-\t-\t에픽\t다른 에픽\n14\topen\t-\t13\t기능\t13 의 하위\n15\topen\t-\t-\t기능\t또 다른 이슈\n16\topen\t-\t10\t기능\t10 의 하위\n20\topen\t-\t-\t에픽\t옛 모양 에픽\n' > "$stub/all.tsv"
  cat > "$stub/body-10.md" <<'B'
종류: 끝이 있는 기능

## 개요

열림 에픽.

## 남은 일

| 할 일 | 왜 | 지금 | 이슈 |
|---|---|---|---|
| 첫째 일 | 이유 하나 | 시작 전 | — |
| 둘째 일 | 이유 둘 | 계획 전 | — |

**아직 정하지 않은 것**
- 정할 것 하나

## 끝난 일

아직 없다.

## 주요 결정

| 날짜 | 결정 | 이유 |
|---|---|---|

## 경과

- 2026-12-01 만듦(#10)

## 완료 조건

- [ ] 하나
B
  printf '목적 줄\n\n## 목적\n\n열린 이슈 목적 첫 문단.\n\n## 하지 않는 것\n\n- 하지 않는 것 하나\n' > "$stub/body-11.md"
  printf '## 목적\n\n닫힌 이슈 목적.\n' > "$stub/body-12.md"
  printf '종류: 계속 가는 묶음\n\n## 개요\n\n다른 에픽.\n\n## 남은 일\n\n지금 없음.\n\n## 끝난 일\n\n아직 없다.\n\n## 경과\n\n- 2026-12-01 만듦\n' > "$stub/body-13.md"
  printf '에픽: #13\n\n## 목적\n\n13 의 하위.\n' > "$stub/body-14.md"
  printf '## 목적\n\n또 다른 이슈.\n' > "$stub/body-15.md"
  printf '에픽: #10\n\n## 목적\n\n10 의 하위.\n' > "$stub/body-16.md"
  cat > "$stub/body-20.md" <<'B'
종류: 끝이 있는 기능

## 개요

옛 모양.

## 남은 일

| 할 일 | 왜 | 지금 | 이슈 |
|---|---|---|---|
| 일 | 이유 | 시작 전 | — |

## 후보 — 아직 정하지 않음

- 후보 하나

## 끝난 일

| 기능 | 어디서 보이나 | 이슈 |
|---|---|---|

## 경과

| 날짜 | 한 일 |
|---|---|
| 2026-12-01 | 옛 표 |

## 완료 조건

- [ ] 하나
B
  : > "$stub/log"
  # 이슈 12 · 11 의 댓글 — 진행 댓글은 요점에서 빠지고 결정 · 사람 댓글은 남는다
  {
    printf '2026-12-08\t%s\n' "$(printf '작업 시작 — 브랜치 `issue/12-x` (origin/prod @ abc)' | base64 | tr -d '\n')"
    printf '2026-12-09\t%s\n' "$(printf '원래 세션 결정 (2026-12-09 · dev): 방식 A 로 한다' | base64 | tr -d '\n')"
    printf '2026-12-09\t%s\n' "$(printf 'PR #5 (issue/12-x → dev) 머지 완료 · 머지 커밋 abc' | base64 | tr -d '\n')"
    printf '2026-12-10\t%s\n' "$(printf '#12 → prod 머지 (PR #7 · 승인) — 릴리스 담당' | base64 | tr -d '\n')"
    printf '2026-12-10\t%s\n' "$(printf '사람이 남긴 첫 줄\n둘째 줄' | base64 | tr -d '\n')"
  } > "$stub/comments-12.tsv"
}
t_epic() {
  echo "[epic] 에픽 도구 — 읽기 · 만들기 · 묶기 · 줄 더하기"
  local E="$HERE/epic.sh" S="$W/epic-stub" R="$W/epic-repo" out
  mkepic_stub "$S"
  mkdir -p "$R" && git -C "$R" init -q && git -C "$R" remote add origin https://github.com/test/sample.git
  epic_run() { ( cd "$R" && PATH="$S:$PATH" GH_LIB_TEST=1 bash "$E" "$@" ); }
  local TPL="$W/epic-tpl.md"; awk 'BEGIN { c = 0 } /^---$/ && c < 2 { c++; next } c >= 2' "$HERE/../.github/ISSUE_TEMPLATE/epic.md" > "$TPL"

  # ---- 읽기 ----
  check "list — 열린 에픽과 남은 일 줄 수 · 종류"        0 "#10 [끝이 있는 기능] 남은 일 2줄 · 하위 1건" "" -- epic_run list
  check "show — 순번 · 정해야 할 것 · 하위"            0 "2. 둘째 일 | 이유 둘" "" -- epic_run show 10
  check "show — 정해야 할 것 목록"                      0 "정할 것 하나" "" -- epic_run show 10
  check "show — 하위 이슈(본문 「에픽:」 줄)"            0 "#16 열림" "" -- epic_run show 10
  check "show — 에픽 라벨이 아니면 멈춤"                1 "에픽(라벨 「에픽」)이 아닙니다" "" -- epic_run show 11
  check "gather — 제목 · 목적 · 하지 않는 것"           0 "열린 이슈 목적 첫 문단." "" -- epic_run gather 11
  check "gather — 하지 않는 것"                        0 "하지 않는 것 하나" "" -- epic_run gather 11
  out="$(epic_run gather 12 2>&1)"
  if grep -qF "방식 A 로 한다" <<< "$out" && grep -qF "사람이 남긴 첫 줄" <<< "$out" && ! grep -qF "둘째 줄" <<< "$out" && ! grep -qF "작업 시작" <<< "$out" && ! grep -qF "머지 완료" <<< "$out" && grep -qF "운영에 들어간 날: 2026-12-10" <<< "$out"; then ok "gather — 결정 · 사람 댓글 첫 줄은 남고 진행 댓글(작업 시작 · PR · prod 머지)은 빠짐 · 운영 날"; else bad "gather 요점 이상" "$out"; fi
  check "gather — 한 이슈를 못 읽어도 나머지는 나오고 끝에 「읽지 못함」" 0 "읽지 못함: #999" "" -- epic_run gather 11 999
  check "gather --epic — 하위 모음"                     0 "## #16" "" -- epic_run gather --epic 10

  # ---- new ----
  check "new — 틀 그대로면 미리보기(종료 4)"            4 "라벨 에픽 · 마일스톤 없음" "" -- epic_run new --title "시험 에픽" --body-file "$TPL"
  [ ! -s "$S/log" ] && ok "new — 미리보기는 이슈를 만들지 않음" || bad "new 미리보기가 이슈를 만듦" "$(cat "$S/log")"
  check "new --yes — 만들고 라벨 에픽"                  0 "에픽 만듦" "" -- epic_run new --title "시험 에픽" --body-file "$TPL" --yes
  grep -q "CREATE title=시험 에픽 label=에픽" "$S/log" && ! grep -q -- "--milestone\|--assignee" "$S/log" && ok "new — 라벨 에픽 · 마일스톤 · 담당 없음" || bad "new 호출이 다름" "$(cat "$S/log")"
  : > "$S/log"
  awk '/^## 배경/ { skip = 1 } /^## 동작 방식/ { skip = 0 } !skip' "$TPL" > "$W/epic-nobg.md"
  check "new — 절이 빠지면 만들지 않음"                 1 "빠진 절: 배경" "" -- epic_run new --title "x" --body-file "$W/epic-nobg.md" --yes
  awk '/^## 개요/ { h = 1 } /^## 배경/ { h = 0 } { print }' "$TPL" | sed 's/^## 경과/## 주요 결정X/' > "$W/epic-bad.md"
  check "new — 모르는 절 제목이면 만들지 않음"           1 "틀에 없는 절 제목" "" -- epic_run new --title "x" --body-file "$W/epic-bad.md" --yes
  awk '/^## 경과/ { f = 1; buf = $0; next } f && /^## 어떻게 만들었나/ { print; print "## 경과"; f = 0; next } !f { print }' "$TPL" > "$W/epic-order.md"
  check "new — 절 차례가 틀리면 만들지 않음"             1 "절 차례가 틀과 다름" "" -- epic_run new --title "x" --body-file "$W/epic-order.md" --yes
  sed 's/^종류: .*/종류: 모르는 종류/' "$TPL" > "$W/epic-kind.md"
  check "new — 종류 줄이 틀리면 만들지 않음"            1 "첫 줄이" "" -- epic_run new --title "x" --body-file "$W/epic-kind.md" --yes
  { cat "$TPL"; echo "에픽: #10"; } > "$W/epic-nest.md"
  check "new — 에픽 아래 에픽(「에픽:」 줄)이면 만들지 않음" 1 "층은 하나" "" -- epic_run new --title "x" --body-file "$W/epic-nest.md" --yes
  [ ! -s "$S/log" ] && ok "new — 틀린 본문은 이슈를 만들지 않음" || bad "틀린 본문으로 이슈가 만들어짐" "$(cat "$S/log")"

  # ---- link ----
  check "link — 에픽 아닌 번호를 에픽 자리에 주면 멈춤"  1 "에픽(라벨 「에픽」)이 아닙니다" "" -- epic_run link 11 15 --yes
  check "link — 에픽을 다른 에픽에 묶으려 하면 멈춤"    1 "에픽을 다른 에픽에 묶을 수 없습니다" "" -- epic_run link 10 13 --yes
  check "link — 이미 다른 에픽에 묶인 이슈는 멈추고 알림" 1 "#14 는 에픽 #13 에 있음" "" -- epic_run link 10 14 --yes
  check "link — 미리보기(종료 4)"                       4 "「에픽: #10」 줄을 더함" "" -- epic_run link 10 11 --row 1
  [ ! -s "$S/log" ] && ok "link — 미리보기는 아무것도 바꾸지 않음" || bad "link 미리보기가 바꿈" "$(cat "$S/log")"
  check "link --row — 줄 번호가 없으면 멈춤"            1 "5번 줄" "" -- epic_run link 10 11 --row 5 --yes
  [ ! -s "$S/log" ] && ok "link — 줄 번호 오류는 아무것도 바꾸지 않음" || bad "link 오류인데 바뀜" "$(cat "$S/log")"
  local old11; old11="$(cat "$S/body-11.md")"
  check "link --yes — 열린 이슈(--row 1)"               0 "서비스의 하위 이슈로 연결함" "" -- epic_run link 10 11 --row 1 --yes
  [ "$(head -1 "$S/body-11.md")" = "에픽: #10" ] && [ "$(sed -n 2p "$S/body-11.md")" = "" ] && ok "link — 하위 본문 맨 위에 「에픽: #10」" || bad "하위 본문 맨 위가 다름" "$(head -3 "$S/body-11.md")"
  grep -q '^| 첫째 일 | 이유 하나 | 시작 전 | #11 |$' "$S/body-10.md" && ok "link --row — 표 1번 줄의 이슈 칸에 #11" || bad "표 줄이 다름" "$(grep -n '첫째' "$S/body-10.md")"
  grep -qE '^- [0-9]{4}-[0-9]{2}-[0-9]{2} 이슈를 묶음\(#11\)$' "$S/body-10.md" && grep -q '^- 2026-12-01 만듦(#10)$' "$S/body-10.md" && ok "link — 경과에 한 줄(앞 줄은 그대로)" || bad "경과가 다름" "$(sed -n '/^## 경과/,$p' "$S/body-10.md")"
  grep -q "SUB repos/test/sample/issues/10/sub_issues .*sub_issue_id=1011" "$S/log" && ok "link — 서비스 하위 이슈 연결을 부름" || bad "sub_issues 호출 없음" "$(cat "$S/log")"
  # 본문 해시 — 「에픽:」 줄이 생겨도 같다 (pr.sh 의 「이슈 본문이 바뀜」 확인이 쓰는 body_hash)
  ( cd "$R" && . "$HERE/gh-lib.sh" 2>/dev/null
    h1="$(body_hash "$old11")"; [ -n "$h1" ] && [ "$h1" = "$(body_hash "$(cat "$S/body-11.md")")" ] && echo SAME || echo DIFF ) > "$W/epic-hash.out"
  [ "$(cat "$W/epic-hash.out")" = SAME ] && ok "body_hash — 「에픽:」 줄이 생겨도 해시가 같음" || bad "body_hash 가 에픽 줄에 흔들림" "$(cat "$W/epic-hash.out")"
  ( cd "$R" && . "$HERE/gh-lib.sh" 2>/dev/null
    a="$(body_hash $'목적\n\n- [ ] 하나')"; b="$(body_hash $'에픽: #7\n\n목적\n\n- [x] 하나')"; c="$(body_hash $'목적\n\n- [ ] 둘')"
    [ -n "$a" ] && [ "$a" = "$b" ] && [ "$a" != "$c" ] && echo OK || echo BAD ) > "$W/epic-hash.out"
  [ "$(cat "$W/epic-hash.out")" = OK ] && ok "body_hash — 체크 표시 무시는 그대로 · 진짜 바뀐 본문은 다른 해시" || bad "body_hash 규칙이 깨짐" "$(cat "$W/epic-hash.out")"
  # 이미 기록된(에픽 줄 포함 · 옛 방식) 해시도 맞음 — body_check
  ( cd "$R" && . "$HERE/gh-lib.sh" 2>/dev/null; PATH="$S:$PATH"
    body_hash_legacy "$(cat "$S/body-16.md")" > "$(body_hash_file 16)" 2>/dev/null || { mkdir -p "$(dirname "$(body_hash_file 16)")"; body_hash_legacy "$(cat "$S/body-16.md")" > "$(body_hash_file 16)"; }
    body_fetch() { cat "$S/body-16.md"; }
    body_check 16 && echo OK || echo BAD ) > "$W/epic-hash.out" 2>&1
  [ "$(tail -1 "$W/epic-hash.out")" = OK ] && ok "body_check — 에픽 줄을 넣어 기록한 옛 해시도 통과" || bad "옛 해시가 막힘" "$(cat "$W/epic-hash.out")"
  : > "$S/log"
  check "link — 이미 묶인 이슈(같은 에픽)는 본문을 다시 쓰지 않음" 0 "이미 「에픽: #10」 있음" "" -- epic_run link 10 16 --yes
  ! grep -q "^EDIT 16$" "$S/log" && ok "link — 같은 에픽 이슈는 본문 고치지 않음" || bad "본문을 다시 씀" "$(cat "$S/log")"
  : > "$S/log"
  # 닫힌 이슈 — 끝난 일에 바로 · 다시 열지 않음
  check "link --yes — 닫힌 이슈"                        0 "「끝난 일」에 줄을 더함" "" -- epic_run link 10 12 --yes
  grep -q '^| 닫힌 이슈 | — | #12 |' "$S/body-10.md" && ok "link — 닫힌 이슈가 「끝난 일」 표에 들어감" || bad "끝난 일에 없음" "$(sed -n '/^## 끝난 일/,/^## 주요/p' "$S/body-10.md")"
  grep -qE '^\| 기능 \| 어디서 보이나 \| 이슈 \| 운영 반영 \|$' "$S/body-10.md" && grep -q '| #12 | 2026-12-10 |$' "$S/body-10.md" && ok "link — 표가 없던 「끝난 일」에 틀의 표를 만들고 「운영 반영」 = 닫힌 날" || bad "운영 반영 칸이 다름" "$(sed -n '/^## 끝난 일/,/^## 주요/p' "$S/body-10.md")"
  ! grep -qE "reopen|state=open|\"state\"" "$S/calls" && ok "link — 닫힌 이슈를 다시 열지 않음" || bad "다시 열려 함" "$(grep -E 'reopen|state' "$S/calls")"
  grep -q '^아직 없다' "$S/body-10.md" && bad "「아직 없다」 안내가 남음" "$(sed -n '/^## 끝난 일/,/^## 주요/p' "$S/body-10.md")" || ok "link — 「끝난 일」의 「아직 없다」 안내 줄은 표로 바뀜"
  # 서비스 연결 실패 — 글은 남고 안내 · 종료 0
  : > "$S/log"
  out="$(STUB_SUB_FAIL=1 epic_run link 10 15 --yes 2>&1)"; rc=$?
  if [ "$rc" = 0 ] && grep -qF "연결 못 함 · 다시 할 명령" <<< "$out" && [ "$(head -1 "$S/body-15.md")" = "에픽: #10" ]; then ok "link — 서비스 연결이 실패해도 글(본문 줄)은 남고 「연결 못 함 · 다시 할 명령」 알림"; else bad "연결 실패 처리가 다름 (종료 $rc)" "$out"; fi
  # 경계 — 옛 모양 에픽: 「운영 반영」 칸 없음 · 경과가 표 → 그 부분은 건드리지 않고 지나감
  cp "$S/body-20.md" "$W/epic-20.before"
  check "link — 옛 모양 에픽(운영 반영 칸 없음 · 경과 표)에 닫힌 이슈"  0 "경과」가 표이거나 없어" "" -- epic_run link 20 12 --yes
  grep -q '^| 닫힌 이슈 | — | #12 |$' "$S/body-20.md" && ok "link — 「운영 반영」 칸이 없는 표에는 칸을 더하지 않고 줄만" || bad "옛 표 줄이 다름" "$(sed -n '/^## 끝난 일/,/^## 경과/p' "$S/body-20.md")"
  [ "$(sed -n '/^## 경과/,/^## 완료 조건/p' "$S/body-20.md")" = "$(sed -n '/^## 경과/,/^## 완료 조건/p' "$W/epic-20.before")" ] && ok "link — 표로 된 옛 「경과」는 그대로" || bad "옛 경과 표가 바뀜"

  # ---- add ----
  : > "$S/log"
  check "add — --by human 이 없으면 멈춤"                1 "사람이 말했을 때만" "" -- epic_run add 10 --row "새 일 | 이유"
  check "add — --by 가 human 이 아니면 멈춤"             1 "사람이 말했을 때만" "" -- epic_run add 10 --row "새 일 | 이유" --by ai
  check "add — 미리보기(종료 4)"                         4 "「남은 일」 끝에" "" -- epic_run add 10 --row "새 일 | 이유" --by human
  [ ! -s "$S/log" ] && ok "add — 미리보기는 바꾸지 않음" || bad "add 미리보기가 바꿈" "$(cat "$S/log")"
  check "add --yes — 「남은 일」 끝 + 「경과」 한 줄"       0 "에픽 #10 에 줄을 더함" "" -- epic_run add 10 --row "새 일 | 이유" --by human --yes
  grep -q '^| 새 일 | 이유 | 시작 전 | — |$' "$S/body-10.md" && grep -qE '^- [0-9-]{10} 「남은 일」에 한 줄 더함\(사람이 말함\): 새 일$' "$S/body-10.md" && ok "add — 표 끝 줄 · 경과 줄" || bad "add 결과가 다름" "$(sed -n '/^## 남은 일/,/^## 끝난/p;/^## 경과/,/^## 완료/p' "$S/body-10.md")"
  check "add --candidate — 후보 절이 없으면 멈춤"         1 "「후보」 절이 없습니다" "" -- epic_run add 10 --row "후보 일 | 이유" --by human --candidate --yes
  check "add --candidate --yes — 「후보」에 한 줄"        0 "에픽 #20 에 줄을 더함" "" -- epic_run add 20 --row "후보 일 | 이유" --by human --candidate --yes
  grep -q '^- 후보 일 — 이유$' "$S/body-20.md" && grep -q '^- 후보 하나$' "$S/body-20.md" && ok "add --candidate — 후보 목록 끝에 · 앞 후보는 그대로" || bad "후보가 다름" "$(sed -n '/^## 후보/,/^## 끝난/p' "$S/body-20.md")"
  check "add — 「남은 일」이 비어 있던 에픽(안내 줄만)은 표를 만들어 넣음" 0 "에픽 #13 에 줄을 더함" "" -- epic_run add 13 --row "처음 일 | 처음 이유" --by human --yes
  grep -q '^| 처음 일 | 처음 이유 | 시작 전 | — |$' "$S/body-13.md" && ! grep -q '^지금 없음' "$S/body-13.md" && ok "add — 안내 줄(지금 없음)이 표로 바뀜" || bad "빈 에픽 처리가 다름" "$(sed -n '/^## 남은 일/,/^## 끝난/p' "$S/body-13.md")"
  check "사용법 — 모르는 명령"                           1 "알 수 없는 명령" "" -- epic_run nope
  check "사용법 — --yes 는 쓰는 명령에만"                1 "--yes 는 new" "" -- epic_run list --yes
}

bundle_epic() { t_epic; }
