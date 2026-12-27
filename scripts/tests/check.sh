# 시험 묶음 check — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh check 로
# shellcheck shell=bash
# 묶음순서: 20
# 설명: qa 검사 실행 — 건너뜀 · 바뀐 쪽만 실행 · 컴파일 실패 · 타입 오류 · 검사 폴더 깨짐(종료 코드 1) · 폴더 재사용
# 설명: 혼입 검사 ⑥ 서명 줄 — 공동 작성자 트레일러 · 생성 도구 표시 줄 · 🤖 줄이면 실패 · 기준에 있던 커밋 · 본문 중간 언급은 통과 · 임시 브랜치 머지 커밋도 봄
# 설명: 보안 검사 비밀값 — GitHub 토큰 · yml · properties 의 따옴표 없는 값 · 기본값 자리 · 자리표시 · 키 이름만은 통과 (#505)
# 설명: 보안 검사 남은 빈틈 — 넣었다 지운 값(토큰 · 키 실패 · password 류 확인 · 머지 충돌에서 넣은 값) · 걸린 값만 자리표시 제외 · 검사 파일도 비밀값 검사 · 공백 든 password · 옛 git 이면 커밋별 검사만 건너뜀 (#531)
# 설명: 보안 검사 키 파일 이력 — 넣었다 지운 .env · pem 실패 · .example · 키 파일 없는 브랜치 · 머지로 들어온 기준 쪽 파일은 통과 · 충돌 해결 중 넣었다 지운 키 파일 실패 · 옛 git 에서도 검사 (#619)
# 설명: 작업 폴더 commit-msg 훅(서명 줄 거부 · 없는 커밋은 통과 · 원래 레포 폴더는 그대로) · start.sh 요약 끝 닫는 키워드 거부 (#343)
# ============================================================ check
t_check() {
  echo "[check] qa 검사 실행 (가짜 컴파일 · 타입 검사)"
  mkrepo ck || { bad "시험 레포 준비 실패"; return; }
  local R="$W/ck/work" CKD="$W/ck/.checkdir"
  branch "$R" docs prod docs/a.md "#1 문서" && branch "$R" be prod backend/src/main/java/A.java "#2 BE" \
    && branch "$R" fe prod frontend/src/main.ts "#3 FE" && branch "$R" both be frontend/src/main.ts "#4 둘 다" || { bad "시험 브랜치 준비 실패"; return; }
  export CHECK_DIR="$CKD" CHECK_BE_CMD='echo BE-RAN > "'"$W"'/be.ran"' CHECK_FE_CMD='echo FE-RAN > "'"$W"'/fe.ran"'
  cd "$R" || return
  rm -f "$W"/*.ran
  rm -f "$W"/*.ran
  check "BE 만 → BE 만 실행" 0 "바뀐 쪽(be)" "" -- bash scripts/check-build.sh origin/be origin/qa
  rm -f "$W"/*.ran
  rm -f "$W"/*.ran
  check "둘 다 → 둘 다 실행" 0 "바뀐 쪽(be fe)" "" -- bash scripts/check-build.sh origin/both origin/qa
  [ -e "$W/be.ran" ] && [ -e "$W/fe.ran" ] && ok "둘 다 → BE · FE 모두 실행" || bad "둘 다 → 한쪽이 실행되지 않음"
  CHECK_BE_CMD='echo "A.java:1: error: 컴파일 오류"; exit 1' check "BE 컴파일 실패 → 종료 코드 1" 1 "BE compileJava: 실패" "" -- bash scripts/check-build.sh origin/be origin/qa
  CHECK_FE_CMD='echo "src/main.ts(1,1): error TS2322"; exit 1' check "FE 타입 오류 → 종료 코드 1" 1 "FE tsc: 실패" "" -- bash scripts/check-build.sh origin/fe origin/qa
  mv "$CKD/.git" "$CKD/.git.bak"
  check "검사 폴더 깨짐 → 멈춤(종료 코드 1)" 1 "검사 폴더가 깨졌습니다" "" -- bash scripts/check-build.sh origin/be origin/qa
  mv "$CKD/.git.bak" "$CKD/.git"
  check "없는 ref → 오류" 2 "" "" -- bash scripts/check-build.sh origin/없음 origin/qa
  unset CHECK_DIR CHECK_BE_CMD CHECK_FE_CMD
  cd "$HERE" || true
}

# ============================================================ check — 혼입 검사 ⑥ 서명 줄
t_mix() {
  echo "[check] 혼입 검사 ⑥ 서명 줄 (실제 git)"
  mkrepo mx || { bad "시험 레포 준비 실패"; return; }
  local R="$W/mx/work"
  cd "$R" || return
  export NO_FETCH=1
  # mk <브랜치> <기준> <커밋 메시지 파일 내용> — 파일 한 줄 추가 → 커밋 → push
  mk() { git checkout -q -b "$1" "$2" && echo "// $1" >> docs/a.md && git add -A && printf '%b' "$3" | git commit -q -F - && git push -q origin "$1" 2>/dev/null; }
  mk issue/5-clean prod '#5 정상 커밋\n\n본문 설명' || { bad "시험 브랜치 준비 실패"; cd "$HERE"; return; }
  check "서명 줄 없음 → 통과" 0 "⑥ 서명 줄 0건" "" -- bash scripts/check-mix.sh issue/5-clean 5
  mk issue/6-co prod '#6 수정\n\nCo-Authored-By: 도구 <noreply@example.com>'
  check "공동 작성자 트레일러 → 실패(종료 코드 1)" 1 "⑥ 서명 줄" "혼입 검사: 통과" -- bash scripts/check-mix.sh issue/6-co 6
  mk issue/7-gen prod '#7 수정\n\nGenerated with [도구](https://example.com)'
  check "생성 도구 표시 줄 → 실패" 1 "서명 1건" "" -- bash scripts/check-mix.sh issue/7-gen 7
  mk issue/8-bot prod '#8 수정\n\n🤖 도구로 만듦'
  check "🤖 줄 → 실패" 1 "서명 1건" "" -- bash scripts/check-mix.sh issue/8-bot 8
  mk issue/9-mid prod '#9 서명 줄 검사 설명 — 본문 중간의 co-authored-by: 언급은 줄 머리가 아님'
  check "줄 머리가 아닌 언급 → 통과" 0 "서명 0건" "" -- bash scripts/check-mix.sh issue/9-mid 9
  # 기준(prod)에 이미 있는 서명 커밋은 보지 않는다
  git checkout -q prod && echo "// old" >> docs/a.md && git add -A && printf '옛 커밋\n\nCo-authored-by: x <x@x>\n' | git commit -q -F - && git push -q origin prod 2>/dev/null
  mk issue/10-after prod '#10 정상'
  check "기준에 이미 있는 서명 커밋 → 보지 않음(통과)" 0 "서명 0건" "" -- bash scripts/check-mix.sh issue/10-after 10
  # 임시 브랜치 — 머지 커밋 메시지에 서명 줄
  git checkout -q qa && echo "// qa" > docs/q.md && git add -A && git commit -qm "qa 쪽" && git push -q origin qa 2>/dev/null
  git checkout -q -b conflict/10-qa origin/issue/10-after && git merge -q --no-ff origin/qa -m "#10 qa 머지

Co-authored-by: x <x@x>" && git push -q origin conflict/10-qa 2>/dev/null
  check "임시 브랜치 머지 커밋의 서명 줄 → 실패" 1 "서명 1건" "" -- bash scripts/check-mix.sh issue/10-after 10 --temp conflict/10-qa --target qa
  unset NO_FETCH
  # 커밋 전 막기 (#343) — 작업 폴더 전용 commit-msg 훅 · start.sh 요약 끝 닫는 키워드 거부
  git checkout -q prod; git worktree add -q --no-track -b issue/11-hook "$W/mx/wt11" prod && ( . "$R/scripts/gh-lib.sh" && gh_install_commit_hook "$W/mx/wt11" ) \
    || { bad "훅 시험 준비 실패"; cd "$HERE"; return; }
  echo x >> "$W/mx/wt11/docs/a.md"; git -C "$W/mx/wt11" add -A
  check "훅 — 공동 작성자 줄이 든 커밋은 거부(사유 출력)" 1 "서명 줄" "" -- git -C "$W/mx/wt11" commit -q -m "$(printf '#11 수정\n\nCo-Authored-By: x <x@x>')"
  check "훅 — 서명 줄 없는 커밋은 그대로" 0 "" "서명 줄" -- git -C "$W/mx/wt11" commit -q -m "#11 정상 커밋"
  echo y >> "$R/docs/a.md"; git -C "$R" add -A
  check "훅 — 원래 레포 폴더는 건드리지 않음(서명 줄도 통과)" 0 "" "서명 줄" -- git -C "$R" commit -q -m "$(printf '#0 시험\n\nCo-Authored-By: x <x@x>')"
  git -C "$R" reset -q --hard HEAD~1
  check "start.sh — 요약이 …-fix 로 끝나면 거부" 1 "닫는 키워드(fix)" "" -- bash scripts/start.sh 12 test-judge-fix
  cd "$HERE" || true
}

# ============================================================ check — SIGPIPE (#469): 뒤 명령이 먼저 닫아도 판정이 같음
t_pipe() {
  echo "[check] 큰 출력에도 같은 판정 — SIGPIPE (#469)"
  mkrepo sp || { bad "시험 레포 준비 실패"; return; }
  local R="$W/sp/work" SHIM="$W/sp/shim" i long
  cd "$R" || return
  export NO_FETCH=1
  # ⑥ 서명 줄이 앞에 있고 뒤가 64KB 를 넘는 커밋 메시지 — 반드시 걸려야 함
  git checkout -q -b issue/13-big prod && echo "// big" >> docs/a.md && git add -A \
    && { printf '#13 수정\n\nCo-Authored-By: x <x@x>\n\n'; seq 1 40000; } | git commit -q -F - && git push -q origin issue/13-big 2>/dev/null \
    || { bad "시험 브랜치 준비 실패"; cd "$HERE" || true; return; }
  check "큰 커밋 메시지의 서명 줄 → 놓치지 않고 실패" 1 "서명 1건" "" -- bash scripts/check-mix.sh issue/13-big 13
  # ③ 시작점 — rev-list 출력이 큰 선형 이력(가짜 git 이 뒤에 줄을 더 붙임) → 141 없이 통과
  branch "$R" issue/14-line prod docs/a.md "#14 정상" || { bad "시험 브랜치 준비 실패"; cd "$HERE" || true; return; }
  mkdir -p "$SHIM"
  printf '#!/usr/bin/env bash\n"%s" "$@" || exit $?\ncase "$*" in "rev-list --reverse "*) seq 1 200000 || exit 141 ;; esac\n' "$(command -v git)" > "$SHIM/git"; chmod +x "$SHIM/git"
  PATH="$SHIM:$PATH" check "큰 rev-list 출력의 선형 이력 → 통과" 0 "③ 시작점 OK" "" -- bash scripts/check-mix.sh issue/14-line 14
  # prod 머지의 스크립트 시험 검사 조건 — scripts/ 변경 뒤로 목록이 64KB 를 넘어도 「바뀜」
  long="$(printf 'x%.0s' {1..100})"
  git checkout -q -b issue/15-many prod && echo "# 바뀜" >> scripts/check-build.sh && mkdir -p zzz \
    && for ((i=0;i<900;i++)); do : > "zzz/$long$i"; done && git add -A && git commit -qm "#15 많은 파일" \
    || { bad "시험 브랜치 준비 실패"; cd "$HERE" || true; return; }
  check "scripts/ 변경 + 큰 파일 목록 → 반드시 「스크립트 바뀜」" 0 "" "" -- bash -c 'set -o pipefail; . scripts/gh-lib.sh && tool_scripts_changed_ref HEAD prod'
  unset NO_FETCH
  cd "$HERE" || true
}

# ============================================================ check — 보안 검사 SEC-010 비밀값 (#505)
# 가짜 값은 실행 중에 조립한다 — 이 파일에 토큰 · 비밀값 모양을 남기지 않는다
t_secret() {
  echo "[check] 보안 검사 — 비밀값 형식 (#505)"
  mkrepo sc || { bad "시험 레포 준비 실패"; return; }
  local R="$W/sc/work" body pw n=0
  cd "$R" || return
  export NO_FETCH=1
  body="$(printf 'A1b2%.0s' {1..9})"; pw="Zq9$(printf 'k%.0s' {1..5})"
  # sec <사례 이름> <파일> <줄> <1 걸림 | 0 통과>
  sec() {
    n=$((n + 1))
    git checkout -q -b "issue/$n-sec" prod && mkdir -p "$(dirname "$2")" && printf '%s\n' "$3" >> "$2" && git add -A && git commit -qm "#$n 시험" \
      || { bad "$1 — 시험 브랜치 준비 실패"; return; }
    if [ "$4" = 1 ]; then check "$1 → 실패" 1 "[실패] SEC-010" "$pw" -- bash scripts/check-security.sh HEAD --base prod
    else check "$1 → 통과" 0 "걸린 항목 없음" "" -- bash scripts/check-security.sh HEAD --base prod; fi
    git checkout -q prod
  }
  sec "GitHub 토큰 ghp_"                    docs/a.md "값 ghp_$body" 1
  sec "GitHub 토큰 github_pat_"             backend/src/main/java/A.java "// github_pat_$body" 1
  sec "sample 낱말이 있는 줄의 토큰"        docs/a.md "sample: ghs_$body" 1
  sec "yml 따옴표 없는 password"            app.yml "    password: $pw" 1
  sec "yml 목록 · 뒤 주석 · token"          app.yaml "  - api-token: $pw  # 운영" 1
  sec "properties 따옴표 없는 db.password"  app.properties "db.password=$pw" 1
  sec "yml 기본값 자리의 비밀번호"          app.yml "password: \${DB_PASSWORD:$pw}" 1
  sec "properties 기본값 자리의 비밀번호"   app.properties "api.key=\${API_KEY:$pw}" 1
  sec "자리표시 · 빈 값 · 참조 · 키 이름만" app.yml "$(printf '%s\n' 'password:' 'password: ""' 'password: ${DB_PASSWORD}' 'password: ${DB_PASSWORD:}' \
    'password: ${DB_PASSWORD:changeme}' 'secret: <your-secret>' 'token: your-token-here' 'password: xxxxxxxx' 'secret: ENC(abcdefgh)' \
    'token-expiry: 3600000' 'password: $DB_PASSWORD' '# BOARD_DB_PASSWORD 를 환경변수로 준다')" 0
  sec "문서의 키 이름 · 자리표시 토큰"      docs/a.md "$(printf '%s\n' 'BOARD_DB_PASSWORD=<값>' 'password: 운영 값은 서버에서 설정' "ghp_$(printf 'x%.0s' {1..36})")" 0
  # #531 — 걸린 값만 자리표시 제외 · 검사 파일 · 공백 든 password
  sec "같은 줄 example 주석이 있는 따옴표 값"  backend/src/main/java/A.java "String password = \"$pw\"; // example" 1
  sec "sample 줄의 private key 머리"        docs/a.md "sample -----BEGIN RSA PRIVATE"" KEY-----" 1
  sec "값 자체가 자리표시(따옴표 · 기본값 · AWS 예시 키)" docs/a.md "$(printf '%s\n' 'password="sample-value"' 'password: ${SAMPLE_PW:changeme}' "AKIA""IOSFODNN7EXAMPLE")" 0
  sec "검사 스크립트 파일의 토큰"           scripts/check-security.sh "# ghp_$body" 1
  sec "보안 지침 파일의 password"           docs/secure-coding.md "password=\"$pw\"" 1
  sec "yml 공백 든 password"                app.yml "password: $pw $pw" 1
  sec "properties 공백 든 db.pwd"           app.properties "db.pwd=$pw $pw" 1
  sec "공백 든 secret · token · 안내 문구는 통과" app.yml "$(printf '%s\n' 'secret: see the vault page' 'token: issued by server' 'password: your password here')" 0
  # 넣었다 지운 값 — hist <사례 이름> <줄> <종료 코드> <나와야 할 출력>
  hist() {
    n=$((n + 1))
    git checkout -q -b "issue/$n-sec" prod && printf '%s\n' "$2" >> app.yml && git add -A && git commit -qm "#$n 넣음" \
      && git rm -q app.yml && git commit -qm "#$n 지움" || { bad "$1 — 시험 브랜치 준비 실패"; return; }
    check "$1" "$3" "$4" "$pw" -- bash scripts/check-security.sh HEAD --base prod
    git checkout -q prod
  }
  hist "넣었다 지운 토큰 → 실패"                "x: ghp_$body" 1 "[실패] SEC-010 커밋 이력"
  hist "넣었다 지운 password → 확인(통과)"      "password: $pw" 0 "[확인] SEC-010 커밋 이력"
  hist "넣었다 지운 자리표시 → 통과"            "password: changeme" 0 "걸린 항목 없음"
  # 머지 충돌을 풀며 넣었다가 지운 값
  n=$((n + 1))
  git checkout -q -b "issue/$n-sec" prod && echo mine > m.txt && git add -A && git commit -qm "#$n 내 것" \
    && git checkout -q -b "other-$n" prod && echo theirs > m.txt && git add -A && git commit -qm "#$n 기준" && git checkout -q "issue/$n-sec" \
    && { git merge -q "other-$n" >/dev/null 2>&1; echo "ghp_$body" > m.txt; git add -A && git commit -qm "#$n 머지"; } \
    && echo done > m.txt && git commit -qam "#$n 지움" || bad "머지 시험 준비 실패"
  check "머지에서 넣었다 지운 토큰 → 실패" 1 "[실패] SEC-010 커밋 이력" "$body" -- bash scripts/check-security.sh HEAD --base "other-$n"
  # 넣었다 지운 키 파일 (#619) — kf <사례 이름> <파일> <종료 코드> <나와야 할 출력>
  kf() {
    n=$((n + 1))
    git checkout -q -b "issue/$n-sec" prod && mkdir -p "$(dirname "$2")" && printf 'x\n' > "$2" && git add -A && git commit -qm "#$n 넣음" \
      && git rm -q "$2" && git commit -qm "#$n 지움" || { bad "$1 — 시험 브랜치 준비 실패"; return; }
    check "$1" "$3" "$4" "" -- bash scripts/check-security.sh HEAD --base prod
    git checkout -q prod
  }
  kf "넣었다 지운 .env → 실패"            .env 1 "[실패] SEC-010 커밋 이력에만 남은 키"
  kf "넣었다 지운 pem → 실패"             keys/a.pem 1 "[실패] SEC-010 커밋 이력에만 남은 키"
  kf "넣었다 지운 .env.example → 통과"    .env.example 0 "걸린 항목 없음"
  n=$((n + 1))
  git checkout -q -b "issue/$n-sec" prod && echo ok > ok.txt && git add -A && git commit -qm "#$n 키 파일 없음" || bad "준비 실패"
  check "키 파일 없이 바뀐 브랜치 → 통과" 0 "걸린 항목 없음" "" -- bash scripts/check-security.sh HEAD --base prod
  # 머지로 들어온 기준 쪽 .env 는 통과 · 충돌 해결 중 넣었다 지운 키 파일은 실패
  n=$((n + 1))
  git checkout -q -b "issue/$n-sec" prod && echo mine > m.txt && git add -A && git commit -qm "#$n 내 것" \
    && git checkout -q -b "other-$n" prod && echo theirs > m.txt && echo k > .env && git add -A && git commit -qm "#$n 기준" && git checkout -q "issue/$n-sec" \
    && { git merge -q "other-$n" >/dev/null 2>&1; echo both > m.txt; git add -A && git commit -qm "#$n 머지"; } || bad "머지 시험 준비 실패"
  check "머지로 들어온 기준 쪽 .env → 통과" 0 "걸린 항목 없음" "" -- bash scripts/check-security.sh HEAD --base "other-$n"
  n=$((n + 1))
  git checkout -q -b "issue/$n-sec" prod && echo mine > m.txt && git add -A && git commit -qm "#$n 내 것" \
    && git checkout -q -b "other-$n" prod && echo theirs > m.txt && git add -A && git commit -qm "#$n 기준" && git checkout -q "issue/$n-sec" \
    && { git merge -q "other-$n" >/dev/null 2>&1; echo both > m.txt; echo k > .env; git add -A && git commit -qm "#$n 머지"; } \
    && git rm -q .env && git commit -qm "#$n 지움" || bad "머지 시험 준비 실패"
  check "충돌 해결 중 넣었다 지운 .env → 실패" 1 "[실패] SEC-010 커밋 이력에만 남은 키" "" -- bash scripts/check-security.sh HEAD --base "other-$n"
  # 옛 git — remerge 만 거부하는 가짜 git
  local SHIM="$W/sc/shim"; mkdir -p "$SHIM"
  printf '#!/usr/bin/env bash\ncase "$*" in *--diff-merges=remerge*) exit 128 ;; esac\nexec "%s" "$@"\n' "$(command -v git)" > "$SHIM/git"; chmod +x "$SHIM/git"
  PATH="$SHIM:$PATH" check "remerge 를 못 쓰는 git → 멈추지 않고 확인 1건" 0 "커밋별 검사 건너뜀" "" -- bash scripts/check-security.sh HEAD --base "other-$n"
  n=$((n + 1))
  git checkout -q -b "issue/$n-sec" prod && echo k > .env && git add -A && git commit -qm "#$n 넣음" && git rm -q .env && git commit -qm "#$n 지움" || bad "준비 실패"
  PATH="$SHIM:$PATH" check "remerge 를 못 쓰는 git → 키 파일 이력 검사는 계속(머지만 제외)" 1 "[실패] SEC-010 커밋 이력에만 남은 키" "" -- bash scripts/check-security.sh HEAD --base prod
  git checkout -q prod
  unset NO_FETCH
  cd "$HERE" || true
}

# ============================================================ check — 보안 「확인」 가운데 앞 이슈에서 본 것 나누기 (#1284)
t_prior() {
  echo "[check] 보안 검사 — 앞 이슈 위에 쌓은 이슈의 「확인」 나누기 (--prior · #1284)"
  mkrepo sp || { bad "시험 레포 준비 실패"; return; }
  local R="$W/sp/work" tip tip3
  cd "$R" || return
  export NO_FETCH=1
  # 앞 이슈(#1) — 「확인」 2건(파일 업로드 줄 · 라이브러리 파일) · 그 위에 쌓은 이슈(#2)는 걸릴 것 없는 줄만
  git checkout -q -b issue/1-a prod && printf 'class A { void up(MultipartFile f) {} }\n' > backend/src/main/java/A.java && echo "dep a" > build.gradle \
    && git add -A && git commit -qm "#1 a" && tip="$(git rev-parse HEAD)" \
    && git checkout -q -b issue/2-b && echo "class B {}" > backend/src/main/java/B.java && git add -A && git commit -qm "#2 b" \
    || { bad "시험 브랜치 준비 실패"; cd "$HERE" || true; return; }
  check "(정상) 앞 이슈에 있던 줄뿐이면 확인 0건 · 앞 이슈에서 본 것 2건" 0 "확인 0건 · 앞 이슈에서 본 것 2건" "[확인]" -- bash scripts/check-security.sh HEAD --base prod --prior "$tip"
  check "(경계) --prior 를 안 주면 지금처럼 모두 확인" 0 "확인 2건: SEC-003 · SEC-020)" "앞 이슈에서 본 것" -- bash scripts/check-security.sh HEAD --base prod
  check "(예외) 앞 이슈 끝 커밋을 읽지 못하면 나누지 않음 — 모두 이 이슈 것" 0 "확인 2건: SEC-003 · SEC-020)" "앞 이슈에서 본 것 " -- bash scripts/check-security.sh HEAD --base prod --prior 1111111111111111111111111111111111111111
  printf 'class C { void up(MultipartFile f) {} }\n' > backend/src/main/java/C.java && printf 'class A { void up(MultipartFile f) {} }\n' >> backend/src/main/java/A.java \
    && git add -A && git commit -qm "#2 같은 글 한 줄 더 · 새 파일" || bad "준비 실패"
  check "(예외) 이 이슈가 더한 줄(다른 파일 · 같은 파일의 같은 글 한 줄 더)은 이 이슈 것" 0 "확인 2건: SEC-003 · 앞 이슈에서 본 것 2건" "" -- bash scripts/check-security.sh HEAD --base prod --prior "$tip"
  echo "dep b" >> build.gradle && git add -A && git commit -qm "#2 라이브러리" || bad "준비 실패"
  check "(예외) 앞 이슈가 바꾼 라이브러리 파일을 이 이슈가 또 바꾸면 이 이슈 것" 0 "확인 3건: SEC-003 · SEC-020 · 앞 이슈에서 본 것 1건" "" -- bash scripts/check-security.sh HEAD --base prod --prior "$tip"
  # 「실패」는 나누지 않는다 — 앞 이슈에 있던 줄이어도 실패
  git checkout -q -b issue/3-c prod && printf 'class D { void f() { e.printStackTrace(); } }\n' > backend/src/main/java/D.java && git add -A && git commit -qm "#3 c" && tip3="$(git rev-parse HEAD)" \
    && git checkout -q -b issue/4-d && echo "class E {}" > backend/src/main/java/E.java && git add -A && git commit -qm "#4 d" || bad "준비 실패"
  check "(예외) 앞 이슈에 있던 줄이어도 「실패」는 그대로 실패" 1 "[실패] SEC-015" "앞 이슈에서 본 것" -- bash scripts/check-security.sh HEAD --base prod --prior "$tip3"
  # 세 단(#5 더함 → #6 지움 → #7 다시 넣음) — 앞 이슈(#6)가 지운 줄을 이 이슈가 되살리면 이 이슈 것 · build.gradle 을 옛 값(#5 의 값)으로 되돌려도 이 이슈 것
  local t5 t6 t8
  git checkout -q -b issue/5-e prod && printf 'class F { void up(MultipartFile f) {} }\n' > backend/src/main/java/F.java && echo "dep five" > build.gradle && git add -A && git commit -qm "#5 e" && t5="$(git rev-parse HEAD)" \
    && git checkout -q -b issue/6-f && echo "class F {}" > backend/src/main/java/F.java && echo "dep six" > build.gradle && git add -A && git commit -qm "#6 f" && t6="$(git rev-parse HEAD)" \
    && git checkout -q -b issue/7-g && printf 'class F { void up(MultipartFile f) {} }\n' > backend/src/main/java/F.java && echo "dep five" > build.gradle && git add -A && git commit -qm "#7 g" || bad "준비 실패"
  check "(예외 #1284) 세 단 — 앞 이슈가 지운 줄을 되살리고 라이브러리 파일을 옛 값으로 되돌리면 모두 이 이슈 것" 0 "확인 2건: SEC-003 · SEC-020)" "앞 이슈에서 본 것" -- bash scripts/check-security.sh HEAD --base prod --prior "$t5 $t6"
  # 앞 이슈(#8)가 나중에 새 커밋을 받음 — 이 이슈(#9)가 받은 데까지만 견준다(받지 않은 커밋의 같은 줄은 이 이슈 것)
  git checkout -q -b issue/8-h prod && echo "class H {}" > backend/src/main/java/H.java && git add -A && git commit -qm "#8 h" \
    && git checkout -q -b issue/9-i && printf 'class I { void up(MultipartFile f) {} }\n' > backend/src/main/java/I.java && git add -A && git commit -qm "#9 i" \
    && git checkout -q issue/8-h && printf 'class I { void up(MultipartFile f) {} }\n' > backend/src/main/java/I.java && git add -A && git commit -qm "#8 나중 커밋" && t8="$(git rev-parse HEAD)" && git checkout -q issue/9-i || bad "준비 실패"
  check "(예외 #1284) 앞 이슈가 나중에 받은 커밋(이 브랜치에 없음)의 같은 줄은 이 이슈 것" 0 "확인 1건: SEC-003)" "앞 이슈에서 본 것" -- bash scripts/check-security.sh HEAD --base prod --prior "$t8"
  # 맨 위가 둘(서로 품지 않는 앞 이슈 둘을 받음) — #1284 는 나누지 않았고, #1291 부터는 한 끝이 넣었고 다른 끝이 지우지 않은 줄을 앞 이슈 것으로 나눈다
  git checkout -q -b issue/10-j prod && printf 'class J { void up(MultipartFile f) {} }\n' > backend/src/main/java/J.java && git add -A && git commit -qm "#10 j" \
    && git checkout -q -b issue/11-k "$tip" && git merge -q --no-ff issue/10-j -m "#11 선행 #10 받음" && echo "class K {}" > backend/src/main/java/K.java && git add -A && git commit -qm "#11 k" || bad "준비 실패"
  check "(정상 #1291) 서로 품지 않는 앞 이슈 둘을 받았어도 두 앞 이슈의 줄 · 한쪽만 바꾼 라이브러리 파일은 앞 이슈에서 본 것" 0 "확인 0건 · 앞 이슈에서 본 것 3건" "[확인]" -- bash scripts/check-security.sh HEAD --base prod --prior "$tip $(git rev-parse issue/10-j)"
  # 갈라진 앞 이슈 둘이 서로 충돌(#1291) — 공통 앞 이슈 #19(Z 줄) 위의 #20 · #21 이 S.java · build.gradle 을 다르게 바꾸고 #21 은 Z 줄을 지움. #22 가 #20 위에서 #21 을 받으며 손으로 풂
  local tc tx ty
  git checkout -q -b issue/19-c prod && printf 'class Z { void up(MultipartFile f) {} }\n' > backend/src/main/java/Z.java && git add -A && git commit -qm "#19 c" && tc="$(git rev-parse HEAD)" \
    && git checkout -q -b issue/20-x && printf 'class X { void up(MultipartFile f) {} }\n' > backend/src/main/java/X.java && echo "class S { int a; }" > backend/src/main/java/S.java && echo "dep x" > build.gradle && echo '{"x":1}' > package.json && git add -A && git commit -qm "#20 x" && tx="$(git rev-parse HEAD)" \
    && git checkout -q -b issue/21-y "$tc" && printf 'class Y { void up(MultipartFile f) {} }\n' > backend/src/main/java/Y.java && echo "class S { int b; }" > backend/src/main/java/S.java && echo "dep y" > build.gradle && echo "class Z {}" > backend/src/main/java/Z.java && git add -A && git commit -qm "#21 y" && ty="$(git rev-parse HEAD)" \
    && git checkout -q -b issue/22-z "$tx" || bad "준비 실패"
  git merge -q --no-ff issue/21-y -m "#22 선행 #21 받음" >/dev/null 2>&1 && bad "준비 실패 — 두 앞 이슈가 충돌해야 하는데 깨끗이 합쳐짐"
  printf 'class S { void up(MultipartFile f) {} }\n' > backend/src/main/java/S.java && echo "dep x" > build.gradle && git add -A && git commit -qm "#22 선행 #21 받음" || bad "준비 실패"
  check "(정상 #1291) 앞 이슈 둘이 충돌해도 나뉨 — 두 앞 이슈의 줄 · 한쪽만 바꾼 package.json 은 앞 이슈 것 · 충돌을 풀며 새로 쓴 줄 · 둘 다 바꾼 build.gradle 은 이 이슈 것" 0 "확인 2건: SEC-003 · SEC-020 · 앞 이슈에서 본 것 3건" "" -- bash scripts/check-security.sh HEAD --base prod --prior "$tc $tx $ty"
  grep -qE '^      backend/src/main/java/S\.java:1' <<< "$(sed -n '/\[확인\] SEC-003/,/\[/p' <<< "$OUT")" && grep -qE '^      build\.gradle$' <<< "$(sed -n '/\[확인\] SEC-020/,$p' <<< "$OUT")" && ok "(예외 #1291) 이 이슈 것으로 남은 것은 손으로 푼 S.java 줄과 두 끝이 모두 바꾼 build.gradle" || bad "(#1291) 이 이슈 것으로 남은 항목이 다름" "$OUT"
  printf 'class Z { void up(MultipartFile f) {} }\n' > backend/src/main/java/Z.java && printf 'class X { void up(MultipartFile f) {} }\n' >> backend/src/main/java/X.java && git add -A && git commit -qm "#22 지운 줄 되살림 · 같은 글 한 줄 더" || bad "준비 실패"
  check "(예외 #1291) 앞 이슈 하나(#21)가 지운 줄을 되살린 것 · 같은 글을 하나 더 넣은 것은 이 이슈 것" 0 "확인 4건: SEC-003 · SEC-020 · 앞 이슈에서 본 것 3건" "" -- bash scripts/check-security.sh HEAD --base prod --prior "$tc $tx $ty"
  # 공통 조상이 둘(#1291 · 실제 #1244 모양) — 앞 이슈 #32 · #33 이 같은 두 이슈(#30 · #31)를 서로 다른 순서로 따로 받음. #31 에만 있던 R 줄을 #33 이 지움. #34 가 #32 위에서 #33 을 받음
  local p1 p2 x2 y2
  git checkout -q -b issue/30-p prod && printf 'class P { void up(MultipartFile f) {} }\n' > backend/src/main/java/P.java && git add -A && git commit -qm "#30 p" && p1="$(git rev-parse HEAD)" \
    && git checkout -q -b issue/31-q prod && printf 'class Q { void up(MultipartFile f) {} }\n' > backend/src/main/java/Q.java && printf 'class R { void up(MultipartFile f) {} }\n' > backend/src/main/java/R.java && git add -A && git commit -qm "#31 q" && p2="$(git rev-parse HEAD)" \
    && git checkout -q -b issue/32-x "$p1" && git merge -q --no-ff "$p2" -m "#32 선행 #31 받음" && printf 'class X2 { void up(MultipartFile f) {} }\n' > backend/src/main/java/X2.java && git add -A && git commit -qm "#32 x" && x2="$(git rev-parse HEAD)" \
    && git checkout -q -b issue/33-y "$p2" && git merge -q --no-ff "$p1" -m "#33 선행 #30 받음" && echo "class R {}" > backend/src/main/java/R.java && git add -A && git commit -qm "#33 y" && y2="$(git rev-parse HEAD)" \
    && git checkout -q -b issue/34-w "$x2" && git merge -q --no-ff "$y2" -m "#34 선행 #33 받음" && echo "class W {}" > backend/src/main/java/W.java && git add -A && git commit -qm "#34 w" || bad "준비 실패"
  [ "$(git merge-base --all "$x2" "$y2" | grep -c .)" = 2 ] || bad "준비 실패 — 공통 조상이 둘이어야 함" "$(git merge-base --all "$x2" "$y2")"
  check "(정상 #1291) 두 앞 이슈의 공통 조상이 둘이어도 앞 이슈가 넣은 줄은 앞 이슈에서 본 것" 0 "확인 0건 · 앞 이슈에서 본 것 3건" "[확인]" -- bash scripts/check-security.sh HEAD --base prod --prior "$p1 $p2 $x2 $y2"
  printf 'class R { void up(MultipartFile f) {} }\n' > backend/src/main/java/R.java && git add -A && git commit -qm "#34 지운 줄 되살림" || bad "준비 실패"
  check "(예외 #1291) 공통 조상 가운데 하나(#31)에만 있던 줄을 한 끝(#33)이 지웠고 이 이슈가 되살리면 이 이슈 것" 0 "확인 1건: SEC-003 · 앞 이슈에서 본 것 3건" "" -- bash scripts/check-security.sh HEAD --base prod --prior "$p1 $p2 $x2 $y2"
  check "(예외 #1291) 앞 이슈 끝이 이 브랜치의 끝을 품고 있으면(같은 커밋) 나누지 않음 — 모두 이 이슈 것" 0 "확인 4건: SEC-003)" "앞 이슈에서 본 것 " -- bash scripts/check-security.sh HEAD --base prod --prior "$p1 $p2 $(git rev-parse HEAD)"
  # 커밋 이력에만 남은 「확인」(#1291) — 넣었다 지운 시험 코드의 비밀값 형태: 넣은 커밋이 앞 이슈 끝의 조상이면 앞 이슈 것 · 이 이슈의 커밋이면 이 이슈 것
  local t12
  git checkout -q -b issue/12-l prod && mkdir -p backend/src/test/java && printf 'class T { String password = "abcdef123"; }\n' > backend/src/test/java/T.java && git add -A && git commit -qm "#12 시험에 가짜 값" \
    && echo "class T {}" > backend/src/test/java/T.java && git add -A && git commit -qm "#12 가짜 값 지움" && t12="$(git rev-parse HEAD)" \
    && git checkout -q -b issue/13-m && echo "class M {}" > backend/src/main/java/M.java && git add -A && git commit -qm "#13 m" || bad "준비 실패"
  check "(정상 #1291) 커밋 이력에만 남은 「확인」을 넣은 커밋이 앞 이슈의 것이면 앞 이슈에서 본 것" 0 "확인 0건 · 앞 이슈에서 본 것 1건" "[확인]" -- bash scripts/check-security.sh HEAD --base prod --prior "$t12"
  check "(경계 #1291) --prior 를 안 주면 이력의 것도 지금처럼 확인" 0 "확인 1건: SEC-010)" "앞 이슈에서 본 것" -- bash scripts/check-security.sh HEAD --base prod
  printf 'class U { String password = "zyxwvu987"; }\n' > backend/src/test/java/U.java && git add -A && git commit -qm "#13 시험에 가짜 값" \
    && echo "class U {}" > backend/src/test/java/U.java && git add -A && git commit -qm "#13 가짜 값 지움" || bad "준비 실패"
  check "(예외 #1291) 이 이슈의 커밋이 넣었다 지운 것은 이 이슈 것(앞 이슈 것과 따로)" 0 "확인 1건: SEC-010 · 앞 이슈에서 본 것 1건" "" -- bash scripts/check-security.sh HEAD --base prod --prior "$t12"
  check "(예외 #1291) 앞 이슈 끝을 읽지 못하면 이력의 것도 나누지 않음 — 모두 이 이슈 것" 0 "확인 2건: SEC-010)" "앞 이슈에서 본 것 " -- bash scripts/check-security.sh HEAD --base prod --prior 1111111111111111111111111111111111111111
  git checkout -q prod
  unset NO_FETCH
  cd "$HERE" || true
}

bundle_check() { t_check; t_mix; t_pipe; t_secret; t_prior; }
