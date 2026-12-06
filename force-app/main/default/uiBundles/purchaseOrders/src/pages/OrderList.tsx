import { Link } from 'react-router';
import { useState } from 'react';
import { api } from '@/api/client';
import { Card, ErrorBox, Spinner, StatusBadge, date, money, useLoad } from '@/components/ui';

export default function OrderList({ view: fixedView }: { view?: 'toApprove' }) {
  const [view, setView] = useState<'all' | 'mine'>('all');
  const v = fixedView ?? view;
  const { data, error, loading } = useLoad(() => api.listOrders(v), [v]);

  const title = fixedView ? 'Waiting for my approval' : 'Purchase orders';
  const actions = fixedView ? undefined : (
    <div className="slds-button-group" role="group">
      <button className={`slds-button ${view === 'all' ? 'slds-button_brand' : 'slds-button_neutral'}`} onClick={() => setView('all')}>All</button>
      <button className={`slds-button ${view === 'mine' ? 'slds-button_brand' : 'slds-button_neutral'}`} onClick={() => setView('mine')}>Mine</button>
      <Link className="slds-button slds-button_neutral" to="/new">New PO</Link>
    </div>
  );

  return (
    <Card title={title} actions={actions}>
      <ErrorBox error={error} />
      {loading ? (
        <Spinner />
      ) : !data?.length ? (
        <p className="slds-text-color_weak slds-p-vertical_medium">
          {fixedView ? 'Nothing is waiting for your approval.' : 'No purchase orders yet.'}
        </p>
      ) : (
        <table className="slds-table slds-table_cell-buffer slds-table_bordered slds-table_striped">
          <thead>
            <tr className="slds-line-height_reset">
              <th>PO</th><th>Supplier</th><th>Status</th><th className="slds-text-align_right">Total</th>
              <th>DOA tier</th><th>Approver</th><th>Requested by</th><th>Expected</th>
            </tr>
          </thead>
          <tbody>
            {data.map((po) => (
              <tr key={po.id}>
                <td><Link to={`/po/${po.id}`}>{po.name}</Link></td>
                <td>{po.supplierName}</td>
                <td><StatusBadge status={po.status} /></td>
                <td className="slds-text-align_right">{money(po.totalAmount)}</td>
                <td>{po.doaTier ?? '—'}</td>
                <td>{po.approverName ?? <span className="slds-text-color_error">No approver</span>}</td>
                <td>{po.requestedByName}</td>
                <td>{date(po.expectedDeliveryDate)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </Card>
  );
}
