import { ColumnSchema, CrudRow, PageSchema } from '@attritect/pro-ui-angular';

/** What a row's card shows, worked out from the page's columns: its name, one state, and a few lines. */
export interface CardLayout { title: ColumnSchema; badge: ColumnSchema | null; lines: ColumnSchema[] }

export function cardLayout(schema: Pick<PageSchema, 'columns'>): CardLayout {
  const columns = schema.columns;
  const title = columns.find(c => c.type === 'string' && !c.choices) ?? columns[0];
  const badge = columns.find(c => c !== title && (c.choices || c.type === 'boolean')) ?? null;
  return { title, badge, lines: columns.filter(c => c !== title && c !== badge) };
}

export const isEmpty = (row: CrudRow, column: ColumnSchema): boolean => [null, undefined, ''].includes(row[column.name] as null);
