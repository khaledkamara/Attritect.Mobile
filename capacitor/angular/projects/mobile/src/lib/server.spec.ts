import { phone } from './fake-phone';
import { HttpClient, provideHttpClient, withInterceptors } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';
import { MOBILE_OPTIONS } from './options';
import { APP_HEADER, SESSION_HEADER, mobileServer } from './server';

describe('mobileServer', () => {
  let http: HttpClient;
  let server: HttpTestingController;
  const KEPT = 'fake-phone.capacitor-storage_attritect.session';
  const kept = () => localStorage.getItem(KEPT);
  const settle = () => new Promise((done) => setTimeout(done, 5));

  beforeEach(() => {
    localStorage.clear();
    phone.failures = {};
    TestBed.configureTestingModule({
      providers: [
        provideHttpClient(withInterceptors([mobileServer])),
        provideHttpClientTesting(),
        { provide: MOBILE_OPTIONS, useValue: { server: 'https://app.test', homes: ['/'] } },
      ],
    });
    http = TestBed.inject(HttpClient);
    server = TestBed.inject(HttpTestingController);
  });

  const ask = async (url: string, headers: Record<string, string> = {}, status = 200) => {
    http.get(url).subscribe({ error: () => undefined });
    await settle();
    const call = server.expectOne((r) => r.url.endsWith(url));
    call.flush({}, { headers, status, statusText: 'x' });
    await settle();
    return call.request;
  };

  it('keeps the session it is given and sends it with the next request', async () => {
    const first = await ask('/api/login', { [SESSION_HEADER]: 'abc' });
    expect(first.url).toBe('https://app.test/api/login');
    expect(first.headers.get(APP_HEADER)).toBe('1');
    expect(first.headers.has('Authorization')).toBe(false);
    expect(kept()).toBe('abc');
    expect((await ask('/api/me')).headers.get('Authorization')).toBe('Bearer abc');
  });

  it('forgets the session when the server ends it, also in a refusal', async () => {
    localStorage.setItem(KEPT, 'old');
    await ask('/api/me', { [SESSION_HEADER]: '' }, 401);
    expect(kept()).toBeNull();
    expect((await ask('/api/me')).headers.has('Authorization')).toBe(false);
  });

  it('never sends the session anywhere else', async () => {
    localStorage.setItem(KEPT, 'abc');
    for (const url of ['/assets/x.json', 'https://other.test/api/x']) {
      const sent = await ask(url);
      expect(sent.url).toBe(url);
      expect(sent.headers.has('Authorization')).toBe(false);
    }
  });

  it('asks to sign in again when the phone cannot open what it kept', async () => {
    phone.failures['SecureStorage.internalGetItem'] = 'key lost';
    expect((await ask('/api/me')).headers.has('Authorization')).toBe(false);
  });
});
