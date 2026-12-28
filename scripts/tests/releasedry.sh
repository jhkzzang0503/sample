# 시험 묶음 releasedry — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh releasedry 로
# shellcheck shell=bash
# 묶음순서: 91
# 설명: release.sh --dry-run 만 쓰는 사례(git · 가짜 gh 만 — 빌드 없음 · Windows 도구 불필요) — PROD 범위 · --accept · QAS 되돌려져 빠짐. 빌드가 도는 사례는 release 묶음(Git Bash) (#1016)
# ============================================================ releasedry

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

# release.sh PROD — 묶음 PR(#1456 · pr.sh --bundle)로 들어간 이슈는 자기 prod PR 이 없어도 그 PR 로 확인 · 검수 태그 확인은 그대로 — 실제 git · 가짜 gh
t_releasebundle() {
  echo "[release] PROD — 묶음 PR 로 들어간 이슈 (#1456)"
  mkrepo rbn || { bad "시험 레포 준비 실패"; return; }
  local R="$W/rbn/work" stub="$W/rbn/stub" s83 s85 s86a s86b PATHBAK="$PATH"
  mkdir -p "$stub" "$W/rbn/bd"
  # 가짜 gh — 묶음 PR 본문은 $STUB_BD/<PR 번호> 파일의 실제 글(jq 가 내는 모양 「번호<TAB>base64」로) · 절은 진짜 코드(gh-lib.sh bundle_parse)가 읽는다
  cat > "$stub/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "pr list") case "$*" in
      *number,body*) [ -z "${STUB_BFAIL:-}" ] || exit 1; for f in "$STUB_BD"/*; do [ -f "$f" ] || continue; printf '%s\t%s\n' "${f##*/}" "$(base64 -w0 < "$f")"; done ;;
      *) cat "$STUB_PRS" ;; esac ;;
  "issue view") echo "제목-$3" ;;
  *) exit 0 ;;
esac
EOF
  chmod +x "$stub/gh"
  (
    cd "$R" || exit 1
    git checkout -q prod
    echo a81 >> backend/src/main/java/A.java; git commit -qam "#81 묶여 들어옴(자기 prod PR 없음)"
    echo a86 >> backend/src/main/java/A.java; git commit -qam "#86 처음"; s86a="$(git rev-parse HEAD)"
    echo a86b >> backend/src/main/java/A.java; git commit -qam "#86 뒤에 더함(자기 PR 뒤 · 묶여 들어옴)"; s86b="$(git rev-parse HEAD)"
    echo a83 >> backend/src/main/java/A.java; git commit -qam "#83 맨 위 이슈"; s83="$(git rev-parse HEAD)"
    git tag -a QAS-20261215-01 -m q; git push -q origin prod QAS-20261215-01 || exit 1
    echo a84 >> backend/src/main/java/A.java; git commit -qam "#84 검수 없이 묶임"
    echo a85 >> backend/src/main/java/A.java; git commit -qam "#85 앱 변경"; s85="$(git rev-parse HEAD)"; git push -q origin prod || exit 1
    export PATH="$stub:$PATH" STUB_PRS="$W/rbn/prs.tsv" STUB_BD="$W/rbn/bd"
    sec() { printf '연결 이슈: #83\n\n<!-- 묶음 -->\n## 함께 들어가는 이슈 (%s건)\n설명 #999\n' "$#"; for x in "$@"; do printf -- '- #%s 제목 %s\n' "$x" "$x"; done; printf '<!-- /묶음 -->\n'; }
    prs() { printf '83\tissue/83-x\t%s\tMERGED\t%s\n' "$s83" "$s83"; [ -z "${1:-}" ] || printf '76\tissue/86-x\t%s\tMERGED\t%s\n' "$1" "$1"; }
    prs "$s86b" > "$STUB_PRS"; sec 81 > "$STUB_BD/83"
    check "(정상) PROD 83 — 묶음 PR #83 본문에 있고 커밋이 그 PR 에 든 #81 은 --accept 없이 통과" 0 "묶음 PR 로 포함: #81 (" "prod PR 이 없습니다" -- bash scripts/release.sh PROD 83 20261215 --dry-run
    grep -qF "포함: #81 #83 #86" <<< "$OUT" && ok "(정상) 포함 목록에 묶인 #81 과 맨 위 #83 이 이슈마다 나옴" || bad "포함 목록에 묶인 이슈가 이슈마다 나오지 않음" "$OUT"
    sec 81 86 > "$STUB_BD/83"
    check "(경계) 자기 PR(#76)이 그 이슈 커밋을 다 담았으면 묶음 본문에 있어도 자기 PR 로 — 묶음으로 세지 않음" 0 "묶음 PR 로 포함: #81 (" "묶음 PR 로 포함: #81 #86" -- bash scripts/release.sh PROD 83 20261215 --dry-run
    prs "$s86a" > "$STUB_PRS"
    check "(정상) 자기 PR 이 있어도 그 뒤 커밋이 묶음 PR 로 들어왔으면 그 커밋을 담은 묶음 PR 로 확인" 0 "묶음 PR 로 포함: #81 #86 (" "" -- bash scripts/release.sh PROD 83 20261215 --dry-run
    # 기준 시점(#83) 뒤의 재작업 PR(#91 · HEAD 는 시점 뒤)이 있어도 시점 안의 묶음 PR 이 먼저다 — 재작업 PR 의 HEAD 가 앞 커밋을 다 품어 묶음을 가리면 안 된다
    { prs "$s86b"; printf '91\tissue/81-r\t%s\tMERGED\t%s\n' "$s85" "$s85"; } > "$STUB_PRS"; sec 81 > "$STUB_BD/83"
    check "(예외) 시점 뒤 재작업 PR 이 있어도 시점 안의 묶음 PR 로 확인" 0 "묶음 PR 로 포함: #81 (" "" -- bash scripts/release.sh PROD 83 20261215 --dry-run
    prs "$s86b" > "$STUB_PRS"; sec 82 > "$STUB_BD/83"
    check "(경계) 묶음 절에 없는 번호(#81)는 지금처럼 멈춤" 1 "#81 prod PR 이 없습니다" "묶음 PR 로 포함" -- bash scripts/release.sh PROD 83 20261215 --dry-run
    rm -f "$STUB_BD/83"; sec 81 > "$STUB_BD/99"
    check "(예외) 묶음 절이 있어도 그 PR 이 prod 에 머지된 것이 아니면 멈춤" 1 "#81 prod PR 이 없습니다" "묶음 PR 로 포함" -- bash scripts/release.sh PROD 83 20261215 --dry-run
    rm -f "$STUB_BD/99"
    check "(경계) 묶음 PR 이 하나도 없으면 고치기 전과 같음 — --accept 안내" 1 "--accept 81" "묶음 PR 로 포함" -- bash scripts/release.sh PROD 83 20261215 --dry-run
    { sec 81; sec 81; } > "$STUB_BD/83"
    check "(예외) 묶음 절이 둘인 본문은 묶음으로 보지 않음 — 멈춤" 1 "#81 prod PR 이 없습니다" "묶음 PR 로 포함" -- bash scripts/release.sh PROD 83 20261215 --dry-run
    sec 81 | grep -v '^<!-- /묶음' > "$STUB_BD/83"
    check "(예외) 끝 표시가 없는 본문은 묶음으로 보지 않음 — 멈춤" 1 "#81 prod PR 이 없습니다" "묶음 PR 로 포함" -- bash scripts/release.sh PROD 83 20261215 --dry-run
    sec 81 > "$STUB_BD/83"
    check "(예외) 묶음 PR 본문을 읽지 못하면 멈춤" 1 "prod PR 본문을 읽지 못했습니다" "묶음 PR 로 포함" -- env STUB_BFAIL=1 bash scripts/release.sh PROD 83 20261215 --dry-run
    check "(예외) 묶인 이슈 번호로 시점을 주면 맨 위 번호를 안내하고 멈춤(pr.sh 로 올리라고 하지 않음)" 1 "묶음 PR #83(맨 위 이슈 #83)에 들어갔습니다 — 맨 위 번호로: bash scripts/release.sh PROD 83" "pr.sh" -- bash scripts/release.sh PROD 81 20261215 --dry-run
    # 본문의 번호만으로 통과시키지 않는다 — PR #83 본문이 #84 를 적었어도 #84 의 커밋은 그 PR 이 머지한 HEAD 에 없다(머지 뒤 본문을 고친 경우 · 검수 태그에도 없는 커밋)
    { prs "$s86b"; printf '85\tissue/85-x\t%s\tMERGED\t%s\n' "$s85" "$s85"; } > "$STUB_PRS"; sec 81 84 > "$STUB_BD/83"
    check "(예외) 본문에 번호가 있어도 그 이슈 커밋이 그 PR 에 없으면 인정하지 않음 — 전처럼 멈춤" 1 "#84 prod PR 이 없습니다" "묶음 PR 로 포함: #81 #84" -- bash scripts/release.sh PROD 85 20261215 --dry-run
    sec 81 > "$STUB_BD/83"; sec 84 | sed 's/#83/#85/' > "$STUB_BD/85"
    check "(예외) 묶음 PR 이 어느 QAS- 태그에도 없으면 묶였어도 멈춤(검수 확인 그대로)" 1 "어느 QAS- 태그에도 들어 있지 않았습니다" "" -- bash scripts/release.sh PROD 85 20261215 --dry-run
  ) || { bad "release PROD 묶음 시험"; return; }
  export PATH="$PATHBAK"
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

bundle_releasedry() { before=$FAIL; t_releasetool; t_releaseaccept; t_releasebundle; t_releaseqasrev; }
