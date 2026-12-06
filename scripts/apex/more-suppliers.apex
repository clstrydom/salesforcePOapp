// 30 extra fictional suppliers (SUP-006 .. SUP-035). Safe to re-run: upsert by Supplier_Code__c.
List<String> rows = new List<String>{
 'Blue Ridge Fasteners|Ana Lopez|Denver|USA|Net 30', 'Harbor Point Electrical|Sam Reid|Seattle|USA|Net 45',
 'Summit Safety Gear|Priya Nair|Salt Lake City|USA|Net 30', 'Ironwood Timber Co.|Ben Walsh|Portland|USA|Net 60',
 'Clearwater Plumbing Supply|Hana Kim|Tampa|USA|Net 30', 'Redline Fleet Services|Omar Haddad|Dallas|USA|Net 15',
 'Pinecrest Office Interiors|Julia Rossi|Atlanta|USA|Net 30', 'Granite State Concrete|Mark Doyle|Manchester|USA|Net 45',
 'Lakeside IT Solutions|Wei Zhang|Minneapolis|USA|Net 30', 'Copperline Cables|Eva Schmidt|Pittsburgh|USA|Net 45',
 'Evergreen Janitorial Supply|Luis Ortega|Sacramento|USA|Net 15', 'Atlas Industrial Gases|Grace Liu|Houston|USA|Net 30',
 'Northstar Uniforms|Kofi Mensah|Columbus|USA|Net 30', 'Silverline Printing|Megan Price|Boston|USA|Due on Receipt',
 'Bayview Catering|Rosa Diaz|San Diego|USA|Due on Receipt', 'Keystone HVAC Parts|Tom Becker|Philadelphia|USA|Net 45',
 'Meridian Lab Supplies|Aisha Khan|Raleigh|USA|Net 30', 'Prairie Wind Energy|Jake Olson|Omaha|USA|Net 60',
 'Cascade Water Treatment|Nina Petrova|Tacoma|USA|Net 30', 'Thames Valley Engineering|Oliver Hughes|Reading|UK|Net 30',
 'Highland Steel Fabrication|Fiona Campbell|Glasgow|UK|Net 45', 'Maple Leaf Logistics|Chloe Tremblay|Toronto|Canada|Net 30',
 'Pacific Rim Electronics|Kenji Sato|Vancouver|Canada|Net 45', 'Southern Cross Mining Supply|Liam Murphy|Perth|Australia|Net 60',
 'Kiwi Packaging Ltd|Aroha Ngata|Auckland|New Zealand|Net 30', 'Table Mountain Equipment|Thabo Nkosi|Cape Town|South Africa|Net 30',
 'Rand Industrial Tools|Pieter van Wyk|Johannesburg|South Africa|Net 45', 'Rhine Precision Parts|Lena Vogel|Cologne|Germany|Net 30',
 'Nordic Lighting AB|Erik Lindqvist|Gothenburg|Sweden|Net 30', 'Lumen Software Licensing|Sofia Marino|Dublin|Ireland|Net 15'
};
List<Supplier__c> sups = new List<Supplier__c>();
Integer i = 6;
for (String r : rows) {
    List<String> f = r.split('\\|');
    String code = 'SUP-' + String.valueOf(i).leftPad(3, '0');
    String slug = f[0].toLowerCase().replaceAll('[^a-z]', '');
    sups.add(new Supplier__c(Name = f[0], Supplier_Code__c = code, Contact_Name__c = f[1], City__c = f[2], Country__c = f[3],
        Payment_Terms__c = f[4], Email__c = 'orders@' + slug.left(20) + '.example.com',
        Phone__c = '+1 555 01' + String.valueOf(i).leftPad(2, '0'), Website__c = 'https://' + slug.left(20) + '.example.com', Active__c = true));
    i++;
}
upsert sups Supplier_Code__c;
