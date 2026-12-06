/**
 * Hosts the React UI bundle (purchaseOrders) inside Lightning Experience so the
 * standard Salesforce header and app navigation stay visible.
 * The bundle is served from the org's *.my.salesforce.app domain:
 *   foo-dev-ed.develop.my.salesforce.com -> https://foo-dev-ed--c.develop.my.salesforce.app/app/c__Purchase_Orders_React
 */
import { LightningElement, api, wire } from "lwc";
import getOrgMyDomainHostname from "@salesforce/apex/PurchasingOrigin.getOrgMyDomainHostname";

export function toGuestOrigin(hostname) {
    const [name, ...rest] = hostname.trim().split(".");
    return `https://${name}--c.${rest.join(".").replace(/\.com$/, ".app")}`;
}

export default class PurchaseOrdersHost extends LightningElement {
    /** Optional start route inside the React app, e.g. "approvals" or "new". */
    @api startPath = "";
    src;
    error;

    embedError;
    listening = false;

    renderedCallback() {
        const el = this.template.querySelector("lightning-ui-embedding");
        if (el && !this.listening) {
            this.listening = true;
            el.addEventListener("sf-embedding.component.error", (e) => {
                const d = e.detail || {};
                this.embedError = `${d.code || "ERROR"} (${d.phase || "?"}): ${d.message || ""}`;
                // eslint-disable-next-line no-console
                console.error("[purchaseOrdersHost]", JSON.stringify(d));
            });
        }
    }

    @wire(getOrgMyDomainHostname)
    wiredHost({ data, error }) {
        if (data) {
            const path = (this.startPath || "").replace(/^\/+/, "");
            this.src = `${toGuestOrigin(data)}/app/c__Purchase_Orders_React${path ? "/" + path : ""}`;
        } else if (error) {
            this.error = error?.body?.message || "Could not resolve the org domain.";
        }
    }
}
