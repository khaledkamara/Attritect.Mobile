import { ChangeDetectionStrategy, Component, computed, inject } from '@angular/core';
import { toSignal } from '@angular/core/rxjs-interop';
import { ActivatedRoute, RouterLink, Routes } from '@angular/router';
import { CrudAccessMessage, CrudAdminPermissions, CrudNav, CrudPageView } from '@attritect/pro-ui-angular';
import { map } from 'rxjs';
import { MobilePageView } from './page-view';
import { MOBILE_STYLES } from './styles';

/** A phone, on its side as well. Asked once per page: turning a tablet must not throw away what is being typed. */
export const isSmallScreen = (): boolean => typeof matchMedia === 'function' && matchMedia('(max-width: 799px), (pointer: coarse) and (max-height: 499px)').matches;

/** The pages that the person may open, as rows to press. */
@Component({
  selector: 'mobile-menu',
  imports: [RouterLink, CrudAccessMessage],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    @if (status() !== null) { <crud-access-message [status]="status()!" /> }
    <nav>@for (group of groups(); track group.name) {
      @if (group.name) { <h2>{{ group.name }}</h2> }
      <ul>@for (page of group.pages; track page.id) { <li><a [routerLink]="[basePath, page.id]">{{ page.title }}</a></li> }</ul>
    }</nav>`,
  styles: [MOBILE_STYLES, `nav { display: grid; gap: 12px; } ul { list-style: none; margin: 0; padding: 0; } a { display: flex; align-items: center; min-height: 52px; color: inherit; text-decoration: none; border-block-end: 1px solid var(--ae-border); font-size: 1.05rem; }`],
})
export class MobileMenu extends CrudNav {}

/** Any page at `/admin/{page}`: cards on a phone, the web admin's table on a wider screen. */
@Component({
  selector: 'adaptive-page',
  imports: [CrudPageView, MobilePageView],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `@if (small) { <mobile-page-view [pageId]="page()" [initialFilters]="filters()" /> } @else { <crud-page-view [pageId]="page()" [initialFilters]="filters()" /> }`,
})
export class AdaptivePage {
  private readonly route = inject(ActivatedRoute);
  protected readonly small = isSmallScreen();
  protected readonly page = toSignal(this.route.paramMap.pipe(map(p => p.get('page') ?? '')), { initialValue: '' });
  /** The address that the page was opened with. Later the page writes its own search there, which must not open it anew under the typing. */
  protected readonly filters = computed(() => {
    this.page();
    const q = this.route.snapshot.queryParamMap;
    return Object.fromEntries(q.keys.filter(k => k.startsWith('f.') && k.length > 2).map(k => [k.slice(2), q.get(k) ?? '']));
  });
}

/** In place of `crudRoutes`: the same addresses, for phones too. */
export const mobileCrudRoutes: Routes = [
  { path: '', component: MobileMenu },
  { path: 'permissions/:roleId', component: CrudAdminPermissions },
  { path: ':page', component: AdaptivePage },
];
