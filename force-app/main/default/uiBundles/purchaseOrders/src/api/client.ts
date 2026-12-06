import { createDataSDK } from '@salesforce/platform-sdk';

export type Status =
  | 'Draft'
  | 'Submitted'
  | 'Approved'
  | 'Rejected'
  | 'Ordered'
  | 'Partially Received'
  | 'Received'
  | 'Cancelled';

export interface Line {
  id?: string;
  name?: string;
  productId?: string | null;
  productName?: string;
  description?: string;
  quantity?: number;
  unitOfMeasure?: string;
  unitPrice?: number;
  lineTotal?: number;
  quantityReceived?: number;
}

export interface PurchaseOrder {
  id: string;
  name: string;
  supplierId: string;
  supplierName?: string;
  status: Status;
  orderDate?: string;
  expectedDeliveryDate?: string;
  deliveryAddress?: string;
  notes?: string;
  totalAmount?: number;
  doaTier?: string;
  requiredDoaLevel?: number;
  approverId?: string;
  approverName?: string;
  requestedById?: string;
  requestedByName?: string;
  submittedDate?: string;
  approvedDate?: string;
  pendingWorkItemId?: string;
  canCurrentUserApprove?: boolean;
  lines?: Line[];
}

export interface NewPurchaseOrder {
  supplierId: string;
  externalId: string;
  expectedDeliveryDate?: string;
  deliveryAddress?: string;
  notes?: string;
  submitForApproval?: boolean;
  lines: Line[];
}

export interface Supplier {
  id: string;
  name: string;
  code?: string;
  contactName?: string;
  email?: string;
  phone?: string;
  city?: string;
  country?: string;
  paymentTerms?: string;
}

export interface Product {
  id: string;
  name: string;
  code?: string;
  unitPrice?: number;
}

export interface Tier {
  level: number;
  label: string;
  minAmount: number;
  maxAmount?: number;
}

export interface Me {
  id: string;
  name: string;
  doaLevel: number;
  allowSelfApproval: boolean;
}

export interface DoaInfo {
  tiers: Tier[];
  users: { id: string; name: string; title?: string; doaLevel: number; managerName?: string }[];
}

const BASE = '/services/apexrest/v1';

async function call<T>(path: string, init?: { method?: string; body?: unknown }): Promise<T> {
  const sdk = await createDataSDK();
  if (!sdk.fetch) throw new Error('Salesforce data SDK is not available.');
  const res = await sdk.fetch(BASE + path, {
    method: init?.method ?? 'GET',
    headers: { 'Content-Type': 'application/json' },
    body: init?.body === undefined ? undefined : JSON.stringify(init.body),
  });
  const text = await res.text();
  const data = text ? JSON.parse(text) : undefined;
  if (!res.ok) {
    const msg = Array.isArray(data) ? data[0]?.message : data?.message;
    throw new Error(msg || `Request failed (${res.status})`);
  }
  return data as T;
}

export const api = {
  listOrders: (view: 'all' | 'mine' | 'toApprove') =>
    call<PurchaseOrder[]>(`/purchase-orders?view=${view}`),
  getOrder: (id: string) => call<PurchaseOrder>(`/purchase-orders/${id}`),
  createOrder: (po: NewPurchaseOrder) =>
    call<PurchaseOrder>('/purchase-orders', { method: 'POST', body: po }),
  submit: (id: string, comments?: string) =>
    call<PurchaseOrder>(`/purchase-orders/${id}/submit`, { method: 'POST', body: { comments } }),
  approve: (id: string, comments?: string) =>
    call<PurchaseOrder>(`/purchase-orders/${id}/approve`, { method: 'POST', body: { comments } }),
  reject: (id: string, comments?: string) =>
    call<PurchaseOrder>(`/purchase-orders/${id}/reject`, { method: 'POST', body: { comments } }),
  setStatus: (id: string, status: Status) =>
    call<PurchaseOrder>(`/purchase-orders/${id}/status`, { method: 'POST', body: { status } }),
  me: () => call<Me>('/purchasing/me'),
  doa: () => call<DoaInfo>('/purchasing/doa'),
  suppliers: () => call<Supplier[]>('/purchasing/suppliers'),
  products: () => call<Product[]>('/purchasing/products'),
};

export function tierFor(tiers: Tier[], amount: number): Tier | undefined {
  return tiers.find(
    (t) => amount >= (t.minAmount ?? 0) && (t.maxAmount == null || amount <= t.maxAmount)
  ) ?? [...tiers].reverse().find((t) => (t.minAmount ?? 0) <= amount);
}
