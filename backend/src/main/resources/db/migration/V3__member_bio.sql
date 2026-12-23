-- V3: 회원 소개 한 줄 (#1112) — 60자(코드포인트)까지 · 기존 회원은 빈 소개
-- 칸 길이는 120: DB 는 UTF-16 단위로 세어 이모지 같은 글자가 둘로 잡히므로 60자가 들어갈 여유를 둔다. 60자 한도는 서버가 지킨다.
ALTER TABLE member ADD COLUMN bio VARCHAR(120) NOT NULL DEFAULT '';
