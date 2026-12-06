@IsTest
private class PurchaseOrderApiTest {
    private static String call(String method, String path, String body) {
        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/v1/purchase-orders' + path;
        req.httpMethod = method;
        req.requestBody = body == null ? null : Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = new RestResponse();
        if (method == 'GET') {
            PurchaseOrderApi.doGet();
        } else {
            PurchaseOrderApi.doPost();
        }
        return RestContext.response.responseBody.toString();
    }

    @IsTest
    static void createGetAndIdempotency() {
        PurchasingTestData.useDefaultDoa();
        Supplier__c s = PurchasingTestData.supplier();
        String body = JSON.serialize(new Map<String, Object>{
            'supplierId' => s.Id,
            'externalId' => 'ios-123',
            'notes' => 'From iPhone',
            'lines' => new List<Object>{
                new Map<String, Object>{ 'description' => 'Bolts', 'quantity' => 10, 'unitPrice' => 600 },
                new Map<String, Object>{ 'description' => 'Nuts', 'quantity' => 5, 'unitPrice' => 2, 'unitOfMeasure' => 'Box' }
            }
        });
        Map<String, Object> created = (Map<String, Object>) JSON.deserializeUntyped(call('POST', '', body));
        Assert.areEqual(201, RestContext.response.statusCode);
        Assert.areEqual(6010, (Decimal) created.get('totalAmount'));
        Assert.areEqual(2, (Integer) created.get('requiredDoaLevel'));
        Assert.areEqual(2, ((List<Object>) created.get('lines')).size());

        Map<String, Object> again = (Map<String, Object>) JSON.deserializeUntyped(call('POST', '', body));
        Assert.areEqual(created.get('id'), again.get('id'), 'Same externalId returns same PO');
        Assert.areEqual(1, [SELECT COUNT() FROM Purchase_Order__c]);

        Map<String, Object> got = (Map<String, Object>) JSON.deserializeUntyped(call('GET', '/' + created.get('id'), null));
        Assert.areEqual('Draft', got.get('status'));

        for (String v : new List<String>{ 'all', 'mine', 'toApprove' }) {
            RestContext.request = null;
            RestRequest req = new RestRequest();
            req.requestURI = '/services/apexrest/v1/purchase-orders';
            req.httpMethod = 'GET';
            req.params.put('view', v);
            RestContext.request = req;
            RestContext.response = new RestResponse();
            PurchaseOrderApi.doGet();
            Assert.areEqual(200, RestContext.response.statusCode == null ? 200 : RestContext.response.statusCode);
        }
        String r = call('POST', '/' + created.get('id') + '/status', '{"status":"Cancelled"}');
        Assert.isTrue(r.contains('Cancelled'), r);
    }

    @IsTest
    static void errors() {
        call('GET', '/a0B000000000000AAA', null);
        Assert.areEqual(404, RestContext.response.statusCode);
        call('POST', '', '{}');
        Assert.areEqual(400, RestContext.response.statusCode);
        call('POST', '', null);
        Assert.areEqual(400, RestContext.response.statusCode);
        call('GET', '/a/b', null);
        Assert.areEqual(404, RestContext.response.statusCode);

        PurchasingTestData.useDefaultDoa();
        Supplier__c s = PurchasingTestData.supplier();
        Purchase_Order__c po = new Purchase_Order__c(Supplier__c = s.Id);
        insert po;
        String r = call('POST', '/' + po.Id + '/submit', null);
        Assert.isTrue(r.contains('NO_LINES'), r);
        r = call('POST', '/' + po.Id + '/approve', '{"comments":"x"}');
        Assert.isTrue(r.contains('NOT_PENDING'), r);
        r = call('POST', '/' + po.Id + '/bogus', null);
        Assert.areEqual(404, RestContext.response.statusCode);
    }
}
