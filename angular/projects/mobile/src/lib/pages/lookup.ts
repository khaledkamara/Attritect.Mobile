import { ChangeDetectionStrategy, Component, computed, effect, inject, input, output, signal, untracked } from '@angular/core';
import { CRUD_UI_OPTIONS, CrudApi, LookupItem, asText } from '@attritect/pro-ui-angular';
import { MobileSheet } from './sheet';
import { MOBILE_STYLES } from './styles';
import { mobileText } from './texts';

/** From here on the phone's own list is too long to find a name in. */
const SHORT = 12;
/** How many a form asks for: when they all came, the server may have more. */
const ASKED = 1000;

/** Lower case, and without the marks and letter forms that people leave out when they search in Arabic. */
export const plain = (text: string): string => text.normalize('NFKD').replace(/\p{M}|ـ/gu, '').replace(/ة/g, 'ه').replace(/ى/g, 'ي').toLowerCase().trim();

/** Choosing a row of another page: the phone's own list when short, else a sheet with a search. */
@Component({
  selector: 'mobile-lookup',
  imports: [MobileSheet],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    @if (options().length <= short) {
      <select [id]="inputId()" (change)="valueChange.emit($any($event.target).value)">
        <option value="">{{ required() ? '' : (none() ?? t('None')) }}</option>
        @for (o of options(); track o.value) { <option [value]="text(o.value)" [selected]="text(o.value) === value()">{{ o.text }}</option> }
      </select>
    } @else {
      <button class="pick" type="button" [id]="inputId()" aria-haspopup="dialog" [attr.aria-label]="label() + ': ' + (chosen() || none() || t('Choose'))" (click)="query.set(''); open.set(true)">
        <span [class.muted]="!chosen()">{{ chosen() || none() || t('Choose') }}</span><span aria-hidden="true">▾</span>
      </button>
    }
    @if (open()) {
      <dialog class="full" mobileSheet (dismissed)="open.set(false)" [attr.aria-label]="label()">
        <div class="in">
          <div class="top"><h2>{{ label() }}</h2><button class="btn" type="button" (click)="open.set(false)">{{ t('Close') }}</button></div>
          <div class="field"><input type="search" enterkeyhint="search" autocomplete="off" [attr.aria-label]="t('Search')" [placeholder]="t('Search')" [value]="query()" (input)="query.set($any($event.target).value)" (keydown.enter)="$event.preventDefault()" /></div>
          <ul>
            @if (!required() && value()) { <li><button class="pick" type="button" (click)="choose(null)"><span class="muted">{{ (none() ?? t('None')) }}</span></button></li> }
            @for (o of shown(); track o.value) {
              <li><button class="pick" type="button" [attr.aria-pressed]="text(o.value) === value()" (click)="choose(o)"><span>{{ o.text }}</span>@if (text(o.value) === value()) { <span aria-hidden="true">✓</span> }</button></li>
            } @empty { <li class="muted">{{ t('Nothing found.') }}</li> }
          </ul>
        </div>
      </dialog>
    }`,
  styles: [MOBILE_STYLES, `
    select { box-sizing: border-box; inline-size: 100%; min-height: 48px; padding: 8px 12px; font-size: 1rem; border: 1px solid var(--ae-border); border-radius: var(--ae-radius); background: var(--ae-bg); color: var(--ae-text); }
    .pick { inline-size: 100%; min-height: 48px; padding: 8px 12px; display: flex; align-items: center; justify-content: space-between; gap: 10px; text-align: start; background: var(--ae-bg); color: inherit; border: 1px solid var(--ae-border); border-radius: var(--ae-radius); cursor: pointer; }
    ul { list-style: none; margin: 0; padding: 0; } li .pick { border-width: 0 0 1px; border-radius: 0; } li .pick[aria-pressed='true'] { color: var(--ae-primary); font-weight: 600; }`],
})
export class MobileLookup {
  private readonly api = inject(CrudApi);
  private readonly ui = inject(CRUD_UI_OPTIONS);
  protected readonly short = SHORT;
  protected readonly text = asText;

  readonly inputId = input<string>('');
  readonly label = input.required<string>();
  /** The page that the options are rows of. */
  readonly page = input.required<string>();
  readonly options = input.required<LookupItem[]>();
  readonly value = input('');
  readonly required = input(false);
  /** What choosing nothing is called. */
  readonly none = input<string | null>(null);
  readonly culture = input<string | null | undefined>(null);
  readonly valueChange = output<string>();

  protected readonly open = signal(false);
  protected readonly query = signal('');
  private readonly found = signal<LookupItem[] | null>(null);
  private readonly picked = signal<LookupItem | null>(null);

  protected readonly chosen = computed(() => [...this.options(), ...(this.picked() ? [this.picked()!] : [])].find(o => asText(o.value) === this.value())?.text ?? this.value());
  protected readonly shown = computed(() => {
    const words = plain(this.query()).split(/\s+/).filter(Boolean);
    const here = this.options().filter(o => { const name = plain(o.text); return words.every(w => name.includes(w)); }).slice(0, 100);
    return [...here, ...(this.found() ?? []).filter(f => !here.some(h => h.value === f.value))];
  });

  constructor() {
    effect(onCleanup => {
      const query = this.query().trim();
      untracked(() => this.found.set(null));
      if (!query || this.options().length < ASKED) return;
      let stale = false;
      const timer = setTimeout(async () => { const result = await this.api.lookup(this.page(), query, 50); if (!stale) this.found.set(result.value); }, 300);
      onCleanup(() => { stale = true; clearTimeout(timer); });
    });
  }

  protected t(key: string): string { return mobileText(key, this.culture(), this.ui); }

  protected choose(item: LookupItem | null): void { this.picked.set(item); this.valueChange.emit(item ? asText(item.value) : ''); this.open.set(false); }
}
