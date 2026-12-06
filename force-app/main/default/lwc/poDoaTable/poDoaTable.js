import { LightningElement, wire } from "lwc";
import getContext from "@salesforce/apex/PoWorkspaceController.getContext";

export default class PoDoaTable extends LightningElement {
    rows;
    users;
    error;
    tierColumns = [
        { label: "Level", fieldName: "level", type: "number", initialWidth: 80 },
        { label: "Tier", fieldName: "label" },
        { label: "From", fieldName: "minAmount", type: "currency", initialWidth: 140 },
        { label: "To", fieldName: "maxLabel", initialWidth: 160 },
        { label: "Approvers holding this level or higher", fieldName: "approvers" }
    ];
    userColumns = [
        { label: "Name", fieldName: "name" },
        { label: "Title", fieldName: "title" },
        { label: "Manager", fieldName: "managerName" },
        { label: "DOA level", fieldName: "doaLevel", type: "number", initialWidth: 110 }
    ];

    @wire(getContext)
    wired({ data, error }) {
        if (data) {
            const fmt = new Intl.NumberFormat(undefined, { style: "currency", currency: "USD" });
            this.users = data.users;
            this.rows = data.tiers.map((t) => ({
                ...t,
                maxLabel: t.maxAmount == null ? "No limit" : fmt.format(t.maxAmount),
                approvers: data.users.filter((u) => u.doaLevel >= t.level).map((u) => u.name).join(", ") || "Nobody"
            }));
        } else if (error) {
            this.error = error?.body?.message || "Could not load the DOA table.";
        }
    }
}
