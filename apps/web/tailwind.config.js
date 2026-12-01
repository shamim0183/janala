/** @type {import('tailwindcss').Config} */
export default {
  content: ['./index.html', './src/**/*.{ts,tsx}'],
  theme: {
    extend: {
      colors: {
        ink: { 950: '#07070a', 900: '#0c0c11', 850: '#111118', 800: '#16161f', 700: '#1f1f2b', 600: '#2b2b3a' },
        brand: { DEFAULT: '#e50914', 400: '#ff3b45', 500: '#e50914', 600: '#b20710' },
        bd: { green: '#00a86b', red: '#f42a41' },
      },
      fontFamily: {
        sans: ['"Inter Variable"', '"Hind Siliguri"', 'system-ui', 'sans-serif'],
        bn: ['"Hind Siliguri"', '"Inter Variable"', 'sans-serif'],
      },
      boxShadow: {
        focus: '0 0 0 3px #fff, 0 10px 40px -8px rgba(229,9,20,.55)',
        card: '0 10px 30px -12px rgba(0,0,0,.8)',
      },
      keyframes: {
        shimmer: { '100%': { transform: 'translateX(100%)' } },
        fadeUp: { from: { opacity: 0, transform: 'translateY(12px)' }, to: { opacity: 1, transform: 'none' } },
        pulseRing: { '0%': { boxShadow: '0 0 0 0 rgba(229,9,20,.6)' }, '100%': { boxShadow: '0 0 0 28px rgba(229,9,20,0)' } },
      },
      animation: {
        shimmer: 'shimmer 1.4s infinite',
        fadeUp: 'fadeUp .45s ease-out both',
        pulseRing: 'pulseRing 1.2s ease-out infinite',
      },
    },
  },
  plugins: [],
};
