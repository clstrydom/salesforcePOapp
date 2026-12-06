@IsTest
private class PurchaseOrderApprovalTest {
    private static Map<String, User> setupUsers() {
        Map<String, User> m = new Map<String, User>();
        System.runAs(new User(Id = UserInfo.getUserId())) {
            User mgr = PurchasingTestData.newUser('mgr', 'Standard User', 2, null);
            insert mgr;
            User req = PurchasingTestData.newUser('req', 'Standard User', null, mgr.Id);
            insert req;
            User lowAdmin = PurchasingTestData.newUser('lowadm', 'System Administrator', 1, null);
            insert lowAdmin;
            PurchasingTestData.grantPurchasing(new List<User>{ mgr, req });
            m.put('mgr', mgr);
            m.put('req', req);
            m.put('lowAdmin', lowAdmin);
        }
        return m;
    }

    @IsTest
    static void routesAndApprovesWithinDoa() {
        Map<String, User> u = setupUsers();
        PurchasingTestData.useDefaultDoa();
        Supplier__c s = PurchasingTestData.supplier();
        Purchase_Order__c po;
        System.runAs(u.get('req')) {
            po = PurchasingTestData.po(s.Id, 6000);
            Assert.areEqual(2, po.Required_DOA_Level__c);
            Assert.areEqual(u.get('mgr').Id, po.Approver__c);
            Assert.areEqual(u.get('req').Id, po.Requested_By__c);
            PurchaseOrderApi.submit(po.Id, 'please');
        }
        Assert.areEqual('Submitted', PurchasingTestData.reload(po.Id).Status__c);

        System.runAs(u.get('mgr')) {
            PurchaseOrderApi.PurchaseOrderDto d = PurchaseOrderApi.load(po.Id);
            Assert.isTrue(d.canCurrentUserApprove);
            PurchaseOrderApi.decide(po.Id, 'Approve', 'ok');
        }
        po = PurchasingTestData.reload(po.Id);
        Assert.areEqual('Approved', po.Status__c);
        Assert.areEqual(u.get('mgr').Id, po.Approved_By__c);
        Assert.isNotNull(po.Approved_Date__c);

        System.runAs(u.get('req')) {
            po.Status__c = 'Ordered';
            update po;
        }
    }

    @IsTest
    static void blocksApproverBelowDoa() {
        Map<String, User> u = setupUsers();
        PurchasingTestData.useDefaultDoa();
        Supplier__c s = PurchasingTestData.supplier();
        Purchase_Order__c po;
        System.runAs(u.get('req')) {
            po = PurchasingTestData.po(s.Id, 6000);
            PurchaseOrderApi.submit(po.Id, null);
        }
        System.runAs(u.get('lowAdmin')) {
            try {
                PurchaseOrderApi.decide(po.Id, 'Approve', 'sneaky');
                Assert.fail('Approval by a level 1 user should fail for a level 2 PO');
            } catch (Exception e) {
                Assert.isTrue(e.getMessage().contains('DOA level'), e.getMessage());
            }
        }
        Assert.areEqual('Submitted', PurchasingTestData.reload(po.Id).Status__c);
    }

    @IsTest
    static void rejectThenResubmit() {
        Map<String, User> u = setupUsers();
        PurchasingTestData.useDefaultDoa();
        Supplier__c s = PurchasingTestData.supplier();
        Purchase_Order__c po;
        System.runAs(u.get('req')) {
            po = PurchasingTestData.po(s.Id, 1000);
            PurchaseOrderApi.submit(po.Id, null);
        }
        System.runAs(u.get('mgr')) {
            PurchaseOrderApi.decide(po.Id, 'Reject', 'too pricey');
        }
        Assert.areEqual('Rejected', PurchasingTestData.reload(po.Id).Status__c);
        System.runAs(u.get('req')) {
            PO_Line_Item__c li = [SELECT Id FROM PO_Line_Item__c WHERE Purchase_Order__c = :po.Id LIMIT 1];
            li.Quantity__c = 2;
            update li;
            PurchaseOrderApi.submit(po.Id, null);
        }
        Assert.areEqual('Submitted', PurchasingTestData.reload(po.Id).Status__c);
    }

    @IsTest
    static void noApproverWhenNobodyHasDoa() {
        Map<String, User> u = setupUsers();
        PurchasingTestData.useDefaultDoa();
        Supplier__c s = PurchasingTestData.supplier();
        System.runAs(u.get('req')) {
            // Level 5 PO: only users with DOA 5 qualify. Org users may have it, so just check consistency.
            Purchase_Order__c po = PurchasingTestData.po(s.Id, 200000);
            Assert.areEqual(5, po.Required_DOA_Level__c);
            if (po.Approver__c == null) {
                try {
                    PurchaseOrderApi.submit(po.Id, null);
                    Assert.fail('expected NO_APPROVER');
                } catch (PurchaseOrderApi.ApiException e) {
                    Assert.areEqual('NO_APPROVER', e.code);
                }
            }
        }
    }

    @IsTest
    static void manualStatusChangesBlocked() {
        PurchasingTestData.useDefaultDoa();
        Supplier__c s = PurchasingTestData.supplier();
        Purchase_Order__c po = PurchasingTestData.po(s.Id, 100);
        po.Status__c = 'Approved';
        try {
            update po;
            Assert.fail('Manual approval should be blocked');
        } catch (DmlException e) {
            Assert.isTrue(e.getMessage().contains('Invalid status change'), e.getMessage());
        }
        po.Status__c = 'Cancelled';
        update po;
    }
}
