import { LightningElement, api } from "lwc";
import { NavigationMixin } from "lightning/navigation";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import getOrder from "@salesforce/apex/PoWorkspaceController.getOrder";
import submitPo from "@salesforce/apex/PoWorkspaceController.submit";
import decide from "@salesforce/apex/PoWorkspaceController.decide";
import setStatus from "@salesforce/apex/PoWorkspaceController.setStatus";

const LINE_COLUMNS = [
    { label: "#", fieldName: "name", initialWidth: 110 },
    { label: "Description", fieldName: "description" },
    { label: "Product", fieldName: "productName" },
    { label: "Qty", fieldName: "quantity", type: "number", initialWidth: 90 },
    { label: "Unit", fieldName: "unitOfMeasure", initialWidth: 90 },
    { label: "Unit price", fieldName: "unitPrice", type: "currency", initialWidth: 130 },
    { label: "Line total", fieldName: "lineTotal", type: "currency", initialWidth: 140 },
    { label: "Received", fieldName: "quantityReceived", type: "number", initialWidth: 100 }
];

const BADGE = {
    Submitted: "badge_warning",
    Approved: "badge_success",
    Received: "badge_success",
    Rejected: "badge_error",
    Ordered: "badge_inverse",
    "Partially Received": "badge_inverse"
};

export default class PoDetail extends NavigationMixin(LightningElement) {
    @api showBack = false;
    po;
    error;
    busy = false;
    comments = "";
    lineColumns = LINE_COLUMNS;
    _recordId;

    @api
    get recordId() {
        return this._recordId;
    }
    set recordId(v) {
        this._recordId = v;
        if (v) this.load();
    }

    async load() {
        try {
            this.po = await getOrder({ poId: this._recordId });
            this.error = undefined;
        } catch (e) {
            this.error = e?.body?.message || e.message;
        }
    }

    get badgeClass() {
        return BADGE[this.po?.status] || "";
    }
    get lineCount() {
        return this.po?.lines?.length || 0;
    }
    get status() {
        return this.po?.status;
    }
    get canSubmit() {
        return this.status === "Draft" || this.status === "Rejected";
    }
    get canOrder() {
        return this.status === "Approved";
    }
    get canReceive() {
        return this.status === "Ordered" || this.status === "Partially Received";
    }
    get canRedraft() {
        return this.status === "Rejected";
    }
    get canCancel() {
        return !["Received", "Cancelled", "Submitted"].includes(this.status);
    }
    get pending() {
        return this.status === "Submitted" && !!this.po?.pendingWorkItemId;
    }
    get fields() {
        const p = this.po;
        return [
            { label: "Total", value: p.totalAmount, isCurrency: true },
            { label: "DOA tier", value: p.doaTier },
            { label: "Required DOA level", value: p.requiredDoaLevel },
            { label: "Approver", value: p.approverName || "None found" },
            { label: "Requested by", value: p.requestedByName },
            { label: "Order date", value: p.orderDate, isDate: !!p.orderDate },
            { label: "Expected delivery", value: p.expectedDeliveryDate, isDate: !!p.expectedDeliveryDate },
            { label: "Submitted", value: p.submittedDate, isDateTime: !!p.submittedDate },
            { label: "Approved", value: p.approvedDate, isDateTime: !!p.approvedDate }
        ].map((f) => ({ ...f, value: f.value ?? "—" }));
    }

    handleBack() {
        this.dispatchEvent(new CustomEvent("back"));
    }
    handleComments(e) {
        this.comments = e.target.value;
    }
    openRecord() {
        this[NavigationMixin.Navigate]({
            type: "standard__recordPage",
            attributes: { recordId: this._recordId, objectApiName: "Purchase_Order__c", actionName: "view" }
        });
    }

    async run(fn, okMsg) {
        this.busy = true;
        this.error = undefined;
        try {
            this.po = await fn();
            this.comments = "";
            this.dispatchEvent(new ShowToastEvent({ title: okMsg, variant: "success" }));
            this.dispatchEvent(new CustomEvent("changed"));
        } catch (e) {
            this.error = e?.body?.message || e.message;
        } finally {
            this.busy = false;
        }
    }

    submit() {
        this.run(() => submitPo({ poId: this._recordId, comments: this.comments }), `${this.po.name} submitted for approval`);
    }
    approve() {
        this.run(() => decide({ poId: this._recordId, approve: true, comments: this.comments }), `${this.po.name} approved`);
    }
    reject() {
        this.run(() => decide({ poId: this._recordId, approve: false, comments: this.comments }), `${this.po.name} rejected`);
    }
    move(e) {
        const s = e.target.dataset.status;
        this.run(() => setStatus({ poId: this._recordId, status: s }), `${this.po.name} set to ${s}`);
    }
}
