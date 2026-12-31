import type { CSSProperties } from 'react';
import { NavLink } from 'react-router';

export interface DockItem {
  /** Where it goes. `/` is only current on the home page itself. */
  link: string;
  label: string;
  /** The `d` of a path drawn with a line in a 24 by 24 box. */
  icon: string;
}

export interface MobileDockProps {
  /** The page in the circle. */
  main: DockItem;
  /** The other pages; the first half stands before the circle. */
  items: DockItem[];
  /** What a screen reader calls the bar. */
  label?: string;
}

/**
 * The bar at the bottom of a phone, with the most important page in a raised circle in the middle.
 * Its height is `--dock-height`; the colours are `--dock-bg`, `--dock-line`, `--dock-ink`, `--dock-on`,
 * `--dock-circle`, `--dock-circle-ink` and `--dock-ring`. Styles are in `dock.css`, import it once.
 */
export function MobileDock({ main, items, label = '' }: MobileDockProps) {
  const half = Math.ceil(items.length / 2);
  const sides = [items.slice(0, half), items.slice(half)];

  return (
    <nav className="mobile-dock" aria-label={label} style={{ '--dock-height': '84px' } as CSSProperties}>
      <svg className="shape" width="2400" height="200" viewBox="0 0 2400 200" aria-hidden="true">
        <path className="floor" d="M1130 14H1270V200H1130Z" />
        <path d="M0 14H1140C1154 14 1157 22 1161 32C1168 49 1182 58 1200 58C1218 58 1232 49 1239 32C1243 22 1246 14 1260 14H2400V200H0Z" />
      </svg>
      {sides.map((side, index) => (
        <div className="side" key={index}>
          {side.map((item) => (
            <NavLink key={item.link} to={item.link} end={item.link === '/'} className={({ isActive }) => (isActive ? 'on' : undefined)} aria-current={undefined}>
              <svg viewBox="0 0 24 24" aria-hidden="true"><path d={item.icon} /></svg>
              <span>{item.label}</span>
            </NavLink>
          ))}
          {index === 0 ? (
            <NavLink to={main.link} end={main.link === '/'} className={({ isActive }) => (isActive ? 'mid on' : 'mid')}>
              <i><svg viewBox="0 0 24 24" aria-hidden="true"><path d={main.icon} /></svg></i>
              <span>{main.label}</span>
            </NavLink>
          ) : null}
        </div>
      ))}
    </nav>
  );
}
