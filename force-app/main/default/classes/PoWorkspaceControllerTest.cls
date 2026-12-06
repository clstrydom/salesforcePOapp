@IsTest
private class PoWorkspaceControllerTest {
    @IsTest
    static void endToEnd() {
        PurchasingTestData.useDefaultDoa();
        DoaService.allowSelfApprovalOverride = true;
        update new User(Id = UserInfo.getUserId(), DOA_Level__c = 5);
        Supplier__c s = PurchasingTestData.supplier();
        Product2 p = new Product2(Name = 'Widget', IsActive = true);
        insert p;
        insert new PricebookEntry(Pricebook2Id = Test.getStandardPricebookId(), Product2Id = p.Id, UnitPrice = 10, IsActive = true);

        Map<String, Object> ctx = PoWorkspaceController.getContext();
        Assert.isNotNull(ctx.get('tiers'));
        Assert.areEqual(10, (Decimal) PoWorkspaceController.getProduct(p.Id).get('unitPrice'));

        String payload = JSON.serialize(new Map<String, Object>{
            'supplierId' => s.Id,
            'lines' => new List<Object>{ new Map<String, Object>{ 'productId' => p.Id, 'quantity' => 3 } }
        });
        Map<String, Object> po = PoWorkspaceController.createOrder(payload);
        Id poId = (Id) po.get('id');
        Assert.areEqual(30, (Decimal) po.get('totalAmount'));
        Assert.areEqual(1, PoWorkspaceController.listOrders('all').size());
        Assert.areEqual('Submitted', PoWorkspaceController.submit(poId, 'go').get('status'));
        Assert.areEqual(1, PoWorkspaceController.listOrders('toApprove').size());
        Assert.areEqual('Approved', PoWorkspaceController.decide(poId, true, 'ok').get('status'));
        Assert.areEqual('Ordered', PoWorkspaceController.setStatus(poId, 'Ordered').get('status'));
        Assert.areEqual('Ordered', PoWorkspaceController.getOrder(poId).get('status'));

        try {
            PoWorkspaceController.setStatus(poId, 'Draft');
            Assert.fail('should fail');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('Invalid status change'), e.getMessage());
        }
        try {
            PoWorkspaceController.createOrder('{}');
            Assert.fail('should fail');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('supplierId'), e.getMessage());
        }
    }
}
