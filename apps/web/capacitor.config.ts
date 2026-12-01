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
  },
};

export default config;
