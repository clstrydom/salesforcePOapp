import { useEffect, useState, type ReactNode } from 'react';
import type { Status } from '@/api/client';

export const money = (n?: number | null) =>
  n == null
    ? '—'
    : n.toLocaleString(undefined, { style: 'currency', currency: 'USD', maximumFractionDigits: 2 });

export const date = (s?: string | null) => (s ? new Date(s.length === 10 ? s + 'T00:00:00' : s).toLocaleDateString() : '—');

const statusTheme: Record<Status, string> = {
  Draft: '',
  Submitted: 'slds-theme_warning',
  Approved: 'slds-theme_success',
  Rejected: 'slds-theme_error',
  Ordered: 'slds-badge_inverse',
  'Partially Received': 'slds-badge_lightest',
  Received: 'slds-theme_success',
  Cancelled: 'slds-badge_lightest',
};

export function StatusBadge({ status }: { status: Status }) {
  return <span className={`slds-badge ${statusTheme[status] ?? ''}`}>{status}</span>;
}

export function Spinner() {
  return (
    <div className="slds-is-relative" style={{ minHeight: '6rem' }}>
      <div role="status" className="slds-spinner slds-spinner_medium slds-spinner_brand">
        <span className="slds-assistive-text">Loading</span>
        <div className="slds-spinner__dot-a" />
        <div className="slds-spinner__dot-b" />
      </div>
    </div>
  );
}

export function ErrorBox({ error }: { error?: string }) {
  if (!error) return null;
  return (
    <div className="slds-notify slds-notify_alert slds-alert_error slds-m-bottom_small" role="alert">
      <h2>{error}</h2>
    </div>
  );
}

export function Card({ title, actions, children }: { title: ReactNode; actions?: ReactNode; children: ReactNode }) {
  return (
    <article className="slds-card slds-m-bottom_medium">
      <div className="slds-card__header slds-grid">
        <header className="slds-media slds-media_center slds-has-flexi-truncate">
          <div className="slds-media__body">
            <h2 className="slds-card__header-title slds-text-heading_small">{title}</h2>
          </div>
          {actions && <div className="slds-no-flex">{actions}</div>}
        </header>
      </div>
      <div className="slds-card__body slds-card__body_inner">{children}</div>
    </article>
  );
}

/** Small hook for "load once, reload on demand" data. */
export function useLoad<T>(fn: () => Promise<T>, deps: unknown[] = []) {
  const [data, setData] = useState<T>();
  const [error, setError] = useState<string>();
  const [loading, setLoading] = useState(true);
  const [tick, setTick] = useState(0);
  useEffect(() => {
    let live = true;
    setLoading(true);
    setError(undefined);
    fn()
      .then((d) => live && setData(d))
      .catch((e) => live && setError(e instanceof Error ? e.message : String(e)))
      .finally(() => live && setLoading(false));
    return () => {
      live = false;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [...deps, tick]);
  return { data, error, loading, reload: () => setTick((t) => t + 1), setData };
}
