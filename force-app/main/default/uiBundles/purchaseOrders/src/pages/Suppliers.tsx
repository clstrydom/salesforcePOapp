import { api } from '@/api/client';
import { Card, ErrorBox, Spinner, useLoad } from '@/components/ui';

export default function Suppliers() {
  const { data, error, loading } = useLoad(api.suppliers);
  return (
    <Card title="Active suppliers">
      <ErrorBox error={error} />
      {loading ? <Spinner /> : (
        <table className="slds-table slds-table_cell-buffer slds-table_bordered slds-table_striped">
          <thead><tr><th>Name</th><th>Code</th><th>Contact</th><th>Email</th><th>Phone</th><th>Location</th><th>Terms</th></tr></thead>
          <tbody>
            {data?.map((s) => (
              <tr key={s.id}>
                <td>{s.name}</td><td>{s.code}</td><td>{s.contactName}</td><td>{s.email}</td><td>{s.phone}</td>
                <td>{[s.city, s.country].filter(Boolean).join(', ')}</td><td>{s.paymentTerms}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
      <p className="slds-text-body_small slds-text-color_weak slds-m-top_small">Add or edit suppliers in the Purchasing app's Suppliers tab.</p>
    </Card>
  );
}
