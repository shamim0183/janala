import type { CapacitorConfig } from '@capacitor/cli';

const config: CapacitorConfig = {
  appId: 'net.janala.app',
  appName: 'Janala',
  webDir: 'dist',
  android: {
    // BDIX servers are plain http:// on private IPs
    allowMixedContent: true,
    backgroundColor: '#07070a',
  },
  server: { androidScheme: 'http', cleartext: true },
  plugins: {
    // native HTTP: reads BDIX listings without CORS problems
    CapacitorHttp: { enabled: true },
    // self-hosted live updates (no Capgo cloud): see src/lib/updater.ts
    CapacitorUpdater: { autoUpdate: false, appReadyTimeout: 15000, autoDeleteFailed: true, autoDeletePrevious: true, resetWhenUpdate: true },
  },
};

export default config;
