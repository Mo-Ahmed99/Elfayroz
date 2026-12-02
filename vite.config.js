import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import { loadEnv } from 'vite';
import { writeFileSync } from 'node:fs';
import { resolve } from 'node:path';

function searchFiles(env) {
  return {
    name: 'fayrouz-seo-files',
    writeBundle(options) {
      const vercelHost = process.env.VERCEL_ENV === 'production'
        ? (process.env.VERCEL_PROJECT_PRODUCTION_URL || process.env.VERCEL_URL)
        : (process.env.VERCEL_URL || process.env.VERCEL_PROJECT_PRODUCTION_URL);
      const configuredSite = env.VITE_SITE_URL || vercelHost || 'http://localhost:5173';
      const site = (configuredSite.includes('://') ? configuredSite : `https://${configuredSite}`).replace(/\/$/, '');
      const pages = ['/', '/products', '/about', '/contact'];
      const urls = pages.map((path) => `<url><loc>${site}${path}</loc></url>`).join('');
      writeFileSync(resolve(options.dir || 'dist', 'sitemap.xml'), `<?xml version="1.0" encoding="UTF-8"?><urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">${urls}</urlset>`);
      writeFileSync(resolve(options.dir || 'dist', 'robots.txt'), `User-agent: *\nAllow: /\nSitemap: ${site}/sitemap.xml\n`);
    },
  };
}
export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), '');
  return {
  plugins: [react(), searchFiles(env)],
  build: {
    rollupOptions: {
      output: {
        manualChunks(id) {
          if (!id.includes('node_modules')) return;
          if (id.includes('@supabase')) return 'supabase';
          if (id.includes('lucide-react')) return 'icons';
          if (id.includes('react-router')) return 'router';
          if (id.includes('react-dom') || id.includes('/react/')) return 'react';
        },
      },
    },
  },
  };
});
