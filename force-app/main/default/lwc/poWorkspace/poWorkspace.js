import { LightningElement, wire } from "lwc";
import getContext from "@salesforce/apex/PoWorkspaceController.getContext";

export default class PoWorkspace extends LightningElement {
    activeTab = "all";
    selectedId;
    refreshKey = 0;
    approvalsCount;
    me;

    @wire(getContext)
    wiredCtx({ data }) {
        if (data) this.me = data.me;
    }

    get subtitle() {
        if (!this.me) return "Purchase orders and DOA approvals";
        return `${this.me.name} · DOA level ${this.me.doaLevel || "none"}`;
    }

    get approvalsLabel() {
        return this.approvalsCount ? `My Approvals (${this.approvalsCount})` : "My Approvals";
    }

    handleTab(e) {
        this.activeTab = e.target.value;
    }
    handleNew() {
        this.selectedId = undefined;
        this.activeTab = "new";
    }
    handleOpen(e) {
        this.selectedId = e.detail.id;
    }
    handleBack() {
        this.selectedId = undefined;
        this.refreshKey++;
    }
    handleChanged() {
        this.refreshKey++;
    }
    handleCreated(e) {
        this.refreshKey++;
        this.selectedId = e.detail.id;
    }
    handleApprovalsLoaded(e) {
        this.approvalsCount = e.detail.count;
    }
}
