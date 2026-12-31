// @vitest-environment jsdom
import { describe, expect, it, vi } from 'vitest';

vi.mock('@capacitor/app', () => ({ App: { minimizeApp: vi.fn(), addListener: vi.fn() } }));

import { pressBack, type BackButtonDeps } from './back-button';

function deps(overrides: Partial<BackButtonDeps> = {}): BackButtonDeps {
  return {
    homes: ['/', '/shop'],
    path: () => '/product/x',
    canGoBack: () => true,
    goBack: vi.fn(),
    navigate: vi.fn(),
    minimize: vi.fn(),
    ...overrides,
  };
}

describe('pressBack', () => {
  it('goes back when there is a page to go back to', () => {
    const d = deps();
    pressBack(d);
    expect(d.goBack).toHaveBeenCalledOnce();
  });

  it('leaves the app from a home page', () => {
    const d = deps({ path: () => '/shop?sort=price' });
    pressBack(d);
    expect(d.minimize).toHaveBeenCalledOnce();
    expect(d.goBack).not.toHaveBeenCalled();
  });

  it('goes to the first home page when there is nothing to go back to', () => {
    const d = deps({ canGoBack: () => false });
    pressBack(d);
    expect(d.navigate).toHaveBeenCalledWith('/', { replace: true });
  });

  it('closes an open dialog first and does not move the page', () => {
    const dialog = document.createElement('dialog');
    dialog.setAttribute('open', '');
    document.body.appendChild(dialog);
    dialog.show?.();
    const d = deps();
    pressBack(d);
    expect(d.goBack).not.toHaveBeenCalled();
    dialog.remove();
  });
});
