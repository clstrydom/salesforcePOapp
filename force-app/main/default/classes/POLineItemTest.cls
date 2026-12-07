@IsTest
private class POLineItemTest {
    @IsTest
    static void defaultsFromProductAndRecalculatesDoa() {
        PurchasingTestData.useDefaultDoa();
        Product2 p = new Product2(Name = 'Test Generator', IsActive = true);
        insert p;
        insert new PricebookEntry(Pricebook2Id = Test.getStandardPricebookId(), Product2Id = p.Id, UnitPrice = 30000, IsActive = true);
        Supplier__c s = PurchasingTestData.supplier();
        Purchase_Order__c po = new Purchase_Order__c(Supplier__c = s.Id);
        insert po;
        PO_Line_Item__c li = new PO_Line_Item__c(Purchase_Order__c = po.Id, Product__c = p.Id, Quantity__c = 2);
        insert li;
        li = [SELECT Description__c, Unit_Price__c, Line_Total__c FROM PO_Line_Item__c WHERE Id = :li.Id];
        Assert.areEqual('Test Generator', li.Description__c);
        Assert.areEqual(30000, li.Unit_Price__c);
        Assert.areEqual(60000, li.Line_Total__c);
        po = PurchasingTestData.reload(po.Id);
        Assert.areEqual(60000, po.Total_Amount__c);
        Assert.areEqual(4, po.Required_DOA_Level__c, 'Roll-up change should re-tier the PO');
    }

    @IsTest
    static void cannotDeleteOrEditLinesAfterSubmit() {
        PurchasingTestData.useDefaultDoa();
        Supplier__c s = PurchasingTestData.supplier();
        Purchase_Order__c po = PurchasingTestData.po(s.Id, 100);
        po.Status__c = 'Cancelled';
        update po;
        PO_Line_Item__c li = [SELECT Id FROM PO_Line_Item__c WHERE Purchase_Order__c = :po.Id];
        try {
            delete li;
            Assert.fail('delete should be blocked');
        } catch (DmlException e) {
            Assert.isTrue(e.getMessage().contains('Draft or Rejected'));
        }
        li.Quantity__c = 5;
        try {
            update li;
            Assert.fail('edit should be blocked');
        } catch (DmlException e) {
            Assert.isTrue(e.getMessage().contains('Draft or Rejected'));
        }
    }
}
