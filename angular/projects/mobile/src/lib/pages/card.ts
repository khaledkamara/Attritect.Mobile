import { ColumnSchema, CrudRow, PageSchema } from '@attritect/pro-ui-angular';

/** What `[MobileCard]` says on the page class. The server's `AddMobilePages()` sends it with the schema. */
export interface CardSchema { title?: string | null; badge?: string | null; lines: { name: string; showLabel: boolean }[] }

export interface CardLine { column: ColumnSchema; showLabel: boolean }

/** What a row's card shows: its name, one state, and a few lines. */
export interface CardLayout { title: ColumnSchema; badge: ColumnSchema | null; lines: CardLine[]; /** The most lines on one card. */ most: number }

/** The class's own card, or one worked out from the columns when the class says nothing. */
export function cardLayout(schema: Pick<PageSchema, 'columns'> & { card?: CardSchema | null }): CardLayout {
  const { columns, card } = schema;
  const named = (name?: string | null) => columns.find(c => c.name === name);
  const firstText = columns.find(c => c.type === 'string' && !c.choices) ?? columns[0];
  if (card) {
    const lines = card.lines.flatMap(l => { const column = named(l.name); return column ? [{ column, showLabel: l.showLabel }] : []; });
    return { title: named(card.title) ?? firstText, badge: named(card.badge) ?? null, lines, most: lines.length };
  }
  const badge = columns.find(c => c !== firstText && (c.choices || c.type === 'boolean')) ?? null;
  return { title: firstText, badge, lines: columns.filter(c => c !== firstText && c !== badge).map(column => ({ column, showLabel: true })), most: 3 };
}

/** The columns that `[CallButton]` marks. */
export const callsOf = (schema: object | null | undefined): string[] => (schema as { calls?: string[] } | null | undefined)?.calls ?? [];

/** An address that starts a call, or null when the text is no number. A number may be written with spaces, dashes, or Arabic digits. */
export function callLink(value: unknown): string | null {
  const text = String(value ?? '').normalize('NFKC').replace(/[٠-٩۰-۹]/g, d => String(d.charCodeAt(0) & 15)).trim();
  if (!/^[\p{Cf}\s]*\+?[\d\s().\-\p{Cf}]+$/u.test(text)) return null;
  const digits = text.replace(/\D/g, '');
  return digits.length < 3 ? null : `tel:${text.includes('+') ? '+' : ''}${digits}`;
}

export const isEmpty = (row: CrudRow, column: ColumnSchema): boolean => [null, undefined, ''].includes(row[column.name] as null);
