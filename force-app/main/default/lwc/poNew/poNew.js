import { LightningElement, wire } from "lwc";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import getContext from "@salesforce/apex/PoWorkspaceController.getContext";
import getProduct from "@salesforce/apex/PoWorkspaceController.getProduct";
import createOrder from "@salesforce/apex/PoWorkspaceController.createOrder";

const UOMS = ["Each", "Box", "Hour", "Day", "Kg", "Litre", "Metre"];
let seq = 0;
const newLine = () => ({ key: `l${++seq}`, productId: null, description: "", quantity: 1, unitOfMeasure: "Each", unitPrice: 0 });

export default class PoNew extends LightningElement {
    supplierId = null;
    expected;
    address;
    notes;
    lines = [this.withTotal(newLine())];
    saving = false;
    error;
    ctx;
    externalId = crypto.randomUUID ? crypto.randomUUID() : `${Date.now()}-${Math.random()}`;

    uomOptions = UOMS.map((u) => ({ label: u, value: u }));

    // lightning-record-picker allows one additional field for display and one for matching.
    supplierDisplay = { primaryField: "Name", additionalFields: ["Supplier_Code__c"] };
    supplierMatching = { primaryField: { fieldPath: "Name" }, additionalFields: [{ fieldPath: "Supplier_Code__c" }] };
    supplierFilter = { criteria: [{ fieldPath: "Active__c", operator: "eq", value: true }] };

    productDisplay = { primaryField: "Name", additionalFields: ["ProductCode"] };
    productMatching = { primaryField: { fieldPath: "Name" }, additionalFields: [{ fieldPath: "ProductCode" }] };
    productFilter = { criteria: [{ fieldPath: "IsActive", operator: "eq", value: true }] };

    @wire(getContext)
    wiredCtx({ data }) {
        if (data) this.ctx = data;
    }

    withTotal(l) {
        return { ...l, total: (Number(l.quantity) || 0) * (Number(l.unitPrice) || 0) };
    }

    get singleLine() {
        return this.lines.length === 1;
    }
    get total() {
        return this.lines.reduce((s, l) => s + l.total, 0);
    }
    get tier() {
        const tiers = this.ctx?.tiers || [];
        const a = this.total;
        return tiers.find((t) => a >= (t.minAmount || 0) && (t.maxAmount == null || a <= t.maxAmount));
    }
    get tierLabel() {
        return this.tier ? this.tier.label : "No DOA tier";
    }
    get eligible() {
        const t = this.tier;
        return t ? (this.ctx?.users || []).filter((u) => u.doaLevel >= t.level) : [];
    }
    get approverText() {
        if (!this.tier) return "";
        const names = this.eligible.map((u) => `${u.name} (L${u.doaLevel})`).join(", ");
        return names ? `needs DOA level ${this.tier.level}+ · eligible: ${names}` : `nobody holds DOA level ${this.tier.level} yet`;
    }
    get doaClass() {
        return `doa ${this.eligible.length ? "doa_ok" : "doa_warn"}`;
    }

    handleSupplier(e) {
        this.supplierId = e.detail.recordId;
    }
    handleExpected(e) {
        this.expected = e.target.value;
    }
    handleAddress(e) {
        this.address = e.target.value;
    }
    handleNotes(e) {
        this.notes = e.target.value;
    }

    patch(key, changes) {
        this.lines = this.lines.map((l) => (l.key === key ? this.withTotal({ ...l, ...changes }) : l));
    }

    handleField(e) {
        const { key, field } = e.target.dataset;
        let v = e.detail.value;
        if (field === "quantity" || field === "unitPrice") v = v === "" || v == null ? null : Number(v);
        this.patch(key, { [field]: v });
    }

    async handleProduct(e) {
        const key = e.target.dataset.key;
        const id = e.detail.recordId;
        this.patch(key, { productId: id });
        if (!id) return;
        try {
            const p = await getProduct({ productId: id });
            if (p) {
                this.patch(key, { description: p.name, unitPrice: p.unitPrice ?? 0 });
            }
        } catch (err) {
            // keep the line; user can type a price
        }
    }

    addLine() {
        this.lines = [...this.lines, this.withTotal(newLine())];
    }
    removeLine(e) {
        const key = e.currentTarget.dataset.key;
        this.lines = this.lines.filter((l) => l.key !== key);
    }

    saveDraft() {
        this.save(false);
    }
    saveSubmit() {
        this.save(true);
    }

    validate() {
        const inputs = [...this.template.querySelectorAll("lightning-input, lightning-combobox, lightning-record-picker")];
        const ok = inputs.reduce((v, el) => (el.reportValidity ? el.reportValidity() && v : v), true);
        if (!this.supplierId) return "Choose a supplier.";
        if (this.lines.some((l) => !l.productId && !l.description)) return "Each line needs a product or a description.";
        if (this.lines.some((l) => !(l.quantity > 0))) return "Each line needs a quantity above zero.";
        return ok ? null : "Fix the highlighted fields.";
    }

    async save(submit) {
        this.error = this.validate();
        if (this.error) return;
        this.saving = true;
        try {
            const payload = {
                supplierId: this.supplierId,
                externalId: this.externalId,
                expectedDeliveryDate: this.expected || null,
                deliveryAddress: this.address || null,
                notes: this.notes || null,
                submitForApproval: submit,
                lines: this.lines.map((l) => ({
                    productId: l.productId || null,
                    description: l.description || null,
                    quantity: l.quantity,
                    unitOfMeasure: l.unitOfMeasure,
                    unitPrice: l.unitPrice
                }))
            };
            const po = await createOrder({ payload: JSON.stringify(payload) });
            this.dispatchEvent(new ShowToastEvent({
                title: submit ? `${po.name} submitted for approval` : `${po.name} saved as draft`,
                variant: "success"
            }));
            this.reset();
            this.dispatchEvent(new CustomEvent("created", { detail: { id: po.id } }));
        } catch (e) {
            this.error = e?.body?.message || e.message;
        } finally {
            this.saving = false;
        }
    }

    reset() {
        this.supplierId = null;
        this.expected = this.address = this.notes = undefined;
        this.lines = [this.withTotal(newLine())];
        this.externalId = crypto.randomUUID ? crypto.randomUUID() : `${Date.now()}-${Math.random()}`;
    }
}
