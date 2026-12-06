@IsTest
private class PurchasingApiTest {
    private static String get(String key) {
        RestRequest req = new RestRequest();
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
        get('nope');
        Assert.areEqual(404, RestContext.response.statusCode);
    }
}
