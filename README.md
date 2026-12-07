# Salesforce Purchase Order app

SFDX project for a purchase order app with supplier links, line items and
Delegation of Authority (DOA) approvals, with a Lightning Web Component (LWC)
workspace in Salesforce. Built API-first so the iOS app uses the same Apex
REST endpoints.

## What's in it

| Area | Metadata |
| --- | --- |
| Suppliers | `Supplier__c` (unique `Supplier_Code__c` external ID, contact, address, payment terms, active flag) |
| Purchase orders | `Purchase_Order__c` (auto number `PO-000000`, supplier, status lifecycle, roll-up total, DOA tier, approver, `External_Id__c` for idempotent mobile creates) |
| Line items | `PO_Line_Item__c` (master-detail to PO, optional `Product2`, qty, UoM, unit price, line total, qty received) |
| DOA table | `DOA_Tier__mdt` (5 tiers, editable in Setup), `User.DOA_Level__c`, `DOA_Setting__mdt.Default.Allow_Self_Approval__c` |
| Approvals | Approval process `PO_DOA_Approval` routed to `Approver__c`; trigger blocks approval by anyone whose DOA level is too low |
| Apps | `Purchasing` Lightning app. Its first tab, **PO Workspace** (`Purchasing_Workspace`, LWC `poWorkspace`), has PO lists, My Approvals, New PO with searchable supplier/product lookups (`lightning-record-picker`), a PO detail view with approve/reject, and the DOA table. Object tabs, layouts and list views are there too. |
| Access | Permission sets `Purchasing_User` and `Purchasing_Admin` |
| API | Apex REST `/services/apexrest/v1/purchase-orders/*` and `/v1/purchasing/*` (see class headers; suppliers/products take `?q=&limit=` for type-ahead). LWCs call `PoWorkspaceController`, which wraps the same code. |

### DOA tiers (defaults — edit in Setup › Custom Metadata Types › DOA Tier)

| Level | Band |
| --- | --- |
| 1 | 0 – 4,999.99 |
| 2 | 5,000 – 24,999.99 |
| 3 | 25,000 – 49,999.99 |
| 4 | 50,000 – 100,000 |
| 5 | over 100,000 |

A user can approve a PO when `User.DOA_Level__c` ≥ the PO's tier level.
On every save of a Draft/Rejected PO the tier and approver are recalculated:
first manager up the requester's chain with enough DOA, else the active user
with the lowest sufficient level, else (only if self-approval is allowed) the
requester. Approving is enforced in `PurchaseOrderTriggerHandler`, so an admin
or reassigned approver without enough DOA is blocked too.

### Status lifecycle

Draft → Submitted → Approved / Rejected (set only by the approval process) →
Ordered → Partially Received → Received. Rejected can go back to Draft;
anything not yet received can be Cancelled (except while Submitted: recall
first). Line items are editable only while Draft or Rejected.

## Deploy

```bash
# Backend
sf project deploy start --source-dir force-app --target-org <alias> --test-level RunLocalTests
sf org assign permset -n Purchasing_Admin -o <alias>
sf apex run -o <alias> -f scripts/apex/sample-data.apex   # optional sample data, sets your DOA level to 5

```

Requires API 67.0+.

## Assumptions

- Suppliers are a custom object, not Account, to keep the API simple and avoid record-type setup.
- DOA is based on the PO total of line items (no tax/shipping yet) and is single-step: one approver with enough authority.
- `Allow_Self_Approval__c` is **on** because the dev org has one user. Turn it off in production.
- Currency is the org's single currency.
