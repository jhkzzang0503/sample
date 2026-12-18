# 시험 묶음 prepush — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh prepush 로
# shellcheck shell=bash
# 묶음순서: 125
# 설명: push 직전 훅(#645) — 보호 브랜치 · force · 태그 삭제 · 이동은 막고 이슈 · conflict 브랜치 · 새 태그는 통과 · 규칙 파일을 못 읽으면 통과 · 설치(원래 폴더 · 작업 폴더) · commit-msg 훅 그대로 · pc-check 알림
# ============================================================ prepush
t_prepush() {
  echo "[prepush] push 직전 훅 — 보호 브랜치 · force · 태그 막기"
  mkrepo pp || { bad "시험 레포 준비 실패"; return; }
  local R="$W/pp/work" S="$W/pp/second"; cd "$R" || return
  ( . scripts/gh-lib.sh && gh_install_prepush_hook "$R" ) || { bad "훅 설치 실패"; cd "$HERE"; return; }
  git checkout -q prod
  echo a > docs/a.md; git add -A; git commit -qm "prod 쪽"
  check "prod 로 push → 막음" 1 "보호 브랜치(prod)" "" -- git push origin prod
  check "qa 로 push → 막음" 1 "보호 브랜치(qa)" "" -- git push origin HEAD:refs/heads/qa
  check "dev 로 새 push → 막음" 1 "보호 브랜치(dev)" "" -- git push origin HEAD:refs/heads/dev
  check "보호 브랜치 삭제 → 막음" 1 "보호 브랜치(qa)" "" -- git push origin --delete qa
  check "한 번에 여럿(atomic)에 보호 브랜치가 끼면 → 막음" 1 "보호 브랜치" "" -- git push --atomic origin HEAD:refs/heads/dev HEAD:refs/heads/issue/9-x
  git ls-remote --exit-code origin refs/heads/issue/9-x >/dev/null 2>&1 && bad "막힌 atomic push 가 일부 올라감" || ok "막힌 atomic push 는 아무것도 올리지 않음"
  check "이슈 브랜치 push → 통과" 0 "" "push 막음" -- git push origin HEAD:refs/heads/issue/9-x
  echo b >> docs/a.md; git commit -qam "#9 두번째"
  check "이슈 브랜치 앞으로 push → 통과" 0 "" "push 막음" -- git push origin HEAD:refs/heads/issue/9-x
  check "conflict/ 브랜치 push → 통과" 0 "" "push 막음" -- git push origin HEAD:refs/heads/conflict/9-dev
  git commit -q --amend -m "#9 고쳐 쓴 두번째"
  check "이슈 브랜치 force(+ref) → 막음" 1 "force push" "" -- git push origin +HEAD:refs/heads/issue/9-x
  check "이슈 브랜치 --force → 막음" 1 "force push" "" -- git push --force origin HEAD:refs/heads/issue/9-x
  # 원격 커밋이 이 PC 에 없으면 force 인지 모름 → 막고 fetch 안내
  git clone -q "$W/pp/origin.git" "$S" 2>/dev/null; git -C "$S" checkout -q issue/9-x; echo z >> "$S/docs/a.md"; git -C "$S" commit -qam "#9 다른 PC"; git -C "$S" push -q origin issue/9-x 2>/dev/null
  git reset -q --hard HEAD~1 2>/dev/null; echo c >> docs/a.md; git commit -qam "#9 내 것"
  check "원격 커밋이 이 PC 에 없으면 → 막음 · fetch 안내" 1 "git fetch" "" -- git push origin HEAD:refs/heads/issue/9-x
  check "보호 아닌 브랜치 삭제 → 통과" 0 "" "push 막음" -- git push origin --delete conflict/9-dev
  # 태그
  git tag -a QAS-20261201-01 -m t qa 2>/dev/null || git tag -a QAS-20261201-01 -m t HEAD
  check "새 태그 push → 통과" 0 "" "push 막음" -- git push origin QAS-20261201-01
  check "원격 태그 삭제 → 막음" 1 "태그 삭제" "" -- git push origin --delete QAS-20261201-01
  check "원격 태그 삭제(:refs/tags/) → 막음" 1 "태그 삭제" "" -- git push origin :refs/tags/QAS-20261201-01
  git tag -f -a QAS-20261201-01 -m moved HEAD >/dev/null 2>&1
  check "이미 있는 태그를 다른 커밋으로 → 막음" 1 "태그를" "" -- git push -f origin QAS-20261201-01
  git tag -d QAS-20261201-01 >/dev/null
  # 스크립트가 하는 정상 push — release.sh 의 새 태그 push(next-tag.sh)
  git fetch -q origin 2>/dev/null
  check "next-tag.sh 의 새 태그 push → 통과" 0 "태그 생성" "push 막음" -- bash scripts/next-tag.sh QAS 20261205 --create -m x --push
  # 규칙 파일을 못 읽으면 통과
  git checkout -q -b prod2 prod 2>/dev/null; git commit -q --allow-empty -m "#9 보낼 것 1"; mv scripts/gh-lib.sh "$W/pp/gh-lib.moved"
  check "규칙 파일이 없으면 → 통과" 0 "" "push 막음" -- git push origin HEAD:refs/heads/prod
  mv "$W/pp/gh-lib.moved" scripts/gh-lib.sh
  git commit -q --allow-empty -m "#9 보낼 것 2"; cp scripts/gh-lib.sh "$W/pp/gh-lib.good"; echo 'if then fi (' > scripts/gh-lib.sh
  check "규칙 파일이 깨져 있으면 → 통과" 0 "" "push 막음" -- git push origin HEAD:refs/heads/prod
  cp "$W/pp/gh-lib.good" scripts/gh-lib.sh; git commit -q --allow-empty -m "#9 보낼 것 3"
  check "규칙 파일을 되돌리면 다시 막음" 1 "보호 브랜치(prod)" "" -- git push origin HEAD:refs/heads/prod
  # 사람이 푸는 길(--no-verify)
  check "사람이 --no-verify 로 풀면 → 통과" 0 "" "push 막음" -- git push --no-verify origin HEAD:refs/heads/dev
  # 설치 · 작업 폴더 · commit-msg 훅은 그대로
  git checkout -q prod; git worktree add -q --no-track -b issue/12-pp "$W/pp/wt12" prod \
    && ( . "$R/scripts/gh-lib.sh" && gh_install_commit_hook "$W/pp/wt12" && gh_install_prepush_hook "$W/pp/wt12" ) || { bad "작업 폴더 훅 준비 실패"; cd "$HERE"; return; }
  echo x >> "$W/pp/wt12/docs/a.md"; git -C "$W/pp/wt12" add -A
  check "작업 폴더 — commit-msg 훅은 그대로(서명 줄 거부)" 1 "서명 줄" "" -- git -C "$W/pp/wt12" commit -q -m "$(printf '#12 수정\n\nCo-Authored-By: x <x@x>')"
  check "작업 폴더 — 서명 줄 없는 커밋은 통과" 0 "" "서명 줄" -- git -C "$W/pp/wt12" commit -q -m "#12 정상"
  check "작업 폴더 — 이슈 브랜치 push 통과" 0 "" "push 막음" -- git -C "$W/pp/wt12" push -q origin issue/12-pp
  check "작업 폴더 — 보호 브랜치 push 막음" 1 "보호 브랜치(qa)" "" -- git -C "$W/pp/wt12" push origin HEAD:refs/heads/qa
  # 설치 명령 · 다른 훅은 덮어쓰지 않음
  local R2="$W/pp/other"; git clone -q "$W/pp/origin.git" "$R2" 2>/dev/null; cp -r scripts "$R2/"
  check "install-hooks.sh — 설치" 0 "push 막기 훅 설치" "" -- bash "$R2/scripts/install-hooks.sh"
  check "install-hooks.sh — 다시 실행해도 통과" 0 "push 막기 훅 설치" "" -- bash "$R2/scripts/install-hooks.sh"
  git -C "$R2" checkout -q --orphan t 2>/dev/null; git -C "$R2" commit -q --allow-empty -m "#9 보낼 것"
  check "설치한 원래 폴더 — 보호 브랜치 push 막음" 1 "보호 브랜치" "" -- git -C "$R2" push origin --delete dev
  local R3="$W/pp/foreign"; git clone -q "$W/pp/origin.git" "$R3" 2>/dev/null; cp -r scripts "$R3/"
  printf '#!/bin/sh\nexit 0\n' > "$R3/.git/hooks/pre-push"
  check "다른 pre-push 훅이 있으면 덮어쓰지 않음" 1 "덮어쓰지 않았습니다" "" -- bash "$R3/scripts/install-hooks.sh"
  grep -q ax-pre-push-hook "$R3/.git/hooks/pre-push" && bad "다른 훅을 덮어씀" || ok "다른 훅 내용 그대로"
  cd "$HERE" || true
}

bundle_prepush() { t_prepush; }
