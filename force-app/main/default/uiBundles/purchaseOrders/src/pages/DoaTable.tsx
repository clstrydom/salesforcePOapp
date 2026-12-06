import { api } from '@/api/client';
import { Card, ErrorBox, Spinner, money, useLoad } from '@/components/ui';

export default function DoaTable() {
  const { data, error, loading } = useLoad(api.doa);
  if (loading) return <Spinner />;
  return (
    <>
      <ErrorBox error={error} />
      <Card title="Delegation of Authority (DOA) table">
        <table className="slds-table slds-table_cell-buffer slds-table_bordered">
          <thead><tr><th>Level</th><th>Tier</th><th className="slds-text-align_right">From</th><th className="slds-text-align_right">To</th><th>Approvers holding this level or higher</th></tr></thead>
          <tbody>
            {data?.tiers.map((t) => (
              <tr key={t.level}>
                <td>{t.level}</td><td>{t.label}</td>
                <td className="slds-text-align_right">{money(t.minAmount)}</td>
                <td className="slds-text-align_right">{t.maxAmount == null ? 'No limit' : money(t.maxAmount)}</td>
                <td>{data.users.filter((u) => u.doaLevel >= t.level).map((u) => u.name).join(', ') || <span className="slds-text-color_error">Nobody</span>}</td>
              </tr>
            ))}
          </tbody>
        </table>
        <p className="slds-text-body_small slds-text-color_weak slds-m-top_small">
          Admins edit tiers in Setup › Custom Metadata Types › DOA Tier, and each person's level on their user record (DOA Level field).
        </p>
      </Card>
      <Card title="People with approval authority">
        <table className="slds-table slds-table_cell-buffer slds-table_bordered">
          <thead><tr><th>Name</th><th>Title</th><th>Manager</th><th>DOA level</th></tr></thead>
          <tbody>
            {data?.users.map((u) => (
              <tr key={u.id}><td>{u.name}</td><td>{u.title}</td><td>{u.managerName}</td><td>{u.doaLevel}</td></tr>
            ))}
          </tbody>
        </table>
      </Card>
    </>
  );
}
