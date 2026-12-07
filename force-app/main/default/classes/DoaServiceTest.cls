@IsTest
private class DoaServiceTest {
    @IsTest
    static void tierBoundaries() {
        PurchasingTestData.useDefaultDoa();
        Assert.areEqual(1, DoaService.tierFor(null).level);
        Assert.areEqual(1, DoaService.tierFor(4999.99).level);
        Assert.areEqual(2, DoaService.tierFor(5000).level);
        Assert.areEqual(3, DoaService.tierFor(25000).level);
        Assert.areEqual(4, DoaService.tierFor(100000).level);
        Assert.areEqual(5, DoaService.tierFor(100000.01).level);
        Assert.areEqual(5, DoaService.tierFor(9999999).level);
    }

    @IsTest
    static void orgTableIsContiguous() {
        // The deployed DOA table should cover every amount from 0 upwards.
        List<DoaService.Tier> tiers = DoaService.getTiers();
        Assert.isFalse(tiers.isEmpty(), 'DOA table is empty');
        Assert.isNull(tiers[tiers.size() - 1].maxAmount, 'Top tier should have no maximum');
        for (Integer i = 1; i < tiers.size(); i++) {
            Assert.areEqual(tiers[i - 1].maxAmount + 0.01, tiers[i].minAmount, 'Gap or overlap before ' + tiers[i].label);
        }
        DoaService.allowSelfApproval();
    }

    @IsTest
    static void approverFromManagerChainThenPool() {
        PurchasingTestData.useDefaultDoa();
        User big = PurchasingTestData.newUser('big', 'Standard User', 5, null);
        insert big;
        User mgr = PurchasingTestData.newUser('mgr', 'Standard User', 2, null);
        insert mgr;
        User req = PurchasingTestData.newUser('req', 'Standard User', 1, mgr.Id);
        insert req;

        Map<String, Id> r = DoaService.findApprovers(new Map<Id, Set<Integer>>{ req.Id => new Set<Integer>{ 1, 2, 5 } });
        Assert.areEqual(mgr.Id, r.get(req.Id + ':1'), 'Manager covers level 1');
        Assert.areEqual(mgr.Id, r.get(req.Id + ':2'), 'Manager covers level 2');
        Assert.isNotNull(r.get(req.Id + ':5'), 'Someone with level 5 should be found');
        Assert.areNotEqual(req.Id, r.get(req.Id + ':5'));
    }
}
