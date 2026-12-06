/**
 * Reference data for the React UI and iOS app.
 *   GET /services/apexrest/v1/purchasing/me         current user + DOA level
 *   GET /services/apexrest/v1/purchasing/doa        DOA tiers and users holding DOA
 *   GET /services/apexrest/v1/purchasing/suppliers  active suppliers
 *   GET /services/apexrest/v1/purchasing/products   active products with a default price
 */
@RestResource(urlMapping='/v1/purchasing/*')
global with sharing class PurchasingApi {
    @HttpGet
    global static void doGet() {
        RestResponse res = RestContext.response;
        res.addHeader('Content-Type', 'application/json');
        String uri = RestContext.request.requestURI;
        String key = uri.substringAfterLast('/');
        Object body;
        if (key == 'me') {
            body = me();
        } else if (key == 'doa') {
            body = doa();
        } else if (key == 'suppliers') {
            body = suppliers();
        } else if (key == 'products') {
            body = products();
        } else {
            res.statusCode = 404;
            body = new Map<String, String>{ 'errorCode' => 'NOT_FOUND', 'message' => 'Unknown resource.' };
        }
        res.responseBody = Blob.valueOf(JSON.serialize(body, true));
    }

    public static Map<String, Object> me() {
        return new Map<String, Object>{
            'id' => UserInfo.getUserId(),
            'name' => UserInfo.getName(),
            'doaLevel' => DoaService.currentUserLevel(),
            'allowSelfApproval' => DoaService.allowSelfApproval()
        };
    }

    public static Map<String, Object> doa() {
        List<Map<String, Object>> tiers = new List<Map<String, Object>>();
        for (DoaService.Tier t : DoaService.getTiers()) {
            tiers.add(new Map<String, Object>{ 'level' => t.level, 'label' => t.label, 'minAmount' => t.minAmount, 'maxAmount' => t.maxAmount });
        }
        List<Map<String, Object>> users = new List<Map<String, Object>>();
        for (User u : [SELECT Id, Name, Title, DOA_Level__c, Manager.Name FROM User
                       WHERE IsActive = true AND DOA_Level__c > 0 ORDER BY DOA_Level__c DESC, Name LIMIT 500]) {
            users.add(new Map<String, Object>{ 'id' => u.Id, 'name' => u.Name, 'title' => u.Title,
                'doaLevel' => DoaService.levelOf(u), 'managerName' => u.Manager?.Name });
        }
        return new Map<String, Object>{ 'tiers' => tiers, 'users' => users };
    }

    public static List<Map<String, Object>> suppliers() {
        List<Map<String, Object>> out = new List<Map<String, Object>>();
        for (Supplier__c s : [SELECT Id, Name, Supplier_Code__c, Contact_Name__c, Email__c, Phone__c, City__c, Country__c, Payment_Terms__c
                              FROM Supplier__c WHERE Active__c = true ORDER BY Name LIMIT 1000]) {
            out.add(new Map<String, Object>{ 'id' => s.Id, 'name' => s.Name, 'code' => s.Supplier_Code__c,
                'contactName' => s.Contact_Name__c, 'email' => s.Email__c, 'phone' => s.Phone__c,
                'city' => s.City__c, 'country' => s.Country__c, 'paymentTerms' => s.Payment_Terms__c });
        }
        return out;
    }

    public static List<Map<String, Object>> products() {
        Map<Id, Decimal> prices = new Map<Id, Decimal>();
        for (PricebookEntry pbe : [SELECT Product2Id, UnitPrice, Pricebook2.IsStandard FROM PricebookEntry
                                   WHERE IsActive = true AND Product2.IsActive = true LIMIT 5000]) {
            if (pbe.Pricebook2.IsStandard == true || !prices.containsKey(pbe.Product2Id)) {
                prices.put(pbe.Product2Id, pbe.UnitPrice);
            }
        }
        List<Map<String, Object>> out = new List<Map<String, Object>>();
        for (Product2 p : [SELECT Id, Name, ProductCode FROM Product2 WHERE IsActive = true ORDER BY Name LIMIT 1000]) {
            out.add(new Map<String, Object>{ 'id' => p.Id, 'name' => p.Name, 'code' => p.ProductCode, 'unitPrice' => prices.get(p.Id) });
        }
        return out;
    }
}
