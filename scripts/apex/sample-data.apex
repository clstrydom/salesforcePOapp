// Sample data for a dev org. Safe to re-run: suppliers are upserted by Supplier_Code__c,
// purchase orders are upserted by External_Id__c.
// Gives the running user DOA level 5 so they can approve everything in a one-user dev org.
update new User(Id = UserInfo.getUserId(), DOA_Level__c = 5);

List<Supplier__c> suppliers = new List<Supplier__c>{
    new Supplier__c(Name = 'Northwind Industrial Supply', Supplier_Code__c = 'SUP-001', Contact_Name__c = 'Maria Chen', Email__c = 'orders@northwind.example.com', Phone__c = '+1 415 555 0101', City__c = 'San Francisco', Country__c = 'USA', Payment_Terms__c = 'Net 30'),
    new Supplier__c(Name = 'Contoso Power Systems', Supplier_Code__c = 'SUP-002', Contact_Name__c = 'Raj Patel', Email__c = 'sales@contoso.example.com', Phone__c = '+1 312 555 0142', City__c = 'Chicago', Country__c = 'USA', Payment_Terms__c = 'Net 45'),
    new Supplier__c(Name = 'Fabrikam Office Goods', Supplier_Code__c = 'SUP-003', Contact_Name__c = 'Lena Novak', Email__c = 'hello@fabrikam.example.com', City__c = 'Austin', Country__c = 'USA', Payment_Terms__c = 'Net 15'),
    new Supplier__c(Name = 'Tailspin Logistics', Supplier_Code__c = 'SUP-004', Contact_Name__c = 'Tom Okafor', Phone__c = '+44 20 5550 0199', City__c = 'London', Country__c = 'UK', Payment_Terms__c = 'Net 30'),
    new Supplier__c(Name = 'Old Mill Parts (inactive)', Supplier_Code__c = 'SUP-005', Email__c = 'ap@oldmill.example.com', Active__c = false, Payment_Terms__c = 'Due on Receipt')
};
upsert suppliers Supplier_Code__c;

Map<String, Product2> prods = new Map<String, Product2>();
for (Product2 p : [SELECT Id, Name FROM Product2 WHERE IsActive = true]) { prods.put(p.Name, p); }

// name -> [supplierIdx, lines(desc|qty|price|productName)]
List<Map<String, Object>> pos = new List<Map<String, Object>>{
    new Map<String, Object>{ 'ext' => 'SAMPLE-1', 'sup' => 2, 'notes' => 'Printer paper and toner', 'lines' => new List<String>{ 'A4 paper, box of 5 reams|20|45', 'Toner cartridge|4|120' }, 'submit' => false },
    new Map<String, Object>{ 'ext' => 'SAMPLE-2', 'sup' => 0, 'notes' => 'Workshop tools', 'lines' => new List<String>{ 'Cordless drill kit|6|900', 'Safety gloves (box)|30|25' }, 'submit' => true },
    new Map<String, Object>{ 'ext' => 'SAMPLE-3', 'sup' => 1, 'notes' => 'Backup generator for site B', 'lines' => new List<String>{ '|1|0|GenWatt Diesel 10kW', 'Installation labour|16|150' }, 'submit' => true },
    new Map<String, Object>{ 'ext' => 'SAMPLE-4', 'sup' => 1, 'notes' => 'Primary generator for data centre', 'lines' => new List<String>{ '|2|0|GenWatt Diesel 200kW', 'Freight|1|3500' }, 'submit' => true },
    new Map<String, Object>{ 'ext' => 'SAMPLE-5', 'sup' => 3, 'notes' => 'Annual freight contract', 'lines' => new List<String>{ 'Container shipments|12|9500' }, 'submit' => false }
};
for (Map<String, Object> m : pos) {
    String ext = (String) m.get('ext');
    if ([SELECT COUNT() FROM Purchase_Order__c WHERE External_Id__c = :ext] > 0) { continue; }
    Purchase_Order__c po = new Purchase_Order__c(Supplier__c = suppliers[(Integer) m.get('sup')].Id, External_Id__c = ext, Notes__c = (String) m.get('notes'), Expected_Delivery_Date__c = Date.today().addDays(21));
    insert po;
    List<PO_Line_Item__c> lis = new List<PO_Line_Item__c>();
    for (String l : (List<String>) m.get('lines')) {
        List<String> f = l.split('\\|');
        PO_Line_Item__c li = new PO_Line_Item__c(Purchase_Order__c = po.Id, Quantity__c = Decimal.valueOf(f[1]));
        if (f.size() > 3 && prods.containsKey(f[3])) {
            li.Product__c = prods.get(f[3]).Id;
        } else {
            li.Description__c = String.isBlank(f[0]) ? (f.size() > 3 ? f[3] : 'Item') : f[0];
            li.Unit_Price__c = Decimal.valueOf(f[2]);
        }
        lis.add(li);
    }
    insert lis;
    update new Purchase_Order__c(Id = po.Id);
    if ((Boolean) m.get('submit')) {
        PurchaseOrderApi.submit(po.Id, 'Sample submission');
    }
}
