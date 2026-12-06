/**
 * Apex for the PO Workspace LWCs. Thin wrapper over PurchaseOrderApi / PurchasingApi so
 * the web UI, REST clients (iOS) and tests share one implementation.
 * Results are returned as plain maps/lists (JSON round-trip) so LWCs get the same shape as REST.
 */
public with sharing class PoWorkspaceController {
    private static Object plain(Object o) {
        return JSON.deserializeUntyped(JSON.serialize(o, true));
    }

    private static AuraHandledException wrap(Exception e) {
        String msg = e instanceof DmlException ? ((DmlException) e).getDmlMessage(0) : e.getMessage();
        AuraHandledException ae = new AuraHandledException(msg);
        ae.setMessage(msg);
        return ae;
    }

    @AuraEnabled
    public static List<Object> listOrders(String view) {
        try {
            return (List<Object>) plain(PurchaseOrderApi.listOrders(view));
        } catch (Exception e) {
            throw wrap(e);
        }
    }

    @AuraEnabled
    public static Map<String, Object> getOrder(Id poId) {
        try {
            return (Map<String, Object>) plain(PurchaseOrderApi.load(poId));
        } catch (Exception e) {
            throw wrap(e);
        }
    }

    @AuraEnabled(cacheable=true)
    public static Map<String, Object> getContext() {
        Map<String, Object> out = PurchasingApi.doa();
        out.put('me', PurchasingApi.me());
        return (Map<String, Object>) plain(out);
    }

    @AuraEnabled
    public static Map<String, Object> getProduct(Id productId) {
        List<Map<String, Object>> rows = PurchasingApi.productsById(new Set<Id>{ productId });
        return rows.isEmpty() ? null : rows[0];
    }

    /** payload: same JSON shape as POST /v1/purchase-orders */
    @AuraEnabled
    public static Map<String, Object> createOrder(String payload) {
        try {
            PurchaseOrderApi.PurchaseOrderDto dto =
                (PurchaseOrderApi.PurchaseOrderDto) JSON.deserialize(payload, PurchaseOrderApi.PurchaseOrderDto.class);
            return (Map<String, Object>) plain(PurchaseOrderApi.create(dto));
        } catch (Exception e) {
            throw wrap(e);
        }
    }

    @AuraEnabled
    public static Map<String, Object> submit(Id poId, String comments) {
        try {
            return (Map<String, Object>) plain(PurchaseOrderApi.submit(poId, comments));
        } catch (Exception e) {
            throw wrap(e);
        }
    }

    @AuraEnabled
    public static Map<String, Object> decide(Id poId, Boolean approve, String comments) {
        try {
            return (Map<String, Object>) plain(PurchaseOrderApi.decide(poId, approve ? 'Approve' : 'Reject', comments));
        } catch (Exception e) {
            throw wrap(e);
        }
    }

    @AuraEnabled
    public static Map<String, Object> setStatus(Id poId, String status) {
        try {
            return (Map<String, Object>) plain(PurchaseOrderApi.setStatus(poId, status));
        } catch (Exception e) {
            throw wrap(e);
        }
    }
}
