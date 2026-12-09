import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import legacy from '@vitejs/plugin-legacy';

// Smart TVs & older devices keep old web engines for years:
//   LG webOS 3.x ≈ Chrome 38 (ES5), webOS 4 ≈ Chrome 53,
//   Samsung Tizen 4 ≈ Chrome 56, older Android WebViews / TV browsers / Safari / Firefox.
// Modern devices still get the fast ES-module bundle; older engines automatically get the ES5 legacy bundle.
export default defineConfig({
  base: './',
  define: { 'import.meta.env.VITE_APP_VERSION': JSON.stringify(process.env.APP_VERSION || 'dev') },
  plugins: [
    react(),
    legacy({
      targets: ['chrome >= 38', 'safari >= 10', 'firefox >= 52', 'edge >= 15', 'samsung >= 4', 'ios >= 10', 'android >= 5'],
      modernPolyfills: true,
    }),
  ],
  server: {
    host: true,
    port: 5173,
    // dev: the Hub (npm run hub) does the cross-origin fetching
    proxy: { '/proxy': 'http://127.0.0.1:7777', '/hub-info': 'http://127.0.0.1:7777' },
  },
  build: { outDir: 'dist', sourcemap: false, chunkSizeWarningLimit: 900 },
});
