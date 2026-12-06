import { useState } from 'react';
import { Link, useParams } from 'react-router';
import { api, type PurchaseOrder, type Status } from '@/api/client';
import { Card, ErrorBox, Spinner, StatusBadge, date, money, useLoad } from '@/components/ui';

export default function OrderDetail() {
  const { id = '' } = useParams();
  const { data: po, error, loading, setData } = useLoad(() => api.getOrder(id), [id]);
  const [busy, setBusy] = useState(false);
  const [actionError, setActionError] = useState<string>();
  const [comments, setComments] = useState('');

  async function run(fn: () => Promise<PurchaseOrder>) {
    setBusy(true);
    setActionError(undefined);
    try {
      setData(await fn());
      setComments('');
    } catch (e) {
      setActionError(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(false);
    }
  }

  if (loading && !po) return <Spinner />;
  if (error || !po) return <ErrorBox error={error ?? 'Not found'} />;

  const move = (s: Status) => run(() => api.setStatus(po.id, s));
  const canSubmit = po.status === 'Draft' || po.status === 'Rejected';
  const pending = po.status === 'Submitted' && !!po.pendingWorkItemId;

  const actions = (
    <div className="slds-button-group" role="group">
      {canSubmit && <button className="slds-button slds-button_brand" disabled={busy} onClick={() => run(() => api.submit(po.id, comments))}>Submit for approval</button>}
      {po.status === 'Approved' && <button className="slds-button slds-button_brand" disabled={busy} onClick={() => move('Ordered')}>Mark ordered</button>}
      {(po.status === 'Ordered' || po.status === 'Partially Received') && (
        <>
          <button className="slds-button slds-button_neutral" disabled={busy} onClick={() => move('Partially Received')}>Partially received</button>
          <button className="slds-button slds-button_brand" disabled={busy} onClick={() => move('Received')}>Received</button>
        </>
      )}
      {po.status === 'Rejected' && <button className="slds-button slds-button_neutral" disabled={busy} onClick={() => move('Draft')}>Back to draft</button>}
      {!['Received', 'Cancelled', 'Submitted'].includes(po.status) && (
        <button className="slds-button slds-button_text-destructive" disabled={busy} onClick={() => move('Cancelled')}>Cancel PO</button>
      )}
    </div>
  );

  return (
    <>
      <div className="slds-page-header slds-m-bottom_medium">
        <div className="slds-page-header__row">
          <div className="slds-page-header__col-title">
            <p className="slds-text-body_small"><Link to="/">Purchase orders</Link></p>
            <h1 className="slds-page-header__title">{po.name} · {po.supplierName} <StatusBadge status={po.status} /></h1>
          </div>
          <div className="slds-page-header__col-actions">{actions}</div>
        </div>
      </div>
      <ErrorBox error={actionError} />

      {pending && (
        <Card title="Approval">
          {po.canCurrentUserApprove ? (
            <>
              <p className="slds-m-bottom_small">This PO needs DOA level {po.requiredDoaLevel} ({po.doaTier}). You hold enough authority to approve it.</p>
              <textarea className="slds-textarea slds-m-bottom_small" placeholder="Comments (optional)" value={comments} onChange={(e) => setComments(e.target.value)} />
              <button className="slds-button slds-button_success" disabled={busy} onClick={() => run(() => api.approve(po.id, comments))}>Approve</button>
              <button className="slds-button slds-button_destructive" disabled={busy} onClick={() => run(() => api.reject(po.id, comments))}>Reject</button>
            </>
          ) : (
            <p>Waiting for <strong>{po.approverName}</strong> (needs DOA level {po.requiredDoaLevel}).</p>
          )}
        </Card>
      )}

      <Card title="Details">
        <dl className="slds-grid slds-wrap slds-gutters">
          {[
            ['Total', money(po.totalAmount)],
            ['DOA tier', po.doaTier ?? '—'],
            ['Required DOA level', po.requiredDoaLevel ?? '—'],
            ['Approver', po.approverName ?? 'None found'],
            ['Requested by', po.requestedByName],
            ['Order date', date(po.orderDate)],
            ['Expected delivery', date(po.expectedDeliveryDate)],
            ['Submitted', date(po.submittedDate)],
            ['Approved', date(po.approvedDate)],
          ].map(([k, v]) => (
            <div key={String(k)} className="slds-col slds-size_1-of-3 slds-m-bottom_small">
              <dt className="slds-text-title">{k}</dt>
              <dd>{v}</dd>
            </div>
          ))}
        </dl>
        {po.deliveryAddress && <p><strong>Deliver to:</strong> {po.deliveryAddress}</p>}
        {po.notes && <p><strong>Notes:</strong> {po.notes}</p>}
      </Card>

      <Card title={`Line items (${po.lines?.length ?? 0})`}>
        <table className="slds-table slds-table_cell-buffer slds-table_bordered">
          <thead>
            <tr><th>#</th><th>Description</th><th>Product</th><th className="slds-text-align_right">Qty</th><th>Unit</th><th className="slds-text-align_right">Unit price</th><th className="slds-text-align_right">Line total</th><th className="slds-text-align_right">Received</th></tr>
          </thead>
          <tbody>
            {po.lines?.map((l) => (
              <tr key={l.id}>
                <td>{l.name}</td><td>{l.description}</td><td>{l.productName ?? '—'}</td>
                <td className="slds-text-align_right">{l.quantity}</td><td>{l.unitOfMeasure}</td>
                <td className="slds-text-align_right">{money(l.unitPrice)}</td>
                <td className="slds-text-align_right">{money(l.lineTotal)}</td>
                <td className="slds-text-align_right">{l.quantityReceived ?? 0}</td>
              </tr>
            ))}
          </tbody>
          <tfoot>
            <tr><td colSpan={6} className="slds-text-align_right"><strong>Total</strong></td><td className="slds-text-align_right"><strong>{money(po.totalAmount)}</strong></td><td /></tr>
          </tfoot>
        </table>
      </Card>
    </>
  );
}
