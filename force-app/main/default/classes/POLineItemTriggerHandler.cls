public with sharing class POLineItemTriggerHandler {
    /** Defaults Description from the product name and Unit Price from the price book. */
    public static void applyProductDefaults(List<PO_Line_Item__c> rows) {
        Set<Id> productIds = new Set<Id>();
        for (PO_Line_Item__c li : rows) {
            if (li.Product__c != null && (li.Unit_Price__c == null || String.isBlank(li.Description__c))) {
                productIds.add(li.Product__c);
            }
        }
        if (productIds.isEmpty()) {
            return;
        }
        Id stdId = standardPricebookId();
        Map<Id, Product2> products = new Map<Id, Product2>([SELECT Id, Name FROM Product2 WHERE Id IN :productIds]);
        Map<Id, Decimal> prices = new Map<Id, Decimal>();
        for (PricebookEntry pbe : [
            SELECT Product2Id, UnitPrice, Pricebook2Id FROM PricebookEntry
            WHERE Product2Id IN :productIds AND IsActive = true
        ]) {
            // Prefer the standard price book; otherwise take any active price.
            if (pbe.Pricebook2Id == stdId || !prices.containsKey(pbe.Product2Id)) {
                prices.put(pbe.Product2Id, pbe.UnitPrice);
            }
        }
        for (PO_Line_Item__c li : rows) {
            if (li.Product__c == null) {
                continue;
            }
            if (String.isBlank(li.Description__c) && products.containsKey(li.Product__c)) {
                li.Description__c = products.get(li.Product__c).Name;
            }
            if (li.Unit_Price__c == null && prices.containsKey(li.Product__c)) {
                li.Unit_Price__c = prices.get(li.Product__c);
            }
        }
    }

    public static void beforeDelete(List<PO_Line_Item__c> rows) {
        Set<Id> poIds = new Set<Id>();
        for (PO_Line_Item__c li : rows) {
            poIds.add(li.Purchase_Order__c);
        }
        Map<Id, Purchase_Order__c> pos = new Map<Id, Purchase_Order__c>(
            [SELECT Id, Status__c FROM Purchase_Order__c WHERE Id IN :poIds]);
        for (PO_Line_Item__c li : rows) {
            Purchase_Order__c po = pos.get(li.Purchase_Order__c);
            if (po != null && po.Status__c != 'Draft' && po.Status__c != 'Rejected') {
                li.addError('Line items can only be deleted while the PO is Draft or Rejected.');
            }
        }
    }

    private static Id standardPricebookId() {
        if (Test.isRunningTest()) {
            return Test.getStandardPricebookId();
        }
        List<Pricebook2> pbs = [SELECT Id FROM Pricebook2 WHERE IsStandard = true LIMIT 1];
        return pbs.isEmpty() ? null : pbs[0].Id;
    }
}
