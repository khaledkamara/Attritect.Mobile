import { Component } from '@angular/core';
import { TestBed } from '@angular/core/testing';
import { Router, provideRouter } from '@angular/router';
import { MobileDock } from './dock';
import { phone } from './fake-phone';
import { overDarkPage } from './system-bars';

@Component({ template: '' })
class Page {}
const item = (link: string) => ({ link, label: 'to ' + link, icon: 'M0 0h1' });

describe('MobileDock', () => {
  const make = async (links: string[]) => {
    TestBed.configureTestingModule({ providers: [provideRouter([{ path: '**', component: Page }])] });
    const f = TestBed.createComponent(MobileDock);
    f.componentRef.setInput('main', item('/book'));
    f.componentRef.setInput('items', links.map(item));
    await f.whenStable();
    return f;
  };

  it('keeps the main page in the middle', async () => {
    const f = await make(['/', '/a', '/b', '/c']);
    expect([...f.nativeElement.querySelectorAll('a')].map((a: HTMLAnchorElement) => a.getAttribute('href'))).toEqual(['/', '/a', '/book', '/b', '/c']);
  });

  it('puts the larger half first', async () => {
    const f = await make(['/', '/a', '/b']);
    expect([...f.nativeElement.querySelectorAll('.side')].map((s: Element) => s.children.length)).toEqual([2, 1]);
  });

  it('marks where the person is, and home only on home', async () => {
    const f = await make(['/', '/a']);
    await TestBed.inject(Router).navigateByUrl('/a/1');
    await f.whenStable();
    expect([...f.nativeElement.querySelectorAll('a.on')].map((a: HTMLAnchorElement) => a.getAttribute('href'))).toEqual(['/a']);
  });
});

describe('overDarkPage', () => {
  it('asks for light icons over a dark page', async () => {
    phone.calls = [];
    await overDarkPage(true);
    await overDarkPage(false);
    expect(phone.called('SystemBars.setStyle')).toEqual([{ style: 'DARK' }, { style: 'LIGHT' }]);
  });
});
