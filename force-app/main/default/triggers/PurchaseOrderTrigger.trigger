trigger PurchaseOrderTrigger on Purchase_Order__c (before insert, before update) {
    if (Trigger.isInsert) {
        PurchaseOrderTriggerHandler.beforeInsert(Trigger.new);
    } else {
        PurchaseOrderTriggerHandler.beforeUpdate(Trigger.new, Trigger.oldMap);
    }
}
