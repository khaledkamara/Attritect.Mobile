import { Component, computed, input } from '@angular/core';
import { RouterLink, RouterLinkActive } from '@angular/router';

export interface DockItem {
  /** Where it goes. `/` is only current on the home page itself. */
  link: string;
  label: string;
  /** The `d` of a path drawn with a line in a 24 by 24 box. */
  icon: string;
}

/**
 * The bar at the bottom of a phone, with the most important page in a raised circle in the middle.
 * Its height is `--dock-height`; the colours are `--dock-bg`, `--dock-line`, `--dock-ink`, `--dock-on`,
 * `--dock-circle`, `--dock-circle-ink` and `--dock-ring`.
 */
@Component({
  selector: 'mobile-dock',
  imports: [RouterLink, RouterLinkActive],
  template: `
    <nav [attr.aria-label]="label()">
      <svg class="shape" width="2400" height="200" viewBox="0 0 2400 200" aria-hidden="true">
        <path class="floor" d="M1130 14H1270V200H1130Z" />
        <path d="M0 14H1140C1154 14 1157 22 1161 32C1168 49 1182 58 1200 58C1218 58 1232 49 1239 32C1243 22 1246 14 1260 14H2400V200H0Z" />
      </svg>
      @for (side of sides(); track $index) {
        <div class="side">
          @for (i of side; track i.link) {
            <a [routerLink]="i.link" routerLinkActive="on" ariaCurrentWhenActive="page" [routerLinkActiveOptions]="{ exact: i.link === '/' }">
              <svg viewBox="0 0 24 24" aria-hidden="true"><path [attr.d]="i.icon" /></svg><span>{{ i.label }}</span>
            </a>
          }
        </div>
        @if ($first) {
          <a class="mid" [routerLink]="main().link" routerLinkActive="on" ariaCurrentWhenActive="page">
            <i><svg viewBox="0 0 24 24" aria-hidden="true"><path [attr.d]="main().icon" /></svg></i><span>{{ main().label }}</span>
          </a>
        }
      }
    </nav>
  `,
  styles: `
    :host { --dock-height: 84px; display: block; position: fixed; inset: auto 0 0; z-index: 10; pointer-events: none; }
    nav { position: relative; display: flex; block-size: calc(var(--dock-height) + env(safe-area-inset-bottom, 0px)); padding: 14px 6px env(safe-area-inset-bottom, 0px); overflow-x: clip; overflow-y: visible; }
    svg { fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linecap: round; stroke-linejoin: round; }
    .shape { position: absolute; inset-block-start: 0; left: calc(50% - 1200px); filter: drop-shadow(0 -2px 7px rgb(13 74 77 / 0.16)); }
    .shape path { fill: var(--dock-bg, #fff); stroke: var(--dock-line, #cfdfdc); stroke-width: 1; pointer-events: auto; }
    .shape .floor { stroke: none; }
    .side { position: relative; flex: 1 1 0; display: flex; }
    a { position: relative; pointer-events: auto; color: var(--dock-ink, #47615f); text-decoration: none; display: grid; justify-items: center; align-content: end; gap: 1px; padding-block-end: 9px; font-size: 0.8rem; line-height: 1.5; -webkit-tap-highlight-color: transparent; }
    .side a { flex: 1 1 0; } a svg { inline-size: 23px; block-size: 23px; } a.on { color: var(--dock-on, #00746e); font-weight: 600; }
    .mid { flex: 0 0 96px; color: var(--dock-on, #00746e); font-weight: 600; font-size: 0.88rem; padding-block-end: 7px; }
    .mid i { position: absolute; inset-block-start: -38px; left: calc(50% - 34px); inline-size: 68px; block-size: 68px; border-radius: 50%; display: grid; place-content: center; background: var(--dock-circle, #00746e); color: var(--dock-circle-ink, #fff); box-shadow: 0 5px 14px rgb(13 74 77 / 0.32); outline: 2px solid var(--dock-ring, #f0b429); outline-offset: -6px; }
    .mid svg { inline-size: 34px; block-size: 34px; } .mid:active i { transform: scale(0.95); }
    a:focus-visible { outline: 3px solid var(--dock-ring, #f0b429); outline-offset: -3px; border-radius: 12px; }
  `,
})
export class MobileDock {
  /** The page in the circle. */
  readonly main = input.required<DockItem>();
  /** The other pages; the first half stands before the circle. */
  readonly items = input.required<DockItem[]>();
  /** What a screen reader calls the bar. */
  readonly label = input('');
  protected readonly sides = computed(() => { const all = this.items(), half = Math.ceil(all.length / 2); return [all.slice(0, half), all.slice(half)]; });
}
