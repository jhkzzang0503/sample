# 시험 묶음 release — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh release 로
# shellcheck shell=bash
# 묶음순서: 30
# 설명: release.sh — 빌드 실패면 태그 없음 + 오류 파일을 바꾼 이슈 번호 · 성공이면 빌드 → 태그 → Release
# ============================================================ release
mkgh() {   # 가짜 gh — 로그인 · 권한 · Release 모두 성공으로 답한다
  mkdir -p "$W/stub"
  cat > "$W/stub/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "issue view") echo "제목-$3" ;;
  "pr list") cat "$STUB_PRS" ;;
  "release view") n="$(printf '%s ' "$@" | grep -oE 'board-demo-[a-z.-]+\.(jar|tar\.gz)' | head -1)"; wc -c < "$STUB_OUT/$n" | tr -d ' ' ;;
  *) exit 0 ;;
esac
EOF
  chmod +x "$W/stub/gh"
}
t_release() {
  echo "[release] 빌드 → 태그 → Release (가짜 gh)"
  mkgh; mkrepo rl || { bad "시험 레포 준비 실패"; return; }
  local R="$W/rl/work" PATHBAK="$PATH"
  export PATH="$(cd "$W/stub" && pwd):$PATH" STUB_OUT="$W/rl/work/build/qas"
  cd "$R" || return
  # qa: #7 정상 → 빌드 실패 커밋(#8 이 A.java 를 깨뜨림)
  git checkout -q qa; echo '// ok' >> frontend/src/main.ts; git commit -qam "#7 좋은 변경"
  printf '#!/bin/sh\necho "backend/src/main/java/A.java:1: error: broken"\nexit 1\n' > backend/gradlew
  echo 'broken' >> backend/src/main/java/A.java; git commit -qam "#8 깨뜨림"; git push -q origin qa
  local before; before="$(git ls-remote --tags origin | wc -l | tr -d ' ')"
  check "빌드 실패 → 종료 코드 1 · 태그 안 만듦 · 이슈 번호 표시" 1 "A.java ← #8" "태그 생성" -- bash scripts/release.sh QAS 20261204
  [ "$(git ls-remote --tags origin | wc -l | tr -d ' ')" = "$before" ] && ok "원격 태그 수 그대로" || bad "빌드 실패인데 태그가 생김"
  [ -z "$(git tag -l 'QAS-20261204-*')" ] && ok "로컬 태그도 없음" || bad "로컬 태그가 생김"
  # 고침 → 성공
  printf '#!/bin/sh\nmkdir -p build/libs; echo jar > build/libs/b.jar; exit 0\n' > backend/gradlew
  git commit -qam "#9 고침"; git push -q origin qa
  check "빌드 성공 → 태그 → Release" 0 "완료: QAS-20261204-01" "" -- bash scripts/release.sh QAS 20261204
  grep -q 'refs/tags/QAS-20261204-01$' <<< "$(git ls-remote --tags origin)" && ok "태그 QAS-20261204-01 이 원격에 있음" || bad "태그가 없음"
  grep -q "commit=$(git rev-parse origin/qa)" build/qas/build-info.txt && ok "빌드한 커밋 = 태그 커밋(qa 최신)" || bad "빌드 커밋이 다름"
  grep -q 'ref=QAS-20261204-01' build/qas/build-info.txt && ok "build-info 의 ref = 태그 이름" || bad "build-info ref 가 태그와 다름"
  # 둘째 QAS — 직전 검수 뒤 새 커밋이 있는 이슈만 「이번 신규」 (#476)
  echo '// more' >> frontend/src/main.ts; git commit -qam "#11 새 변경"; git push -q origin qa; local s11 s7; s11="$(git rev-parse HEAD)"; s7="$(git log --format=%H --grep='^#7 ' -1)"
  check "QAS 포함 — 이번 신규 · qa 에만 있음(이전부터) 두 갈래" 0 "qa 에만 있음(이전부터): #7 #8 #9" "" -- bash scripts/release.sh QAS 20261205 --dry-run
  check "QAS 포함 — 직전 검수 뒤 이슈만 신규" 0 "이번 신규: #11 " "이번 신규: #7" -- bash scripts/release.sh QAS 20261205 --dry-run
  # next-tag --commit: 빌드 뒤 qa 가 움직이면 태그하지 않음
  local old; old="$(git rev-parse origin/qa)"; git commit -q --allow-empty -m "#10 더"; git push -q origin qa
  check "빌드 뒤 qa 가 움직이면 태그하지 않음(--tip)" 1 "움직였습니다" "" -- bash scripts/next-tag.sh QAS 20261205 --create --commit "$old" --tip -m x
  check "next-tag --commit 은 qa 에 들어 있는 지난 커밋에도 태그할 수 있음(--tip 없이)" 0 "태그 생성: QAS-20261205-01" "" -- bash scripts/next-tag.sh QAS 20261205 --create --commit "$old" -m x
  git tag -d QAS-20261205-01 >/dev/null
  # 시점 방식 (#829) — QAS <번호> = 그 이슈가 qa 에 마지막으로 머지된 시점
  export STUB_PRS="$W/rl/prs.tsv"
  printf '3\tissue/11-n\t%s\tMERGED\t%s\n1\tissue/7-g\t%s\tMERGED\t%s\n' "$s11" "$s11" "$s7" "$s7" > "$STUB_PRS"
  check "QAS 11 — 그 시점까지 자동 포함 · 뒤(#10)는 다음 릴리스로 남음" 0 "다음 릴리스로 남음: #10 " "" -- bash scripts/release.sh QAS 11 20261205 --dry-run
  check "QAS 11 — 기준 커밋 = #11 머지 커밋 · 자동 포함" 0 "기준 origin/qa @ ${s11:0:8}" "" -- bash scripts/release.sh QAS 11 20261205 --dry-run
  check "QAS 7 — 기준이 직전 검수보다 앞이면 멈춤" 1 "앞이거나 같습니다" "" -- bash scripts/release.sh QAS 7 20261205 --dry-run
  check "QAS 99 — qa 에 머지된 적 없으면 멈춤" 1 "머지된 적이 없습니다" "" -- bash scripts/release.sh QAS 99 20261205 --dry-run
  printf '3\tconflict/11-qa\t%s\tOPEN\t\n' "$s11" > "$STUB_PRS"
  check "QAS — 열린 conflict/n-qa PR 이 있으면 멈춤" 1 "머지 전" "" -- bash scripts/release.sh QAS 11 20261205 --dry-run
  printf '3\tissue/11-n\t%s\tMERGED\t%s\n' "$s11" "$s11" > "$STUB_PRS"
  check "QAS 11 실제 — 태그는 기준 커밋(#11 머지)에 달리고 #10 은 빠짐" 0 "완료: QAS-20261205-01" "" -- bash scripts/release.sh QAS 11 20261205
  [ "$(git rev-parse 'QAS-20261205-01^{commit}')" = "$s11" ] && ok "태그 = 기준 커밋(qa 최신 아님)" || bad "태그가 기준 커밋이 아님"
  grep -q "commit=$s11" build/qas/build-info.txt && ok "빌드 커밋 = 기준 커밋" || bad "빌드 커밋이 기준과 다름"
  unset STUB_PRS
  export PATH="$PATHBAK"; unset STUB_OUT
  cd "$HERE" || true
}

# release.sh PROD — AI 도구 변경은 범위 밖으로 보지 않음 (#327 · 지침 3.4-7) — 실제 git · 가짜 gh
t_releasetool() {
  echo "[release] PROD 범위 확인 — AI 도구 변경은 범위 밖으로 보지 않음 (#327)"
  mkrepo rt || { bad "시험 레포 준비 실패"; return; }
  local R="$W/rt/work" stub="$W/rt/stub" s71 s73 s72 s74 PATHBAK="$PATH"
  mkdir -p "$stub"
  cat > "$stub/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "pr list") cat "$STUB_PRS" ;;
  "issue view") echo "제목-$3" ;;
  *) exit 0 ;;
esac
EOF
  chmod +x "$stub/gh"
  (
    cd "$R" || exit 1
    git checkout -q prod
    echo a71 >> backend/src/main/java/A.java; git commit -qam "#71 앱 변경"; s71="$(git rev-parse HEAD)"
    git tag -a QAS-20261215-01 -m q; git push -q origin prod QAS-20261215-01 || exit 1
    echo d70 >> docs/a.md; git commit -qam "#70 도구 문서"
    echo d73 >> docs/a.md; git commit -qam "#73 도구 문서 둘"; s73="$(git rev-parse HEAD)"
    git push -q origin prod || exit 1
    export PATH="$stub:$PATH" STUB_PRS="$W/rt/prs.tsv"
    prs() { local o="" r; for r in "$@"; do o="$o$(printf '%s\tissue/%s-x\t%s\tMERGED\t%s' "${r%%:*}" "${r%%:*}" "${r##*:}" "${r##*:}")"$'\n'; done; printf '%s' "$o" > "$STUB_PRS"; }
    prs 71:"$s71"
    check "PROD 71 — 뒤에 들어간 AI 도구 변경(#70 #73)은 남음으로 세지 않음 · 기준 = #71 머지 커밋" 0 "기준 origin/prod @ ${s71:0:8}" "범위 밖 이슈" -- bash scripts/release.sh PROD 71 20261215 --dry-run
    prs 71:"$s71" 73:"$s73"
    check "PROD(번호 없음) — prod 최신 · AI 도구 변경은 따로 표시" 0 "AI 도구 변경 · 릴리스 없이 반영: #70 #73" "범위 밖 이슈" -- bash scripts/release.sh PROD 20261215 --dry-run
    check "PROD 73 — AI 도구 변경이 기준이어도 검수 확인 생략 · #71 자동 포함" 0 "자동 포함: #71 " "들어 있지 않았습니다" -- bash scripts/release.sh PROD 73 20261215 --dry-run
    check "PROD 71 73 — 여러 번호는 가장 늦은 #73 하나로 처리하고 알림" 0 "가장 늦은 #73 하나로 처리" "" -- bash scripts/release.sh PROD 71 73 20261215 --dry-run
    # 되돌려져 빠짐 (#842) — 커밋은 있으나 prod 에서 순 변경 0 인 이슈는 prod PR · 검수 확인 없이 건너뜀 · 일부 남으면 멈춤
    local mj=backend/src/main/java
    echo "int reverted75 = 75;" > $mj/B.java; git add -A; git commit -qm "#75 앱 변경"; git rm -q $mj/B.java; git commit -qm "닫힌 이슈 #75 코드 되돌림"; git push -q origin prod
    prs 71:"$s71"
    check "PROD — 커밋은 있으나 prod 에서 내용 변경 없는 #75 는 「되돌려져 빠짐」(prod PR · 검수 확인 없음)" 0 "되돌려져 빠짐: #75" "#75 prod PR 이 없습니다" -- bash scripts/release.sh PROD 20261215 --dry-run
    echo "int kept76 = 76;" > $mj/C.java; echo "int dropped76 = 76;" > $mj/D.java; git add -A; git commit -qm "#76 앱 변경 둘"; git rm -q $mj/D.java; git commit -qm "#76 일부만 되돌림"; git push -q origin prod
    check "PROD — 일부만 되돌려 내용이 남은 #76 은 지금처럼 멈춤" 1 "#76 prod PR 이 없습니다" "" -- bash scripts/release.sh PROD 20261215 --dry-run
    echo a72 >> backend/src/main/java/A.java; git commit -qam "#72 앱 변경"; s72="$(git rev-parse HEAD)"
    echo a74 >> backend/src/main/java/A.java; git commit -qam "#74 앱 변경"; s74="$(git rev-parse HEAD)"; git push -q origin prod
    prs 71:"$s71" 72:"$s72" 74:"$s74" 73:"$s73"
    check "PROD 71 — 뒤에 들어간 앱 변경 이슈는 다음 릴리스로 남음 (멈추지 않음)" 0 "다음 릴리스로 남음: #72 #74 " "범위 밖 이슈" -- bash scripts/release.sh PROD 71 20261215 --dry-run
    check "PROD 72 — 어느 QAS- 태그에도 없는 이슈가 포함되면 멈춤" 1 "어느 QAS- 태그에도" "" -- bash scripts/release.sh PROD 72 20261215 --dry-run
    check "PROD 99 — prod 에 머지된 적 없으면 멈춤" 1 "머지된 적이 없습니다" "" -- bash scripts/release.sh PROD 99 20261215 --dry-run
    git tag -a PROD-20261216-01 -m p "$s71"; git push -q origin PROD-20261216-01
    check "PROD 71 — 기준이 직전 PROD 태그와 같거나 앞이면 멈춤" 1 "앞이거나 같습니다" "" -- bash scripts/release.sh PROD 71 20261217 --dry-run
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/rt/pass"
  ) || { bad "release PROD AI 도구 변경 시험"; return; }
  PASS="$(cat "$W/rt/pass")"
}

# release.sh PROD --accept — 사람이 확인한 이슈만 prod PR 확인을 넘김 · 검수 태그 포함 확인은 그대로 (#853) — 실제 git · 가짜 gh
t_releaseaccept() {
  echo "[release] PROD --accept — prod PR 확인만 넘김 (#853)"
  mkrepo ra || { bad "시험 레포 준비 실패"; return; }
  local R="$W/ra/work" stub="$W/ra/stub" s83 s85 PATHBAK="$PATH"
  mkdir -p "$stub"
  cat > "$stub/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "pr list") cat "$STUB_PRS" ;;
  "issue view") echo "제목-$3" ;;
  *) exit 0 ;;
esac
EOF
  chmod +x "$stub/gh"
  (
    cd "$R" || exit 1
    git checkout -q prod
    echo a81 >> backend/src/main/java/A.java; git commit -qam "#81 동기화로 들어옴(prod PR 없음)"
    echo a83 >> backend/src/main/java/A.java; git commit -qam "#83 앱 변경"; s83="$(git rev-parse HEAD)"
    git tag -a QAS-20261215-01 -m q; git push -q origin prod QAS-20261215-01 || exit 1
    echo a84 >> backend/src/main/java/A.java; git commit -qam "#84 검수 없이 들어옴"
    echo a85 >> backend/src/main/java/A.java; git commit -qam "#85 앱 변경"; s85="$(git rev-parse HEAD)"; git push -q origin prod || exit 1
    export PATH="$stub:$PATH" STUB_PRS="$W/ra/prs.tsv"
    printf '83\tissue/83-x\t%s\tMERGED\t%s\n' "$s83" "$s83" > "$STUB_PRS"
    check "PROD 83 — prod PR 없는 #81 은 --accept 없으면 멈춤 · 안내에 옵션" 1 "--accept 81" "" -- bash scripts/release.sh PROD 83 20261215 --dry-run
    check "PROD 83 --accept 81 — 넘기고 「사람 확인으로 포함」 표시" 0 "사람 확인으로 포함: #81" "prod PR 이 없습니다" -- bash scripts/release.sh PROD 83 --accept 81 20261215 --dry-run
    check "PROD 83 --accept 83 — prod PR 이 있는 번호는 알림만(멈추지 않음)" 0 "--accept #83 는 필요 없음" "" -- bash scripts/release.sh PROD 83 --accept 81 --accept 83 20261215 --dry-run
    check "PROD 83 --accept 99 — 포함 이슈가 아닌 번호도 알림만" 0 "--accept #99 는 필요 없음" "" -- bash scripts/release.sh PROD 83 --accept 81 --accept 99 20261215 --dry-run
    printf '83\tissue/83-x\t%s\tMERGED\t%s\n85\tissue/85-x\t%s\tMERGED\t%s\n' "$s83" "$s83" "$s85" "$s85" > "$STUB_PRS"
    check "PROD 85 --accept 84 — 어느 QAS- 태그에도 없으면 넘겨도 멈춤" 1 "#84 커밋" "" -- bash scripts/release.sh PROD 85 --accept 81 --accept 84 20261215 --dry-run
    check "QAS --accept — PROD 에서만 쓸 수 있음" 2 "PROD 에서만" "" -- bash scripts/release.sh QAS --accept 81 20261215 --dry-run
  ) || { bad "release PROD --accept 시험"; return; }
  export PATH="$PATHBAK"
}

# release.sh PROD --accept — 미리보기 뒤 구간(태그 · 빌드 · 릴리스 기록 · 이슈 댓글) 가짜 gh 로 끝까지 (#913) — 실제 레포 · 실제 릴리스 아님(레포 밖 임시 레포)
#  · 릴리스 기록의 「사람 확인으로 포함」 줄 · 이슈 댓글 문구(사람 확인 / PR 번호)
#  · 번호를 준 릴리스에서 이슈의 운영 PR 이 둘(재작업)이고 하나가 기준 시점 뒤면 시점 안의 PR 로 「포함」 기록 (#913 항목 8)
t_releaseacceptreal() {
  echo "[release] PROD --accept 실제 구간 — 릴리스 기록 · 이슈 댓글 (가짜 gh · #913)"
  mkrepo rb || { bad "시험 레포 준비 실패"; return; }
  local R="$W/rb/work" stub="$W/rb/stub" c81 c83 c85 PATHBAK="$PATH" before="$FAIL"
  mkdir -p "$stub"
  cat > "$stub/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "issue view") echo "제목-$3" ;;
  "pr list") cat "$STUB_PRS" ;;
  "issue comment") echo "COMMENT $3 $5" >> "$STUB_LOG" ;;
  "release create") n=""; for a in "$@"; do [ "$n" = 1 ] && cp "$a" "$STUB_LOG.notes"; n=0; [ "$a" = --notes-file ] && n=1; done; exit 0 ;;
  "release view") f="$(printf '%s ' "$@" | grep -oE 'board-demo-[a-z.-]+\.(jar|tar\.gz)' | head -1)"; wc -c < "$STUB_OUT/$f" | tr -d ' ' ;;
  *) exit 0 ;;
esac
EOF
  chmod +x "$stub/gh"
  (
    cd "$R" || exit 1
    git checkout -q prod
    printf '#!/bin/sh\nmkdir -p build/libs; echo jar > build/libs/b.jar; exit 0\n' > backend/gradlew; chmod +x backend/gradlew; git add -A; git commit -qm "빌드 도우미"
    echo a81 >> backend/src/main/java/A.java; git commit -qam "#81 앱 변경"; c81="$(git rev-parse HEAD)"
    echo a84 >> backend/src/main/java/A.java; git commit -qam "#84 prod PR 없이 들어옴"
    echo a83 >> backend/src/main/java/A.java; git commit -qam "#83 앱 변경"; c83="$(git rev-parse HEAD)"
    git tag -a QAS-20261215-01 -m q; git push -q origin prod QAS-20261215-01 || exit 1
    echo a81b >> backend/src/main/java/A.java; git commit -qam "#81 재작업"; c85="$(git rev-parse HEAD)"; git push -q origin prod || exit 1
    export PATH="$stub:$PATH" STUB_PRS="$W/rb/prs.tsv" STUB_LOG="$W/rb/log" STUB_OUT="$R/build/prod"
    : > "$STUB_LOG"
    # #81 의 운영 PR 이 둘 — 81(시점 앞) · 91(시점 뒤 재작업)
    printf '81\tissue/81-x\t%s\tMERGED\t%s\n91\tissue/81-r\t%s\tMERGED\t%s\n83\tissue/83-x\t%s\tMERGED\t%s\n' "$c81" "$c81" "$c85" "$c85" "$c83" "$c83" > "$STUB_PRS"
    check "PROD 83 --accept 84 실제 — 태그 · 빌드 · Release 기록까지 끝남" 0 "완료: PROD-20261215-01" "" -- bash scripts/release.sh PROD 83 --accept 84 20261215
    grep -qF -e "- 사람 확인으로 포함: #84 (prod PR 없음 · 검수 태그 포함은 확인)" "$STUB_LOG.notes" && ok "릴리스 기록 — 「사람 확인으로 포함」 줄" || bad "릴리스 기록에 「사람 확인으로 포함」 줄이 없음" "$(cat "$STUB_LOG.notes" 2>/dev/null)"
    grep -qF "COMMENT 84 prod 반영 완료 — 사람 확인으로 포함(prod PR 없음) · 태그 PROD-20261215-01" "$STUB_LOG" && ok "이슈 댓글 — 사람 확인으로 포함한 #84" || bad "#84 댓글 문구가 다름" "$(cat "$STUB_LOG")"
    grep -qF "COMMENT 83 prod 반영 완료 — PR #83 · 태그 PROD-20261215-01" "$STUB_LOG" && ok "이슈 댓글 — PR 번호가 있는 #83" || bad "#83 댓글 문구가 다름" "$(cat "$STUB_LOG")"
    grep -qF "COMMENT 81 prod 반영 완료 — PR #81 · 태그" "$STUB_LOG" && ! grep -qF "PR #91" "$STUB_LOG" "$STUB_LOG.notes" && ok "재작업 PR 이 둘이면 기준 시점 안의 PR(#81)로 기록 — 시점 뒤 PR #91 아님(항목 8)" || bad "#81 의 PR 이 시점 뒤 PR 로 기록됨" "$(cat "$STUB_LOG"; cat "$STUB_LOG.notes")"
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/rb/pass"
  ) || { bad "release PROD --accept 실제 구간 시험"; return; }
  PASS="$(cat "$W/rb/pass")"
  export PATH="$PATHBAK"
}

# release.sh QAS — qa 에서 되돌려 직전 검수 대비 내용 변경이 없는 이슈는 「되돌려져 빠짐」(#975 · 지침 3.19) — 실제 git · 가짜 gh · --dry-run (태그 · 릴리스 안 만듦)
t_releaseqasrev() {
  echo "[release] QAS 되돌려져 빠짐 (#975)"
  mkrepo rq || { bad "시험 레포 준비 실패"; return; }
  mkrepo rq2 || { bad "시험 레포 준비 실패"; return; }
  mkrepo rq3 || { bad "시험 레포 준비 실패"; return; }
  mkrepo rq4 || { bad "시험 레포 준비 실패"; return; }
  mkrepo rq5 || { bad "시험 레포 준비 실패"; return; }
  local stub="$W/rq/stub" PATHBAK="$PATH" mj=backend/src/main/java
  mkdir -p "$stub"
  printf '#!/usr/bin/env bash\ncase "$1 $2" in\n  "auth status") exit 0 ;;\n  "api repos/"*) echo maintain ;;\n  *) exit 0 ;;\nesac\n' > "$stub/gh"; chmod +x "$stub/gh"
  (
    export PATH="$stub:$PATH"
    cd "$W/rq/work" || exit 1
    git checkout -q qa
    echo "int reverted91 = 91;" > $mj/B.java; git add -A; git commit -qm "#91 앱 변경"; git rm -q $mj/B.java; git commit -qm "#91 되돌림: 앱 변경"
    echo "int kept92 = 92;" > $mj/C.java; echo "int dropped92 = 92;" > $mj/D.java; git add -A; git commit -qm "#92 앱 변경 둘"; git rm -q $mj/D.java; git commit -qm "#92 일부만 되돌림"
    echo "int normal93 = 93;" > $mj/E.java; git add -A; git commit -qm "#93 앱 변경"; git push -q origin qa || exit 1
    check "QAS — qa 에서 되돌려 내용 변경 없는 #91 은 「되돌려져 빠짐」 · 포함에서 빠짐" 0 "되돌려져 빠짐: #91 " "#91 #92" -- bash scripts/release.sh QAS 20261215 --dry-run
    check "QAS — 일부만 되돌려 내용이 남은 #92 는 지금처럼 대상에 남음" 0 "이번 신규: #92 #93 " "되돌려져 빠짐: #92" -- bash scripts/release.sh QAS 20261215 --dry-run
    # 직전 검수에 들어 있던 이슈를 그 뒤 되돌림 — qa 에 내용이 없으므로(prod 대비) 되돌려져 빠짐 줄에 나옴
    echo "int tagged94 = 94;" > $mj/F.java; git add -A; git commit -qm "#94 앱 변경"; git push -q origin qa
    git tag -a QAS-20261215-01 -m q; git push -q origin QAS-20261215-01 || exit 1
    git rm -q $mj/F.java; git commit -qm "#94 되돌림: 앱 변경"; git push -q origin qa
    check "QAS — 직전 검수에 있던 #94 를 뒤에 되돌리면 「되돌려져 빠짐」(기준은 prod 와의 merge-base)" 0 "되돌려져 빠짐: #91 #94 " "이번 신규: #94" -- bash scripts/release.sh QAS 20261216 --dry-run
    # 되돌려져 빠진 이슈만 있으면 멈춤
    cd "$W/rq2/work" || exit 1
    git checkout -q qa
    echo "int reverted95 = 95;" > $mj/B.java; git add -A; git commit -qm "#95 앱 변경"; git rm -q $mj/B.java; git commit -qm "#95 되돌림: 앱 변경"; git push -q origin qa || exit 1
    check "QAS — 되돌려져 빠진 이슈만 있으면 포함할 이슈가 없어 멈춤(종료 1)" 1 "되돌려져 빠진 이슈(#95)만 있고" "" -- bash scripts/release.sh QAS 20261215 --dry-run
    # 첫 QAS(직전 검수 없음)에서 prod 에 있던 줄을 지우기만 한 이슈 — 지운 줄이 qa 에 반영돼 있으니 빠지지 않음(빈 기준으로 비교하면 잘못 빠졌음)
    cd "$W/rq3/work" || exit 1
    git checkout -q prod; echo "int legacy96 = 96;" > $mj/G.java; git add -A; git commit -qm "초기 코드"; git push -q origin prod
    git checkout -q qa; git merge -q --no-edit prod; git rm -q $mj/G.java; git commit -qm "#96 옛 코드 삭제 · 되돌림 정리"; git push -q origin qa || exit 1
    check "QAS — 첫 QAS 에서 지운 줄만 있는 #96 은 빠지지 않고 대상에 남음" 0 "이번 신규: #96 " "되돌려져 빠짐" -- bash scripts/release.sh QAS 20261215 --dry-run
    # 되돌렸다가 되돌림을 취소해 내용이 다시 qa 에 있는 이슈 — 빠짐으로 표시하지 않음
    cd "$W/rq4/work" || exit 1
    git checkout -q qa
    echo "int again97 = 97;" > $mj/H.java; git add -A; git commit -qm "#97 앱 변경"; git rm -q $mj/H.java; git commit -qm "#97 되돌림: 앱 변경"
    echo "int again97 = 97;" > $mj/H.java; git add -A; git commit -qm "#97 되돌림 취소 — 다시 넣음"; git push -q origin qa || exit 1
    check "QAS — 되돌림을 취소해 내용이 다시 있는 #97 은 대상에 남음(빠짐 아님)" 0 "이번 신규: #97 " "되돌려져 빠짐" -- bash scripts/release.sh QAS 20261215 --dry-run
    # prod 와 qa 의 갈라진 지점이 둘(핫픽스를 prod · qa 에 따로 머지) — 후보 하나(Q 기준)에서만 되돌려진 이슈(#98: X 는 Q 이전에 들어가 qa 에 남고 · Z 만 Q 뒤에 넣었다 되돌림)는 빠지지 않음
    cd "$W/rq5/work" || exit 1
    git checkout -q qa; echo "int x98 = 98;" > $mj/X.java; git add -A; git commit -qm "#98 앱 변경"
    # 커밋 시각을 정해 git merge-base(하나만 고름)가 qa 쪽 지점(Q)을 고르게 한다 — 옛 방식이면 #98 이 잘못 빠짐
    echo "int hotfixqa = 99;" > $mj/K.java; git add -A; GIT_COMMITTER_DATE="2026-12-20T10:00:00" git commit -qm "#99 핫픽스 qa"; git push -q origin qa
    git checkout -q prod; echo "int hotfixprod = 100;" > $mj/L.java; git add -A; GIT_COMMITTER_DATE="2026-12-10T10:00:00" git commit -qm "#100 핫픽스 prod"
    git merge -q --no-edit origin/qa; git push -q origin prod
    git checkout -q qa; git merge -q --no-edit origin/prod~1 2>/dev/null || git merge -q --no-edit "$(git rev-parse origin/prod^1)"
    echo "int z98 = 98;" > $mj/Z.java; git add -A; git commit -qm "#98 앱 변경 더"; git rm -q $mj/Z.java; git commit -qm "#98 되돌림: Z"; git push -q origin qa || exit 1
    [ "$(git merge-base --all origin/prod origin/qa | wc -l | tr -d ' ')" = 2 ] && [ "$(git merge-base origin/prod origin/qa)" = "$(git log --format=%H --grep='^#99 ' -1 origin/qa)" ] \
      && ok "시험 준비 — 갈라진 지점이 둘 · 하나만 고르면 qa 쪽(#99) 지점" || bad "시험 준비 — 갈라진 지점이 둘이 아니거나 하나만 고르면 #99 지점이 아님" "$(git merge-base --all origin/prod origin/qa)"
    check "QAS — 갈라진 지점이 둘이면 후보 전부에서 되돌려졌을 때만 뺌: #98 은 대상에 남음" 0 "이번 신규: #98 " "되돌려져 빠짐" -- bash scripts/release.sh QAS 20261215 --dry-run
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/rq/pass"
  ) || { bad "release QAS 되돌림 시험"; return; }
  PASS="$(cat "$W/rq/pass")"
  export PATH="$PATHBAK"
}

bundle_release() { t_release; before=$FAIL; t_releasetool; t_releaseaccept; t_releaseacceptreal; t_releaseqasrev; }
