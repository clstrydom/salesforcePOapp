import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import salesforce from '@salesforce/vite-plugin-ui-bundle';
import { resolve } from 'path';

export default defineConfig({
  base: './',
  plugins: [react(), salesforce()],
  build: {
    outDir: resolve(__dirname, 'dist'),
    assetsDir: 'assets',
    sourcemap: false,
    chunkSizeWarningLimit: 1500,
  },
  resolve: {
    dedupe: ['react', 'react-dom'],
    alias: { '@': resolve(__dirname, './src') },
  },
});
