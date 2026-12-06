trigger POLineItemTrigger on PO_Line_Item__c (before insert, before update, before delete) {
    if (Trigger.isDelete) {
        POLineItemTriggerHandler.beforeDelete(Trigger.old);
    } else {
        POLineItemTriggerHandler.applyProductDefaults(Trigger.new);
    }
}
