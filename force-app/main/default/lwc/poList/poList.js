import { LightningElement, api } from "lwc";
import listOrders from "@salesforce/apex/PoWorkspaceController.listOrders";

const COLUMNS = [
    { label: "PO", fieldName: "name", type: "button", sortable: true,
      typeAttributes: { label: { fieldName: "name" }, name: "open", variant: "base" }, initialWidth: 120 },
    { label: "Supplier", fieldName: "supplierName", sortable: true },
    { label: "Status", fieldName: "status", sortable: true, initialWidth: 150,
      cellAttributes: { iconName: { fieldName: "statusIcon" }, iconPosition: "left" } },
    { label: "Total", fieldName: "totalAmount", type: "currency", sortable: true, initialWidth: 140,
      cellAttributes: { alignment: "right" } },
    { label: "DOA tier", fieldName: "doaTier", sortable: true },
    { label: "Approver", fieldName: "approverName", sortable: true },
    { label: "Requested by", fieldName: "requestedByName", sortable: true },
    { label: "Expected", fieldName: "expectedDeliveryDate", type: "date-local", sortable: true, initialWidth: 120,
      typeAttributes: { month: "short", day: "numeric", year: "numeric" } }
];

const STATUS_ICON = {
    Draft: "utility:edit",
    Submitted: "utility:clock",
    Approved: "utility:success",
    Rejected: "utility:error",
    Ordered: "utility:cart",
    "Partially Received": "utility:routing_offline",
    Received: "utility:check",
    Cancelled: "utility:ban"
};

export default class PoList extends LightningElement {
    @api view = "all";
    columns = COLUMNS;
    rows = [];
    loading = true;
    error;
    sortedBy = "name";
    sortDirection = "desc";
    _refreshKey;

    @api
    get refreshKey() {
        return this._refreshKey;
    }
    set refreshKey(v) {
        const changed = this._refreshKey !== undefined && v !== this._refreshKey;
        this._refreshKey = v;
        if (changed) this.load();
    }

    connectedCallback() {
        this.load();
    }

    async load() {
        this.loading = true;
        this.error = undefined;
        try {
            const data = await listOrders({ view: this.view });
            this.rows = data.map((r) => ({ ...r, statusIcon: STATUS_ICON[r.status] }));
            this.sort();
            this.dispatchEvent(new CustomEvent("loaded", { detail: { count: this.rows.length } }));
        } catch (e) {
            this.error = e?.body?.message || e.message;
        } finally {
            this.loading = false;
        }
    }

    get hasRows() {
        return !this.loading && this.rows.length > 0;
    }
    get isEmpty() {
        return !this.loading && !this.error && this.rows.length === 0;
    }
    get emptyText() {
        return this.view === "toApprove" ? "Nothing is waiting for your approval." : "No purchase orders yet.";
    }

    handleRowAction(e) {
        this.dispatchEvent(new CustomEvent("open", { detail: { id: e.detail.row.id } }));
    }

    handleSort(e) {
        this.sortedBy = e.detail.fieldName;
        this.sortDirection = e.detail.sortDirection;
        this.sort();
    }

    sort() {
        const f = this.sortedBy;
        const dir = this.sortDirection === "asc" ? 1 : -1;
        this.rows = [...this.rows].sort((a, b) => {
            const x = a[f] ?? "";
            const y = b[f] ?? "";
            return (x > y ? 1 : x < y ? -1 : 0) * dir;
        });
    }
}
