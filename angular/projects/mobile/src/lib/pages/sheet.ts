import { Directive, ElementRef, OnDestroy, OnInit, inject, output } from '@angular/core';

/**
 * A `<dialog>` that is open for as long as it is on the page. The browser keeps the focus inside and gives it back.
 * Escape and the phone's back button only ask to close: the owner decides, so nothing typed is lost.
 */
@Directive({
  selector: 'dialog[mobileSheet]',
  host: { '(cancel)': '$event.preventDefault(); dismissed.emit()', '(close)': 'closed()', '(click)': 'pressed($event)' },
})
export class MobileSheet implements OnInit, OnDestroy {
  private readonly dialog = inject<ElementRef<HTMLDialogElement>>(ElementRef).nativeElement;
  private gone = false;

  readonly dismissed = output<void>();

  ngOnInit(): void { setTimeout(() => { if (!this.gone && !this.dialog.open) this.dialog.showModal(); }); }

  ngOnDestroy(): void { this.gone = true; if (this.dialog.open) this.dialog.close(); }

  /** The browser may close it without asking, when Escape is pressed twice. */
  protected closed(): void { if (!this.gone) this.dismissed.emit(); }

  protected pressed(event: MouseEvent): void { if (event.target === this.dialog) this.dismissed.emit(); }
}
