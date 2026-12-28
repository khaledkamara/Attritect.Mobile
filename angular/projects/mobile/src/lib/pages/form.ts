import { ChangeDetectionStrategy, Component, ElementRef, inject } from '@angular/core';
import { CrudForm, CrudHijriDate } from '@attritect/pro-ui-angular';
import { MobileLookup } from './lookup';
import { MobileSheet } from './sheet';
import { MOBILE_STYLES } from './styles';
import { mobileText } from './texts';

/** Adding or changing a row on a whole phone screen. What it loads, checks and sends is the web admin's form. */
@Component({
  selector: 'mobile-form',
  imports: [CrudHijriDate, MobileLookup, MobileSheet],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <dialog class="full" mobileSheet (dismissed)="requestClose()" aria-labelledby="am-form-title" [attr.dir]="schema().direction">
      <form class="in" novalidate (submit)="$event.preventDefault(); save()">
        <div class="top"><h2 id="am-form-title">{{ t(id() === null ? 'Add' : 'Edit') }}: {{ schema().itemTitle }}</h2><button class="btn" type="button" (click)="requestClose()">{{ t('Close') }}</button></div>
        @if (loading()) { <p class="muted" role="status">{{ t('Loading') }}</p> }
        @else {
          @for (f of schema().fields; track f.name) {
            @let bad = errorsOf(f.name);
            <div class="field" [class.bad]="bad.length > 0">
              @if (f.input === 'checkbox' && !f.readOnly && !isFixed(f)) {
                <label class="check" [for]="fieldId(f)">{{ f.label }}<input [id]="fieldId(f)" type="checkbox" [checked]="get(f.name) === 'true'" (change)="setBool(f.name, $event)" /></label>
              } @else {
                <label [for]="fieldId(f)">{{ f.label }}{{ f.required ? ' *' : '' }}</label>
                @if (isFixed(f) || f.readOnly) { <input [id]="fieldId(f)" [value]="textOf(f)" disabled /> }
                @else if (f.lookup) {
                  <mobile-lookup [inputId]="fieldId(f)" [label]="f.label" [page]="f.lookup.page" [options]="optionsOf(f)" [value]="get(f.name)" [required]="f.required" [culture]="schema().culture" (valueChange)="setValue(f.name, $event)" />
                } @else if (f.choices) {
                  <select [id]="fieldId(f)" (change)="set(f.name, $event)">
                    @if (!f.required || !get(f.name)) { <option value=""></option> }
                    @for (c of f.choices; track c.value) { <option [value]="choiceValue(c)" [selected]="get(f.name) === choiceValue(c)">{{ c.text }}</option> }
                  </select>
                } @else if (f.input === 'textArea') {
                  <textarea [id]="fieldId(f)" [attr.maxlength]="f.maxLength" [placeholder]="f.placeholder ?? ''" [value]="get(f.name)" (input)="set(f.name, $event)"></textarea>
                } @else if ((f.input === 'date' || f.input === 'dateTime') && schema().calendar === 'umAlQura') {
                  <crud-hijri-date [inputId]="fieldId(f)" [value]="get(f.name)" [withTime]="f.input === 'dateTime'" [required]="f.required" [culture]="schema().culture ?? null" (valueChange)="setValue(f.name, $event)" />
                } @else if (f.input === 'date' || f.input === 'dateTime') {
                  <input [id]="fieldId(f)" [type]="f.input === 'date' ? 'date' : 'datetime-local'" [value]="get(f.name)" (change)="set(f.name, $event)" />
                } @else {
                  <input [id]="fieldId(f)" type="text" [attr.inputmode]="f.type === 'integer' ? 'numeric' : f.input === 'number' ? 'decimal' : null" autocomplete="off" [value]="get(f.name)" [attr.maxlength]="f.maxLength" [placeholder]="f.placeholder ?? ''" (input)="set(f.name, $event)" />
                }
              }
              @for (error of bad; track $index) { <span class="error" role="alert">{{ error }}</span> }
            </div>
          }
          <div class="stick">
            @if (message()) { <p class="alert" role="alert">{{ message() }}</p> }
            @if (confirmClose()) {
              <p role="alert">{{ t('Unsaved changes') }}</p>
              <div class="acts"><button class="btn main" type="button" (click)="confirmClose.set(false)">{{ t('Keep editing') }}</button><button class="btn danger" type="button" (click)="cancelled.emit()">{{ t('Discard') }}</button></div>
            } @else { <div class="acts"><button class="btn main" type="submit" [disabled]="saving()">{{ t('Save') }}</button></div> }
          </div>
        }
      </form>
    </dialog>`,
  styles: [MOBILE_STYLES, `.stick p { margin: 0 0 10px; } @media (max-height: 420px) { .stick { position: static; } }`],
})
export class MobileForm extends CrudForm {
  private readonly host = inject<ElementRef<HTMLElement>>(ElementRef).nativeElement;

  protected override t(key: string): string { return mobileText(key, this.schema().culture, this.options); }

  override async save(): Promise<void> {
    if (this.saving()) return;
    await super.save();
    setTimeout(() => this.host.querySelector<HTMLElement>('.bad :is(input, select, textarea, button)')?.focus());
  }
}
