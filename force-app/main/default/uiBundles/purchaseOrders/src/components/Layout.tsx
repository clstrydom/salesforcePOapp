import { NavLink, Outlet } from 'react-router';
import { api } from '@/api/client';
import { useLoad } from './ui';

const links = [
  { to: '/', label: 'Purchase Orders', end: true },
  { to: '/approvals', label: 'My Approvals' },
  { to: '/new', label: 'New PO' },
  { to: '/suppliers', label: 'Suppliers' },
  { to: '/doa', label: 'DOA Table' },
];

const framed = typeof window !== 'undefined' && window.self !== window.top;

export default function Layout() {
  const me = useLoad(api.me);
  return (
    <div className="slds-scope" style={{ minHeight: framed ? undefined : '100vh', background: '#f3f3f3' }}>
      <div className="slds-context-bar">
        {!framed && <div className="slds-context-bar__primary">
          <div className="slds-context-bar__item slds-no-hover">
            <span className="slds-context-bar__label-action slds-context-bar__app-name">
              <span className="slds-truncate">Purchasing</span>
            </span>
          </div>
        </div>}
        <nav className="slds-context-bar__secondary" role="navigation">
          <ul className="slds-grid">
            {links.map((l) => (
              <NavLink key={l.to} to={l.to} end={l.end}>
                {({ isActive }) => (
                  <li className={`slds-context-bar__item ${isActive ? 'slds-is-active' : ''}`}>
                    <span className="slds-context-bar__label-action">
                      <span className="slds-truncate">{l.label}</span>
                    </span>
                  </li>
                )}
              </NavLink>
            ))}
          </ul>
        </nav>
        {me.data && (
          <div className="slds-col_bump-left slds-p-right_medium slds-align-middle slds-text-body_small">
            {me.data.name} · DOA level {me.data.doaLevel || 'none'}
          </div>
        )}
      </div>
      <main className="slds-p-around_medium">
        <Outlet />
      </main>
    </div>
  );
}
