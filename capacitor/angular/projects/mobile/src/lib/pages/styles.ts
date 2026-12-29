/** Shared by the phone screens. The colors are the web admin's `--ae-*` variables, so one theme serves both. */
export const MOBILE_STYLES = `
  :host { display: block; color: var(--ae-text); font-family: var(--ae-font); }
  button, input, select, textarea { font: inherit; }
  .btn { min-height: 48px; padding: 8px 18px; border: 1px solid var(--ae-border); border-radius: var(--ae-radius); background: var(--ae-bg); color: var(--ae-text); cursor: pointer; text-decoration: none; display: inline-flex; align-items: center; justify-content: center; gap: 8px; }
  .btn.main { background: var(--ae-primary); border-color: var(--ae-primary); color: var(--ae-primary-text); }
  .btn.danger { color: var(--ae-danger); } .btn:disabled { opacity: 0.55; }
  .btn:focus-visible, .card:focus-visible, .pick:focus-visible, input:focus-visible, select:focus-visible, textarea:focus-visible { outline: 3px solid var(--ae-primary); outline-offset: 2px; }
  .muted { color: var(--ae-muted); } .alert { border: 1px solid var(--ae-danger); color: var(--ae-danger); border-radius: var(--ae-radius); padding: 10px 14px; margin: 0; }
  .field { display: grid; gap: 6px; } .field > label { font-size: 0.9rem; color: var(--ae-muted); }
  .field :is(input:not([type='checkbox']), select, textarea) { box-sizing: border-box; inline-size: 100%; min-inline-size: 0; min-height: 48px; padding: 8px 12px; font-size: 1rem; border: 1px solid var(--ae-border); border-radius: var(--ae-radius); background: var(--ae-bg); color: var(--ae-text); }
  .field textarea { min-height: 110px; } .field input:disabled { background: var(--ae-surface); }
  .bad :is(input, select, textarea) { border-color: var(--ae-danger); } .error { color: var(--ae-danger); font-size: 0.9rem; }
  .check { display: flex; align-items: center; justify-content: space-between; gap: 12px; min-height: 48px; } .check input { inline-size: 24px; block-size: 24px; accent-color: var(--ae-primary); }
  dialog { box-sizing: border-box; border: 0; padding: 0; color: var(--ae-text); background: var(--ae-bg); inline-size: 100%; max-inline-size: 600px; font-family: var(--ae-font); overscroll-behavior: contain; }
  dialog::backdrop { background: rgb(0 0 0 / 0.45); }
  .low { margin: auto auto 0; max-block-size: 88dvh; border-start-start-radius: 18px; border-start-end-radius: 18px; }
  .full { border-radius: 0; margin: 0 auto; block-size: 100dvh; max-block-size: none; }
  .in { display: grid; gap: 16px; padding: 18px 18px calc(18px + env(safe-area-inset-bottom, 0px)); } .full .in { padding-block-start: calc(14px + env(safe-area-inset-top, 0px)); }
  .top { display: flex; align-items: center; justify-content: space-between; gap: 12px; } h2 { margin: 0; font-size: 1.25rem; line-height: 1.4; overflow-wrap: anywhere; min-inline-size: 0; }
  .acts { display: flex; flex-wrap: wrap; gap: 10px; } .acts .btn { flex: 1 1 auto; }
  .stick { position: sticky; inset-block-end: 0; background: var(--ae-bg); padding-block: 10px calc(10px + env(safe-area-inset-bottom, 0px)); margin-block-end: calc(-18px - env(safe-area-inset-bottom, 0px)); border-block-start: 1px solid var(--ae-border); }
`;
