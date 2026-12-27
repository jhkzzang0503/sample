// 확인 창 · 신고 창이 같이 쓰는 초점 · 닫기(#1251 · useDialog) — 두 창을 그려서 본다
import { afterEach, describe, expect, it, vi } from 'vitest';
import { act, cleanup, fireEvent, render, screen } from '@testing-library/react';
import { ConfirmDialog } from '@/components/ConfirmDialog';
import { ReportDialog } from '@/components/ReportDialog';

const button = (name: string) => screen.getByRole('button', { name }) as HTMLButtonElement;
const dialog = () => screen.getByRole('dialog');
const backdrop = () => dialog().parentElement!;
const key = (k: string, more: { shiftKey?: boolean } = {}) => fireEvent.keyDown(document.activeElement!, { key: k, ...more });

/** 창을 연 단추 — 닫으면 여기로 초점이 돌아와야 한다 */
function opener() {
  const b = document.createElement('button');
  document.body.append(b);
  b.focus();
  return b;
}

function confirm() {
  const onCancel = vi.fn();
  const onOk = vi.fn();
  const view = (state: { busy?: boolean; error?: string } = {}) => (
    <ConfirmDialog title="지울까요?" text="되돌릴 수 없어요." cancelLabel="그대로 두기" okLabel="지우기" onCancel={onCancel} onOk={onOk} {...state} />
  );
  const r = render(view());
  return { onCancel, unmount: r.unmount, set: (state: { busy?: boolean; error?: string }) => r.rerender(view(state)) };
}

function report(onSend = vi.fn(() => new Promise<void>(() => {}))) {
  const onClose = vi.fn();
  const r = render(<ReportDialog target="이수진님의 글" onSend={onSend} onClose={onClose} onDone={vi.fn()} />);
  return { onClose, unmount: r.unmount };
}

afterEach(() => {
  cleanup();
  document.body.innerHTML = '';
  vi.unstubAllGlobals();
});

describe('확인 창', () => {
  it('열면 「그대로 두기」에 초점, Tab 은 창 안에서 돌고, Esc 로 닫고, 닫히면 연 단추로 돌아간다', () => {
    const from = opener();
    const { onCancel, unmount } = confirm();
    expect(document.activeElement).toBe(button('그대로 두기'));
    key('Tab', { shiftKey: true });
    expect(document.activeElement).toBe(button('지우기'));
    key('Tab');
    expect(document.activeElement).toBe(button('그대로 두기'));
    key('Escape');
    expect(onCancel).toHaveBeenCalledTimes(1);
    unmount();
    expect(document.activeElement).toBe(from);
  });

  it('한글 조합 중의 Esc 는 무시한다', () => {
    const { onCancel } = confirm();
    fireEvent.keyDown(document.activeElement!, { key: 'Escape', isComposing: true });
    expect(onCancel).not.toHaveBeenCalled();
  });

  it('보내는 중에는 초점이 창에 남고, Esc 로 닫히지 않고, Tab 은 밖으로 나가지 않는다', () => {
    const { onCancel, set } = confirm();
    button('지우기').focus();
    set({ busy: true });
    expect(document.activeElement).toBe(dialog());
    key('Escape');
    expect(onCancel).not.toHaveBeenCalled();
    expect(key('Tab')).toBe(false); // 기본 동작을 막았다
    expect(key('Tab', { shiftKey: true })).toBe(false);
  });

  it('실패한 뒤에는 바로 Esc 로 닫히고 Shift+Tab 도 창 안으로 간다', () => {
    const { onCancel, set } = confirm();
    button('지우기').focus();
    set({ busy: true });
    set({ error: '서버 응답이 늦어요' });
    expect(document.activeElement).toBe(dialog());
    key('Escape');
    expect(onCancel).toHaveBeenCalledTimes(1);
    key('Tab', { shiftKey: true });
    expect(document.activeElement).toBe(button('지우기'));
  });

  it('바깥을 누르면 닫고, 보내는 중에는 닫지 않으며 초점도 뺏기지 않는다', () => {
    const { onCancel, set } = confirm();
    set({ busy: true });
    expect(fireEvent.mouseDown(backdrop())).toBe(false);
    expect(onCancel).not.toHaveBeenCalled();
    set({});
    fireEvent.mouseDown(dialog()); // 창 안을 누른 것은 닫지 않는다
    expect(onCancel).not.toHaveBeenCalled();
    fireEvent.mouseDown(backdrop());
    expect(onCancel).toHaveBeenCalledTimes(1);
  });
});

describe('신고 창', () => {
  const send = () => {
    fireEvent.click(button('광고 · 도배'));
    button('신고').focus();
    fireEvent.click(button('신고'));
  };

  it('보내는 중에는 초점이 창에 남고 Esc · 바깥 누름으로 닫히지 않는다', () => {
    const { onClose } = report();
    send();
    expect(document.activeElement).toBe(dialog());
    key('Escape');
    expect(fireEvent.mouseDown(backdrop())).toBe(false);
    expect(onClose).not.toHaveBeenCalled();
  });

  it('실패한 뒤에는 Esc 로 닫히고, 닫히면 연 단추로 돌아가며 뒤 화면 스크롤이 풀린다', async () => {
    const from = opener();
    const { onClose, unmount } = report(vi.fn(() => Promise.reject(new Error('실패'))));
    expect(document.body.style.overflow).toBe('hidden');
    send();
    expect((await screen.findByRole('alert')).textContent).toBe('실패');
    key('Escape');
    expect(onClose).toHaveBeenCalledTimes(1);
    unmount();
    expect(document.activeElement).toBe(from);
    expect(document.body.style.overflow).toBe('');
  });

  it('화면 자판으로 보이는 높이가 줄면 그 높이에 맞추고 단추가 있는 아래로 내린다 — 확대해 보는 중에는 그대로 둔다', () => {
    const vv = Object.assign(new EventTarget(), { height: 800, offsetTop: 0, scale: 1 });
    vi.stubGlobal('visualViewport', vv);
    report();
    const panel = dialog();
    Object.defineProperty(panel, 'scrollHeight', { value: 500 });
    screen.getByLabelText('자세한 내용').focus();
    Object.assign(vv, { height: 420, offsetTop: 30 });
    act(() => void vv.dispatchEvent(new Event('resize')));
    expect(backdrop().style.height).toBe('420px');
    expect(backdrop().style.top).toBe('30px');
    expect(panel.scrollTop).toBe(500);
    Object.assign(vv, { height: 300, scale: 2 });
    act(() => void vv.dispatchEvent(new Event('resize')));
    expect(backdrop().style.height).toBe('');
    expect(backdrop().style.top).toBe('');
  });
});
