import { useMemo, useState, type FormEvent } from 'react';
import { useNavigate } from 'react-router';
import { api, tierFor, type Line } from '@/api/client';
import { Card, ErrorBox, Spinner, money, useLoad } from '@/components/ui';

const UOMS = ['Each', 'Box', 'Hour', 'Day', 'Kg', 'Litre', 'Metre'];
const blank = (): Line => ({ description: '', quantity: 1, unitPrice: 0, unitOfMeasure: 'Each', productId: null });

export default function NewOrder() {
  const nav = useNavigate();
  const ref = useLoad(() => Promise.all([api.suppliers(), api.products(), api.doa()]));
  const [supplierId, setSupplierId] = useState('');
  const [expected, setExpected] = useState('');
  const [address, setAddress] = useState('');
  const [notes, setNotes] = useState('');
  const [lines, setLines] = useState<Line[]>([blank()]);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string>();
  const [externalId] = useState(() => crypto.randomUUID());

  const total = useMemo(() => lines.reduce((s, l) => s + (l.quantity || 0) * (l.unitPrice || 0), 0), [lines]);
  if (ref.loading) return <Spinner />;
  if (ref.error || !ref.data) return <ErrorBox error={ref.error} />;
  const [suppliers, products, doa] = ref.data;
  const tier = tierFor(doa.tiers, total);
  const approvers = doa.users.filter((u) => tier && u.doaLevel >= tier.level);

  const update = (i: number, patch: Partial<Line>) =>
    setLines((ls) => ls.map((l, j) => (j === i ? { ...l, ...patch } : l)));

  const pickProduct = (i: number, id: string) => {
    const p = products.find((x) => x.id === id);
    update(i, p ? { productId: p.id, description: p.name, unitPrice: p.unitPrice ?? 0 } : { productId: null });
  };

  async function save(e: FormEvent, submit: boolean) {
    e.preventDefault();
    setError(undefined);
    if (!supplierId) return setError('Choose a supplier.');
    if (!lines.length) return setError('Add at least one line.');
    setSaving(true);
    try {
      const po = await api.createOrder({
        supplierId,
        externalId,
        expectedDeliveryDate: expected || undefined,
        deliveryAddress: address || undefined,
        notes: notes || undefined,
        submitForApproval: submit,
        lines: lines.map((l) => ({ ...l, productId: l.productId || undefined })),
      });
      nav(`/po/${po.id}`);
    } catch (err) {
      setError(err instanceof Error ? err.message : String(err));
      setSaving(false);
    }
  }

  return (
    <form onSubmit={(e) => save(e, false)}>
      <Card title="New purchase order">
        <ErrorBox error={error} />
        <div className="slds-grid slds-gutters slds-wrap">
          <div className="slds-col slds-size_1-of-2 slds-form-element slds-m-bottom_small">
            <label className="slds-form-element__label" htmlFor="sup"><abbr className="slds-required">*</abbr>Supplier</label>
            <div className="slds-select_container">
              <select id="sup" className="slds-select" value={supplierId} onChange={(e) => setSupplierId(e.target.value)}>
                <option value="">Select a supplier…</option>
                {suppliers.map((s) => <option key={s.id} value={s.id}>{s.name}{s.code ? ` (${s.code})` : ''}</option>)}
              </select>
            </div>
          </div>
          <div className="slds-col slds-size_1-of-2 slds-form-element slds-m-bottom_small">
            <label className="slds-form-element__label" htmlFor="exp">Expected delivery</label>
            <input id="exp" type="date" className="slds-input" value={expected} onChange={(e) => setExpected(e.target.value)} />
          </div>
          <div className="slds-col slds-size_1-of-2 slds-form-element">
            <label className="slds-form-element__label" htmlFor="addr">Delivery address</label>
            <textarea id="addr" className="slds-textarea" value={address} onChange={(e) => setAddress(e.target.value)} />
          </div>
          <div className="slds-col slds-size_1-of-2 slds-form-element">
            <label className="slds-form-element__label" htmlFor="notes">Notes</label>
            <textarea id="notes" className="slds-textarea" value={notes} onChange={(e) => setNotes(e.target.value)} />
          </div>
        </div>
      </Card>

      <Card title="Line items" actions={<button type="button" className="slds-button slds-button_neutral" onClick={() => setLines((l) => [...l, blank()])}>Add line</button>}>
        <table className="slds-table slds-table_cell-buffer slds-table_bordered">
          <thead>
            <tr><th style={{ width: '22%' }}>Product (optional)</th><th>Description</th><th style={{ width: '9%' }}>Qty</th><th style={{ width: '10%' }}>Unit</th><th style={{ width: '13%' }}>Unit price</th><th className="slds-text-align_right" style={{ width: '12%' }}>Line total</th><th /></tr>
          </thead>
          <tbody>
            {lines.map((l, i) => (
              <tr key={i}>
                <td>
                  <div className="slds-select_container">
                    <select className="slds-select" value={l.productId ?? ''} onChange={(e) => pickProduct(i, e.target.value)}>
                      <option value="">—</option>
                      {products.map((p) => <option key={p.id} value={p.id}>{p.name}</option>)}
                    </select>
                  </div>
                </td>
                <td><input className="slds-input" value={l.description ?? ''} onChange={(e) => update(i, { description: e.target.value })} /></td>
                <td><input className="slds-input" type="number" min="0.01" step="0.01" value={l.quantity ?? ''} onChange={(e) => update(i, { quantity: parseFloat(e.target.value) || 0 })} /></td>
                <td>
                  <div className="slds-select_container">
                    <select className="slds-select" value={l.unitOfMeasure} onChange={(e) => update(i, { unitOfMeasure: e.target.value })}>
                      {UOMS.map((u) => <option key={u}>{u}</option>)}
                    </select>
                  </div>
                </td>
                <td><input className="slds-input" type="number" min="0" step="0.01" value={l.unitPrice ?? ''} onChange={(e) => update(i, { unitPrice: parseFloat(e.target.value) || 0 })} /></td>
                <td className="slds-text-align_right">{money((l.quantity || 0) * (l.unitPrice || 0))}</td>
                <td><button type="button" className="slds-button slds-button_text-destructive" disabled={lines.length === 1} onClick={() => setLines((ls) => ls.filter((_, j) => j !== i))}>Remove</button></td>
              </tr>
            ))}
          </tbody>
        </table>
        <div className="slds-grid slds-grid_align-spread slds-m-top_medium">
          <div className="slds-box slds-box_x-small slds-theme_shade" style={{ maxWidth: '60%' }}>
            <p><strong>DOA:</strong> {tier ? tier.label : 'No tier'} — needs approver at level {tier?.level ?? '?'} or above.</p>
            <p className="slds-text-body_small slds-text-color_weak">
              {approvers.length
                ? `Eligible approvers: ${approvers.map((u) => `${u.name} (L${u.doaLevel})`).join(', ')}`
                : 'Nobody currently holds this DOA level, so this PO cannot be approved yet.'}
            </p>
          </div>
          <div className="slds-text-heading_medium">Total {money(total)}</div>
        </div>
        <div className="slds-m-top_medium slds-text-align_right">
          <button type="submit" className="slds-button slds-button_neutral" disabled={saving}>Save as draft</button>
          <button type="button" className="slds-button slds-button_brand" disabled={saving} onClick={(e) => save(e as unknown as FormEvent, true)}>Save and submit for approval</button>
        </div>
      </Card>
    </form>
  );
}
