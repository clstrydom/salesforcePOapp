// Registers the ui-embedding bootstrap listener so the app can be hosted by
// <lightning-ui-embedding> (PO Workspace tab). Harmless when opened directly.
import '@salesforce/platform-sdk/ui-embedding';
import { getViewSDK } from '@salesforce/platform-sdk';
import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { createBrowserRouter, RouterProvider } from 'react-router';
import '@salesforce-ux/design-system/assets/styles/salesforce-lightning-design-system.min.css';
import Layout from '@/components/Layout';
import OrderList from '@/pages/OrderList';
import OrderDetail from '@/pages/OrderDetail';
import NewOrder from '@/pages/NewOrder';
import Suppliers from '@/pages/Suppliers';
import DoaTable from '@/pages/DoaTable';

const rawBasePath = (globalThis as { SFDC_ENV?: { basePath?: string } }).SFDC_ENV?.basePath;
const basename = typeof rawBasePath === 'string' ? rawBasePath.replace(/\/+$/, '') : undefined;

const router = createBrowserRouter(
  [
    {
      path: '/',
      element: <Layout />,
      children: [
        { index: true, element: <OrderList /> },
        { path: 'approvals', element: <OrderList view="toApprove" /> },
        { path: 'new', element: <NewOrder /> },
        { path: 'po/:id', element: <OrderDetail /> },
        { path: 'suppliers', element: <Suppliers /> },
        { path: 'doa', element: <DoaTable /> },
        { path: '*', element: <p>Page not found.</p> },
      ],
    },
  ],
  { basename }
);

if (window.self !== window.top) {
  // Completes the handshake with the Lightning host (auto-resize, theming).
  void getViewSDK().catch(() => undefined);
}

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <RouterProvider router={router} />
  </StrictMode>
);
