import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, TestRequest, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';
import { Router, provideRouter } from '@angular/router';
import { PageSchema, provideCrudUi } from '@attritect/pro-ui-angular';
import { callLink, cardLayout } from './card';
import { plain } from './lookup';
import { MobilePageView } from './page-view';
import { mobileText } from './texts';

const teachers = Array.from({ length: 20 }, (_, i) => ({ value: i + 1, text: i === 6 ? 'أُسامة' : `Teacher ${i + 1}` }));
const schema: PageSchema = {
  schemaVersion: 1, culture: 'en', direction: 'ltr', calendar: 'gregorian', page: 'circles', title: 'Circles', itemTitle: 'Circle', key: 'id',
  permissions: { view: true, create: true, update: true, delete: true }, softDelete: false,
  columns: [
    { name: 'kind', title: 'Kind', type: 'enum', sortable: false, choices: [{ value: 1, text: 'Quran' }] },
    { name: 'name', title: 'Name', type: 'string', sortable: true },
    { name: 'teacher', title: 'Teacher', type: 'string', sortable: true },
    { name: 'open', title: 'Open', type: 'boolean', sortable: false },
    { name: 'on', title: 'On', type: 'date', sortable: false },
  ],
  search: [
    { name: 'name', label: 'Name', op: 'contains', input: 'text', type: 'string' },
    { name: 'teacherId', label: 'Teacher', op: 'eq', input: 'number', type: 'integer' },
  ],
  fields: [
    { name: 'name', label: 'Name', input: 'text', type: 'string', required: true, unique: false },
    { name: 'teacherId', label: 'Teacher', input: 'select', type: 'integer', required: true, unique: false, lookup: { page: 'teachers', options: teachers } },
    { name: 'open', label: 'Open', input: 'checkbox', type: 'boolean', required: false, unique: false },
  ],
  rowActions: [{ id: 'edit' }, { id: 'delete' }, { id: 'file', label: 'Open circle', navigate: '/circles/{id}' }], defaultSort: [{ name: 'name', dir: 'asc' }], children: [],
};
const rows = [{ id: 1, name: 'A', kind: 1, teacher: '+20100', open: true, on: '2026-12-28' }, { id: 2, name: 'B', kind: 1, teacher: null, open: false }];
const wait = (ms = 10) => new Promise(resolve => setTimeout(resolve, ms));

beforeEach(() => {
  // jsdom has no modal dialogs.
  HTMLDialogElement.prototype.showModal = function () { this.setAttribute('open', ''); };
  HTMLDialogElement.prototype.close = function () { this.removeAttribute('open'); };
});

async function mount(change: Partial<PageSchema> = {}) {
  TestBed.configureTestingModule({ providers: [provideHttpClient(), provideHttpClientTesting(), provideRouter([{ path: '**', children: [] }]), provideCrudUi({ pageSize: 2 })] });
  const http = TestBed.inject(HttpTestingController);
  const fixture = TestBed.createComponent(MobilePageView);
  const el = fixture.nativeElement as HTMLElement;
  const settle = async (ms?: number) => { await wait(ms); fixture.detectChanges(); await wait(); };
  const button = (text: string) => [...el.querySelectorAll<HTMLElement>('button, a')].filter(b => b.textContent!.trim() === text).at(-1)!;
  const list = () => http.expectOne(r => r.method === 'GET' && r.url.startsWith('/api/crud/circles?'));
  const give = async (request: TestRequest, items: unknown[] = rows, total = 5) => { request.flush({ items, total }); await settle(); };
  fixture.componentRef.setInput('pageId', 'circles');
  fixture.detectChanges();
  await wait();
  http.expectOne('/api/crud/circles/schema').flush({ ...schema, ...change });
  await settle();
  await give(list());
  return { http, el, settle, button, list, give };
}

describe('MobilePageView', () => {
  it('draws each row as a card: its name, its state and the rest', async () => {
    const { el } = await mount();
    const cards = [...el.querySelectorAll('.card')];
    expect(cards.map(c => c.querySelector('b')!.textContent)).toEqual(['A', 'B']);
    expect(cards.map(c => c.querySelector('.badge')!.textContent)).toEqual(['Quran', 'Quran']);
    expect(cards.map(c => c.querySelectorAll('.line').length)).toEqual([3, 0]);
    expect([...cards[0].querySelectorAll('.line bdi')].map(b => b.getAttribute('dir'))).toEqual(['ltr', 'auto', 'auto']);
  });

  it('draws the card that the class asks for', async () => {
    const card = { title: 'teacher', badge: null, lines: [{ name: 'name', showLabel: false }, { name: 'open', showLabel: false }, { name: 'on', showLabel: true }, { name: 'kind', showLabel: true }] };
    const { el } = await mount({ card } as Partial<PageSchema>);
    const first = el.querySelector('.card')!;
    expect(first.querySelector('b')!.textContent).toBe('+20100');
    expect(first.querySelector('.badge')).toBeNull();
    expect([...first.querySelectorAll('.line')].map(l => l.querySelector('.muted')?.textContent ?? '')).toEqual(['', 'Open', 'On', 'Kind']);
  });

  it('calls the number of a row that has one', async () => {
    const { el, settle } = await mount({ calls: ['teacher'] } as Partial<PageSchema>);
    expect([...el.querySelectorAll('.cards li')].map(li => li.querySelector('.call')?.getAttribute('href') ?? null)).toEqual(['tel:+20100', null]);
    expect(el.querySelector('.call')!.getAttribute('aria-label')).toBe('Call: A');
    el.querySelector<HTMLElement>('.card')!.click(); await settle();
    expect([...el.querySelectorAll('dd a')].map(a => a.getAttribute('href'))).toEqual(['tel:+20100']);
  });

  it('adds the next rows under the ones that are there', async () => {
    const { el, button, list, give } = await mount();
    button('Load more').click();
    await wait();
    const next = list();
    expect(next.request.url).toContain('page=2&size=2');
    await give(next, [{ id: 3, name: 'C' }], 3);
    expect(el.querySelectorAll('.card')).toHaveLength(3);
    expect(button('Load more')).toBeUndefined();
  });

  it('searches when the typing stops, and an answer to an earlier search never wins', async () => {
    const { el, settle, list, give } = await mount();
    const box = el.querySelector<HTMLInputElement>('.tools input')!;
    const type = (text: string) => { box.value = text; box.dispatchEvent(new Event('input')); };
    type('x'); type('xy');
    await settle(400);
    const first = list();
    expect(first.request.url).toContain('f.name=xy');
    type('xyz');
    await settle(400);
    await give(first, [{ id: 8, name: 'Old' }], 1);
    const second = list();
    expect(second.request.url).toContain('f.name=xyz');
    await give(second, [{ id: 9, name: 'New' }], 1);
    expect(el.querySelector('.card b')!.textContent).toBe('New');
  });

  it('filters by a row of another page, chosen by name', async () => {
    const { el, settle, button, list, give } = await mount();
    button('Filter').click(); await settle();
    el.querySelector<HTMLElement>('#am-f-teacherId')!.click(); await settle();
    const box = el.querySelector<HTMLInputElement>('mobile-lookup input[type=search]')!;
    box.value = 'اسامه'; box.dispatchEvent(new Event('input')); await settle();
    const found = el.querySelectorAll<HTMLElement>('mobile-lookup li button');
    expect([...found].map(f => f.textContent!.trim())).toEqual(['أُسامة']);
    found[0].click(); await settle();
    button('Search').click(); await settle();
    const request = list();
    expect(request.request.url).toContain('f.teacherId=7');
    await give(request);
    expect(el.querySelector('.count')!.textContent).toBe('1');
  });

  it('shows a row, opens its page inside the app, and deletes only after asking', async () => {
    const { http, el, settle, button, list, give } = await mount();
    const router = vi.spyOn(TestBed.inject(Router), 'navigateByUrl');
    const card = () => el.querySelector<HTMLElement>('.card')!;
    card().click(); await settle();
    expect(el.querySelector('dl')!.textContent).toContain('Yes');
    button('Open circle').click(); await settle();
    expect(router).toHaveBeenCalledWith('/circles/1');
    expect(el.querySelector('dialog')).toBeNull();

    card().click(); await settle();
    button('Delete').click(); await settle();
    http.expectNone(r => r.method === 'DELETE');
    button('Delete').click(); await settle();
    http.expectOne(r => r.method === 'DELETE' && r.url === '/api/crud/circles/1').flush(null); await settle();
    await give(list(), [rows[1]], 1);
    expect(el.querySelector('dialog')).toBeNull();
    expect(el.querySelectorAll('.card')).toHaveLength(1);
  });

  it('sends what the web form sends, shows the server\'s answer beside the field, and keeps what was typed', async () => {
    const { http, el, settle, button, list, give } = await mount();
    button('Add').click(); await settle();
    const name = el.querySelector<HTMLInputElement>('#ae-circles-name')!;
    name.value = 'New'; name.dispatchEvent(new Event('input')); await settle();

    // The phone's back button asks a dialog to close with this event.
    expect(el.querySelector('dialog')!.dispatchEvent(new Event('cancel', { cancelable: true }))).toBe(false);
    await settle();
    expect(el.querySelector('dialog')!.textContent).toContain('unsaved changes');
    button('Keep editing').click(); await settle();

    button('Save').click(); await settle();
    const sent = http.expectOne(r => r.method === 'POST');
    expect(sent.request.body).toEqual({ name: 'New', teacherId: null, open: null });
    sent.flush({ title: 'Invalid', errors: { TeacherId: ['Choose a teacher.'] } }, { status: 400, statusText: 'Bad Request' }); await settle();
    expect(el.querySelector('.bad .error')!.textContent).toBe('Choose a teacher.');
    expect(document.activeElement?.id).toBe('ae-circles-teacherId');

    button('Save').click(); await settle();
    http.expectOne(r => r.method === 'POST').flush({ id: 4 }); await settle();
    await give(list());
    expect(el.querySelector('dialog')).toBeNull();
  });

  it('offers nothing that the person may not do', async () => {
    const { el, settle, button } = await mount({ permissions: { view: true, create: false, update: false, delete: false } });
    expect(button('Add')).toBeUndefined();
    el.querySelector<HTMLElement>('.card')!.click(); await settle();
    expect([...el.querySelectorAll('dialog .acts > *')].map(b => b.textContent!.trim())).toEqual(['Open circle']);
  });
});

it('a page without a text column still has cards', () => {
  const number = { name: 'n', title: 'N', type: 'integer', sortable: false };
  expect(cardLayout({ columns: [number] })).toMatchObject({ title: number, badge: null, lines: [] });
});

it('only a number can be called', () => {
  expect(['+20 100-000 (0001)', '٠١٠٠٠٠٠', '16000', 'none', '12', '', null, 'javascript:123', '*123#'].map(callLink)).toEqual(['tel:+201000000001', 'tel:0100000', 'tel:16000', null, null, null, null, null, null]);
});

it('a column of the card that this person may not see is left out', () => {
  const layout = cardLayout({ columns: schema.columns, card: { title: 'secret', badge: 'secret', lines: [{ name: 'secret', showLabel: true }, { name: 'on', showLabel: true }] } });
  expect([layout.title.name, layout.badge, layout.lines.map(l => l.column.name)]).toEqual(['name', null, ['on']]);
});

it('searching in Arabic forgives marks and letter forms', () => expect(plain('أُسامَة على')).toBe(plain('اسامه علي')));

it('an app can change any text', () => {
  expect(mobileText('Filter', 'ar-SA')).toBe('تصفية');
  expect(mobileText('Filter', 'ar-SA', { texts: { ar: { Filter: 'فرز' } } })).toBe('فرز');
});
