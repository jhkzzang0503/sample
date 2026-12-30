# 시험 묶음 stack — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh stack 으로
# shellcheck shell=bash
# 묶음순서: 92
# 설명: 앞 이슈 위에 이어 쌓기 (#1141) — 혼입 검사 · 선행 이슈 브랜치만 허용(선행의 선행 · 선행 둘 · 선행이 더해진 뒤 다시 받기 · 허용 수 보임) · 선언 없는 이슈는 지금과 같음 · 선언하지 않은 커밋 · dev 가 섞인 선행 · 고리 · 본문 못 읽음은 실패 · 끝난 선행은 막지 않음 · 선행이 대상에 없으면 멈춤 · start.sh --on · 허용 끝 커밋 겹침 지우기 · 판정에 쓰는 git 이 실패하면 통과가 아님(#1236)
# ============================================================ stack — 이어 쌓기 (#1141)
t_stack() {
  echo "[stack] 앞 이슈 위에 이어 쌓기 — 혼입 검사 · 대상 브랜치 확인 (실제 git · 가짜 gh)"
  mkrepo sk || { bad "시험 레포 준비 실패"; return; }
  local R="$W/sk/work" BIN="$W/sk/bin" BD="$W/sk/bodies" OLDPATH="$PATH"
  mkdir -p "$BIN" "$BD"
  printf '#!/usr/bin/env bash\n# 가짜 gh — gh issue view <번호> … 는 $FAKE_BODY_DIR/<번호> 파일을 그대로 출력(없으면 실패)\nf="$FAKE_BODY_DIR/$3"; [ -f "$f" ] && cat "$f" || exit 1\n' > "$BIN/gh"; chmod +x "$BIN/gh"
  export FAKE_BODY_DIR="$BD" PATH="$BIN:$PATH" NO_FETCH=1
  cd "$R" || return
  # mk <브랜치> <기준> <커밋 제목> [파일] — 파일 한 줄 추가 → 커밋 → push
  mk() { git checkout -q -b "$1" "$2" && echo "// $1 $3" >> "${4:-docs/a.md}" && git add -A && git commit -q -m "$3" && git push -q origin "$1" 2>/dev/null; }
  more() { git checkout -q "$1" && echo "// $2" >> "${3:-docs/a.md}" && git add -A && git commit -q -m "$2" && git push -q origin "$1" 2>/dev/null; }
  body() { printf '%s\n' "$2" > "$BD/$1"; }
  body 20 "목적"; body 21 "선행: #20"; body 22 "선행: #21"
  mk issue/20-a prod "#20 a" docs/a.md && mk issue/21-b origin/issue/20-a "#21 b" docs/b.md && mk issue/22-c origin/issue/21-b "#22 c" docs/c.md \
    || { bad "시험 브랜치 준비 실패"; PATH="$OLDPATH"; cd "$HERE"; return; }
  check "선행 하나 — 선행 브랜치 위의 이슈는 통과 · 허용한 선행과 커밋 수를 보임" 0 "이어 쌓기 허용 #20(커밋 1)" "혼입 검사: 실패" -- bash scripts/check-mix.sh issue/21-b 21
  check "이어 쌓은 이슈의 변경 파일은 이 이슈 것만" 0 "docs/b.md" "docs/a.md" -- bash scripts/check-mix.sh issue/21-b 21
  check "선행의 선행 — #22 → #21 → #20 모두 허용" 0 "이어 쌓기 허용 #20(커밋 1) #21(커밋 1)" "혼입 검사: 실패" -- bash scripts/check-mix.sh issue/22-c 22
  # 선행 브랜치에 커밋이 더해져 다시 받기 — 머지 커밋 「#21 선행 #20 받음」
  more issue/20-a "#20 더함" docs/a.md
  git checkout -q issue/21-b && git merge -q --no-ff origin/issue/20-a -m "#21 선행 #20 받음" && git push -q origin issue/21-b 2>/dev/null
  check "선행에 커밋이 더해져 다시 받아도 통과" 0 "이어 쌓기 허용 #20(커밋 2)" "혼입 검사: 실패" -- bash scripts/check-mix.sh issue/21-b 21
  # 선행 둘
  body 30 "목적"; body 31 "선행: #20 #30"
  mk issue/30-x prod "#30 x" docs/x.md && mk issue/31-y origin/issue/20-a "#31 y" docs/y.md \
    && git merge -q --no-ff origin/issue/30-x -m "#31 선행 #30 받음" && git push -q origin issue/31-y 2>/dev/null
  check "선행이 둘 — 둘 다 허용" 0 "이어 쌓기 허용 #20(커밋 2) #30(커밋 1)" "혼입 검사: 실패" -- bash scripts/check-mix.sh issue/31-y 31
  # 선행이 없는 이슈는 지금과 같음 — 이어 쌓기 줄 없음 · 본문을 읽지 않음(가짜 gh 가 없어도)
  body 40 "목적"; mk issue/40-plain prod "#40 plain" docs/p.md
  check "선행 없는 이슈 — 결과가 지금과 같음(이어 쌓기 줄 없음)" 0 "혼입 검사: 통과" "이어 쌓기" -- bash scripts/check-mix.sh issue/40-plain 40
  # 선언하지 않은 이슈의 커밋 · dev · qa 머지는 지금처럼 실패
  body 41 "목적 — 선행 없음"
  mk issue/41-undeclared origin/issue/20-a "#41 z" docs/z.md
  check "선언하지 않은 이슈의 커밋 → 실패" 1 "① 다른 이슈 커밋" "이어 쌓기 허용" -- bash scripts/check-mix.sh issue/41-undeclared 41
  body 42 "선행: #20"
  mk issue/42-dev origin/issue/20-a "#42 w" docs/w.md
  git checkout -q prod && git checkout -q -b dev-tmp && echo "// dev" >> docs/d.md && git add -A && git commit -q -m "#99 dev 쪽" && git push -q origin dev-tmp:dev 2>/dev/null
  git checkout -q issue/42-dev && git merge -q --no-ff origin/dev -m "dev 머지" && git push -q origin issue/42-dev 2>/dev/null
  check "선행은 선언했어도 dev 머지가 들어 있으면 실패" 1 "② 기준이 아닌 머지" "" -- bash scripts/check-mix.sh issue/42-dev 42
  # 선행 브랜치에 dev 가 섞임 → 뒤 이슈 실패
  body 50 "목적"; body 51 "선행: #50"
  mk issue/50-d prod "#50 d" docs/d2.md && git merge -q --no-ff origin/dev -m "dev 머지" && git push -q origin issue/50-d 2>/dev/null
  mk issue/51-e origin/issue/50-d "#51 e" docs/e.md
  check "선행 브랜치에 dev 가 섞임 → 뒤 이슈 실패(선행 검사 통과 못 함)" 1 "이어 쌓기 확인 실패" "이어 쌓기 허용" -- bash scripts/check-mix.sh issue/51-e 51
  body 52 "목적"; body 53 "선행: #52"
  mk issue/52-f prod "#52 f" docs/f.md && echo "// 다른 이슈" >> docs/f.md && git add -A && git commit -q -m "#77 끼어든 커밋" && git push -q origin issue/52-f 2>/dev/null
  mk issue/53-g origin/issue/52-f "#53 g" docs/g.md
  check "선행 브랜치에 다른 이슈 커밋이 섞임 → 실패" 1 "#52 가 아닌 커밋" "이어 쌓기 허용" -- bash scripts/check-mix.sh issue/53-g 53
  # 고리 · 본문 못 읽음 · 브랜치 없음
  body 70 "선행: #71"; body 71 "선행: #70"
  mk issue/70-r prod "#70 r" docs/r.md && mk issue/71-s origin/issue/70-r "#71 s" docs/s.md \
    && git checkout -q issue/70-r && git merge -q --no-ff origin/issue/71-s -m "#70 선행 #71 받음" && git push -q origin issue/70-r 2>/dev/null   # 서로 상대의 커밋을 가진 고리
  check "선행이 서로를 가리키는 고리 → 실패" 1 "고리" "이어 쌓기 허용" -- bash scripts/check-mix.sh issue/71-s 71
  mk issue/60-n origin/issue/20-a "#60 n" docs/n.md
  check "이슈 본문을 읽지 못함 → 통과시키지 않음" 1 "읽지 못함" "혼입 검사: 통과" -- bash scripts/check-mix.sh issue/60-n 60
  body 61 "선행: #62"
  mk issue/61-m origin/issue/20-a "#61 m" docs/m.md
  body 62 "목적"
  check "쌓은 커밋이 있는데 선행 브랜치가 없고 prod 에도 없음 → 실패(그 커밋은 허용되지 않음)" 1 "① 다른 이슈 커밋" "이어 쌓기 허용" -- bash scripts/check-mix.sh issue/61-m 61
  # 끝난 선행 — 선행 이슈가 prod 에 다 들어가 브랜치가 없어도 막지 않음(허용할 것이 없을 뿐)
  git checkout -q prod && echo "// 80" >> docs/p80.md && git add -A && git commit -q -m "#80 끝난 선행" && git push -q origin prod 2>/dev/null
  body 81 "선행: #80"
  mk issue/81-late prod "#81 late" docs/late.md
  check "끝난 선행(prod 에 있음) — 막지 않음 · 쌓지 않았으니 「이어 쌓음」 줄 없음" 0 "혼입 검사: 통과" "이어 쌓기" -- bash scripts/check-mix.sh issue/81-late 81
  pend() { ( . scripts/gh-lib.sh && stack_pending "$@" ); }
  # 「선행:」 읽기 — 번호 목록뿐인 줄만 선언 (issues.sh · review.sh 와 같은 함수)
  pn() { ( . scripts/gh-lib.sh && printf '%s\n' "$1" | pre_numbers | tr '\n' ' ' ); }
  check "선행 읽기 — 「선행: #1, #2」" 0 "1 2 " "" -- pn "선행: #1, #2"
  check "선행 읽기 — 「선행: #3 · #4」 · 공백 구분" 0 "3 4 " "" -- pn "목적
  선행 : #3 · #4"
  check "선행 읽기 — 「선행: 없음 (참고 #5)」 는 선언이 아님" 0 "" "5" -- pn "선행: 없음 (참고 #5)"
  check "선행 읽기 — 뒤에 설명이 붙어도 번호만 「선행: #20 (설명)」 → 20" 0 "20 " "" -- pn "선행: #20 (설명 #5)"
  check "선행 읽기 — 「선행: #20 — 설명」 → 20" 0 "20 " "5" -- pn "선행: #20 — 앞 이슈 #5 와 같이"
  check "선행 읽기 — 「선행: #20.」 → 20" 0 "20 " "" -- pn "선행: #20."
  check "선행 읽기 — 「선행: 없음 (참고 #n)」 → 없음" 0 "" "5" -- pn "선행: 없음 (참고 #5)"
  check "선행 읽기 — 「선행」 줄이 없으면 없음" 0 "" "1" -- pn "본문에 #1 만 언급"
  # 시작 전인 선행(브랜치 없음 · prod 에도 없음)이 함께 적혀 있어도, 받은 선행(#20)만 확인한다
  body 95 "선행: #20, #96"; body 96 "목적"; body 97 "선행: 없음 (참고 #20)"
  mk issue/95-two origin/issue/20-a "#95 two" docs/two.md
  check "시작 전인 선행이 함께 있어도 받은 선행만 허용 · 통과" 0 "이어 쌓기 허용 #20" "혼입 검사: 실패" -- bash scripts/check-mix.sh issue/95-two 95
  mk issue/97-note origin/issue/20-a "#97 note" docs/note.md
  check "「선행: 없음 (참고 #20)」 은 선언이 아님 → 실패" 1 "① 다른 이슈 커밋" "이어 쌓기 허용" -- bash scripts/check-mix.sh issue/97-note 97
  # 첫 커밋 전에 선행을 (다시) 받은 모양 — ③ 은 선행을 받은 머지를 첫째 부모로 건너 본다 (#1160)
  body 300 "목적"; body 301 "선행: #300"; body 302 "선행: #301"
  mk issue/300-a origin/prod "#300 a" docs/a300.md
  git checkout -q -b issue/301-b origin/prod && git merge -q --no-ff origin/issue/300-a -m "#301 선행 #300 받음"
  more issue/300-a "#300 더함" docs/a300.md
  git checkout -q issue/301-b && git merge -q --no-ff origin/issue/300-a -m "#301 선행 #300 받음" \
    && echo "// 301" >> docs/b301.md && git add -A && git commit -q -m "#301 b" && git push -q origin issue/301-b 2>/dev/null
  check "첫 커밋 전에 선행을 두 번 받은 브랜치(머지 둘 이어짐) → 통과" 0 "③ 시작점 OK" "③ 시작점이 기준 밖" -- bash scripts/check-mix.sh issue/301-b 301
  mk issue/302-c origin/issue/301-b "#302 c" docs/c302.md
  check "그런 브랜치를 선행으로 둔 브랜치 → 통과 · 선행의 선행도 허용" 0 "이어 쌓기 허용 #300(커밋 2) #301(커밋 1)" "혼입 검사: 실패" -- bash scripts/check-mix.sh issue/302-c 302
  # 막아야 하는 모양 — 선행을 받기 전에 dev · qa · 선언하지 않은 이슈를 받았다 · 부모가 셋인 머지
  body 303 "선행: #300"
  git checkout -q -b issue/303-d origin/prod && git merge -q --no-ff origin/dev -m "dev 머지" && git merge -q --no-ff origin/issue/300-a -m "#303 선행 #300 받음" \
    && echo "// 303" >> docs/d303.md && git add -A && git commit -q -m "#303 d" && git push -q origin issue/303-d 2>/dev/null
  check "dev 를 받은 뒤 선행을 받음 → 실패(dev 머지 · dev 커밋을 ①②가 막음)" 1 "② 기준이 아닌 머지" "혼입 검사: 통과" -- bash scripts/check-mix.sh issue/303-d 303
  body 304 "선행: #300"
  git checkout -q -b issue/304-e origin/prod && git merge -q --no-ff origin/issue/300-a -m "#304 선행 #300 받음" && git merge -q --no-ff origin/dev -m "dev 머지" \
    && echo "// 304" >> docs/e304.md && git add -A && git commit -q -m "#304 e" && git push -q origin issue/304-e 2>/dev/null
  check "선행을 받은 뒤 dev 를 받음 → 실패" 1 "② 기준이 아닌 머지" "혼입 검사: 통과" -- bash scripts/check-mix.sh issue/304-e 304
  body 305 "선행: #300"
  git checkout -q -b issue/305-f origin/prod && git merge -q --no-ff origin/issue/300-a -m "#305 선행 #300 받음" && git merge -q --no-ff origin/issue/20-a -m "선언 안 한 이슈 받음" \
    && echo "// 305" >> docs/f305.md && git add -A && git commit -q -m "#305 f" && git push -q origin issue/305-f 2>/dev/null
  check "선언하지 않은 이슈 브랜치를 받음 → 실패" 1 "② 기준이 아닌 머지" "혼입 검사: 통과" -- bash scripts/check-mix.sh issue/305-f 305
  body 306 "선행: #300 #30"
  git checkout -q -b issue/306-g origin/prod && git merge -q --no-ff origin/issue/300-a origin/issue/30-x -m "#306 선행 둘 받음(부모 셋)" \
    && echo "// 306" >> docs/g306.md && git add -A && git commit -q -m "#306 g" && git push -q origin issue/306-g 2>/dev/null
  check "부모가 셋인 머지로 선행을 받음 → ③ 실패(멈추지 않음)" 1 "③ 시작점이 기준 밖" "③ 시작점 OK" -- bash scripts/check-mix.sh issue/306-g 306
  # ③ 의 시작점 판정 함수 — 첫 커밋 전에 dev 가 섞이면 첫 커밋이 dev 의 커밋이라 ③ 이 아니라 ①② 가 막는다. 거슬러 올라가는 판정 자체는 함수를 직접 불러 본다
  sv() { ( . scripts/gh-lib.sh && if stack_start_ok "$@"; then echo OK; else echo NG; fi ); }
  check "시작점 판정 — 선행을 두 번 받은 머지 둘 → 거슬러 올라가 기준에 닿음" 0 "OK" "NG" -- sv origin/issue/301-b^ origin/prod origin/issue/300-a
  check "시작점 판정 — 허용한 선행 끝을 안 주면 선행을 받은 머지는 통과하지 못함" 0 "NG" "OK" -- sv origin/issue/301-b^ origin/prod
  check "시작점 판정 — dev 에서 시작한 뒤 선행을 받음 → dev 머지를 만나 실패" 0 "NG" "OK" -- sv origin/issue/303-d^ origin/prod origin/issue/300-a
  check "시작점 판정 — 선행을 받은 뒤 dev 를 받음 → 실패" 0 "NG" "OK" -- sv origin/issue/304-e^ origin/prod origin/issue/300-a
  check "시작점 판정 — 선언하지 않은 이슈 브랜치를 받음 → 실패" 0 "NG" "OK" -- sv origin/issue/305-f^ origin/prod origin/issue/300-a
  check "시작점 판정 — 부모가 셋인 머지 → 실패(멈추지 않음)" 0 "NG" "OK" -- sv origin/issue/306-g^ origin/prod origin/issue/300-a origin/issue/30-x
  check "시작점 판정 — 기준 안의 커밋은 그대로 통과" 0 "OK" "NG" -- sv origin/prod origin/prod
  # dev · qa 의 PR 머지 커밋도 「첫째 부모 = 이전 dev, 둘째 부모 = 이슈 끝」이라 선행을 받은 머지와 모양이 같다 — dev · qa 에서 시작한 브랜치는 실패해야 한다 (#1160)
  # dev · qa 에는 prod 와 허용한 선행(#320)만 머지된 상태로 만들고 시험이 끝나면 되돌린다
  local OLDDEV; OLDDEV="$(git rev-parse origin/dev)"
  body 320 "목적"; body 321 "선행: #320"; body 322 "선행: #320"; body 323 "선행: #320"
  mk issue/320-a origin/prod "#320 a" docs/a320.md
  git checkout -q -b dev-x origin/prod && git merge -q --no-ff origin/issue/320-a -m "Merge PR #320 → dev" && git push -q -f origin dev-x:dev 2>/dev/null
  git checkout -q -b issue/321-b dev-x && echo "// 321" >> docs/b321.md && git add -A && git commit -q -m "#321 b" && git push -q origin issue/321-b 2>/dev/null
  check "dev 에서 시작(dev 에는 prod · 허용한 선행만 머지됨) → 실패 — 40c3279 에서는 통과하던 모양" 1 "③ 시작점이 기준 밖" "혼입 검사: 통과" -- bash scripts/check-mix.sh issue/321-b 321
  git push -q -f origin "$OLDDEV:refs/heads/dev" 2>/dev/null; git push -q -f origin dev-x:qa 2>/dev/null
  git checkout -q -b issue/322-c dev-x && echo "// 322" >> docs/c322.md && git add -A && git commit -q -m "#322 c" && git push -q origin issue/322-c 2>/dev/null
  check "qa 에서 시작 → 실패" 1 "③ 시작점이 기준 밖" "혼입 검사: 통과" -- bash scripts/check-mix.sh issue/322-c 322
  # 정상: 선행을 받은 머지 뒤에 커밋한 브랜치가 dev 에 PR 머지로 들어간 뒤 다시 검사해도 통과(그 머지는 dev 의 둘째 부모 쪽)
  git push -q -f origin dev-x:dev 2>/dev/null
  git checkout -q -b issue/323-d origin/prod && git merge -q --no-ff origin/issue/320-a -m "#323 선행 #320 받음" && echo "// 323" >> docs/d323.md && git add -A && git commit -q -m "#323 d" && git push -q origin issue/323-d 2>/dev/null
  git checkout -q dev-x && git merge -q --no-ff origin/issue/323-d -m "Merge PR #323 → dev" && git push -q -f origin dev-x:dev 2>/dev/null
  git push -q -f origin dev-x:qa 2>/dev/null
  check "정상 이어 쌓기 브랜치가 dev · qa 에 PR 머지된 뒤 다시 검사해도 통과" 0 "③ 시작점 OK" "혼입 검사: 실패" -- bash scripts/check-mix.sh issue/323-d 323
  git push -q -f origin "$OLDDEV:refs/heads/dev" 2>/dev/null; git push -q -f origin prod:qa 2>/dev/null
  # 선행이 없는 이슈 — 첫 커밋 전에 prod 를 받은 모양은 ② 와 지침이 허용하는 모양이라 통과 · 핫픽스(--base 태그)는 고치기 전과 같음
  body 340 "목적"
  git checkout -q -b issue/340-p origin/prod~1 && git merge -q --no-ff origin/prod -m "prod 받음" && echo "// 340" >> docs/p340.md && git add -A && git commit -q -m "#340 p" && git push -q origin issue/340-p 2>/dev/null
  check "선행 없는 이슈 — 첫 커밋 전에 prod 를 받은 모양 → 통과" 0 "③ 시작점 OK" "이어 쌓기" -- bash scripts/check-mix.sh issue/340-p 340
  git tag PROD-20261204-01 origin/prod
  git checkout -q -b hotfix/350-fix PROD-20261204-01 && echo "// 350" >> docs/h350.md && git add -A && git commit -q -m "#350 fix" && git push -q origin hotfix/350-fix 2>/dev/null
  check "핫픽스(--base 태그) — 태그에서 분기 → 통과" 0 "혼입 검사: 통과" "" -- bash scripts/check-mix.sh hotfix/350-fix 350 --base PROD-20261204-01
  body 351 "목적"
  git checkout -q -b hotfix/351-fix PROD-20261204-01 && git merge -q --no-ff origin/dev -m "dev 머지" && echo "// 351" >> docs/h351.md && git add -A && git commit -q -m "#351 fix" && git push -q origin hotfix/351-fix 2>/dev/null
  check "핫픽스(--base 태그) — dev 를 받았으면 실패" 1 "✗ ② 기준이 아닌 머지" "혼입 검사: 통과" -- bash scripts/check-mix.sh hotfix/351-fix 351 --base PROD-20261204-01
  # 이슈 브랜치(issue/)가 아닌 핫픽스는 브랜치 목록 밖이라 따로 받아야 한다(#1246) — 핫픽스 커밋을 qa 에 머지한 뒤 그 qa 를 다시 핫픽스에 머지 · qa 머지 커밋에서 바로 분기, 두 모양 모두 ① 은 0건이라 ② · ③ 만 막는다
  body 352 "목적"; body 353 "목적"
  git checkout -q -b hotfix/352-fix PROD-20261204-01 && echo "// 352" >> docs/h352.md && git add -A && git commit -q -m "#352 fix" && git push -q origin hotfix/352-fix 2>/dev/null
  git checkout -q -b qtmp origin/prod && git merge -q --no-ff origin/hotfix/352-fix -m "Merge PR #352 → qa" && git push -q -f origin qtmp:qa 2>/dev/null
  git checkout -q hotfix/352-fix && git merge -q --no-ff origin/qa -m "qa 받음" && git push -q origin hotfix/352-fix 2>/dev/null
  check "핫픽스 — 핫픽스를 머지한 qa 를 다시 받으면 ② 실패(① 은 0건)" 1 "✗ ② 기준이 아닌 머지" "혼입 검사: 통과" -- bash scripts/check-mix.sh hotfix/352-fix 352 --base PROD-20261204-01
  body 354 "목적"
  git checkout -q -b hotfix/354-a PROD-20261204-01 && echo "// 354a" >> docs/h354.md && git add -A && git commit -q -m "#354 a" && git push -q origin hotfix/354-a 2>/dev/null
  git checkout -q -b qtmp2 origin/prod && git merge -q --no-ff origin/hotfix/354-a -m "Merge PR #354 → qa" && git push -q -f origin qtmp2:qa 2>/dev/null
  git checkout -q -b hotfix/354-b origin/qa && echo "// 354b" >> docs/h354.md && git add -A && git commit -q -m "#354 b" && git push -q origin hotfix/354-b 2>/dev/null
  check "핫픽스 — qa 머지 커밋에서 바로 분기해도 실패(① 은 0건 · 통과로 새지 않음)" 1 "✓ ① 다른 이슈 커밋 0건" "혼입 검사: 통과" -- bash scripts/check-mix.sh hotfix/354-b 354 --base PROD-20261204-01
  git checkout -q prod; git push -q -f origin prod:qa 2>/dev/null; git branch -q -D qtmp qtmp2 2>/dev/null
  # 선행을 받은 머지 커밋이 자동 머지와 다르게 만든 파일 — 충돌을 손으로 푼 파일은 ④ · 카드의 🟡 확인에 보인다
  body 200 "목적"; body 201 "선행: #200"
  mk issue/200-p prod "#200 p" docs/zz.md && mk issue/201-q origin/issue/200-p "#201 q" docs/y1.md \
    && printf 'mine\n' > docs/zz.md && git add -A && git commit -q -m "#201 같은 파일" && git push -q origin issue/201-q 2>/dev/null
  more issue/200-p "#200 더함" docs/zz.md
  git checkout -q issue/201-q && { git merge --no-ff origin/issue/200-p -m "#201 선행 #200 받음" >/dev/null 2>&1; printf 'resolved\n' > docs/zz.md; git add -A; git commit -q -m "#201 선행 #200 받음"; git push -q origin issue/201-q 2>/dev/null; }
  check "선행을 받은 머지 커밋이 충돌을 손으로 푼 파일 → ④ 에 🟡 확인으로 보임 · 마지막 줄에도" 0 "🟡 확인 ④ 선행을 받은 머지 커밋이 자동 머지와 다르게 만든 파일 1건" "혼입 검사: 실패" -- bash scripts/check-mix.sh issue/201-q 201
  grep -qF '선행 머지 1(🟡 확인: docs/zz.md)' <<< "$OUT" && ok "마지막 줄에 「선행 머지 1(🟡 확인: docs/zz.md)」" || bad "마지막 줄에 선행 머지 확인이 없음" "$(printf '%s' "$OUT" | tail -2)"
  # 선행이 대상에 있는 것은 조상 관계로 — 같은 제목의 복사본(cherry-pick)이 있어도 원본 커밋이 없으면 없는 것
  body 25 "목적"; body 26 "선행: #25"
  mk issue/25-p prod "#25 p" docs/p25.md && mk issue/26-q origin/issue/25-p "#26 q" docs/q26.md
  git checkout -q dev-tmp && git fetch -q origin && git reset -q --hard origin/dev && git cherry-pick origin/issue/25-p >/dev/null 2>&1 && git push -q origin dev-tmp:dev 2>/dev/null && git fetch -q origin
  check "제목이 같은 복사본(cherry-pick)만 dev 에 있으면 선행이 없는 것으로 봄" 1 "25" "" -- pend issue/26-q 26 dev
  git checkout -q dev-tmp && git commit -q --allow-empty -m "Revert 시험" -m "#25 p" && git push -q origin dev-tmp:dev 2>/dev/null && git fetch -q origin
  check "본문 줄에 「#25 p」 가 있는 커밋만 있어도 선행이 없는 것으로 봄" 1 "25" "" -- pend issue/26-q 26 dev
  git checkout -q dev-tmp && git merge -q --no-ff origin/issue/25-p -m "PR 머지" && git push -q origin dev-tmp:dev 2>/dev/null && git fetch -q origin
  check "원본 커밋이 dev 에 들어가면 통과" 0 "" "25" -- pend issue/26-q 26 dev
  # 대상 브랜치 확인 — 선행 커밋이 dev · qa · prod 에 있는지 (stack_pending)
  git fetch -q origin
  check "선행이 dev 에 없으면 멈춤 — 어느 이슈가 먼저인지 알림" 1 "20" "" -- pend issue/21-b 21 dev
  git checkout -q -f dev-tmp && git merge -q --no-ff origin/issue/20-a -m "PR 머지" && git push -q origin dev-tmp:dev 2>/dev/null && git fetch -q origin
  check "선행이 dev 에 들어가면 통과" 0 "" "20" -- pend issue/21-b 21 dev
  check "선행이 qa 에 없으면 qa PR 멈춤" 1 "20" "" -- pend issue/21-b 21 qa
  check "선행이 prod 에 없으면 prod PR 멈춤" 1 "20" "" -- pend issue/21-b 21 prod
  check "이어 쌓지 않은 이슈는 대상 확인 없음(4)" 4 "" "" -- pend issue/40-plain 40 prod
  check "선행을 읽지 못하면 대상 확인도 통과시키지 않음" 2 "읽지 못함" "" -- pend issue/60-n 60 dev
  # pr.sh — 이어 쌓은 이슈는 선행이 대상에 있어야 PR 이 진행된다 (dev 는 머지할 때 · qa · prod 는 올릴 때) · 변경 목록은 이 이슈의 커밋만
  check "pr.sh dev --merge — 선행이 dev 에 있으면 진행" 0 "선행 이슈 커밋이 origin/dev 에 있음" "" -- bash scripts/pr.sh issue/21-b 21 dev --merge --dry-run
  check "pr.sh — 본문 변경 목록은 이 이슈의 커밋만(앞 이슈 커밋 · 이어 쌓기 안내)" 0 "- #21 b" "- #20 a" -- bash scripts/pr.sh issue/21-b 21 dev --dry-run
  check "pr.sh qa — 선행이 qa 에 없어도 PR 은 미리 올림(#1205) · 충돌 확인 · 빌드 확인은 「승인 때 확인」" 0 "미리 올림" "멈춤" -- bash scripts/pr.sh issue/21-b 21 qa --dry-run
  grep -qF "빌드 확인: 승인 때 확인 (앞 장 #20 이 qa 에 든 뒤" <<< "$OUT" && ok "pr.sh qa — 본문에 「빌드 확인: 승인 때 확인」 줄(앞 장 번호 포함)" || bad "본문에 승인 때 확인 줄이 없음" "$(printf '%s' "$OUT" | tail -8)"
  grep -qF "충돌 사전 확인: 건너뜀 — 승인 때 확인" <<< "$OUT" && ok "pr.sh qa — 앞 장이 빠진 qa 와의 충돌 사전 확인은 건너뜀" || bad "충돌 사전 확인을 건너뛰지 않음" "$(printf '%s' "$OUT" | tail -8)"
  # pr.sh 가 보안 검사에 앞 이슈 끝을 실제로 넘기는지(--prior · #1284) — 앞 이슈(#70)에 「확인」 줄 하나 · 그 위의 #71 은 문서만
  body 70 "목적"; body 71 "선행: #70"
  git checkout -q -b issue/70-s prod && printf 'class S70 { void up(MultipartFile f) {} }\n' > backend/src/main/java/S70.java && git add -A && git commit -q -m "#70 s" && git push -q origin issue/70-s 2>/dev/null \
    && mk issue/71-t origin/issue/70-s "#71 t" docs/t71.md || bad "--prior 시험 브랜치 준비 실패"
  check "pr.sh qa — (정상 #1284) 이어 쌓은 이슈의 보안 검사에 앞 이슈 끝을 넘겨 본문 보안 줄에 「앞 이슈에서 본 것」이 따로 나옴" 0 "확인 0건 · 앞 이슈에서 본 것 1건" "확인 1건" -- bash scripts/pr.sh issue/71-t 71 qa --dry-run
  check "pr.sh prod — 선행이 prod 에 없으면 멈춤" 1 "선행 #20" "[--dry-run] PR:" -- bash scripts/pr.sh issue/21-b 21 prod --dry-run
  check "pr.sh qa+prod — 쌓은 AI 도구 변경은 선행이 prod 에 없으면 시작할 때 멈추고 qa PR 도 만들지 않음(#1205)" 1 "qa · prod PR 을 만들지 않고 멈춤" "qa PR 은 이미 올라감" -- bash scripts/pr.sh issue/21-b 21 qa+prod --dry-run
  PATH="$OLDPATH"; unset FAKE_BODY_DIR NO_FETCH
  cd "$HERE" || true
}
# ============================================================ 승인 멈춤 — 선행이 대상에 없으면 승인하지 않는다
t_stackapprove() {
  echo "[stack] 승인 직전 재확인 — 선행이 qa 에 없으면 멈춤 (#1141)"
  mkrepo sa || { bad "승인 시험 레포 준비 실패"; return; }
  local work="$W/sa/work" stub="$W/sa/stub" BD="$W/sa/bodies"
  mkdir -p "$stub" "$BD"
  cat > "$stub/gh" <<'STUBEOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "api repos/"*"/pulls/"*"/reviews") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "issue view") f="$FAKE_BODY_DIR/$3"; [ -f "$f" ] && cat "$f" || exit 1 ;;
  "pr view")
    case "$*" in
      *"--json body"*) if [ -f "$STUB_BODYF" ]; then cat "$STUB_BODYF"; else printf '%s\n' "${STUB_BODY:-}"; fi ;;
      *mergeable,headRefOid*) printf '%s\t%s\n' "${STUB_MG:-MERGEABLE}" "$STUB_SHA" ;;
      *author*) printf 'OPEN\t%s\tauthor\t%s\t%s\tfalse\t제목\n' "$STUB_BASE" "$STUB_HR" "$STUB_SHA" ;;
      *) printf 'OPEN\t%s\t%s\t%s\tfalse\n' "$STUB_BASE" "$STUB_HR" "$STUB_SHA" ;;
    esac ;;
  "pr merge") if [ -f "$STUB_MERGEFAIL" ]; then rm -f "$STUB_MERGEFAIL"; echo "merge 실패(시험용)" >&2; exit 1; fi; echo "MERGE $3" >> "$STUB_LOG"
    # STUB_REALMERGE(#1284) — 1: origin 의 qa 에 실제로 머지 커밋을 올린다(GitHub 이 하는 머지를 흉내) · diff: 내용이 다른 머지 커밋을 올린다(빌드한 것과 다른 실제 결과)
    case "${STUB_REALMERGE:-}" in
      1) git fetch -q origin qa && c="$(git commit-tree "$(git merge-tree --write-tree origin/qa "$STUB_SHA")" -p origin/qa -p "$STUB_SHA" -m 머지)" && git push -q origin "$c:refs/heads/qa" 2>/dev/null ;;
      diff) git fetch -q origin qa && c="$(git commit-tree "$(git rev-parse 'origin/qa^{tree}')" -p origin/qa -p "$STUB_SHA" -m 머지)" && git push -q origin "$c:refs/heads/qa" 2>/dev/null ;;
    esac ;;
  "pr edit") cp "$5" "$STUB_EDIT"; cp "$5" "$STUB_BODYF" ;;
  "issue comment") exit 0 ;;
  *) exit 1 ;;
esac
STUBEOF
  chmod +x "$stub/gh"
  (
    cd "$work" || exit 1
    export PATH="$stub:$PATH" STUB_LOG="$W/sa/log" STUB_EDIT="$W/sa/edit" STUB_BODYF="$W/sa/bodyf" STUB_MERGEFAIL="$W/sa/mergefail" FAKE_BODY_DIR="$BD"; : > "$STUB_LOG"
    setbody() { rm -f "$STUB_BODYF" "$STUB_EDIT"; export STUB_BODY="$1"; }   # 본문 바꿔 놓기(앞 번에 고친 본문도 지움)
    WAITB=$'## 검사 결과\n- 충돌 확인: 없음\n- 빌드 확인: 승인 때 확인 (앞 장 #20 이 qa 에 든 뒤)\n\n## 기타\n- 메모'
    ap() {   # ap <대상> <head> [옵션…]
      local s; s="$(git rev-parse "origin/$2")"
      STUB_BASE="$1" STUB_HR="$2" STUB_SHA="$s" bash scripts/review.sh approve "$1" pr:43 --head "$s" "${@:3}"
    }
    printf '목적\n' > "$BD/20"; printf '선행: #20\n' > "$BD/21"
    branch "$work" issue/20-a prod docs/a.md "#20 앞" || exit 1
    git checkout -q -b issue/21-b origin/issue/20-a && echo "// b" >> docs/a.md && git commit -qam "#21 뒤" && git push -q origin issue/21-b 2>/dev/null || exit 1
    check "선행(#20)이 qa 에 없으면 qa 승인 · 머지 → 멈춤" 1 "20" "머지 완료" -- ap qa issue/21-b --merge
    [ ! -s "$STUB_LOG" ] && ok "멈춤 — 머지 호출 없음" || bad "멈춰야 하는데 머지됨" "$(cat "$STUB_LOG")"
    # 커밋 목록을 읽는 git 이 실패하면(#1236) 「쌓지 않은 이슈」로 읽고 지나가지 않고 확인 못 함으로 멈춘다 — 가짜 git 은 이 명령에만(PATH)
    mkdir -p "$W/sa/gitbin"
    printf '#!/usr/bin/env bash\nif [ -n "${FAKE_GIT_FAIL:-}" ] && [[ "$*" == *"$FAKE_GIT_FAIL"* ]]; then n=0; [ -z "${FAKE_GIT_CNT:-}" ] || { n="$(cat "$FAKE_GIT_CNT" 2>/dev/null || echo 0)"; echo $((n+1)) > "$FAKE_GIT_CNT"; }; if [ "$n" -ge "${FAKE_GIT_SKIP:-0}" ]; then echo "fatal: fake git failure" >&2; exit 128; fi; fi\nexec "$REAL_GIT" "$@"\n' > "$W/sa/gitbin/git"; chmod +x "$W/sa/gitbin/git"
    : > "$STUB_LOG"
    : > "$W/sa/gcnt"; echo 0 > "$W/sa/gcnt"
    check "승인 직전 재확인 — 이슈 브랜치의 커밋 목록을 읽는 git 이 실패 → 승인하지 않고 멈춤(되돌림 판정 단계)(같은 명령 안에서는 한 번 받은 커밋 관계를 나눠 쓰므로 그 한 번의 읽기가 실패)" 1 "확인하지 못함" "머지 완료" -- env REAL_GIT="$(command -v git)" PATH="$W/sa/gitbin:$PATH" FAKE_GIT_FAIL="--format=%H|%P|%s" FAKE_GIT_CNT="$W/sa/gcnt" bash -c 's="$(git rev-parse origin/issue/21-b)"; STUB_BASE=qa STUB_HR=issue/21-b STUB_SHA="$s" bash scripts/review.sh approve qa pr:43 --head "$s" --merge'
    [ ! -s "$STUB_LOG" ] && ok "커밋 목록 읽기 실패 — 머지 호출 없음" || bad "읽지 못했는데 머지됨" "$(cat "$STUB_LOG")"
    check "--dry-run 은 알리기만 함(앞 장이 머지 전일 수 있음) · 머지 호출 없음" 0 "사전 확인이라 알리기만 함" "머지 완료" -- ap qa issue/21-b --merge --dry-run
    git push -q origin issue/21-b:refs/heads/conflict/21-qa 2>/dev/null
    check "conflict/ 머리의 PR 도 선행이 qa 에 없으면 멈춤" 1 "20" "머지 완료" -- ap qa conflict/21-qa --merge
    # 본문이 바뀌어 「선행:」 줄이 없어지면 선행 커밋이 허용되지 않음 → 혼입으로 멈춤
    printf '목적\n' > "$BD/21"
    check "PR 뒤에 본문에서 선행이 빠지면 → 혼입 검사로 멈춤" 1 "혼입 검사 실패" "머지 완료" -- ap qa issue/21-b --merge
    printf '선행: #20\n' > "$BD/21"
    local oldqa; oldqa="$(git rev-parse origin/qa)"
    git checkout -q qa && git merge -q --no-ff -m "#20 qa" origin/issue/20-a && git push -q origin qa 2>/dev/null || exit 1
    # 쌓은 이슈 qa PR 의 승인 때 빌드 확인 (#1205) — 머지 결과 refs/pull/43/merge 는 PR 이 GitHub 에서 계산한 것(여기서는 같은 모양으로 만들어 origin 에 둠)
    mkref() { local c; git fetch -q origin 2>/dev/null; c="$(git commit-tree "$(git merge-tree --write-tree "$1" "origin/$2")" -p "$1" -p "origin/$2" -m sim)" && git push -q -f origin "$c:refs/pull/43/merge" 2>/dev/null; }
    export STUB_REALMERGE=1   # (#1284) 머지 뒤 실제 머지 커밋과 견주므로 가짜 gh 의 머지가 origin 의 qa 에 실제 머지 커밋을 올린다 — 이 구역 끝에서 qa 를 처음으로 되돌린다
    setbody "$WAITB"
    : > "$STUB_LOG"
    mkref "$oldqa" issue/21-b || exit 1
    # (#1284) GitHub 의 머지 결과가 앞 장이 들기 전 옛 qa 기준이면 기다려도 풀리지 않았다 — GitHub 결과를 기다리지 않고 늘 지금의 qa 와 승인한 HEAD 를 여기서 합친 결과로 빌드하고 이어서 머지한다.
    # 가짜 check-build 는 받은 커밋 · 두 부모 · 트리를 적어 둔다(무엇으로 빌드했는지 본다). 가짜 gh 의 머지는 STUB_REALMERGE 일 때 origin 의 qa 에 실제 머지 커밋을 올린다.
    cp scripts/check-build.sh "$W/sa/cb.orig"
    local qa1 h21; qa1="$(git rev-parse origin/qa)"; h21="$(git rev-parse origin/issue/21-b)"
    printf '#!/usr/bin/env bash\ngit rev-parse "$1" "$1^1" "$1^2" > "%s" 2>/dev/null\necho "검사 결과: 통과 (시험용)"\nexit 0\n' "$W/sa/cb.args" > scripts/check-build.sh
    check "(정상 #1284) 머지 결과가 옛 qa 기준이어도 여기서 합친 결과로 빌드 확인 → PR 을 닫았다 열지 않고 머지 완료" 0 "머지 완료 → qa" "빌드 확인이 안 됨" -- ap qa issue/21-b --merge
    grep -qF "여기서 합친 결과(" <<< "$OUT" && grep -qF "MERGE 43" "$STUB_LOG" && ok "(정상 #1284) 옛 qa 기준 — 여기서 합쳤다고 알리고 머지 호출 1번" || bad "옛 qa 기준 처리가 다름" "$OUT"
    [ "$(sed -n 2p "$W/sa/cb.args" 2>/dev/null)" = "$qa1" ] && [ "$(sed -n 3p "$W/sa/cb.args" 2>/dev/null)" = "$h21" ] && ok "(경계 #1284) 빌드에 넘긴 커밋의 부모 = 지금의 qa · 승인한 HEAD (옛 qa 기준 결과로 빌드하지 않음)" || bad "빌드에 넘긴 커밋이 다름" "$(cat "$W/sa/cb.args" 2>/dev/null) / qa $qa1 / head $h21"
    grep -qF -- "- 빌드 확인: qa 머지 결과 · " "$STUB_EDIT" 2>/dev/null && ok "(정상 #1284) 머지 뒤 실제 결과가 빌드한 것과 같아 통과 줄을 본문에 씀" || bad "통과 줄이 안 써짐" "$(cat "$STUB_EDIT" 2>/dev/null)"
    git push -q -f origin "$qa1:refs/heads/qa" 2>/dev/null; git fetch -q origin; : > "$STUB_LOG"; setbody "$WAITB"
    STUB_REALMERGE=diff check "(예외 #1284) 머지 뒤 실제 머지 결과가 빌드한 것과 다르면 실패로 끝냄 — 「머지는 이미 됐음 · 빌드 확인이 안 됨」" 1 "머지는 이미 됐음 · 빌드 확인이 안 됨" "" -- ap qa issue/21-b --merge
    [ ! -e "$STUB_EDIT" ] && grep -qF "다음 할 일" <<< "$OUT" && ok "(예외 #1284) 실제 결과가 다름 — 통과 줄을 쓰지 않고 다음 할 일을 알림" || bad "다른 결과 처리가 다름" "$OUT"
    git push -q -f origin "$qa1:refs/heads/qa" 2>/dev/null; git fetch -q origin; : > "$STUB_LOG"; setbody "$WAITB"
    # 진짜 충돌 — qa 에 같은 자리를 다르게 바꾼 커밋이 들어옴(머지 결과 ref 는 옛것 그대로)
    git clone -q "$W/sa/origin.git" "$W/sa/cf" 2>/dev/null && git -C "$W/sa/cf" checkout -q qa && echo "// 다른 변경" >> "$W/sa/cf/docs/a.md" && git -C "$W/sa/cf" -c user.name=t -c user.email=t@t commit -qam "#99 qa 의 다른 변경" && git -C "$W/sa/cf" push -q origin qa 2>/dev/null || exit 1
    git fetch -q origin
    check "(예외 #1284) 지금의 qa 와 진짜 충돌이면 여기서 합치지 못해 머지하지 않고 멈춤" 1 "합치면 충돌" "머지 완료" -- ap qa issue/21-b --merge
    [ ! -s "$STUB_LOG" ] && [ ! -e "$STUB_EDIT" ] && ok "(예외 #1284) 진짜 충돌 — 머지 호출 없음 · 본문 그대로" || bad "충돌인데 머지됨" "$(cat "$STUB_LOG")"
    git push -q -f origin "$qa1:refs/heads/qa" 2>/dev/null; git fetch -q origin; : > "$STUB_LOG"; setbody "$WAITB"
    # GitHub 이 충돌이라고 답하면 여기서는 깨끗이 합쳐져도 멈춘다
    STUB_MG=CONFLICTING check "(예외 #1284) GitHub 이 충돌이라고 답하면 여기서 깨끗이 합쳐져도 머지하지 않음" 1 "머지할 수 없는 상태(CONFLICTING)" "머지 완료" -- ap qa issue/21-b --merge
    [ ! -s "$STUB_LOG" ] && ok "(예외 #1284) GitHub 충돌 답 — 머지 호출 없음" || bad "GitHub 이 충돌이라는데 머지됨" "$(cat "$STUB_LOG")"
    # GitHub 의 머지 결과가 지금의 qa 기준으로 와 있어도 그것을 쓰지 않는다 — 길은 하나(여기서 합친 결과)
    mkref origin/qa issue/21-b || exit 1
    rm -f "$W/sa/cb.args"
    check "(경계 #1284) GitHub 의 머지 결과가 지금의 qa 기준으로 있어도 여기서 합친 결과 한 길로 확인 · 머지" 0 "머지 완료 → qa" "빌드 확인이 안 됨" -- ap qa issue/21-b --merge
    [ -s "$W/sa/cb.args" ] && [ "$(sed -n 1p "$W/sa/cb.args")" != "$(git ls-remote origin refs/pull/43/merge | cut -f1)" ] && [ "$(sed -n 2p "$W/sa/cb.args")" = "$qa1" ] && [ "$(sed -n 3p "$W/sa/cb.args")" = "$h21" ] && ok "(경계 #1284) 빌드에 넘긴 커밋은 GitHub 의 머지 결과가 아니라 여기서 합친 것(부모 = 지금의 qa · 승인한 HEAD)" || bad "빌드에 넘긴 커밋이 다름" "$(cat "$W/sa/cb.args" 2>/dev/null)"
    git push -q -f origin "$qa1:refs/heads/qa" 2>/dev/null; git fetch -q origin
    : > "$STUB_LOG"; setbody "$WAITB"
    printf '#!/usr/bin/env bash\necho "컴파일 실패(시험용)" >&2\necho "검사 결과: 실패 (시험용)"\nexit 1\n' > scripts/check-build.sh
    check "승인 때 빌드 확인 — 합친 결과의 빌드가 실패하면 머지하지 않음" 1 "승인 때 빌드 확인 실패" "머지 완료" -- ap qa issue/21-b --merge
    [ ! -s "$STUB_LOG" ] && ok "빌드 실패 — 머지 호출 없음" || bad "빌드가 실패했는데 머지됨" "$(cat "$STUB_LOG")"
    grep -qF "빌드 확인: qa 머지 결과 실패" "$STUB_EDIT" 2>/dev/null && ok "빌드 실패 — 본문 빌드 줄이 「실패」로 바뀜(다음 카드가 🔴)" || bad "빌드 실패인데 본문 줄이 안 바뀜" "$(cat "$STUB_EDIT" 2>/dev/null)"
    grep -qF "## 기타" "$STUB_EDIT" 2>/dev/null && grep -qF -- "- 충돌 확인: 없음" "$STUB_EDIT" && ok "본문의 다른 줄 · 절은 그대로 두고 빌드 줄만 바뀜" || bad "본문의 다른 부분이 바뀜" "$(cat "$STUB_EDIT" 2>/dev/null)"
    : > "$STUB_LOG"
    check "「실패」로 바뀐 뒤 같은 명령을 다시 돌려도 머지하지 않음(다시 빌드해 실패)" 1 "승인 때 빌드 확인 실패" "머지 완료" -- ap qa issue/21-b --merge
    [ ! -s "$STUB_LOG" ] && ok "같은 명령을 다시 — 머지 호출 없음" || bad "다시 돌렸더니 머지됨" "$(cat "$STUB_LOG")"
    # 판정하지 못한 경우(종료 코드 2 · 「검사 결과: 실패」 없는 1)는 「실패」로 쓰지 않고 본문도 그대로
    setbody "$WAITB"
    printf '#!/usr/bin/env bash\necho "git 오류(시험용)" >&2\nexit 2\n' > scripts/check-build.sh
    check "승인 때 빌드 확인 — 종료 코드 2 는 판정 못 함 → 머지하지 않음" 1 "판정하지 못함" "머지 완료" -- ap qa issue/21-b --merge
    [ ! -s "$STUB_LOG" ] && [ ! -e "$STUB_EDIT" ] && ok "종료 코드 2 — 머지 없음 · 본문은 그대로(실패로 쓰지 않음)" || bad "종료 코드 2 처리가 다름" "$(cat "$STUB_LOG" "$STUB_EDIT" 2>/dev/null)"
    printf '#!/usr/bin/env bash\necho "검사 폴더 오류(시험용)" >&2\nexit 1\n' > scripts/check-build.sh
    check "승인 때 빌드 확인 — 「검사 결과: 실패」 없는 종료 코드 1 도 판정 못 함 → 머지하지 않음" 1 "판정하지 못함" "머지 완료" -- ap qa issue/21-b --merge
    [ ! -s "$STUB_LOG" ] && [ ! -e "$STUB_EDIT" ] && ok "「실패」 글이 없는 1 — 머지 없음 · 본문은 그대로" || bad "처리가 다름" "$(cat "$STUB_LOG" "$STUB_EDIT" 2>/dev/null)"
    setbody "$WAITB"
    local qa0; qa0="$(git rev-parse origin/qa)"
    printf '#!/usr/bin/env bash\nc="$(git commit-tree "$(git rev-parse origin/qa^{tree})" -p origin/qa -m bump)" && git push -q origin "$c:refs/heads/qa" 2>/dev/null\nexit 0\n' > scripts/check-build.sh
    check "승인 때 빌드 확인 — 빌드하는 동안 qa 가 바뀌면 머지하지 않음" 1 "빌드하는 동안 qa 가 바뀜" "머지 완료" -- ap qa issue/21-b --merge
    [ ! -s "$STUB_LOG" ] && ok "빌드 중 qa 가 바뀜 — 머지 호출 없음" || bad "qa 가 바뀌었는데 머지됨" "$(cat "$STUB_LOG")"
    grep -qF "실패가 아님 · 합친 결과가 달라져" <<< "$OUT" && [ ! -e "$STUB_EDIT" ] && ok "빌드 중 qa 가 바뀜 — 실패가 아니라 「다시」 안내 · 본문은 그대로" || bad "qa 변경 안내 · 본문 변경 확인" "$OUT"
    git push -q -f origin "$qa0:refs/heads/qa" 2>/dev/null; cp "$W/sa/cb.orig" scripts/check-build.sh
    git push -q origin ":refs/pull/43/merge" 2>/dev/null
    # 쌓은 이슈(git 으로 앞 장 커밋이 보임)는 본문의 글과 상관없이 항상 돌린다 — 본문의 「통과」 · 「건너뜀」 글을 믿고 건너뛰지 않는다
    # (#1284) 머지 결과 ref 가 없어도 여기서 합친 결과로 빌드하므로 「돌렸다」는 것은 빌드가 실패했을 때 머지하지 않는 것으로 본다(가짜 check-build 가 실패를 냄 · 돌리지 않았다면 머지됨)
    printf '#!/usr/bin/env bash\necho "검사 결과: 실패 (시험용)"\nexit 1\n' > scripts/check-build.sh
    setbody $'## 검사 결과\n- 빌드 확인: qa 머지 결과 · 건너뜀 (임시로 줄여 씀)'
    check "쌓은 이슈 — 「건너뜀」 줄이 있어도 돌림 → 빌드가 실패하면 머지하지 않음" 1 "승인 때 빌드 확인 실패" "머지 완료" -- ap qa issue/21-b --merge
    setbody $'## 검사 결과\n- 빌드 확인: qa 머지 결과 · 앱 소스(backend · frontend) 안 바뀜 — 건너뜀'
    check "쌓은 이슈 — 「앱 소스 안 바뀜 — 건너뜀」 통과 줄이 있어도 돌림 → 빌드가 실패하면 머지하지 않음" 1 "승인 때 빌드 확인 실패" "머지 완료" -- ap qa issue/21-b --merge
    setbody $'## 검사 결과\n- 빌드 확인: qa 머지 결과 · 통과 · 바뀐 쪽(be) · 3초'
    : > "$STUB_LOG"
    check "쌓은 이슈 — 본문에 통과한 빌드 줄이 이미 있어도 돌림(빌드가 실패하면 머지하지 않음)" 1 "승인 때 빌드 확인 실패" "머지 완료" -- ap qa issue/21-b --merge
    [ ! -s "$STUB_LOG" ] && ok "통과 줄만 믿고 머지하지 않음 — 머지 호출 없음" || bad "통과 줄을 믿고 머지됨" "$(cat "$STUB_LOG")"
    setbody "$WAITB"
    : > "$STUB_LOG"
    check "승인 때 빌드 확인 — 「승인 때 확인」 줄이면 돌리고 · 빌드가 실패하면 머지하지 않음" 1 "승인 때 빌드 확인 실패" "머지 완료" -- ap qa issue/21-b --merge
    setbody ""
    check "승인 때 빌드 확인 — 본문에 빌드 줄이 아예 없어도(손으로 지움) 돌림 · 빌드가 실패하면 머지하지 않음" 1 "승인 때 빌드 확인 실패" "머지 완료" -- ap qa issue/21-b --merge
    cp "$W/sa/cb.orig" scripts/check-build.sh; : > "$STUB_LOG"
    printf '목적\n' > "$BD/50"; branch "$work" issue/50-p prod docs/a.md "#50 p" || exit 1
    STUB_REALMERGE="" check "쌓지 않은 이슈의 qa 승인 · 머지는 그대로(승인 때 빌드 확인 없음)" 0 "머지 완료 → qa" "승인 때 빌드 확인" -- ap qa issue/50-p --merge
    mkref origin/qa issue/21-b || exit 1
    setbody "$WAITB"
    check "(정상) 선행이 qa 에 들어가면 빌드 확인(승인 때)을 거쳐 승인 · 머지" 0 "승인 때 빌드 확인" "" -- ap qa issue/21-b --merge
    grep -qF "빌드 확인: qa 머지 결과 · 앱 소스(backend · frontend) 안 바뀜 — 건너뜀" "$STUB_EDIT" 2>/dev/null && ok "(정상) 통과하면 본문 빌드 줄이 그 결과로 바뀜" || bad "통과했는데 본문 빌드 줄이 안 바뀜" "$(cat "$STUB_EDIT" 2>/dev/null)"
    grep -qF "머지 완료 → qa" <<< "$OUT" && ok "(정상) 승인 때 빌드 확인 뒤 머지 완료" || bad "빌드 확인 뒤 머지가 안 됨" "$OUT"
    grep -qF "## 기타" "$STUB_EDIT" 2>/dev/null && ok "(정상) 본문의 다른 절은 그대로" || bad "본문의 다른 절이 사라짐" "$(cat "$STUB_EDIT" 2>/dev/null)"
    # 빌드 줄이 없는 본문 — 「## 검사 결과」 절 안(그 절 마지막 목록 줄 뒤)에 넣는다 · 절이 없으면 쓰지 않고 알리기만(머지는 됨)
    setbody $'## 검사 결과\n- 충돌 확인: 없음\n\n## 기타\n- 메모'
    check "(정상) 본문에 빌드 줄이 없으면 「## 검사 결과」 절 안에 넣음" 0 "머지 완료 → qa" "" -- ap qa issue/21-b --merge
    grep -qF -- "- 빌드 확인: qa 머지 결과 · " <<< "$(sed -n 3p "$STUB_EDIT" 2>/dev/null)" && grep -qF "## 기타" "$STUB_EDIT" && ok "빌드 줄이 검사 결과 절의 마지막 목록 줄 뒤에 들어감" || bad "빌드 줄 위치가 다름" "$(cat "$STUB_EDIT" 2>/dev/null)"
    setbody $'목적\n절 없는 본문'
    check "(정상) 「## 검사 결과」 절이 없는 본문 — 머지는 되고 본문은 쓰지 않고 알리기만" 0 "머지 완료 → qa" "" -- ap qa issue/21-b --merge
    [ ! -e "$STUB_EDIT" ] && grep -qF "절이 없어" <<< "$OUT" && ok "절 없음 — 본문을 쓰지 않고 알림만" || bad "절이 없는 본문 처리가 다름" "$OUT"
    unset STUB_REALMERGE; git push -q -f origin "$qa1:refs/heads/qa" 2>/dev/null; git fetch -q origin
    # 되돌림(지침 3.19) — 이어 쌓은 이슈가 자기 커밋만 되돌리면 선행 끝과 내용이 같다 · 선행의 것까지 되돌리면 아님
    printf '선행: #20\n' > "$BD/26"; printf '선행: #20\n' > "$BD/27"
    git checkout -q -b issue/26-r origin/issue/20-a && echo "// r" >> docs/a.md && git commit -qam "#26 뒤" && git revert --no-edit HEAD >/dev/null 2>&1 && git push -q origin issue/26-r 2>/dev/null || exit 1
    git checkout -q -b issue/27-n origin/issue/20-a && echo "// n" >> docs/a.md && git commit -qam "#27 뒤" && git push -q origin issue/27-n 2>/dev/null || exit 1
    rv() { ( . scripts/gh-lib.sh && stack_is_revert "$@" ); }
    check "되돌림 — 자기 커밋을 되돌린 이어 쌓은 이슈는 되돌림으로 알아봄" 0 "" "" -- rv origin/issue/26-r 26
    # 세 단(#42 → #41 → #40) — 허용 끝이 여럿이어도 맨 위 하나로 보고 되돌림을 알아봄
    printf '목적\n' > "$BD/40"; printf '선행: #40\n' > "$BD/41"; printf '선행: #41\n' > "$BD/42"
    branch "$work" issue/40-a prod docs/a.md "#40 a" || exit 1
    git checkout -q -b issue/41-b origin/issue/40-a && echo "// b" >> docs/a.md && git commit -qam "#41 b" && git push -q origin issue/41-b 2>/dev/null || exit 1
    git checkout -q -b issue/42-c origin/issue/41-b && echo "// c" >> docs/a.md && git commit -qam "#42 c" && git revert --no-edit HEAD >/dev/null 2>&1 && git push -q origin issue/42-c 2>/dev/null || exit 1
    check "되돌림 — 세 단 쌓은 이슈도 자기 커밋을 되돌렸으면 되돌림" 0 "" "" -- rv origin/issue/42-c 42
    # 받지 않은 선행의 브랜치가 여럿이어도 막지 않음 — 받은 선행의 브랜치가 여럿이면 멈춤
    printf '선행: #40, #43\n' > "$BD/44"; git checkout -q -b issue/43-x prod && echo x >> docs/a.md && git commit -qam "#43 x" && git push -q origin issue/43-x 2>/dev/null; git checkout -q -b issue/43-y prod && echo y >> docs/a.md && git commit -qam "#43 y" && git push -q origin issue/43-y 2>/dev/null
    git checkout -q -b issue/44-d origin/issue/40-a && echo d >> docs/a.md && git commit -qam "#44 d" && git push -q origin issue/44-d 2>/dev/null || exit 1
    check "선행 #43 은 받지 않았으니 브랜치가 여럿이어도 통과" 0 "이어 쌓기 허용 #40" "혼입 검사: 실패" -- bash scripts/check-mix.sh issue/44-d 44
    check "되돌림 — 되돌리지 않은 이슈는 되돌림이 아님" 1 "" "" -- rv origin/issue/27-n 27
    git checkout -q -b issue/28-all origin/issue/20-a && git revert --no-edit HEAD >/dev/null 2>&1 && echo "// a" >> docs/a.md && git commit -qam "#28 뒤" && git push -q origin issue/28-all 2>/dev/null; printf '선행: #20\n' > "$BD/28"
    check "되돌림 — 이 이슈 커밋을 되돌렸어도 선행의 것까지 되돌리면(내용이 다름) 아님" 1 "" "" -- rv origin/issue/28-all 28
    # 선행 커밋을 다른 이슈 이름의 복사본(cherry-pick)으로만 qa 에 넣으면 선행이 없는 것
    printf '목적\n' > "$BD/22"; printf '선행: #23\n' > "$BD/24"; printf '목적\n' > "$BD/23"
    branch "$work" issue/23-p prod docs/a.md "#23 앞" || exit 1
    git checkout -q -b issue/24-q origin/issue/23-p && echo "// q" >> docs/a.md && git commit -qam "#24 뒤" && git push -q origin issue/24-q 2>/dev/null || exit 1
    git checkout -q qa && git cherry-pick origin/issue/23-p >/dev/null 2>&1 && git push -q origin qa 2>/dev/null
    : > "$STUB_LOG"
    check "같은 제목의 복사본만 qa 에 있으면 멈춤(조상 관계로 판단)" 1 "23" "머지 완료" -- ap qa issue/24-q --merge
    [ ! -s "$STUB_LOG" ] && echo "$PASS" > "$W/sa/pass" || bad "복사본 사례에서 머지됨"
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/sa/pass"
  ) || { bad "승인 멈춤 시험"; return; }
  PASS="$(cat "$W/sa/pass")"
}

# ============================================================ 승인 때 빌드 확인 — 판정 입력마다 (#1205)
t_stackgate() {
  echo "[stack] 승인 때 빌드 확인 — 앞 장이 prod 에 든 뒤 · 실제 빌드 명령(backend) · 두 번째 눈 1회차 (#1205)"
  mkrepo sg || { bad "빌드 확인 시험 레포 준비 실패"; return; }
  local d="$W/sg" work="$W/sg/work" stub="$W/sg/stub" BD="$W/sg/bodies"
  mkdir -p "$stub" "$BD"
  cat > "$stub/gh" <<'STUBEOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "api repos/"*"/pulls/"*"/reviews") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "issue view") f="$FAKE_BODY_DIR/$3"; [ -f "$f" ] && cat "$f" || exit 1 ;;
  "pr view")
    case "$*" in
      *"--json body"*) if [ -f "$STUB_BODYF" ]; then cat "$STUB_BODYF"; else printf '%s\n' "${STUB_BODY:-}"; fi ;;
      *mergeable,headRefOid*) printf '%s\t%s\n' "${STUB_MG:-MERGEABLE}" "$STUB_SHA" ;;
      *author*) printf 'OPEN\t%s\tauthor\t%s\t%s\tfalse\t제목\n' "$STUB_BASE" "$STUB_HR" "$STUB_SHA" ;;
      *) printf 'OPEN\t%s\t%s\t%s\tfalse\n' "$STUB_BASE" "$STUB_HR" "$STUB_SHA" ;;
    esac ;;
  "pr merge") if [ -f "$STUB_MERGEFAIL" ]; then rm -f "$STUB_MERGEFAIL"; echo "merge 실패(시험용)" >&2; exit 1; fi; echo "MERGE $3" >> "$STUB_LOG"
    # STUB_REALMERGE(#1284) — 1: origin 의 qa 에 실제로 머지 커밋을 올린다(GitHub 이 하는 머지를 흉내) · diff: 내용이 다른 머지 커밋을 올린다(빌드한 것과 다른 실제 결과)
    case "${STUB_REALMERGE:-}" in
      1) git fetch -q origin qa && c="$(git commit-tree "$(git merge-tree --write-tree origin/qa "$STUB_SHA")" -p origin/qa -p "$STUB_SHA" -m 머지)" && git push -q origin "$c:refs/heads/qa" 2>/dev/null ;;
      diff) git fetch -q origin qa && c="$(git commit-tree "$(git rev-parse 'origin/qa^{tree}')" -p origin/qa -p "$STUB_SHA" -m 머지)" && git push -q origin "$c:refs/heads/qa" 2>/dev/null ;;
    esac ;;
  "pr edit") cp "$5" "$STUB_EDIT"; cp "$5" "$STUB_BODYF" ;;
  "issue comment") exit 0 ;;
  *) exit 1 ;;
esac
STUBEOF
  chmod +x "$stub/gh"
  (
    cd "$work" || exit 1
    export PATH="$stub:$PATH" STUB_LOG="$d/log" STUB_EDIT="$d/edit" STUB_BODYF="$d/bodyf" STUB_MERGEFAIL="$d/mergefail" FAKE_BODY_DIR="$BD" STUB_REALMERGE=1 CHECK_DIR="$d/ck"; : > "$STUB_LOG"
    rq() { git push -q -f origin refs/heads/qa:refs/heads/qa 2>/dev/null; git fetch -q origin; }   # (#1284) 가짜 gh 의 머지가 origin 의 qa 에 올린 머지 커밋을 걷어 냄 — 이 PC 의 qa 브랜치(시험이 직접 머지한 데까지)로 되돌림
    ap() { local s; s="$(git rev-parse "origin/$2")"; STUB_BASE="$1" STUB_HR="$2" STUB_SHA="$s" bash scripts/review.sh approve "$1" pr:43 --head "$s" "${@:3}"; }
    mkref() { local c; git fetch -q origin 2>/dev/null; c="$(git commit-tree "$(git merge-tree --write-tree "$1" "origin/$2")" -p "$1" -p "origin/$2" -m sim)" && git push -q -f origin "$c:refs/pull/43/merge" 2>/dev/null; }
    setbody() { rm -f "$STUB_BODYF" "$STUB_EDIT"; export STUB_BODY="$1"; }
    sb() { printf '## 검사 결과\n- 충돌 확인: 없음\n- 빌드 확인: 승인 때 확인 (앞 장 #%s 이 qa 에 든 뒤)\n\n## 기타\n- 메모' "$1"; }   # PR 본문(검사 결과 절 포함)
    mk() { git checkout -q -b "$1" "$2" && mkdir -p "$(dirname "$4")" && echo "// $1" >> "$4" && git add -A && git commit -q -m "$3" && git push -q origin "$1" 2>/dev/null; }
    printf '목적\n' > "$BD/80"; printf '선행: #80\n' > "$BD/81"; printf '목적\n' > "$BD/90"; printf '선행: #90\n' > "$BD/91"
    # 앞 장(#80)이 qa 에도 prod 에도 들어간 쌓은 이슈(#81) — 이 브랜치에는 이제 #81 커밋만 남아 쌓은 것으로 안 보인다
    mk issue/80-a prod "#80 앞" docs/a80.md && mk issue/81-b origin/issue/80-a "#81 뒤" docs/b81.md || exit 1
    git checkout -q qa && git merge -q --no-ff -m "#80 qa" origin/issue/80-a && git push -q origin qa 2>/dev/null || exit 1
    git checkout -q prod && git merge -q --no-ff -m "#80 prod" origin/issue/80-a && git push -q origin prod 2>/dev/null || exit 1
    git fetch -q origin
    setbody "$(sb 80)"
    check "앞 장이 prod 까지 든 뒤(쌓은 것으로 안 보여도) 본문에 「승인 때 확인」 줄이 있으면 돌림 → 머지 결과가 없으면 여기서 합친 결과로 확인해 머지(#1284)" 0 "여기서 합친 결과(" "빌드 확인이 안 됨" -- ap qa issue/81-b --merge
    grep -qF "머지 완료 → qa" <<< "$OUT" && grep -qF "MERGE 43" "$STUB_LOG" && ok "앞 장이 prod 에 든 뒤 · 머지 결과 없음 — 빌드 확인을 거쳐 머지 호출 1번" || bad "머지가 안 됨" "$OUT"
    rq; setbody "$(sb 80)"
    mkref origin/qa issue/81-b || exit 1
    check "앞 장이 prod 까지 든 뒤에도 「승인 때 확인」 줄이 있으면 빌드 확인을 거쳐 머지" 0 "승인 때 빌드 확인" "" -- ap qa issue/81-b --merge
    grep -qF "머지 완료 → qa" <<< "$OUT" && ok "앞 장이 prod 에 든 뒤 — 빌드 확인 뒤 머지 완료" || bad "머지가 안 됨" "$OUT"
    git push -q origin ":refs/pull/43/merge" 2>/dev/null; : > "$STUB_LOG"; setbody $'## 검사 결과\n- 충돌 확인: 없음\n- 빌드 확인: qa 머지 결과 · 통과 · 바뀐 쪽(be)'
    
    check "쌓지 않은 것으로 보이고 「승인 때 확인」 줄도 없으면(앞 장이 prod 에 든 뒤) 돌리지 않음 — 지금과 같음" 0 "머지 완료 → qa" "승인 때 빌드 확인" -- ap qa issue/81-b --merge
    # 실제 빌드 명령(backend 가 바뀐 쌓은 이슈) — CHECK_BE_CMD 가 compileJava 대신 돈다
    mk issue/90-a prod "#90 앞" backend/src/main/java/B90.java && mk issue/91-b origin/issue/90-a "#91 뒤" backend/src/main/java/C91.java || exit 1
    rq; git checkout -q qa && git merge -q --no-ff -m "#90 qa" origin/issue/90-a && git push -q origin qa 2>/dev/null || exit 1
    git fetch -q origin; mkref origin/qa issue/91-b || exit 1
    : > "$STUB_LOG"; setbody "$(sb 90)"
    CHECK_BE_CMD='exit 1' check "backend 가 바뀐 쌓은 이슈 — 합친 결과의 컴파일이 실패하면 머지하지 않음" 1 "승인 때 빌드 확인 실패" "머지 완료" -- ap qa issue/91-b --merge
    [ ! -s "$STUB_LOG" ] && grep -qF "빌드 확인: qa 머지 결과 실패" "$STUB_EDIT" 2>/dev/null && ok "backend 컴파일 실패 — 머지 없음 · 본문 줄이 「실패」" || bad "실패 처리가 다름" "$(cat "$STUB_LOG" "$STUB_EDIT" 2>/dev/null)"
    setbody "$(sb 90)"
    CHECK_BE_CMD='echo BE-RAN > "'"$d"'/be.ran"' check "backend 가 바뀐 쌓은 이슈 — 합친 결과의 컴파일이 통과하면 머지됨(빌드 명령이 실제로 돎)" 0 "머지 완료 → qa" "" -- ap qa issue/91-b --merge
    [ -s "$d/be.ran" ] && ok "backend 빌드 명령이 실제로 실행됨" || bad "backend 빌드 명령이 돌지 않음"
    grep -qF "빌드 확인: qa 머지 결과 · 통과 · 바뀐 쪽(be)" "$STUB_EDIT" 2>/dev/null && ok "backend 통과 — 본문 빌드 줄이 통과 결과로 바뀜" || bad "본문 빌드 줄이 통과로 안 바뀜" "$(cat "$STUB_EDIT" 2>/dev/null)"
    # 앞 장(#92)이 qa · prod 에 모두 든 뒤 — 쌓은 것으로 안 보이므로 본문 줄이 판정 근거다
    printf '목적\n' > "$BD/92"; printf '선행: #92\n' > "$BD/93"
    mk issue/92-a prod "#92 앞" backend/src/main/java/B92.java && mk issue/93-b origin/issue/92-a "#93 뒤" backend/src/main/java/C93.java || exit 1
    rq; git checkout -q qa && git merge -q --no-ff -m "#92 qa" origin/issue/92-a && git push -q origin qa 2>/dev/null || exit 1
    git checkout -q prod && git merge -q --no-ff -m "#92 prod" origin/issue/92-a && git push -q origin prod 2>/dev/null || exit 1
    git fetch -q origin; mkref origin/qa issue/93-b || exit 1
    # A — 실패한 뒤 같은 명령을 다시 돌려도 머지되지 않는다(「실패」 줄도 다시 돌릴 근거)
    setbody "$(sb 92)"; : > "$STUB_LOG"
    CHECK_BE_CMD='exit 1' check "A: 앞 장이 prod 에 든 쌓은 이슈 — 빌드가 실패하면 머지하지 않음" 1 "승인 때 빌드 확인 실패" "머지 완료" -- ap qa issue/93-b --merge
    grep -qF -- "- 빌드 확인: qa 머지 결과 실패" "$STUB_EDIT" 2>/dev/null && ok "A: 본문 빌드 줄이 「실패」로 바뀜" || bad "A: 본문이 안 바뀜" "$(cat "$STUB_EDIT" 2>/dev/null)"
    CHECK_BE_CMD='exit 1' check "A: 같은 명령을 다시 돌려도 다시 빌드해 실패 → 머지하지 않음" 1 "승인 때 빌드 확인 실패" "머지 완료" -- ap qa issue/93-b --merge
    [ ! -s "$STUB_LOG" ] && ok "A: 두 번 모두 머지 호출 없음" || bad "A: 다시 돌렸더니 머지됨" "$(cat "$STUB_LOG")"
    # B — 통과했어도 머지가 안 됐으면 본문은 「승인 때 확인」 그대로 · qa 가 바뀐 뒤 다시 승인하면 다시 빌드한다
    setbody "$(sb 92)"; rm -f "$d/be.ran"; : > "$STUB_LOG"; : > "$STUB_MERGEFAIL"
    CHECK_BE_CMD='echo BE-RAN > "'"$d"'/be.ran"' check "B: 빌드는 통과했는데 머지가 실패하면 멈춤" 1 "머지 실패" "머지 완료" -- ap qa issue/93-b --merge
    [ -s "$d/be.ran" ] && [ ! -e "$STUB_EDIT" ] && ok "B: 빌드는 돌았고 본문은 그대로(통과 줄을 쓰지 않음)" || bad "B: 머지가 안 됐는데 본문이 바뀜" "$(cat "$STUB_EDIT" 2>/dev/null)"
    local qb; qb="$(git commit-tree "$(git rev-parse 'origin/qa^{tree}')" -p origin/qa -m bump)" && git push -q origin "$qb:refs/heads/qa" 2>/dev/null; git fetch -q origin; mkref origin/qa issue/93-b || exit 1
    rm -f "$d/be.ran"
    CHECK_BE_CMD='echo BE-RAN > "'"$d"'/be.ran"' check "B: qa 가 바뀐 뒤 같은 명령을 다시 → 다시 빌드하고 머지됨" 0 "머지 완료 → qa" "" -- ap qa issue/93-b --merge
    [ -s "$d/be.ran" ] && ok "B: 다시 빌드함(통과 글을 믿고 건너뛰지 않음)" || bad "B: 다시 빌드하지 않음"
    grep -qF -- "- 빌드 확인: qa 머지 결과 · 통과 · 바뀐 쪽(be)" "$STUB_EDIT" 2>/dev/null && ok "B: 머지가 끝난 뒤에야 본문이 통과로 바뀜" || bad "B: 통과 줄이 안 써짐" "$(cat "$STUB_EDIT" 2>/dev/null)"
    # git 으로 쌓은 이슈인지 읽지 못하면 통과가 아니라 멈춤 — 승인 명령 안에서 그 git log 만 실패하게 한 git 감싸개로 시험
    mkdir -p "$d/gitw"; REALGIT="$(command -v git)"
    printf '#!/usr/bin/env bash\nif [ "$1" = log ] && [ "$2" = --no-merges ] && [ "$3" = --format=%%s ] && [ "$5" = ^origin/prod ] && [ -n "$GITCNT" ]; then\n  n=$(( $(cat "$GITCNT" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$GITCNT"\n  [ "$n" = "${GITFAIL_AT:-0}" ] && exit 128\nfi\nexec "%s" "$@"\n' "$REALGIT" > "$d/gitw/git"; chmod +x "$d/gitw/git"
    setbody "$(sb 92)"; rm -f "$d/cnt"; : > "$STUB_LOG"
    PATH="$d/gitw:$PATH" GITCNT="$d/cnt" CHECK_BE_CMD=true check "(준비) git log 호출 수 세기 — 정상 승인" 0 "머지 완료 → qa" "" -- ap qa issue/93-b --merge
    local gm; gm="$(cat "$d/cnt" 2>/dev/null)"
    [ -n "$gm" ] && ok "(준비) 승인 한 번의 대상 git log 호출 $gm 번" || bad "호출 수를 못 셈"
    setbody "$(sb 92)"; rm -f "$d/cnt"; : > "$STUB_LOG"
    PATH="$d/gitw:$PATH" GITCNT="$d/cnt" GITFAIL_AT="$gm" CHECK_BE_CMD=true check "git 으로 쌓은 이슈인지 읽지 못하면 머지하지 않고 멈춤" 1 "쌓은 이슈인지 알 수 없음" "머지 완료" -- ap qa issue/93-b --merge
    [ ! -s "$STUB_LOG" ] && [ ! -e "$STUB_EDIT" ] && ok "git 읽기 실패 — 머지 없음 · 본문은 그대로" || bad "git 읽기 실패 처리가 다름" "$(cat "$STUB_LOG" "$STUB_EDIT" 2>/dev/null)"
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$d/pass"
  ) || { bad "빌드 확인 시험"; return; }
  PASS="$(cat "$d/pass")"
}

# ============================================================ SIGPIPE — 커밋이 많아도 같은 결과 (#469)
t_stackpipe() {
  echo "[stack] 커밋 300개 이상 — pipefail 아래 grep -q 가 SIGPIPE 로 뒤집히지 않음 (#469)"
  mkrepo sp || { bad "시험 레포 준비 실패"; return; }
  local work="$W/sp/work" stub="$W/sp/stub" BD="$W/sp/bodies"
  mkdir -p "$stub" "$BD"
  printf '#!/usr/bin/env bash\nf="$FAKE_BODY_DIR/$3"; [ -f "$f" ] && cat "$f" || exit 1\n' > "$stub/gh"; chmod +x "$stub/gh"
  (
    cd "$work" || exit 1
    export PATH="$stub:$PATH" FAKE_BODY_DIR="$BD" NO_FETCH=1
    printf '목적\n' > "$BD/30"; printf '선행: #30\n' > "$BD/31"
    git checkout -q -b issue/30-a prod
    local i=0; while [ $i -lt 320 ]; do echo "x$i" >> docs/a.md; git commit -qam "#30 커밋 $i"; i=$((i+1)); done
    git push -q origin issue/30-a 2>/dev/null
    git checkout -q -b issue/31-b issue/30-a && echo b >> docs/a.md && git commit -qam "#31 뒤" && git push -q origin issue/31-b 2>/dev/null || exit 1
    git checkout -q prod
    local n=0 r
    while [ $n -lt 5 ]; do   # 반복 — SIGPIPE 는 타이밍에 따라 가끔만 나타난다
      r=0; bash scripts/check-mix.sh issue/31-b 31 >"$W/sp/out" 2>&1 || r=$?
      [ "$r" = 0 ] && grep -qF "이어 쌓기 허용 #30" "$W/sp/out" || { bad "커밋 많은 선행에서 $((n+1))번째 실행이 뒤집힘" "$(tail -5 "$W/sp/out")"; exit 1; }
      n=$((n+1))
    done
    ok "커밋 320개 선행 — 5번 반복해도 통과 · 허용 줄 유지"
    echo "$PASS" > "$W/sp/pass"
  ) || { bad "SIGPIPE 시험"; return; }
  PASS="$(cat "$W/sp/pass")"
}

# ============================================================ 카드 — ❌ · ℹ · 이 이슈 파일만 · 새 API 주소 · 선행 머지 🟡 (가짜 gh · 실제 git)
t_stackcard() {
  echo "[stack] qa 카드 — 이어 쌓음 ❌ · ℹ · 이 이슈 변경만 · 선행 머지 🟡 (#1141)"
  mkrepo sc || { bad "카드 시험 레포 준비 실패"; return; }
  local d="$W/sc" work="$W/sc/work" stub="$W/sc/stub" BD="$W/sc/bodies" sha sha31
  mkdir -p "$stub" "$BD"
  printf '목적\n' > "$BD/20"; printf '선행: #20\n' > "$BD/21"; printf '목적\n' > "$BD/30"; printf '선행: #30\n' > "$BD/31"
  ( cd "$work" || exit 1
    git checkout -q -b issue/20-a prod && mkdir -p backend/src/main/java/api && printf '@GetMapping("/old/a")\nclass Old {}\n' > backend/src/main/java/api/Old.java && git add -A && git commit -qm "#20 앞" && git push -q origin issue/20-a 2>/dev/null
    git checkout -q -b issue/21-b issue/20-a && printf '@GetMapping("/new/b")\nclass New {}\n' > backend/src/main/java/api/New.java && git add -A && git commit -qm "#21 뒤" && git push -q origin issue/21-b 2>/dev/null
    # 보안 「확인」 나누기(#1284)용 — 다른 경고가 없는 문서만 바꾼 쌓은 이슈 한 쌍(#30 ← #31)
    git checkout -q -b issue/30-a prod && echo a30 > docs/p30.md && git add -A && git commit -qm "#30 앞" && git push -q origin issue/30-a 2>/dev/null
    git checkout -q -b issue/31-b issue/30-a && echo b31 > docs/q31.md && git add -A && git commit -qm "#31 뒤" && git push -q origin issue/31-b 2>/dev/null
    git checkout -q prod ) || { bad "카드 시험 브랜치 준비 실패"; return; }
  sha="$(git -C "$work" rev-parse origin/issue/21-b)"; sha31="$(git -C "$work" rev-parse origin/issue/31-b)"
  cat > "$stub/gh" <<STUBEOF
#!/usr/bin/env bash
case "\$1 \$2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "issue view") f="$BD/\$3"; [ -f "\$f" ] && cat "\$f" || exit 1 ;;
  "api graphql")
    case "\$*" in
      *issueOrPullRequest*) printf '@@@@ISS 21\nititle=뒤\n@@\n목적\n선행: #20\n@@@@ISS 31\nititle=뒤 문서\n@@\n목적\n선행: #30\n' ;;
      *pullRequests*) [ -n "\$STUB_NOORIG" ] || printf '@@@@PR qa 21\ntitle=#21 제목\nauthor=dev\ndate=12/16\nhead=%s\nsha=%s\nmg=MERGEABLE\ndraft=false\nadd=1\ndel=0\nurl=https://github.com/test/sample/pull/21\ndemo=false\nmix=혼입 검사: 통과%s\nsec=%s\nbuild=빌드 확인: 승인 때 확인 (앞 장 #20 이 qa 에 든 뒤)\nhold=\ncommits=변경\nfile=backend/src/main/java/api/New.java\n' "\${STUB_HEAD:-issue/21-b}" "\${STUB_SHA:-$sha}" "\$STUB_MIXX" "\${STUB_SEC:-보안 검사: 통과 · 실패 0건 · 확인 0건}"
        [ -z "\$STUB_CONF" ] || printf '@@@@PR qa 99\ntitle=#31 제목\nauthor=dev\ndate=12/16\nhead=conflict/31-qa\nsha=%s\nmg=MERGEABLE\ndraft=false\nadd=1\ndel=0\nurl=https://github.com/test/sample/pull/99\ndemo=false\nmix=혼입 검사: 통과\nsec=%s\nbuild=빌드 확인: 성공\nhold=\ncommits=변경\nfile=docs/q31.md\n' "\$STUB_CONF" "\$STUB_SEC" ;;
    esac ;;
  "pr diff") : ;;
  *) exit 1 ;;
esac
STUBEOF
  chmod +x "$stub/gh"
  (
    cd "$work" || exit 1
    git config url."$d/origin.git".insteadOf https://github.com/test/sample.git
    git remote set-url origin https://github.com/test/sample.git || exit 1
    export PATH="$stub:$PATH" STUB_MIXX=""
    check "카드 — 선행(#20)만 기다리면 ❌ 아님 · 「앞 장 #20 다음에 들어감」 · 빌드 칸은 「⏳ 빌드 승인 때 확인」(#1205)" 0 "ℹ 앞 장 #20 다음에 들어감" "❌ 이어 쌓음" -- bash scripts/review.sh brief qa
    grep -qF "⏳ 빌드 승인 때 확인" <<< "$OUT" && ok "카드 — 빌드 칸 「⏳ 빌드 승인 때 확인」" || bad "빌드 칸이 ⏳ 가 아님" "$OUT"
    grep -qF "충돌이 나면 임시 PR 이 같은 승인으로 들어감 — 충돌 없던 파일을 손대면 다시 카드" <<< "$OUT" && ok "카드 — 임시 PR 줄이 함께 보임" || bad "임시 PR 줄이 없음" "$OUT"
    check "카드 — 선행 대기 카드도 ❌ 가 아니라 고를 수 있는 의견(🔴 보류 아님)" 0 "" "🔴 보류" -- bash scripts/review.sh brief qa
    check "카드 — 새 API 주소는 이 이슈 것(/new/b)만 · 선행의 /old/a 는 없음" 0 "/new/b" "/old/a" -- bash scripts/review.sh brief qa
    check "카드 — 파일은 이 이슈 것 1개 · 선행 파일(Old.java)은 세지 않음" 0 "파일 1개" "Old.java" -- bash scripts/review.sh brief qa
    check "카드 — 선행 머지가 자동 머지와 달랐다면 ⚠ (본문 줄의 값)" 0 "⚠ 선행을 받은 머지 커밋이" "" -- env STUB_MIXX=' · 선행 머지 1(🟡 확인: docs/zz.md)' bash scripts/review.sh brief qa
    # 보안 「확인」 가운데 앞 이슈에서 본 것(#1284) — 앞 이슈(#30)가 qa 에 아직 없으면 ⚠ · 들어간 뒤에는 그것만으로 🟡 이 되지 않음
    local P31=(env STUB_HEAD=issue/31-b STUB_SHA="$sha31") SECP='보안 검사: 통과 (실패 0건 · 확인 0건 · 앞 이슈에서 본 것 3건)'
    check "카드 — (예외 #1284) 앞 이슈에서 본 「확인」이 있는데 앞 이슈가 qa 에 아직 없으면 ⚠" 0 "⚠ 보안 「확인」 가운데 앞 이슈에서 본 것 3건 — 앞 이슈가 qa 에 아직 없거나" "ℹ 보안 「확인」" -- "${P31[@]}" STUB_SEC="$SECP" bash scripts/review.sh brief qa
    git checkout -q qa && git merge -q --no-ff -m "#30 qa" origin/issue/30-a && git push -q origin qa 2>/dev/null || exit 1
    check "카드 — (준비) 앞 이슈가 qa 에 든 문서 카드는 보안 확인이 없으면 🟢" 0 "🟢 승인 권장" "🟡 확인 후" -- "${P31[@]}" bash scripts/review.sh brief qa
    check "카드 — (정상 #1284) 앞 이슈에서 본 「확인」뿐이고 앞 이슈가 qa 에 이미 있으면 🟡 이 아님 · 나눠 보임" 0 "ℹ 보안 「확인」 가운데 앞 이슈에서 본 것 3건" "🟡 확인 후" -- "${P31[@]}" STUB_SEC="$SECP" bash scripts/review.sh brief qa
    grep -qF "🟢 승인 권장" <<< "$OUT" && ok "카드 — (정상 #1284) 그 카드는 🟢 승인 권장" || bad "앞 이슈 것만인데 🟢 이 아님" "$OUT"
    check "카드 — (예외 #1284) 이 이슈가 더한 「확인」이 하나라도 있으면 🟡 · 앞 이슈 것도 함께 보임" 0 "🟡 확인 후" "" -- "${P31[@]}" STUB_SEC='보안 검사: 통과 (실패 0건 · 확인 1건: SEC-003 · 앞 이슈에서 본 것 3건)' bash scripts/review.sh brief qa
    grep -qF "⚠ 보안 「확인」 항목" <<< "$OUT" && grep -qF "ℹ 보안 「확인」 가운데 앞 이슈에서 본 것 3건" <<< "$OUT" && ok "카드 — (예외 #1284) 이 이슈 것 ⚠ 줄과 앞 이슈 것 ℹ 줄이 따로" || bad "두 줄이 따로 보이지 않음" "$OUT"
    check "카드 — (예외 #1284) 나누지 못한 옛 모양의 줄(확인 4건)은 지금처럼 🟡" 0 "🟡 확인 후" "앞 이슈에서 본 것" -- "${P31[@]}" STUB_SEC='보안 검사: 통과 (실패 0건 · 확인 4건: SEC-010 · SEC-003 · SEC-020)' bash scripts/review.sh brief qa
    # 충돌 임시 PR(conflict/31-qa = 이슈 HEAD + qa 머지) — 원 PR 의 브랜치로 판정해 앞 이슈가 qa 에 있으면 ⚠ 가 아님 (#1284 재작업)
    git checkout -q -b conflict/31-qa origin/issue/31-b && git merge -q --no-ff origin/qa -m "#31 qa 받음" && git push -q origin conflict/31-qa 2>/dev/null || exit 1
    check "카드 — (정상 #1284) 충돌 임시 PR 도 앞 이슈가 qa 에 있으면 「앞 이슈에서 본 것」만으로 ⚠ 가 아님" 0 "ℹ 보안 「확인」 가운데 앞 이슈에서 본 것 3건" "⚠ 보안 「확인」 가운데" -- "${P31[@]}" STUB_SEC="$SECP" STUB_CONF="$(git rev-parse origin/conflict/31-qa)" bash scripts/review.sh brief qa
    # 원 qa PR 이 없는 충돌 임시 PR(올리기 전에 충돌) — 이슈 브랜치로 판정한다 (#1491)
    check "카드 — (정상 #1491) 원 PR 없는 충돌 임시 PR 도 앞 이슈가 qa 에 있으면 ⚠ 가 아님" 0 "ℹ 보안 「확인」 가운데 앞 이슈에서 본 것 3건" "⚠ 보안 「확인」 가운데" -- env STUB_NOORIG=1 STUB_SEC="$SECP" STUB_CONF="$(git rev-parse origin/conflict/31-qa)" bash scripts/review.sh brief qa
    git push -q origin "$(git rev-parse origin/qa):refs/heads/keep-qa" 2>/dev/null && git push -q -f origin prod:qa 2>/dev/null && git fetch -q origin || exit 1
    check "카드 — (예외 #1491) 원 PR 없는 충돌 임시 PR · 앞 이슈가 qa 에 없으면 전과 같이 ⚠" 0 "⚠ 보안 「확인」 가운데 앞 이슈에서 본 것 3건" "ℹ 보안 「확인」 가운데" -- env STUB_NOORIG=1 STUB_SEC="$SECP" STUB_CONF="$(git rev-parse origin/conflict/31-qa)" bash scripts/review.sh brief qa
    git push -q -f origin origin/keep-qa:qa 2>/dev/null && git push -q origin --delete keep-qa 2>/dev/null && git fetch -q --prune origin || exit 1
    # 앞 이슈가 prod 까지 들어감 — 이 브랜치가 쌓은 것으로 안 보여도 ⚠ 가 아님
    git checkout -q prod && git merge -q --no-ff -m "#30 prod" origin/issue/30-a && git push -q origin prod 2>/dev/null || exit 1
    check "카드 — (정상 #1284) 앞 이슈가 prod 까지 들어간 뒤에도 「앞 이슈에서 본 것」만으로 🟡 이 아님" 0 "ℹ 보안 「확인」 가운데 앞 이슈에서 본 것 3건" "⚠ 보안 「확인」 가운데" -- "${P31[@]}" STUB_SEC="$SECP" bash scripts/review.sh brief qa
    grep -qF "🟢 승인 권장" <<< "$OUT" && ok "카드 — (정상 #1284) 앞 이슈가 prod 에 든 카드는 🟢 승인 권장" || bad "앞 이슈가 prod 에 들었는데 🟢 이 아님" "$OUT"
    mkdir -p "$d/gitbin0"; printf '#!/usr/bin/env bash\nif [[ "$*" == *"--format=%%H|%%P|%%s"* ]]; then echo "fatal: fake git failure" >&2; exit 128; fi\nexec "$REAL_GIT" "$@"\n' > "$d/gitbin0/git"; chmod +x "$d/gitbin0/git"
    check "카드 — (예외 #1284) 커밋 목록을 읽지 못하면 지금처럼 ⚠(노란색)" 0 "⚠ 보안 「확인」 가운데 앞 이슈에서 본 것 3건" "ℹ 보안 「확인」 가운데" -- "${P31[@]}" STUB_SEC="$SECP" REAL_GIT="$(command -v git)" PATH="$d/gitbin0:$PATH" bash scripts/review.sh brief qa
    git checkout -q qa && git merge -q --no-ff -m "#20 qa" origin/issue/20-a && git push -q origin qa 2>/dev/null || exit 1
    check "카드 — 선행이 qa 에 들어가면 ℹ · ❌ 없음" 0 "ℹ 앞 이슈 위에 이어 쌓음" "❌ 이어 쌓음" -- bash scripts/review.sh brief qa
    check "카드 — 선행을 qa 로 받은 뒤에도 파일 · 새 API 는 이 이슈 것만" 0 "/new/b" "/old/a" -- bash scripts/review.sh brief qa
    # 이 PC 에 이슈 브랜치 ref 가 없고 PR 커밋만 있는 쌓지 않은 PR(#1236) — brief 는 origin/prod · qa 만 받는다. 이어 쌓기 줄이 「확인 못 함」으로 새지 않고, 커밋 목록을 읽는 git 이 실패하면 ❔
    git checkout -q -b issue/21-solo prod && echo solo > docs/solo21.md && git add -A && git commit -q -m "#21 혼자" && git push -q origin issue/21-solo 2>/dev/null || exit 1
    local solo; solo="$(git rev-parse HEAD)"; git checkout -q prod
    git update-ref -d refs/remotes/origin/issue/21-solo; git branch -q -D issue/21-solo
    git rev-parse --verify --quiet origin/issue/21-solo >/dev/null && exit 1
    check "카드 — 로컬에 이슈 브랜치 ref 가 없고 PR 커밋만 있는 쌓지 않은 PR 은 이어 쌓기 확인 못 함 줄이 없음" 0 "" "이어 쌓기 확인 못 함" -- env STUB_HEAD=issue/21-solo STUB_SHA="$solo" bash scripts/review.sh brief qa
    mkdir -p "$d/gitbin"; printf '#!/usr/bin/env bash\nif [ -n "${FAKE_GIT_FAIL:-}" ] && [[ "$*" == *"$FAKE_GIT_FAIL"* ]]; then echo "fatal: fake git failure" >&2; exit 128; fi\nexec "$REAL_GIT" "$@"\n' > "$d/gitbin/git"; chmod +x "$d/gitbin/git"
    check "카드 — PR 커밋의 커밋 목록을 읽는 git 이 실패하면 ❔ 이어 쌓기 확인 못 함" 0 "❔ 이어 쌓기 확인 못 함" "ℹ 앞 이슈 위에 이어 쌓음" -- env REAL_GIT="$(command -v git)" PATH="$d/gitbin:$PATH" FAKE_GIT_FAIL="--format=%H|%P|%s" STUB_HEAD=issue/21-solo STUB_SHA="$solo" bash scripts/review.sh brief qa
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$d/pass"
  ) || { bad "카드 시험"; return; }
  PASS="$(cat "$d/pass")"
}

# ============================================================ 카드 줄 세우기 — 앞 장 기다리는 쌓은 이슈 (#1205)
t_stackwait() {
  echo "[stack] qa 카드 — 쌓은 이슈 줄 · 순서 · 앞 장 보류 · 충돌 · 다른 이유의 ❌ (#1205)"
  mkrepo sw || { bad "줄 시험 레포 준비 실패"; return; }
  local d="$W/sw" work="$W/sw/work" stub="$W/sw/stub" BD="$W/sw/bodies"
  mkdir -p "$stub" "$BD"
  # PR 번호가 거꾸로 — 이슈 61(맨 앞)은 PR 73 · 62 는 PR 72 · 63 은 PR 71 · 70 은 쌓지 않은 이슈(PR 74)
  printf '73|61|issue/61-a|\n72|62|issue/62-b|61\n71|63|issue/63-c|62\n74|70|issue/70-z|\n' > "$d/prs"
  ( cd "$work" || exit 1
    git checkout -q -b issue/61-a prod && echo a >> docs/a61.md && git add -A && git commit -qm "#61 a" && git push -q origin issue/61-a 2>/dev/null
    git checkout -q -b issue/62-b issue/61-a && echo b >> docs/b62.md && git add -A && git commit -qm "#62 b" && git push -q origin issue/62-b 2>/dev/null
    git checkout -q -b issue/63-c issue/62-b && echo c >> docs/c63.md && git add -A && git commit -qm "#63 c" && git push -q origin issue/63-c 2>/dev/null
    git checkout -q -b issue/70-z prod && echo z >> docs/z70.md && git add -A && git commit -qm "#70 z" && git push -q origin issue/70-z 2>/dev/null
    # 선행이 둘이고 서로 다른 줄(65 · 66) 위의 #67 — PR 번호도 거꾸로(65 → PR 77 · 66 → PR 79 · 67 → PR 76 — 첫 선행의 PR 번호가 둘째보다 작게)
    git checkout -q -b issue/65-d prod && echo d >> docs/d65.md && git add -A && git commit -qm "#65 d" && git push -q origin issue/65-d 2>/dev/null
    git checkout -q -b issue/66-e prod && echo e >> docs/e66.md && git add -A && git commit -qm "#66 e" && git push -q origin issue/66-e 2>/dev/null
    git checkout -q -b issue/67-f issue/65-d && git merge -q --no-ff origin/issue/66-e -m "#67 선행 #66 받음" && echo f >> docs/f67.md && git add -A && git commit -qm "#67 f" && git push -q origin issue/67-f 2>/dev/null
    git checkout -q prod ) || { bad "줄 시험 브랜치 준비 실패"; return; }
  printf '77|65|issue/65-d|\n79|66|issue/66-e|\n76|67|issue/67-f|65 #66\n' > "$d/prs2"
  cat > "$stub/gh" <<'STUBEOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "issue view") while IFS='|' read -r pr is br pv; do [ "$is" = "$3" ] || continue; printf '목적\n'; [ -z "$pv" ] || printf '선행: #%s\n' "$pv"; exit 0; done < "$STUB_PRS"; exit 1 ;;
  "api graphql")
    case "$*" in
      *issueOrPullRequest*)
        while IFS='|' read -r pr is br pv; do [ -n "$pr" ] || continue
          printf '@@@@ISS %s\nititle=이슈 %s\n@@\n목적\n' "$is" "$is"; [ -z "$pv" ] || printf '선행: #%s\n' "$pv"
        done < "$STUB_PRS" ;;
      *pullRequests*)
        while IFS='|' read -r pr is br pv; do [ -n "$pr" ] || continue
          [ -z "${STUB_SKIP:-}" ] || [ "$STUB_SKIP" != "$pr" ] || continue
          sha="$(git rev-parse "origin/$br")"; v="MG_$pr"; mg="${!v:-MERGEABLE}"; v="MIX_$pr"; mx="${!v:-혼입 검사: 통과}"; v="SEC_$pr"; sc="${!v:-보안 검사: 통과 · 실패 0건 · 확인 0건}"; v="BLD_$pr"; bl="${!v:-빌드 확인: 승인 때 확인 (앞 장 이 qa 에 든 뒤)}"
          printf '@@@@PR qa %s\ntitle=#%s 제목\nauthor=dev\ndate=12/16\nhead=%s\nsha=%s\nmg=%s\ndraft=false\nadd=1\ndel=0\nurl=https://github.com/test/sample/pull/%s\ndemo=false\nmix=%s\nsec=%s\nbuild=%s\nhold=\ncommits=변경 %s\nfile=docs/x%s.md\n' "$pr" "$is" "$br" "$sha" "$mg" "$pr" "$mx" "$sc" "$bl" "$is" "$is"
        done < "$STUB_PRS" ;;
    esac ;;
  "pr diff") : ;;
  *) exit 1 ;;
esac
STUBEOF
  chmod +x "$stub/gh"
  (
    cd "$work" || exit 1
    git config url."$d/origin.git".insteadOf https://github.com/test/sample.git
    git remote set-url origin https://github.com/test/sample.git || exit 1
    export PATH="$stub:$PATH" STUB_PRS="$d/prs"
    pos() { grep -n -m1 "$2" <<< "$1" | cut -d: -f1; }   # pos <출력> <찾을 글> → 줄 번호
    local out
    out="$(bash scripts/review.sh brief qa 2>/dev/null)"
    [ "$(pos "$out" '이슈 #61 ')" -lt "$(pos "$out" '이슈 #62 ')" ] && [ "$(pos "$out" '이슈 #62 ')" -lt "$(pos "$out" '이슈 #63 ')" ] \
      && ok "번호가 거꾸로(PR 73 → 72 → 71)여도 앞 장(#61) → #62 → #63 순서로 놓임" || bad "쌓은 줄이 앞 장 순서가 아님" "$(grep -n '| .*이슈 #' <<< "$out")"
    grep -qF "ℹ 앞 장 #61 다음에 들어감" <<< "$out" && grep -qF "ℹ 앞 장 #61 #62 다음에 들어감" <<< "$out" && ok "세 장 줄 — #62 는 #61 · #63 은 #61 #62 다음이라고 보임" || bad "세 장 줄의 ℹ 줄이 다름" "$(grep -o 'ℹ 앞 장[^/]*' <<< "$out")"
    check "세 장 줄 — 앞 장을 기다릴 뿐이면 어느 카드도 🔴 보류가 아님" 0 "" "🔴" -- bash scripts/review.sh brief qa
    # 앞 장 🟡 · 뒤 장 🟢 — 보안 「확인」으로 #61 만 🟡 · 쌓지 않은 #70 은 🟢 : 70 → 61 → 62 → 63 (뒤 장이 앞 장 색을 따라 같은 줄에 붙음)
    out="$(SEC_73='보안 검사: 통과 · 실패 0건 · 확인 1건' bash scripts/review.sh brief qa 2>/dev/null)"
    [ "$(pos "$out" '이슈 #61 ')" -lt "$(pos "$out" '이슈 #62 ')" ] && [ "$(pos "$out" '이슈 #62 ')" -lt "$(pos "$out" '이슈 #63 ')" ] \
      && ok "앞 장이 🟡 이어도 #61 → #62 → #63 (표)" || bad "앞 장이 🟡 일 때 줄 순서가 뒤집힘" "$(grep -n '| .*이슈 #' <<< "$out")"
    for f in questions schema; do
      out="$(SEC_73='보안 검사: 통과 · 실패 0건 · 확인 1건' bash scripts/review.sh brief qa --dialog $f 2>/dev/null)"
      if [ "$f" = questions ]; then a="$(grep -o '이슈 #[0-9]* ·' <<< "$out" | uniq | tr -d '\n')"; else a="$(grep -o '"qa_[0-9]*":{"type"' <<< "$out" | grep -o 'qa_[0-9]*' | tr -d '\n')"; fi
      case "$f:$a" in "questions:이슈 #70 ·이슈 #61 ·이슈 #62 ·이슈 #63 ·"|"schema:qa_70qa_61qa_62qa_63") ok "선택 창($f) 순서도 70 → 61 → 62 → 63" ;; *) bad "선택 창($f) 순서가 다름: $a" ;; esac
    done
    # 앞 장 🔴 — 뒤 장은 「앞 장 보류 — 함께 멈춤」 · 🔴
    out="$(MIX_73='혼입 검사: 실패' bash scripts/review.sh brief qa 2>/dev/null)"
    [ "$(grep -cF '⏸ 앞 장 #61 보류 — 함께 멈춤' <<< "$out")" = 2 ] && ok "앞 장이 🔴 이면 뒤 두 장에 「앞 장 #61 보류 — 함께 멈춤」" || bad "앞 장 보류가 뒤 장에 안 보임" "$(grep -n '함께 멈춤' <<< "$out")"
    # 다른 이유의 ❌ (보안 실패) 는 지금처럼 🔴 보류 — ℹ 줄이 있어도 가려지지 않음
    check "다른 이유(보안 실패)의 ❌ 는 지금처럼 🔴 보류" 0 "🔴 보류" "" -- env SEC_72='보안 검사: 실패 2건 · 확인 0건' bash scripts/review.sh brief qa
    # 선행 대기 중 GitHub 의 CONFLICTING 은 앞 장이 빠진 qa 와 견준 헛결과일 수 있다 → ❌ 로 막지 않고 알림 · 쌓지 않은 이슈의 CONFLICTING 은 그대로 ❌
    check "선행 대기 중 CONFLICTING — ❌ 충돌로 막지 않고 「앞 장이 든 뒤 다시 확인」" 0 "ℹ 충돌 여부는 앞 장 #61 이 qa 에 든 뒤 다시 확인" "❌ 충돌" -- env MG_72=CONFLICTING bash scripts/review.sh brief qa
    check "쌓지 않은 이슈의 CONFLICTING 은 그대로 ❌ 충돌" 0 "❌ 충돌" "" -- env MG_74=CONFLICTING bash scripts/review.sh brief qa
    # 선행 이슈 PR 이 열려 있지 않으면 ⚠ — 고를 수는 있으나 먼저 올려야 함을 알림
    check "앞 장의 열린 qa PR 이 없으면 ⚠ 로 알림" 0 "⚠ 앞 장 #61 은 qa 에 없고 열린 qa PR 도 없음" "" -- env STUB_SKIP=73 bash scripts/review.sh brief qa
    # 선행이 둘이고 서로 다른 줄 — 뒤 장(#67)은 두 앞 장(#65 · #66) 뒤 · 앞 장 🔴 도 전해짐 (줄을 합쳐 위상 순서로)
    out="$(STUB_PRS="$d/prs2" bash scripts/review.sh brief qa 2>/dev/null)"
    [ "$(pos "$out" '이슈 #65 ')" -lt "$(pos "$out" '이슈 #67 ')" ] && [ "$(pos "$out" '이슈 #66 ')" -lt "$(pos "$out" '이슈 #67 ')" ] \
      && ok "선행이 둘이고 서로 다른 줄(PR 77 · 79 · 76) — 뒤 장 #67 은 두 앞 장 뒤" || bad "뒤 장이 앞 장보다 먼저 놓임" "$(grep -n '| .*이슈 #' <<< "$out")"
    out="$(STUB_PRS="$d/prs2" MIX_79='혼입 검사: 실패' bash scripts/review.sh brief qa 2>/dev/null)"
    grep -qF '⏸ 앞 장 #66 보류 — 함께 멈춤' <<< "$out" && ok "선행이 둘 — 둘째 줄 앞 장(#66)의 🔴 도 뒤 장에 전해짐" || bad "둘째 줄의 앞 장 보류가 전해지지 않음" "$(grep -n '함께 멈춤' <<< "$out")"
    # 번호를 주어 거른 카드 — 열려 있는 앞 장 PR 을 「없음」이라 하지 않고 「이번 카드에 없음」 · 그 이유만으로 🟡 이 되지 않음
    out="$(bash scripts/review.sh brief qa 62 2>/dev/null)"
    grep -qF '앞 장 #61 은 이번 카드에 없음(열린 qa PR #73)' <<< "$out" && ! grep -qF '열린 qa PR 도 없음' <<< "$out" && ok "번호를 주어 앞 장을 거르면 「이번 카드에 없음(열린 qa PR #73)」" || bad "거른 앞 장을 없다고 함" "$(grep -n '앞 장' <<< "$out")"
    # 승인 때 빌드가 실패해 본문 줄이 「실패」가 되면 다음 카드는 🔴
    check "본문 빌드 줄이 「실패」면 카드가 ❌ 빌드 · 🔴 보류" 0 "❌ 빌드" "" -- env BLD_72='빌드 확인: qa 머지 결과 실패 (승인 때 확인)' bash scripts/review.sh brief qa
    # 앞 장이 qa 에 들어가면 CONFLICTING 은 지금처럼 ❌ · ℹ 줄 없음
    git checkout -q qa && git merge -q --no-ff -m "#61 qa" origin/issue/61-a && git push -q origin qa 2>/dev/null || exit 1
    check "선행이 이미 qa 에 있으면 CONFLICTING 은 그대로 ❌ 충돌" 0 "❌ 충돌" "충돌 여부는 앞 장" -- env MG_72=CONFLICTING bash scripts/review.sh brief qa
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$d/pass"
  ) || { bad "줄 시험"; return; }
  PASS="$(cat "$d/pass")"
}

# ============================================================ 여러 장 한 명령 — 앞 이슈를 먼저 머지해야 뒤 이슈가 지나간다
t_stackmulti() {
  echo "[stack] 한 명령으로 prod 여러 장 — 앞 이슈 장이 먼저 머지돼야 뒤 이슈 장이 통과 (#1141)"
  mkrepo sm || { bad "여러 장 시험 레포 준비 실패"; return; }
  local work="$W/sm/work" stub="$W/sm/stub" BD="$W/sm/bodies" SD="$W/sm/state"
  mkdir -p "$stub" "$BD" "$SD"
  cat > "$stub/gh" <<'STUBEOF'
#!/usr/bin/env bash
brof() { case "$1" in 43) echo issue/20-a ;; 44) echo issue/21-b ;; esac; }
case "$1 $2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "api repos/"*"/pulls/"*"/reviews") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "issue view") f="$FAKE_BODY_DIR/$3"; [ -f "$f" ] && cat "$f" || exit 1 ;;
  "pr view")
    br="$(brof "$3")"; [ -n "$br" ] || exit 1
    case "$*" in
      *mergeCommit*) cat "$STUB_SD/mc_$3" 2>/dev/null ;;
      *"--json body"*) echo "" ;;
      *mergeable,headRefOid*) printf 'MERGEABLE\t%s\n' "$(git rev-parse "origin/$br")" ;;
      *"--json state,headRefOid"*) printf 'OPEN\t%s\n' "$(git rev-parse "origin/$br")" ;;
      *author*) printf 'OPEN\tprod\tauthor\t%s\t%s\tfalse\t제목\n' "$br" "$(git rev-parse "origin/$br")" ;;
      *) printf 'OPEN\tprod\t%s\t%s\tfalse\n' "$br" "$(git rev-parse "origin/$br")" ;;
    esac ;;
  "pr merge")
    n="$3"; br="$(brof "$n")"; P="$STUB_SD/pusher"; [ -d "$P" ] || git clone -q "$(git remote get-url origin)" "$P" || exit 1
    git -C "$P" fetch -q origin || exit 1; sha="$(git -C "$P" rev-parse "origin/$br")"
    c="$(git -C "$P" commit-tree "$(git -C "$P" merge-tree --write-tree origin/prod "$sha")" -p origin/prod -p "$sha" -m "#$n sim")" && git -C "$P" push -q origin "$c:refs/heads/prod" 2>/dev/null || exit 1
    echo "$c" > "$STUB_SD/mc_$n"; echo "MERGE $n" >> "$STUB_LOG" ;;
  "issue comment") exit 0 ;;
  *) exit 1 ;;
esac
STUBEOF
  chmod +x "$stub/gh"
  (
    cd "$work" || exit 1
    export PATH="$stub:$PATH" STUB_LOG="$W/sm/log" STUB_SD="$SD" FAKE_BODY_DIR="$BD"; : > "$STUB_LOG"
    printf '목적\n' > "$BD/20"; printf '선행: #20\n' > "$BD/21"
    branch "$work" issue/20-a prod docs/a.md "#20 앞" || exit 1
    git checkout -q -b issue/21-b origin/issue/20-a && echo "// b" >> docs/a.md && git commit -qam "#21 뒤" && git push -q origin issue/21-b 2>/dev/null || exit 1
    git checkout -q qa && git merge -q --no-ff -m q20 origin/issue/20-a && git merge -q --no-ff -m q21 origin/issue/21-b && git push -q origin qa 2>/dev/null && git tag -a QAS-20261201-01 -m q && git push -q origin QAS-20261201-01 2>/dev/null || exit 1
    git checkout -q prod
    s20="$(git rev-parse origin/issue/20-a)"; s21="$(git rev-parse origin/issue/21-b)"
    check "여러 장 — 뒤 이슈(44)를 앞 이슈(43)보다 먼저 적으면 멈춤 · 아무것도 머지하지 않음" 1 "이어 쌓기 — 선행" "머지 완료" -- bash scripts/review.sh approve prod pr:44 pr:43 --head "$s21" --head "$s20" --merge
    [ ! -s "$STUB_LOG" ] && ok "여러 장 — 순서가 틀리면 머지 호출 없음" || bad "순서가 틀렸는데 머지됨" "$(cat "$STUB_LOG")"
    check "여러 장 — 앞 이슈(43) → 뒤 이슈(44) 순서면 둘 다 머지 (앞 장이 반영된 뒤 다시 확인)" 0 "머지 완료" "" -- bash scripts/review.sh approve prod pr:43 pr:44 --head "$s20" --head "$s21" --merge
    [ "$(tr '\n' ' ' < "$STUB_LOG")" = "MERGE 43 MERGE 44 " ] && echo "$PASS" > "$W/sm/pass" && ok "여러 장 — 머지 순서 43 → 44" || bad "머지 순서가 다름" "$(cat "$STUB_LOG")"
  ) || { bad "여러 장 시험"; return; }
  PASS="$(cat "$W/sm/pass")"
}

# ============================================================ 묶음 — 쌓여 밀린 이슈를 맨 위 prod PR 한 장으로 (#1456 · pr.sh --bundle)
t_stackbundle() {
  echo "[stack] 묶음 — 맨 위 이슈의 prod PR 한 장에 앞 이슈를 함께 (#1456 · 실제 git · 가짜 gh)"
  mkrepo sb || { bad "묶음 시험 레포 준비 실패"; return; }
  local d="$W/sb" work="$W/sb/work" stub="$W/sb/stub" BD="$W/sb/bodies" SD="$W/sb/state"
  mkdir -p "$stub" "$BD" "$SD"
  # 가짜 gh — PR 본문은 $STUB_SD/body_<PR> 파일 그대로(카드에는 jq 가 내는 base64 글로 · 승인 · pr.sh 에는 글 그대로) · 묶음 절은 진짜 코드가 읽는다
  cat > "$stub/gh" <<'STUBEOF'
#!/usr/bin/env bash
brof() { case "$1" in 53) echo issue/33-c ;; 51) echo issue/31-a ;; 54) echo issue/90-long ;; 55) echo issue/37-api ;; 56) echo issue/63-z ;; esac; }
case "$1 $2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "api repos/"*"/pulls/"*"/reviews") exit 0 ;;
  "api graphql")
    pr="${STUB_PRN:-53}"; br="$(brof "$pr")"; is="${br#issue/}"; is="${is%%-*}"
    case "$*" in
      *issueOrPullRequest*) printf '@@@@ISS %s\nititle=이슈 %s\n@@\n' "$is" "$is"; cat "$FAKE_BODY_DIR/$is" 2>/dev/null ;;
      *pullRequests*)
        braw=""; f="$STUB_SD/body_$pr"; if [ -f "$f" ] && grep -q '묶음 -->' "$f"; then braw="$(base64 -w0 < "$f")"; fi
        printf '@@@@PR %s %s\ntitle=#%s 제목\nauthor=dev\ndate=12/16\nhead=%s\nsha=%s\nmg=MERGEABLE\ndraft=false\nadd=3\ndel=0\nurl=https://github.com/test/sample/pull/%s\ndemo=false\nmix=혼입 검사: 통과\nsec=보안 검사: 통과 · 실패 0건 · 확인 0건\nbuild=빌드 확인: qa 머지 결과 · 통과\nbraw=%s\ndecided=없음\nremoved=없음\nhold=\ncommits=변경\n' "${STUB_T:-prod}" "$pr" "$is" "$br" "$(git rev-parse "origin/$br")" "$pr" "$braw"
        if [ "$pr" = 54 ]; then for k in $(seq 1 100); do printf 'file=docs/l/x%s.md\n' "$k"; done; elif [ "$pr" = 55 ]; then printf 'file=backend/src/main/java/Api37.java\n'; else printf 'file=backend/src/main/java/B%s.java\n' "$is"; fi ;;
    esac ;;
  "api repos/"*) echo maintain ;;
  "issue view") f="$FAKE_BODY_DIR/$3"; [ -f "$f" ] && cat "$f" || exit 1 ;;
  "pr list") case "$*" in *--head*) [ -z "${STUB_PR:-}" ] || echo "$STUB_PR" ;; esac ;;
  "pr create") echo "CREATE $*" >> "$STUB_LOG"; exit 1 ;;
  "pr edit") n="$3"; while [ $# -gt 0 ]; do [ "$1" != --body-file ] || cp "$2" "$STUB_SD/body_$n"; shift; done; echo "EDIT $n" >> "$STUB_LOG" ;;
  "pr view")
    br="$(brof "$3")"; [ -n "$br" ] || exit 1
    case "$*" in
      *mergeCommit*) cat "$STUB_SD/mc_$3" 2>/dev/null ;;
      *"--json body"*) cat "$STUB_SD/body_$3" 2>/dev/null ;;
      *mergeable,headRefOid*) printf 'MERGEABLE\t%s\n' "$(git rev-parse "origin/$br")" ;;
      *mergeable*) echo MERGEABLE ;;
      *"--json url"*) echo "https://github.com/test/sample/pull/$3" ;;
      *"--json state,headRefOid"*) printf 'OPEN\t%s\n' "$(git rev-parse "origin/$br")" ;;
      *author*) printf "${STUB_STATE:-OPEN}"; printf '\tprod\tauthor\t%s\t%s\tfalse\t제목\n' "$br" "$(git rev-parse "origin/$br")" ;;
      *) printf 'OPEN\tprod\t%s\t%s\tfalse\n' "$br" "$(git rev-parse "origin/$br")" ;;
    esac ;;
  "pr merge")
    n="$3"; br="$(brof "$n")"; P="$STUB_SD/pusher"; [ -d "$P" ] || git clone -q "$(git remote get-url origin)" "$P" || exit 1
    git -C "$P" fetch -q origin || exit 1; sha="$(git -C "$P" rev-parse "origin/$br")"
    c="$(git -C "$P" commit-tree "$(git -C "$P" merge-tree --write-tree origin/prod "$sha")" -p origin/prod -p "$sha" -m "#$n sim")" && git -C "$P" push -q origin "$c:refs/heads/prod" 2>/dev/null || exit 1
    echo "$c" > "$STUB_SD/mc_$n"; echo "MERGE $n" >> "$STUB_LOG" ;;
  "issue comment") echo "COMMENT $3" >> "$STUB_LOG"; exit 0 ;;
  "pr diff") exit 1 ;;   # 큰 PR 에서처럼 실패 — 카드는 이것에 기대지 않아야 한다
  *) exit 1 ;;
esac
STUBEOF
  chmod +x "$stub/gh"
  (
    cd "$work" || exit 1
    export PATH="$stub:$PATH" STUB_LOG="$d/log" STUB_SD="$SD" FAKE_BODY_DIR="$BD"; : > "$STUB_LOG"
    J=backend/src/main/java
    printf '목적\n' > "$BD/31"; printf '둘째\n선행: #31\n' > "$BD/32"; printf '셋째\n선행: #32\n' > "$BD/33"; printf '선행: #31\n' > "$BD/35"; printf '선행: #31\n' > "$BD/36"; printf '목적\n' > "$BD/38"; printf '선행: #38\n' > "$BD/39"
    # #34 는 #33 의 본문 「선행:」 에만 있고 자기 커밋이 없는 이슈(빈 브랜치) — 품은 이슈로 세지 않아야 한다(커밋 기준)
    printf '빈 이슈\n선행: #32\n' > "$BD/34"; printf '셋째\n선행: #32, #34\n' > "$BD/33"
    branch "$work" issue/31-a prod "$J/B31.java" "#31 a" && branch "$work" issue/32-b origin/issue/31-a "$J/B32.java" "#32 b" \
      && git checkout -q -b issue/34-empty origin/issue/32-b && git push -q origin issue/34-empty 2>/dev/null \
      && branch "$work" issue/33-c origin/issue/32-b "$J/B33.java" "#33 c" \
      && branch "$work" issue/35-e origin/issue/31-a "$J/E.java" "#35 e" && branch "$work" issue/38-g prod docs/g38.md "#38 g" && branch "$work" issue/39-h origin/issue/38-g docs/h39.md "#39 h" || exit 1
    # 긴 묶음 — 앞 이슈 40건(#41 … #80 · 이슈마다 파일 3개 = 120개) 위의 #90 (카드 목록이 잘리지 않는지 · 파일 100개 넘김)
    git checkout -q -b issue/90-long prod && mkdir -p docs/l && for k in $(seq 41 80); do echo "$k" > "docs/l/$k-1.md"; echo "$k" > "docs/l/$k-2.md"; echo "$k" > "docs/l/$k-3.md"; git add -A; git commit -qm "#$k 앞 이슈"; done \
      && echo 90 > docs/l/90.md && git add -A && git commit -qm "#90 맨 위" && git push -q origin issue/90-long 2>/dev/null || exit 1
    printf '긴 묶음\n' > "$BD/90"
    # 새 API 주소를 더한 이슈(#37) · 제목이 「#번호 」로 시작하지 않는 커밋이 낀 쌓은 이슈(#61 ← #62 ← #63)
    git checkout -q -b issue/37-api prod && printf 'class Api37 {\n  @GetMapping("/api/x37")\n  void x() {}\n}\n' > "$J/Api37.java" && git add -A && git commit -qm "#37 api" && git push -q origin issue/37-api 2>/dev/null || exit 1
    git checkout -q -b issue/61-x prod && echo x > "$J/B61.java" && git add -A && git commit -qm "#61: 콜론 제목" && git push -q origin issue/61-x 2>/dev/null \
      && branch "$work" issue/62-y origin/issue/61-x "$J/B62.java" "#62 y" && branch "$work" issue/63-z origin/issue/62-y "$J/B63.java" "#63 z" || exit 1
    printf '목적\n' > "$BD/37"; printf '목적\n' > "$BD/61"; printf '선행: #61\n' > "$BD/62"; printf '선행: #62\n' > "$BD/63"
    git checkout -q qa && git merge -q --no-ff -m q33 origin/issue/33-c && git merge -q --no-ff -m q35 origin/issue/35-e && git push -q origin qa 2>/dev/null && git tag -a QAS-20261201-01 -m q && git push -q origin QAS-20261201-01 2>/dev/null || exit 1
    branch "$work" issue/36-f origin/issue/31-a "$J/F.java" "#36 f" || exit 1
    git checkout -q prod && git push -q origin prod:dev 2>/dev/null || exit 1   # 동기화(qa · dev)가 돌 수 있게 dev 도 둔다
    # ---- 올리기 (pr.sh --bundle)
    check "(정상) --bundle — 선행이 prod 에 없어도 PR 본문까지 나옴 · 품은 이슈 수(자기 커밋이 없는 #34 는 세지 않음)" 0 "## 함께 들어가는 이슈 (2건)" "- #34" -- bash scripts/pr.sh issue/33-c 33 prod --bundle --dry-run
    grep -qF -- "- #31 목적" <<< "$OUT" && grep -qF -- "- #32 둘째" <<< "$OUT" && ok "(정상) 본문에 품은 이슈가 빠짐없이 — 번호 · 제목 (#31 · #32)" || bad "본문 묶음 절에 품은 이슈가 다 없음" "$(printf '%s' "$OUT" | tail -12)"
    check "(경계) 옵션이 없으면 쌓은 이슈의 prod PR 은 지금처럼 멈춤" 1 "의 커밋이 origin/prod 에 아직 없음 — 그 이슈를 prod 에 먼저" "함께 들어가는 이슈" -- bash scripts/pr.sh issue/33-c 33 prod --dry-run
    check "(예외) 품은 것이 최신 QAS 에 없으면 PR 을 만들지 않음" 1 "최신 검수 QAS-20261201-01 에 들어 있지 않습니다" "[--dry-run] PR:" -- bash scripts/pr.sh issue/36-f 36 prod --bundle --dry-run
    check "(예외) 쌓은 AI 도구 변경은 묶지 않음" 1 "AI 도구 변경은 묶지 않습니다" "[--dry-run] PR:" -- bash scripts/pr.sh issue/39-h 39 prod --bundle --dry-run
    check "(예외) --bundle 은 prod 에만 — qa 는 거부" 2 "--bundle 은 prod 대상에만" "" -- bash scripts/pr.sh issue/33-c 33 qa --bundle --dry-run
    check "(예외) --bundle 은 prod 에만 — qa+prod 는 거부" 2 "--bundle 은 prod 대상에만" "" -- bash scripts/pr.sh issue/39-h 39 qa+prod --bundle --dry-run
    # prod 와 충돌 — prod 에 같은 파일이 다른 내용으로 먼저 들어감
    echo "// prod 쪽" > "$J/E.java" && git add -A && git commit -qm "prod 쪽 E" && git push -q origin prod 2>/dev/null || exit 1
    check "(예외) prod 와 충돌하면 --bundle 이어도 PR 을 만들지 않음" 1 "origin/prod 와 충돌" "[--dry-run] PR:" -- bash scripts/pr.sh issue/35-e 35 prod --bundle --dry-run
    # ---- 카드 (review.sh brief prod) — 본문은 실제 글(시작 · 끝 표시 · 「- #번호 제목」 줄)을 진짜 코드가 읽는다
    git config url."$d/origin.git".insteadOf https://github.com/test/sample.git; git remote set-url origin https://github.com/test/sample.git || exit 1
    sec() { printf '<!-- 묶음 -->\n## 함께 들어가는 이슈 (%s건)\n설명 줄 #999 는 번호로 세지 않음\n' "$#"; for x in "$@"; do printf -- '- #%s 제목 %s #777\n' "$x" "$x"; done; printf '<!-- /묶음 -->\n'; }
    body() { printf '연결 이슈: #33\n\n## 검사 결과\n- 혼입 검사: 통과\n- #888 절 밖의 줄\n\n'; cat; printf '\n<!-- 이슈 세션 보고 -->\n## 이슈 세션 보고\n> 없음\n<!-- /이슈 세션 보고 -->\n'; }
    sec 31 32 | body > "$SD/body_53"
    check "(정상) 카드 — 묶음 PR 은 함께 들어가는 이슈 수와 목록이 보이고 🔴 보류가 아님" 0 "ℹ 묶음 — 이 한 장에 앞 이슈 2건이 함께 들어감: #31 #32" "🔴 보류" -- bash scripts/review.sh brief prod
    sec 31 | body > "$SD/body_53"
    check "(예외) 카드 — 본문 목록이 지금 품은 이슈와 다르면 ❌" 0 "❌ 묶음 목록이 다름 — 본문 #31 · 지금 #31 #32" "ℹ 묶음" -- bash scripts/review.sh brief prod
    { sec 31 32; sec 31 32; } | body > "$SD/body_53"
    check "(예외) 카드 — 묶음 절이 둘이면 ❌ 깨짐" 0 "❌ 묶음 절이 깨짐" "ℹ 묶음" -- bash scripts/review.sh brief prod
    sec 31 32 | grep -v '^<!-- /묶음' | body > "$SD/body_53"
    check "(예외) 카드 — 끝 표시가 없으면 ❌ 깨짐" 0 "❌ 묶음 절이 깨짐" "ℹ 묶음" -- bash scripts/review.sh brief prod
    printf '' | body > "$SD/body_53"
    check "(경계) 카드 — 묶음 절이 없는 쌓은 prod PR 은 지금처럼 ❌ 이어 쌓음" 0 "❌ 이어 쌓음 — 선행" "묶음" -- bash scripts/review.sh brief prod
    sec 99 | body > "$SD/body_51"
    check "(예외) 카드 — 쌓지 않은 prod PR 에 묶음 절이 있어도 목록을 견줘 ❌" 0 "❌ 묶음 목록이 다름 — 본문 #99 · 지금 없음" "ℹ 묶음" -- env STUB_PRN=51 bash scripts/review.sh brief prod
    sec 31 32 | body > "$SD/body_53"
    check "(경계) 카드 — qa PR 본문의 묶음 절은 읽지 않음" 0 "" "묶음" -- env STUB_T=qa bash scripts/review.sh brief qa
    # 긴 묶음 — 40건 번호가 선택 창에 모두 보이고 · 파일은 GitHub 의 앞 100개가 아니라 전체(121개)로 센다
    # shellcheck disable=SC2046
    sec $(seq 41 80) | body > "$SD/body_54"
    check "(정상) 긴 묶음 — 선택 창에 40건 표시 · 파일 수는 전체(121개)" 0 "앞 이슈 40건이 함께 들어감" "파일 100개" -- env STUB_PRN=54 bash scripts/review.sh brief prod --dialog questions
    miss=""; for k in $(seq 41 80); do grep -qF "#$k" <<< "$OUT" || miss="$miss $k"; done
    [ -z "$miss" ] && grep -qF "파일 121개" <<< "$OUT" && ok "(정상) 긴 묶음 — 번호 40개가 하나도 잘리지 않음 · 「파일 121개」" || bad "긴 묶음 카드에서 빠진 번호:${miss:- 없음} · 파일 수" "$(grep -o '파일 [0-9]*개' <<< "$OUT" | head -2)"
    # 2회차 지적 — 새 API 주소는 gh pr diff 가 실패해도 git 으로 · 번호를 읽지 못한 커밋이 끼면 멈춤 · qa 카드의 파일 수는 전과 같게
    printf '' | body > "$SD/body_55"
    check "(정상) prod 카드 — gh pr diff 가 실패해도 새 API 주소가 보임" 0 "새 API 주소: /api/x37" "" -- env STUB_PRN=55 bash scripts/review.sh brief prod
    sec 62 | body > "$SD/body_56"
    check "(예외) 카드 — 제목이 「#61: …」 인 커밋이 끼면 본문 목록(#62)과 같아 보여도 ❌ · 그 커밋을 보임" 0 "❌ 묶음 — 품은 이슈를 커밋으로 세지 못함" "ℹ 묶음" -- env STUB_PRN=56 bash scripts/review.sh brief prod
    grep -qF "#61: 콜론 제목" <<< "$OUT" && ok "(예외) 카드에 번호를 읽지 못한 커밋 제목이 나옴" || bad "카드에 그 커밋이 안 나옴" "$(grep -n '묶음' <<< "$OUT")"
    check "(예외) 품은 이슈 세기(올리기 · 카드 · 승인이 함께 쓰는 함수) — 번호를 읽지 못한 커밋이 있으면 실패하고 그 커밋을 냄" 2 "#61: 콜론 제목" "" -- bash -c '. scripts/gh-lib.sh; bundle_now origin/issue/63-z 63'
    # qa 에 긴 묶음의 앞쪽 절반이 이미 들어가 있어도 qa 카드의 파일 수는 이슈 변경 기준(121) 그대로 — prod 카드용 「100개 넘으면 다시 세기」가 qa 를 건드리지 않는다
    git checkout -q qa && git merge -q --no-ff -m q90 origin/issue/90-long~21 && git push -q origin qa 2>/dev/null && git checkout -q prod || exit 1
    check "(경계) qa 카드 — 파일이 100개여도 prod 식으로 다시 세지 않음(이슈 변경 기준 121개 그대로)" 0 "파일 121개" "" -- env STUB_T=qa STUB_PRN=54 bash scripts/review.sh brief qa
    # ---- 승인 (review.sh approve prod)
    s33="$(git rev-parse origin/issue/33-c)"; s31="$(git rev-parse origin/issue/31-a)"
    printf '' | body > "$SD/body_53"
    check "(경계) 승인 — 묶음 절이 없는 쌓은 prod PR 은 지금처럼 거부" 1 "이어 쌓기 — 선행" "머지 완료" -- bash scripts/review.sh approve prod pr:53 --head "$s33" --merge
    sec 31 | body > "$SD/body_53"
    check "(예외) 승인 — PR 을 올린 뒤 품은 이슈가 달라졌으면(본문 #31 · 지금 #31 #32) 멈춤" 1 "묶음 — PR 본문의 함께 들어가는 이슈(#31)가 지금 품은 이슈(#31 #32)와 다름" "머지 완료" -- bash scripts/review.sh approve prod pr:53 --head "$s33" --merge
    sec 31 32 34 | body > "$SD/body_53"
    check "(예외) 승인 — 본문 목록이 더 많아도(#34) 멈춤" 1 "와 다름" "머지 완료" -- bash scripts/review.sh approve prod pr:53 --head "$s33" --merge
    { sec 31 32; sec 31 32; } | body > "$SD/body_53"
    check "(예외) 승인 — 묶음 절이 둘이면 거부" 1 "절이 깨짐" "머지 완료" -- bash scripts/review.sh approve prod pr:53 --head "$s33" --merge
    sec 31 32 | grep -v '^<!-- /묶음' | body > "$SD/body_53"
    check "(예외) 승인 — 끝 표시가 없으면 거부" 1 "절이 깨짐" "머지 완료" -- bash scripts/review.sh approve prod pr:53 --head "$s33" --merge
    check "(예외) 승인 — 쌓지 않은 prod PR 에 묶음 절이 있으면(본문 #99 · 지금 없음) 거부" 1 "와 다름" "머지 완료" -- bash scripts/review.sh approve prod pr:51 --head "$s31" --merge
    [ ! -s "$STUB_LOG" ] && ok "(예외) 거부된 승인 여섯 — 머지 · 댓글 호출 없음" || bad "거부됐는데 머지 · 댓글이 나감" "$(cat "$STUB_LOG")"
    # 다시 실행해 본문 맞추기 — 열린 PR(본문 목록이 옛것 #31)에 pr.sh --bundle 을 다시 돌리면 묶음 절만 지금 목록으로 바뀌고 나머지 본문은 그대로
    sec 31 | body > "$SD/body_53"
    check "(정상) 다시 실행 — 열린 PR 본문의 묶음 절을 이번 목록으로 바꿔 씀" 0 "「함께 들어가는 이슈」 절을 이번 목록으로 바꿔 씀" "PR #53 생성" -- env STUB_PR=53 PR_JUDGE_TRIES=1 PR_JUDGE_SLEEP=0 bash scripts/pr.sh issue/33-c 33 prod --bundle
    [ "$(grep -c '^<!-- 묶음 -->$' "$SD/body_53")" = 1 ] && grep -qxF -- "- #32 둘째" "$SD/body_53" && grep -qxF -- "- #888 절 밖의 줄" "$SD/body_53" && [ "$(grep -c '^## 이슈 세션 보고' "$SD/body_53")" = 1 ] \
      && [ "$(grep -n '^<!-- /묶음 -->$' "$SD/body_53" | cut -d: -f1)" -lt "$(grep -n '^<!-- 이슈 세션 보고 -->$' "$SD/body_53" | cut -d: -f1)" ] \
      && ok "(정상) 다시 실행 — 절 하나 · #32 가 더해짐 · 절 밖 줄과 보고 절은 그대로 · 보고 절 앞" || bad "다시 실행한 본문이 다름" "$(cat "$SD/body_53")"
    : > "$STUB_LOG"
    check "(정상) 승인 — 다시 맞춘 본문 목록이 지금과 같으면 한 번에 머지" 0 "머지 완료" "" -- bash scripts/review.sh approve prod pr:53 --head "$s33" --merge
    [ "$(grep -c '^MERGE ' "$STUB_LOG")" = 1 ] && git fetch -q origin && git merge-base --is-ancestor origin/issue/31-a origin/prod && git merge-base --is-ancestor origin/issue/32-b origin/prod \
      && ok "(정상) 머지 한 번으로 품은 #31 · #32 커밋이 prod 에 들어감" || bad "묶음 머지 결과가 다름" "$(cat "$STUB_LOG")"
    [ "$(grep -cx 'COMMENT 31' "$STUB_LOG")" = 1 ] && [ "$(grep -cx 'COMMENT 32' "$STUB_LOG")" = 1 ] && [ "$(grep -cx 'COMMENT 33' "$STUB_LOG")" = 1 ] && ! grep -qx 'COMMENT 34' "$STUB_LOG" \
      && [ "$(grep -n '^MERGE ' "$STUB_LOG" | cut -d: -f1)" -lt "$(grep -n -m1 '^COMMENT ' "$STUB_LOG" | cut -d: -f1)" ] \
      && ok "(정상) 머지가 끝난 뒤 품은 이슈마다 댓글 한 줄씩(#31 · #32) + 맨 위 #33 · 빈 #34 에는 없음" || bad "품은 이슈 댓글이 다름" "$(cat "$STUB_LOG")"
    [ "$(grep -c '동기화 qa' <<< "$OUT")" = 1 ] && [ "$(grep -c '동기화 dev\|^CREATE .*--base dev' <<< "$OUT"$'\n'"$(cat "$STUB_LOG")")" = 1 ] && ok "(정상) 동기화는 정확히 한 번 — qa 한 번 · dev 한 번" || bad "동기화 횟수가 qa 1 · dev 1 이 아님" "$(grep -n '동기화' <<< "$OUT"; grep -n CREATE "$STUB_LOG")"
    check "(예외) 같은 승인을 다시 돌리면 이미 머지된 PR 이라 거부 — 댓글이 두 번 달리지 않음" 1 "" "머지 완료" -- env STUB_STATE=MERGED bash scripts/review.sh approve prod pr:53 --head "$s33" --merge
    [ "$(grep -c '^COMMENT ' "$STUB_LOG")" = 3 ] && [ "$(grep -c '^MERGE ' "$STUB_LOG")" = 1 ] && ok "(예외) 다시 돌린 뒤에도 댓글 3줄 · 머지 1번 그대로" || bad "다시 돌린 승인이 댓글 · 머지를 더함" "$(cat "$STUB_LOG")"
    echo "$PASS $FAIL" > "$d/pass"
  ) || { bad "묶음 시험"; return; }
  read -r PASS FAIL < "$d/pass"
}

# ============================================================ conflict-merge — 이어 쌓은 이슈의 되돌림은 rerere 를 끈다
t_stackconf() {
  echo "[stack] conflict-merge — 이어 쌓은 이슈 되돌림 (#1141)"
  mkrepo scm || { bad "충돌 시험 레포 준비 실패"; return; }
  local work="$W/scm/work" stub="$W/scm/stub" BD="$W/scm/bodies"
  mkdir -p "$stub" "$BD"
  printf '#!/usr/bin/env bash\nf="$FAKE_BODY_DIR/$3"; [ -f "$f" ] && cat "$f" || exit 1\n' > "$stub/gh"; chmod +x "$stub/gh"
  (
    cd "$work" || exit 1
    export PATH="$stub:$PATH" FAKE_BODY_DIR="$BD" CONFLICT_DIR="$W/scm/cw" NO_FETCH=1
    printf '목적\n' > "$BD/50"; printf '선행: #50\n' > "$BD/51"
    git checkout -q -b issue/50-a prod && echo "line=a" > docs/c.md && git add -A && git commit -qm "#50 a" && git push -q origin issue/50-a 2>/dev/null
    git checkout -q -b issue/51-b issue/50-a && echo "line=b" > docs/c.md && git commit -qam "#51 b" && git revert --no-edit HEAD >/dev/null 2>&1 && git push -q origin issue/51-b 2>/dev/null || exit 1
    git checkout -q dev 2>/dev/null || git checkout -q -b dev prod; echo "line=dev" > docs/c.md && git add -A && git commit -qm "#9 dev 쪽" && git push -q origin dev 2>/dev/null || exit 1
    git checkout -q prod
    check "이어 쌓은 이슈의 되돌림 충돌 — 되돌림으로 알아보고 rerere 를 끔 (종료 3)" 3 "되돌림(prod 대비 바뀐 내용 없음) — rerere 끄고 머지" "" -- bash scripts/conflict-merge.sh 51 dev
    echo "$PASS" > "$W/scm/pass"
  ) || { bad "충돌 시험"; return; }
  PASS="$(cat "$W/scm/pass")"
}

# ============================================================ 확인하지 못하면 멈춤 · 겹침 지우기 (#1236)
t_stackgit() {
  echo "[stack] 허용 끝 커밋 겹침 지우기 · 판정에 쓰는 git 이 실패하면 통과가 아님 (#1236)"
  mkrepo sg || { bad "시험 레포 준비 실패"; return; }
  local work="$W/sg/work" stub="$W/sg/stub" gb="$W/sg/gitbin" BD="$W/sg/bodies"
  mkdir -p "$stub" "$BD" "$gb"
  printf '#!/usr/bin/env bash\nf="$FAKE_BODY_DIR/$3"; [ -f "$f" ] && cat "$f" || exit 1\n' > "$stub/gh"; chmod +x "$stub/gh"
  # 가짜 git — 시험 폴더의 PATH 에서만 쓴다. FAKE_GIT_FAIL(인자에 이 글이 든 git 명령이 실패 · 종료 FAKE_GIT_RC 기본 128) · FAKE_GIT_RC1(그 명령은 출력은 그대로 두고 종료 1 만 돌려줌 — merge-tree 의 충돌 종료 코드 모사)
  cat > "$gb/git" <<'GITEOF'
#!/usr/bin/env bash
if [ -n "${FAKE_GIT_FAIL:-}" ] && [[ "$*" == *"$FAKE_GIT_FAIL"* ]]; then echo "fatal: fake git failure" >&2; exit "${FAKE_GIT_RC:-128}"; fi
if [ -n "${FAKE_GIT_RC1:-}" ] && [[ "$*" == *"$FAKE_GIT_RC1"* ]]; then "$REAL_GIT" "$@"; exit 1; fi
exec "$REAL_GIT" "$@"
GITEOF
  chmod +x "$gb/git"
  (
    cd "$work" || exit 1
    export PATH="$stub:$PATH" FAKE_BODY_DIR="$BD" NO_FETCH=1 REAL_GIT="$(command -v git)"
    local GP="$gb:$PATH" i prev pre q n
    # ---- 정상: 서로 겹치는 선행 12단 — 앞 이슈를 전부 선행으로 적은 사슬
    printf '목적\n' > "$BD/100"; prev=prod
    for i in 101 102 103 104 105 106 107 108 109 110 111; do
      pre=""; for ((q=100; q<i; q++)); do pre="$pre #$q"; done; printf '선행:%s\n' "$pre" > "$BD/$i"
    done
    i=100; while [ "$i" -le 111 ]; do
      git checkout -q -b "issue/$i-s" "$prev" && echo "// $i" > "docs/s$i.md" && git add -A && git commit -q -m "#$i s" && git push -q origin "issue/$i-s" 2>/dev/null || exit 1
      prev="origin/issue/$i-s"; i=$((i+1))
    done
    git checkout -q prod
    OUT="$(bash -c '. scripts/gh-lib.sh; stack_allow 111 origin/prod origin/issue/111-s; rc=$?; m=0; for k in "${!STACK_SEEN[@]}"; do n=$(wc -w <<< "${STACK_SEEN[$k]}"); [ "$n" -le "$m" ] || m=$n; done; echo "rc=$rc tips=$(wc -w <<< "$STACK_TIPS") maxseen=$m"' 2>&1)"
    if [[ "$OUT" =~ rc=0\ tips=([0-9]+)\ maxseen=([0-9]+) ]] && [ "${BASH_REMATCH[1]}" -le 11 ] && [ "${BASH_REMATCH[2]}" -le 12 ]; then ok "12단 겹침 — 허용 끝 커밋 ${BASH_REMATCH[1]}개 · 한 선행의 목록 최대 ${BASH_REMATCH[2]}칸 (선행 11개를 넘지 않음)"
    else bad "12단 겹침 — 허용 끝 커밋 목록이 선행 수를 넘음" "$OUT"; fi
    OUT="$(bash -c '. scripts/gh-lib.sh; stack_allow 111 origin/prod origin/issue/111-s; for p in 100 105 110; do echo "first[$p]=${STACK_SEEN[$p]%% *}"; done' 2>&1)"
    local ok1=1; for p in 100 105 110; do grep -qxF "first[$p]=$(git rev-parse origin/issue/$p-s)" <<< "$OUT" || ok1=0; done
    if [ "$ok1" = 1 ]; then ok "겹침을 지워도 STACK_SEEN 의 첫 칸은 그 선행의 끝 커밋"; else bad "STACK_SEEN 첫 칸이 그 선행의 끝이 아님" "$OUT"; fi
    check "12단 — 혼입 검사는 통과 · 허용한 선행 11개를 보임" 0 "#110(커밋 1)" "혼입 검사: 실패" -- bash scripts/check-mix.sh issue/111-s 111

    # ---- 예외: 선행을 확인하는 git 이 실패하면 통과가 아니다 (선행 #20 위의 #21)
    printf '목적\n' > "$BD/20"; printf '선행: #20\n' > "$BD/21"
    git checkout -q -b issue/20-a prod && echo a > docs/a20.md && git add -A && git commit -q -m "#20 a" && git push -q origin issue/20-a 2>/dev/null || exit 1
    git checkout -q -b issue/21-b issue/20-a && echo b > docs/b21.md && git add -A && git commit -q -m "#21 b" && git push -q origin issue/21-b 2>/dev/null || exit 1
    git checkout -q prod
    check "git 정상 — 선행 #20 위의 #21 은 통과(기준)" 0 "이어 쌓기 허용 #20(커밋 1)" "혼입 검사: 실패" -- bash scripts/check-mix.sh issue/21-b 21
    local pat name
    for pat in "--format=%H|%P|%s@@커밋 관계(커밋 · 부모 · 제목) 목록" "for-each-ref@@선행 브랜치 목록"; do
      name="${pat#*@@}"; pat="${pat%%@@*}"
      check "check-mix 의 $name 을 읽는 git 이 실패 → 이어 쌓기를 허용하지 않고 이유를 보임(종료 2 · 받은 커밋 관계 없이 판정하지 않음)" 2 "커밋 관계를 읽지 못했습니다" "이어 쌓기 허용" -- env PATH="$GP" FAKE_GIT_FAIL="$pat" bash scripts/check-mix.sh issue/21-b 21
    done

    # ---- 예외: check-mix 의 커밋 · 머지 목록 · 시작점 · 서명 줄 목록을 읽는 git 이 실패하면 통과가 아니다 (선행 없는 이슈 #80)
    printf '목적\n' > "$BD/80"
    git checkout -q -b issue/80-solo prod && echo s > docs/s80.md && git add -A && git commit -q -m "#80 solo" && git push -q origin issue/80-solo 2>/dev/null || exit 1
    git checkout -q prod
    check "git 정상 — 선행 없는 #80 은 통과(기준)" 0 "혼입 검사: 통과" "" -- bash scripts/check-mix.sh issue/80-solo 80
    for pat in "--no-merges origin/issue/80-solo|① 커밋 목록" "log --merges --format=%H %P origin/issue/80-solo|② 머지 목록" "rev-list --reverse --no-merges origin/issue/80-solo|③ 시작점" "diff --name-only origin/prod...origin/issue/80-solo|④ 바뀐 파일" "rev-list origin/issue/80-solo|⑥ 서명 줄 검사용 목록"; do
      name="${pat#*|}"; pat="${pat%%|*}"
      check "check-mix 의 $name 을 읽는 git 이 실패 → 통과가 아님(종료 2 · git 오류)" 2 "읽지 못했습니다" "혼입 검사: 통과" -- env PATH="$GP" FAKE_GIT_FAIL="$pat" bash scripts/check-mix.sh issue/80-solo 80
    done
    check "이어 쌓은 #21 의 ④ 파일 목록을 읽는 git 이 실패 → 통과가 아님(종료 2)" 2 "읽지 못했습니다" "혼입 검사: 통과" -- env PATH="$GP" FAKE_GIT_FAIL="log --no-merges --format= --name-only origin/issue/21-b" bash scripts/check-mix.sh issue/21-b 21

    # ---- 예외 · 정상: stack_merge_files · stack_commit_files — 실패(1)와 빈 목록(0)을 섞지 않음 · merge-tree 의 충돌 종료 1 은 실패가 아님
    printf '목적\n' > "$BD/90"; printf '선행: #90\n' > "$BD/91"
    git checkout -q -b issue/90-x prod && echo x > docs/x90.md && git add -A && git commit -q -m "#90 x" && git push -q origin issue/90-x 2>/dev/null || exit 1
    git checkout -q -b issue/91-y origin/issue/90-x && echo y > docs/y91.md && git add -A && git commit -q -m "#91 y" && git push -q origin issue/91-y 2>/dev/null || exit 1
    git checkout -q issue/90-x && echo x2 >> docs/x90.md && git add -A && git commit -q -m "#90 x2" && git push -q origin issue/90-x 2>/dev/null || exit 1
    git checkout -q issue/91-y && git merge -q --no-ff origin/issue/90-x -m "#91 선행 #90 받음" && git push -q origin issue/91-y 2>/dev/null || exit 1
    git checkout -q prod
    local t90; t90="$(git rev-parse origin/issue/90-x)"
    local fn='. scripts/gh-lib.sh; "$@"; echo "rc=$?"'
    check "stack_merge_files 정상 — 종료 0 · 목록 비어도 0" 0 "rc=0" "" -- bash -c "$fn" _ stack_merge_files origin/issue/91-y origin/prod "$t90"
    check "stack_merge_files — merge-tree 실패(128) → 1" 0 "rc=1" "" -- env PATH="$GP" FAKE_GIT_FAIL="merge-tree" bash -c "$fn" _ stack_merge_files origin/issue/91-y origin/prod "$t90"
    check "stack_merge_files — 머지 목록을 읽는 git 실패 → 1" 0 "rc=1" "" -- env PATH="$GP" FAKE_GIT_FAIL="log --merges" bash -c "$fn" _ stack_merge_files origin/issue/91-y origin/prod "$t90"
    check "stack_merge_files — merge-tree 종료 1(충돌 모사 · 출력은 정상)은 실패가 아님 → 0" 0 "rc=0" "" -- env PATH="$GP" FAKE_GIT_RC1="merge-tree" bash -c "$fn" _ stack_merge_files origin/issue/91-y origin/prod "$t90"
    check "stack_commit_files 정상 → 0" 0 "rc=0" "" -- bash -c "$fn" _ stack_commit_files origin/issue/91-y origin/prod "$t90"
    check "stack_commit_files — git 실패 → 1" 0 "rc=1" "" -- env PATH="$GP" FAKE_GIT_FAIL="--name-only" bash -c "$fn" _ stack_commit_files origin/issue/91-y origin/prod "$t90"
    check "stack_own_files — 파일 목록을 읽는 git 실패 → 1(빈 목록 0 이 아님)" 0 "rc=1" "" -- env PATH="$GP" FAKE_GIT_FAIL="--name-only" bash -c "$fn" _ stack_own_files origin/issue/91-y 91

    # ---- 예외: stack_pending — 대상(qa)에 아직 없는 선행은 1 · 읽지 못하면 2 · 실패가 「빠진 것 없음」으로 읽히지 않음
    local t20; t20="$(git rev-parse origin/issue/20-a)"
    check "stack_pending 정상 — 선행 #20 이 qa 에 없으면 1 (번호를 보임)" 0 "rc=1" "" -- bash -c "$fn" _ stack_pending issue/21-b 21 qa
    check "stack_pending — 대상(qa)에 있는 커밋 목록을 읽는 git 실패 → 2 (고치기 전에는 0 또는 1 로 읽힘)" 0 "rc=2" "" -- env PATH="$GP" FAKE_GIT_FAIL="rev-list origin/qa" bash -c "$fn" _ stack_pending issue/21-b 21 qa
    check "stack_pending — 커밋 관계(커밋 · 부모 · 제목)를 읽는 git 실패 → 2 (쌓지 않음 4 로 읽지 않음)" 0 "rc=2" "" -- env PATH="$GP" FAKE_GIT_FAIL="--format=%H|%P|%s" bash -c "$fn" _ stack_pending issue/21-b 21 qa
    # ---- 예외: 브랜치 목록 · 커밋 목록을 읽는 git 실패 — 「시작 전 · 지워진 선행」 · 「다른 이슈 커밋 없음」으로 읽지 않음 (두 번째 눈 1회차)
    check "stack_branches_of 정상 — 브랜치를 보임 · 종료 0" 0 "origin/issue/20-a" "" -- bash -c '. scripts/gh-lib.sh; stack_branches_of 20; echo "rc=$?"'
    check "stack_branches_of — 브랜치 없는 이슈는 빈 출력 · 종료 0 (실패와 구분)" 0 "rc=0" "origin/" -- bash -c '. scripts/gh-lib.sh; stack_branches_of 9999; echo "rc=$?"'
    check "stack_branches_of — git 실패 → 1" 0 "rc=1" "rc=128" -- env PATH="$GP" FAKE_GIT_FAIL="for-each-ref" bash -c "$fn" _ stack_branches_of 20
    check "stack_pending — 정상은 1(선행 #20 이 qa 에 없음)" 0 "rc=1" "" -- bash -c "$fn" _ stack_pending issue/21-b 21 qa
    check "stack_pending — 선행 브랜치 목록을 읽는 git 실패 → 2 (고치기 전에는 4=쌓지 않음 → 통과로 읽힘)" 0 "rc=2" "" -- env PATH="$GP" FAKE_GIT_FAIL="for-each-ref" bash -c "$fn" _ stack_pending issue/21-b 21 qa
    check "check-mix — 선행 브랜치 목록을 읽는 git 실패 → 이어 쌓기 확인 실패(종료 2 · 커밋 관계를 받지 못함)" 2 "커밋 관계를 읽지 못했습니다" "혼입 검사: 통과" -- env PATH="$GP" FAKE_GIT_FAIL="for-each-ref" bash scripts/check-mix.sh issue/21-b 21
    check "stack_foreign 정상 — 선행 #20 커밋이 든 #21 은 0" 0 "rc=0" "" -- bash -c "$fn" _ stack_foreign origin/issue/21-b origin/prod 21
    check "stack_foreign 정상 — 선행 없는 #80 은 1" 0 "rc=1" "" -- bash -c "$fn" _ stack_foreign origin/issue/80-solo origin/prod 80
    check "stack_foreign — 커밋 목록을 읽는 git 실패 → 2 (고치기 전에는 1=다른 이슈 커밋 없음)" 0 "rc=2" "" -- env PATH="$GP" FAKE_GIT_FAIL="--format=%H|%P|%s" bash -c "$fn" _ stack_foreign origin/issue/21-b origin/prod 21
    echo "$PASS $FAIL" > "$W/sg/pass"
  ) || { bad "확인하지 못하면 멈춤 시험"; return; }
  read -r PASS FAIL < "$W/sg/pass"
}

# ============================================================ 쌓인 이슈가 늘어도 확인이 느려지지 않음 (#1246)
t_stackcount() {
  echo "[stack] 이어 쌓기 확인 — 쌓인 수가 늘어도 한 단당 git 호출이 늘지 않음 · 같은 명령에서 본문 · 확인을 나눠 씀 · 실패는 나눠 쓰지 않음 (#1246)"
  mkrepo sc || { bad "시험 레포 준비 실패"; return; }
  local work="$W/sc/work" stub="$W/sc/stub" gb="$W/sc/gitbin" BD="$W/sc/bodies"
  mkdir -p "$stub" "$BD" "$gb"
  # 가짜 gh — 본문 파일이 없으면 실패 · 부를 때마다 한 줄 기록. 가짜 git — 부를 때마다 한 줄 기록 · FAKE_GIT_FAIL 이 인자에 들면 실패
  printf '#!/usr/bin/env bash\necho "$*" >> "$GH_COUNT"\nif [ "$2" = list ]; then for f in "$FAKE_BODY_DIR"/*; do case " ${FAKE_CLOSED:-} " in *" $(basename "$f") "*) case "$*" in *"--state open"*) continue ;; esac ;; esac; printf "%%s\\t%%s\\n" "$(basename "$f")" "$(grep -m1 선행 "$f")"; done; exit 0; fi\nf="$FAKE_BODY_DIR/$3"; [ -f "$f" ] && cat "$f" || exit 1\n' > "$stub/gh"; chmod +x "$stub/gh"
  cat > "$gb/git" <<'GITEOF'
#!/usr/bin/env bash
echo x >> "$GIT_COUNT"
if [ -n "${FAKE_GIT_FAIL:-}" ] && [[ "$*" == *"$FAKE_GIT_FAIL"* ]]; then echo "fatal: fake git failure" >&2; exit 128; fi
exec "$REAL_GIT" "$@"
GITEOF
  chmod +x "$gb/git"
  (
    cd "$work" || exit 1
    export PATH="$stub:$PATH" FAKE_BODY_DIR="$BD" NO_FETCH=1 REAL_GIT="$(command -v git)" GH_COUNT="$W/sc/gh.cnt" GIT_COUNT="$W/sc/git.cnt"
    local GP="$gb:$PATH" i k
    # 사슬 — #301 은 prod 에서, 뒤 이슈는 prod 에서 시작해 앞 이슈를 먼저 머지 커밋으로 받고(선행 #앞 받음) 그 뒤에 커밋한다 — 시작점이 머지 커밋이라 매 단 건너가 봐야 한다
    printf '목적\n' > "$BD/301"
    for i in $(seq 302 321); do printf '선행: #%d\n' $((i-1)) > "$BD/$i"; done
    git checkout -q -b issue/301-c prod && echo "// 301" > docs/c301.md && git add -A && git commit -q -m "#301 c" && git push -q origin issue/301-c 2>/dev/null || exit 1
    for i in $(seq 302 321); do
      git checkout -q -b "issue/$i-c" prod && git merge -q --no-ff "origin/issue/$((i-1))-c" -m "#$i 선행 #$((i-1)) 받음" \
        && echo "// $i" > "docs/c$i.md" && git add -A && git commit -q -m "#$i c" && git push -q origin "issue/$i-c" 2>/dev/null || exit 1
    done
    git checkout -q prod
    local calls=() ca
    for k in 4 21; do
      : > "$GIT_COUNT"; env PATH="$GP" bash -c ". scripts/gh-lib.sh; stack_allow $((300+k)) origin/prod origin/issue/$((300+k))-c; echo \"rc=\$? \$STACK_INFO\"" > "$W/sc/out$k" 2>&1
      calls[$k]="$(wc -l < "$GIT_COUNT" | tr -d ' ')"
    done
    if grep -q "^rc=0 #301" "$W/sc/out21"; then ok "21단 사슬 — 앞 이슈 20개를 모두 허용"; else bad "21단 사슬 확인 실패" "$(cat "$W/sc/out21")"; fi
    if [ "${calls[4]}" = "${calls[21]}" ] && [ "${calls[21]}" -le 10 ]; then ok "앞 이슈 3개일 때와 20개일 때 앞 이슈 확인의 git 호출 수가 같음 (둘 다 ${calls[21]}번)"
    else bad "앞 이슈 수에 따라 git 호출이 늘어남 (3개 ${calls[4]}번 · 20개 ${calls[21]}번)"; fi

    # 같은 명령(= 같은 STACK_MEMO_DIR)의 하위 셸끼리 이슈 본문을 한 번만 받음 — review.sh 가 카드 하나에 stack_tips · stack_own_files · stack_pending 을 따로 부른다
    local md="$W/sc/memo" j; mkdir -p "$md"; : > "$GH_COUNT"
    for j in "stack_tips origin/issue/305-c 305" "stack_own_files origin/issue/305-c 305" "stack_pending issue/305-c 305 qa"; do
      env PATH="$GP" STACK_MEMO_DIR="$md" bash -c ". scripts/gh-lib.sh; $j" > /dev/null 2>&1 || true
    done
    ca="$(wc -l < "$GH_COUNT" | tr -d ' ')"
    if [ "$ca" -le 2 ]; then ok "하위 셸 세 번(tips · own_files · pending)에도 이슈 본문은 한 번에 받음 (gh ${ca}번 · 이슈 5개)"; else bad "같은 이슈 본문을 다시 받음 (gh ${ca}번 · 이슈는 5개)"; fi
    # 같은 결과 — 저장 결과를 쓴 판과 쓰지 않은 판이 같은 선행 · 커밋 수를 보임
    local o1 o2
    o1="$(env PATH="$GP" bash -c '. scripts/gh-lib.sh; stack_allow 305 origin/prod origin/issue/305-c; echo "rc=$? $STACK_INFO | $STACK_TIPS"' 2>&1)"
    o2="$(env PATH="$GP" STACK_MEMO_DIR="$md" bash -c '. scripts/gh-lib.sh; stack_allow 305 origin/prod origin/issue/305-c; echo "rc=$? $STACK_INFO | $STACK_TIPS"' 2>&1)"
    if [ "$o1" = "$o2" ] && [[ "$o1" == rc=0\ \#301* ]]; then ok "저장 결과를 나눠 써도 허용 선행 · 끝 커밋이 같음"; else bad "저장 결과를 쓴 판과 다름" "$o1 /// $o2"; fi

    # (#1288) 묶음 읽기는 열린 이슈만 — 닫혔지만 prod 에 없는 앞 이슈는 하나씩 읽어 같은 결과 · 그 밖의 닫힌 이슈가 늘어도 부르는 수는 그대로 · 못 읽으면 실패
    local oc c1 c2 q='. scripts/gh-lib.sh; stack_allow 305 origin/prod origin/issue/305-c; echo "rc=$? $STACK_INFO | $STACK_TIPS"'
    : > "$GH_COUNT"; oc="$(env PATH="$GP" FAKE_CLOSED="303" bash -c "$q" 2>&1)"; c1="$(wc -l < "$GH_COUNT" | tr -d ' ')"
    if [ "$oc" = "$o1" ] && grep -q '^issue list --state open ' "$GH_COUNT"; then ok "(#1288) 닫혔지만 prod 에 없는 앞 이슈(#303)도 찾음 · 묶음은 열린 이슈만 (gh ${c1}번)"; else bad "닫힌 앞 이슈를 놓쳤거나 닫힌 것까지 받음" "$oc /// $o1 /// $(cat "$GH_COUNT")"; fi
    for i in $(seq 900 929); do printf '목적\n' > "$BD/$i"; done
    : > "$GH_COUNT"; env PATH="$GP" FAKE_CLOSED="303 $(seq -s ' ' 900 929)" bash -c "$q" > /dev/null 2>&1; c2="$(wc -l < "$GH_COUNT" | tr -d ' ')"
    if [ "$c1" = "$c2" ]; then ok "(#1288) 닫힌 이슈가 30개 늘어도 gh 호출은 그대로 ($c1 → $c2)"; else bad "닫힌 이슈를 따라 gh 호출이 늘어남: $c1 → $c2" ""; fi
    for i in $(seq 900 929); do rm -f "$BD/$i"; done
    mv "$BD/303" "$W/sc/body303"
    oc="$(env PATH="$GP" FAKE_CLOSED="303" bash -c "$q" 2>&1)"
    if [[ "$oc" == rc=1* ]]; then ok "(#1288) 묶음에 없는 앞 이슈의 본문을 못 읽으면 실패(「선행 없음」이 아님)"; else bad "못 읽은 앞 이슈를 없음으로 읽음" "$oc"; fi
    mv "$W/sc/body303" "$BD/303"

    # 예외: 나눠 쓰는 결과 파일이 비었거나 쓰다 만 것이면 「쌓지 않음」으로 읽지 않고 다시 계산한다
    local f o3 mdx="$W/sc/memox"; mkdir -p "$mdx"
    env PATH="$GP" STACK_MEMO_DIR="$mdx" bash -c '. scripts/gh-lib.sh; stack_allow 305 origin/prod origin/issue/305-c' > /dev/null 2>&1
    for f in "$mdx"/allow*.ok; do : > "$f"; done
    o3="$(env PATH="$GP" STACK_MEMO_DIR="$mdx" bash -c '. scripts/gh-lib.sh; stack_allow 305 origin/prod origin/issue/305-c; echo "rc=$? $STACK_INFO | $STACK_TIPS"' 2>&1)"
    if [ "$o3" = "$o1" ]; then ok "결과 파일이 비어 있으면 쓰지 않고 다시 계산해 같은 결과"; else bad "빈 결과 파일을 그대로 읽음" "$o3 /// $o1"; fi
    for f in "$mdx"/allow*.ok; do head -c 40 "$f" > "$f.cut" 2>/dev/null; printf "%s" "$(cat "$f.cut")" > "$f"; rm -f "$f.cut"; done
    o3="$(env PATH="$GP" STACK_MEMO_DIR="$mdx" bash -c '. scripts/gh-lib.sh; stack_allow 305 origin/prod origin/issue/305-c; echo "rc=$? $STACK_INFO | $STACK_TIPS"' 2>&1)"
    if [ "$o3" = "$o1" ]; then ok "결과 파일이 쓰다 만 것이면 쓰지 않고 다시 계산해 같은 결과"; else bad "쓰다 만 결과 파일을 그대로 읽음" "$o3 /// $o1"; fi
    for f in "$mdx"/tbl*.ok; do printf "%s" "$(head -c 60 "$f")" > "$f"; done
    o3="$(env PATH="$GP" STACK_MEMO_DIR="$mdx" bash -c '. scripts/gh-lib.sh; stack_allow 305 origin/prod origin/issue/305-c; echo "rc=$? $STACK_INFO | $STACK_TIPS"' 2>&1)"
    if [ "$o3" = "$o1" ]; then ok "커밋 관계 파일이 쓰다 만 것이면 쓰지 않고 다시 받아 같은 결과"; else bad "쓰다 만 커밋 관계 파일을 그대로 읽음" "$o3 /// $o1"; fi

    # 예외: 본문 저장 파일이 비었거나 쓰다 만 것이면 「선행 없음」으로 읽지 않고 다시 받는다
    local mdp="$W/sc/memop"; mkdir -p "$mdp"
    env PATH="$GP" STACK_MEMO_DIR="$mdp" bash -c '. scripts/gh-lib.sh; stack_allow 305 origin/prod origin/issue/305-c' > /dev/null 2>&1
    for f in "$mdp"/pre*.ok "$mdp"/bulk.ok; do : > "$f"; done
    o3="$(env PATH="$GP" STACK_MEMO_DIR="$mdp" bash -c '. scripts/gh-lib.sh; stack_allow 305 origin/prod origin/issue/305-c; echo "rc=$? $STACK_INFO | $STACK_TIPS"' 2>&1)"
    if [ "$o3" = "$o1" ]; then ok "본문 저장 파일이 비어 있어도 「선행 없음」으로 읽지 않고 다시 받아 같은 결과"; else bad "빈 본문 저장 파일을 선행 없음으로 읽음" "$o3 /// $o1"; fi
    # 예외: 브랜치 끝이 바뀌면 앞 결과를 쓰지 않는다(같은 저장 폴더 · 앞 이슈 #303 에 커밋을 더함 → 커밋 수가 바뀜) · 머지 뒤 원자료를 다시 읽는다(stack_data_reset)
    local mdk="$W/sc/memok"; mkdir -p "$mdk"
    env PATH="$GP" STACK_MEMO_DIR="$mdk" bash -c '. scripts/gh-lib.sh; stack_allow 305 origin/prod origin/issue/305-c' > /dev/null 2>&1
    git checkout -q issue/303-c && echo "// more" >> docs/c303.md && git add -A && git commit -q -m "#303 더함" && git push -q origin issue/303-c 2>/dev/null; git checkout -q prod
    o3="$(env PATH="$GP" STACK_MEMO_DIR="$mdk" bash -c '. scripts/gh-lib.sh; stack_allow 305 origin/prod origin/issue/305-c; echo "rc=$? $STACK_INFO"' 2>&1)"
    if [[ "$o3" == *"#303(커밋 2)"* ]]; then ok "앞 이슈 브랜치 끝이 바뀌면 같은 저장 폴더여도 앞 결과를 쓰지 않음(#303 커밋 1 → 2)"; else bad "브랜치 끝이 바뀌었는데 앞 결과를 씀" "$o3"; fi
    o3="$(env PATH="$GP" bash -c '. scripts/gh-lib.sh; stack_allow 305 origin/prod origin/issue/305-c; a="$STACK_INFO"; git checkout -q issue/303-c && echo "// more2" >> docs/c303.md && git add -A && git commit -q -m "#303 또 더함" && git push -q origin issue/303-c 2>/dev/null; git checkout -q prod; stack_data_reset; stack_allow 305 origin/prod origin/issue/305-c; echo "rc=$? [$a] -> [$STACK_INFO]"' 2>&1)"
    if [[ "$o3" == *"#303(커밋 2)"*"#303(커밋 3)"* ]]; then ok "머지 · fetch 뒤 stack_data_reset 하면 원자료를 다시 읽어 바뀐 끝을 봄(#303 커밋 2 → 3)"; else bad "stack_data_reset 뒤에도 옛 원자료를 씀" "$o3"; fi
    # 경계: 첫 커밋 판정은 목록 순서(날짜)가 아니라 부모 관계로 — 부모보다 이른 시각의 커밋이 있어도 멀쩡한 이어 쌓기를 막지 않는다
    printf '목적\n' > "$BD/361"; printf '선행: #361\n' > "$BD/362"
    git checkout -q -b issue/361-k prod && echo a > docs/k361.md && git add -A && GIT_COMMITTER_DATE="2031-01-01T00:00:00" git commit -q -m "#361 a" --date="2031-01-01T00:00:00" \
      && echo b >> docs/k361.md && git add -A && GIT_COMMITTER_DATE="2020-01-01T00:00:00" git commit -q -m "#361 b" --date="2020-01-01T00:00:00" && git push -q origin issue/361-k 2>/dev/null \
      && git checkout -q -b issue/362-k prod && git merge -q --no-ff origin/issue/361-k -m "#362 선행 #361 받음" && echo c > docs/k362.md && git add -A && git commit -q -m "#362 c" && git push -q origin issue/362-k 2>/dev/null || exit 1
    git checkout -q prod
    check "앞 이슈의 첫 커밋이 둘째 커밋보다 늦은 시각이어도 이어 쌓기 허용(부모 관계로 첫 커밋을 구함)" 0 "rc=0 #361(커밋 2)" "rc=1" -- env PATH="$GP" bash -c '. scripts/gh-lib.sh; stack_allow 362 origin/prod origin/issue/362-k; echo "rc=$? $STACK_INFO $STACK_ERR"'
    # 같은 어긋남에서 앞 이슈의 첫 커밋(A)에서 갈라 쌓은 이슈 — 목록 순서로 첫 커밋을 고르면 시작점이 허용 밖으로 읽혀 실패(옛 판)
    printf '선행: #361\n' > "$BD/363"
    git checkout -q -b issue/363-k "$(git rev-parse origin/issue/361-k~1)" && echo d > docs/k363.md && git add -A && git commit -q -m "#363 d" && git push -q origin issue/363-k 2>/dev/null || exit 1
    git checkout -q prod
    check "앞 이슈의 첫 커밋에서 갈라 쌓은 이슈도 허용(시각이 어긋나도 부모 관계로 시작점을 앎)" 0 "rc=0 #361(커밋 2)" "rc=1" -- env PATH="$GP" bash -c '. scripts/gh-lib.sh; stack_allow 363 origin/prod origin/issue/363-k; echo "rc=$? $STACK_INFO $STACK_ERR"'
    # 시험 공통 파일은 나눠 쓰기 저장 폴더를 물려받지 않음(pr.sh 가 정해 export 한 값이 시험 묶음으로 넘어가면 서로 다른 가짜 레포가 저장을 함께 씀 · #1246)
    check "STACK_MEMO_DIR 를 준 채 시험 공통 파일을 불러도 물려받지 않음" 0 "[unset]" "[/" -- env STACK_MEMO_DIR=/nonexistent/memo bash -c 'HERE=scripts FULL=0; . scripts/tests/common.sh; echo "[${STACK_MEMO_DIR-unset}]"'

    # 예외: 실패는 나눠 쓰지 않는다 — 본문을 못 읽은 뒤 다시 하면 다시 읽어 통과 · git 이 실패한 뒤 다시 하면 다시 읽어 통과
    local md2="$W/sc/memo2" bk; mkdir -p "$md2"; bk="$(cat "$BD/303")"; rm -f "$BD/303"
    check "본문을 못 읽으면 확인 못 함(실패 · 종료 1)" 0 "rc=1" "rc=0" -- env PATH="$GP" STACK_MEMO_DIR="$md2" bash -c '. scripts/gh-lib.sh; stack_allow 305 origin/prod origin/issue/305-c; echo "rc=$?"'
    printf '%s\n' "$bk" > "$BD/303"
    check "본문을 다시 읽을 수 있으면 앞의 실패를 쓰지 않고 통과" 0 "rc=0" "rc=1" -- env PATH="$GP" STACK_MEMO_DIR="$md2" bash -c '. scripts/gh-lib.sh; stack_allow 305 origin/prod origin/issue/305-c; echo "rc=$?"'
    local md3="$W/sc/memo3"; mkdir -p "$md3"
    check "git 이 실패하면 확인 못 함(종료 1)" 0 "rc=1" "rc=0" -- env PATH="$GP" STACK_MEMO_DIR="$md3" FAKE_GIT_FAIL="--format=%H|%P|%s" bash -c '. scripts/gh-lib.sh; stack_allow 305 origin/prod origin/issue/305-c; echo "rc=$?"'
    check "git 이 다시 되면 앞의 실패를 쓰지 않고 통과" 0 "rc=0" "rc=1" -- env PATH="$GP" STACK_MEMO_DIR="$md3" bash -c '. scripts/gh-lib.sh; stack_allow 305 origin/prod origin/issue/305-c; echo "rc=$?"'

    # 예외: qa 가 섞인 브랜치는 저장 결과를 쓰는 판에서도 지금처럼 실패 — 두 번 불러도 같음
    local md4="$W/sc/memo4"; mkdir -p "$md4"
    printf '선행: #301\n' > "$BD/351"
    git checkout -q qa && echo "// qa" > docs/qa-only.md && git add -A && git commit -q -m "qa 쪽 커밋" && git push -q origin qa 2>/dev/null \
      && git checkout -q -b issue/351-m prod && echo "// 321" > docs/c351.md && git add -A && git commit -q -m "#351 m" \
      && git merge -q --no-ff origin/issue/301-c -m "#351 선행 #301 받음" && git merge -q --no-ff origin/qa -m "qa 머지" && git push -q origin issue/351-m 2>/dev/null || exit 1
    printf '선행: #351\n' > "$BD/352"
    git checkout -q -b issue/352-n prod && echo "// 322" > docs/c352.md && git add -A && git commit -q -m "#352 n" \
      && git merge -q --no-ff origin/issue/351-m -m "#352 선행 #351 받음" && git push -q origin issue/352-n 2>/dev/null || exit 1
    git checkout -q prod
    for j in 1 2; do
      check "qa 가 섞인 선행 위에 쌓으면 저장 결과가 있어도 실패($j 번째)" 0 "rc=1" "rc=0" -- env PATH="$GP" STACK_MEMO_DIR="$md4" bash -c '. scripts/gh-lib.sh; stack_allow 352 origin/prod origin/issue/352-n; echo "rc=$?"'
    done
    echo "$PASS $FAIL" > "$W/sc/pass"
  ) || { bad "쌓인 수 시험"; return; }
  read -r PASS FAIL < "$W/sc/pass"
}

bundle_stack() { t_stackcount; before=$FAIL; t_stackgit; before=$FAIL; t_stack; before=$FAIL; t_stackconf; before=$FAIL; t_stackmulti; before=$FAIL; t_stackbundle; before=$FAIL; t_stackcard; before=$FAIL; t_stackwait; before=$FAIL; t_stackapprove; before=$FAIL; t_stackgate; before=$FAIL; t_stackpipe; }
