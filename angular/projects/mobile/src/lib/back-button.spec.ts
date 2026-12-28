import { phone } from './fake-phone';
import { Location } from '@angular/common';
import { TestBed } from '@angular/core/testing';
import { Router } from '@angular/router';
import { BackButton } from './back-button';
import { MOBILE_OPTIONS } from './options';

describe('BackButton', () => {
  const router = { url: '/', navigateByUrl: vi.fn() };
  const location = { back: vi.fn() };
  let button: BackButton;

  beforeEach(() => {
    vi.clearAllMocks();
    phone.calls = [];
    TestBed.configureTestingModule({
      providers: [
        { provide: Router, useValue: router },
        { provide: Location, useValue: location },
        { provide: MOBILE_OPTIONS, useValue: { server: '', homes: ['/', '/login'] } },
      ],
    });
    button = TestBed.inject(BackButton);
  });

  it('closes an open dialog first', () => {
    const dialog = document.createElement('dialog');
    dialog.setAttribute('open', '');
    dialog.close = vi.fn();
    document.body.append(dialog);
    const refuse = (e: Event) => e.preventDefault();
    dialog.addEventListener('cancel', refuse);
    button.press(true);
    expect(dialog.close).not.toHaveBeenCalled();
    dialog.removeEventListener('cancel', refuse);
    button.press(true);
    dialog.remove();
    expect(dialog.close).toHaveBeenCalled();
    expect(location.back).not.toHaveBeenCalled();
  });

  it('goes back, or to the first page when there is nowhere to go back to', () => {
    router.url = '/students/3?tab=1';
    button.press(true);
    expect(location.back).toHaveBeenCalled();
    button.press(false);
    expect(router.navigateByUrl).toHaveBeenCalledWith('/', { replaceUrl: true });
  });

  it('leaves the app from a home page, when the phone says that back was pressed', async () => {
    router.url = '/login?x=1';
    await button.start();
    phone.fire('App', 'backButton', { canGoBack: true });
    await vi.waitFor(() => expect(phone.called('App.minimizeApp')).toHaveLength(1));
    expect(location.back).not.toHaveBeenCalled();
  });
});
