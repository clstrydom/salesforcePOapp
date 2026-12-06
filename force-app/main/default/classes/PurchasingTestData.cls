@IsTest
public class PurchasingTestData {
    public static List<DoaService.Tier> defaultTiers() {
        return new List<DoaService.Tier>{
            new DoaService.Tier(1, 'Level 1 - Under 5,000', 0, 4999.99),
            new DoaService.Tier(2, 'Level 2 - 5,000 to 24,999', 5000, 24999.99),
            new DoaService.Tier(3, 'Level 3 - 25,000 to 49,999', 25000, 49999.99),
            new DoaService.Tier(4, 'Level 4 - 50,000 to 100,000', 50000, 100000),
            new DoaService.Tier(5, 'Level 5 - Over 100,000', 100000.01, null)
        };
    }

    /** Use fixed tiers so tests don't depend on the org's DOA table; self-approval off. */
    public static void useDefaultDoa() {
        DoaService.tiersOverride = defaultTiers();
        DoaService.allowSelfApprovalOverride = false;
    }

    public static User newUser(String alias, String profileName, Integer doaLevel, Id managerId) {
        Profile p = [SELECT Id FROM Profile WHERE Name = :profileName LIMIT 1];
        String uniq = alias + String.valueOf(Crypto.getRandomInteger()).replace('-', '') ;
        return new User(
            Alias = alias,
            Email = alias + '@example.com',
            Username = uniq + '@po-test.example.com',
            LastName = alias,
            ProfileId = p.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            DOA_Level__c = doaLevel,
            ManagerId = managerId
        );
    }

    public static void grantPurchasing(List<User> users) {
        Id psId = [SELECT Id FROM PermissionSet WHERE Name = 'Purchasing_User' LIMIT 1].Id;
        List<PermissionSetAssignment> psas = new List<PermissionSetAssignment>();
        for (User u : users) {
            psas.add(new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = psId));
        }
        insert psas;
    }

    public static Supplier__c supplier() {
        Supplier__c s = new Supplier__c(Name = 'Acme Supplies', Supplier_Code__c = 'T-ACME', Email__c = 'ap@acme.example.com');
        insert s;
        return s;
    }

    public static Purchase_Order__c po(Id supplierId, Decimal amount) {
        Purchase_Order__c po = new Purchase_Order__c(Supplier__c = supplierId);
        insert po;
        insert new PO_Line_Item__c(Purchase_Order__c = po.Id, Description__c = 'Widgets', Quantity__c = 1, Unit_Price__c = amount);
        return reload(po.Id);
    }

    public static Purchase_Order__c reload(Id poId) {
        return [
            SELECT Id, Name, Status__c, Total_Amount__c, Required_DOA_Level__c, DOA_Tier__c, Approver__c,
                Approved_By__c, Approved_Date__c, Submitted_Date__c, Requested_By__c
            FROM Purchase_Order__c WHERE Id = :poId
        ];
    }
}
