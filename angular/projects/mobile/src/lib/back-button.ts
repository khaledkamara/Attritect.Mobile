import { Location } from '@angular/common';
import { Injectable, NgZone, inject } from '@angular/core';
import { Router } from '@angular/router';
import { App } from '@capacitor/app';
import { MOBILE_OPTIONS } from './options';

/** Android's back button: closes what is open, then goes back, then leaves the app. */
@Injectable({ providedIn: 'root' })
export class BackButton {
  private readonly router = inject(Router);
  private readonly location = inject(Location);
  private readonly zone = inject(NgZone);
  private readonly homes = inject(MOBILE_OPTIONS).homes;

  async start(): Promise<void> {
    await App.addListener('backButton', ({ canGoBack }) => this.zone.run(() => this.press(canGoBack)));
  }

  press(canGoBack: boolean): void {
    const open = [...document.querySelectorAll<HTMLDialogElement>('dialog[open]')].at(-1);
    // As Escape does: a form with something typed in it may refuse.
    if (open) { if (open.dispatchEvent(new Event('cancel', { cancelable: true }))) open.close(); }
    else if (this.homes.includes(this.router.url.split(/[?#]/)[0])) void App.minimizeApp();
    else if (canGoBack) this.location.back();
    else void this.router.navigateByUrl(this.homes[0], { replaceUrl: true });
  }
}
