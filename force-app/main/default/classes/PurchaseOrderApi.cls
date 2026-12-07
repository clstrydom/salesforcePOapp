/**
 * REST API for purchase orders, intended for the iOS app and the React UI.
 *
 *   GET  /services/apexrest/v1/purchase-orders?view=all|mine|toApprove   list (summary, no lines)
 *   GET  /services/apexrest/v1/purchase-orders/{id}          PO with lines, DOA info and approval state
 *   POST /services/apexrest/v1/purchase-orders               create a PO with lines in one call (idempotent by externalId)
 *   POST /services/apexrest/v1/purchase-orders/{id}/submit   submit for DOA approval   body: {"comments": "..."}
 *   POST /services/apexrest/v1/purchase-orders/{id}/approve  approve the pending step  body: {"comments": "..."}
 *   POST /services/apexrest/v1/purchase-orders/{id}/reject   reject the pending step   body: {"comments": "..."}
 *   POST /services/apexrest/v1/purchase-orders/{id}/status   manual status move        body: {"status": "Ordered"}
 *
 * Errors come back as HTTP 400/404 with {"errorCode": "...", "message": "..."}.
 */
@RestResource(urlMapping='/v1/purchase-orders/*')
global with sharing class PurchaseOrderApi {
    global class LineDto {
        public Id id;
        public String name;
        public String externalId;
        public Id productId;
        public String productName;
        public String description;
        public Decimal quantity;
        public String unitOfMeasure;
        public Decimal unitPrice;
        public Decimal lineTotal;
        public Decimal quantityReceived;
    }

    global class PurchaseOrderDto {
        public Id id;
        public String name;
        public String externalId;
        public Id supplierId;
        public String supplierName;
        public String status;
        public Date orderDate;
        public Date expectedDeliveryDate;
        public String deliveryAddress;
        public String notes;
        public Decimal totalAmount;
        public String doaTier;
        public Integer requiredDoaLevel;
        public Id approverId;
        public String approverName;
        public Id requestedById;
        public String requestedByName;
        public Datetime submittedDate;
        public Datetime approvedDate;
        public Id pendingWorkItemId;
        public Boolean canCurrentUserApprove;
        public List<LineDto> lines;
        public Boolean submitForApproval;
    }

    global class ActionBody {
        public String comments;
        public String status;
    }

    public class ApiException extends Exception {
        public Integer status = 400;
        public String code = 'BAD_REQUEST';
        public ApiException(Integer status, String code, String message) {
            this(message);
            this.status = status;
            this.code = code;
        }
    }

    @HttpGet
    global static void doGet() {
        run('GET');
    }

    @HttpPost
    global static void doPost() {
        run('POST');
    }

    private static void run(String method) {
        RestResponse res = RestContext.response;
        res.addHeader('Content-Type', 'application/json');
        try {
            List<String> parts = pathParts();
            Object body;
            if (method == 'GET' && parts.isEmpty()) {
                body = listOrders(RestContext.request.params.get('view'));
            } else if (method == 'GET' && parts.size() == 1) {
                body = load(parts[0]);
            } else if (method == 'POST' && parts.isEmpty()) {
                body = create(readBody());
                res.statusCode = 201;
            } else if (method == 'POST' && parts.size() == 2) {
                ActionBody ab = readAction();
                if (parts[1] == 'submit') {
                    body = submit(parts[0], ab.comments);
                } else if (parts[1] == 'status') {
                    body = setStatus(parts[0], ab.status);
                } else if (parts[1] == 'approve' || parts[1] == 'reject') {
                    body = decide(parts[0], parts[1] == 'approve' ? 'Approve' : 'Reject', ab.comments);
                } else {
                    throw new ApiException(404, 'NOT_FOUND', 'Unknown action: ' + parts[1]);
                }
            } else {
                throw new ApiException(404, 'NOT_FOUND', 'Unknown resource.');
            }
            res.responseBody = Blob.valueOf(JSON.serialize(body, true));
        } catch (ApiException e) {
            error(e.status, e.code, e.getMessage());
        } catch (DmlException e) {
            error(400, 'DML_ERROR', e.getDmlMessage(0));
        } catch (Exception e) {
            error(400, 'ERROR', e.getMessage());
        }
    }

    private static void error(Integer status, String code, String message) {
        RestContext.response.statusCode = status;
        RestContext.response.responseBody = Blob.valueOf(
            JSON.serialize(new Map<String, String>{ 'errorCode' => code, 'message' => message }));
    }

    private static List<String> pathParts() {
        String uri = RestContext.request.requestURI;
        String marker = '/v1/purchase-orders';
        String rest = uri.substring(uri.indexOf(marker) + marker.length());
        List<String> out = new List<String>();
        for (String p : rest.split('/')) {
            if (String.isNotBlank(p)) {
                out.add(p);
            }
        }
        return out;
    }

    private static PurchaseOrderDto readBody() {
        Blob b = RestContext.request.requestBody;
        if (b == null || String.isBlank(b.toString())) {
            throw new ApiException(400, 'BAD_REQUEST', 'Request body is required.');
        }
        return (PurchaseOrderDto) JSON.deserialize(b.toString(), PurchaseOrderDto.class);
    }

    private static ActionBody readAction() {
        Blob b = RestContext.request.requestBody;
        if (b == null || String.isBlank(b.toString())) {
            return new ActionBody();
        }
        return (ActionBody) JSON.deserialize(b.toString(), ActionBody.class);
    }

    public static PurchaseOrderDto create(PurchaseOrderDto dto) {
        if (dto.supplierId == null) {
            throw new ApiException(400, 'BAD_REQUEST', 'supplierId is required.');
        }
        if (String.isNotBlank(dto.externalId)) {
            List<Purchase_Order__c> existing = [
                SELECT Id FROM Purchase_Order__c WHERE External_Id__c = :dto.externalId LIMIT 1
            ];
            if (!existing.isEmpty()) {
                return load(existing[0].Id);
            }
        }
        Savepoint sp = Database.setSavepoint();
        try {
            Purchase_Order__c po = new Purchase_Order__c(
                Supplier__c = dto.supplierId,
                External_Id__c = dto.externalId,
                Expected_Delivery_Date__c = dto.expectedDeliveryDate,
                Delivery_Address__c = dto.deliveryAddress,
                Notes__c = dto.notes
            );
            if (dto.orderDate != null) {
                po.Order_Date__c = dto.orderDate;
            }
            insert po;
            List<PO_Line_Item__c> lines = new List<PO_Line_Item__c>();
            if (dto.lines != null) {
                for (LineDto l : dto.lines) {
                    PO_Line_Item__c li = new PO_Line_Item__c(
                        Purchase_Order__c = po.Id,
                        Product__c = l.productId,
                        Description__c = l.description,
                        Quantity__c = l.quantity,
                        Unit_Price__c = l.unitPrice,
                        External_Id__c = l.externalId
                    );
                    if (String.isNotBlank(l.unitOfMeasure)) {
                        li.Unit_Of_Measure__c = l.unitOfMeasure;
                    }
                    lines.add(li);
                }
            }
            insert lines;
            // Re-save so the DOA tier/approver reflect the rolled-up total.
            update new Purchase_Order__c(Id = po.Id);
            if (dto.submitForApproval == true) {
                submit(po.Id, null);
            }
            return load(po.Id);
        } catch (Exception e) {
            Database.rollback(sp);
            throw e;
        }
    }

    public static PurchaseOrderDto submit(Id poId, String comments) {
        Purchase_Order__c po = fetch(poId);
        if (po.Line_Item_Count__c == null || po.Line_Item_Count__c == 0) {
            throw new ApiException(400, 'NO_LINES', 'Add at least one line item before submitting.');
        }
        if (po.Status__c != 'Draft' && po.Status__c != 'Rejected') {
            throw new ApiException(400, 'INVALID_STATUS', 'Only Draft or Rejected purchase orders can be submitted.');
        }
        if (po.Approver__c == null) {
            throw new ApiException(400, 'NO_APPROVER', String.format(
                'No active user holds DOA level {0} ({1}). Ask an admin to set DOA Level on a user.',
                new List<Object>{ po.Required_DOA_Level__c, po.DOA_Tier__c }));
        }
        Approval.ProcessSubmitRequest req = new Approval.ProcessSubmitRequest();
        req.setObjectId(poId);
        req.setComments(comments);
        req.setProcessDefinitionNameOrId('PO_DOA_Approval');
        Approval.ProcessResult r = Approval.process(req);
        if (!r.isSuccess()) {
            throw new ApiException(400, 'SUBMIT_FAILED', r.getErrors()[0].getMessage());
        }
        return load(poId);
    }

    public static PurchaseOrderDto decide(Id poId, String action, String comments) {
        Id wi = pendingWorkItem(poId);
        if (wi == null) {
            throw new ApiException(400, 'NOT_PENDING', 'This purchase order is not awaiting approval.');
        }
        Approval.ProcessWorkitemRequest req = new Approval.ProcessWorkitemRequest();
        req.setWorkitemId(wi);
        req.setAction(action);
        req.setComments(comments);
        Approval.ProcessResult r = Approval.process(req);
        if (!r.isSuccess()) {
            throw new ApiException(400, 'APPROVAL_FAILED', r.getErrors()[0].getMessage());
        }
        return load(poId);
    }

    /** Manual lifecycle moves (Ordered, Partially Received, Received, Cancelled, Draft from Rejected). */
    public static PurchaseOrderDto setStatus(Id poId, String status) {
        if (String.isBlank(status)) {
            throw new ApiException(400, 'BAD_REQUEST', 'status is required.');
        }
        update new Purchase_Order__c(Id = poId, Status__c = status);
        return load(poId);
    }

    public static List<PurchaseOrderDto> listOrders(String view) {
        Id me = UserInfo.getUserId();
        List<Purchase_Order__c> rows;
        if (view == 'toApprove') {
            Set<Id> ids = new Set<Id>();
            for (ProcessInstanceWorkitem wi : [
                SELECT ProcessInstance.TargetObjectId FROM ProcessInstanceWorkitem
                WHERE ActorId = :me AND ProcessInstance.Status = 'Pending'
            ]) {
                ids.add(wi.ProcessInstance.TargetObjectId);
            }
            rows = [SELECT Id, Name, Supplier__c, Supplier__r.Name, Status__c, Order_Date__c, Expected_Delivery_Date__c,
                        Total_Amount__c, DOA_Tier__c, Required_DOA_Level__c, Approver__c, Approver__r.Name,
                        Requested_By__c, Requested_By__r.Name, Submitted_Date__c
                    FROM Purchase_Order__c WHERE Id IN :ids ORDER BY Submitted_Date__c ASC LIMIT 200];
        } else if (view == 'mine') {
            rows = [SELECT Id, Name, Supplier__c, Supplier__r.Name, Status__c, Order_Date__c, Expected_Delivery_Date__c,
                        Total_Amount__c, DOA_Tier__c, Required_DOA_Level__c, Approver__c, Approver__r.Name,
                        Requested_By__c, Requested_By__r.Name, Submitted_Date__c
                    FROM Purchase_Order__c WHERE Requested_By__c = :me OR OwnerId = :me
                    ORDER BY CreatedDate DESC LIMIT 200];
        } else {
            rows = [SELECT Id, Name, Supplier__c, Supplier__r.Name, Status__c, Order_Date__c, Expected_Delivery_Date__c,
                        Total_Amount__c, DOA_Tier__c, Required_DOA_Level__c, Approver__c, Approver__r.Name,
                        Requested_By__c, Requested_By__r.Name, Submitted_Date__c
                    FROM Purchase_Order__c ORDER BY CreatedDate DESC LIMIT 200];
        }
        List<PurchaseOrderDto> out = new List<PurchaseOrderDto>();
        for (Purchase_Order__c po : rows) {
            PurchaseOrderDto d = new PurchaseOrderDto();
            d.id = po.Id;
            d.name = po.Name;
            d.supplierId = po.Supplier__c;
            d.supplierName = po.Supplier__r?.Name;
            d.status = po.Status__c;
            d.orderDate = po.Order_Date__c;
            d.expectedDeliveryDate = po.Expected_Delivery_Date__c;
            d.totalAmount = po.Total_Amount__c;
            d.doaTier = po.DOA_Tier__c;
            d.requiredDoaLevel = po.Required_DOA_Level__c == null ? null : po.Required_DOA_Level__c.intValue();
            d.approverId = po.Approver__c;
            d.approverName = po.Approver__r?.Name;
            d.requestedById = po.Requested_By__c;
            d.requestedByName = po.Requested_By__r?.Name;
            d.submittedDate = po.Submitted_Date__c;
            out.add(d);
        }
        return out;
    }

    private static Id pendingWorkItem(Id poId) {
        List<ProcessInstanceWorkitem> wis = [
            SELECT Id FROM ProcessInstanceWorkitem
            WHERE ProcessInstance.TargetObjectId = :poId AND ProcessInstance.Status = 'Pending'
            LIMIT 1
        ];
        return wis.isEmpty() ? null : wis[0].Id;
    }

    private static Purchase_Order__c fetch(Id poId) {
        List<Purchase_Order__c> rows = [
            SELECT Id, Name, External_Id__c, Supplier__c, Supplier__r.Name, Status__c, Order_Date__c,
                Expected_Delivery_Date__c, Delivery_Address__c, Notes__c, Total_Amount__c, Line_Item_Count__c,
                DOA_Tier__c, Required_DOA_Level__c, Approver__c, Approver__r.Name, Requested_By__c,
                Requested_By__r.Name, Submitted_Date__c, Approved_Date__c,
                (SELECT Id, Name, External_Id__c, Product__c, Product__r.Name, Description__c, Quantity__c,
                    Unit_Of_Measure__c, Unit_Price__c, Line_Total__c, Quantity_Received__c
                 FROM Line_Items__r ORDER BY Name)
            FROM Purchase_Order__c WHERE Id = :poId
        ];
        if (rows.isEmpty()) {
            throw new ApiException(404, 'NOT_FOUND', 'Purchase order not found.');
        }
        return rows[0];
    }

    public static PurchaseOrderDto load(Id poId) {
        Purchase_Order__c po = fetch(poId);
        PurchaseOrderDto d = new PurchaseOrderDto();
        d.id = po.Id;
        d.name = po.Name;
        d.externalId = po.External_Id__c;
        d.supplierId = po.Supplier__c;
        d.supplierName = po.Supplier__r?.Name;
        d.status = po.Status__c;
        d.orderDate = po.Order_Date__c;
        d.expectedDeliveryDate = po.Expected_Delivery_Date__c;
        d.deliveryAddress = po.Delivery_Address__c;
        d.notes = po.Notes__c;
        d.totalAmount = po.Total_Amount__c;
        d.doaTier = po.DOA_Tier__c;
        d.requiredDoaLevel = po.Required_DOA_Level__c == null ? null : po.Required_DOA_Level__c.intValue();
        d.approverId = po.Approver__c;
        d.approverName = po.Approver__r?.Name;
        d.requestedById = po.Requested_By__c;
        d.requestedByName = po.Requested_By__r?.Name;
        d.submittedDate = po.Submitted_Date__c;
        d.approvedDate = po.Approved_Date__c;
        d.pendingWorkItemId = pendingWorkItem(po.Id);
        d.canCurrentUserApprove = d.pendingWorkItemId != null
            && DoaService.currentUserLevel() >= (d.requiredDoaLevel == null ? 0 : d.requiredDoaLevel)
            && (po.Requested_By__c != UserInfo.getUserId() || DoaService.allowSelfApproval());
        d.lines = new List<LineDto>();
        for (PO_Line_Item__c li : po.Line_Items__r) {
            LineDto l = new LineDto();
            l.id = li.Id;
            l.name = li.Name;
            l.externalId = li.External_Id__c;
            l.productId = li.Product__c;
            l.productName = li.Product__r?.Name;
            l.description = li.Description__c;
            l.quantity = li.Quantity__c;
            l.unitOfMeasure = li.Unit_Of_Measure__c;
            l.unitPrice = li.Unit_Price__c;
            l.lineTotal = li.Line_Total__c;
            l.quantityReceived = li.Quantity_Received__c;
            d.lines.add(l);
        }
        return d;
    }
}
