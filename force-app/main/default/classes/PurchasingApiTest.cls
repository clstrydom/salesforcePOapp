@IsTest
private class PurchasingApiTest {
    private static String get(String key) {
        return get(key, null, null);
    }

    private static String get(String key, String q, String lim) {
        RestRequest req = new RestRequest();
        if (q != null) req.params.put('q', q);
        if (lim != null) req.params.put('limit', lim);
        req.requestURI = '/services/apexrest/v1/purchasing/' + key;
        req.httpMethod = 'GET';
        RestContext.request = req;
        RestContext.response = new RestResponse();
        PurchasingApi.doGet();
        return RestContext.response.responseBody.toString();
    }

    @IsTest
    static void endpoints() {
        PurchasingTestData.useDefaultDoa();
        PurchasingTestData.supplier();
        Product2 p = new Product2(Name = 'Widget', IsActive = true);
        insert p;
        insert new PricebookEntry(Pricebook2Id = Test.getStandardPricebookId(), Product2Id = p.Id, UnitPrice = 10, IsActive = true);
        Assert.isTrue(get('me').contains('doaLevel'));
        Assert.isTrue(get('doa').contains('Level 5'));
        Assert.isTrue(get('suppliers').contains('Acme Supplies'));
        Assert.isTrue(get('products').contains('Widget'));
        Assert.isTrue(get('suppliers', 'acme', '7').contains('Acme Supplies'));
        Assert.isTrue(get('suppliers', 'T-AC', null).contains('Acme Supplies'), 'matches code');
        Assert.areEqual('[]', get('suppliers', 'zzzz', null));
        Assert.isTrue(get('products', 'widg', '7').contains('Widget'));
        Assert.areEqual('[]', get('products', '100%_', 'abc'));
        Assert.areEqual(1, PurchasingApi.parseLimit('0', 5));
        Assert.areEqual(1000, PurchasingApi.parseLimit('99999', 5));
        get('nope');
        Assert.areEqual(404, RestContext.response.statusCode);
    }
}
