// 맡긴 글은 글마다 한 칸 (#1287) — 다른 글의 것을 지우지 않고, 회원 규칙(#1071)은 그대로
import { beforeEach, describe, expect, it } from 'vitest';
import { clearDraft, dropDraftExcept, forgetDrafts, peekDraft, saveDraft } from './draft';

const draft = (loginId: string, postId: number | null, title: string) => ({ loginId, postId, boardId: 1, title, content: '' });

describe('맡긴 글', () => {
  beforeEach(() => {
    forgetDrafts();
    dropDraftExcept('kim'); // 다시 맡길 수 있게
  });

  it('새 글과 고치던 글을 따로 두고, 한쪽을 지워도 다른 쪽이 남는다', () => {
    saveDraft(draft('kim', null, '새 글'));
    saveDraft(draft('kim', 3, '고치던 글'));
    clearDraft(3);
    expect(peekDraft('kim', null)?.title).toBe('새 글');
    expect(peekDraft('kim', 3)).toBeNull();
  });

  it('다른 회원에게는 보이지 않고, 그 회원이 로그인하면 모두 지워진다', () => {
    saveDraft(draft('kim', null, '새 글'));
    saveDraft(draft('kim', 3, '고치던 글'));
    expect(peekDraft('lee', null)).toBeNull();
    dropDraftExcept('lee');
    expect(peekDraft('kim', null)).toBeNull();
    expect(peekDraft('kim', 3)).toBeNull();
  });

  it('스스로 로그아웃하면 모두 지우고, 다시 로그인하기 전에는 맡기지 않는다', () => {
    saveDraft(draft('kim', null, '새 글'));
    forgetDrafts();
    saveDraft(draft('kim', null, '내려가는 화면이 다시 맡김'));
    expect(peekDraft('kim', null)).toBeNull();
  });
});
