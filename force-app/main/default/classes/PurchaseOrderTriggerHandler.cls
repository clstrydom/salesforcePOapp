public with sharing class PurchaseOrderTriggerHandler {
    public static final String STATUS_DRAFT = 'Draft';
    public static final String STATUS_SUBMITTED = 'Submitted';
    public static final String STATUS_APPROVED = 'Approved';
    public static final String STATUS_REJECTED = 'Rejected';

    public static void beforeInsert(List<Purchase_Order__c> rows) {
        for (Purchase_Order__c po : rows) {
            if (po.Requested_By__c == null) {
                po.Requested_By__c = UserInfo.getUserId();
            }
            if (po.Status__c == null) {
                po.Status__c = STATUS_DRAFT;
            }
        }
        assignDoa(rows);
    }

    public static void beforeUpdate(List<Purchase_Order__c> rows, Map<Id, Purchase_Order__c> oldMap) {
        List<Purchase_Order__c> routable = new List<Purchase_Order__c>();
        for (Purchase_Order__c po : rows) {
            Purchase_Order__c old = oldMap.get(po.Id);
            if (old.Status__c == STATUS_SUBMITTED && po.Status__c == STATUS_APPROVED) {
                enforceAuthority(po);
            }
            if (po.Status__c == STATUS_DRAFT || po.Status__c == STATUS_REJECTED) {
                routable.add(po);
            }
        }
        assignDoa(routable);
    }

    /** The approving user (running user during the approval field update) must hold enough DOA. */
    private static void enforceAuthority(Purchase_Order__c po) {
        DoaService.Tier tier = DoaService.tierFor(po.Total_Amount__c);
        Integer required = tier == null ? 0 : tier.level;
        Integer mine = DoaService.currentUserLevel();
        if (mine < required) {
            po.addError(String.format(
                'You cannot approve {0}: it needs DOA level {1} ({2}) and your DOA level is {3}.',
                new List<Object>{ po.Name, required, tier == null ? '' : tier.label, mine }));
            return;
        }
        if (po.Requested_By__c == UserInfo.getUserId() && !DoaService.allowSelfApproval()) {
            po.addError('You cannot approve a purchase order you requested.');
            return;
        }
        po.Approved_By__c = UserInfo.getUserId();
    }

    /** Sets the DOA tier, required level and approver from the PO total. */
    public static void assignDoa(List<Purchase_Order__c> rows) {
        if (rows.isEmpty()) {
            return;
        }
        Map<Id, Set<Integer>> needs = new Map<Id, Set<Integer>>();
        for (Purchase_Order__c po : rows) {
            DoaService.Tier tier = DoaService.tierFor(po.Total_Amount__c);
            po.Required_DOA_Level__c = tier == null ? null : tier.level;
            po.DOA_Tier__c = tier == null ? null : tier.label;
            Id req = po.Requested_By__c != null ? po.Requested_By__c : UserInfo.getUserId();
            if (tier != null) {
                if (!needs.containsKey(req)) {
                    needs.put(req, new Set<Integer>());
                }
                needs.get(req).add(tier.level);
            }
        }
        Map<String, Id> approvers = DoaService.findApprovers(needs);
        for (Purchase_Order__c po : rows) {
            Id req = po.Requested_By__c != null ? po.Requested_By__c : UserInfo.getUserId();
            po.Approver__c = po.Required_DOA_Level__c == null
                ? null
                : approvers.get(req + ':' + po.Required_DOA_Level__c.intValue());
        }
    }
}
