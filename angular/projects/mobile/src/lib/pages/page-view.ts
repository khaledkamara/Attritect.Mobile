import { ChangeDetectionStrategy, Component, DestroyRef, InjectionToken, computed, inject, signal } from '@angular/core';
import { ColumnSchema, CrudAccessMessage, CrudApi, CrudDeletedRows, CrudFile, CrudHijriDate, CrudHistory, CrudPageView, CrudRow, LookupItem, RowActionSchema, SearchSchema, saveFile } from '@attritect/pro-ui-angular';
import { CardLine, callLink, callsOf, cardLayout, isEmpty } from './card';
import { MobileForm } from './form';
import { MobileLookup } from './lookup';
import { KeptList, OFFLINE_PERSON, OfflineLists, offlineApi, offlineOf } from './offline';
import { MobileSheet } from './sheet';
import { MOBILE_STYLES } from './styles';
import { mobileText } from './texts';

/** What to do with an exported file. A phone app has no downloads: give it `handOverFile` from the main entry point. */
export const SAVE_FILE = new InjectionToken<(file: CrudFile) => unknown>('SAVE_FILE', { providedIn: 'root', factory: () => saveFile });

/**
 * Any engine page on a phone, from the schema of its `[CrudPage]` class: cards, a search, and sheets for the rest.
 * Loading, permissions, sorting and filters are the web admin's page; only what a small screen needs is here.
 */
@Component({
  selector: 'mobile-page-view',
  imports: [CrudAccessMessage, CrudDeletedRows, CrudHijriDate, CrudHistory, MobileForm, MobileLookup, MobileSheet],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    @let s = schema();
    <div class="page" [attr.dir]="s?.direction ?? null">
      @if (!s && accessStatus() !== null) { <crud-access-message [status]="accessStatus()!" /> }
      @else if (!s) { @if (message()) { <p class="alert" role="alert">{{ message() }}</p><button class="btn" type="button" (click)="retry()">{{ t('Try again') }}</button> } @else { <p class="muted" role="status">…</p> } }
      @else {
        <header class="top">
          @if (embedded()) { <h2>{{ s.title }}</h2> } @else { <h1>{{ s.title }}</h1> }
          @if (s.permissions.create && !locked()) { <button class="btn main" type="button" (click)="openForm(null)">{{ t('Add') }}</button> }
        </header>
        @if (kept(); as k) {
          <div class="off" role="status">
            <p><b>{{ t('No connection.') }}</b> {{ t('Last saved') }}: <bdi>{{ show(k.at, moment) }}</bdi>@if (k.total > k.rows.length) { <br />{{ t('Kept') }}: {{ k.rows.length }} / {{ k.total }} }</p>
            <button class="btn" type="button" (click)="retry()">{{ t('Try again') }}</button>
          </div>
        }
        <div class="tools">
          @if (quick(); as q) {
            <input type="search" enterkeyhint="search" autocomplete="off" [attr.aria-label]="t('Search') + ': ' + q.label" [placeholder]="q.label" [value]="filter(q.name)" (input)="type(q.name, $event)" (keydown.enter)="$event.preventDefault(); $any($event.target).blur()" />
          }
          @if (others().length || sortable().length) { <button class="btn" type="button" (click)="filtersOpen.set(true)">{{ t('Filter') }}@if (active()) { <span class="count">{{ active() }}</span> }</button> }
          @if (hasMore()) { <button class="btn" type="button" (click)="moreOpen.set(true)">{{ t('More') }}</button> }
        </div>
        @if (message()) { <p class="alert" role="alert">{{ message() }}</p> }

        <ul class="cards" [attr.aria-label]="s.title">
          @for (row of rows(); track idOf(row)) {
            <li><button class="card" type="button" aria-haspopup="dialog" (click)="look(row)">
              <span class="name"><b>{{ show(row[card().title.name], card().title) || '—' }}</b>@if (badge(row); as b) { <span class="badge">{{ b }}</span> }</span>
              @for (l of lines(row); track l.column.name) { @let c = l.column; <span class="line">@if (l.showLabel || c.type === 'boolean') { <span class="muted">{{ c.title }}</span> } <bdi [attr.dir]="way(row, c)">{{ show(row[c.name], c) }}</bdi></span> }
            </button>@if (callOf(row); as to) { <a class="call" [href]="to" [attr.aria-label]="t('Call') + ': ' + show(row[card().title.name], card().title)"><svg viewBox="0 0 24 24" width="24" height="24" fill="currentColor" aria-hidden="true"><path d="M6.6 10.8a15.1 15.1 0 0 0 6.6 6.6l2.2-2.2a1 1 0 0 1 1-.25 11.4 11.4 0 0 0 3.6.57 1 1 0 0 1 1 1V20a1 1 0 0 1-1 1A17 17 0 0 1 3 4a1 1 0 0 1 1-1h3.5a1 1 0 0 1 1 1c0 1.25.2 2.45.57 3.57a1 1 0 0 1-.25 1z" /></svg></a> }</li>
          }
        </ul>
        @if (loaded() && !rows().length && !message()) { <p class="muted none">{{ t(active() || (quick() && filter(quick()!.name)) ? 'Nothing found.' : 'Nothing here yet.') }}</p> }
        @if (rows().length) { <p class="muted none" aria-live="polite">{{ rows().length }} / {{ total() }}</p> }
        @if (rows().length < total()) { <button class="btn wide" type="button" [disabled]="loadingMore()" (click)="loadMore()">{{ loadingMore() ? t('Loading') : t('Load more') }}</button> }
        <div #sentinel aria-hidden="true"></div>

        @if (opened(); as row) {
          <dialog class="low" mobileSheet (dismissed)="opened.set(null)" aria-labelledby="am-row-title">
            <div class="in">
              <div class="top"><h2 id="am-row-title">{{ show(row[card().title.name], card().title) || s.itemTitle }}</h2><button class="btn" type="button" (click)="opened.set(null)">{{ t('Close') }}</button></div>
              <dl>@for (c of s.columns; track c.name) { @if (c !== card().title && !empty(row, c)) { <div><dt>{{ c.title }}</dt><dd><bdi [attr.dir]="way(row, c)">{{ c.type === 'boolean' ? t(row[c.name] ? 'Yes' : 'No') : show(row[c.name], c) }}</bdi>@if (callTo(row, c.name); as to) { <a class="btn" [href]="to" [attr.aria-label]="t('Call') + ': ' + show(row[c.name], c)">{{ t('Call') }}</a> }</dd></div> } }</dl>
              @if (confirmDelete() === idOf(row)) {
                <p role="alert" class="ask">{{ t('Delete?') }}</p>
                <div class="acts"><button class="btn danger" type="button" [disabled]="busy()" (click)="drop(row)">{{ t('Delete') }}</button><button class="btn" type="button" (click)="confirmDelete.set(null)">{{ t('Cancel') }}</button></div>
              } @else {
                <div class="acts">
                  @for (a of actionsOf(row); track a.id) {
                    @if (a.id === 'edit') { @if (s.permissions.update && !locked()) { <button class="btn main" type="button" (click)="opened.set(null); openForm(idOf(row))">{{ t('Edit') }}</button> } }
                    @else if (a.id === 'delete') { @if (s.permissions.delete && !locked()) { <button class="btn danger" type="button" (click)="confirmDelete.set(idOf(row))">{{ t('Delete') }}</button> } }
                    @else if (a.navigate) { <a class="btn" [href]="link(a, row)" (click)="follow($event, a, row)">{{ a.label }}</a> }
                  }
                  @if (options.showHistory && !kept()) { <button class="btn" type="button" (click)="opened.set(null); openHistory(idOf(row))">{{ t('History') }}</button> }
                </div>
              }
            </div>
          </dialog>
        }

        @if (filtersOpen()) {
          <dialog class="low" mobileSheet (dismissed)="apply()" aria-labelledby="am-filter-title">
            <form class="in" (submit)="$event.preventDefault(); apply()">
              <div class="top"><h2 id="am-filter-title">{{ t('Filter') }}</h2>@if (active()) { <button class="btn" type="button" (click)="clearFilters()">{{ t('Clear') }}</button> }</div>
              @for (f of others(); track f.name) {
                <div class="field">
                  @if (f.op === 'between') {
                    <span class="muted">{{ f.label }}</span>
                    <div class="two">
                      @for (end of ['.from', '.to']; track end) {
                        @if (isHijri(f.input)) { <crud-hijri-date [value]="filter(f.name + end)" [culture]="s.culture ?? null" (valueChange)="setFilterValue(f.name + end, $event)" /> }
                        @else { <input [type]="inputType(f.input)" [attr.aria-label]="f.label + (end === '.from' ? ' ≥' : ' ≤')" [value]="filter(f.name + end)" (change)="setFilter(f.name + end, $event)" /> }
                      }
                    </div>
                  } @else {
                    <label [for]="'am-f-' + f.name">{{ f.label }}</label>
                    @if (f.choices || f.type === 'boolean') {
                      <select [id]="'am-f-' + f.name" (change)="setFilter(f.name, $event)">
                        <option value="">{{ t('All') }}</option>
                        @for (c of f.choices ?? yesNo(); track c.value) { <option [value]="choiceValue(c)" [selected]="filter(f.name) === choiceValue(c)">{{ c.text }}</option> }
                      </select>
                    } @else if (lookupOf(f); as page) {
                      <mobile-lookup [inputId]="'am-f-' + f.name" [label]="f.label" [page]="page" [options]="lists()[f.name] ?? []" [value]="filter(f.name)" [none]="t('All')" [culture]="s.culture" (valueChange)="setFilterValue(f.name, $event)" />
                    } @else if (isHijri(f.input)) { <crud-hijri-date [inputId]="'am-f-' + f.name" [value]="filter(f.name)" [culture]="s.culture ?? null" (valueChange)="setFilterValue(f.name, $event)" /> }
                    @else { <input [id]="'am-f-' + f.name" [type]="inputType(f.input)" [value]="filter(f.name)" (change)="setFilter(f.name, $event)" /> }
                  }
                </div>
              }
              @if (sortable().length) {
                <div class="two">
                  <div class="field"><label for="am-sort">{{ t('Sort by') }}</label><select id="am-sort" (change)="sortField.set($any($event.target).value)">@for (c of sortable(); track c.name) { <option [value]="c.name" [selected]="sortField() === c.name">{{ c.title }}</option> }</select></div>
                  <div class="field"><label for="am-dir">{{ t('Direction') }}</label><select id="am-dir" (change)="descending.set($any($event.target).value === 'desc')"><option value="asc" [selected]="!descending()">{{ t('Ascending') }}</option><option value="desc" [selected]="descending()">{{ t('Descending') }}</option></select></div>
                </div>
              }
              <div class="acts"><button class="btn main" type="submit">{{ t('Search') }}</button></div>
            </form>
          </dialog>
        }

        @if (moreOpen()) {
          <dialog class="low" mobileSheet (dismissed)="moreOpen.set(false)" [attr.aria-label]="t('More')">
            <div class="in">
              @if (options.showImportExport) { <button class="btn" type="button" [disabled]="busy()" (click)="moreOpen.set(false); exportFile('xlsx')">{{ t('Export') }}: {{ t('Excel') }}</button> }
              @if (canSeeDeleted()) { <button class="btn" type="button" (click)="moreOpen.set(false); deletedOpen.set(true)">{{ t('Deleted items') }}</button> }
              <button class="btn" type="button" (click)="moreOpen.set(false)">{{ t('Close') }}</button>
            </div>
          </dialog>
        }

        @if (deletedOpen()) { <dialog class="full" mobileSheet (dismissed)="deletedOpen.set(false)" [attr.aria-label]="t('Deleted items')"><crud-deleted-rows [schema]="s" [filters]="fixedValues()" (changed)="reload()" (closed)="deletedOpen.set(false)" /></dialog> }
        @if (historyOpen()) { <dialog class="full" mobileSheet (dismissed)="historyOpen.set(false)" [attr.aria-label]="t('History')"><crud-history [schema]="s" [rowId]="historyId()" (restored)="historyRestored()" (closed)="historyOpen.set(false)" /></dialog> }
        @if (formOpen()) { <mobile-form [schema]="s" [id]="editId()" [fixedValues]="fixedValues()" (saved)="saved()" (cancelled)="formOpen.set(false)" /> }
      }
    </div>`,
  styles: [MOBILE_STYLES, `
    .page { display: grid; gap: 14px; } h1 { margin: 0; font-size: 1.5rem; line-height: 1.35; }
    .off { display: flex; align-items: center; gap: 12px; padding: 12px 16px; border: 1px solid var(--ae-border); border-radius: var(--ae-radius); font-size: 0.93rem; } .off p { flex: 1; margin: 0; } .off .btn { flex: none; }
    .tools { display: flex; gap: 8px; } .tools:empty { display: none; } .tools input { flex: 1; min-inline-size: 0; box-sizing: border-box; min-height: 48px; padding: 8px 14px; font-size: 1rem; border: 1px solid var(--ae-border); border-radius: var(--ae-radius); background: var(--ae-bg); color: var(--ae-text); } .tools .btn { padding-inline: 14px; flex: none; }
    .count { min-inline-size: 22px; padding-inline: 4px; box-sizing: border-box; border-radius: 11px; background: var(--ae-primary); color: var(--ae-primary-text); font-size: 0.85rem; line-height: 22px; text-align: center; }
    .cards { list-style: none; margin: 0; padding: 0; display: grid; gap: 10px; }
    .cards li { display: flex; align-items: center; background: var(--ae-surface); border-radius: calc(var(--ae-radius) + 4px); }
    .call { flex: none; display: grid; place-items: center; inline-size: 48px; block-size: 48px; margin-inline-end: 8px; border-radius: 50%; color: var(--ae-primary); }
    .card { flex: 1; min-inline-size: 0; display: grid; gap: 4px; padding: 14px 16px; text-align: start; background: none; color: inherit; border: 0; border-radius: calc(var(--ae-radius) + 4px); cursor: pointer; }
    .name { display: flex; justify-content: space-between; align-items: baseline; gap: 10px; font-size: 1.05rem; } .name b { font-weight: 600; overflow-wrap: anywhere; min-inline-size: 0; } .badge { flex: none; font-size: 0.85rem; color: var(--ae-primary); }
    .line { display: flex; gap: 8px; font-size: 0.93rem; } .line .muted { flex: none; } .line bdi { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .none { margin: 0; text-align: center; font-size: 0.93rem; } .wide { inline-size: 100%; } .ask { margin: 0; }
    dl { margin: 0; display: grid; } dl div { display: grid; grid-template-columns: minmax(90px, 1fr) 2fr; gap: 12px; padding: 10px 0; border-block-end: 1px solid var(--ae-border); } dt { color: var(--ae-muted); } dd { margin: 0; overflow-wrap: anywhere; } dd:has(.btn) { display: flex; align-items: center; justify-content: space-between; gap: 8px; margin-block: -6px; } dd .btn { flex: none; padding-inline: 12px; min-height: 44px; }
    .two { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 10px; }`],
})
export class MobilePageView extends CrudPageView {
  private readonly keep = inject(SAVE_FILE);
  private timer?: ReturnType<typeof setTimeout>;
  private running: Promise<void> | null = null;
  private again = false;
  private adding: Promise<void> | null = null;
  private readonly plainApi = inject(CrudApi);
  private readonly offline = new OfflineLists(inject(OFFLINE_PERSON, { optional: true }) ?? (() => null));
  private bringing: Promise<void> | null = null;
  private isStale = false;

  /** The kept list on the screen, or null when the server answered. */
  protected readonly kept = signal<KeptList | null>(null);
  protected readonly locked = computed(() => this.readOnly() || !!this.kept());
  protected readonly moment: ColumnSchema = { name: '', title: '', type: 'dateTime', sortable: false };
  protected override readonly api = offlineApi(this.plainApi, this.offline, kept => this.kept.set(kept), () => this.t('No connection.'));

  /** A phone never turns pages: more rows come as the list is scrolled. */
  protected override readonly scrollMode = computed(() => true);
  protected readonly card = computed(() => cardLayout(this.schema()!));
  protected readonly empty = isEmpty;
  protected readonly loaded = signal(false);
  protected readonly opened = signal<CrudRow | null>(null);
  protected readonly filtersOpen = signal(false);
  protected readonly moreOpen = signal(false);
  protected readonly lists = signal<Record<string, LookupItem[]>>({});

  /** The search that is always on the screen: the page's first text to look in. */
  protected readonly quick = computed(() => this.searchFields().find(f => f.type === 'string' && f.op !== 'between' && !f.choices) ?? null);
  protected readonly others = computed(() => this.searchFields().filter(f => f !== this.quick()));
  protected readonly active = computed(() => this.others().filter(f => ['', '.from', '.to'].some(end => this.filters()[f.name + end]?.trim())).length);
  protected readonly sortable = computed(() => this.schema()?.columns.filter(c => c.sortable) ?? []);
  protected readonly canSeeDeleted = computed(() => { const s = this.schema(); return !!s && s.softDelete && !!(s.permissions.restore || s.permissions.purge); });
  protected readonly hasMore = computed(() => !this.embedded() && !this.kept() && (this.options.showImportExport || this.canSeeDeleted()));

  constructor() {
    super();
    const back = () => { if (this.kept()) void this.retry(); };
    globalThis.addEventListener?.('online', back);
    inject(DestroyRef).onDestroy(() => { clearTimeout(this.timer); globalThis.removeEventListener?.('online', back); });
  }

  protected override t(key: string): string { return mobileText(key, this.schema()?.culture ?? this.options.language, this.options); }

  /** Permissions may have changed meanwhile, so the page opens anew, with the same search. */
  protected async retry(): Promise<void> { await this.running; await this.open(this.pageId(), this.filters()); }

  protected async reload(): Promise<void> { this.isStale = true; await this.load(); }
  protected override async saved(): Promise<void> { this.isStale = true; await super.saved(); }
  override async remove(id: string): Promise<void> { this.isStale = true; await super.remove(id); }
  protected override async historyRestored(): Promise<void> { this.isStale = true; await super.historyRestored(); }

  /** Puts the list on the device, behind the screen: at most every few minutes, and after each change. */
  private async store(): Promise<void> {
    const s = this.schema();
    if (!s || !offlineOf(s) || this.kept() || this.message()) return;
    const [first] = s.defaultSort;
    const isWhole = this.rows().length >= this.total() && !Object.values(this.filters()).some(v => v.trim()) && this.sortField() === (first?.name ?? null) && this.descending() === (first?.dir === 'desc');
    if (isWhole) { this.isStale = false; return this.offline.keep(s, this.rows(), this.total()); }
    if (this.bringing || (!this.isStale && await this.offline.isFresh(s.page))) return;
    this.isStale = false;
    this.bringing = this.offline.bring(this.plainApi, s).finally(() => { this.bringing = null; });
    await this.bringing;
    if (this.isStale) await this.store();
  }

  protected look(row: CrudRow): void { this.confirmDelete.set(null); this.opened.set(row); }
  protected lines(row: CrudRow): CardLine[] { return this.card().lines.filter(({ column: c }) => !isEmpty(row, c) && (c.type !== 'boolean' || row[c.name] === true)).slice(0, this.card().most); }
  protected badge(row: CrudRow): string { const c = this.card().badge; return !c || isEmpty(row, c) ? '' : c.type === 'boolean' ? (row[c.name] === true ? c.title : '') : this.show(row[c.name], c); }
  /** A phone number has no letters to show its direction: its plus sign would end up on the wrong side. A date brings its own marks. */
  protected way(row: CrudRow, c: ColumnSchema): string { return c.type === 'string' && !/\p{L}/u.test(this.show(row[c.name], c)) ? 'ltr' : 'auto'; }
  protected callTo(row: CrudRow, name: string): string | null { return callsOf(this.schema()).includes(name) ? callLink(row[name]) : null; }
  protected callOf(row: CrudRow): string | null { for (const name of callsOf(this.schema())) { const to = callLink(row[name]); if (to) return to; } return null; }
  protected yesNo(): LookupItem[] { return [{ value: 'true', text: this.t('Yes') }, { value: 'false', text: this.t('No') }]; }

  /** A filter on a row of another page: the form knows which page. */
  protected lookupOf(f: SearchSchema): string | null { return this.schema()?.fields.find(x => x.name === f.name)?.lookup?.page ?? null; }

  protected type(name: string, event: Event): void {
    this.setFilter(name, event);
    clearTimeout(this.timer);
    this.timer = setTimeout(() => void this.search(), 350);
  }

  protected async apply(): Promise<void> { this.filtersOpen.set(false); await this.search(); }

  protected async clearFilters(): Promise<void> {
    const kept = this.quick() ? this.filter(this.quick()!.name) : '';
    this.filtersOpen.set(false);
    this.filters.set({ ...this.fixedValues(), ...(kept ? { [this.quick()!.name]: kept } : {}) });
    await this.search();
  }

  protected async drop(row: CrudRow): Promise<void> {
    this.busy.set(true);
    await this.remove(this.idOf(row));
    this.busy.set(false);
    this.opened.set(null);
  }

  /** A link leaves the page, so its sheet goes first. */
  protected override follow(event: Event, action: RowActionSchema, row: CrudRow): void {
    const target = this.link(action, row);
    this.opened.set(null);
    if (!target.startsWith('/') || target.startsWith('//')) return;
    event.preventDefault();
    void this.router.navigateByUrl(target);
  }

  protected override async exportFile(format: string): Promise<void> {
    this.busy.set(true);
    const file = await this.api.export(this.pageId(), format, { page: 1, size: this.size(), sortField: this.sortField(), descending: this.descending(), filters: this.filters() });
    this.busy.set(false);
    if (file.ok) await this.keep(file.value!); else this.message.set(Object.values(file.errors).flat()[0] ?? file.message);
  }

  override async open(page: string, initial: Record<string, string>, fromUrlOnly = false): Promise<void> {
    this.loaded.set(false); this.opened.set(null); this.filtersOpen.set(false); this.moreOpen.set(false); this.lists.set({});
    await super.open(page, initial, fromUrlOnly);
    for (const f of this.others()) {
      const lookup = this.schema()?.fields.find(x => x.name === f.name)?.lookup;
      if (!lookup || f.choices) continue;
      const items = lookup.options ?? (await this.api.lookup(lookup.page, null, 1000)).value ?? [];
      if (this.pageId() === page) this.lists.update(all => ({ ...all, [f.name]: items }));
    }
  }

  /** One at a time: an answer to an earlier search must not replace a later one. */
  override load(): Promise<void> {
    if (this.running) { this.again = true; return this.running; }
    const once = () => super.load();
    this.running = (async () => { do { this.again = false; await once(); } while (this.again); })().finally(() => { this.running = null; this.loaded.set(true); void this.store(); });
    return this.running;
  }

  override loadMore(): Promise<void> {
    if (this.running) return this.running;
    if (this.adding) return this.adding;
    // Rows of the server and of the device don't mix: when the connection goes or comes back in between, the list loads again.
    const was = !!this.kept(), more = super.loadMore();
    return this.adding = more.finally(() => { this.adding = null; if (!!this.kept() !== was) void this.load(); });
  }

  override async search(): Promise<void> { await this.adding; await super.search(); }
}
